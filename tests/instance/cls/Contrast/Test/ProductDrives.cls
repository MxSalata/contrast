/// Tests that an edit made in Supply Chain Orchestrator, through the product's own data API as a person working in the
/// product would make it, drives Contrast's next plan: the engine reads the product's lots and undelivered shipments at
/// every plan, so a lot's quantity and a shipment's expected date changed there show on the board and in "Why not?"
/// once the plan is calculated again (<code>POST /plan/refresh</code>, the page's "Calculate the plan again").
/// <p>Each test reads the product's record whole, changes one field, writes it back whole, plans again, checks what
/// moved, then writes the record it read back whole and plans again: the plan's digest and the input's digest are then
/// the ones it started from. The record is put back whatever happens in between, also when a check fails or the test
/// throws, so the product's tables are left as the test found them; the product itself sets the record's
/// <code>lastUpdatedTime</code> on each write, which is the one field that cannot be put back.</p>
/// <p>No figure is written here: what the plan should hold after an edit is what the engine plans from the product's
/// tables as they then are (<method>Contrast.Engine.Plan</method>), and every count is compared with the one read
/// before the edit, so the tests hold whichever reading of the shelf-life rule the start uses, and on a start that
/// already has a release.</p>
/// <p>A start's own first issues are still being raised and analysed for up to a minute or so after it is ready: their
/// decision tasks reach the product's workflow at its next full minute. So each test first waits until those records
/// have settled (<method>Settled</method>) and only then counts what the product has raised, and it counts again the
/// same way after the edit: the edit raises nothing when the two counts are equal.</p>
/// <p>The lot is the honey roasted cashews' lot that expires last; the orders that take it lie past the candy canes'
/// run-out, so emptying it makes ready orders' stock expire too soon without making any ingredient short and without
/// touching the candy canes' decision, on a start and after the release of the orders due now, where these tests run.
/// After the receipt of the 117 packs it is not so while a lot's last day of shelf life counts: emptying the
/// lot then ends the dark chocolate Santas' shortage, and putting it back opens a new one, with its own issue in the
/// product. The shipment is the late candy canes' (440 packs, Cocoa Ridge Chocolatiers), whose
/// expected date lies before the planning date.</p>
Class Contrast.Test.ProductDrives Extends %UnitTest.TestCase
{

/// The honey roasted cashews' lot that expires last.
Parameter LOT = "72d267dd-ac27-45aa-816b-e8d34cc4c56d";

/// The ingredient of <parameter>LOT</parameter>, as the product names it.
Parameter LOTPART = "PART011";

/// The late shipment of candy canes.
Parameter SHIPMENT = "d9882c88-e199-4d8b-a7c6-42243814230c";

/// Lakeview Supermarket's order, short of candy canes, whose "Why not?" lists the late shipment.
Parameter LAKEVIEW = "ee05a91c-f442-4a86-847b-0d0cd7c277d9";

/// The days after the planning date the shipment is moved to.
Parameter LATER = 4;

/// The correlation id of the test's plans.
Parameter CID = "c-product-drives-test-0000000001";

/// The fields the product sets itself on every write, which no comparison after a write reads.
Parameter RECORDTIMES = ",lastUpdatedTime,recordCreatedTime,";

/// The most seconds a test waits for the product's issues and tasks to settle (<method>Settled</method>): a start's
/// first issues have their tasks within about a minute, at the product's next full minute, also on a loaded machine.
Parameter SETTLEWAIT = 240;

/// The hand-off kinds that raise or cancel an issue or a task in the product: none of them may be waiting or running
/// while the product's records are counted.
Parameter TASKKINDS = ",decision_issue_raise,humidity_issue_raise,decision_task_cancel,packing_task_create,packing_task_cancel,";

/// A lot's quantity lowered in the product drives the next plan. With the lot emptied, the engine's plan of the
/// product's tables moves (its input and its plan digest); "Calculate the plan again" publishes it, and the board's
/// counts are the engine's: fewer orders ready, as many more whose stock expires too soon, the orders due now as they
/// were, no ingredient newly short and no issue raised. An order that was ready and is not any more says why in its
/// "Why not?": the cashews' stock expires too soon. Put back, the next plan has the digest and the input digest the
/// test started from, and the board its counts.
Method TestLotQuantity()
{
	Set path = "scdata/v1/productinventories/"_..#LOT, kept = ""
	Try {
		Set context = ##class(Contrast.Workspace).Context("base")
		Quit:'$$$AssertTrue($IsObject(context), "the base workspace has its plan")
		Set raised = ..Settled("before the edit")
		Quit:raised=""
		Set before = ..CurrentPlan(), board = ..Board()
		Quit:'$$$AssertTrue($IsObject(before) && $IsObject(board), "the plan and the board are read before the edit")
		Quit:'$$$AssertEquals(..Product("GET", path, "", .status, .kept), 200, "the product's data API gives the lot ("_status_")")
		Quit:'$$$AssertEquals(kept.productId, ..#LOTPART, "the lot is the honey roasted cashews'")
		Quit:'$$$AssertTrue(kept.quantity > 0, "the lot holds "_kept.quantity_" units")
		Set changed = ..Body(kept)
		Do changed.%Set("quantity", 0, "number")
		Quit:'$$$AssertEquals(..Product("PUT", path, changed, .status), 200, "the product takes the lot emptied ("_status_")")
		Do ..Product("GET", path, "", , .now)
		Quit:'$$$AssertEquals(+now.quantity, 0, "the product holds the lot at 0")

		Set expected = ..Planned(context)
		Quit:'$$$AssertTrue($IsObject(expected), "the engine plans the product's tables as they are now")
		Do $$$AssertNotEquals(expected.inputsHash, before.inputsHash, "the plan's input moves with the lot")
		Do $$$AssertNotEquals(expected.planDigest, before.planDigest, "the plan moves with the lot")
		Set answer = ..Refresh()
		Quit:'$$$AssertTrue($IsObject(answer) && answer.published, "calculating the plan again publishes a new plan")
		Set after = ..CurrentPlan()
		Do $$$AssertEquals(after.planDigest, expected.planDigest, "the new plan is the engine's plan of the product's tables")
		Do $$$AssertEquals(after.inputsHash, expected.inputsHash, "made from the input as the product now holds it")
		Set moved = ..Board()
		Do $$$AssertEquals(..Counts(moved), ..Counts(expected.summary), "the board counts the new plan's orders")
		Set fewer = ..Count(board, "ready") - ..Count(moved, "ready")
		Do $$$AssertTrue(fewer > 0, "fewer orders are ready: "_fewer_" fewer")
		Do $$$AssertEquals(..Count(moved, "no_lasting_stock") - ..Count(board, "no_lasting_stock") + ..Count(moved, "short") - ..Count(board, "short"), fewer, "the orders no longer ready are counted as short or as stock that expires too soon: none is lost from the board")
		Do $$$AssertEquals(..DueNow(moved), ..DueNow(board), "the orders due now are as they were")
		Do $$$AssertEquals(..Settled("after the edit"), raised, "no ingredient became short and no issue was raised")
		Set orderId = ..NoLongerReady(before.id, after.id)
		If $$$AssertNotEquals(orderId, "", "an order that was ready is not any more") {
			Set why = ..Evidence(orderId)
			If $$$AssertTrue($IsObject(why), "its ""Why not?"" answers") {
				Do $$$AssertEquals(why.order.state, "no_lasting_stock", "its stock expires too soon")
				Do $$$AssertTrue(..Blocks(why, ..#LOTPART, "shelf_life"), "it names the honey roasted cashews, whose usable stock does not last")
			}
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Quit:'$IsObject(kept)
	Do ..PutBack(path, kept, "the lot")
	Try {
		Set answer = ..Refresh()
		Do $$$AssertTrue($IsObject(answer) && answer.published, "calculating the plan again with the lot put back publishes a plan")
		Set back = ..CurrentPlan()
		Do $$$AssertEquals(back.planDigest, before.planDigest, "the plan's digest is the one the test started from")
		Do $$$AssertEquals(back.inputsHash, before.inputsHash, "and its input digest")
		Do $$$AssertEquals(..Counts(..Board()), ..Counts(board), "the board counts the orders as before the edit")
		Do $$$AssertEquals(..Settled("after the lot was put back"), raised, "and nothing was raised")
	} Catch ex {
		Do $$$AssertFailure("the plan after the lot was put back threw: "_ex.DisplayString())
	}
}

/// An inbound shipment's expected date moved in the product past the planning date drives what Contrast shows of it.
/// The plan's input moves with the date and its orders do not, so "Calculate the plan again" keeps the plan it has
/// ("Nothing changed: the plan stands."); "Why not?" reads the product's tables at each read, and lists the shipment
/// with the new date, no longer past it, and still past its promised date. Put back, the input's digest and "Why
/// not?" are as the test found them.
Method TestShipmentDate()
{
	Set path = "scdata/v1/supplyshipments/"_..#SHIPMENT, kept = ""
	Try {
		Set context = ##class(Contrast.Workspace).Context("base")
		Quit:'$$$AssertTrue($IsObject(context), "the base workspace has its plan")
		Set raised = ..Settled("before the edit")
		Quit:raised=""
		Set before = ..CurrentPlan()
		Set first = ..Inbound(..Evidence(..#LAKEVIEW), ..#SHIPMENT)
		Quit:'$$$AssertTrue($IsObject(first), "Lakeview Supermarket's ""Why not?"" lists the late shipment")
		Quit:'$$$AssertTrue(first.pastEta && first.pastCommitted, "past its expected and its promised date before the edit")
		Quit:'$$$AssertEquals(..Product("GET", path, "", .status, .kept), 200, "the product's data API gives the shipment ("_status_")")
		Quit:'$$$AssertEquals(kept.status, "Shipped", "the shipment is on its way")
		Set later = $ZDate($ZDateH(context.planningDate, 3) + ..#LATER, 3)
		Set changed = ..Body(kept)
		Do changed.%Set("estimatedTimeOfArrival", later_"T09:00:00Z")
		Quit:'$$$AssertEquals(..Product("PUT", path, changed, .status), 200, "the product takes the new expected date ("_status_")")
		Do ..Product("GET", path, "", , .now)
		Quit:'$$$AssertEquals($Extract(now.estimatedTimeOfArrival, 1, 10), later, "the product holds the new expected date")

		Set expected = ..Planned(context)
		Quit:'$$$AssertTrue($IsObject(expected), "the engine plans the product's tables as they are now")
		Do $$$AssertNotEquals(expected.inputsHash, before.inputsHash, "the plan's input moves with the date")
		Do $$$AssertEquals(expected.planDigest, before.planDigest, "no order changes with it")
		Set answer = ..Refresh()
		Quit:'$$$AssertTrue($IsObject(answer), "calculating the plan again answers")
		Do $$$AssertEquals(answer.published, 0, "the plan stands: nothing is published")
		Do $$$AssertEquals(..CurrentPlan().id, before.id, "the board keeps its plan")
		Set moved = ..Inbound(..Evidence(..#LAKEVIEW), ..#SHIPMENT)
		If $$$AssertTrue($IsObject(moved), "the shipment is still listed") {
			Do $$$AssertEquals($Extract(moved.eta, 1, 10), later, """Why not?"" gives the new expected date")
			Do $$$AssertEquals(moved.pastEta, 0, "no longer past its expected date")
			Do $$$AssertEquals(moved.pastCommitted, 1, "still past its promised date")
		}
		Do $$$AssertEquals(..Settled("after the edit"), raised, "nothing was raised")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Quit:'$IsObject(kept)
	Do ..PutBack(path, kept, "the shipment")
	Try {
		Set again = ..Planned(context)
		Do $$$AssertEquals(again.inputsHash, before.inputsHash, "with the date put back, the plan's input is the one the test started from")
		Do $$$AssertEquals(again.planDigest, before.planDigest, "and the plan")
		Set answer = ..Refresh()
		Do $$$AssertEquals($Select($IsObject(answer): answer.published, 1: ""), 0, "calculating the plan again keeps the plan")
		Set back = ..Inbound(..Evidence(..#LAKEVIEW), ..#SHIPMENT)
		Do $$$AssertEquals($Select($IsObject(back): back.eta_" "_back.pastEta, 1: ""), first.eta_" "_first.pastEta, """Why not?"" gives the expected date as before")
	} Catch ex {
		Do $$$AssertFailure("the reads after the shipment was put back threw: "_ex.DisplayString())
	}
}

// ---- Helpers ----

/// Writes <var>kept</var>, the record as the test first read it, back whole to <var>path</var>, and checks that the
/// product then holds it as it was, but for the times it sets itself on a write. Asserts, never throws.
Method PutBack(path As %String, kept As %DynamicObject, what As %String)
{
	Try {
		Do $$$AssertEquals(..Product("PUT", path, ..Body(kept), .status), 200, what_" is written back as it was read ("_status_")")
		Do ..Product("GET", path, "", , .now)
		Do $$$AssertEquals(..Differs(kept, now), "", "the product holds "_what_" as the test found it, but for the times it sets on a write")
	} Catch ex {
		Do $$$AssertFailure(what_" could not be written back: "_ex.DisplayString())
	}
}

/// One call of the product's own REST API, at the address and with the sign-in Contrast's own calls use (the setting
/// <code>CONTRAST_PRODUCT_API_BASE</code> and the production credential <code>ContrastProductAPI</code>), as any client
/// of the product's data API makes it. Returns the HTTP status (0 when no answer came) and, as <var>status</var>, the
/// same with the product's message; <var>record</var> is the answer when it is a JSON object.
ClassMethod Product(method As %String, path As %String, payload As %DynamicObject, Output status As %String, Output record As %DynamicObject) As %Integer
{
	Set record = "", status = "no answer"
	Set base = ##class(Contrast.Setup).Setting("CONTRAST_PRODUCT_API_BASE")
	Set rest = $Piece(base, "://", 2, *), host = $Piece(rest, "/"), prefix = "/"_$Piece(rest, "/", 2, *)
	Set:$Extract(prefix, *)="/" prefix = $Extract(prefix, 1, *-1)
	Set credential = ##class(Ens.Config.Credentials).%OpenId("ContrastProductAPI")
	Quit:'$IsObject(credential) 0
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece(host, ":"), request.Port = $Select($Piece(host, ":", 2) '= "": $Piece(host, ":", 2), 1: 80)
	Set request.Username = credential.Username, request.Password = credential.Password, request.Timeout = 30
	Do request.SetHeader("Accept", "application/json")
	If $IsObject(payload) {
		Set request.ContentType = "application/json"
		Do request.EntityBody.Write(payload.%ToJSON())
	}
	Quit:$$$ISERR(request.Send(method, prefix_"/"_path)) 0
	Set code = request.HttpResponse.StatusCode, data = request.HttpResponse.Data
	Try {
		Do:$IsObject(data) data.Rewind()
		Set answer = $Select($IsObject(data) && (data.Size > 0): {}.%FromJSON(data), 1: "")
		Set:$IsObject(answer)&&answer.%IsA("%DynamicObject") record = answer
	} Catch {}
	Set status = code_$Select($IsObject(record) && (code >= 300): " "_record.%Get("Message"), 1: "")
	Quit code
}

/// The record as a body to write: a copy of <var>record</var> without <code>issues</code>, which the product refuses on
/// a write.
ClassMethod Body(record As %DynamicObject) As %DynamicObject
{
	Set body = {}.%FromJSON(record.%ToJSON())
	Do:body.%IsDefined("issues") body.%Remove("issues")
	Quit body
}

/// The first field, in name order, in which <var>a</var> and <var>b</var> differ, the times the product sets on a
/// write left out at every depth; "" when none does.
ClassMethod Differs(a As %DynamicObject, b As %DynamicObject) As %String
{
	Set one = ..Plain(a).%ToJSON(), two = ..Plain(b).%ToJSON()
	Quit:one=two ""
	Set x = {}.%FromJSON(one), y = {}.%FromJSON(two)
	Kill names
	For object = x, y {
		Set iter = object.%GetIterator()
		While iter.%GetNext(.key) { Set names(key) = "" }
	}
	Set key = "", found = ""
	For {
		Set key = $Order(names(key)) Quit:key=""
		Set p = $Select(x.%IsDefined(key): $Select($IsObject(x.%Get(key)): x.%Get(key).%ToJSON(), 1: x.%Get(key)), 1: "")
		Set q = $Select(y.%IsDefined(key): $Select($IsObject(y.%Get(key)): y.%Get(key).%ToJSON(), 1: y.%Get(key)), 1: "")
		If p '= q Set found = key Quit
	}
	Quit found
}

/// A copy of a record or array with the product's record times removed at every depth.
ClassMethod Plain(value As %DynamicAbstractObject) As %DynamicAbstractObject [ Private ]
{
	If value.%IsA("%DynamicArray") {
		Set out = []
		Set iter = value.%GetIterator()
		While iter.%GetNext(.i, .item) {
			If $IsObject(item) { Do out.%Push(..Plain(item)) } Else { Do out.%Push(item, value.%GetTypeOf(i)) }
		}
		Quit out
	}
	Set out = {}
	Set iter = value.%GetIterator()
	While iter.%GetNext(.key, .item) {
		Continue:..#RECORDTIMES[(","_key_",")
		If $IsObject(item) { Do out.%Set(key, ..Plain(item)) } Else { Do out.%Set(key, item, value.%GetTypeOf(key)) }
	}
	Quit out
}

/// The base workspace's current plan run: <code>{id, planDigest, inputsHash}</code>, or "".
ClassMethod CurrentPlan() As %DynamicObject
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT r.id, r.planDigest, r.inputsHash FROM Contrast_Data.PlanRun r, Contrast_Data.Workspace w WHERE w.id = 'base' AND r.workspaceId = w.id AND r.id = w.currentPlanId")
	Quit:'rs.%Next() ""
	Quit {"id": (rs.id), "planDigest": (rs.planDigest), "inputsHash": (rs.inputsHash)}
}

/// The plan the engine makes now from the product's tables for the base workspace, published nowhere.
ClassMethod Planned(context As %DynamicObject) As %DynamicObject
{
	Set sc = ##class(Contrast.Engine).Plan("base", context.generation, ..#CID, .plan)
	Quit $Select($$$ISOK(sc): plan, 1: "")
}

/// <code>POST /plan/refresh</code>, as the page's "Calculate the plan again" sends it: its answer, or "" when it is
/// not a 200 with a JSON body.
ClassMethod Refresh() As %DynamicObject
{
	Set sc = ##class(Contrast.Test.Workspace).Call("POST", "/plan/refresh", "", {"X-Contrast-Request": "1"}, , .code, , .text)
	Quit:$$$ISERR(sc)||(code '= 200) ""
	Quit {}.%FromJSON(text)
}

/// The board's summary (<code>GET /board</code>), or "".
ClassMethod Board() As %DynamicObject
{
	Set sc = ##class(Contrast.Test.Workspace).Call("GET", "/board", "", , , .code, , .text)
	Quit:$$$ISERR(sc)||(code '= 200) ""
	Quit {}.%FromJSON(text).summary
}

/// An order's "Why not?" (<code>GET /orders/&lt;id&gt;/evidence</code>), or "".
ClassMethod Evidence(orderId As %String) As %DynamicObject
{
	Set sc = ##class(Contrast.Test.Workspace).Call("GET", "/orders/"_orderId_"/evidence", "", , , .code, , .text)
	Quit:$$$ISERR(sc)||(code '= 200) ""
	Quit {}.%FromJSON(text)
}

/// The shipment <var>shipmentId</var> as an evidence answer lists it, or "".
ClassMethod Inbound(evidence As %DynamicObject, shipmentId As %String) As %DynamicObject
{
	Quit:'$IsObject(evidence) ""
	Set iter = evidence.inbound.%GetIterator(), found = ""
	While iter.%GetNext(, .item) { If item.shipmentId = shipmentId Set found = item Quit }
	Quit found
}

/// Whether an evidence answer names <var>partId</var> as a blocker with <var>cause</var>.
ClassMethod Blocks(evidence As %DynamicObject, partId As %String, cause As %String) As %Boolean
{
	Set iter = evidence.blockers.%GetIterator(), found = 0
	While iter.%GetNext(, .item) { If (item.partId = partId) && (item.cause = cause) Set found = 1 Quit }
	Quit found
}

/// The orders of one state in a summary, as the board (<code>byState.&lt;state&gt;.orders</code>) or the engine's plan
/// (<code>byState</code>, a list of <code>{state, orders}</code>) gives them.
ClassMethod Count(summary As %DynamicObject, state As %String) As %Integer
{
	Set by = summary.byState
	If by.%IsA("%DynamicObject") Quit +by.%Get(state).orders
	Set iter = by.%GetIterator(), n = 0
	While iter.%GetNext(, .item) { Set:item.state=state n = +item.orders }
	Quit n
}

/// The four states' order counts of a summary, as one text.
ClassMethod Counts(summary As %DynamicObject) As %String
{
	Set out = ""
	For state = "ready", "short", "no_lasting_stock", "released" { Set out = out_state_" "_..Count(summary, state)_"; " }
	Quit out
}

/// The orders due now, by state, of the board's summary, as one text.
ClassMethod DueNow(summary As %DynamicObject) As %String
{
	Set out = "", iter = summary.dueGroups.%GetIterator()
	While iter.%GetNext(, .group) {
		Continue:(group.group '= "overdue")&&(group.group '= "today")
		Set out = out_group.group_": "_group.ready.orders_" ready, "_group.short.orders_" short, "_group.%Get("no_lasting_stock").orders_" expire, "_group.released.orders_" released; "
	}
	Quit out
}

/// The base workspace's decision issues and shortage episodes, and the product's issues and workflow tasks, counted.
ClassMethod Raised() As %String
{
	Set out = ""
	For sql = "SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base'", "SELECT COUNT(*) FROM Contrast_Data.ShortageEpisode WHERE workspaceId = 'base'", "SELECT COUNT(*) FROM SC_Data.Issue", "SELECT COUNT(*) FROM EnsLib_Workflow.TaskResponse" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql)
		Set out = out_$Select(rs.%Next(): rs.%GetData(1), 1: "?")_" "
	}
	Quit out
}

/// What the product has raised (<method>Raised</method>) once its records have settled: no decision issue of the base
/// workspace still being raised or analysed, no hand-off that raises or cancels an issue or a task waiting or running
/// (<parameter>TASKKINDS</parameter>) while the hand-off worker can claim it, and the same counts read three times over
/// four seconds. When they have not
/// settled within <parameter>SETTLEWAIT</parameter> seconds it records a failure that says what was still moving, and
/// returns "".
Method Settled(when As %String) As %String
{
	Set deadline = $ZHorolog + ..#SETTLEWAIT, seen = "", same = 0, busy = ""
	While $ZHorolog < deadline {
		Set counts = ..Raised(), busy = ..Busy()
		Set same = $Select((busy = "") && (counts = seen): same + 1, 1: 0), seen = counts
		Quit:same>=2
		Hang 2
	}
	Quit:same>=2 seen
	Do $$$AssertFailure("the product's issues and tasks did not settle "_when_" within "_..#SETTLEWAIT_" seconds (counted "_seen_$Select(busy '= "": "; still moving:"_busy, 1: "")_")")
	Quit ""
}

/// The base workspace's decision issues still being raised or analysed and its hand-offs of <parameter>TASKKINDS</parameter>
/// running, or waiting while the hand-off worker's item is enabled, each as " kind/state"; "" when there are none. A
/// hand-off that waits while the item is disabled (a start that holds the worker) cannot move, so it raises nothing.
ClassMethod Busy() As %String
{
	Set out = "", worker = +$Get(^Ens.Runtime("ConfigItem", "Contrast.BS.HandoffWorker", "IsEnabled"))
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT subjectKind, state FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND state IN ('raising', 'analysing')")
	While rs.%Next() { Set out = out_" "_rs.subjectKind_"/"_rs.state }
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT kind, state FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND state IN ('queued', 'running')")
	While rs.%Next() { Set:(..#TASKKINDS[(","_rs.kind_","))&&(worker || (rs.state = "running")) out = out_" "_rs.kind_"/"_rs.state }
	Quit out
}

/// The first order, by queue position, that is ready in plan <var>was</var> and not ready in plan <var>now</var>.
ClassMethod NoLongerReady(was As %String, now As %String) As %String
{
	Set sql = "SELECT a.orderId FROM Contrast_Data.PlanLine a, Contrast_Data.PlanLine b WHERE a.workspaceId = 'base' AND a.planId = ? AND a.state = 'ready' AND b.workspaceId = 'base' AND b.planId = ? AND b.orderId = a.orderId AND b.state <> 'ready' ORDER BY b.position"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, was, now)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

}
