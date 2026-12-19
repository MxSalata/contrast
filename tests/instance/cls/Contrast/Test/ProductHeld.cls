/// Tests of what Supply Chain Orchestrator holds now of a workspace's work (<class>Contrast.API.ProductHeld</class>):
/// each group read against the product's own tables on a first start, after a decision and after a release; nothing
/// written by reading, counted table by table before and after; each failure a group can say, against a server that
/// never answers and an address the product refuses, with the other groups still read; and the route's answers.
/// <p>Every figure is read from the product's own tables or calls in the same test, never written here, so the tests
/// hold whichever reading of the shelf-life rule the start uses. Only <method>AssertHeldBack</method> writes to the
/// product: it holds one lot's reserved quantity back for one read and puts it back as it was. <method>TestFailures</method> sets the product's
/// address to a server of its own that never answers, then to an address the product refuses, then to servers of its
/// own that answer as the product does while it analyses an issue and with another error, for the whole instance, and
/// puts it back.</p>
Class Contrast.Test.ProductHeld Extends %UnitTest.TestCase
{

/// The longest each step waits for what it needs, in seconds.
Parameter WAIT = 240;

/// The port, inside the instance, of the server that never answers.
Parameter SILENTPORT = 54781;

/// The correlation id of the test's reads.
Parameter CID = "c-product-held-test-000000000001";

/// On a first start, each group as the product's own tables hold it: the seven KPI definitions with the values the
/// product's own call gives, the two counts of a percentage among them; each decision issue with the product's
/// status and what raised it, and its decision task; each task with the worklist's own status and role; and no lot
/// reserved, as the product's inventory holds none.
Method TestGroupsOnStart()
{
	Try {
		Set context = ..Context()
		Quit:'$$$AssertTrue($IsObject(context), "the base workspace has its plan")
		Set row = ..FirstDecision(context)
		Quit:'$$$AssertTrue($IsObject(row) && (row.state = "awaiting_decision"), "the first shortage decision issue waits for the choice")
		Quit:'$$$AssertTrue(..Analysed(row), "the product holds the issue in workflow with its analysis")
		Do ..AssertKpis(context)
		Do ..AssertIssues(context, row, "awaiting_decision")
		Set tasks = ..AssertTasks(context)
		Do $$$AssertTrue(..HasTask(tasks, row.workflowTaskId, "shortage_decision", 1), "the decision task "_row.workflowTaskId_" is open in the worklist")
		Set lots = ..AssertLots(context)
		Do $$$AssertEquals(lots.lots_" "_lots.contrast.lots, "0 0", "no lot reserved before a release")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
}

/// Reading every group, through the route as the page does, writes nothing: the rows of every table the reads touch,
/// the product's and Contrast's, are counted before and after, with the issues' and tasks' states and the reserved
/// units.
Method TestNothingWritten()
{
	Try {
		Set context = ..Context()
		Quit:'$$$AssertTrue($IsObject(context), "the base workspace has its plan")
		Set row = ..FirstDecision(context)
		Quit:'$$$AssertTrue($IsObject(row) && (row.state = "awaiting_decision"), "the first shortage decision issue waits for the choice")
		Do ##class(Contrast.Test.ProductRecord).AwaitAnalysisEnd(row.productIssueUid)
		Set before = ..Counts()
		For group = "kpis", "issues", "tasks", "lots" {
			Set sc = ##class(Contrast.Test.API).Http("GET", "/product-held/"_group, ..#CID, .status, .headers, .text)
			Do $$$AssertEquals($$$ISOK(sc)_" "_status, "1 200", "GET /product-held/"_group)
		}
		Set after = ..Counts()
		For i = 1:1:$ListLength(before) {
			Do $$$AssertEquals($List(after, i), $List(before, i), "unchanged by reading: "_$Piece($List(before, i), "=", 1))
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
}

/// After the decision, sent as the page sends it: the issue as the product now holds it (its status read from its
/// own table), and the decision task completed in the worklist with the action it was answered with.
Method TestAfterDecision()
{
	Try {
		Set context = ..Context()
		Quit:'$$$AssertTrue($IsObject(context), "the base workspace has its plan")
		Set row = ..FirstDecision(context)
		Quit:'$$$AssertTrue($IsObject(row) && (row.state = "awaiting_decision"), "the first shortage decision issue waits for the choice")
		Quit:'$$$AssertTrue(..Analysed(row), "the product holds the issue in workflow with its analysis")
		Set code = ##class(Contrast.Test.Analysis).Decide(row, .body)
		Quit:'$$$AssertEquals(code, 202, "the decision is accepted ("_$Select($IsObject(body): body.%ToJSON(), 1: "")_")")
		Set id = row.id, taskId = row.workflowTaskId
		Kill row
		Set deadline = $ZHorolog + ..#WAIT
		While (..TaskStatus(taskId) '= "Completed") && ($ZHorolog < deadline) { Hang 1 }
		Quit:'$$$AssertEquals(..TaskStatus(taskId), "Completed", "the product completed the decision task "_taskId)
		Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", id, 0)
		// The product closes the issue once the task's answer has come back to its analysis, and its issue route gives
		// the new status from a moment after its table: wait until the window's read gives what the table holds.
		Set deadline = $ZHorolog + ..#WAIT, same = 0
		While 'same && ($ZHorolog < deadline) {
			Kill ^Contrast.ProductRecord("base", context.generation, id)
			Set table = ..IssueStatus(row.productIssueUid), read = ""
			Set iter = ##class(Contrast.API.ProductHeld).Group("issues", context, ..#CID).issues.items.%GetIterator()
			While iter.%GetNext(, .item) { Set:item.decisionIssueId=id read = item.status }
			Set same = (table = "closed") && (read = table)
			Hang:'same 5
		}
		Do $$$AssertTrue(same, "the window reads the issue closed, as the product's table holds it")
		Kill ^Contrast.ProductRecord("base", context.generation, id)
		Do ..AssertIssues(context, row, row.state)
		Set tasks = ..AssertTasks(context)
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %Action AS action FROM EnsLib_Workflow.TaskResponse WHERE ID = ?", taskId)
		Set action = $Select(rs.%Next(): rs.action, 1: "")
		Do $$$AssertNotEquals(action, "", "the worklist holds the task's action")
		Set found = 0
		Set iter = tasks.items.%GetIterator()
		While iter.%GetNext(, .task) {
			Continue:task.taskId'=taskId
			Set found = 1
			Do $$$AssertEquals(task.state_" "_task.open_" "_task.answer, "Completed 0 "_action, "the decision task as the worklist holds it after the decision")
		}
		Do $$$AssertTrue(found, "the completed decision task is listed")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
}

/// After the release of the orders due now (fixture F2): the lots and units the product's inventory holds reserved
/// for the workspace, equal to the product's own count and sum over every lot it holds reserved, and to Contrast's own
/// reservations; with one lot held back in the product, the product's figures and not Contrast's own
/// (<method>AssertHeldBack</method>); and the release's packing task open in the worklist, in the packing role.
Method TestAfterRelease()
{
	Try {
		Set context = ..Context()
		Quit:'$$$AssertTrue($IsObject(context), "the base workspace has its plan")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT workflowTaskId FROM Contrast_Data.PackingTask WHERE workspaceId = 'base' AND generation = ? AND state = 'open'", context.generation)
		Quit:'$$$AssertTrue(rs.%Next(), "the release's packing task is open")
		Set taskId = rs.workflowTaskId
		// The lots are written one at a time after the release: wait until the product holds them all.
		Set deadline = $ZHorolog + ..#WAIT
		While $ZHorolog < deadline {
			Set lots = ##class(Contrast.API.ProductHeld).Group("lots", context, ..#CID).lots
			Quit:(lots.lots>0)&&(lots.lots=lots.contrast.lots)&&(lots.units=lots.contrast.units)
			Do ##class(Contrast.BS.HandoffWorker).TestRun()
			Hang 1
		}
		Set lots = ..AssertLots(context)
		Do $$$AssertTrue(lots.lots > 0, "the release reserved lots in the product: "_lots.lots)
		Do $$$AssertEquals(lots.lots_" "_lots.units, lots.contrast.lots_" "_lots.contrast.units, "the product holds Contrast's reservations, lot for lot and unit for unit")
		Do ..AssertHeldBack(context, lots)
		Set tasks = ..AssertTasks(context)
		Do $$$AssertTrue(..HasTask(tasks, taskId, "packing", 1), "the packing task "_taskId_" is open in the worklist")
		Set iter = tasks.items.%GetIterator()
		While iter.%GetNext(, .task) {
			Do:task.taskId=taskId $$$AssertEquals(task.role, "ContrastPacking", "in the packing role")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
}

/// After the release of the orders due now (fixture F2 in test mode, whose hand-off worker is let run by this test), the
/// late delivery received and the orders it made ready released, as the judges' guide's seventh step does: the release
/// reserves units of the received lot, which Contrast adds to the product's inventory as a lot of its own. The window's
/// lots and units are the product's own, Contrast's own reservations on the product's lots equal them once each lot is
/// written, and the received lot is counted among them by its product uid.
Method TestAfterReceipt()
{
	Try {
		Set context = ..Context()
		Quit:'$$$AssertTrue($IsObject(context), "the base workspace has its plan")
		Set status = ##class(Contrast.Test.Release).Http("POST", "/receipts/preview", ##class(Contrast.Test.Receipts).Body(), , , .preview)
		Quit:'$$$AssertEquals(status, 200, "the receipt's preview answers 200")
		Set status = ##class(Contrast.Test.Release).Http("POST", "/receipts", ##class(Contrast.Test.Receipts).Body(, , preview.basis.planId), ##class(Contrast.Test.Release).NewKey(), , .receipt)
		Quit:'$$$AssertEquals(status, 201, "the late delivery is received")
		Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/preview", {"selection": "due_now"}, , , .release)
		Quit:'$$$AssertEquals(status, 200, "the release preview answers 200")
		Quit:'$$$AssertTrue(release.totals.orders > 0, "the receipt made orders due now ready: "_release.totals.orders)
		Set status = ##class(Contrast.Test.Release).Http("POST", "/releases", {"previewToken": (release.previewToken)}, ##class(Contrast.Test.Release).NewKey(), , .released)
		Quit:'$$$AssertEquals(status, 201, "the orders the receipt made ready are released")
		Set context = ..Context()
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(DISTINCT %EXACT(lotId)) AS lots, SUM(quantity) AS units FROM Contrast_Data.Reservation WHERE workspaceId = 'base' AND generation = ? AND state = 'active' AND %EXACT(lotId) IN (SELECT %EXACT(lotId) FROM Contrast_Data.ReceiptLine WHERE workspaceId = 'base')", context.generation)
		Do rs.%Next()
		Quit:'$$$AssertTrue(rs.lots > 0, "the release reserved units of the received lot, Contrast's own record: "_(+rs.lots)_" lot, "_(+rs.units)_" units")
		// The lots are written one at a time after the release: wait until the product holds them all.
		Set deadline = $ZHorolog + ..#WAIT
		While $ZHorolog < deadline {
			Set lots = ##class(Contrast.API.ProductHeld).Group("lots", context, ..#CID).lots
			Quit:(lots.lots>0)&&(lots.lots=lots.contrast.lots)&&(lots.units=lots.contrast.units)
			Do ##class(Contrast.BS.HandoffWorker).TestRun()
			Hang 1
		}
		Set lots = ..AssertLots(context)
		Do $$$AssertEquals(lots.contrast.lots_" "_lots.contrast.units, lots.lots_" "_lots.units, "Contrast's own reservations on the product's lots ("_lots.contrast.lots_" lots, "_lots.contrast.units_" units) equal the product's ("_lots.lots_", "_lots.units_"), the received lot counted by its product uid")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT LIST(%EXACT(lotId)) AS ids FROM Contrast_Data.ReceiptLine WHERE workspaceId = 'base'")
		Set received = $Select(rs.%Next(): $ListFromString(rs.ids), 1: "")
		Set uids = "", iter = lots.items.%GetIterator()
		While iter.%GetNext(, .item) { Set uids = uids_$ListBuild(item.uid) }
		Set found = ""
		For i = 1:1:$ListLength(received) {
			Set uid = ##class(Contrast.Handoff.ReceiptMirror).ProductUid($List(received, i))
			Set:$ListFind(uids, uid) found = uid
		}
		If lots.items.%Size() < lots.lots {
			Do $$$AssertSkipped("the window lists "_lots.items.%Size()_" of "_lots.lots_" lots, so the received one may stand past its end")
		} Else {
			Do $$$AssertTrue(found '= "", "the received lot is among the product's lots by its product uid ("_found_")")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
}

/// Each failure a group says: with the product's address on a server that never answers, the KPIs and the issues
/// answer no_answer within the bound of their first call, while the tasks and the lots, read from the tables, still
/// read; with an address the product refuses, the KPIs and the issues answer refused with the product's HTTP status,
/// the issues showing a record kept from an earlier read as not read now, or none when none is kept. While the product
/// analyses an issue it answers the issue's read 500, naming <code>GetIssueById</code>, and before it holds the issue
/// 404, naming the issue: the issues are read, with no failure, and the issue answered with no record; any other 500 is
/// refused, with that status. Nothing of the product is changed.
Method TestFailures()
{
	Set setting = "CONTRAST_PRODUCT_API_BASE", had = ($Data(^Contrast.Config("setting", setting), was) # 2)
	Set port = ..#SILENTPORT
	Try {
		Set context = ..Context()
		Quit:'$$$AssertTrue($IsObject(context), "the base workspace has its plan")
		Set row = ..FirstDecision(context)
		Quit:'$$$AssertTrue($IsObject(row) && (row.productIssueUid '= ""), "the first shortage decision issue is held by the product")
		Set base = ##class(Contrast.Setup).Setting(setting)
		Job ##class(Contrast.Test.ProductRecord).Silent($Job, port)
		Set deadline = $ZHorolog + 10
		While ($Get(^CacheTempContrastRecord($Job, port)) = "") && ($ZHorolog < deadline) { Hang 0.1 }
		Quit:'$$$AssertEquals($Get(^CacheTempContrastRecord($Job, port)), "listening", "a server that never answers listens")
		Kill ^Contrast.ProductRecord("base", context.generation)
		Set ^Contrast.Config("setting", setting) = "http://127.0.0.1:"_port_"/api/SC"
		For group = "kpis", "issues", "tasks", "lots" {
			Set started = $ZHorolog
			Set answer(group) = ##class(Contrast.API.ProductHeld).Group(group, context, ..#CID)
			Set took(group) = $ZHorolog - started
		}
		Do ..PutBack(setting, had, $Get(was))
		Do $$$AssertEquals(..Failure(answer("kpis")), "no_answer", "the KPIs: no answer")
		Do $$$AssertEquals(answer("kpis").%GetTypeOf("kpis"), "null", "with nothing read")
		Do $$$AssertTrue((took("kpis") >= 4.9) && (took("kpis") < 8), "after the bound of 5 s: "_$FNumber(took("kpis"), "", 2))
		Do $$$AssertEquals(..Failure(answer("issues")), "no_answer", "the issues: no answer")
		Do $$$AssertTrue((took("issues") >= 4.9) && (took("issues") < 8), "one call's bound, not one per issue: "_$FNumber(took("issues"), "", 2))
		Set listed = ""
		Set iter = answer("issues").issues.items.%GetIterator()
		While iter.%GetNext(, .item) {
			Set:item.decisionIssueId=row.id listed = item.uid_" "_item.answered
		}
		Do $$$AssertEquals(listed, row.productIssueUid_" 0", "the issues are still listed by their uid, not answered")
		Do $$$AssertEquals(..Failure(answer("tasks"))_" "_..Failure(answer("lots")), "null null", "the tasks and the lots still read")
		Do $$$AssertTrue(answer("tasks").tasks.items.%Size() > 0, "the tasks listed")

		// A good read of the issues is kept first, and is older than the seconds a kept read answers for by itself.
		Quit:'$$$AssertTrue(..Analysed(row), "the product holds the issue in workflow with its analysis")
		Kill ^Contrast.ProductRecord("base", context.generation)
		Set good = ##class(Contrast.API.ProductHeld).Group("issues", context, ..#CID)
		Hang $Parameter("Contrast.API.ProductRecord", "REUSESECONDS") + 1
		Set ^Contrast.Config("setting", setting) = base_"/no-such-contrast-test-path"
		Set refused = ##class(Contrast.API.ProductHeld).Group("kpis", context, ..#CID)
		Set kept = ##class(Contrast.API.ProductHeld).Group("issues", context, ..#CID)
		Kill ^Contrast.ProductRecord("base", context.generation)
		Set bare = ##class(Contrast.API.ProductHeld).Group("issues", context, ..#CID)
		Do ..PutBack(setting, had, $Get(was))
		Do $$$AssertEquals(..Failure(refused), "refused", "an address the product refuses: refused")
		Do $$$AssertTrue(refused.failure.httpStatus >= 400, "with the product's HTTP status: "_refused.failure.httpStatus)
		// The first shortage's issue in each of the three reads: whether answered, its status and when it was read.
		Set reads(1) = good, reads(2) = kept, reads(3) = bare
		For i = 1:1:3 {
			Set first(i) = ""
			Set iter = reads(i).issues.items.%GetIterator()
			While iter.%GetNext(, .item) {
				Set:item.decisionIssueId=row.id first(i) = item.answered_" "_item.status_" "_item.readAt
			}
		}
		Do $$$AssertEquals(..Failure(good)_" "_$Piece(first(1), " ", 1, 2), "null 1 workflow", "the issues read, the first shortage's in workflow")
		Set status = $Select(kept.%GetTypeOf("failure") = "object": kept.failure.httpStatus, 1: "none")
		Do $$$AssertEquals(..Failure(kept)_" "_status, "refused "_refused.failure.httpStatus, "the issues refused, with the product's HTTP status")
		Do $$$AssertEquals(first(2), "0 "_$Piece(first(1), " ", 2, 3), "the record kept from the good read, shown as not read now, with that read's time")
		Do $$$AssertNotEquals($Piece(first(2), " ", 3), kept.readAt, "older than the group's read")
		Do $$$AssertEquals(..Failure(bare)_" "_$Piece(first(3), " ", 1, 2), "refused 1 ", "with nothing kept: refused, and answered with no record")

		// The product's answers to an issue's read while it analyses the issue and while it does not hold the issue yet,
		// and a 500 of another kind, each from a server of the test's own that answers every request so ({uid} is the
		// uid the request names); nothing is kept from an earlier read.
		Set body("running") = {"Message": "", "errors": [{"error": "ERROR #5002: ObjectScript error: <UNDEFINED>GetIssueById+2"}]}.%ToJSON()
		Set body("unheld") = {"Status": "Error", "Message": "No Issue with uid [{uid}] was found."}.%ToJSON()
		Set body("other") = {"Message": "Internal Server Error"}.%ToJSON()
		Set code("running") = 500, code("unheld") = 404, code("other") = 500
		For case = "running", "unheld", "other" {
			Set reads(case) = ""
			Quit:'$$$AssertTrue(..Answering(case, code(case), body(case), .port), "a server that answers "_code(case)_" ("_case_") listens")
			Kill ^Contrast.ProductRecord("base", context.generation)
			Set ^Contrast.Config("setting", setting) = "http://127.0.0.1:"_port_"/api/SC"
			Set reads(case) = ##class(Contrast.API.ProductHeld).Group("issues", context, ..#CID)
			Do ..PutBack(setting, had, $Get(was))
			Do $$$AssertTrue(..Answered(case) > 0, "the issue reads reached that server ("_case_")")
		}
		Kill ^Contrast.ProductRecord("base", context.generation)
		Quit:'$$$AssertTrue($IsObject(reads("running")) && $IsObject(reads("unheld")) && $IsObject(reads("other")), "every server answered")
		For case = "running", "unheld" {
			Set seen = ""
			Set iter = reads(case).issues.items.%GetIterator()
			While iter.%GetNext(, .item) {
				Set:item.decisionIssueId=row.id seen = item.answered_" "_item.status
			}
			Do $$$AssertEquals(..Failure(reads(case))_" "_seen, "null 1 ", "an issue "_$Select(case = "running": "still analysed", 1: "the product does not hold yet")_": no failure, and answered with no record now")
		}
		Set status = $Select(reads("other").%GetTypeOf("failure") = "object": reads("other").failure.httpStatus, 1: "none")
		Do $$$AssertEquals(..Failure(reads("other"))_" "_status, "refused 500", "another 500: refused, with its status")
		Set again = ##class(Contrast.API.ProductHeld).Group("kpis", context, ..#CID)
		Do $$$AssertEquals(..Failure(again), "null", "read again once the address is back")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..PutBack(setting, had, $Get(was))
	Set ^CacheTempContrastRecord($Job, ..#SILENTPORT) = "stop"
	Do ..Answered("running"), ..Answered("unheld"), ..Answered("other")
	Hang 1.5
	Kill ^CacheTempContrastRecord($Job)
}

/// The route through the gateway, as a browser calls it: each group answers 200 with its members in order and
/// <code>Cache-Control: no-store</code>; a group that is not one answers 404, an unknown parameter 400, both in the
/// API's error shape.
Method TestRoute()
{
	Set members = "group,readFrom,readAt,failure,%,context"
	For group = "kpis", "issues", "tasks", "lots" {
		Set name = "GET /product-held/"_group
		Set sc = ##class(Contrast.Test.API).Http("GET", "/product-held/"_group, ..#CID, .status, .headers, .text)
		If '$$$AssertStatusOK(sc, name_": the gateway answers") Continue
		Do $$$AssertEquals(status, 200, name_": status")
		Set body = ##class(Contrast.Test.API).Parse(text)
		If '$$$AssertTrue($IsObject(body), name_": the body is JSON") Continue
		Do $$$AssertEquals(##class(Contrast.Test.API).Keys(body), $Replace(members, "%", group), name_": every member, in order, and no other")
		Do $$$AssertEquals(body.group_" "_body.%GetTypeOf("failure"), group_" null", name_": read")
		Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "no-store", name_": kept by no cache")
	}
	For case = $ListBuild("/product-held/nothing", 404, "not_found"), $ListBuild("/product-held/kpis?foo=1", 400, "bad_request") {
		Set name = "GET "_$List(case, 1)
		Set sc = ##class(Contrast.Test.API).Http("GET", $List(case, 1), ..#CID, .status, .headers, .text)
		If '$$$AssertStatusOK(sc, name_": the gateway answers") Continue
		Do $$$AssertEquals(status, $List(case, 2), name_": status")
		Set body = ##class(Contrast.Test.API).Parse(text)
		Do $$$AssertEquals($Select($IsObject(body): body.code, 1: ""), $List(case, 3), name_": code")
	}
}

// ---- What each group must hold, read from the product's own tables ----

/// The KPIs group against the product's definitions table and its own values call, KPI by KPI.
Method AssertKpis(context As %DynamicObject)
{
	Set answer = ##class(Contrast.API.ProductHeld).Group("kpis", context, ..#CID)
	Quit:'$$$AssertEquals(..Failure(answer), "null", "the KPIs read")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Core_Analytics_KPI.KpiDefinition WHERE name %STARTSWITH 'Contrast' ORDER BY name")
	Set want = ""
	While rs.%Next() { Set want = want_$ListBuild(rs.name) }
	Set have = "", percentages = 0
	Set iter = answer.kpis.items.%GetIterator()
	While iter.%GetNext(, .kpi) {
		Set have = have_$ListBuild(kpi.name)
		Do $$$AssertTrue(kpi.read, kpi.name_": its value read")
		Do ##class(Contrast.Product.Kpi).Values(kpi.name, 0, ..#CID, .status, .message, .values)
		Set first = $Select($IsObject(values) && (values.%Size() > 0): values.%Get(0), 1: "")
		Continue:'$$$AssertTrue($IsObject(first), kpi.name_": the product's own call gives a value")
		Do $$$AssertEquals(kpi.value, +first.value, kpi.name_": the product's value")
		If kpi.valueType = "percentage" {
			Set percentages = percentages + 1
			Do $$$AssertEquals(kpi.rawValue_" of "_kpi.baseValue, (+first.details.rawValue)_" of "_(+first.details.baseValue), kpi.name_": its two counts")
			Do $$$AssertTrue(kpi.baseValue > 0, kpi.name_": counted out of some records")
		}
	}
	Do $$$AssertEquals(..Sorted(have), ..Sorted(want), "every KPI definition whose name starts Contrast, and no other")
	Do $$$AssertEquals(percentages, 2, "the two percentages, the suppliers on time")
}

/// The issues group against Contrast's decision issues of the generation and the product's issue table: each issue
/// held by the product read with the status and trigger its table holds; <var>row</var>'s with our state
/// <var>state</var> and its decision task.
Method AssertIssues(context As %DynamicObject, row As Contrast.Data.DecisionIssue, state As %String)
{
	// The product answers an issue's read with no record while that issue's analysis runs (the damp spell's, in the
	// first minutes): read again until it gives every issue it holds.
	Set deadline = $ZHorolog + ..#WAIT
	For {
		Set answer = ##class(Contrast.API.ProductHeld).Group("issues", context, ..#CID), whole = 1
		If $IsObject(answer.issues) {
			Set iter = answer.issues.items.%GetIterator()
			While iter.%GetNext(, .item) { Set:(item.uid'="")&&(item.status="") whole = 0 }
		}
		Quit:whole||($ZHorolog>deadline)
		Hang 5
	}
	Quit:'$$$AssertEquals(..Failure(answer), "null", "the issues read")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND generation = ? AND simulated = 0", context.workspaceId, context.generation)
	Do rs.%Next()
	Do $$$AssertEquals(answer.issues.items.%Size() + answer.issues.more, rs.n, "every decision issue of the generation")
	Set found = 0
	Set iter = answer.issues.items.%GetIterator()
	While iter.%GetNext(, .item) {
		Continue:item.uid=""
		Do $$$AssertTrue(item.answered, item.decisionIssueId_": the product answered")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT status, triggerType, triggerObjectId, impactedObjectId FROM SC_Data.Issue WHERE uid = ?", item.uid)
		Continue:'$$$AssertTrue(rs.%Next(), item.uid_" is a row of SC_Data.Issue")
		Set have = item.status_" "_item.triggerType_" "_item.triggerObjectId_" "_item.impactedObjectId
		Set want = rs.status_" "_rs.triggerType_" "_rs.triggerObjectId_" "_rs.impactedObjectId
		Do $$$AssertEquals(have, want, item.uid_": as the product's table holds it, read "_have_", table "_want)
		Continue:item.decisionIssueId'=row.id
		Set found = 1
		Do $$$AssertEquals(item.uid_" "_item.state_" "_item.about_" "_item.workflowTaskId, row.productIssueUid_" "_state_" shortage "_row.workflowTaskId, "the first shortage's issue, our state and its decision task")
		Do $$$AssertNotEquals(item.analysisStatus, "", "with its analysis's status: "_item.analysisStatus)
	}
	Do $$$AssertTrue(found, "the first shortage's decision issue is listed")
}

/// The tasks group against the product's worklist table, task by task: its status, whether it is open and its subject;
/// returns the group.
Method AssertTasks(context As %DynamicObject) As %DynamicObject
{
	Set answer = ##class(Contrast.API.ProductHeld).Group("tasks", context, ..#CID)
	Quit:'$$$AssertEquals(..Failure(answer), "null", "the tasks read") {"items": []}
	Set iter = answer.tasks.items.%GetIterator()
	While iter.%GetNext(, .task) {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %Status AS status, TaskStatus_IsComplete AS complete, %Subject AS subject FROM EnsLib_Workflow.TaskResponse WHERE ID = ?", task.taskId)
		Continue:'$$$AssertTrue(rs.%Next(), task.taskId_" is a row of EnsLib_Workflow.TaskResponse")
		Do $$$AssertEquals(task.state, rs.status, task.taskId_": the worklist's own status")
		// The title is the product's own subject, whole or without the key in brackets at its end.
		Set rest = $Extract(rs.subject, $Length(task.title) + 1, *)
		Set same = (task.title '= "") && ($Extract(rs.subject, 1, $Length(task.title)) = task.title) && ((rest = "") || (($Extract(rest, 1, 2) = " [") && ($Extract(rest, *) = "]") && ($Length(rest, "[") = 2)))
		Do $$$AssertTrue(same, task.taskId_": its title "_task.title_" is the worklist's own subject "_rs.subject)
		Do $$$AssertEquals(task.open, ('rs.complete && (rs.status '= "Completed") && (rs.status '= "Discarded")), task.taskId_": open as the worklist holds it")
	}
	Quit answer.tasks
}

/// The lots group against the product's inventory table: the count and the sum of the reserved quantity of every lot
/// the product holds reserved, which only the base workspace writes. Returns the group.
Method AssertLots(context As %DynamicObject) As %DynamicObject
{
	Set answer = ##class(Contrast.API.ProductHeld).Group("lots", context, ..#CID)
	Quit:'$$$AssertEquals(..Failure(answer), "null", "the lots read") {"lots": -1, "units": -1, "contrast": {"lots": -2, "units": -2}}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS lots, SUM(quantityReserved) AS units FROM SC_Data.ProductInventory WHERE quantityReserved > 0")
	Do rs.%Next()
	Do $$$AssertEquals(answer.lots.mirrored, 1, "the base workspace's releases are written to the product")
	Do $$$AssertEquals(answer.lots.lots_" "_answer.lots.units, rs.lots_" "_(+rs.units), "the lots and units SC_Data.ProductInventory holds reserved")
	Do $$$AssertEquals(answer.lots.items.%Size() + answer.lots.more, answer.lots.lots, "each lot listed or counted")
	Quit answer.lots
}

/// The lots group when the product's figures and Contrast's own differ: the first lot of <var>lots</var> is held back
/// in the product's inventory, its reserved quantity 0 as if its write had not run yet, then put back as it was. The
/// window then reads the product's own count and units, one lot and its units fewer, and not Contrast's own.
Method AssertHeldBack(context As %DynamicObject, lots As %DynamicObject)
{
	Quit:'$$$AssertTrue(lots.items.%Size() > 0, "a lot to hold back")
	Set uid = lots.items.%Get(0).uid
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT quantityReserved FROM SC_Data.ProductInventory WHERE uid = ?", uid)
	Quit:'$$$AssertTrue(rs.%Next(), uid_" is a row of SC_Data.ProductInventory")
	Set kept = rs.quantityReserved
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.ProductInventory SET quantityReserved = 0 WHERE uid = ?", uid)
	If $$$AssertEquals(rs.%SQLCODE_" "_rs.%ROWCOUNT, "0 1", uid_" held back in the product") {
		Try {
			Set held = ..AssertLots(context)
			Do $$$AssertEquals(held.lots_" "_held.units, (lots.lots - 1)_" "_(lots.units - kept), "one lot held back: the product's own figures, one lot and "_(+kept)_" units fewer")
			Do $$$AssertNotEquals(held.lots_" "_held.units, held.contrast.lots_" "_held.contrast.units, "and not Contrast's own, "_held.contrast.lots_" lots and "_held.contrast.units_" units")
		} Catch ex {
			Do $$$AssertFailure("the read with a lot held back threw: "_ex.DisplayString())
		}
	}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.ProductInventory SET quantityReserved = ? WHERE uid = ?", kept, uid)
	Do $$$AssertEquals(rs.%SQLCODE_" "_rs.%ROWCOUNT, "0 1", uid_" put back as it was, "_kept_" reserved")
}

/// The bound of 5 s holds for the whole issues group, kept records or not: with a good read of each issue kept, older
/// than the seconds a kept read answers for by itself, and the product's address on a server that never answers, the
/// group answers no_answer within one call's bound, not one per issue, and each issue shows its kept record as not
/// read now, with that read's time and status. Nothing of the product is changed.
Method TestOneBoundForTheGroup()
{
	Set setting = "CONTRAST_PRODUCT_API_BASE", had = ($Data(^Contrast.Config("setting", setting), was) # 2)
	Set port = ..#SILENTPORT
	Try {
		Set context = ..Context()
		Quit:'$$$AssertTrue($IsObject(context), "the base workspace has its plan")
		Set row = ..FirstDecision(context)
		Quit:'$$$AssertTrue($IsObject(row) && (row.productIssueUid '= ""), "the first shortage decision issue is held by the product")
		Quit:'$$$AssertTrue(..Analysed(row), "the product holds the issue in workflow with its analysis")
		// A good read of every issue the product holds is kept first.
		Kill ^Contrast.ProductRecord("base", context.generation)
		Set good = ##class(Contrast.API.ProductHeld).Group("issues", context, ..#CID)
		Set held = 0, iter = good.issues.items.%GetIterator()
		While iter.%GetNext(, .item) {
			If item.answered && (item.%GetTypeOf("status") = "string") Set held = held + 1, kept(item.decisionIssueId) = item.readAt_" "_item.status
		}
		// The issues of a first start are read from it, never counted here: with one only, one call's bound is all
		// there is to see, and the test says so.
		Quit:'$$$AssertTrue(held >= 1, "issues read with their record: "_held)
		Do:held<2 $$$LogMessage("only one issue is held by the product on this start, so the group's bound is the one call's")
		Hang $Parameter("Contrast.API.ProductRecord", "REUSESECONDS") + 1
		Job ##class(Contrast.Test.ProductRecord).Silent($Job, port)
		Set deadline = $ZHorolog + 10
		While ($Get(^CacheTempContrastRecord($Job, port)) = "") && ($ZHorolog < deadline) { Hang 0.1 }
		Quit:'$$$AssertEquals($Get(^CacheTempContrastRecord($Job, port)), "listening", "a server that never answers listens")
		Set ^Contrast.Config("setting", setting) = "http://127.0.0.1:"_port_"/api/SC"
		Set started = $ZHorolog
		Set silent = ##class(Contrast.API.ProductHeld).Group("issues", context, ..#CID)
		Set took = $ZHorolog - started
		Do ..PutBack(setting, had, $Get(was))
		Do $$$AssertEquals(..Failure(silent), "no_answer", "the issues: no answer")
		Do $$$AssertTrue((took >= 4.9) && (took < 8), "one call's bound for the "_held_" issues with a kept record, not one each: "_$FNumber(took, "", 2))
		Set iter = silent.issues.items.%GetIterator()
		While iter.%GetNext(, .item) {
			Continue:'$Data(kept(item.decisionIssueId))
			Do $$$AssertEquals(item.answered_" "_item.readAt_" "_item.status, "0 "_kept(item.decisionIssueId), "issue "_item.decisionIssueId_" shows its kept record, not read now")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..PutBack(setting, had, $Get(was))
	Set ^CacheTempContrastRecord($Job, port) = "stop"
	Hang 1.5
	Kill ^CacheTempContrastRecord($Job)
}

// ---- Helpers ----

/// The base workspace's context, or "" when it has no plan.
ClassMethod Context() As %DynamicObject
{
	Quit ##class(Contrast.Workspace).Context("base")
}

/// The base workspace's first shortage decision issue of the generation of <var>context</var>, once it waits for the
/// choice (or has gone past it), with its product uid and task; "" when there is none within <parameter>WAIT</parameter>
/// seconds.
ClassMethod FirstDecision(context As %DynamicObject) As Contrast.Data.DecisionIssue
{
	Set sql = "SELECT TOP 1 id FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND generation = ? AND subjectKind = 'shortage' AND simulated = 0 ORDER BY raisedAt, id"
	Set deadline = $ZHorolog + ..#WAIT, id = ""
	While (id = "") && ($ZHorolog < deadline) {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, context.generation)
		If rs.%Next() { Set id = rs.id } Else { Hang 1 }
	}
	If id = "" Quit ""
	Quit ##class(Contrast.Test.ProductRecord).AwaitChoice(id)
}

/// Waits, at most <parameter>WAIT</parameter> seconds, until the product's analysis of <var>row</var>'s issue has
/// ended and the product's issue read gives it in workflow with its analysis, as the shortage view's record reads it
/// (<method>Contrast.Test.ProductRecord.TestReadFromProduct</method> waits the same way); its kept read is then removed.
ClassMethod Analysed(row As Contrast.Data.DecisionIssue) As %Boolean
{
	Do ##class(Contrast.Test.ProductRecord).AwaitAnalysisEnd(row.productIssueUid)
	Set deadline = $ZHorolog + ..#WAIT, ready = 0
	While 'ready && ($ZHorolog < deadline) {
		Kill ^Contrast.ProductRecord("base", row.generation, row.id)
		Set record = ##class(Contrast.API.ProductRecord).Record(row, ..#CID)
		Set ready = $IsObject(record.issue) && (record.issue.status = "workflow") && $IsObject(record.analysis)
		Hang:'ready 5
	}
	Kill ^Contrast.ProductRecord("base", row.generation, row.id)
	Quit ready
}

/// Whether <var>tasks</var> lists task <var>taskId</var> of kind <var>kind</var>, open or not as <var>open</var> says.
ClassMethod HasTask(tasks As %DynamicObject, taskId As %String, kind As %String, open As %Boolean) As %Boolean
{
	Set iter = tasks.items.%GetIterator(), found = 0
	While iter.%GetNext(, .task) {
		If (task.taskId = taskId) && (task.kind = kind) && (task.open = open) Set found = 1
	}
	Quit found
}

/// The status of issue <var>uid</var> in the product's issue table.
ClassMethod IssueStatus(uid As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT status FROM SC_Data.Issue WHERE uid = ?", uid)
	Quit $Select(rs.%Next(): rs.status, 1: "")
}

/// The status of task <var>taskId</var> in the product's worklist table.
ClassMethod TaskStatus(taskId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %Status AS status FROM EnsLib_Workflow.TaskResponse WHERE ID = ?", taskId)
	Quit $Select(rs.%Next(): rs.status, 1: "")
}

/// A group's failure reason, or <code>null</code> when it was read.
ClassMethod Failure(answer As %DynamicObject) As %String
{
	If answer.%GetTypeOf("failure") = "null" Quit "null"
	Quit answer.failure.reason
}

/// Every table a read touches, counted, as <code>name=count</code>, with the issues' and tasks' states and the units
/// reserved, so a changed state shows as well as a new row.
ClassMethod Counts() As %List
{
	Set list = ""
	For sql = "SELECT COUNT(*) FROM SC_Data.Issue", "SELECT COUNT(*) FROM SC_Core_Data_Internal.IssueAnalysis",
		"SELECT COUNT(*) FROM EnsLib_Workflow.TaskResponse", "SELECT COUNT(*) FROM SC_Data.ProductInventory",
		"SELECT COUNT(*) FROM SC_Core_Analytics_KPI.KpiDefinition", "SELECT SUM(quantityReserved) FROM SC_Data.ProductInventory",
		"SELECT LIST(%EXACT(status)) FROM SC_Data.Issue", "SELECT LIST(%Status) FROM EnsLib_Workflow.TaskResponse",
		"SELECT COUNT(*) FROM Contrast_Data.DecisionIssue", "SELECT COUNT(*) FROM Contrast_Data.Reservation",
		"SELECT COUNT(*) FROM Contrast_Data.PackingTask", "SELECT COUNT(*) FROM Contrast_Data.Handoff" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql)
		Set value = $Select(rs.%SQLCODE < 0: "error "_rs.%SQLCODE, rs.%Next(): rs.%GetData(1), 1: "")
		Set list = list_$ListBuild($Piece(sql, " ", 2, *)_"="_value)
	}
	Quit list
}

/// The names of <var>list</var> in order, comma separated.
ClassMethod Sorted(list As %List) As %String
{
	For i = 1:1:$ListLength(list) { Set sorted($List(list, i)) = "" }
	Set text = "", name = ""
	For {
		Set name = $Order(sorted(name))
		Quit:name=""
		Set text = text_$Select(text = "": "", 1: ",")_name
	}
	Quit text
}

/// Starts the test's server <var>name</var> in a job (<method>Answer</method>), answering every request with
/// <var>code</var> and the JSON body <var>body</var>, and waits until it listens; <var>port</var> is its port.
ClassMethod Answering(name As %String, code As %Integer, body As %String, Output port As %Integer) As %Boolean
{
	Kill ^IRIS.Temp.ContrastTestHeld(name)
	Set port = ""
	Job ##class(Contrast.Test.ProductHeld).Answer(name, code, body)::10
	If '$Test Quit 0
	For i = 1:1:100 {
		Set port = $Get(^IRIS.Temp.ContrastTestHeld(name, "port"))
		Quit:port'=""
		Quit:$Data(^IRIS.Temp.ContrastTestHeld(name, "ended"))
		Hang 0.2
	}
	Quit port '= ""
}

/// Stops the test's server <var>name</var>, if it runs, waits for it to end and returns how many requests it answered.
ClassMethod Answered(name As %String) As %Integer
{
	If $Data(^IRIS.Temp.ContrastTestHeld(name, "port")) && '$Data(^IRIS.Temp.ContrastTestHeld(name, "ended")) {
		Set ^IRIS.Temp.ContrastTestHeld(name, "stop") = 1
		For i = 1:1:100 {
			Quit:$Data(^IRIS.Temp.ContrastTestHeld(name, "ended"))
			Hang 0.2
		}
	}
	Set count = +$Get(^IRIS.Temp.ContrastTestHeld(name, "answered"))
	Kill ^IRIS.Temp.ContrastTestHeld(name)
	Quit count
}

/// Runs in a job: an HTTP server on the loopback, on a port the system picks, that answers every request with status
/// <var>code</var> and the JSON body <var>body</var>, <code>{uid}</code> in it replaced by the last segment of the
/// request's path, until it is told to stop (or a minute has passed). It keeps under <var>name</var> its port and how
/// many requests it answered, nothing of the requests themselves.
ClassMethod Answer(name As %String, code As %Integer, body As %String) [ Language = python ]
{
	import socket, time, iris, urllib.parse
	box = iris.gref("^IRIS.Temp.ContrastTestHeld")
	answered = 0
	try:
		listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
		listener.bind(("127.0.0.1", 0))
		listener.listen(8)
		listener.settimeout(0.2)
		box.set([name, "port"], listener.getsockname()[1])
	except Exception as error:
		box.set([name, "error"], str(error)[:300])
		box.set([name, "ended"], 1)
		return
	def reply(request):
		line = request.split(b"\r\n", 1)[0].decode("latin-1").split(" ")
		path = line[1] if len(line) > 1 else ""
		uid = urllib.parse.unquote(path.split("?", 1)[0].rstrip("/").rsplit("/", 1)[-1])
		content = str(body).replace("{uid}", uid).encode()
		head = "HTTP/1.1 %d Test\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n"
		return (head % (int(code), len(content))).encode() + content
	ends = time.time() + 60
	while box.data([name, "stop"]) == 0 and time.time() < ends:
		try:
			connection, _ = listener.accept()
		except socket.timeout:
			continue
		connection.settimeout(5)
		data = b""
		try:
			while b"\r\n\r\n" not in data and len(data) < 65536:
				chunk = connection.recv(4096)
				if not chunk:
					break
				data += chunk
			connection.sendall(reply(data))
			answered += 1
			box.set([name, "answered"], answered)
		except OSError:
			pass
		try:
			connection.close()
		except OSError:
			pass
	listener.close()
	box.set([name, "ended"], 1)
}

/// Puts setting <var>name</var> back as it was: <var>value</var> when <var>had</var>, otherwise no stored value.
ClassMethod PutBack(name As %String, had As %Boolean, value As %String)
{
	If had {
		Set ^Contrast.Config("setting", name) = value
	} Else {
		Kill ^Contrast.Config("setting", name)
	}
}

}
