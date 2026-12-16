/// The humidity status: what <code>GET /weather/status</code> answers, what the workspace route carries in
/// its <code>humidity</code> field for the header's chip, and the humidity figure of the board's strip.
/// <p>It shows the source in use and nothing else, in every mode: the newest episode of that source, its readings and
/// its facts. A replayed reading is therefore never shown as live, and with a live source that fails nothing of the
/// fixture appears. It writes nothing, except <method>WriteFigure</method>, and calls no product API, and it never reads
/// the replay feed: the replay's window and facts come from the recording the last pass kept with its readings.
/// <method>FetchFailure</method> gives the reason the source in use shows no new reading.</p>
Class Contrast.Weather.Status [ Abstract ]
{

/// The readings shown: the fixture's 48, or the last 48 hours of live readings.
Parameter WINDOWHOURS = 48;

/// The source in use, <code>CONTRAST_WEATHER_SOURCE</code>: <code>fixture</code>, <code>live</code> or
/// <code>off</code>.
ClassMethod SourceInUse() As %String
{
	Quit ##class(Contrast.Setup).Setting("CONTRAST_WEATHER_SOURCE")
}

/// The status for <var>workspaceId</var>, without the request's <code>context</code>:
/// <code>{source, freshness, threshold, minHours, latestReading, episode, humidityIssue, humidityDecision, expected,
/// fixtureWindow, label, readings, episodesInWindow, location, sourceFacts, fetchFailure}</code>. <code>sourceFacts</code>
/// carries <code>readFrom</code> and <code>readAt</code>: where and when the readings shown were read (for the replay
/// the address and pass kept with the recording, null for the package's own copy; for live the service's address and
/// when its newest reading was fetched). <code>fetchFailure</code> is <code>{message, kind}</code>, why the source in
/// use shows no new reading (<method>FetchFailure</method>), or null. The humidity issue and decision are
/// the base workspace's, of its current generation, for the episode shown; <code>readOnly</code> is true in demo mode
/// and in every workspace but <code>base</code>. For the replay, <code>fixtureWindow</code> and <code>sourceFacts</code>
/// come from the recording kept with the readings (<class>Contrast.Weather.Fixture</class> <code>Kept</code>) and
/// <code>expected</code> from the package's own copy; with no recording kept yet, as on a volume from before the
/// replay was read over HTTP until the next pass, all three are null. An error status for a fault of ours (a table, or
/// the package's copy of the recording, that cannot be read).
ClassMethod Read(workspaceId As %String, Output status As %DynamicObject) As %Status
{
	Set status = "", sc = $$$OK
	Try {
		Set source = ..SourceInUse(), file = "", copy = ""
		If (source = "fixture") && ##class(Contrast.Weather.Fixture).Kept(.file, .readFrom, .readAt) {
			$$$ThrowOnError(##class(Contrast.Weather.Fixture).Read(.copy))
		}
		Set out = {"source": (source)}
		Set lastAt = $Select((source = "fixture") || (source = "live"): ##class(Contrast.Weather.Readings).Newest(source), 1: "")
		Do out.%Set("freshness", ..Freshness(source, lastAt))
		Do out.%Set("threshold", +##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_THRESHOLD_PCT"), "number")
		Do out.%Set("minHours", +##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_MIN_HOURS"), "number")
		If lastAt = "" {
			Do out.%Set("latestReading", "", "null")
		} Else {
			Do out.%Set("latestReading", {"observedAt": (##class(Contrast.Weather.Readings).Instant(lastAt)), "relativeHumidity": (+##class(Contrast.Weather.Readings).At(source, lastAt))})
		}
		Set readings = ##class(Contrast.Weather.Readings).Window(source, lastAt, ..#WINDOWHOURS)
		Set episodeId = ##class(Contrast.Weather.Episodes).Newest(source)
		Set episode = $Select(episodeId = "": "", 1: ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(episodeId))
		If $IsObject(episode) {
			Do out.%Set("episode", ..Episode(episode))
		} Else {
			Do out.%Set("episode", "", "null")
		}
		Do ..Decision(workspaceId, episodeId, out)
		If (source = "fixture") && $IsObject(file) {
			Do out.%Set("expected", copy.expected)
			Do out.%Set("fixtureWindow", ##class(Contrast.Weather.Fixture).Window(file))
			Do out.%Set("label", "replay_labelled_fixture")
		} ElseIf source = "fixture" {
			Do out.%Set("expected", "", "null")
			Do out.%Set("fixtureWindow", "", "null")
			Do out.%Set("label", "replay_labelled_fixture")
		} Else {
			Do out.%Set("expected", "", "null")
			Do out.%Set("fixtureWindow", "", "null")
			Do out.%Set("label", "", "null")
		}
		Do out.%Set("readings", readings)
		Do out.%Set("episodesInWindow", ..InWindow(source, lastAt), "number")
		Do out.%Set("location", ..Location())
		If (source = "fixture") && $IsObject(file) {
			Set facts = ##class(Contrast.Weather.Fixture).Facts(file)
			Do ..ReadFrom(facts, readFrom, readAt)
			Do out.%Set("sourceFacts", facts)
		} ElseIf source = "live" {
			Set facts = {"recordedBy": (##class(Contrast.Weather.Live).#PROVIDER), "measure": "relative_humidity_2m"}
			Do facts.%Set("modelled", 1, "boolean")
			Do facts.%Set("fetchedOn", "", "null")
			Do facts.%Set("credit", ##class(Contrast.Weather.Live).#CREDIT)
			Set readAt = $Select(lastAt = "": "", 1: ..FetchedAt("live", lastAt))
			Do ..ReadFrom(facts, $Select(readAt = "": "", 1: ##class(Contrast.Weather.Live).#ADDRESS), readAt)
			Do out.%Set("sourceFacts", facts)
		} Else {
			Do out.%Set("sourceFacts", "", "null")
		}
		Set message = ..FetchFailure(, .kind)
		If message = "" {
			Do out.%Set("fetchFailure", "", "null")
		} Else {
			Do out.%Set("fetchFailure", {"message": (message), "kind": (kind)})
		}
		Set status = out
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The workspace route's <code>humidity</code> field: "" until the weather service has reported once
/// (<code>^Contrast.Weather("reportedAt")</code>), so the header draws nothing, and the status of <method>Read</method>
/// after that. Throws on a fault of ours.
ClassMethod Header(workspaceId As %String) As %DynamicObject
{
	If $Get(^Contrast.Weather("reportedAt")) = "" Quit ""
	$$$ThrowOnError(..Read(workspaceId, .status))
	Quit status
}

/// Writes the humidity row of <var>workspaceId</var>'s board figures for plan <var>planId</var>, which the plan's
/// publication writes with no value: <code>value</code> the hours of the newest episode of the source in use (null
/// when there is none), <code>source</code> the source in use and <code>freshness</code> as <method>Read</method> gives
/// it. Called inside the caller's transaction and under the workspace's lock: the publication's, the last stage's, and
/// a weather pass's whose figure is behind the chip (<method>FigureBehind</method>); no other column or row changes.
ClassMethod WriteFigure(workspaceId As %String, planId As %String) As %Status
{
	Set sc = $$$OK
	Try {
		If $TLevel = 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the humidity figure is written only inside the publication's transaction"))
		If $Get(^||Contrast.Request("locked")) '= workspaceId $$$ThrowStatus($$$ERROR($$$GeneralError, "the humidity figure is written only under the workspace lock"))
		Do ..FigureNow(.hours, .source, .freshness)
		&sql(UPDATE Contrast_Data.BoardFigure SET value = :hours, source = :source, freshness = :freshness WHERE workspaceId = :workspaceId AND figureId = 'humidity' AND planId = :planId)
		If SQLCODE = 100 $$$ThrowStatus($$$ERROR($$$GeneralError, "the humidity figure of "_workspaceId_" for "_planId_" has no row"))
		If SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the humidity figure was not written: SQLCODE "_SQLCODE))
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Whether the humidity row of <var>workspaceId</var>'s board figures for plan <var>planId</var> differs from what
/// <method>WriteFigure</method> would write now: its value, source or freshness. 0 when there is no such row. Reads
/// only.
ClassMethod FigureBehind(workspaceId As %String, planId As %String) As %Boolean
{
	&sql(SELECT value, source, freshness INTO :value, :source, :freshness FROM Contrast_Data.BoardFigure WHERE workspaceId = :workspaceId AND figureId = 'humidity' AND planId = :planId)
	If SQLCODE = 100 Quit 0
	If SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the humidity figure was not read: SQLCODE "_SQLCODE))
	Do ..FigureNow(.hours, .now, .fresh)
	Quit (value '= hours) || (source '= now) || (freshness '= fresh)
}

/// The humidity figure as the header's chip reads it now: <var>hours</var> of the newest episode of the source in use
/// ("" when there is none), <var>source</var> the source in use and <var>freshness</var> as <method>Read</method> gives
/// it.
ClassMethod FigureNow(Output hours As %Numeric, Output source As %String, Output freshness As %String) [ Private ]
{
	Set source = ..SourceInUse()
	Set lastAt = $Select((source = "fixture") || (source = "live"): ##class(Contrast.Weather.Readings).Newest(source), 1: "")
	Set freshness = ..Freshness(source, lastAt)
	Set episodeId = ##class(Contrast.Weather.Episodes).Newest(source)
	Set episode = $Select(episodeId = "": "", 1: ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(episodeId))
	Set hours = $Select($IsObject(episode): episode.hours, 1: "")
}

/// Sets <code>readFrom</code> and <code>readAt</code> on <var>facts</var>: the address, null when "" (the package's own
/// copy), and the UTC time stamp as an instant, null when "".
ClassMethod ReadFrom(facts As %DynamicObject, address As %String, at As %TimeStamp) [ Private ]
{
	If address = "" {
		Do facts.%Set("readFrom", "", "null")
	} Else {
		Do facts.%Set("readFrom", address)
	}
	If at = "" {
		Do facts.%Set("readAt", "", "null")
	} Else {
		Do facts.%Set("readAt", ##class(Contrast.Weather.Readings).Instant(at))
	}
}

/// When the reading of <var>source</var> at <var>observedAt</var> was fetched, "" when there is none.
ClassMethod FetchedAt(source As %String, observedAt As %TimeStamp) As %TimeStamp [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 fetchedAt FROM Contrast_Data.WeatherObservation WHERE source = ? AND observedAt = ?", source, observedAt)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the time of the newest reading's fetch was not read: SQLCODE "_rs.%SQLCODE))
	Quit $Select(rs.%Next(): rs.fetchedAt, 1: "")
}

/// Why the source in use shows no new reading: the message, in our own words, of the last read that failed (kept by
/// the weather pass in <code>^Contrast.Weather("fetchFailed")</code> as <code>$ListBuild(at, message, source,
/// kind)</code>), with <var>at</var> the UTC time of that pass and <var>kind</var> what failed (<code>connection</code>,
/// <code>timeout</code>, <code>http</code> or <code>content</code>). Given only while the source it was kept for is
/// the source in use: for the replay until a read works again, for <code>live</code> also not while the newest live
/// reading is fresh. Otherwise "" with <var>at</var> and <var>kind</var> "". A failure kept with no source is the live
/// source's, and one kept with no kind is <code>connection</code>. Reads only.
ClassMethod FetchFailure(Output at As %TimeStamp, Output kind As %String) As %String
{
	Set at = "", kind = ""
	Set source = ..SourceInUse()
	If (source '= "live") && (source '= "fixture") Quit ""
	Set failed = $Get(^Contrast.Weather("fetchFailed"))
	If '$ListValid(failed) || (failed = "") Quit ""
	If $ListGet(failed, 3, "live") '= source Quit ""
	If (source = "live") && (..Freshness("live", ##class(Contrast.Weather.Readings).Newest("live")) = "fresh") Quit ""
	Set at = $ListGet(failed, 1), kind = $ListGet(failed, 4)
	Set:kind="" kind = "connection"
	Quit $ListGet(failed, 2)
}

/// <code>replay</code> for the fixture with readings; for <code>live</code>, <code>fresh</code> while the newest
/// reading is no older than <code>CONTRAST_WEATHER_STALE_MINUTES</code> and <code>stale</code> after; <code>none</code>
/// with no reading, and always with <code>off</code>.
ClassMethod Freshness(source As %String, lastAt As %TimeStamp) As %String
{
	If (lastAt = "") || ((source '= "fixture") && (source '= "live")) Quit "none"
	If source = "fixture" Quit "replay"
	Set limit = +##class(Contrast.Setup).Setting("CONTRAST_WEATHER_STALE_MINUTES")
	Set now = $ZDateTimeH(##class(Contrast.Weather.Readings).Now(), 3, 1), at = $ZDateTimeH(lastAt, 3, 1)
	Set minutes = ((($Piece(now, ",") - $Piece(at, ",")) * 86400) + $Piece(now, ",", 2) - $Piece(at, ",", 2)) / 60
	Quit $Select(minutes > limit: "stale", 1: "fresh")
}

/// An episode as the API sends it: <code>{exposureEpisodeId, state, startedAt, endedAt, hours, peak, peakAt}</code>,
/// <code>peakAt</code> the first hour of the episode at its peak.
ClassMethod Episode(row As Contrast.Data.ExposureEpisode) As %DynamicObject [ Private ]
{
	Set out = {"exposureEpisodeId": (row.id), "state": (row.state), "startedAt": (##class(Contrast.Weather.Readings).Instant(row.firstHourAt))}
	If row.endedAt = "" {
		Do out.%Set("endedAt", "", "null")
	} Else {
		Do out.%Set("endedAt", ##class(Contrast.Weather.Readings).Instant(row.endedAt))
	}
	Do out.%Set("hours", row.hours, "number")
	Do out.%Set("peak", row.peakPct, "number")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 observedAt FROM Contrast_Data.WeatherObservation WHERE source = ? AND observedAt >= ? AND observedAt <= ? AND relativeHumidityPct = ? ORDER BY observedAt", row.source, row.firstHourAt, row.lastHourAt, row.peakPct)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the peak's hour was not read: SQLCODE "_rs.%SQLCODE))
	If rs.%Next() {
		Do out.%Set("peakAt", ##class(Contrast.Weather.Readings).Instant(rs.observedAt))
	} Else {
		Do out.%Set("peakAt", "", "null")
	}
	Quit out
}

/// Sets <code>humidityIssue</code> and <code>humidityDecision</code> on <var>out</var>: the humidity decision issue of
/// the base workspace's current generation for <var>episodeId</var>, or null for both. The decision's
/// <code>workflowTaskId</code> is its task's id in the product's worklist once the product gave it, else null, and its
/// <code>failureCause</code> is read as a shortage's decision issue reads it
/// (<method>Contrast.API.Shortages:FailureCause</method>).
ClassMethod Decision(workspaceId As %String, episodeId As %String, out As %DynamicObject) [ Private ]
{
	Do out.%Set("humidityIssue", "", "null")
	Do out.%Set("humidityDecision", "", "null")
	If episodeId = "" Quit
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 d.id, d.generation, d.state, d.route, d.simulated, d.workflowTaskId, d.productIssueUid, d.productStatus, d.selectedOption, d.comment, d.decidedAt, d.choiceSource FROM Contrast_Data.DecisionIssue d JOIN Contrast_Data.Workspace w ON w.id = d.workspaceId AND w.generation = d.generation WHERE d.workspaceId = 'base' AND d.subjectKind = 'humidity' AND d.episodeId = ? ORDER BY d.raisedAt DESC", episodeId)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the humidity decision issue was not read: SQLCODE "_rs.%SQLCODE))
	If 'rs.%Next() Quit
	Set issue = ..Issue(rs.productIssueUid, rs.productStatus)
	If $IsObject(issue) Do out.%Set("humidityIssue", issue)
	Set decision = {"decisionIssueId": (rs.id), "state": (rs.state), "options": [{"optionId": "inspect", "letter": "A"}, {"optionId": "dismiss", "letter": "B"}]}
	Set chosen = ..Chosen(rs.selectedOption, rs.comment, rs.decidedAt, rs.choiceSource)
	If $IsObject(chosen) {
		Do decision.%Set("chosen", chosen)
	} Else {
		Do decision.%Set("chosen", "", "null")
	}
	Set readOnly = (workspaceId '= "base") || (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
	Do decision.%Set("readOnly", readOnly, "boolean")
	Do decision.%Set("route", rs.route)
	// The task's number in the product's worklist, as a shortage's decision gives it: none for a simulated issue.
	Set taskId = $Select(rs.simulated: "", 1: rs.workflowTaskId)
	Do decision.%Set("workflowTaskId", taskId, $Select(taskId = "": "null", 1: "string"))
	Set cause = ##class(Contrast.API.Shortages).FailureCause("base", rs.generation, rs.id, rs.state)
	If cause = "" {
		Do decision.%Set("failureCause", "", "null")
	} Else {
		Do decision.%Set("failureCause", cause)
	}
	Do out.%Set("humidityDecision", decision)
}

/// <code>humidityIssue</code>: <code>{uid, status}</code> once both the product's issue and its status are known, else
/// "" (sent as null), so the status is never sent empty.
ClassMethod Issue(uid As %String, status As %String) As %DynamicObject
{
	If (uid = "") || (status = "") Quit ""
	Quit {"uid": (uid), "status": (status)}
}

/// <code>humidityDecision.chosen</code>: <code>{optionId, comment, decidedAt, choiceSource}</code> once the option, the
/// time and where it was chosen are all known, else "" (sent as null); only the comment may be null.
ClassMethod Chosen(optionId As %String, comment As %String, decidedAt As %TimeStamp, choiceSource As %String) As %DynamicObject
{
	If (optionId = "") || (decidedAt = "") || (choiceSource = "") Quit ""
	Set chosen = {"optionId": (optionId)}
	If comment = "" {
		Do chosen.%Set("comment", "", "null")
	} Else {
		Do chosen.%Set("comment", comment)
	}
	Do chosen.%Set("decidedAt", ##class(Contrast.Weather.Readings).Instant(decidedAt))
	Do chosen.%Set("choiceSource", choiceSource)
	Quit chosen
}

/// The number of episodes of <var>source</var>, opened under the threshold and minimum hours in force, whose hours overlap the window of readings that ends at
/// <var>lastAt</var>.
ClassMethod InWindow(source As %String, lastAt As %TimeStamp) As %Integer [ Private ]
{
	If lastAt = "" Quit 0
	Set firstAt = ##class(Contrast.Weather.Readings).Stamp(##class(Contrast.Weather.Readings).Hour(lastAt) - ..#WINDOWHOURS + 1)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Contrast_Data.ExposureEpisode WHERE source = ? AND thresholdPct = ? AND minHours = ? AND lastHourAt >= ? AND firstHourAt <= ?", source, +##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_THRESHOLD_PCT"), +##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_MIN_HOURS"), firstAt, lastAt)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the episodes in the window were not counted: SQLCODE "_rs.%SQLCODE))
	Quit $Select(rs.%Next(): +rs.n, 1: 0)
}

/// The warehouse: <code>{locationId, name, city, state}</code>, the last three from the product's Location record
/// (null when empty or when the record is missing).
ClassMethod Location() As %DynamicObject [ Private ]
{
	Set locationId = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
	Set out = {"locationId": (locationId)}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name, city, stateProvince FROM SC_Data.Location WHERE uid = ?", locationId)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the location "_locationId_" was not read: SQLCODE "_rs.%SQLCODE))
	Set found = rs.%Next()
	For pair = $ListBuild("name", "name"), $ListBuild("city", "city"), $ListBuild("state", "stateProvince") {
		Set value = $Select(found: rs.%Get($List(pair, 2)), 1: "")
		If value = "" {
			Do out.%Set($List(pair, 1), "", "null")
		} Else {
			Do out.%Set($List(pair, 1), value)
		}
	}
	Quit out
}

}
