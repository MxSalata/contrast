/// Tests of the guards on a decision: what route <code>POST /shortages/{episodeId}/decide</code> refuses, and what an
/// answer from the product's worklist is still allowed to record.
/// <p>The route is run in this process, from the point where its workspace is resolved
/// (<method>Contrast.API.Shortages:Decision</method>), with the request's state set as
/// <method>Contrast.Workspace:Resolve</method> leaves it, so a visitor's workspace can be named on a start that does not
/// serve visitors through the gateway yet. Every test makes its own visitor's workspace with
/// <method>Contrast.Workspace:Create</method>, as the demo makes one, lowers a limit's setting for its time and puts
/// everything back. They run on a demo start and on a local start alike, with <code>CONTRAST_TEST_MODE=1</code>: the
/// limit on a generation's events applies to a visitor's workspace in both modes.</p>
Class Contrast.Test.DecisionGuards Extends %UnitTest.TestCase
{

/// The setting of the limit on a generation's events.
Parameter EVENTSSETTING = "CONTRAST_MAX_EVENTS_PER_GENERATION";

/// The correlation id of the tests' requests.
Parameter CID = "c-guards-test-000000000001";

/// The next attempt of a hand-off the tests leave behind them: no worker pass reaches it.
Parameter PARKED = "2999-12-31 00:00:00";

/// The decide route on a visitor's workspace at its limit on a generation's events: <code>429 quota_exceeded</code>
/// with <code>details.limit</code> <code>events</code> and <code>details.value</code> the setting's value, the
/// <code>Retry-After</code> of a limit that is not daily or hourly, the limit's own sentence, and nothing written: the
/// decision issue still awaiting its decision, the revision as it was, no stored answer for the key, no decision
/// audited, queued or operated. With room for one more event the same request is accepted (<code>202</code>), and the
/// decision's move of the revision is the event counted. An answer from the product's worklist at the limit is still
/// recorded: the limit is counted on the route, never on the worklist's path.
Method TestEventsQuota()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#EVENTSSETTING), ws = ""
	Try {
		Set ws = ..Visitor("ev")
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made by Create") Quit
		Set part = ..ShortPart(ws, .episodeId)
		If '$$$AssertTrue(part '= "", "the visitor's workspace has a shortage that wants a decision") Quit
		Set uid = ##class(Contrast.Shortage).IssueUid(ws, "di-1-"_part_"-1-r1")
		Set id = ..Awaiting(ws, part, episodeId, uid)
		If '$$$AssertTrue(id '= "", "its decision issue awaits a decision") Quit
		Set revision = ..Revision(ws)
		Set body = {"decisionIssueId": (id), "evidenceRevision": 1, "optionId": "ask_dock"}

		// At the limit: refused, and nothing written.
		Do ##class(Contrast.Test.API).PutSetting(..#EVENTSSETTING, revision)
		Set key = ..NewKey(), before = ..Written(ws, id)
		Do ..Decide(ws, episodeId, body, key, .status, .headers, .answer)
		Do $$$AssertEquals(status, 429, "a decision at the limit of events answers 429")
		If $$$AssertTrue($IsObject(answer), "with an error body") {
			Do $$$AssertEquals(answer.code, "quota_exceeded", "quota_exceeded")
			Do $$$AssertEquals(answer.details.%ToJSON(), {"limit": "events", "value": (revision)}.%ToJSON(), "details.limit events and details.value the limit in force")
			Do $$$AssertEquals(answer.details.%GetTypeOf("value"), "number", "the value is a number")
			Do $$$AssertEquals(answer.message, ##class(Contrast.API.Errors).QuotaSentence({"limit": "events"}), "the limit's own sentence")
		}
		Do $$$AssertEquals($Get(headers("RETRY-AFTER")), 300, "Retry-After of a limit that is neither daily nor hourly")
		Do $$$AssertEquals(..Written(ws, id), before, "nothing written: the row, the revision, the key, the audit, the hand-off and the operation as they were")
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Revision(ws), "awaiting_decision "_revision, "the decision still awaited, the revision as it was")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.RequestKey WHERE workspaceId = ? AND ""key"" = ?", ws, key), 0, "the refusal is not stored for its key")

		// The product's worklist answers the same task at the limit: the choice is recorded all the same.
		Set answered = ..Worklist(ws, uid, "A", .state, .moved)
		Do $$$AssertEquals(answered, "go", "an answer from the worklist at the limit is recorded")
		Do $$$AssertEquals(state_" "_moved, "deciding "_(revision + 1), "the row deciding and the revision moved past the limit (rolled back after)")
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Revision(ws), "awaiting_decision "_revision, "the worklist's answer was rolled back")

		// Room for one: the same request with a new key is accepted, and its move of the revision is the event counted.
		Do ##class(Contrast.Test.API).PutSetting(..#EVENTSSETTING, revision + 1)
		Set key = ..NewKey()
		Do ..Decide(ws, episodeId, body, key, .status, .headers, .answer)
		Do ..Park(ws)
		Do $$$AssertEquals(status, 202, "with room for one the decision is accepted")
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Revision(ws), "deciding "_(revision + 1), "the row deciding, the revision one more")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.RequestKey WHERE workspaceId = ? AND ""key"" = ?", ws, key), 1, "the 202 is stored for its key")
		Do ..Decide(ws, episodeId, body, ..NewKey(), .status, .headers, .answer)
		Do $$$AssertEquals(status, 429, "the next decision on the workspace is at the limit again")
	} Catch ex {
		Do $$$AssertFailure("TestEventsQuota raised "_ex.DisplayString())
	}
	Kill ^||Contrast.Request
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	If ws '= "" Do ..Forget(ws)
}

/// The raise's sweep of the marks on the product's status step reads a mark again under the workspace's lock before it
/// removes it: a mark that nothing else will remove (its decision issue superseded, its raise delivered, no completion
/// or cancel waiting) stays while another process holds the workspace's lock, as a close in its transaction does, and
/// the next sweep once the lock is free removes it.
Method TestSweepUnderLock()
{
	Set ws = "t-sweep-"_$Job, uid = "CONTRAST-D-SWEEP"_$Job, mark = ""
	Try {
		Do ..Forget(ws)
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set id = "di-1-PARTSW1-1-r1", now = $ZDateTime($ZTimeStamp, 3, 1, 0)
		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = ws, row.generation = 1, row.id = id, row.subjectKind = "shortage", row.episodeId = "se-1-PARTSW1-1"
		Set row.evidenceRevision = 1, row.route = "api", row.simulated = 0, row.state = "superseded", row.decisionDigest = "test"
		Set row.legalOptions = "A,B,C", row.rulesPick = "ask_dock", row.productIssueUid = uid, row.raisedAt = now, row.correlationId = ..#CID
		$$$ThrowOnError(row.%Save())
		Set handoff = ##class(Contrast.Data.Handoff).%New()
		Set handoff.workspaceId = ws, handoff.generation = 1, handoff.id = "ho-1-1", handoff.kind = "decision_issue_raise"
		Set handoff.state = "delivered", handoff.targetGeneration = 1, handoff.objectType = "decision_issue", handoff.objectId = id
		Set handoff.payload = "{}", handoff.attempts = 1, handoff.nextAttemptAt = ..#PARKED, handoff.createdAt = now
		Set handoff.firstAttemptAt = now, handoff.claimedAt = now, handoff.deliveredAt = now, handoff.correlationId = ..#CID
		$$$ThrowOnError(handoff.%Save())
		Set mark = $ListBuild(ws, handoff.id, now), ^Contrast.StepStarted(uid) = mark

		Job ##class(Contrast.Test.API).HoldLock(ws, 4, $Job)
		If '$$$AssertEquals($System.Event.Wait("", 10), 1, "another process holds the workspace's lock") Quit
		Do ##class(Contrast.Handoff.DecisionIssueRaise).Sweep()
		Do $$$AssertEquals($Get(^Contrast.StepStarted(uid)), mark, "while the lock is held the mark stays")
		Do $$$AssertEquals($System.Event.Wait("", 15), 1, "the other process lets the lock go")
		Do ##class(Contrast.Handoff.DecisionIssueRaise).Sweep()
		Do $$$AssertEquals($Data(^Contrast.StepStarted(uid)), 0, "with the lock free the sweep removes the mark")
	} Catch ex {
		Do $$$AssertFailure("TestSweepUnderLock raised "_ex.DisplayString())
	}
	If $Get(^Contrast.StepStarted(uid)) = mark Kill ^Contrast.StepStarted(uid)
	Do ..Forget(ws)
}

/// Runs the decide route on workspace <var>ws</var> in this process from where its workspace is resolved, with the
/// idempotency key <var>key</var> and the JSON body <var>body</var>, and returns the HTTP status, the headers
/// <code>Retry-After</code>, <code>Location</code> and <code>Idempotency-Replayed</code> by upper-case name, and the
/// parsed answer.
ClassMethod Decide(ws As %String, episodeId As %String, body As %DynamicObject, key As %String, Output status As %Integer, Output headers, Output answer As %DynamicObject)
{
	Kill headers
	Set status = "", answer = ""
	Set path = "/contrast/api/v1/shortages/"_episodeId_"/decide", text = body.%ToJSON()
	Do ##class(Contrast.Test.API).Prepare("POST", path, "", $ListBuild("X-Contrast-Request", "1", "Idempotency-Key", key, "Content-Type", "application/json"), text)
	Set generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Kill ^||Contrast.Request
	Set ^||Contrast.Request("cid") = ..#CID, ^||Contrast.Request("workspaceId") = ws
	Set ^||Contrast.Request("generation") = generation, ^||Contrast.Request("carried") = generation
	Set ^||Contrast.Request("key") = key, ^||Contrast.Request("requestHash") = $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHAHash(256, "POST "_path_" "_text)), "L")
	Do ##class(Contrast.Test.API).Begin(.io, .file)
	Try {
		Set sc = ##class(Contrast.API.Shortages).Decision(..Ws(ws), episodeId, ##class(%DynamicObject).%FromJSON(text))
	} Catch ex {
		Set failure = ex.DisplayString()
	}
	Set out = ##class(Contrast.Test.API).End(io, file)
	If $Data(failure) Throw ##class(%Exception.General).%New("the decide route raised "_failure)
	Set status = +%response.Status, answer = ##class(Contrast.Test.API).Parse(out)
	For name = "Retry-After", "Location", "Idempotency-Replayed" { Set headers($ZConvert(name, "U")) = %response.GetHeader(name) }
	Kill ^||Contrast.Request
}

/// The workspace <var>ws</var> as <method>Contrast.Workspace:Resolve</method> gives it to a route, read from its row.
ClassMethod Ws(ws As %String) As %DynamicObject
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT kind, scenario, state, generation, revision FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Quit:'rs.%Next() ""
	Set w = {"workspaceId": (ws), "kind": (rs.kind), "scenario": (rs.scenario), "state": (rs.state), "readOnly": false}
	Do w.%Set("generation", rs.generation, "number"), w.%Set("revision", rs.revision, "number")
	Quit w
}

/// The worklist's answer <var>letter</var> to issue <var>uid</var>'s task, as the analysis process delivers it, under
/// the workspace's lock and in a transaction the test rolls back: returns the callback's answer, with the row's state
/// and the workspace's revision read inside the transaction.
ClassMethod Worklist(ws As %String, uid As %String, letter As %String, Output state As %String, Output revision As %Integer) As %String
{
	Set state = "", revision = "", answer = ""
	Quit:'##class(Contrast.Workspace).Lock(ws) "not locked"
	Try {
		TStart
		Set answer = ##class(Contrast.Shortage).DecisionCompleted(uid, letter)
		Set state = ..Value("SELECT state FROM Contrast_Data.DecisionIssue WHERE productIssueUid = ?", uid)
		Set revision = ..Revision(ws)
	} Catch ex {
		Set answer = "raised "_ex.DisplayString()
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit answer
}

/// A visitor's workspace <code>v-&lt;visitorId&gt;-friday</code> made by <method>Contrast.Workspace:Create</method> as
/// the demo makes one, under its lock and in its own transaction, for a visitor of this process named by <var>tag</var>;
/// returns its id, or "" when it could not be made.
ClassMethod Visitor(tag As %String) As %String
{
	Set visitorId = "g"_tag_$Job, ws = "v-"_visitorId_"-friday"
	Do ..Forget(ws)
	Quit:'##class(Contrast.Workspace).Lock(ws) ""
	Set sc = $$$OK
	Try {
		TStart
		Set sc = ##class(Contrast.Workspace).Create(ws, "visitor", "friday", ##class(Contrast.Stage.Workspace).Settings(), visitorId, ..#CID, "visitor", .planId, .step)
		If $$$ISOK(sc) TCommit
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit $Select($$$ISOK(sc): ws, 1: "")
}

/// The part of the first open episode of <var>ws</var> that wants a decision at evidence revision 1 and has no decision
/// issue yet, with the episode's id; "" when there is none.
ClassMethod ShortPart(ws As %String, Output episodeId As %String) As %String
{
	Set episodeId = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 id, partId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND state = 'decision_required' AND evidenceRevision = 1 AND lastDecisionIssueId IS NULL ORDER BY partId", ws)
	Quit:'rs.%Next() ""
	Set episodeId = rs.id
	Quit rs.partId
}

/// A decision issue of episode <var>episodeId</var> (part <var>part</var>) of <var>ws</var> awaiting its decision on
/// the issue API's route, with product issue <var>uid</var> and the options A, B and C, made the episode's current
/// one; returns its id, or "".
ClassMethod Awaiting(ws As %String, part As %String, episodeId As %String, uid As %String) As %String
{
	Set n = $Piece(episodeId, "-", $Length(episodeId, "-")), id = "di-1-"_part_"-"_n_"-r1", operationId = ""
	Quit:'##class(Contrast.Workspace).Lock(ws) ""
	Try {
		TStart
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(ws, 1, .operationId, "analysis", "decision_issue", id, "succeeded", ..#CID))
		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = ws, row.generation = 1, row.id = id, row.subjectKind = "shortage", row.episodeId = episodeId
		Set row.evidenceRevision = 1, row.route = "api", row.simulated = 0, row.state = "awaiting_decision"
		Set row.decisionDigest = "test", row.legalOptions = "A,B,C", row.rulesPick = "ask_dock", row.productIssueUid = uid
		Set row.analysisOperationId = operationId, row.raisedAt = $ZDateTime($ZTimeStamp, 3, 1, 0), row.correlationId = ..#CID
		$$$ThrowOnError(row.%Save())
		Set up = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.ShortageEpisode SET lastDecisionIssueId = ? WHERE workspaceId = ? AND id = ?", id, ws, episodeId)
		If up.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(up.%SQLCODE, up.%Message)
		TCommit
	} Catch ex {
		Set id = ""
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit id
}

/// What a refused decision must leave as it was in <var>ws</var>: the row's state and choice, the revision, and the
/// counts of stored answers, <code>decision_recorded</code> audits, <code>decision_complete</code> hand-offs and
/// decision operations.
ClassMethod Written(ws As %String, id As %String) As %String
{
	Set out = ..Col(ws, id, "state")_"|"_..Col(ws, id, "selectedOption")_"|"_..Revision(ws)
	Set out = out_"|"_..Value("SELECT COUNT(*) FROM Contrast_Data.RequestKey WHERE workspaceId = ?", ws)
	Set out = out_"|"_..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'decision_recorded'", ws)
	Set out = out_"|"_..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_complete'", ws)
	Quit out_"|"_..Value("SELECT COUNT(*) FROM Contrast_Data.Operation WHERE workspaceId = ? AND kind = 'decision'", ws)
}

/// Moves every queued hand-off of <var>ws</var> past any worker pass, so the decision a test made is never sent to the
/// product before the test removes it.
ClassMethod Park(ws As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE workspaceId = ? AND state = 'queued'", ..#PARKED, ws)
}

/// The revision of workspace <var>ws</var>.
ClassMethod Revision(ws As %String) As %Integer
{
	Quit +..Value("SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", ws)
}

/// Column <var>column</var> of decision issue <var>id</var> of <var>ws</var>.
ClassMethod Col(ws As %String, id As %String, column As %String) As %String
{
	Quit ..Value("SELECT "_column_" FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, id)
}

/// The first column of the first row <var>sql</var> answers with <var>args</var>, "" when none.
ClassMethod Value(sql As %String, args...) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// A new idempotency key: a version 4 UUID in lower case.
ClassMethod NewKey() As %String
{
	Set hex = $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(16)), "L")
	Quit $Extract(hex, 1, 8)_"-"_$Extract(hex, 9, 12)_"-4"_$Extract(hex, 14, 16)_"-a"_$Extract(hex, 18, 20)_"-"_$Extract(hex, 21, 32)
}

/// Removes a test's workspace and every row and cache entry written for it.
ClassMethod Forget(ws As %String)
{
	For table = "AiRecord", "AuditEvent", "BoardFigure", "DecisionIssue", "ExposureEpisode", "Handoff", "LotEligibility", "Operation", "PackingTask", "PlanLine", "PlanRun", "Preview", "Receipt", "ReceiptLine", "Release", "RequestKey", "Reservation", "ShortageEpisode", "ShortageState" {
		Do ##class(Contrast.Test.API).Delete(table, ws)
	}
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
	Kill ^Contrast.Seq(ws), ^Contrast.Effect(ws), ^Contrast.ProductRecord(ws), ^Contrast.OrderRelease(ws)
}

}
