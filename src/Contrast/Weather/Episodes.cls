/// The damp spells (exposure episodes) of one source, derived from its stored readings and kept in
/// <code>Contrast.Data.ExposureEpisode</code>.
/// <p>An episode is a maximal run of consecutive hours with a reading at or above
/// <code>CONTRAST_HUMIDITY_THRESHOLD_PCT</code>, at least <code>CONTRAST_HUMIDITY_MIN_HOURS</code> long; a missing hour
/// ends a run. Its id is <code>ex-&lt;source&gt;-&lt;YYYYMMDDHH&gt;</code>, the UTC hour of its first reading. It is
/// <code>active</code> while the newest reading is inside it and <code>ended</code>, for good, once a later reading is
/// below the threshold or is not the next hour.</p>
/// <p>An episode keeps the threshold and minimum hours it opened under: only runs of those two values extend or end
/// it. After a changed setting, the runs of the new values open their own episodes, except at a first hour an episode
/// of other values already holds, and the newest episode is chosen among those of the values in force.</p>
/// <p>At most one row has <code>isNewest</code> 1: the newest episode of the source in use under the values in force.
/// It is set in each pass's transaction and at a start whose source differs from the one it was last set for
/// (<method>AtStart</method>). Nothing else writes it.</p>
Class Contrast.Weather.Episodes [ Abstract ]
{

/// Opens, extends and ends the episodes of <var>source</var> from its stored readings, inside the caller's
/// transaction and under the base workspace's lock, which the audit rows need. A new episode is written in its state
/// at the newest reading, so a whole replay opens the fixture's spell in one call; its audit is
/// <code>exposure_opened</code>, and <code>exposure_ended</code> follows when it ends, in the same call or a later
/// one. <var>opened</var> and <var>ended</var> list the ids. An ended episode never changes again. When any row
/// changed, <code>^Contrast.CubeDirty</code> is set for the exposure cube.
ClassMethod Derive(source As %String, correlationId As %String, Output opened As %DynamicArray, Output ended As %DynamicArray) As %Status
{
	Set opened = [], ended = [], sc = $$$OK
	Try {
		If $TLevel = 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the episodes are derived only inside the pass's transaction"))
		If $Get(^||Contrast.Request("locked")) '= "base" $$$ThrowStatus($$$ERROR($$$GeneralError, "the episodes are derived only under the base workspace's lock"))
		&sql(SELECT generation INTO :generation FROM Contrast_Data.Workspace WHERE id = 'base')
		If SQLCODE '= 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the base workspace's generation was not read: SQLCODE "_SQLCODE))
		Set threshold = +##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_THRESHOLD_PCT")
		Set minHours = +##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_MIN_HOURS")
		Do ..Runs(source, threshold, minHours, .runs)
		Set now = ##class(Contrast.Weather.Readings).Now(), changed = 0, newRow = 0
		For r = 1:1:runs {
			Set first = $List(runs(r), 1), last = $List(runs(r), 2), peak = $List(runs(r), 3), closed = $List(runs(r), 4)
			Set id = ..Id(source, first), hours = last - first + 1
			Set row = ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(id)
			If '$IsObject(row) {
				Set inRun(id) = ""
				Set row = ##class(Contrast.Data.ExposureEpisode).%New()
				Set row.id = id, row.source = source, row.thresholdPct = threshold, row.minHours = minHours
				Set row.isNewest = 0, row.openedAt = now, row.state = "active"
				Do ..Shape(row, first, last, peak)
				If closed Set row.state = "ended", row.endedAt = now
				$$$ThrowOnError(row.%Save())
				Set changed = 1, newRow = 1
				Do opened.%Push(id)
				$$$ThrowOnError(..AuditRow(generation, "exposure_opened", row, correlationId))
				If closed {
					Do ended.%Push(id)
					$$$ThrowOnError(..AuditRow(generation, "exposure_ended", row, correlationId))
				}
				Continue
			}
			Set inRun(id) = ""
			Continue:(row.thresholdPct'=threshold)||(row.minHours'=minHours)
			Continue:row.state'="active"
			Set grown = (row.lastHourAt '= ##class(Contrast.Weather.Readings).Stamp(last)) || (row.peakPct '= peak) || (row.hours '= hours)
			Continue:('grown)&&('closed)
			If grown Do ..Shape(row, first, last, peak)
			If closed Set row.state = "ended", row.endedAt = now
			$$$ThrowOnError(row.%Save())
			Set changed = 1
			If closed {
				Do ended.%Push(id)
				$$$ThrowOnError(..AuditRow(generation, "exposure_ended", row, correlationId))
			}
		}
		// An active episode whose first hour no longer begins a run has been joined to an earlier run by an hour
		// that arrived late, so it ends here.
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.ExposureEpisode WHERE source = ? AND state = 'active' AND thresholdPct = ? AND minHours = ?", source, threshold, minHours)
		If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the active episodes of "_source_" were not read: SQLCODE "_rs.%SQLCODE))
		Set orphans = ""
		While rs.%Next() {
			If '$Data(inRun(rs.id)) Set orphans = orphans_$ListBuild(rs.id)
		}
		Set k = 0
		While $ListNext(orphans, k, id) {
			Set row = ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(id)
			Set row.state = "ended", row.endedAt = now
			$$$ThrowOnError(row.%Save())
			Set changed = 1
			Do ended.%Push(id)
			$$$ThrowOnError(..AuditRow(generation, "exposure_ended", row, correlationId))
		}
		Set changed = changed + ..MarkNewest(..Newest(source))
		Set ^Contrast.Weather("isNewestSource") = source
		If changed Do ##class(Contrast.BS.HandoffWorker).MarkCubes(now)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The id of the newest episode of <var>source</var> by its first hour among those opened under the threshold and
/// minimum hours in force, "" when it has none. Read from the rows themselves, not from <code>isNewest</code>, so it is
/// right as soon as the source in use or a setting changes.
ClassMethod Newest(source As %String) As %String
{
	If (source '= "live") && (source '= "fixture") Quit ""
	Set threshold = +##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_THRESHOLD_PCT")
	Set minHours = +##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_MIN_HOURS")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 id FROM Contrast_Data.ExposureEpisode WHERE source = ? AND thresholdPct = ? AND minHours = ? ORDER BY firstHourAt DESC", source, threshold, minHours)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the newest episode of "_source_" was not read: SQLCODE "_rs.%SQLCODE))
	Quit $Select(rs.%Next(): rs.id, 1: "")
}

/// The start's rule for <code>isNewest</code>: when the source in use differs from the one it was last set for
/// (<code>^Contrast.Weather("isNewestSource")</code>), sets 0 on every row and 1 on the newest episode of the source in
/// use (on none with <code>off</code>), in one transaction, sets <code>^Contrast.CubeDirty</code> and records the
/// source. Nothing is written when the source is the same.
ClassMethod AtStart() As %Status
{
	Set sc = $$$OK
	Try {
		Set source = ##class(Contrast.Weather.Status).SourceInUse()
		If $Get(^Contrast.Weather("isNewestSource")) = source Quit
		TStart
		Do ..MarkNewest(..Newest(source))
		Set ^Contrast.Weather("isNewestSource") = source
		Do ##class(Contrast.BS.HandoffWorker).MarkCubes(##class(Contrast.Weather.Readings).Now())
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Sets <code>isNewest</code> 1 on the row <var>id</var> and 0 on every other row that has it ("" leaves none at 1).
/// Returns 1 when a row changed.
ClassMethod MarkNewest(id As %String) As %Boolean
{
	// An empty host variable is NULL in SQL, so "every row but none" is its own statement.
	If id = "" {
		&sql(UPDATE Contrast_Data.ExposureEpisode SET isNewest = 0 WHERE isNewest = 1)
	} Else {
		&sql(UPDATE Contrast_Data.ExposureEpisode SET isNewest = 0 WHERE isNewest = 1 AND id <> :id)
	}
	If SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "isNewest was not cleared: SQLCODE "_SQLCODE))
	Set changed = (SQLCODE = 0) && (%ROWCOUNT > 0)
	If id '= "" {
		&sql(UPDATE Contrast_Data.ExposureEpisode SET isNewest = 1 WHERE id = :id AND isNewest = 0)
		If SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "isNewest was not set: SQLCODE "_SQLCODE))
		If (SQLCODE = 0) && (%ROWCOUNT > 0) Set changed = 1
	}
	Quit changed
}

/// The id of an episode of <var>source</var> whose first reading is at the hour number <var>firstHour</var>.
ClassMethod Id(source As %String, firstHour As %Integer) As %String
{
	Quit "ex-"_source_"-"_$Translate($Extract(##class(Contrast.Weather.Readings).Stamp(firstHour), 1, 13), "- ", "")
}

/// The runs of <var>source</var>'s readings at or above <var>threshold</var> that last at least <var>minHours</var>,
/// oldest first: <code>runs(n) = $ListBuild(first hour, last hour, peak, closed)</code>, the hours as numbers of
/// <code>Readings.Hour</code>; <code>closed</code> is 1 when a later reading exists (below the threshold, or not the
/// next hour), so the run has ended.
ClassMethod Runs(source As %String, threshold As %Integer, minHours As %Integer, Output runs) [ Private ]
{
	Set runs = 0, first = "", last = "", peak = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT observedAt, relativeHumidityPct FROM Contrast_Data.WeatherObservation WHERE source = ? ORDER BY observedAt", source)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the readings of "_source_" were not read: SQLCODE "_rs.%SQLCODE))
	While rs.%Next() {
		Set hour = ##class(Contrast.Weather.Readings).Hour(rs.observedAt), pct = rs.relativeHumidityPct
		If (first '= "") && ((pct < threshold) || (hour '= (last + 1))) {
			If (last - first + 1) >= minHours Set runs($Increment(runs)) = $ListBuild(first, last, peak, 1)
			Set first = ""
		}
		Continue:pct<threshold
		If first = "" {
			Set first = hour, peak = pct
		} ElseIf pct > peak {
			Set peak = pct
		}
		Set last = hour
	}
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the readings of "_source_" were not read: SQLCODE "_rs.%SQLCODE))
	If (first '= "") && ((last - first + 1) >= minHours) Set runs($Increment(runs)) = $ListBuild(first, last, peak, 0)
}

/// Writes a run's hours and peak on an episode row.
ClassMethod Shape(row As Contrast.Data.ExposureEpisode, first As %Integer, last As %Integer, peak As %Integer) [ Private ]
{
	Set row.firstHourAt = ##class(Contrast.Weather.Readings).Stamp(first)
	Set row.lastHourAt = ##class(Contrast.Weather.Readings).Stamp(last)
	Set row.hours = last - first + 1, row.peakPct = peak
}

/// One audit row of the base workspace for an episode that opened or ended.
ClassMethod AuditRow(generation As %Integer, type As %String, row As Contrast.Data.ExposureEpisode, correlationId As %String) As %Status [ Private ]
{
	Set detail = {"source": (row.source), "firstHourAt": (##class(Contrast.Weather.Readings).Instant(row.firstHourAt)), "lastHourAt": (##class(Contrast.Weather.Readings).Instant(row.lastHourAt)), "hours": (row.hours), "peakPct": (row.peakPct)}
	Quit ##class(Contrast.Engine).Audit("base", generation, type, "system", correlationId, "exposure_episode", row.id, detail)
}

}
