/// Instance tests of the audit trail: one correlation id follows the judge's route from the first read to the packing
/// task, and the audit list pages through every event once.
/// <p><method>TestJudgeRoute</method> runs on a fresh first start in test mode, in the base workspace, and on a demo
/// start in test mode with the fixture's visitors (<parameter>VISITORS</parameter>), in the first visitor's workspace.
/// It sends the route's requests through the gateway as the page sends them, every one with the header
/// <code>X-Correlation-Id</code> <parameter>CID</parameter>, and waits for the hand-off worker on its own interval to
/// hand the decision and the packing task to the product. It changes the workspace (a decision and a release), so it
/// needs its fixture to itself.</p>
Class Contrast.Test.Audit Extends %UnitTest.TestCase
{

/// The correlation id every request of the route carries.
Parameter CID = "judge-route-0001";

/// Where the fixture with visitors leaves them: <code>{"visitors": [{"workspaceId", "cookies": [{"name",
/// "value"}]}, ...]}</code>, the first visitor first.
Parameter VISITORS = "/tmp/contrast-fixture/visitors.json";

/// The name of the visitor's cookie.
Parameter COOKIE = "contrast_visitor";

/// Where the harness copies the reference's figures.
Parameter EXTRAS = "/tmp/contrast-reference/extras.json";

/// The part whose shortage the route decides.
Parameter PART = "PART001";

/// The option the route decides: "Ask the dock".
Parameter OPTION = "ask_dock";

/// The longest one step of the product's or the worker's is waited for, in seconds.
Parameter WAIT = 180;

/// The size of a page of the audit list as the test reads it, small so the list takes several pages.
Parameter PAGE = 5;

/// AC-64: the judge's route with one correlation id. On F1, once the first plan's decision issue awaits its decision,
/// the route reads the board, the demonstration order's evidence and the shortage, decides "Ask the dock" and reads
/// the decision's operation, previews and approves the orders due now and reads the release, every request with
/// <code>X-Correlation-Id: judge-route-0001</code>; one request refused on the way (the same decision again) shows the
/// id in an error. On F5 the first visitor runs the same route in its workspace, with the analysis it asks for before
/// the decision. Once the worker has handed the decision and the packing task to the product, it checks that:
/// <ul>
/// <li>every answer carries the id in its header, and the error in its body as well;</li>
/// <li>the id is on the decision's operation, its <code>decision_complete</code> hand-off, the release, the plan the
/// release published and every hand-off the release queued, and on the audit events of all of these
/// (<code>decision_recorded</code>, <code>release_approved</code>, the plan's <code>plan_published</code> and one
/// <code>handoff_delivered</code> for each delivered hand-off);</li>
/// <li>on F1 the decision issue row, its analysis operation and its AI record carry the first plan publication's id,
/// as they were written before the run; on F5 the analysis wrote them, so they carry the run's id;</li>
/// <li>the audit holds, in order, <code>plan_published</code>, <code>shortage_opened</code>,
/// <code>decision_issue_raised</code> and <code>analysis_completed</code> (with the first plan's id on F1, the
/// last two with the run's on F5), then <code>decision_recorded</code>, <code>release_approved</code> and
/// <code>handoff_delivered</code> with the run's;</li>
/// <li><code>GET /audit</code> read page by page returns every event of the generation once.</li>
/// </ul>
Method TestJudgeRoute()
{
	Try {
		Quit:'..Where(.ws, .visitor)
		Set cid = ..#CID, part = ..#PART, generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ws)
		Set episode = "se-"_generation_"-"_part_"-1"
		Set firstPlan = ..Value("SELECT TOP 1 id FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND generation = ? ORDER BY planRevision", ws, generation)
		Set firstCid = ..Col("PlanRun", ws, firstPlan, "correlationId")
		Quit:'$$$AssertTrue(firstCid '= "", "the first plan "_firstPlan_" of "_ws_" carries a correlation id ("_firstCid_")")
		Do $$$AssertNotEquals(firstCid, cid, "the first plan was published before the run")
		Set extras = ##class(Contrast.Test.Loop).Extras()
		Quit:'$$$AssertTrue($IsObject(extras), "the reference's figures are at "_..#EXTRAS)
		Set order = extras.demonstrationOrder.orderId
		If '$IsObject(visitor) {
			// The first plan's decision issue is the product's to analyse before the judge opens the shortage.
			Set issue = ..Col("ShortageEpisode", ws, episode, "lastDecisionIssueId")
			Set row = ##class(Contrast.Test.Loop).AwaitAnalysis(ws, issue, .deadline, .waited)
			Quit:'$$$AssertEquals(row.state, "awaiting_decision", issue_" awaits its decision before the run")
		}
		Set began = +..Value("SELECT MAX(seq) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND generation = ?", ws, generation)
		Kill ^||Contrast.Test.Audit

		// The route.
		Quit:'..Send(visitor, generation, "GET", "/board", "", 200, .answer, "the board")
		Quit:'..Send(visitor, generation, "GET", "/orders/"_order_"/evidence", "", 200, .answer, "the evidence of "_$Extract(order, 1, 8))
		Quit:'..Send(visitor, generation, "GET", "/shortages/"_episode, "", 200, .answer, "the shortage "_episode)
		If $IsObject(visitor) {
			Quit:'..Send(visitor, generation, "POST", "/shortages/"_episode_"/analyse", {}, 202, .answer, "the analysis of "_episode)
			Set issue = ..Value("SELECT TOP 1 id FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND episodeId = ? ORDER BY raisedAt DESC, %ID DESC", ws, episode)
			Quit:'$$$AssertTrue(issue '= "", "the analysis wrote a decision issue")
			Do $$$AssertEquals(..Col("DecisionIssue", ws, issue, "analysisOperationId"), answer.operation.operationId, "its analysis is the operation answered")
			Set row = ##class(Contrast.Test.Loop).AwaitAnalysis(ws, issue, .deadline, .waited)
			Quit:'$$$AssertEquals(row.state, "awaiting_decision", issue_" awaits its decision")
		}
		Set body = {"decisionIssueId": (issue), "optionId": (..#OPTION)}
		Do body.%Set("evidenceRevision", +..Col("DecisionIssue", ws, issue, "evidenceRevision"), "number")
		Quit:'..Send(visitor, generation, "POST", "/shortages/"_episode_"/decide", body, 202, .answer, "Ask the dock")
		Set decision = answer.operation.operationId
		Quit:'..Send(visitor, generation, "GET", "/operations/"_decision, "", 200, .answer, "the decision's operation")
		If ..Send(visitor, generation, "POST", "/shortages/"_episode_"/decide", body, 409, .answer, "the same decision again") {
			Do $$$AssertEquals(answer.code, "already_decided", "the same decision again is refused as already decided")
			Do $$$AssertEquals(answer.correlationId, cid, "the error carries the run's id in its body")
		}
		Quit:'..Send(visitor, generation, "POST", "/releases/preview", {"selection": "due_now"}, 200, .preview, "the review of today's release")
		Quit:'..Send(visitor, generation, "POST", "/releases", {"previewToken": (preview.previewToken)}, 201, .answer, "the approval")
		Set release = answer.release.releaseId, task = answer.release.packingTask.packingTaskId
		Quit:'..Send(visitor, generation, "GET", "/releases/"_release, "", 200, .answer, "the release for its packing list")
		Do $$$AssertEquals($Get(^||Contrast.Test.Audit("other")), "", "every answer carries the run's id in its header")

		// After the worker.
		Set complete = ##class(Contrast.Test.Loop).HandoffOf(ws, "decision_complete", issue, 1)
		Quit:'$$$AssertTrue(complete '= "", "the decision queued its decision_complete")
		Do $$$AssertEquals(##class(Contrast.Test.Loop).AwaitHandoff(ws, complete), "delivered", "the decision_complete "_complete_" is delivered")
		Set queued = ..Queued(ws, generation, cid, complete, .kinds)
		Do $$$AssertEquals(..AwaitDelivered(ws, cid), "", "every hand-off of the run is delivered")
		If '$IsObject(visitor) {
			Do $$$AssertTrue($ListFind(kinds, "packing_task_create") > 0, "the release queued its packing task's create hand-off ("_$ListToString(kinds)_")")
			Do $$$AssertTrue($ListFind(kinds, "reservation_mirror") > 0, "and the mirror of its reservations ("_$ListToString(kinds)_")")
		}

		// The run's id on what the run wrote.
		Do $$$AssertEquals(..Col("Operation", ws, decision, "correlationId"), cid, "the decision's operation "_decision_" carries it")
		Do $$$AssertEquals(..Col("Handoff", ws, complete, "correlationId"), cid, "its decision_complete carries it")
		Do $$$AssertEquals(..Col("Release", ws, release, "correlationId"), cid, "the release "_release_" carries it")
		Set plan = ..Col("Release", ws, release, "planIdAfter")
		Do $$$AssertEquals(..Col("PlanRun", ws, plan, "correlationId"), cid, "the plan "_plan_" the release published carries it")
		Do $$$AssertEquals(..Col("PackingTask", ws, task, "releaseId"), release, "the packing task "_task_" is the release's")
		Do $$$AssertEquals(..NotCarrying(ws, generation, release, task, cid), "", "every hand-off the release queued carries it")
		Do $$$AssertEquals(..Audits(ws, "decision_recorded", issue, cid), 1, "decision_recorded of "_issue_" carries it")
		Do $$$AssertEquals(..Audits(ws, "release_approved", release, cid), 1, "release_approved of "_release_" carries it")
		Do $$$AssertEquals(..Audits(ws, "plan_published", plan, cid), 1, "plan_published of "_plan_" carries it")
		Do $$$AssertEquals(..Undelivered(ws, cid), "", "each hand-off of the run delivered has its handoff_delivered with it")

		// What was written before the run, or by the visitor's analysis.
		Set want = $Select($IsObject(visitor): cid, 1: firstCid), when = $Select($IsObject(visitor): "the run's analysis", 1: "the first plan's publication")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, issue, "correlationId"), want, "the decision issue "_issue_" carries the id of "_when)
		Set analysis = ..Col("DecisionIssue", ws, issue, "analysisOperationId"), ai = ..Col("DecisionIssue", ws, issue, "aiRecordId")
		Do $$$AssertEquals(..Col("Operation", ws, analysis, "correlationId"), want, "its analysis operation "_analysis_" carries the id of "_when)
		If $$$AssertTrue(ai '= "", "it has an AI record") {
			Do $$$AssertEquals(..Col("AiRecord", ws, ai, "correlationId"), want, "its AI record "_ai_" carries the id of "_when)
		}

		// The audit's order.
		Set expected = $ListBuild($ListBuild("plan_published", firstCid, firstPlan), $ListBuild("shortage_opened", firstCid, episode))
		Set expected = expected_$ListBuild($ListBuild("decision_issue_raised", want, issue), $ListBuild("analysis_completed", want, issue))
		Set expected = expected_$ListBuild($ListBuild("decision_recorded", cid, issue), $ListBuild("release_approved", cid, release), $ListBuild("handoff_delivered", cid, ""))
		Do $$$AssertEquals(..InOrder(ws, generation, expected), "", "the audit holds the route's events in order")
		Do $$$AssertTrue(..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND generation = ? AND seq > ? AND correlationId = ?", ws, generation, began, cid) > 0, "the run wrote audit events with its id")

		// The audit list, page by page.
		Do ..AssertPages(visitor, ws, generation)
	} Catch ex {
		Do $$$AssertFailure("TestJudgeRoute raised "_ex.DisplayString())
	}
}

/// The workspace of the run: the first visitor's on a fixture with visitors (<var>visitor</var> then holds its
/// <code>workspaceId</code> and <code>token</code>), the base workspace otherwise (<var>visitor</var> "").
/// Fails and returns 0 when the visitors' file cannot be read or a visitor's start is not a demo start.
Method Where(Output ws As %String, Output visitor As %DynamicObject) As %Boolean
{
	Set ws = "base", visitor = ""
	Quit:'##class(%File).Exists(..#VISITORS) 1
	Do ##class(Contrast.Test.Release).Ready("data,python,plan", 30)
	Set file = ##class(Contrast.Test.Visitors).Json(..#VISITORS)
	Quit:'$$$AssertTrue($IsObject(file) && $IsObject(file.visitors) && (file.visitors.%Size() >= 1), ..#VISITORS_" holds a visitor") 0
	Quit:'$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_DEMO"), "1", "a fixture with visitors is a demo start") 0
	Set entry = file.visitors.%Get(0), token = ""
	Set iter = entry.cookies.%GetIterator()
	While iter.%GetNext(, .cookie) { If cookie.name = ..#COOKIE Set token = cookie.value }
	Set visitor = {"workspaceId": (entry.workspaceId), "token": (token)}, ws = entry.workspaceId
	Do $$$LogMessage("the route runs as the fixture's first visitor, in "_ws)
	Quit $$$AssertTrue(token '= "", "the first visitor has its cookie")
}

/// Sends one request of the route through the gateway with the run's correlation id, the workspace's generation, a
/// new key and the change marker for a change, and the visitor's cookie on a fixture with visitors. Asserts the status
/// <var>want</var> and returns 1 then, with the answer parsed. An answer whose header carries another id is noted
/// for the test's one assertion on it.
Method Send(visitor As %DynamicObject, generation As %Integer, method As %String, path As %String, body, want As %Integer, Output answer As %DynamicObject, name As %String) As %Boolean
{
	Kill extra
	Set extra("X-Correlation-Id") = ..#CID, extra("X-Contrast-Generation") = generation
	If $IsObject(visitor) Set extra("Cookie") = ..#COOKIE_"="_visitor.token
	Set key = $Select(method = "POST": ##class(Contrast.Test.Release).NewKey(), 1: "")
	Set status = ##class(Contrast.Test.Release).Http(method, path, body, key, .extra, .answer, .headers, .text)
	Set sent = $Get(headers("X-CORRELATION-ID"))
	If sent '= ..#CID Set ^||Contrast.Test.Audit("other") = $Get(^||Contrast.Test.Audit("other"))_" "_method_" "_path_" answered "_sent
	Quit $$$AssertEquals(status, want, name_": "_method_" "_path_" answers "_want_$Select(status = want: "", 1: " ("_$Extract(text, 1, 300)_")"))
}

/// The hand-offs of workspace <var>ws</var> in <var>generation</var> written under correlation id <var>cid</var>, other
/// than <var>complete</var>, with their kinds, each once, in <var>kinds</var>.
ClassMethod Queued(ws As %String, generation As %Integer, cid As %String, complete As %String, Output kinds As %List) As %Integer
{
	Set kinds = "", n = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, kind FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation = ? AND correlationId = ? AND id <> ?", ws, generation, cid, complete)
	While rs.%Next() {
		Set n = n + 1
		If '$ListFind(kinds, rs.kind) Set kinds = kinds_$ListBuild(rs.kind)
	}
	Quit n
}

/// Waits, at most <parameter>WAIT</parameter> seconds, until no hand-off of <var>ws</var> under correlation id
/// <var>cid</var> is queued, running or failed; returns those still not delivered as "id kind state", "" when none.
ClassMethod AwaitDelivered(ws As %String, cid As %String) As %String
{
	Set deadline = $ZHorolog + ..#WAIT
	For {
		Set left = ""
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, kind, state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND correlationId = ? AND state IN ('queued', 'running', 'failed')", ws, cid)
		While rs.%Next() { Set left = left_$Select(left = "": "", 1: ", ")_rs.id_" "_rs.kind_" "_rs.state }
		Quit:left=""
		Quit:$ZHorolog>=deadline
		Hang 1
	}
	Quit left
}

/// The hand-offs written in the release's own transaction, those of its packing task and of the product lots it
/// reserved, that do not carry <var>cid</var>, as "id kind correlationId"; "" when every one does. They are the
/// hand-offs of the generation written from the release's approval on, other than the decision kinds and the
/// humidity's, whose rows the product's loop and the weather service write under their own ids.
ClassMethod NotCarrying(ws As %String, generation As %Integer, release As %String, task As %String, cid As %String) As %String
{
	Set approved = ..Col("Release", ws, release, "approvedAt"), out = ""
	Set sql = "SELECT id, kind, objectId, correlationId FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation = ? AND createdAt >= ? AND kind IN ('packing_task_create', 'reservation_mirror')"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, ws, generation, approved)
	While rs.%Next() {
		If (rs.kind = "packing_task_create") && (rs.objectId '= task) Continue
		If rs.correlationId '= cid Set out = out_$Select(out = "": "", 1: ", ")_rs.id_" "_rs.kind_" "_rs.correlationId
	}
	Quit out
}

/// The delivered hand-offs of <var>ws</var> under correlation id <var>cid</var> that have no
/// <code>handoff_delivered</code> audit event with that id, as their ids; "" when each has one.
ClassMethod Undelivered(ws As %String, cid As %String) As %String
{
	Set out = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.Handoff WHERE workspaceId = ? AND correlationId = ? AND state = 'delivered'", ws, cid)
	While rs.%Next() {
		If ..Audits(ws, "handoff_delivered", rs.id, cid) '= 1 Set out = out_$Select(out = "": "", 1: " ")_rs.id
	}
	Quit out
}

/// Whether the audit events of <var>ws</var> in <var>generation</var>, in their order, hold each entry of
/// <var>expected</var> (<code>$ListBuild(type, correlationId, objectId)</code>, the object "" for any) after the one
/// before it. Returns "" when they do, else the first entry not found after its predecessor.
ClassMethod InOrder(ws As %String, generation As %Integer, expected As %List) As %String
{
	Set i = 1, rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT type, correlationId, objectId FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND generation = ? ORDER BY seq", ws, generation)
	While (i <= $ListLength(expected)) && rs.%Next() {
		Set want = $List(expected, i)
		If (rs.type = $List(want, 1)) && (rs.correlationId = $List(want, 2)) && (($List(want, 3) = "") || (rs.objectId = $List(want, 3))) Set i = i + 1
	}
	Quit:i>$ListLength(expected) ""
	Quit "not found in order: "_$ListToString($List(expected, i), " ")
}

/// Reads <code>GET /audit</code> page by page, <parameter>PAGE</parameter> events a page, with the run's id, and checks
/// that every event of the generation comes back once: no event on two pages, as many as the first page's total and as
/// the table held for the generation when the first page was read, and each in the table. The list is newest first, so
/// an event written while it pages comes before the first page and is not counted: the table is counted up to the
/// newest event of the first page.
Method AssertPages(visitor As %DynamicObject, ws As %String, generation As %Integer)
{
	Set path = "/audit?limit="_..#PAGE, cursor = "", seen = 0, twice = "", total = "", pages = 0, top = ""
	For {
		Quit:'..Send(visitor, generation, "GET", path_$Select(cursor = "": "", 1: "&cursor="_cursor), "", 200, .answer, "page "_(pages + 1)_" of the audit")
		Set pages = pages + 1
		If total = "" Set total = answer.page.total
		Set iter = answer.items.%GetIterator()
		While iter.%GetNext(, .item) {
			If $Data(got(item.auditId)) { Set twice = twice_" "_item.auditId } Else { Set got(item.auditId) = "", seen = seen + 1 }
			If pages = 1 {
				Set seq = ..Value("SELECT seq FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND id = ?", ws, item.auditId)
				If (seq '= "") && ((top = "") || (seq > top)) Set top = +seq
			}
		}
		Set cursor = $Select(answer.page.%GetTypeOf("nextCursor") = "string": answer.page.nextCursor, 1: "")
		Quit:cursor=""
		Quit:pages>=1000
	}
	Set rows = +..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND generation = ? AND seq <= ?", ws, generation, +top)
	Do $$$AssertEquals(twice, "", "no event comes back on two pages")
	Do $$$AssertEquals(seen, total, "the "_pages_" pages return as many events as the first page's total")
	Do $$$AssertEquals(seen, rows, "and as the audit held for the generation up to the first page's newest event ("_top_")")
	Set missing = 0, id = ""
	For { Set id = $Order(got(id)) Quit:id=""  If ..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND id = ?", ws, id) '= 1 Set missing = missing + 1 }
	Do $$$AssertEquals(missing, 0, "every event returned is in the table")
}

/// How many audit events of <var>type</var> on object <var>objectId</var> with correlation id <var>cid</var> the
/// workspace holds.
ClassMethod Audits(ws As %String, type As %String, objectId As %String, cid As %String) As %Integer
{
	Quit +..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ? AND objectId = ? AND correlationId = ?", ws, type, objectId, cid)
}

/// Column <var>column</var> of row <var>id</var> of workspace <var>ws</var> in our table <var>table</var>.
ClassMethod Col(table As %String, ws As %String, id As %String, column As %String) As %String
{
	Quit ..Value("SELECT "_column_" FROM Contrast_Data."_table_" WHERE workspaceId = ? AND id = ?", ws, id)
}

/// The first column of the first row <var>sql</var> answers with <var>args</var>, "" when none.
ClassMethod Value(sql As %String, args...) As %String
{
	Quit ##class(Contrast.Test.Loop).Value(sql, args...)
}

}
