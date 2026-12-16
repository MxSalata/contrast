/// One weather pass, whoever runs it: the production item every <code>CallInterval</code> seconds, the test hook
/// <code>Contrast.BS.WeatherService.TestRun</code> and the first start.
/// <p>A pass holds the lock named by <code>LOCK</code> (<code>^Contrast.WeatherPass</code>) for its whole length, so
/// two passes never overlap and a pass started while another runs follows it or gives way. It reads the source in
/// use, both by one HTTP call (<class>Contrast.Weather.Live</class> <code>Send</code>): the replay is read whole from
/// the feed <code>CONTRAST_WEATHER_REPLAY_URL</code> names (the package's own copy when that is empty), the live
/// service is fetched once, and <code>off</code> reads nothing. The read is made before any transaction.
/// Then, under the base workspace's lock and in one transaction, the new readings are stored and the episodes derived
/// from them, with their audits, and the replay's recording is kept beside them. A read of either source that fails
/// stores nothing and never falls back to the other; its message, source and kind are kept for the weather status
/// (<code>^Contrast.Weather("fetchFailed")</code>) until a read works.
/// Then, after every pass, when the board's humidity figure of the base workspace's current plan differs from what the
/// header's chip reads (a reading added, an episode changed, or a live reading grown stale), it is written again,
/// under that lock, in a transaction of its own (<method>Figure</method>), so the board's tile and the chip agree from
/// that pass on. Last, the humidity alert of the newest active spell is raised if it has not been, whatever the
/// source.</p>
Class Contrast.Weather.Service [ Abstract ]
{

/// The one lock a pass holds for its whole length, whoever runs it.
Parameter LOCK = "^Contrast.WeatherPass";

/// Seconds the test hook and the first start wait for another pass to end.
Parameter WAITSECONDS = 60;

/// One pass. <var>wait</var> is how long to wait for the pass lock (0 for the adapter's call: its next call tries
/// again). <var>detail</var> is <code>{source, added, opened, ended, raise, decisionIssueId}</code>, <code>opened</code>
/// and <code>ended</code> the episode ids, <code>raise</code> the humidity alert's outcome
/// (<class>Contrast.Weather.Alert</class>) with the id of the decision issue it raised, and <code>fetch</code>
/// <code>failed</code> with our own words in <code>message</code> and what failed in <code>kind</code> when the read
/// failed. Sets <code>^Contrast.Weather("reportedAt")</code> at the end of every
/// pass that got the lock. An error status, with nothing written, when the pass lock or the base workspace's lock is
/// not granted (<code>weather pass busy</code>), when the base workspace does not exist yet, or for a fault of ours.
ClassMethod Pass(wait As %Integer, correlationId As %String, Output detail As %DynamicObject) As %Status
{
	Set detail = ""
	If $TLevel > 0 Quit $$$ERROR($$$GeneralError, "the weather pass does not run inside a transaction ($TLEVEL "_$TLevel_")")
	If correlationId = "" Set correlationId = ##class(Contrast.API.Errors).NewCid()
	Set lock = ..#LOCK
	Lock +@lock:wait
	If '$Test Quit $$$ERROR($$$GeneralError, "weather pass busy")
	Set sc = $$$OK, locked = 0
	Try {
		Set source = ##class(Contrast.Weather.Status).SourceInUse()
		Set out = {"source": (source), "added": 0, "opened": [], "ended": []}
		Set readings = "", fetchedAt = ##class(Contrast.Weather.Readings).Now(), document = "", address = ""
		If (source = "fixture") || (source = "live") {
			If source = "fixture" {
				Set fetched = ##class(Contrast.Weather.Fixture).Fetch(.readings, .message, .document, .kind, .address)
			} Else {
				Set fetched = ##class(Contrast.Weather.Live).Fetch(.readings, .message, .kind)
			}
			If $$$ISERR(fetched) {
				Set readings = ""
				Do out.%Set("fetch", "failed")
				Do out.%Set("message", message)
				Do out.%Set("kind", kind)
				Set ^Contrast.Weather("fetchFailed") = $ListBuild(fetchedAt, message, source, kind)
				Do ##class(Contrast.Log).Write("warn", "weather_fetch_failed", "weather fetch failed: "_message, correlationId)
			}
		} ElseIf source '= "off" {
			$$$ThrowStatus($$$ERROR($$$GeneralError, "CONTRAST_WEATHER_SOURCE is not fixture, live or off"))
		}
		If $IsObject(readings) {
			If '##class(Contrast.Workspace).Lock("base", .generation) $$$ThrowStatus($$$ERROR($$$GeneralError, "weather pass busy"))
			Set locked = 1
			If generation = "" $$$ThrowStatus($$$ERROR($$$GeneralError, "the base workspace does not exist yet"))
			TStart
			$$$ThrowOnError(##class(Contrast.Weather.Readings).Store(source, readings, fetchedAt, .added))
			$$$ThrowOnError(##class(Contrast.Weather.Episodes).Derive(source, correlationId, .opened, .ended))
			If $IsObject(document) Do ##class(Contrast.Weather.Fixture).Keep(document, address, fetchedAt)
			TCommit
			Kill ^Contrast.Weather("fetchFailed")
			Do ..Figure(correlationId)
			Do ##class(Contrast.Workspace).Unlock("base")
			Set locked = 0
			Do out.%Set("added", added, "number")
			Do out.%Set("opened", opened)
			Do out.%Set("ended", ended)
		} ElseIf ##class(Contrast.Workspace).Lock("base", .generation) {
			// No readings to store (a failed read, or off): the tile may still be behind the chip, as a live
			// reading grows stale. A busy base workspace leaves it to the next pass.
			Set locked = 1
			If generation '= "" Do ..Figure(correlationId)
			Do ##class(Contrast.Workspace).Unlock("base")
			Set locked = 0
		}
		// The humidity alert of the newest active spell, under the base workspace's lock in its own transaction.
		$$$ThrowOnError(##class(Contrast.Weather.Alert).Raise(correlationId, .decisionIssueId, .raise))
		Do out.%Set("raise", raise)
		Do out.%Set("decisionIssueId", decisionIssueId)
		Set ^Contrast.Weather("reportedAt") = ##class(Contrast.Weather.Readings).Now()
		Do ##class(Contrast.Log).Write("info", "weather_pass", "weather pass: "_source_", "_out.added_" readings added, "_out.opened.%Size()_" opened, alert "_raise, correlationId)
		Set detail = out
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > 0 { TRollback 1 }
	If locked Do ##class(Contrast.Workspace).Unlock("base")
	Lock -@lock
	Quit sc
}

/// Writes the base workspace's humidity figure of its current plan from the readings and episodes now stored
/// (<code>WriteFigure</code> of <class>Contrast.Weather.Status</class>), when it differs from what the header's chip
/// reads (<code>FigureBehind</code>), under the base workspace's lock, which the pass holds, and in a transaction of
/// its own. A base workspace with no plan yet has no figure, and nothing is written. A figure that cannot be written is logged (<code>humidity_figure_not_written</code>) and the pass goes
/// on, since its readings and episodes are already stored; the next publication writes the figure. Answers 1
/// when the figure was written.
ClassMethod Figure(correlationId As %String) As %Boolean [ Private ]
{
	Set written = 0
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = 'base'")
		If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the base workspace's plan was not read: SQLCODE "_rs.%SQLCODE))
		Set planId = $Select(rs.%Next(): rs.currentPlanId, 1: "")
		If planId = "" Quit
		If '##class(Contrast.Weather.Status).FigureBehind("base", planId) Quit
		TStart
		$$$ThrowOnError(##class(Contrast.Weather.Status).WriteFigure("base", planId))
		TCommit
		Set written = 1
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Log).Write("warn", "humidity_figure_not_written", "the board's humidity figure was not written after the weather pass ("_$Extract($System.Status.GetErrorText(ex.AsStatus()), 1, 200)_"); the next publication of the plan writes it", correlationId, "base")
	}
	Quit written
}

}
