/// The demo's own proofs, through the gateway as the page sends its requests, each with a visitor's cookie: every
/// visitor's workspace is its own, the base workspace is read only, and a visitor's workspace expires and is purged.
/// <p>They run on a demo start (<code>CONTRAST_DEMO=1</code>) in test mode (<code>CONTRAST_TEST_MODE=1</code>).
/// <method>TestIsolation</method> and <method>TestShipmentReadOnly</method> use the fixture's two visitors, read from
/// <parameter>VISITORS</parameter>; on a demo start with no such file they make two of their own with
/// <method>Contrast.Workspace:IssueVisitor</method>, which stay as any visitor does until housekeeping expires them.
/// The first visitor approves its release of the orders due now and analyses the first part's shortage once: a second
/// run on the same start reads what the first run made. <method>TestExpiry</method> always makes a visitor of its own
/// and leaves it expired and its workspace purged.</p>
/// <p>Each test is skipped, saying what is missing, on any other start, while the demo's workspace routes answer that
/// they are not built yet (their log line says so), and, for the expiry, while housekeeping has no test hook. Any other
/// answer a test does not expect fails it.</p>
Class Contrast.Test.Visitors Extends %UnitTest.TestCase
{

/// Where the fixture with visitors leaves them: <code>{"visitors": [{"workspaceId", "cookies": [{"name",
/// "value"}]}, ...]}</code>, the first visitor first.
Parameter VISITORS = "/tmp/contrast-fixture/visitors.json";

/// The reference's figures, copied in before each test.
Parameter EXTRAS = "/tmp/contrast-reference/extras.json";

/// The name of the visitor's cookie.
Parameter COOKIE = "contrast_visitor";

/// The 117 packs of candy canes expected on the Friday: shipped, and received by nobody.
Parameter SHIPMENT = "a91f55ee-528e-43a5-9dfc-97b445ea05e6";

/// The part whose shortage the first visitor analyses.
Parameter PART = "PART001";

/// Every table of ours that holds rows by workspace, apart from the workspace's own row.
Parameter TABLES = "AiRecord,AuditEvent,BoardFigure,DecisionIssue,Handoff,LotEligibility,Operation,PackingTask,PlanLine,PlanRun,Preview,Receipt,ReceiptLine,Release,RequestKey,Reservation,ShortageEpisode,ShortageState";

/// The correlation id of the visitors these tests make.
Parameter CID = "c-visitors-test-000000000001";

/// The longest wait, in seconds, for the product's side of an analysis or of a cancel.
Parameter WAIT = 180;

/// AC-47, the instance's cases: the first visitor (V1) approves its release of the orders due now and analyses a
/// shortage. The second (V2) then asks for V1's release (a read and a cancel), decides on V1's decision issue before
/// analysing itself, and reads V1's operation: each answers <code>404 not_found</code>. A workspace id in an address
/// grants nothing: as a scenario it is <code>400 bad_request</code>, as another parameter too, and with no cookie
/// <code>401 visitor_required</code>; no answer names V1's workspace. Nothing is written for V2, and no workspace is
/// made. V1 still reads its release and its operation, so each 404 is the other visitor's and not a missing row. On a
/// build that does not analyse in a visitor's workspace, the cases on the decision issue and the operation wait and
/// the test reads skipped, saying so, after the others have run.
Method TestIsolation()
{
	If '..Ready(.why) || '..Pair(.v1, .v2, .made, .why) {
		Do:why'="" $$$AssertSkipped(why)
		Quit
	}
	Try {
		Set extras = ..Json(..#EXTRAS)
		If '$$$AssertTrue($IsObject(extras), "the reference's figures are at "_..#EXTRAS) Quit
		Set readyDueNow = extras.meta.crossChecks.fridayReadyDueNow.orders
		Set releaseId = ..Release(v1, readyDueNow)
		If releaseId = "" Quit
		Set analysed = ..Analysis(v1, .decisionIssueId, .evidenceRevision, .operationId, .episodeId, , .why)
		If 'analysed && (why = "") Quit
		If 'analysed Do $$$AssertSkipped(why_": V2's cases on V1's decision issue and operation wait for it; the others run")

		Set before = ..Footprint(v2.workspaceId)_" | workspaces "_##class(Contrast.Test.API).Count("Workspace")
		Do ..Refused(v2, "GET", "/releases/"_releaseId, , , 404, "not_found", "V2 reads V1's release")
		Do ..Refused(v2, "POST", "/releases/"_releaseId_"/cancel", {}, 1, 404, "not_found", "V2 cancels V1's release")
		If analysed {
			Set decide = {"decisionIssueId": (decisionIssueId), "evidenceRevision": (evidenceRevision), "optionId": "ask_dock"}
			Do ..Refused(v2, "POST", "/shortages/"_episodeId_"/decide", decide, 1, 404, "not_found", "V2 decides on V1's decision issue before analysing")
			Do ..Refused(v2, "GET", "/operations/"_operationId, , , 404, "not_found", "V2 reads V1's operation")
		}
		Do ..Refused(v2, "GET", "/board?scenario="_v1.workspaceId, , , 400, "bad_request", "V2 names V1's workspace as the scenario", "scenario", "out_of_range")
		Do ..Refused(v2, "GET", "/workspace?workspaceId="_v1.workspaceId, , , 400, "bad_request", "V2 names V1's workspace as a parameter", "workspaceId", "unknown")
		Set nobody = {"token": "", "workspaceId": ""}
		Do ..Refused(nobody, "GET", "/releases/"_releaseId_"?scenario="_v1.workspaceId, , , 401, "visitor_required", "no cookie, V1's workspace in the address")
		Set after = ..Footprint(v2.workspaceId)_" | workspaces "_##class(Contrast.Test.API).Count("Workspace")
		Do $$$AssertEquals(after, before, "nothing was written for V2 and no workspace was made")

		Do ..Expect(v1, "GET", "/releases/"_releaseId, , , 200, .answer, , "V1 reads its own release")
		If $IsObject(answer) Do $$$AssertEquals(answer.release.releaseId, releaseId, "V1's release is there")
		If analysed {
			Do ..Expect(v1, "GET", "/operations/"_operationId, , , 200, .answer, , "V1 reads its own operation")
			If $IsObject(answer) Do $$$AssertEquals(answer.operation.operationId, operationId, "V1's operation is there")
		}
	} Catch ex {
		Do $$$AssertFailure("TestIsolation raised "_ex.DisplayString())
	}
}

/// The shipment's read answers read only for a visitor in the base workspace and not in the visitor's own: with
/// <code>scenario=base</code> the context is the base workspace's, <code>readOnly</code> true, and no receipt can
/// be recorded, <code>whyNot</code> <code>read_only</code>; with no scenario it is the visitor's own workspace,
/// <code>readOnly</code> false, and the shipment, shipped and not received, can be recorded. Neither read writes
/// anything in the base workspace.
Method TestShipmentReadOnly()
{
	If '..Ready(.why) || '..Pair(.v1, , .made, .why) {
		Do:why'="" $$$AssertSkipped(why)
		Quit
	}
	Try {
		Set path = "/shipments/"_..#SHIPMENT, before = ..Footprint("base")
		If ..Expect(v1, "GET", path_"?scenario=base", , , 200, .answer, , "the shipment read in the base workspace") {
			Do $$$AssertEquals(answer.context.workspaceId, "base", "the base workspace's context")
			Do $$$AssertEquals(answer.context.%GetTypeOf("readOnly")_" "_answer.context.readOnly, "boolean 1", "readOnly true")
			Do $$$AssertEquals(answer.%GetTypeOf("canRecord")_" "_answer.canRecord, "boolean 0", "canRecord false")
			Do $$$AssertEquals(answer.whyNot, "read_only", "whyNot read_only")
		}
		If ..Expect(v1, "GET", path, , , 200, .answer, , "the shipment read in the visitor's own workspace") {
			Do $$$AssertEquals(answer.context.workspaceId, v1.workspaceId, "the visitor's own context")
			Do $$$AssertEquals(answer.context.%GetTypeOf("readOnly")_" "_answer.context.readOnly, "boolean 0", "readOnly false")
			Do $$$AssertEquals(answer.%GetTypeOf("canRecord")_" "_answer.canRecord, "boolean 1", "canRecord true")
			Do $$$AssertEquals(answer.%GetTypeOf("whyNot"), "null", "whyNot null")
		}
		Do $$$AssertEquals(..Footprint("base"), before, "nothing was written in the base workspace")
	} Catch ex {
		Do $$$AssertFailure("TestShipmentReadOnly raised "_ex.DisplayString())
	}
}

/// AC-50, the bound on visitors and a visitor's workspace expiring while an analysis is in flight, as one case. A
/// visitor of the test's own is made, and with as many active visitors as <code>CONTRAST_MAX_VISITORS</code> allows
/// (on F5-max3, the fixture's two and this one) one more is refused (<method>Bound</method>). The test's visitor then
/// analyses the first part's shortage, and the hand-off worker runs until the product holds the issue and its
/// analysis has started. The visitor's <code>expiresAt</code> is set back by 25 hours, and housekeeping's test pass
/// runs with the time now (again, a few seconds apart, while the workspace's lock is busy, as a pass leaves such a
/// workspace to the next): the visitor and its workspace are <code>expired</code>, the decision issue
/// <code>cancelled</code>, no hand-off is left to run but the cancels, one of them the product issue's, and the next
/// call with the visitor's cookie answers <code>410 workspace_expired</code>. The worker delivers the cancels and the
/// product's issue reads closed with the note <code>Contrast: expired</code>. A pass past the hours after which an
/// expired workspace is purged purges it: state <code>purged</code>, its row kept, no row of it left in any other
/// table, none of its globals, the visitor's address hash cleared; the cookie still answers
/// <code>410 workspace_expired</code>. On a build that does not analyse in a visitor's workspace, the expiry and the
/// purge are checked without an analysis and the test reads skipped, saying so; so it does on a start whose limit of
/// visitors leaves more room than <method>Bound</method> fills. When the test stops before its visitor has expired,
/// the visitor and its workspace are removed, so a run that failed takes no place of the limit from the next.
Method TestExpiry()
{
	If '..Ready(.why) {
		Do $$$AssertSkipped(why)
		Quit
	}
	If '##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.BS.Housekeeping||TestRun") {
		Do $$$AssertSkipped("housekeeping has no test pass on this build: Contrast.BS.Housekeeping has no TestRun(nowUtc)")
		Quit
	}
	If '..Make(1, .visitor, .why) || '..Served(visitor, .why) {
		Do:$IsObject($Get(visitor)) ..Remove(visitor)
		Do:why'="" $$$AssertSkipped(why)
		Quit
	}
	Try {
		Set ws = visitor.workspaceId, uid = ""
		If '..Bound(.why) Do $$$AssertSkipped(why_": the expiry and the purge run")
		Set analysed = ..Analysis(visitor, .decisionIssueId, , , , 1, .why)
		If 'analysed && (why = "") Quit
		If 'analysed Do $$$AssertSkipped(why_": the case of an analysis in flight waits for it; the expiry and the purge run without one")
		If analysed {
			Set state = ..Await(ws, decisionIssueId, "raising")
			Do $$$LogMessage("the decision issue before the expiry: "_state)
			If '$$$AssertTrue(",analysing,awaiting_decision," [ (","_state_","), "the analysis is in flight in the product (analysing or awaiting a decision): "_state) Quit
			Set uid = ..Value("SELECT productIssueUid FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, decisionIssueId)
			Do $$$AssertTrue(..Value("SELECT COUNT(*) FROM SC_Data.Issue WHERE uid = ?", uid), "the product holds the issue "_uid)
		}

		Set now = ..Now()
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Visitor SET expiresAt = ? WHERE visitorId = ?", ..Stamp(now - (25 * 3600)), visitor.visitorId)
		If '$$$AssertStatusOK(..Housekeeping(ws, ..Utc(now), "expired"), "housekeeping's pass with the time now") Quit
		Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Visitor WHERE visitorId = ?", visitor.visitorId), "expired", "the visitor is expired")
		Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Workspace WHERE id = ?", ws), "expired", "its workspace is expired")
		Do $$$AssertTrue(..Value("SELECT expiredAt FROM Contrast_Data.Workspace WHERE id = ?", ws) '= "", "with the time it expired")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND state = 'queued' AND kind NOT IN ('decision_task_cancel', 'packing_task_cancel')", ws), 0, "no hand-off is left to run but the cancels")
		If analysed {
			Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, decisionIssueId), "cancelled", "the decision issue is cancelled")
			Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_task_cancel' AND objectId = ? AND state IN ('queued', 'running', 'delivered')", ws, decisionIssueId), 1, "one cancel of the product issue")
		}
		Do ..Refused(visitor, "GET", "/workspace", , , 410, "workspace_expired", "a call with the expired visitor's cookie")

		Do $$$AssertEquals(..Deliver(ws), 0, "the worker delivered every cancel")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND state <> 'delivered' AND state <> 'cancelled'", ws), 0, "no hand-off of the workspace is left")
		If analysed {
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT status, resolutionType, resolutionNote FROM SC_Data.Issue WHERE uid = ?", uid)
			If $$$AssertTrue(rs.%Next(), "the product still holds the issue") {
				Do $$$LogMessage("the product's issue: "_rs.%GetData(1)_", "_rs.%GetData(2)_", "_rs.%GetData(3))
				Do $$$AssertEquals(rs.%GetData(1), "closed", "the product's issue is closed")
				Do $$$AssertTrue(rs.%GetData(3) [ "Contrast: expired", "with the note Contrast: expired")
			}
		}

		Set hours = +##class(Contrast.Setup).Setting("CONTRAST_PURGE_AFTER_HOURS")
		If '$$$AssertStatusOK(..Housekeeping(ws, ..Utc(now + ((hours + 1) * 3600)), "purged"), "housekeeping's pass "_(hours + 1)_" hours on") Quit
		Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Workspace WHERE id = ?", ws), "purged", "the workspace is purged, its row kept")
		Do $$$AssertEquals(..Footprint(ws, 0), ..Footprint("", 0), "no row of it is left in any other table")
		Do $$$AssertEquals($Data(^Contrast.Effect(ws))_$Data(^Contrast.OrderRelease(ws))_$Data(^Contrast.Seq(ws))_$Data(^Contrast.ProductRecord(ws))_$Data(^Contrast.RaiseAsked(ws)), "00000", "none of its globals is left")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Visitor WHERE visitorId = ? AND sourceHash IS NULL", visitor.visitorId), 1, "the visitor's row is kept without its address hash")
		Do ..Refused(visitor, "GET", "/workspace", , , 410, "workspace_expired", "a call with the purged visitor's cookie")
	} Catch ex {
		Do $$$AssertFailure("TestExpiry raised "_ex.DisplayString())
	}
	If ..Value("SELECT state FROM Contrast_Data.Visitor WHERE visitorId = ?", visitor.visitorId) = "active" {
		Do $$$LogMessage("the test stopped before its visitor expired: "_visitor.workspaceId_" and its visitor are removed")
		Do ..Remove(visitor)
	}
}

/// AC-50's bound on visitors: with as many active visitors as <code>CONTRAST_MAX_VISITORS</code> allows, one more is
/// refused as the demo's route refuses it, <code>429 quota_exceeded</code> with <code>details.limit</code>
/// <code>visitors</code> and <code>details.value</code> the limit, and no row is written for it. When the active
/// visitors leave room below the limit, visitors of the test's own fill it first, at most three, and are removed
/// after. Returns 0 with <var>why</var> when the limit leaves more room than that: the bound is checked on a start
/// with a low limit (F5-max3).
Method Bound(Output why As %String) As %Boolean
{
	Set why = "", max = +##class(Contrast.Setup).Setting("CONTRAST_MAX_VISITORS")
	Set active = "SELECT COUNT(*) FROM Contrast_Data.Visitor WHERE state = 'active'", room = max - ..Value(active)
	If room > 3 {
		Set why = "the bound on visitors is checked on a start whose limit leaves room for at most three more (CONTRAST_MAX_VISITORS "_max_", "_..Value(active)_" active)"
		Quit 0
	}
	Set fillers = 0
	For n = 1:1:room {
		If '..Make(10 + n, .filler) Quit
		Set fillers = n, fillers(n) = filler
	}
	If fillers = room {
		Do $$$AssertEquals(+..Value(active), max, "the active visitors are as many as the limit, "_max)
		Set rows = ..Value("SELECT COUNT(*) FROM Contrast_Data.Visitor")
		Set address = "203.0.113."_(((($Job * 7) + 20) # 250) + 1)
		Set sc = ##class(Contrast.Workspace).IssueVisitor(address, ..#CID, .visitorId, .token)
		Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
		Do $$$AssertEquals(code, "quota_exceeded", "one visitor more is refused: quota_exceeded")
		Do $$$AssertEquals(##class(Contrast.API.Errors).Status(code), 429, "answered 429")
		Do $$$AssertEquals($Select($IsObject(details): details.limit_" "_details.value, 1: ""), "visitors "_max, "details.limit visitors, details.value "_max)
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Visitor"), rows, "no visitor's row is written for it")
		If $Get(visitorId) '= "" Do ..Remove({"visitorId": (visitorId), "workspaceId": ("v-"_visitorId_"-friday")})
	}
	For n = 1:1:fillers { Do ..Remove(fillers(n)) }
	If fillers Do $$$LogMessage(fillers_" visitors of the test's own filled the limit and were removed")
	Quit 1
}

/// Whether this start is a demo start in test mode; otherwise <var>why</var> says what it is.
ClassMethod Ready(Output why As %String) As %Boolean
{
	Set why = "", demo = ##class(Contrast.Setup).Setting("CONTRAST_DEMO"), test = ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE")
	If demo '= "1" Set why = "this start is not a demo start (CONTRAST_DEMO "_demo_"): it has no visitors"
	If (why = "") && (test '= "1") Set why = "this demo start is not in test mode (CONTRAST_TEST_MODE "_test_")"
	Quit why = ""
}

/// The two visitors of the test: the fixture's, or two made here (<var>made</var> 1). Each is
/// <code>{"visitorId", "workspaceId", "token"}</code>. Returns 0 with <var>why</var> when the routes do not serve a
/// visitor's cookie yet, and with <var>why</var> "" when an assertion failed (a malformed file, a visitor not made, an
/// answer not expected).
Method Pair(Output v1 As %DynamicObject, Output v2 As %DynamicObject, Output made As %Boolean, Output why As %String) As %Boolean
{
	Set (v1, v2) = "", made = 0, why = ""
	If ##class(%File).Exists(..#VISITORS) {
		Set file = ..Json(..#VISITORS)
		If '$$$AssertTrue($IsObject(file) && $IsObject(file.visitors) && (file.visitors.%Size() >= 2), ..#VISITORS_" holds two visitors") Quit 0
		For n = 1, 2 {
			Set entry = file.visitors.%Get(n - 1), token = ""
			Set iter = entry.cookies.%GetIterator()
			While iter.%GetNext(, .cookie) { If cookie.name = ..#COOKIE Set token = cookie.value }
			Set visitor = {"visitorId": ($Piece(entry.workspaceId, "-", 2)), "workspaceId": (entry.workspaceId), "token": (token)}
			If n = 1 { Set v1 = visitor } Else { Set v2 = visitor }
		}
		Do $$$LogMessage("the fixture's visitors: "_v1.workspaceId_" and "_v2.workspaceId)
	} Else {
		If '..Make(1, .v1, .why) Quit 0
		If '..Make(2, .v2, .why) {
			Do ..Remove(v1)
			Quit 0
		}
		Set made = 1
		Do $$$LogMessage("no "_..#VISITORS_": two visitors made here, "_v1.workspaceId_" and "_v2.workspaceId)
	}
	Set ok = 1
	For visitor = v1, v2 {
		If ok Set ok = ..Served(visitor, .why)
	}
	If 'ok && made Do ..Remove(v1), ..Remove(v2)
	Quit ok
}

/// Makes a visitor and its <code>friday</code> workspace with <method>Contrast.Workspace:IssueVisitor</method>, from
/// an address of the documentation range of its own (<var>n</var> and the process), as the demo's
/// <code>POST /workspace</code> does. A refusal fails the test: <var>why</var> is then "".
Method Make(n As %Integer, Output visitor As %DynamicObject, Output why As %String) As %Boolean
{
	Set visitor = "", why = "", address = "203.0.113."_(((($Job * 7) + n) # 250) + 1)
	Set sc = ##class(Contrast.Workspace).IssueVisitor(address, ..#CID, .visitorId, .token)
	If '$$$AssertStatusOK(sc, "a visitor admitted from "_address) Quit 0
	Set visitor = {"visitorId": (visitorId), "workspaceId": ("v-"_visitorId_"-friday"), "token": (token)}
	Quit 1
}

/// Whether the routes serve <var>visitor</var>'s cookie: <code>GET /workspace</code> answers its own workspace. A
/// build that does not serve the demo yet answers <code>500</code> and logs it as not built under the request's
/// correlation id: <var>why</var> says so. Any other answer fails the test, and <var>why</var> is "".
Method Served(visitor As %DynamicObject, Output why As %String) As %Boolean
{
	Set why = ""
	$$$ThrowOnError(..Send(visitor, "GET", "/workspace", , , .status, .answer, .text, .headers))
	If (status = 500) && ..NotBuilt($Get(headers("X-CORRELATION-ID"))) {
		Set why = "the demo's workspace routes do not serve a visitor's cookie on this build (GET /workspace answers 500, logged as not built)"
		Quit 0
	}
	If '$$$AssertEquals(status, 200, "GET /workspace with the cookie of "_visitor.workspaceId_" answers 200"_$Select($IsObject(answer): " (it answered "_answer.code_": "_answer.message_")", 1: "")) Quit 0
	Quit $$$AssertEquals(answer.context.workspaceId, visitor.workspaceId, "a visitor's cookie reads its own workspace")
}

/// The release of the orders due now in <var>visitor</var>'s workspace: the one an earlier run approved, or one
/// approved now through the preview and the approval as the page sends them, of <var>orders</var> orders. "" when it
/// failed.
Method Release(visitor As %DynamicObject, orders As %Integer) As %String
{
	If '..Expect(visitor, "GET", "/releases", , , 200, .list, , "V1's releases") Quit ""
	If list.items.%Size() > 0 {
		Set releaseId = list.items.%Get(list.items.%Size() - 1).releaseId
		Do $$$LogMessage("V1's release made by an earlier run: "_releaseId)
		Quit releaseId
	}
	If '..Expect(visitor, "POST", "/releases/preview", {"selection": "due_now"}, , 200, .preview, , "V1's preview of the orders due now") Quit ""
	Do $$$AssertEquals(preview.totals.orders, orders, "the preview holds the orders due now that are ready")
	If '..Expect(visitor, "POST", "/releases", {"previewToken": (preview.previewToken)}, 1, 201, .approved, , "V1 approves the release") Quit ""
	Do $$$AssertEquals(approved.release.totals.orders, orders, "V1 released the orders due now that are ready")
	Quit approved.release.releaseId
}

/// The decision issue of the first part's shortage in <var>visitor</var>'s workspace, with its evidence revision,
/// its analysis's operation and the episode: the one an earlier run asked for, or one asked for now through the
/// analysis route (always, with <var>fresh</var> 1). Returns 0 when it failed, with <var>why</var> set when the
/// build does not analyse in a visitor's workspace at all.
Method Analysis(visitor As %DynamicObject, Output decisionIssueId As %String, Output evidenceRevision As %Integer, Output operationId As %String, Output episodeId As %String, fresh As %Boolean = 0, Output why As %String) As %Boolean
{
	Set (decisionIssueId, evidenceRevision, operationId, why) = "", ws = visitor.workspaceId
	Set generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Set episodeId = "se-"_generation_"-"_..#PART_"-1"
	Set sql = "SELECT TOP 1 id, evidenceRevision, analysisOperationId FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND episodeId = ? ORDER BY raisedAt DESC"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, ws, episodeId)
	If 'fresh && rs.%Next() {
		Set decisionIssueId = rs.%GetData(1), evidenceRevision = rs.%GetData(2), operationId = rs.%GetData(3)
		Do $$$LogMessage("the decision issue asked for by an earlier run: "_decisionIssueId)
		Quit 1
	}
	Set path = "/shortages/"_episodeId_"/analyse"
	If '$$$AssertStatusOK(..Send(visitor, "POST", path, {}, 1, .status, .started, .text, .headers), "the analysis of "_episodeId_": sent") Quit 0
	If (status = 500) && ..NotBuilt($Get(headers("X-CORRELATION-ID"))) {
		Set why = "this build does not analyse a shortage in a visitor's workspace (POST "_path_" answers 500, logged as not built)"
		Quit 0
	}
	If '$$$AssertEquals(status, 202, "the analysis of "_episodeId_" answers 202") {
		Do $$$LogMessage($Extract(text, 1, 300))
		Quit 0
	}
	Set operationId = started.operation.operationId
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, ws, episodeId)
	If '$$$AssertTrue(rs.%Next(), "the analysis made a decision issue") Quit 0
	Set decisionIssueId = rs.%GetData(1), evidenceRevision = rs.%GetData(2)
	Do $$$AssertEquals(rs.%GetData(3), operationId, "the decision issue's analysis is the operation answered")
	Do $$$AssertTrue($Match(decisionIssueId, "di-"_generation_"-"_..#PART_"-1-r[0-9]+"), "the decision issue's id: "_decisionIssueId)
	Quit 1
}

/// Whether the request of correlation id <var>cid</var> was refused because the build does not serve it: its error
/// line in the log says "not built", or is the demo's <code>demo_not_built</code>.
ClassMethod NotBuilt(cid As %String) As %Boolean
{
	Quit:cid="" 0
	Set sql = "SELECT COUNT(*) FROM Ens_Util.Log WHERE Text LIKE ? AND (Text LIKE ? OR Text LIKE ?)"
	Quit +..Value(sql, "%"_cid_"%", "%""detail"":""not built:%", "%""event"":""demo_not_built""%") > 0
}

/// Runs housekeeping's test pass with the time <var>nowUtc</var> until workspace <var>ws</var> reads <var>state</var>, at
/// most ten passes three seconds apart: a pass leaves a workspace whose lock is busy to the next. Returns the last
/// pass's status.
Method Housekeeping(ws As %String, nowUtc As %String, state As %String) As %Status
{
	For passes = 1:1:10 {
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(nowUtc)
		Quit:$$$ISERR(sc)
		Quit:..Value("SELECT state FROM Contrast_Data.Workspace WHERE id = ?", ws)=state
		Hang 3
	}
	Do $$$LogMessage("housekeeping's passes with the time "_nowUtc_": "_passes)
	Quit sc
}

/// Runs the hand-off worker's test pass until the decision issue leaves <var>from</var>, at most
/// <parameter>WAIT</parameter> seconds, and returns its state.
ClassMethod Await(ws As %String, decisionIssueId As %String, from As %String) As %String
{
	Set deadline = $ZHorolog + ..#WAIT
	For {
		Set state = ..Value("SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, decisionIssueId)
		If (state '= from) || ($ZHorolog > deadline) Quit
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Hang 2
	}
	Quit state
}

/// Runs the hand-off worker's test pass until no hand-off of <var>ws</var> is queued or running, at most
/// <parameter>WAIT</parameter> seconds, and returns how many still are.
ClassMethod Deliver(ws As %String) As %Integer
{
	Set deadline = $ZHorolog + ..#WAIT, sql = "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND state IN ('queued', 'running')"
	For {
		Set open = +..Value(sql, ws)
		If (open = 0) || ($ZHorolog > deadline) Quit
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Hang 2
	}
	Quit open
}

/// Sends one request through the gateway as <var>visitor</var>, with its cookie when it has a token: the change
/// marker on a method other than GET, a new <code>Idempotency-Key</code> when <var>keyed</var>, and <var>body</var>
/// as JSON. <var>answer</var> is the body parsed, or "".
Method Send(visitor As %DynamicObject, method As %String, path As %String, body As %DynamicObject = "", keyed As %Boolean = 0, Output status As %Integer, Output answer, Output text As %String, Output headers) As %Status
{
	Set send = {}
	If visitor.token '= "" Do send.%Set("cookie", visitor.token)
	If method '= "GET" Do send.%Set("X-Contrast-Request", "1")
	If keyed Do send.%Set("Idempotency-Key", ##class(Contrast.Test.Release).NewKey())
	Set sc = ##class(Contrast.Test.Workspace).Call(method, path, , send, body, .status, .headers, .text)
	Set answer = ##class(Contrast.Test.Workspace).Parse(text)
	Quit sc
}

/// Sends a request and asserts its status <var>want</var> and that it answers JSON. Returns 1 then, with the body and
/// the answer's headers.
Method Expect(visitor As %DynamicObject, method As %String, path As %String, body As %DynamicObject = "", keyed As %Boolean = 0, want As %Integer, Output answer As %DynamicObject, Output text As %String, name As %String, Output headers) As %Boolean
{
	Set answer = ""
	If '$$$AssertStatusOK(..Send(visitor, method, path, body, keyed, .status, .answer, .text, .headers), name_": sent") Quit 0
	If '$$$AssertEquals(status, want, name_": "_method_" "_path_" answers "_want) {
		Do $$$LogMessage($Extract(text, 1, 300))
		Quit 0
	}
	Quit $$$AssertTrue($IsObject(answer), name_": the answer is JSON")
}

/// Asserts a refusal: the status, the code, and for a bad request the field and the reason; the sentence a person
/// reads when a visit has no cookie or has expired; the request's correlation id in the body as in the header; and
/// that the answer names no visitor's workspace.
Method Refused(visitor As %DynamicObject, method As %String, path As %String, body As %DynamicObject = "", keyed As %Boolean = 0, want As %Integer, code As %String, name As %String, field As %String = "", reason As %String = "")
{
	If '..Expect(visitor, method, path, body, keyed, want, .answer, .text, name, .headers) Quit
	Do $$$AssertEquals(answer.code, code, name_": "_code)
	Set sentence = $Case(code, "visitor_required": "Open the demo page first to get a workspace.", "workspace_expired": "This demo workspace has expired; reload to start a new one.", : "")
	If sentence '= "" Do $$$AssertEquals(answer.message, sentence, name_": the sentence a person reads")
	Set cid = $Get(headers("X-CORRELATION-ID"))
	Do $$$AssertTrue((cid '= "") && (answer.correlationId = cid), name_": the body's correlation id is the header's ("_cid_")")
	If field '= "" Do $$$AssertEquals($Select($IsObject(answer.details): answer.details.field_" "_answer.details.reason, 1: ""), field_" "_reason, name_": names "_field_", "_reason)
	Do $$$AssertNotTrue(text [ "-friday", name_": the answer names no visitor's workspace")
}

/// What a workspace holds: its row's generation, revision and counts, and its rows in every other table, by table.
/// With <var>row</var> 0, only the rows of the other tables; <var>ws</var> "" gives what an empty workspace holds.
ClassMethod Footprint(ws As %String, row As %Boolean = 1) As %String
{
	Set out = ""
	If row Set out = ..Value("SELECT generation||'.'||revision||' issues '||issuesRaised||' analyses '||analysesRun||' releases '||releasesTotal||' decisions '||decisionsTotal||' resets '||resetsTotal FROM Contrast_Data.Workspace WHERE id = ?", ws)
	For i = 1:1:$Length(..#TABLES, ",") {
		Set table = $Piece(..#TABLES, ",", i)
		Set out = out_" "_table_":"_$Select(ws = "": 0, 1: ##class(Contrast.Test.API).Count(table, ws))
	}
	Quit out
}

/// Removes a visitor made here that no test used, with its workspace.
ClassMethod Remove(visitor As %DynamicObject)
{
	Set ws = visitor.workspaceId
	For i = 1:1:$Length(..#TABLES, ",") { Do ##class(Contrast.Test.API).Delete($Piece(..#TABLES, ",", i), ws) }
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
	Kill ^Contrast.Seq(ws), ^Contrast.Effect(ws), ^Contrast.ProductRecord(ws), ^Contrast.OrderRelease(ws), ^Contrast.RaiseAsked(ws)
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Visitor WHERE visitorId = ?", visitor.visitorId)
}

/// The first column of the first row of <var>sql</var>, or "".
ClassMethod Value(sql As %String, args...) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The JSON object in the file <var>path</var>, or "".
ClassMethod Json(path As %String) As %DynamicObject
{
	Set stream = ##class(%Stream.FileCharacter).%New()
	If $$$ISERR(stream.LinkToFile(path)) Quit ""
	Try { Set object = ##class(%DynamicObject).%FromJSON(stream) } Catch { Set object = "" }
	Quit object
}

/// The time now in seconds since the start of $Horolog, UTC.
ClassMethod Now() As %Integer
{
	Set ts = $ZTimeStamp
	Quit (+ts * 86400) + ($Piece(ts, ",", 2) \ 1)
}

/// <var>seconds</var> as a stored time, <code>YYYY-MM-DD hh:mm:ss</code>.
ClassMethod Stamp(seconds As %Integer) As %String
{
	Quit $ZDateTime((seconds \ 86400)_","_(seconds # 86400), 3, 1, 0)
}

/// <var>seconds</var> as housekeeping's test pass takes it, <code>YYYY-MM-DDThh:mm:ssZ</code>.
ClassMethod Utc(seconds As %Integer) As %String
{
	Quit $Translate(..Stamp(seconds), " ", "T")_"Z"
}

}
