/// Instance tests of <code>GET /orders/{orderId}/first</code>, through the gateway as the page calls it: what if an
/// order went first, on the base workspace as a first start leaves it.
/// <p>Every test needs the base workspace with nothing received or released (revision 0) and is skipped otherwise.
/// None changes the workspace: the route records nothing, and <method>TestNothingRecorded</method> holds that. Where a
/// figure can be read from the engine it is: the route's answer is compared with <code>order_first_json</code> run in
/// this instance on the workspace's own input, so the tests hold whichever reading of the shelf life's last day the
/// start uses.</p>
Class Contrast.Test.OrderFirst Extends %UnitTest.TestCase
{

/// The workspace the scenario friday names.
Parameter WS = "base";

/// Lakeview Supermarket's order, queue 93, due today: the order marked on the board.
Parameter MARKED = "ee05a91c-f442-4a86-847b-0d0cd7c277d9";

/// The eight figures and the count of other changes, in the answer's order.
Parameter FIGURES = "ordersGained,gainedDueNow,basketsGained,ordersLost,lostDueNow,basketsLost,netOrders,netBaskets,otherChanged";

/// The answer for the marked order equals the description's example of the route, but the context and what the
/// example leaves out (each list of orders keeps its first three, the rest counted in more); its tag is answered
/// with 304.
Method TestExampleOnFriday()
{
	If '..FirstStart() Quit
	Set status = ..Http(..Path(..#MARKED, ""), , .headers, .text)
	If '$$$AssertEquals(status, 200, "the route answers 200: "_$Extract(text, 1, 300)) Quit
	Set answer = {}.%FromJSON(text)
	Set example = ..Example()
	If '$$$AssertTrue($IsObject(example), "the description's example of the route is readable") Quit
	Do ..Cut(answer.gained), ..Cut(answer.lost)
	Do answer.%Remove("context"), example.%Remove("context")
	Do $$$AssertEquals(..Canonical(answer.%ToJSON()), ..Canonical(example.%ToJSON()), "the answer equals the description's example")
	Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "private, no-cache", "workspace data: private, no-cache")
	Set tag = $Get(headers("ETAG"))
	Do $$$AssertTrue($Match(tag, """pl-[0-9]+-[0-9]+\.[0-9]+\.[0-9a-f]{16}"""), "the tag names the plan, the revision and the body's digest: "_tag)
	Set status = ..Http(..Path(..#MARKED, ""), tag, .headers, .text)
	Do $$$AssertEquals(status_" "_$Length(text), "304 0", "the tag sent back answers 304 with no body")
}

/// The marked order goes first and is ready; the route's figures and lists are the engine's own on the workspace's
/// input; somebody pays (a ready order becomes short), gained, lost and net agree with the two plans' ready orders, and
/// the answer says nothing is recorded and which rules it used.
Method TestMarkedOrder()
{
	If '..FirstStart() Quit
	Set answer = ..Read(..#MARKED, "")
	If '$IsObject(answer) Quit
	Set engine = ..Engine(..#MARKED)
	If '$$$AssertTrue($IsObject(engine), "the engine answers on the workspace's input") Quit
	Set order = answer.order
	Do $$$AssertEquals(order.orderId_" "_order.customerName_" "_order.position_" "_order.positionFirst_" "_order.state_" "_order.stateFirst_" "_order.helps, ..#MARKED_" Lakeview Supermarket 93 1 short ready 1", "Lakeview Supermarket's order, queue 93, short, is ready first")
	Do $$$AssertEquals(..Figures(answer), ..Figures(engine), "the figures are the engine's")
	Do $$$AssertEquals(..Ids(answer.gained)_" / "_..Ids(answer.lost), ..Ids(engine.gained)_" / "_..Ids(engine.lost), "the orders gained and lost are the engine's")
	Do $$$AssertTrue(answer.ordersLost >= 1, "somebody pays: "_answer.ordersLost_" ready order(s) become short")
	Do $$$AssertEquals(answer.netOrders, answer.readyAfter.orders - answer.readyBefore.orders, "net orders are the change in ready orders")
	Do $$$AssertEquals(answer.netBaskets, answer.readyAfter.baskets - answer.readyBefore.baskets, "net baskets are the change in ready baskets")
	Do $$$AssertEquals(answer.readyBefore.orders, ..Value("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state = 'ready'", ..#WS, ..Ws("currentPlanId")), "the ready orders before are the plan's")
	Do $$$AssertEquals(answer.%GetTypeOf("recorded")_" "_answer.recorded, "boolean 0", "recorded is false")
	Set rules = answer.rulesInForce
	Do $$$AssertEquals(rules.priorityRule_" "_rules.shelfLifeDays_" "_rules.planningDate, "committed_placed_id 21 2026-12-11", "the rules the look used")
	Do $$$AssertTrue((rules.shelfLifeLastDay = "counts") || (rules.shelfLifeLastDay = "too_soon"), "the reading of the last day is named: "_rules.shelfLifeLastDay)
	Set lost = answer.lost.orders.%Get(0)
	Do $$$AssertTrue($IsObject(lost) && (lost.customerName '= "") && (lost.shortOf.%Size() >= 1), "the first order that pays is named with what it becomes short of")
}

/// A look writes nothing: the plan id, the workspace's revision, the plan runs, the audit and the effect cache are as
/// they were.
Method TestNothingRecorded()
{
	If '..FirstStart() Quit
	Set before = ..State()
	Set answer = ..Read(..#MARKED, "")
	If '$IsObject(answer) Quit
	Set answer = ..Read(..Later(), "")
	Do $$$AssertEquals(..State(), before, "the plan, the revision, the plan runs, the audit and the effects are as they were")
}

/// An order whose stock does not last long enough for its ship date is not helped by going first: the answer says so
/// and the order stays not ready.
Method TestNotHelped()
{
	If '..FirstStart() Quit
	Set orderId = ..Value("SELECT TOP 1 orderId FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state = 'no_lasting_stock' ORDER BY position", ..#WS, ..Ws("currentPlanId"))
	If '$$$AssertTrue(orderId '= "", "the plan has an order with no lasting stock") Quit
	Set answer = ..Read(orderId, "")
	If '$IsObject(answer) Quit
	Set order = answer.order
	Do $$$AssertEquals(order.helps_" "_order.state_" "_order.stateFirst, "0 no_lasting_stock no_lasting_stock", "going first does not help it")
	Do $$$AssertTrue(order.shortOf.%Size() >= 1, "it names what the order is still short of")
	Do $$$AssertEquals(..Figures(answer), ..Figures(..Engine(orderId)), "the figures are the engine's")
}

/// An order due after the planning date keeps its ship date and boundary for the shelf-life check, and says so.
Method TestKeepsShipDate()
{
	If '..FirstStart() Quit
	Set orderId = ..Later()
	If '$$$AssertTrue(orderId '= "", "the plan has a short order due later, short only of what earlier orders took") Quit
	Set answer = ..Read(orderId, "")
	If '$IsObject(answer) Quit
	Set order = answer.order
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT shipDateForPlanning, boundaryDate FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND orderId = ?", ..#WS, ..Ws("currentPlanId"), orderId)
	Do rs.%Next()
	Set ship = $ZDate(rs.%GetData(1), 3), boundary = $ZDate(rs.%GetData(2), 3)
	Do $$$AssertEquals(order.keepsShipDate_" "_order.shipDateForPlanning_" "_order.boundary, "1 "_ship_" "_boundary, "it keeps its ship date and boundary")
	Do $$$AssertEquals(order.helps_" "_order.stateFirst, "1 ready", "it is ready first")
}

/// The refusals: a parameter that is not taken or not valid answers 400 naming it; an id that is not an open order of
/// the plan answers 404, whatever its form.
Method TestRefusals()
{
	Do ..Refused(..Path(..#MARKED, "?listLimit=51"), 400, "listLimit out_of_range")
	Do ..Refused(..Path(..#MARKED, "?listLimit=x"), 400, "listLimit malformed")
	Do ..Refused(..Path(..#MARKED, "?other=1"), 400, "other unknown")
	Do ..Refused(..Path("not-an-order", ""), 404, "")
	Do ..Refused(..Path("00000000-0000-4000-8000-000000000000", ""), 404, "")
	Set closed = ..Value("SELECT TOP 1 uid FROM SC_Data.SalesOrder WHERE orderStatus NOT IN ('Open', 'PartialShip')")
	If closed '= "" Do ..Refused(..Path($ZConvert(closed, "L"), ""), 404, "")
	Set status = ..Http(..Path(..#MARKED, "?listLimit=0"), , , .text)
	Set answer = {}.%FromJSON(text)
	Do $$$AssertEquals(status_" "_answer.gained.orders.%Size()_" "_answer.lost.orders.%Size()_" "_(answer.lost.more = answer.ordersLost), "200 0 0 1", "listLimit 0 names no order and counts them all")
}

/// The first short order due after the planning date, short only of what earlier orders took, by queue position.
ClassMethod Later() As %String
{
	Quit ..Value("SELECT TOP 1 orderId FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state = 'short' AND dueGroup IN ('next_7_days', 'later') AND blockers NOT LIKE '%no_free_stock%' AND blockers NOT LIKE '%shelf_life%' ORDER BY position", ..#WS, ..Ws("currentPlanId"))
}

/// What a look must leave as it was: the plan id, the revision, and the counts of plan runs, audit rows and kept effects.
ClassMethod State() As %String
{
	Set effects = 0, key = ""
	For { Set key = $Order(^Contrast.Effect(..#WS, key)) Quit:key=""  Set effects = effects + 1 }
	Quit ..Ws("currentPlanId")_" "_..Ws("revision")_" "_..Value("SELECT COUNT(*) FROM Contrast_Data.PlanRun WHERE workspaceId = ?", ..#WS)_" "_..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ?", ..#WS)_" "_effects_" "_$Data(^Contrast.Effect(..#WS))
}

/// The engine's own look at <var>orderId</var> on the base workspace's input, its lists cut as the route's default.
ClassMethod Engine(orderId As %String) As %DynamicObject
{
	Set input = ##class(Contrast.Engine).BuildInput(..#WS, ..Ws("generation"), "full")
	Set request = {"orderIds": [(orderId)]}
	Set sc = ##class(Contrast.Engine).Unwrap(##class(Contrast.Engine).Call("order_first_json", input, request.%ToJSON()), .look)
	Quit $Select($$$ISOK(sc): look, 1: "")
}

/// The first three orders of a list, the rest counted in <code>more</code>, as the description's example keeps it.
ClassMethod Cut(list As %DynamicObject)
{
	While list.orders.%Size() > 3 { Do list.orders.%Remove(list.orders.%Size() - 1) }
	Set list.more = list.total - list.orders.%Size()
}

/// The figures of a look, between commas.
ClassMethod Figures(object As %DynamicObject) As %String
{
	Set out = ""
	For i = 1:1:$Length(..#FIGURES, ",") { Set out = out_$Select(i > 1: ",", 1: "")_object.%Get($Piece(..#FIGURES, ",", i)) }
	Quit out
}

/// The ids of a list's orders, in its order, between commas.
ClassMethod Ids(list As %DynamicObject) As %String
{
	Set out = "", iter = list.orders.%GetIterator()
	While iter.%GetNext(, .entry) { Set out = out_$Select(out = "": "", 1: ",")_entry.orderId }
	Quit out
}

/// The route's answer for <var>orderId</var>, or "" after a failed assertion.
Method Read(orderId As %String, query As %String) As %DynamicObject
{
	Set status = ..Http(..Path(orderId, query), , , .text)
	If '$$$AssertEquals(status, 200, "the look at "_orderId_" answers 200: "_$Extract(text, 1, 300)) Quit ""
	Quit {}.%FromJSON(text)
}

/// Asserts that <var>path</var> answers <var>status</var>; for a 400, that it names <var>detail</var> ("field reason").
Method Refused(path As %String, status As %Integer, detail As %String)
{
	Set got = ..Http(path, , , .text)
	Set body = $Select(text '= "": {}.%FromJSON(text), 1: {})
	Set details = $Select($IsObject(body.details): body.details, 1: {})
	Set said = got_$Select(detail '= "": " "_details.field_" "_details.reason, 1: "")
	Do $$$AssertEquals(said, status_$Select(detail '= "": " "_detail, 1: ""), path_" answers "_status_$Select(detail '= "": " naming "_detail, 1: ""))
}

/// The route's path for <var>orderId</var>, with <var>query</var> ("?..." or "").
ClassMethod Path(orderId As %String, query As %String) As %String
{
	Quit "/orders/"_orderId_"/first"_query
}

Method FirstStart() As %Boolean
{
	If (..Ws("revision") '= 0) || (..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ?", ..#WS) '= 0) || (..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS) '= 0) {
		Do $$$AssertSkipped("the base workspace is no longer as a first start leaves it (revision "_..Ws("revision")_")")
		Quit 0
	}
	Quit 1
}

/// The description's example of the route's answer.
ClassMethod Example() As %DynamicObject
{
	Set file = ##class(Contrast.API.Description).Path(##class(Contrast.API.Description).%GetParameter("DESCRIPTION"))
	Set document = {}.%FromJSON(##class(Contrast.REST.ApiPage).YamlAsJson(file))
	Quit document.paths.%Get("/orders/{orderId}/first").get.responses.%Get("200").content.%Get("application/json").example
}

/// <var>json</var> with its keys sorted at every level, so two texts of the same value compare equal.
ClassMethod Canonical(json As %String) As %String [ Language = python ]
{
	import json as j
	return j.dumps(j.loads(json), sort_keys=True)
}

/// A GET of <var>path</var> under the API's address, as the page sends it, with <var>tag</var> as If-None-Match when
/// given; returns the status, the headers by upper-case name and the body.
ClassMethod Http(path As %String, tag As %String = "", Output headers, Output text As %String) As %Integer
{
	Kill headers
	Set text = ""
	Set base = ##class(Contrast.Test.Health).Base()
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece($Piece(base, "/", 3), ":", 1)
	If $Piece($Piece(base, "/", 3), ":", 2) '= "" Set request.Port = $Piece($Piece(base, "/", 3), ":", 2)
	Set request.Timeout = 60, request.FollowRedirect = 0
	Do request.SetHeader("X-Correlation-Id", "c-first-test-0001")
	If tag '= "" Do request.SetHeader("If-None-Match", tag)
	Set sc = request.Get("/"_$Piece(base, "/", 4, *)_path)
	If $$$ISERR(sc) Quit 0
	Set response = request.HttpResponse
	Set name = "" For { Set name = response.GetNextHeader(name) Quit:name=""  Set headers($ZConvert(name, "U")) = response.GetHeader(name) }
	If $IsObject(response.Data) {
		While 'response.Data.AtEnd { Set text = text_response.Data.Read(32000) }
	} Else {
		Set text = response.Data
	}
	Set text = $ZConvert(text, "I", "UTF8")
	Quit response.StatusCode
}

/// A column of the base workspace's row.
ClassMethod Ws(column As %String) As %String
{
	Quit ..Value("SELECT "_column_" FROM Contrast_Data.Workspace WHERE id = ?", ..#WS)
}

/// The first column of the first row of <var>sql</var>, or "".
ClassMethod Value(sql As %String, args...) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

}
