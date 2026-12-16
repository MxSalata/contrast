/// Tests of one workspace read and changed from two places at once, and of several visitors from one address: a read
/// while another tab resets the workspace, one calculation at a time for the plan refresh and the two previews, and
/// the limits every visitor shares, counted by address too.
/// <p><method>TestReadWhileReset</method> resets the base workspace for good, so it needs an F1 of its own, with
/// <code>CONTRAST_TEST_MODE=1</code> for the hold inside the reset. <method>TestOneCalculation</method> needs an F1 in
/// test mode and leaves it as it found it, but for two stored release previews, which reserve nothing.
/// <method>TestAddressShare</method> needs a demo start with test mode; it makes its own visitors, lowers the limits'
/// settings for its time and puts everything back; on a local install it is skipped.</p>
Class Contrast.Test.SideBySide Extends %UnitTest.TestCase
{

/// The settings <method>TestAddressShare</method> changes for its time and puts back.
Parameter SETTINGS = "CONTRAST_MAX_OPEN_VISITOR_ISSUES,CONTRAST_MAX_VISITOR_ISSUES_PER_DAY,CONTRAST_MAX_VISITOR_TASKS_PER_DAY,CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR,CONTRAST_NEW_VISITORS_PER_HOUR,CONTRAST_MAX_VISITORS";

/// A UTC date no visitor's request is charged to, for the daily limits of <method>TestAddressShare</method>.
Parameter DATE = "1999-12-29";

/// The correlation id of the visitors this class admits.
Parameter CID = "c-side-by-side-0000000001";

/// While a reset of the base workspace is held right after its row moved to the next generation, a read from another
/// process finds the plan of the ended generation still named, with its row: the plan's id is moved only by the
/// publication. <code>GET /workspace</code> and <code>GET /board</code> then wait the lock's wait (two seconds for the
/// test) for the new plan and answer <code>503 workspace_busy</code> with the sentence that the workspace is being reset
/// and a <code>Retry-After</code>, never a server error or a board with no orders. A read that is waiting when the
/// reset goes on answers <code>200</code> on the new generation's first plan. Once the reset has answered, both answer
/// <code>200</code> on that plan, and the board holds as many orders due now as the plan's lines.
Method TestReadWhileReset()
{
	Set ws = "base", saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_LOCK_WAIT_SECONDS")
	Kill ^IRIS.Temp.ContrastSideBySide(ws)
	Try {
		Quit:'$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the hold is a test hook, which needs CONTRAST_TEST_MODE=1")
		Quit:'$$$AssertTrue(##class(Contrast.Test.Release).Ready("data,python,plan", 60), "the instance is ready")
		Set before = ##class(Contrast.Workspace).Context(ws), g = before.generation
		Set ^Contrast.TestFailAt("holds", "reset_moved") = 1
		Job ##class(Contrast.Test.SideBySide).ResetJob(ws, g)
		For i = 1:1:600 { Quit:$Data(^Contrast.TestFailAt("holds", "reset_moved", "reached"))  Quit:$Data(^IRIS.Temp.ContrastSideBySide(ws, "status"))  Hang 0.1 }
		If $$$AssertTrue($Data(^Contrast.TestFailAt("holds", "reset_moved", "reached")), "the reset is held after its row moved") {
			Set during = ##class(Contrast.Workspace).Context(ws)
			Do $$$AssertEquals(during.generation, g + 1, "a read meanwhile finds the row in the next generation")
			Do $$$AssertEquals(during.planId, before.planId, "and the plan's id not yet moved: "_before.planId)
			Do $$$AssertEquals(during.%GetTypeOf("planRevision"), "number", "the plan it names has its row")
			Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", 2)
			Do ..AssertResetting("/workspace", 2, "GET /workspace")
			Do ..AssertResetting("/board?tab=due_now&limit=100", 2, "GET /board")
			Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", 120)
			Job ##class(Contrast.Test.SideBySide).ReadJob(ws)
			For i = 1:1:100 { Quit:$Data(^IRIS.Temp.ContrastSideBySide(ws, "reading"))  Hang 0.1 }
			Hang 1
			Do $$$AssertNotTrue($Data(^IRIS.Temp.ContrastSideBySide(ws, "read")), "a read sent meanwhile is still waiting")
		}
		Kill ^Contrast.TestFailAt("holds", "reset_moved")
		For i = 1:1:1800 { Quit:$Data(^IRIS.Temp.ContrastSideBySide(ws, "read"))  Hang 0.1 }
		If $$$AssertEquals($Get(^IRIS.Temp.ContrastSideBySide(ws, "read")), 200, "the waiting read answers 200 once the reset goes on") {
			Do $$$AssertEquals($Get(^IRIS.Temp.ContrastSideBySide(ws, "plan")), "pl-"_(g + 1)_"-1", "on the new generation's first plan")
		}
		Do ##class(Contrast.Test.API).RestoreSettings(saved)
		For i = 1:1:1800 { Quit:$Data(^IRIS.Temp.ContrastSideBySide(ws, "status"))  Hang 0.1 }
		Quit:'$$$AssertEquals($Get(^IRIS.Temp.ContrastSideBySide(ws, "status")), 200, "the reset answers 200 ("_$Get(^IRIS.Temp.ContrastSideBySide(ws, "text"))_")")
		Set planId = "pl-"_(g + 1)_"-1"
		If $$$AssertEquals(##class(Contrast.Test.Release).Http("GET", "/workspace", "", "", , .info), 200, "GET /workspace answers 200 after the reset") {
			Do $$$AssertEquals(info.context.generation_" "_info.context.planId, (g + 1)_" "_planId, "on the new generation's first plan")
			Do $$$AssertTrue($IsObject(info.rules), "with the rules in force")
		}
		If $$$AssertEquals(##class(Contrast.Test.Release).Http("GET", "/board?tab=due_now&limit=100", "", "", , .board), 200, "GET /board answers 200 after the reset") {
			Set due = +##class(Contrast.Test.Workspace).Column("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND dueGroup IN ('overdue', 'today') AND state <> 'released'", ws, planId)
			Do $$$AssertEquals(board.context.planId, planId, "the board is of the new plan")
			Do $$$AssertTrue(due > 0, "the new plan has orders due now ("_due_")")
			Do $$$AssertEquals(board.tabs."due_now"_" "_board.page.total, due_" "_due, "the board holds every order due now of the plan's lines")
		}
	} Catch ex {
		Do $$$AssertFailure("TestReadWhileReset raised "_ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("holds", "reset_moved")
	For i = 1:1:1800 { Quit:$Data(^IRIS.Temp.ContrastSideBySide(ws, "status"))  Hang 0.1 }
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Kill ^IRIS.Temp.ContrastSideBySide(ws)
}

/// Asserts that a GET of <var>path</var> answers <code>503 workspace_busy</code> after waiting about <var>wait</var>
/// seconds, with the sentence that the workspace is being reset and a <code>Retry-After</code> of whole seconds.
Method AssertResetting(path As %String, wait As %Integer, what As %String)
{
	Set began = $ZHorolog
	Set status = ##class(Contrast.Test.Release).Http("GET", path, "", "", , .answer, .headers, .text)
	Set took = $ZHorolog - began
	Do $$$AssertTrue((took >= (wait - 0.5)) && (took < (wait + 5)), what_" waited about "_wait_" s for the new plan ("_$FNumber(took, "", 1)_" s)")
	Do $$$AssertEquals(status_" "_##class(Contrast.Test.Release).Code(answer), "503 workspace_busy", what_" answers 503 workspace_busy while the reset is held ("_$Extract(text, 1, 200)_")")
	Do $$$AssertEquals($Select($IsObject(answer): answer.message, 1: ""), ##class(Contrast.Workspace).#RESETTING, what_": the sentence says the workspace is being reset")
	Do $$$AssertTrue(+$Get(headers("RETRY-AFTER")) > 0, what_" carries Retry-After ("_$Get(headers("RETRY-AFTER"))_")")
}

/// Run as a job by <method>TestReadWhileReset</method>: reads <code>GET /workspace</code> of <var>ws</var> and keeps
/// the answer's status and its plan.
ClassMethod ReadJob(ws As %String)
{
	Set ^IRIS.Temp.ContrastSideBySide(ws, "reading") = 1
	Set status = ##class(Contrast.Test.Release).Http("GET", "/workspace", "", "", , .answer)
	Set ^IRIS.Temp.ContrastSideBySide(ws, "plan") = $Select($IsObject(answer) && $IsObject(answer.context): answer.context.planId, 1: "")
	Set ^IRIS.Temp.ContrastSideBySide(ws, "read") = status
}

/// Run as a job by <method>TestReadWhileReset</method>: resets workspace <var>ws</var> from generation
/// <var>generation</var> through the gateway and keeps the answer's status and text.
ClassMethod ResetJob(ws As %String, generation As %Integer)
{
	Set extra("X-Contrast-Generation") = generation
	Set status = ##class(Contrast.Test.Release).Http("POST", "/workspace/reset", "", ##class(Contrast.Test.Release).NewKey(), .extra, .answer, , .text)
	Set ^IRIS.Temp.ContrastSideBySide(ws, "text") = $Extract(text, 1, 300)
	Set ^IRIS.Temp.ContrastSideBySide(ws, "status") = status
}

/// One calculation at a time for a workspace: while another process holds the mark of a calculation of the base
/// workspace, <code>POST /releases/preview</code>, <code>POST /receipts/preview</code> and <code>POST
/// /plan/refresh</code> each answer <code>503 workspace_busy</code> well inside the lock's wait, with the
/// sentence that an earlier request is still being worked out and a <code>Retry-After</code>; a refresh while a refresh
/// of the current generation is marked running answers <code>202</code> with that operation at once. Once the mark is
/// let go, a release preview answers <code>200</code>, and after every one of these answers the mark is free again. A
/// release preview asked while the mark is held for a fifth of a second only waits for it
/// (<parameter>Contrast.Workspace.PREVIEWWAIT</parameter>) and answers <code>200</code>.
Method TestOneCalculation()
{
	Set ws = "base", g = "", running = "", holder = 0
	Kill ^IRIS.Temp.ContrastSideBySide("mark")
	Try {
		Quit:'$$$AssertTrue(##class(Contrast.Test.Release).Ready("data,python,plan", 60), "the instance is ready")
		Set g = ##class(Contrast.Test.Workspace).Generation(), wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
		Set extra("X-Contrast-Generation") = g
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.SideBySide).HoldMark(ws, 60, $Job)
		Set holder = $ZChild
		Quit:'$$$AssertEquals($System.Event.Wait("", 20), 1, "another process holds the mark of a calculation")
		Do ..AssertComputing("POST", "/releases/preview", {"selection": "due_now"}, .extra, wait, "a release preview")
		Set receipt = {"shipmentId": "00000000-0000-4000-8000-000000000001", "lines": [{"partId": "PART001", "quantity": 1, "expiryDate": "2027-01-31"}]}
		Do ..AssertComputing("POST", "/receipts/preview", receipt, .extra, wait, "a receipt preview")
		Do ..AssertComputing("POST", "/plan/refresh", {}, .extra, wait, "a plan refresh")
		Set running = ##class(Contrast.Test.Workspace).OperationId(g, 27)
		Do ##class(Contrast.Test.Operations).Operation(running, g, "plan_refresh", "workspace", ws, "running")
		Set began = $ZHorolog
		Set status = ##class(Contrast.Test.Release).Http("POST", "/plan/refresh", {}, "", .extra, .answer, .headers)
		If $$$AssertEquals(status, 202, "a refresh while a refresh is marked running answers 202") {
			Do $$$AssertTrue(($ZHorolog - began) < (wait - 0.5), "at once, not after the lock's wait")
			Do $$$AssertEquals(answer.operation.operationId_" "_answer.operation.state, running_" running", "with the refresh that is running")
			Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/operations/"_running, "and its Location")
		}
		Set ^IRIS.Temp.ContrastSideBySide("mark", "go") = 1
		Do $$$AssertEquals($System.Event.Wait("", 20), 1, "the other process let the mark go")
		Set holder = 0
		Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/preview", {"selection": "due_now"}, "", .extra, .answer)
		Do $$$AssertEquals(status, 200, "then a release preview answers 200 ("_##class(Contrast.Test.Release).Code(answer)_")")
		Do $$$AssertTrue(..MarkFree(ws), "and the mark is free after it")
		// A preview asked while a short calculation is ending waits for it instead of answering busy.
		Kill ^IRIS.Temp.ContrastSideBySide("mark")
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.SideBySide).HoldMark(ws, 0.2, $Job)
		Set holder = $ZChild
		Quit:'$$$AssertEquals($System.Event.Wait("", 20), 1, "another process holds the mark for a fifth of a second")
		Set began = $ZHorolog
		Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/preview", {"selection": "due_now"}, "", .extra, .answer)
		Set took = $ZHorolog - began
		Do $$$AssertEquals(status, 200, "a release preview asked meanwhile waits for the mark and answers 200 ("_##class(Contrast.Test.Release).Code(answer)_", "_$FNumber(took, "", 2)_" s)")
		Do $$$AssertTrue(took < (##class(Contrast.Workspace).#PREVIEWWAIT + 3), "having waited no longer than its short wait and its own work")
		Do $$$AssertEquals($System.Event.Wait("", 20), 1, "the other process let the mark go")
		Set holder = 0
		Do $$$AssertTrue(..MarkFree(ws), "and the mark is free after it")
	} Catch ex {
		Do $$$AssertFailure("TestOneCalculation raised "_ex.DisplayString())
	}
	If holder {
		Set ^IRIS.Temp.ContrastSideBySide("mark", "go") = 1
		Do $System.Event.Wait("", 20)
	}
	Kill ^IRIS.Temp.ContrastSideBySide("mark")
	If running '= "" Do ##class(Contrast.Test.Workspace).RemoveOperations(running)
}

/// Asserts that <var>method</var> <var>path</var> with <var>body</var> answers <code>503 workspace_busy</code> well
/// within the lock's wait <var>wait</var> (a preview after its short wait, a refresh at once), with the sentence of <parameter>Contrast.Workspace.COMPUTING</parameter>
/// and a <code>Retry-After</code>, and that the mark of a calculation is still the other process's only.
Method AssertComputing(method As %String, path As %String, body As %DynamicObject, ByRef extra, wait As %Integer, what As %String)
{
	Set began = $ZHorolog
	Set status = ##class(Contrast.Test.Release).Http(method, path, body, "", .extra, .answer, .headers, .text)
	Set took = $ZHorolog - began
	Do $$$AssertEquals(status_" "_##class(Contrast.Test.Release).Code(answer), "503 workspace_busy", what_" answers 503 workspace_busy while another calculation runs ("_$Extract(text, 1, 200)_")")
	Do $$$AssertEquals($Select($IsObject(answer): answer.message, 1: ""), ##class(Contrast.Workspace).#COMPUTING, what_": the sentence says an earlier request is still being worked out")
	Do $$$AssertTrue(+$Get(headers("RETRY-AFTER")) > 0, what_" carries Retry-After ("_$Get(headers("RETRY-AFTER"))_")")
	Do $$$AssertTrue(took < (wait - 0.5), what_" answers well before the lock's "_wait_" seconds ("_$FNumber(took, "", 1)_" s)")
}

/// Run as a job by <method>TestOneCalculation</method>: takes the mark of a calculation of workspace <var>ws</var>,
/// signals <var>parent</var>, keeps it until told to let go (at most <var>seconds</var>), lets it go and signals again.
ClassMethod HoldMark(ws As %String, seconds As %Numeric, parent As %Integer)
{
	If ##class(Contrast.Workspace).Computing(ws) {
		Do $System.Event.Signal(parent)
		Set until = $ZHorolog + seconds
		While '$Data(^IRIS.Temp.ContrastSideBySide("mark", "go")) && ($ZHorolog < until) { Hang 0.1 }
		Do ##class(Contrast.Workspace).Computed(ws)
	}
	Do $System.Event.Signal(parent)
}

/// Whether the mark of a calculation of <var>ws</var> is free: this process can take it at once (and lets it go).
ClassMethod MarkFree(ws As %String) As %Boolean
{
	If '##class(Contrast.Workspace).Computing(ws) Quit 0
	Do ##class(Contrast.Workspace).Computed(ws)
	Quit 1
}

/// The limits every visitor shares are also counted by address. Two visitors from one address and one from another,
/// admitted as the demo admits them, with each shared limit lowered for the test: the issues a day and the packing
/// tasks a day are taken by the two visitors of the first address up to the address's share of the limit
/// (<method>Contrast.Workspace:AddressShare</method>), and the next take from that address, by either of its visitors,
/// is refused with <code>quota_exceeded</code>, <code>details.limit</code> the limit and <code>details.value</code> the
/// share, though the whole limit is not reached; the visitor of the other address still takes one. The open issues:
/// once the first address's visitors hold the share in open decision issues, a take from that address is refused the
/// same way and one from the other address passes. A workspace of no visitor's address counts by the whole limit only.
Method TestAddressShare()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" {
		Do $$$AssertSkipped("the shared limits apply on a demo start only")
		Quit
	}
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#SETTINGS), date = ..#DATE, visitors = ""
	Kill ^Contrast.Count("issues", date), ^Contrast.Count("tasks", date)
	Try {
		Do ##class(Contrast.Test.Workspace).Room()
		Set one = "198.51.100."_(($Job # 200) + 1), other = "198.51.100."_(($Job # 200) + 2)
		For tag = "a1", "a2", "b" {
			Set sc = ##class(Contrast.Workspace).IssueVisitor($Select(tag = "b": other, 1: one), ..#CID, .visitorId, .token)
			Quit:'$$$AssertStatusOK(sc, "visitor "_tag_" is admitted")
			Set visitors = visitors_$ListBuild(visitorId), w(tag) = {"workspaceId": ("v-"_visitorId_"-friday"), "kind": "visitor"}
		}
		Quit:$ListLength(visitors)'=3
		Set value = 8, share = ##class(Contrast.Workspace).AddressShare(value)
		Do $$$AssertTrue((share > 0) && (share < value), "an address's share of "_value_" is "_share)
		For limit = "daily_issues", "daily_tasks" {
			Do ##class(Contrast.Test.Workspace).Limit(limit, value)
			For n = 1:1:share {
				Do $$$AssertStatusOK(##class(Contrast.Test.Workspace).Take(w($Select(n # 2: "a1", 1: "a2")), limit, date), limit_": take "_n_" of the first address's "_share)
			}
			Do ..AssertShare(##class(Contrast.Test.Workspace).Take(w("a1"), limit, date), limit, share, limit_": one more from the first address, by its first visitor")
			Do ..AssertShare(##class(Contrast.Test.Workspace).Take(w("a2"), limit, date), limit, share, limit_": one more from the first address, by its second visitor")
			Do $$$AssertStatusOK(##class(Contrast.Test.Workspace).Take(w("b"), limit, date), limit_": the other address still takes one")
		}
		Do $$$AssertEquals(##class(Contrast.Workspace).DailyIssues(date)_" "_$Get(^Contrast.Count("tasks", date)), (share + 1)_" "_(share + 1), "the day's counts hold the takes, not the refusals")

		Set value = ##class(Contrast.Test.Workspace).OpenIssues() + (4 * ##class(Contrast.Workspace).#ADDRESSSHARE)
		Set share = ##class(Contrast.Workspace).AddressShare(value)
		Do ##class(Contrast.Test.Workspace).Limit("open_issues", value)
		Set g = +##class(Contrast.Test.Workspace).Column("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", w("a1").workspaceId)
		For n = 1:1:share { Do ##class(Contrast.Test.Workspace).Issue(w($Select(n # 2: "a1", 1: "a2")).workspaceId, g, n, "awaiting_decision", "shortage", "") }
		Do $$$AssertTrue(##class(Contrast.Test.Workspace).OpenIssues() < value, "the open issues are under the whole limit of "_value)
		Do ..AssertShare(##class(Contrast.Test.Workspace).Take(w("a2"), "open_issues", date), "open_issues", share, "open_issues: the first address holds its share")
		Do $$$AssertStatusOK(##class(Contrast.Test.Workspace).Take(w("b"), "open_issues", date), "open_issues: the other address takes one")
		Set other = ##class(Contrast.Test.Workspace).Visitor("side")
		If $$$AssertTrue(other '= "", "a visitor's workspace with no address kept") {
			Do $$$AssertStatusOK(##class(Contrast.Test.Workspace).Take({"workspaceId": (other), "kind": "visitor"}, "open_issues", date), "open_issues: a workspace of no address counts by the whole limit only")
			Do ##class(Contrast.Test.Workspace).Forget(other)
		}
	} Catch ex {
		Do $$$AssertFailure("TestAddressShare raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.Workspace).Unvisit(visitors)
	Kill ^Contrast.Count("issues", date), ^Contrast.Count("tasks", date)
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
}

/// Asserts that <var>sc</var> is <code>quota_exceeded</code> with <code>details.limit</code> <var>limit</var>,
/// <code>details.value</code> <var>share</var> and <code>details.scope</code> <code>address</code>, and that the
/// visitor reads a sentence that names their address, not the limit's sentence for the whole demo.
Method AssertShare(sc As %Status, limit As %String, share As %Integer, name As %String)
{
	Set code = ##class(Contrast.Engine).ErrorCode(sc, .details)
	If '$$$AssertEquals(code, "quota_exceeded", name_": refused quota_exceeded") Quit
	Do $$$AssertEquals($Select($IsObject(details): details.%ToJSON(), 1: ""), {"limit": (limit), "value": (share), "scope": "address"}.%ToJSON(), name_": details.limit, details.value the address's share, details.scope address")
	Set said = ##class(Contrast.Test.Workspace).Said(sc), whole = ##class(Contrast.API.Errors).QuotaSentence({"limit": (limit), "value": (share)})
	Do $$$AssertTrue((said [ "your address") && (said '= whole), name_": the sentence names the visitor's address ("_said_")")
	Do $$$AssertTrue(($Extract(said, *) = ".") && ($Length(said, ". ") = 1) && (said '[ "_"), name_": one sentence, no code word")
}

}
