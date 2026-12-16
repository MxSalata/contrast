/// The hand-off that writes the warehouse location's <code>contrastHumidityAlert</code> on its product record as the
/// base workspace's humidity issues want it, rebuilds the cube <code>ContrastHumidityLocation</code> that the product's
/// damp spell KPI reads, and forces the product's issue check for that KPI.
/// <p>A sync carries no value: each run writes what the rows want when it runs (<method>Contrast.Weather.Alert.Wanted</method>),
/// true while a humidity issue of the base generation is neither decided nor cancelled, false otherwise. A sync that
/// clears the flag waits (<code>not_yet</code>) while a cancel of a humidity issue of the generation is still queued
/// or running, so the product never closes on its own an issue our cancel is about to close. The record is written
/// only when it reads another value, so a second run writes nothing.</p>
/// <p>When the rebuild fails while the readiness check <code>bi</code> is not passing, the sync is done all the same:
/// it says so in its row's <code>lastError</code> and leaves a durable mark, and <method>QueueRebuild</method> queues
/// one sync once check <code>bi</code> passes. A rebuild that fails while check <code>bi</code> passes fails the
/// attempt.</p>
/// <p>While the flag is set for an issue still waiting for the product's KPI to raise it, the run looks for the
/// location's damp spell issues. When the product holds only closed ones, it raises no new one, so the decision issue
/// moves to the issue API's route (<method>Contrast.Weather.Alert.ToIssueApi</method>).</p>
/// <p>A 500 whose message names the product's <code>GetIssueById</code> answers "not yet", and the worker bounds it
/// at 120 seconds from the first one; any other 500 fails the attempt with the product's message.</p>
Class Contrast.Handoff.HumidityFlagSync [ Abstract ]
{

/// The attribute on the location's product record.
Parameter ATTRIBUTE = "contrastHumidityAlert";

/// The cube the product's damp spell KPI reads the attribute from.
Parameter CUBE = "ContrastHumidityLocation";

/// The product's issue KPI of a damp spell.
Parameter KPI = "ContrastDampSpell";

/// Runs the hand-off <var>handoff</var>, whose object is a location. Answers <code>done</code>, <code>not_yet</code>,
/// <code>failed</code> (with <var>message</var> saying why in one sentence) or <code>cancelled</code> when the
/// hand-off's generation has ended. <var>productRef</var> is the location id.
ClassMethod Run(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String
{
	Set productRef = "", message = ""
	Set ws = handoff.workspaceId, location = handoff.objectId, cid = handoff.correlationId
	Set workspace = ##class(Contrast.Handoff.DecisionIssueRaise).Fresh(##class(Contrast.Data.Workspace).KeyIdxOpen(ws, 0))
	If '$IsObject(workspace) || (workspace.kind '= "base") {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Workspace "_ws_" is not the base workspace, so it writes no flag on the product's records")
		Quit "failed"
	}
	Set productRef = location, generation = workspace.generation
	Set wanted = ##class(Contrast.Weather.Alert).WantedIn(ws, generation, location)
	If 'wanted && ..Waits(ws, generation) {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The humidity flag of "_location_" is cleared once no cancel of a humidity issue is pending")
		Quit "not_yet"
	}

	// 1. The record, written only when it reads another value.
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set sc = ##class(Contrast.Product.Attributes).SetFlag("locations", location, ..#ATTRIBUTE, wanted, cid, .code, .text)
	If $$$ISERR(sc) Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product did not answer the write of "_..#ATTRIBUTE_" on "_location_" ("_text_")") Quit "failed"
	If text '= "" {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The flag "_..#ATTRIBUTE_" of "_location_" was not set to "_$Select(wanted: "true", 1: "false")_" ("_text_")")
		Quit "failed"
	}

	// 2. The cube, rebuilt after every sync: the rebuild is safe to repeat, and a run after a lost record repeats it.
	If ..Rebuild(.why) {
		Kill ^Contrast.CubeRebuild(..#CUBE, location)
	} Else {
		Quit ..Skipped(handoff, location, why, ##class(Contrast.Handoff.DecisionFlagSync).BiPasses(), .message)
	}

	// 3. The product's issue check for the damp spell KPI, when it is posted, so a set flag becomes an issue at once.
	If ##class(Contrast.Product.Kpi).IsPosted(..#KPI) {
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Set sc = ##class(Contrast.Product.Kpi).ForceIssueCheck(..#KPI, cid, .code, .text, .counts)
		If $$$ISERR(sc) Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product did not answer the issue check of "_..#KPI_" ("_text_")") Quit "failed"
		If (code < 200) || (code > 299) Quit ..Answer(code, text, "the issue check of "_..#KPI, .message)
	}

	// 4. An issue still waiting for the KPI: the location's damp spell issues, whatever their status.
	Set waiting = $Select(wanted: ..WaitingForKpi(ws, generation), 1: "")
	If waiting '= "" {
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Set sc = ##class(Contrast.Product.Issues).FindKpiIssues("Location", location, cid, .code, .text, .issues)
		If $$$ISERR(sc) Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product did not answer the search of "_location_"'s damp spell issues ("_text_")") Quit "failed"
		If code '= 200 Quit ..Answer(code, text, "the search of "_location_"'s damp spell issues", .message)
		Set closed = ..OnlyClosed(issues)
		If closed '= "" {
			Set sc = ##class(Contrast.Weather.Alert).ToIssueApi(ws, waiting, closed, cid, .outcome)
			If $$$ISERR(sc) Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Humidity decision issue "_waiting_" was not moved to the issue API ("_##class(Contrast.Handoff.DecisionIssueRaise).ErrorText(sc)_")") Quit "failed"
			If outcome = "busy" {
				Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Humidity decision issue "_waiting_" moves to the issue API once the base workspace is free")
				Quit "not_yet"
			}
		}
	}
	Quit "done"
}

/// What a run answers after the product answered <var>what</var> with HTTP status <var>code</var> other than 2xx and
/// <var>text</var>, the product's message: <code>not_yet</code> on the 500 of an issue whose analysis is running
/// (<method>Contrast.Handoff.DecisionIssueRaise.AnalysisRunning</method>), otherwise <code>failed</code>; either way
/// <var>message</var> holds the product's answer.
ClassMethod Answer(code As %Integer, text As %String, what As %String, Output message As %String) As %String
{
	If ##class(Contrast.Handoff.DecisionIssueRaise).AnalysisRunning(code, text) {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product's analysis of an issue was still running at "_what_" ("_text_")")
		Quit "not_yet"
	}
	Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product answered "_what_" with "_text)
	Quit "failed"
}

/// What a run answers when the rebuild of the cube failed with <var>why</var> after <var>location</var>'s flag was
/// written: <code>failed</code>, with <var>message</var> saying why, while readiness check <code>bi</code> passes
/// (<var>bi</var> 1); otherwise <code>done</code>, with the rebuild marked as pending, the row's <code>lastError</code>
/// saying so and one warning line. Nothing is queued here: <method>QueueRebuild</method> queues the sync that rebuilds
/// the cube once check <code>bi</code> passes.
ClassMethod Skipped(handoff As Contrast.Data.Handoff, location As %String, why As %String, bi As %Boolean, Output message As %String) As %String
{
	Set message = ""
	If bi {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The cube "_..#CUBE_" was not rebuilt after "_location_"'s flag was written ("_why_")")
		Quit "failed"
	}
	// Without the cube the KPI reads nothing new, so the check and the search wait for the sync queued once check bi passes.
	Set ^Contrast.CubeRebuild(..#CUBE, location) = $ZDateTime($ZTimeStamp, 3, 1, 0)
	Do ..Note(handoff, ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The humidity flag of "_location_" is written, but the cube "_..#CUBE_" was not rebuilt ("_why_") and readiness check bi is not passing, so the rebuild is marked as pending until check bi passes"))
	Do ##class(Contrast.Log).Write("warn", "cube_rebuild_skipped", location_" "_..#CUBE_" not rebuilt while check bi is not passing ("_why_")", handoff.correlationId, handoff.workspaceId, handoff.generation)
	Quit "done"
}

/// The uid of the first of <var>issues</var> (<code>[{uid, status}]</code>) when every one of them reads
/// <code>closed</code>; "" when any is not closed, or there are none.
ClassMethod OnlyClosed(issues As %DynamicArray) As %String
{
	If '$IsObject(issues) || (issues.%Size() = 0) Quit ""
	Set first = "", iterator = issues.%GetIterator()
	While iterator.%GetNext(, .issue) {
		If issue.status '= "closed" Return ""
		If first = "" Set first = issue.uid
	}
	Quit first
}

/// Queues one flag sync for each location whose rebuild was skipped, once readiness check <code>bi</code> passes, and
/// removes the marks; the sync rebuilds the cube. Each sync is written under the base workspace's lock, in a
/// transaction of its own. Answers OK when nothing is marked or check <code>bi</code> does not pass yet. <var>bi</var>
/// says whether check <code>bi</code> passes; "" asks the check now.
ClassMethod QueueRebuild(bi As %String = "") As %Status
{
	If $Data(^Contrast.CubeRebuild(..#CUBE)) < 10 Quit $$$OK
	If bi = "" Set bi = ##class(Contrast.Handoff.DecisionFlagSync).BiPasses()
	If 'bi Quit $$$OK
	Set sc = $$$OK, location = ""
	For {
		Set location = $Order(^Contrast.CubeRebuild(..#CUBE, location))
		Quit:location=""
		If '##class(Contrast.Workspace).Lock("base", .generation) Set sc = ##class(Contrast.Engine).Error("workspace_busy") Quit
		Try {
			TStart
			Do ##class(Contrast.Handoff).Enqueue("base", generation, "humidity_flag_sync", "product_location", location, {}, ##class(Contrast.API.Errors).NewCid())
			Kill ^Contrast.CubeRebuild(..#CUBE, location)
			TCommit
		} Catch ex {
			While $TLevel > 0 { TRollback 1 }
			Set sc = ex.AsStatus()
		}
		Do ##class(Contrast.Workspace).Unlock("base")
		Quit:$$$ISERR(sc)
	}
	Quit sc
}

/// 1 while a cancel of a humidity decision issue of <var>workspaceId</var> in <var>generation</var> is queued or
/// running: the flag may not be cleared before it is delivered.
ClassMethod Waits(workspaceId As %String, generation As %Integer) As %Boolean [ Private ]
{
	Set sql = "SELECT COUNT(*) FROM Contrast_Data.Handoff h, Contrast_Data.DecisionIssue d WHERE d.workspaceId = h.workspaceId AND d.id = h.objectId"
	Set sql = sql_" AND h.workspaceId = ? AND d.generation = ? AND d.subjectKind = 'humidity' AND h.kind = 'decision_task_cancel' AND h.objectType = 'decision_issue' AND h.state IN ('queued', 'running')"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, workspaceId, generation)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit rs.%Next() && (rs.%GetData(1) > 0)
}

/// The id of the humidity decision issue of <var>workspaceId</var> in <var>generation</var> that is
/// <code>raising</code> by route <code>kpi</code> with no product issue yet, "" when there is none.
ClassMethod WaitingForKpi(workspaceId As %String, generation As %Integer) As %String [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 id FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND generation = ? AND subjectKind = 'humidity' AND state = 'raising' AND route = 'kpi' AND productIssueUid IS NULL ORDER BY raisedAt", workspaceId, generation)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// Rebuilds the cube, outside any transaction. Returns 1 when it was built, else 0 with <var>why</var> naming the
/// error by its code.
ClassMethod Rebuild(Output why As %String) As %Boolean [ Private ]
{
	Set why = ""
	Try {
		Set sc = ##class(%DeepSee.Utils).%BuildCube(..#CUBE, 0, 0)
		If $$$ISERR(sc) Set why = "error "_$Extract($System.Status.GetErrorCodes(sc), 1, 40)
	} Catch ex {
		Set why = ##class(Contrast.BS.HandoffWorker).Cause(ex)
	}
	Quit why = ""
}

/// Keeps <var>text</var> in the hand-off row's <code>lastError</code>, where a reader of a delivered row finds why
/// part of its work waits.
ClassMethod Note(handoff As Contrast.Data.Handoff, text As %String) [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET lastError = ? WHERE workspaceId = ? AND id = ?", $Extract(text, 1, 500), handoff.workspaceId, handoff.id)
	If rs.%SQLCODE < 0 Do ##class(Contrast.Log).Write("warn", "handoff_note_unwritten", handoff.id_": its note was not written (SQLCODE "_rs.%SQLCODE_")", handoff.correlationId, handoff.workspaceId, handoff.generation)
}

}
