/// Instance tests of <code>GET /calendar</code>, called through the gateway as the page calls it, against
/// <code>GET /board</code> on the same plan: every count of the calendar adds up to the board's figure of the same
/// name, state by state, and every day holds exactly the board's rows of that committed ship date.
/// <p><method>TestSums</method>, <method>TestHorizon</method>, <method>TestPart</method> and
/// <method>TestEmptyPlan</method> need an instance in F1's state and change nothing. <method>TestFollowsPlan</method>
/// runs with <code>CONTRAST_TEST_MODE</code> 1 on an instance of its own: it releases the orders due now and records
/// the guide's receipt in the base workspace. <method>TestVisitor</method> runs on a demo start with the fixture's two
/// visitors (F5). The reference's figures are read by key from the copied <code>extras.json</code>.</p>
Class Contrast.Test.Calendar Extends %UnitTest.TestCase
{

/// Where the instance holds the copies of <code>tests/reference/</code>.
Parameter REFERENCE = "/tmp/contrast-reference/";

/// Where the fixture with visitors leaves them: <code>{"visitors": [{"workspaceId", "cookies": [{"name",
/// "value"}]}, ...]}</code>.
Parameter VISITORS = "/tmp/contrast-fixture/visitors.json";

/// The order states in their order on screen.
Parameter STATES = "ready,short,no_lasting_stock,released";

/// The guide's shipment: Prairie Crunch Snacks, 117 packs of candy canes, expected on the planning date.
Parameter SHIPMENT = "a91f55ee-528e-43a5-9dfc-97b445ea05e6";

/// 1 when <method>OnBeforeAllTests</method> disabled the hand-off worker's item, so it is enabled again afterwards.
Property WorkerHeld As %Boolean [ InitialExpression = 0 ];

/// On a fresh Friday start the calendar's days add up to the board: the days up to the planning date to its first tab
/// (97 orders), the next seven days to its second (84) and the later days with the last bucket to its third (323),
/// state by state, orders and baskets, each equal to the reference's figures; every day holds exactly the board's rows
/// of that date in each state, its due group and the parts that stop them first; each tab's dates hold its counts; the
/// grid by store holds the board's rows of each store, and the undelivered shipments, with their dates and flags, hold
/// what the data holds. The Friday's window, tab dates and shipment figures are the design's.
Method TestSums()
{
	Set extras = ..Reference("extras.json")
	If '$$$AssertTrue($IsObject(extras), "extras.json is at "_..#REFERENCE) Quit
	If '..Both("", "", .board, .calendar) Quit
	Do $$$AssertEquals(calendar.context.workspaceId, "base", "the base workspace's calendar")
	Do $$$AssertEquals(..Keys(calendar), "context,planningDate,window,totals,ranges,days,beyond,stores,shipments,part,shortParts", "the answer's fields, in their order")
	Do ..AssertSums(board, calendar, "", "Friday")

	// The reference's figures, by key: the first tab is the overdue and today groups, then the next seven days, then later.
	Set byGroup = extras.fridayStatesByDueGroup
	Do ..Tabs(calendar, .tab)
	For s = 1:1:$Length(..#STATES, ",") {
		Set state = $Piece(..#STATES, ",", s)
		Set want = byGroup.overdue.%Get(state).orders + byGroup.today.%Get(state).orders_" "_(byGroup.overdue.%Get(state).baskets + byGroup.today.%Get(state).baskets)
		Do $$$AssertEquals(..Pair(tab(1, state)), want, "the reference: the first tab's "_state)
		Do $$$AssertEquals(..Pair(tab(2, state)), byGroup.next7Days.%Get(state).orders_" "_byGroup.next7Days.%Get(state).baskets, "the reference: the next seven days' "_state)
		Do $$$AssertEquals(..Pair(tab(3, state)), byGroup.later.%Get(state).orders_" "_byGroup.later.%Get(state).baskets, "the reference: the later days' "_state)
	}
	Set orders = ""
	For t = 1:1:3 Set orders = orders_$Select(t = 1: "", 1: " ")_($List(tab(t), 1) - $List(tab(t, "released"), 1))
	Do $$$LogMessage("the three tabs from the calendar's days: "_orders)
	Set want = ""
	For groups = "overdue today", "next7Days", "later" {
		Set open = 0
		For g = 1:1:$Length(groups, " ") {
			For state = "ready", "short", "no_lasting_stock" Set open = open + byGroup.%Get($Piece(groups, " ", g)).%Get(state).orders
		}
		Set want = want_$Select(want = "": "", 1: " ")_open
	}
	Do $$$AssertEquals(orders, want, "the three tabs' open orders not released are the reference's")

	// The Friday's dates and shipments as the design draws them.
	Do $$$AssertEquals(calendar.window.from_" "_calendar.window.to, "2026-12-05 2027-01-03", "the Friday's window: from its first order, 30 days")
	Do $$$AssertEquals(calendar.beyond.from_" "_calendar.beyond.to_" "_calendar.beyond.orders, "2027-01-04 2027-01-25 145", "the Friday's last bucket")
	Set got = ""
	For t = 0:1:2 {
		Set range = calendar.ranges.%Get(t)
		Set got = got_range.tab_" "_range.from_" "_range.to_" "_range.unreleased.orders_";"
	}
	Do $$$AssertEquals(got, "due_now 2026-12-05 2026-12-11 97;next_7_days 2026-12-12 2026-12-18 84;later 2026-12-19 2027-01-25 323;", "the Friday's tabs: their dates and counts")
	Set (n, pastEta, pastCommitted, overdue, short, before) = 0
	Set iter = calendar.shipments.%GetIterator()
	While iter.%GetNext(, .shipment) {
		Set n = n + 1, pastEta = pastEta + shipment.pastEta, pastCommitted = pastCommitted + shipment.pastCommitted
		Set overdue = overdue + shipment.overdue, short = short + shipment.carriesShortPart, before = before + shipment.beforeWindow
	}
	Do $$$AssertEquals(n_" "_pastEta_" "_pastCommitted_" "_overdue_" "_short_" "_before, "110 48 22 22 10 3", "the Friday's shipments: undelivered, past their expected date, past their promised date, overdue by the promised date, carrying candy canes, expected before the window")
}

/// The calendar follows the plan: after the release of the orders due now through the routes, and again after the
/// guide's receipt of 117 packs of candy canes, it answers from the plan the board answers from, its sums are the
/// board's again (the released orders counted released on their days), the released orders it counts are those of the
/// board's released tab, and the received shipment is no longer among the undelivered ones. Needs
/// <code>CONTRAST_TEST_MODE</code> 1 and the Friday with nothing released and the shipment not received.
Method TestFollowsPlan()
{
	If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "this test runs with CONTRAST_TEST_MODE 1") Quit
	Set generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = 'base'")
	Set released = ..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = 'base' AND generation = ?", generation)
	Set received = ..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = 'base' AND generation = ? AND shipmentId = ?", generation, ..#SHIPMENT)
	If '$$$AssertEquals(released_" "_received, "0 0", "nothing is released and the guide's shipment is not received (a fresh start in test mode)") Quit
	If '..Both("", "", .board, .before) Quit
	Do ..AssertSums(board, before, "", "before")
	Do $$$AssertTrue(..Listed(before, ..#SHIPMENT), "the guide's shipment is undelivered before its receipt")

	// The release of the orders due now, as the guide's sixth step makes it.
	Set status = ..Post("/releases/preview", {"selection": "due_now"}, 0, .preview)
	If '$$$AssertEquals(status, 200, "the release preview answers 200") Quit
	Set status = ..Post("/releases", {"previewToken": (preview.previewToken)}, 1, .release)
	If '$$$AssertEquals(status, 201, "the release answers 201") Quit
	If '..Both("", "", .board, .after) Quit
	Do $$$AssertNotEquals(after.context.planId, before.context.planId, "the release made a new plan, and the calendar answers from it")
	Do ..AssertSums(board, after, "", "after the release")
	Do $$$AssertEquals(after.totals.released.orders, preview.totals.orders, "the calendar counts the released orders as released")
	Do $$$AssertEquals(after.totals.released.orders, board.tabs.released, "the released orders are the board's released tab")
	Do $$$AssertEquals(after.ranges.%Get(0).unreleased.orders, board.tabs.%Get("due_now"), "the first tab's unreleased orders leave the released orders out, as the board's tab does")
	Do $$$AssertEquals(after.ranges.%Get(0).orders, after.ranges.%Get(0).counts.orders, "the first tab's orders count the released ones too, as its days do")

	// The guide's receipt.
	Set line = {"partId": "PART001", "expiryDate": "2028-12-31"}
	Do line.%Set("quantity", 117, "number")
	Set status = ..Post("/receipts", {"shipmentId": (..#SHIPMENT), "lines": [(line)]}, 1, .receipt)
	If '$$$AssertEquals(status, 201, "the receipt answers 201") Quit
	If '..Both("", "", .board, .received) Quit
	Do $$$AssertNotEquals(received.context.planId, after.context.planId, "the receipt made a new plan, and the calendar answers from it")
	Do $$$AssertEquals(received.context.planId, receipt.planId, "the plan the receipt names")
	Do ..AssertSums(board, received, "", "after the receipt")
	Do $$$AssertTrue('..Listed(received, ..#SHIPMENT), "the received shipment is no longer undelivered")
	Do $$$AssertEquals(received.shipments.%Size(), after.shipments.%Size() - 1, "one undelivered shipment fewer")
}

/// On a demo start, each visitor's calendar is its own workspace's: its context and plan are the visitor's, its sums
/// are the visitor's board's, and without a cookie the route answers <code>401 visitor_required</code>. Needs the
/// fixture's two visitors (F5).
Method TestVisitor()
{
	If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_DEMO"), "1", "this test runs on a demo start") Quit
	If '$$$AssertTrue(##class(%File).Exists(..#VISITORS), "the fixture's visitors are at "_..#VISITORS) Quit
	Set file = ..Reference(..#VISITORS)
	If '$$$AssertTrue($IsObject(file) && $IsObject(file.visitors) && (file.visitors.%Size() >= 2), "the file holds two visitors") Quit
	Set seen = ""
	For n = 0, 1 {
		Set entry = file.visitors.%Get(n), token = ""
		Set iter = entry.cookies.%GetIterator()
		While iter.%GetNext(, .cookie) { If cookie.name = "contrast_visitor" Set token = cookie.value }
		If '$$$AssertNotEquals(token, "", "visitor "_(n + 1)_" has its cookie") Continue
		If '..Both("", token, .board, .calendar) Continue
		Set context = calendar.context
		Do $$$AssertEquals(context.workspaceId_" "_context.kind, entry.workspaceId_" visitor", "visitor "_(n + 1)_": the calendar is its own workspace's")
		Do $$$AssertEquals(context.planId, ..Value("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", entry.workspaceId), "visitor "_(n + 1)_": the workspace's current plan")
		Do $$$AssertNotEquals(context.workspaceId, seen, "the two visitors' calendars are two workspaces'")
		Set seen = context.workspaceId
		Do ..AssertSums(board, calendar, token, "visitor "_(n + 1))
	}
	Set sc = ##class(Contrast.Test.Workspace).Call("GET", "/calendar", , , , .status, .headers, .text)
	If $$$AssertStatusOK(sc, "GET /calendar with no cookie") {
		Do $$$AssertEquals(status, 401, "with no cookie: 401")
		Set body = ..Json(text)
		Do $$$AssertEquals($Select($IsObject(body): body.code, 1: ""), "visitor_required", "with no cookie: visitor_required")
	}
}

/// The window and its last bucket: by default 30 days from the earlier of the first order and the planning date, every
/// day once and in order; the orders after it are counted in the last bucket
/// with the dates they span; a short horizon still reaches the planning date plus 7 days and a long one leaves no
/// bucket; each sum holds at every horizon. The refusals name their parameter, a plan that is not the current one
/// answers <code>409 plan_changed</code>, and the tag answers <code>304</code>.
Method TestHorizon()
{
	If '..Both("", "", .board, .calendar) Quit
	Set pd = $ZDateH(calendar.planningDate, 3), workspace = calendar.context.workspaceId, planId = calendar.context.planId
	Set first = ..Value("SELECT MIN(committedShipDate) FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ?", workspace, planId)
	Set last = ..Value("SELECT MAX(committedShipDate) FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ?", workspace, planId)
	Set from = pd
	If first < from Set from = first
	Set window = calendar.window
	Do $$$AssertEquals(window.from_" "_window.to_" "_window.days_" "_window.horizon, $ZDate(from, 3)_" "_$ZDate(from + 29, 3)_" 30 30", "the default window: 30 days from its first day")
	Do $$$AssertEquals(window.firstOrderDate_" "_window.lastOrderDate, $ZDate(first, 3)_" "_$ZDate(last, 3), "the first and last committed ship dates of the plan")
	Set beyond = calendar.beyond
	If $$$AssertTrue($IsObject(beyond), "the Friday has orders after a 30-day window") {
		Set after = ..Value("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND committedShipDate > ?", workspace, planId, from + 29)
		Set firstAfter = ..Value("SELECT MIN(committedShipDate) FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND committedShipDate > ?", workspace, planId, from + 29)
		Do $$$AssertEquals(beyond.from_" "_beyond.to_" "_beyond.firstOrderDate_" "_beyond.orders, $ZDate(from + 30, 3)_" "_$ZDate(last, 3)_" "_$ZDate(firstAfter, 3)_" "_after, "the last bucket: from the day after the window to the last order, with every order after the window")
		Do $$$LogMessage("the last bucket: "_beyond.orders_" orders from "_beyond.from_" to "_beyond.to)
	}

	// A short horizon reaches the planning date plus 7 days; a long one holds every order.
	If ..Both("?horizon=8", "", .board, .short) {
		Set to = from + 7
		If to < (pd + 7) Set to = pd + 7
		Do $$$AssertEquals(short.window.from_" "_short.window.to_" "_short.window.days, $ZDate(from, 3)_" "_$ZDate(to, 3)_" "_(to - from + 1), "horizon 8: the window still reaches the planning date plus 7 days")
		Do ..AssertSums(board, short, "", "horizon 8")
	}
	If ..Both("?horizon=120", "", .board, .long) {
		Do $$$AssertEquals(long.window.to, $ZDate(from + 119, 3), "horizon 120: 120 days")
		Do $$$AssertEquals(long.%GetTypeOf("beyond"), "null", "horizon 120: no order after the window, so no last bucket")
		Do ..AssertSums(board, long, "", "horizon 120")
	}

	// The refusals, the pinned plan and the tag.
	For case = "horizon=7 horizon out_of_range", "horizon=121 horizon out_of_range", "horizon=x horizon out_of_range", "part=candy part malformed", "planId=plan planId malformed", "planId=pl-1 planId malformed" {
		Set status = ..Get("/calendar?"_$Piece(case, " ", 1), "", .answer)
		Set details = $Select($IsObject(answer.details): answer.details, 1: {})
		Do $$$AssertEquals(status_" "_answer.code_" "_details.field_" "_details.reason, "400 bad_request "_$Piece(case, " ", 2, 3), $Piece(case, " ", 1)_": 400 naming the parameter")
	}
	Set status = ..Get("/calendar?part=PART999", "", .answer)
	Do $$$AssertEquals(status_" "_answer.code, "404 not_found", "a part the data does not hold: 404")
	Set status = ..Get("/calendar?planId="_planId, "", .answer)
	Do $$$AssertEquals(status_" "_$Select($IsObject(answer.context): answer.context.planId, 1: ""), "200 "_planId, "the current plan named: 200")
	Set other = "pl-"_calendar.context.generation_"-999999"
	Set status = ..Get("/calendar?planId="_other, "", .answer)
	Set details = $Select($IsObject(answer.details): answer.details, 1: {})
	Do $$$AssertEquals(status_" "_answer.code_" "_details.currentPlanId, "409 plan_changed "_planId, "another plan named: 409 plan_changed with the current plan")
	Set status = ..Get("/calendar?planId=pl-0-1234567890", "", .answer)
	Do $$$AssertEquals(status_" "_answer.code, "409 plan_changed", "any plan id of the described form that is not the current plan: 409, not 400")
	Set status = ..Get("/calendar", "", .answer, .headers)
	Set tag = $Get(headers("ETAG"))
	Do $$$AssertTrue($Match(tag, """"_planId_"\.[0-9]+\.[0-9a-f]{16}"""), "the tag is the plan, the revision and the body's digest: "_tag)
	Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "private, no-cache", "workspace data: private, no-cache")
	Set sc = ##class(Contrast.Test.Workspace).Call("GET", "/calendar", , {"If-None-Match": (tag)}, , .status, .headers, .text)
	Do $$$AssertEquals(status_" "_$Length(text), "304 0", "the same tag answers 304 with no body")
}

/// The ingredient: with <code>part=PART001</code> the days are the same as without it (nothing is removed), each day's
/// <code>withPart</code> counts its orders with a blocker of candy canes, the shipments that carry candy canes are
/// marked, and <code>part</code> adds them up; without a part those fields are null. The parts with an open shortage
/// are listed with the orders they stop first.
Method TestPart()
{
	If '..Both("?part=PART001", "", .board, .calendar) Quit
	Set status = ..Get("/calendar", "", .plain)
	If '$$$AssertEquals(status, 200, "the calendar without a part") Quit
	Do $$$AssertEquals(calendar.context.planId, plain.context.planId, "both on one plan")
	Do ..AssertSums(board, calendar, "", "part PART001")
	Set workspace = calendar.context.workspaceId, planId = calendar.context.planId
	Kill want
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT committedShipDate, remainingBaskets, blockers FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ?", workspace, planId)
	Set total = 0, baskets = 0
	While rs.%Next() {
		If '..HasPart(rs.blockers, "PART001") Continue
		Set want(rs.committedShipDate) = $Get(want(rs.committedShipDate)) + 1, total = total + 1, baskets = baskets + rs.remainingBaskets
	}
	Set iter = calendar.days.%GetIterator(), sum = 0
	While iter.%GetNext(.i, .day) {
		Do $$$AssertEquals(day.withPart.orders, +$Get(want($ZDateH(day.date, 3))), day.date_": orders with a blocker of candy canes")
		Do $$$AssertEquals(day.counts.%ToJSON(), plain.days.%Get(i).counts.%ToJSON(), day.date_": the same counts as without a part")
		Set sum = sum + day.withPart.orders
	}
	If $IsObject(calendar.beyond) Set sum = sum + calendar.beyond.withPart.orders
	Do $$$AssertEquals(calendar.part.orders_" "_calendar.part.baskets_" "_sum, total_" "_baskets_" "_total, "part: the plan's orders with a blocker of candy canes, and the days and the last bucket add up to them")
	Do $$$AssertEquals(calendar.part.partName_" "_calendar.part.shortageOpen, "Candy Canes (12 ct) 1", "part: its name, and its shortage is open")
	Set iter = calendar.shipments.%GetIterator(), carrying = 0, packs = 0
	While iter.%GetNext(, .shipment) {
		Set has = ..Value("SELECT COUNT(*) FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ? AND productId = 'PART001'", shipment.shipmentId) > 0
		Do $$$AssertEquals(shipment.carriesPart, has, shipment.shipmentId_": carriesPart")
		If has Set carrying = carrying + 1, packs = packs + ..Value("SELECT SUM(quantityShipped) FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ? AND productId = 'PART001'", shipment.shipmentId)
	}
	Do $$$AssertEquals(calendar.part.shipments_" "_calendar.part.packs, carrying_" "_packs, "part: the undelivered shipments of candy canes and their packs")
	Set late = 0, latePacks = 0, iter = calendar.shipments.%GetIterator()
	While iter.%GetNext(, .shipment) {
		If 'shipment.carriesPart || 'shipment.pastEta Continue
		Set late = late + 1, lines = shipment.lines.%GetIterator()
		While lines.%GetNext(, .line) { If line.partId = "PART001" Set latePacks = latePacks + line.quantity }
	}
	Do $$$AssertEquals(late_" "_latePacks, "4 1080", "the Friday: four shipments of candy canes, 1,080 packs, are past their expected date and not received")
	Do $$$LogMessage("candy canes: "_total_" orders wait for them, "_carrying_" undelivered shipments carry "_packs_" packs")
	Do $$$AssertEquals(plain.%GetTypeOf("part")_" "_plain.days.%Get(0).%GetTypeOf("withPart")_" "_plain.shipments.%Get(0).%GetTypeOf("carriesPart"), "null null null", "without a part: part, withPart and carriesPart are null")
	Set stopped = ..Value("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND primaryBlockerPartId = 'PART001'", workspace, planId)
	Do $$$AssertEquals(calendar.shortParts.%ToJSON(), "[{""partId"":""PART001"",""partName"":""Candy Canes (12 ct)"",""ordersStoppedFirst"":"_stopped_"}]", "the one part with an open shortage, and the orders it stops first")
}

/// A plan with no rows: the calendar built for the workspace's context with a plan id that holds no row has every day
/// of its window empty, totals and tabs of 0, no last bucket, no store and no part with orders to stop, and keeps its
/// window from the planning date through the planning date plus 7 days at least; a shipment expected earlier is marked
/// as before the window and moves nothing.
Method TestEmptyPlan()
{
	Set context = ##class(Contrast.Workspace).Context("base")
	If '$$$AssertTrue($IsObject(context), "the base workspace has a context") Quit
	Set empty = ##class(%DynamicObject).%FromJSON(context.%ToJSON())
	Set empty.planId = "pl-"_context.generation_"-999999"
	If '$$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ?", empty.planId), 0, "the plan id holds no row") Quit
	Set query("horizon") = 30, query("part") = "PART001"
	Set answer = ##class(Contrast.API.Calendar).Answer(empty, .query)
	Set pd = $ZDateH(context.planningDate, 3)
	Do $$$AssertEquals(answer.window.from_" "_answer.window.days_" "_answer.window.%GetTypeOf("firstOrderDate")_" "_answer.window.%GetTypeOf("lastOrderDate"), $ZDate(pd, 3)_" 30 null null", "the window starts at the planning date, with no order dates")
	Set iter = answer.shipments.%GetIterator(), faults = ""
	While iter.%GetNext(, .shipment) {
		If shipment.beforeWindow '= ((shipment.day '= "") && ($ZDateH(shipment.day, 3) < pd)) Set faults = faults_" "_shipment.shipmentId
	}
	Do $$$AssertEquals(faults, "", "each shipment expected before the planning date is marked before the window")
	Do $$$AssertEquals(answer.totals.orders_" "_answer.totals.baskets, "0 0", "no open order")
	Set iter = answer.ranges.%GetIterator(), tabs = ""
	While iter.%GetNext(, .range) { Set tabs = tabs_range.tab_" "_range.orders_" "_range.unreleased.orders_";" }
	Do $$$AssertEquals(tabs, "due_now 0 0;next_7_days 0 0;later 0 0;", "three tabs of 0")
	Do $$$AssertEquals(answer.ranges.%Get(2).%GetTypeOf("to"), "null", "the later tab ends nowhere")
	Set iter = answer.days.%GetIterator(), busy = 0
	While iter.%GetNext(, .day) { Set busy = busy + day.orders + day.blockers.%Size() + day.withPart.orders }
	Do $$$AssertEquals(answer.days.%Size()_" "_busy, "30 0", "30 empty days")
	Do $$$AssertEquals(answer.%GetTypeOf("beyond")_" "_answer.stores.%Size()_" "_answer.part.orders, "null 0 0", "no last bucket, no store, no order waiting for the part")
	Do $$$AssertEquals(answer.shortParts.%Size(), ..Value("SELECT COUNT(DISTINCT partId) FROM Contrast_Data.ShortageEpisode WHERE workspaceId = 'base' AND generation = ? AND state <> 'resolved'", context.generation), "the parts with an open shortage are still named")
	Set iter = answer.shortParts.%GetIterator(), stopped = 0
	While iter.%GetNext(, .part) { Set stopped = stopped + part.ordersStoppedFirst }
	Do $$$AssertEquals(stopped, 0, "each stops no order of an empty plan")
	Do $$$AssertTrue(answer.shipments.%Size() > 0, "the undelivered shipments are the data's, whatever the plan")
}

/// Asserts that <var>calendar</var> adds up to <var>board</var>, both of one plan: the totals, each tab state by state
/// from the days and the last bucket, the ranges with their dates, every day equal to the board's rows of its date (its
/// states, due group and the parts that stop them first), the last bucket's parts, the grid by store against the board's
/// rows of each store, and the undelivered shipments against the data. <var>token</var> is a visitor's cookie, "" for
/// none.
Method AssertSums(board As %DynamicObject, calendar As %DynamicObject, token As %String, name As %String)
{
	Do $$$AssertEquals(calendar.context.%ToJSON(), board.context.%ToJSON(), name_": the context, plan and revision of the board")
	Set summary = board.summary, pd = $ZDateH(calendar.planningDate, 3)
	Do $$$AssertEquals(calendar.planningDate, calendar.context.planningDate, name_": the planning date")
	Set want = summary.openOrders_" "_summary.openBaskets, got = calendar.totals.orders_" "_calendar.totals.baskets
	For s = 1:1:$Length(..#STATES, ",") {
		Set state = $Piece(..#STATES, ",", s)
		Set want = want_" "_..Pair(summary.byState.%Get(state)), got = got_" "_..Pair(calendar.totals.%Get(state))
	}
	Do $$$AssertEquals(got, want, name_": totals are the board's open orders and baskets by state")

	// The tabs, from the days and the last bucket, against the board's due groups and tab counts.
	Do ..Tabs(calendar, .tab)
	Set iter = summary.dueGroups.%GetIterator()
	While iter.%GetNext(, .group) {
		Set t = $Case(group.group, "overdue": 1, "today": 1, "next_7_days": 2, : 3)
		For s = 1:1:$Length(..#STATES, ",") {
			Set state = $Piece(..#STATES, ",", s)
			Set fromBoard(t, state) = ..Plus($Get(fromBoard(t, state), $ListBuild(0, 0)), $ListBuild(group.%Get(state).orders, group.%Get(state).baskets))
		}
	}
	For t = 1:1:3 {
		Set tabName = $Piece("due_now,next_7_days,later", ",", t), range = calendar.ranges.%Get(t - 1)
		Do $$$AssertEquals(range.tab, tabName, name_": range "_t_" is "_tabName)
		For s = 1:1:$Length(..#STATES, ",") {
			Set state = $Piece(..#STATES, ",", s)
			Do $$$AssertEquals(..Pair(tab(t, state)), ..Pair(fromBoard(t, state)), name_": "_tabName_" "_state_" from the days equals the board")
			Do $$$AssertEquals(..Pair(range.counts.%Get(state)), ..Pair(fromBoard(t, state)), name_": range "_tabName_" "_state)
		}
		Set open = $List(tab(t), 1) - $List(tab(t, "released"), 1)
		Do $$$AssertEquals(open_" "_range.unreleased.orders, board.tabs.%Get(tabName)_" "_board.tabs.%Get(tabName), name_": "_tabName_": the open orders not released are the board's tab")
		Do $$$AssertEquals(range.orders_" "_range.baskets_" "_range.unreleased.baskets, range.counts.orders_" "_range.counts.baskets_" "_(range.counts.baskets - range.counts.released.baskets), name_": "_tabName_": orders and baskets count every open order, unreleased leaves the released out")
	}
	Do $$$AssertEquals($List(tab(1, "released"), 1) + $List(tab(2, "released"), 1) + $List(tab(3, "released"), 1), board.tabs.released, name_": the released orders are the board's released tab")

	// The window's days, each once and in order.
	Set window = calendar.window, from = $ZDateH(window.from, 3), to = $ZDateH(window.to, 3), dates = 1
	Do $$$AssertEquals(calendar.days.%Size(), to - from + 1, name_": one day per date of the window")
	Do $$$AssertEquals(window.days, to - from + 1, name_": window.days")
	Do $$$AssertTrue(to >= (pd + 7), name_": the window reaches the planning date plus 7 days")
	Set iter = calendar.days.%GetIterator()
	While iter.%GetNext(.i, .day) {
		If $ZDateH(day.date, 3) '= (from + i) Set dates = 0
		Do $$$AssertEquals(day.overdue_" "_day.today, ($ZDateH(day.date, 3) < pd)_" "_($ZDateH(day.date, 3) = pd), name_": "_day.date_" overdue and today")
	}
	Do $$$AssertTrue(dates, name_": the days run from the window's first date to its last, one each")

	// Every day against the board's own rows of that committed ship date.
	If '..Rows(token, .row, .firstBlocker, .store, .storeName, .groupOf) Quit

	// The tabs' dates, from the board's rows: the first tab from the earlier of the first order and the planning date
	// to the planning date, the second the 7 days after it, the third from the day after them to the last order.
	Set first = $Order(row("")), last = $Order(row(""), -1)
	Set start = pd
	If (first '= "") && ($ZDateH(first, 3) < pd) Set start = $ZDateH(first, 3)
	Do $$$AssertEquals(window.from, $ZDate(start, 3), name_": the window starts at the earlier of the first order and the planning date")
	Set want = "due_now "_$ZDate(start, 3)_" "_$ZDate(pd, 3)_";next_7_days "_$ZDate(pd + 1, 3)_" "_$ZDate(pd + 7, 3)_";later "_$ZDate(pd + 8, 3)_" "_$Select((last '= "") && ($ZDateH(last, 3) > (pd + 7)): last, 1: "null")_";"
	Set got = ""
	For t = 0:1:2 {
		Set range = calendar.ranges.%Get(t)
		Set got = got_range.tab_" "_range.from_" "_$Select(range.%GetTypeOf("to") = "null": "null", 1: range.to)_";"
	}
	Do $$$AssertEquals(got, want, name_": each tab's first and last date")
	// The days that fall in each tab's dates, with the last bucket in the third, add up to the tab's counts.
	Kill inRange
	For t = 1:1:3 {
		Set inRange(t) = $ListBuild(0, 0)
		For s = 1:1:$Length(..#STATES, ",") Set inRange(t, $Piece(..#STATES, ",", s)) = $ListBuild(0, 0)
	}
	Set iter = calendar.days.%GetIterator()
	While iter.%GetNext(, .day) {
		Set found = 0
		For t = 0:1:2 {
			Set range = calendar.ranges.%Get(t)
			If (range.from ]] day.date) || ((range.%GetTypeOf("to") '= "null") && (day.date ]] range.to)) Continue
			Set found = found + 1
			Do ..AddCounts(.inRange, t + 1, day.counts)
		}
		If (found '= 1) && (day.orders > 0) Set inRange("lost") = $Get(inRange("lost"))_" "_day.date
	}
	If $IsObject(calendar.beyond) Do ..AddCounts(.inRange, 3, calendar.beyond.counts)
	Do $$$AssertEquals($Get(inRange("lost")), "", name_": every day with an order falls in exactly one tab's dates")
	For t = 1:1:3 {
		Set range = calendar.ranges.%Get(t - 1), got = "", want = ""
		For s = 1:1:$Length(..#STATES, ",") {
			Set state = $Piece(..#STATES, ",", s)
			Set got = got_..Pair($Get(inRange(t, state), $ListBuild(0, 0)))_";", want = want_..Pair(range.counts.%Get(state))_";"
		}
		Do $$$AssertEquals(got, want, name_": "_range.tab_": the days in its dates add up to its counts")
	}

	Set iter = calendar.days.%GetIterator(), mismatched = ""
	While iter.%GetNext(, .day) {
		Set date = day.date, d = $ZDateH(date, 3)
		For s = 1:1:$Length(..#STATES, ",") {
			Set state = $Piece(..#STATES, ",", s)
			If ..Pair(day.counts.%Get(state)) '= ..Pair($Get(row(date, state), $ListBuild(0, 0))) Set mismatched = mismatched_" "_date_" "_state
		}
		Set blockers = "", b = day.blockers.%GetIterator()
		While b.%GetNext(, .blocker) { Set blockers = blockers_blocker.partId_" "_blocker.orders_";" }
		If blockers '= ..Firsts(.firstBlocker, date) Set mismatched = mismatched_" "_date_" blockers"
		// A day with orders carries the due group of the board's rows of that date; an empty one the group its date has.
		Set group = $Get(groupOf(date), $Select(d < pd: "overdue", d = pd: "today", d <= (pd + 7): "next_7_days", 1: "later"))
		If day.dueGroup '= group Set mismatched = mismatched_" "_date_" dueGroup "_day.dueGroup_" not "_group
		Kill row(date), firstBlocker(date)
	}
	Do $$$AssertEquals(mismatched, "", name_": every day holds the board's rows of its date, by state, the parts that stop them first and their due group")
	Set rest = $Order(row(""))
	If $IsObject(calendar.beyond) {
		Do $$$AssertTrue((rest '= "") && ($ZDateH(rest, 3) > to), name_": the rows the days do not hold come after the window")
		Set got = 0, n = ""
		For { Set n = $Order(row(n)) Quit:n=""  Set s = "" For { Set s = $Order(row(n, s), 1, pair) Quit:s=""  Set got = got + $List(pair, 1) } }
		Do $$$AssertEquals(calendar.beyond.orders, got, name_": the last bucket holds every row after the window")
		Kill later
		Set n = ""
		For { Set n = $Order(firstBlocker(n)) Quit:n=""  Set p = "" For { Set p = $Order(firstBlocker(n, p), 1, k) Quit:p=""  Set later("beyond", p) = $Get(later("beyond", p)) + k } }
		Set blockers = "", b = calendar.beyond.blockers.%GetIterator()
		While b.%GetNext(, .blocker) { Set blockers = blockers_blocker.partId_" "_blocker.orders_";" }
		Do $$$AssertEquals(blockers, ..Firsts(.later, "beyond"), name_": the last bucket's parts that stop its orders first are the board's")
	} Else {
		Do $$$AssertEquals(rest, "", name_": no row is outside the window when there is no last bucket")
	}

	// The grid by store, against the board's rows of each store: the stores in order of their orders, most first, then
	// by name; each day's counts by state and the last bucket's.
	Kill order
	Set c = ""
	For {
		Set c = $Order(store(c)) Quit:c=""
		Set total = 0, date = ""
		For { Set date = $Order(store(c, date)) Quit:date=""  Set s = "" For { Set s = $Order(store(c, date, s), 1, k) Quit:s=""  Set total = total + k } }
		Set order(-total, storeName(c), c) = ""
	}
	Set want = "", n = ""
	For { Set n = $Order(order(n)) Quit:n=""  Set nm = "" For { Set nm = $Order(order(n, nm)) Quit:nm=""  Set c = "" For { Set c = $Order(order(n, nm, c)) Quit:c=""  Set want = want_c_" "_(-n)_";" } } }
	Set iter = calendar.stores.%GetIterator(), all = 0, faults = "", got = ""
	While iter.%GetNext(, .one) {
		Set c = one.customerId, got = got_c_" "_one.orders_";", all = all + one.orders, inStore = 0
		If one.customerName '= $Get(storeName(c)) Set faults = faults_" "_c_" name"
		Set d = one.days.%GetIterator()
		While d.%GetNext(, .cell) {
			Set inStore = inStore + cell.orders
			If cell.worstState '= ..Worst(cell.counts) Set faults = faults_" "_c_" "_cell.date_" worst"
			For s = 1:1:$Length(..#STATES, ",") {
				Set state = $Piece(..#STATES, ",", s)
				If cell.counts.%Get(state) '= +$Get(store(c, cell.date, state)) Set faults = faults_" "_c_" "_cell.date_" "_state
			}
			Kill store(c, cell.date)
		}
		Kill later
		Set date = ""
		For { Set date = $Order(store(c, date)) Quit:date=""  Set s = "" For { Set s = $Order(store(c, date, s), 1, k) Quit:s=""  Set later(s) = $Get(later(s)) + k } }
		If $IsObject(one.beyond) {
			Set inStore = inStore + one.beyond.orders
			If one.beyond.worstState '= ..Worst(one.beyond.counts) Set faults = faults_" "_c_" beyond worst"
			For s = 1:1:$Length(..#STATES, ",") {
				Set state = $Piece(..#STATES, ",", s)
				If one.beyond.counts.%Get(state) '= +$Get(later(state)) Set faults = faults_" "_c_" beyond "_state
			}
		} ElseIf $Data(later) {
			Set faults = faults_" "_c_" rows after the window but no last bucket"
		}
		If inStore '= one.orders Set faults = faults_" "_c_" total"
	}
	Do $$$AssertEquals(all, calendar.totals.orders, name_": the stores' orders add up to the open orders")
	Do $$$AssertEquals(got, want, name_": the stores are the board's, most orders first, then by name")
	Do $$$AssertEquals(faults, "", name_": each store's name, days and last bucket are the board's rows of that store, each coloured by its worst state")

	// The undelivered shipments: the data's Shipped ones with no receipt in the generation, each with its day and
	// flags read again from the data, in order of day then id.
	Set generation = calendar.context.generation, workspace = calendar.context.workspaceId
	Set want = ..Value("SELECT COUNT(*) FROM SC_Data.SupplyShipment s WHERE s.status = 'Shipped' AND s.uid NOT IN (SELECT r.shipmentId FROM Contrast_Data.Receipt r WHERE r.workspaceId = ? AND r.generation = ?)", workspace, generation)
	Do $$$AssertEquals(calendar.shipments.%Size(), want, name_": every Shipped shipment with no receipt, and no other")
	Do $$$AssertEquals(..ShipmentFaults(calendar, workspace, generation, pd, from), "", name_": each shipment's day, flags, lines and order are the data's")
}

/// The faults of <var>calendar</var>'s undelivered shipments against the data read directly: each one's day (its
/// expected date, else its promised one), <code>beforeWindow</code> (that day before the window's first day
/// <var>from</var>), <code>pastEta</code> and <code>pastCommitted</code> (that date before the planning date
/// <var>pd</var>), <code>overdue</code> (past the promised date when the workspace's overdue basis is past_committed,
/// else past the expected date, as the engine counts it), its lines in packs per part with whether that part has an
/// open shortage, its packs and <code>carriesShortPart</code>; and their order, by day and then id, with no day last.
/// Returns "" when there is none.
ClassMethod ShipmentFaults(calendar As %DynamicObject, workspace As %String, generation As %Integer, pd As %Integer, from As %Integer) As %String
{
	Set basis = ..Value("SELECT overdueBasis FROM Contrast_Data.Workspace WHERE id = ?", workspace)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT partId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND state <> 'resolved'", workspace, generation)
	While rs.%Next() { Set open(rs.partId) = "" }
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, estimatedTimeOfArrival, committedTimeOfArrival FROM SC_Data.SupplyShipment WHERE status = 'Shipped'")
	While rs.%Next() { Set data(" "_rs.%GetData(1)) = $ListBuild(rs.%GetData(2), rs.%GetData(3)) }
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT l.supplyShipmentId, l.productId, l.quantityShipped FROM SC_Data.SupplyShipmentLine l JOIN SC_Data.SupplyShipment s ON s.uid = l.supplyShipmentId WHERE s.status = 'Shipped'")
	While rs.%Next() { Set qty(" "_rs.%GetData(1), rs.%GetData(2)) = $Get(qty(" "_rs.%GetData(1), rs.%GetData(2))) + rs.%GetData(3) }
	Set faults = "", iter = calendar.shipments.%GetIterator(), got = ""
	While iter.%GetNext(, .shipment) {
		Set id = shipment.shipmentId, got = got_id_";"
		If '$Data(data(" "_id), row) Set faults = faults_" "_id_" not Shipped" Continue
		Set eta = $Extract($List(row, 1), 1, 10), committed = $Extract($List(row, 2), 1, 10)
		Set day = $Select(eta '= "": eta, 1: committed)
		Set pastEta = (eta '= "") && ($ZDateH(eta, 3) < pd), pastCommitted = (committed '= "") && ($ZDateH(committed, 3) < pd)
		Set overdue = $Select(basis = "past_committed": pastCommitted, 1: pastEta)
		Set before = (day '= "") && ($ZDateH(day, 3) < from)
		Set want = day_" before "_before_" pastEta "_pastEta_" pastCommitted "_pastCommitted_" overdue "_overdue
		Set have = shipment.day_" before "_shipment.beforeWindow_" pastEta "_shipment.pastEta_" pastCommitted "_shipment.pastCommitted_" overdue "_shipment.overdue
		If have '= want Set faults = faults_" "_id_" ("_have_", not "_want_")"
		Set want = "", packs = 0, short = 0, p = ""
		For { Set p = $Order(qty(" "_id, p), 1, k) Quit:p=""  Set want = want_p_" "_k_" "_''$Data(open(p))_";", packs = packs + k  Set:$Data(open(p)) short = 1 }
		Set have = "", lines = shipment.lines.%GetIterator()
		While lines.%GetNext(, .line) { Set have = have_line.partId_" "_line.quantity_" "_line.shortPart_";" }
		If (have_" packs "_shipment.packs_" short "_shipment.carriesShortPart) '= (want_" packs "_packs_" short "_short) Set faults = faults_" "_id_" lines"
		Set sorted($Select(day = "": "~", 1: day), id) = ""
	}
	Set want = "", day = ""
	For { Set day = $Order(sorted(day)) Quit:day=""  Set id = "" For { Set id = $Order(sorted(day, id)) Quit:id=""  Set want = want_id_";" } }
	If got '= want Set faults = faults_" order"
	Quit faults
}

/// The tabs from <var>calendar</var>'s days and last bucket: <var>tab(t)</var> and <var>tab(t, state)</var> =
/// $ListBuild(orders, baskets), t 1 for the days up to the planning date, 2 for the 7 days after it, 3 for the rest.
ClassMethod Tabs(calendar As %DynamicObject, Output tab)
{
	Kill tab
	Set pd = $ZDateH(calendar.planningDate, 3)
	For t = 1:1:3 {
		Set tab(t) = $ListBuild(0, 0)
		For s = 1:1:$Length(..#STATES, ",") Set tab(t, $Piece(..#STATES, ",", s)) = $ListBuild(0, 0)
	}
	Set iter = calendar.days.%GetIterator()
	While iter.%GetNext(, .day) {
		Set date = $ZDateH(day.date, 3), t = $Select(date <= pd: 1, date <= (pd + 7): 2, 1: 3)
		Do ..AddCounts(.tab, t, day.counts)
	}
	If $IsObject(calendar.beyond) Do ..AddCounts(.tab, 3, calendar.beyond.counts)
}

/// Adds the counts <var>counts</var> to tab <var>t</var> of <var>tab</var>.
ClassMethod AddCounts(ByRef tab, t As %Integer, counts As %DynamicObject) [ Private ]
{
	For s = 1:1:$Length(..#STATES, ",") {
		Set state = $Piece(..#STATES, ",", s), pair = $ListBuild(counts.%Get(state).orders, counts.%Get(state).baskets)
		Set tab(t, state) = ..Plus(tab(t, state), pair), tab(t) = ..Plus(tab(t), pair)
	}
}

/// The board's rows of every tab through the gateway (as <var>token</var>'s visitor when given):
/// <var>row(date, state)</var> = $ListBuild(orders, baskets) by committed ship date, and <var>firstBlocker(date,
/// partId)</var> the orders whose primary blocker is that part, <var>store(customerId, date, state)</var> the orders of
/// each store, <var>storeName(customerId)</var> its name and <var>groupOf(date)</var> the due group of the rows of that
/// date ("mixed" when they differ). Returns 0 when a page did not answer.
Method Rows(token As %String, Output row, Output firstBlocker, Output store, Output storeName, Output groupOf) As %Boolean
{
	Kill row, firstBlocker, store, storeName, groupOf
	For tab = "due_now", "next_7_days", "later", "released" {
		Set status = ..Get("/board?tab="_tab_"&limit=504", token, .page)
		If '$$$AssertEquals(status, 200, "the board's "_tab_" rows") Quit
		Do $$$AssertEquals(page.page.nextCursor, "", "the board's "_tab_" rows fit one page")
		Set iter = page.items.%GetIterator()
		While iter.%GetNext(, .item) {
			Set date = item.committedShipDate, state = item.state
			Set row(date, state) = ..Plus($Get(row(date, state), $ListBuild(0, 0)), $ListBuild(1, item.remainingBaskets))
			If $IsObject(item.primaryBlocker) Set firstBlocker(date, item.primaryBlocker.partId) = $Get(firstBlocker(date, item.primaryBlocker.partId)) + 1
			Set store(item.customerId, date, state) = $Get(store(item.customerId, date, state)) + 1, storeName(item.customerId) = item.customerName
			Set groupOf(date) = $Select($Get(groupOf(date), item.dueGroup) = item.dueGroup: item.dueGroup, 1: "mixed")
		}
	}
	Quit $Get(status) = 200
}

/// The parts that stop the board's rows of <var>date</var> first, as the calendar writes them: "partId orders;" the most
/// orders first, then by part id.
ClassMethod Firsts(ByRef firstBlocker, date As %String) As %String
{
	Kill order
	Set part = ""
	For { Set part = $Order(firstBlocker(date, part), 1, n) Quit:part=""  Set order(-n, part) = "" }
	Set out = "", n = ""
	For { Set n = $Order(order(n)) Quit:n=""  Set part = "" For { Set part = $Order(order(n, part)) Quit:part=""  Set out = out_part_" "_(-n)_";" } }
	Quit out
}

/// The worst state that has an order in a store's day <var>counts</var>: short, then no stock that lasts, then ready,
/// then released.
ClassMethod Worst(counts As %DynamicObject) As %String
{
	For state = "short", "no_lasting_stock", "ready", "released" { If counts.%Get(state) > 0 Quit }
	Quit state
}

/// The board, then the calendar, then the board again, through the gateway (with <var>suffix</var> after
/// <code>/calendar</code> and as <var>token</var>'s visitor when given), until the three answer from one plan, three
/// tries at most. Returns 1 with both answers.
Method Both(suffix As %String, token As %String, Output board As %DynamicObject, Output calendar As %DynamicObject) As %Boolean
{
	Set (board, calendar) = ""
	For try = 1:1:3 {
		Set first = ..Get("/board", token, .board)
		Set status = ..Get("/calendar"_suffix, token, .calendar)
		Set again = ..Get("/board", token, .check)
		If '$$$AssertEquals(first_" "_status_" "_again, "200 200 200", "GET /board, GET /calendar"_suffix_", GET /board") Quit
		If (board.context.%ToJSON() = calendar.context.%ToJSON()) && (check.context.%ToJSON() = board.context.%ToJSON()) Quit
		Set board = ""
	}
	Quit $$$AssertTrue($IsObject(board) && $IsObject(calendar), "the board and the calendar answer from one plan")
}

/// Sends <code>GET</code> <var>path</var> through the gateway (as <var>token</var>'s visitor when given). Returns the
/// status, with the body read as JSON and the answer's headers by upper-case name.
ClassMethod Get(path As %String, token As %String, Output answer, Output headers) As %Integer
{
	Set answer = "", send = ""
	If token '= "" Set send = {"cookie": (token)}
	Set sc = ##class(Contrast.Test.Workspace).Call("GET", path, , send, , .status, .headers, .text)
	If $$$ISERR(sc) Quit 0
	Set answer = ..Json(text)
	If '$IsObject(answer) Set answer = {}
	Quit status
}

/// Sends <code>POST</code> <var>path</var> with <var>body</var> through the gateway, with a new idempotency key when
/// <var>keyed</var>. Returns the status, with the body read as JSON.
ClassMethod Post(path As %String, body As %DynamicObject, keyed As %Boolean, Output answer) As %Integer
{
	Set send = {"X-Contrast-Request": "1"}
	If keyed Do send.%Set("Idempotency-Key", ##class(Contrast.Test.Release).NewKey())
	Set sc = ##class(Contrast.Test.Workspace).Call("POST", path, , send, body, .status, .headers, .text)
	If $$$ISERR(sc) Quit 0
	Set answer = ..Json(text)
	If '$IsObject(answer) Set answer = {}
	Quit status
}

/// Whether shipment <var>shipmentId</var> is among <var>calendar</var>'s undelivered shipments.
ClassMethod Listed(calendar As %DynamicObject, shipmentId As %String) As %Boolean
{
	Set found = 0, iter = calendar.shipments.%GetIterator()
	While iter.%GetNext(, .shipment) { If shipment.shipmentId = shipmentId Set found = 1 }
	Quit found
}

/// Whether the plan row's blockers <var>text</var> hold a blocker of <var>partId</var>.
ClassMethod HasPart(text As %String, partId As %String) As %Boolean
{
	Set found = 0, iter = ##class(%DynamicArray).%FromJSON(text).%GetIterator()
	While iter.%GetNext(, .blocker) { If blocker.partId = partId Set found = 1 }
	Quit found
}

/// The sum of two pairs $ListBuild(orders, baskets).
ClassMethod Plus(a As %List, b As %List) As %List
{
	Quit $ListBuild($List(a, 1) + $List(b, 1), $List(a, 2) + $List(b, 2))
}

/// A pair as "orders baskets", from <code>{"orders", "baskets"}</code> or a $ListBuild.
ClassMethod Pair(counts) As %String
{
	If $IsObject(counts) Quit counts.orders_" "_counts.baskets
	Quit $List(counts, 1)_" "_$List(counts, 2)
}

/// The keys of <var>object</var> in order, joined by commas.
ClassMethod Keys(object As %DynamicObject) As %String
{
	Set keys = "", iter = object.%GetIterator()
	While iter.%GetNext(.key) { Set keys = keys_$ListBuild(key) }
	Quit $ListToString(keys)
}

/// The first column of the first row of <var>sql</var> with <var>args</var>, or "".
ClassMethod Value(sql As %String, args...) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// JSON text read as a dynamic object or array; "" when it is not JSON.
ClassMethod Json(text As %String) As %DynamicAbstractObject
{
	If text = "" Quit ""
	Try {
		Set x = ##class(%DynamicAbstractObject).%FromJSON(text)
	} Catch {
		Set x = ""
	}
	Quit x
}

/// A copied reference file of <code>tests/reference/</code> by name, or a file at a full path; "" when it is not there
/// or not JSON.
ClassMethod Reference(name As %String) As %DynamicObject
{
	Set path = $Select($Extract(name) = "/": name, 1: ..#REFERENCE_name)
	If '##class(%File).Exists(path) Quit ""
	Set stream = ##class(%Stream.FileCharacter).%New()
	Set stream.TranslateTable = "UTF8"
	Do stream.LinkToFile(path)
	Try {
		Set x = ##class(%DynamicObject).%FromJSON(stream)
	} Catch {
		Set x = ""
	}
	Quit x
}

/// The release and the receipt of <method>TestFollowsPlan</method> are counted with the hand-off worker held, so no
/// hand-off is delivered between two reads of one plan.
Method OnBeforeAllTests() As %Status
{
	Set ..WorkerHeld = ##class(Contrast.Test.Release).HoldWorker()
	Quit $$$OK
}

Method OnAfterAllTests() As %Status
{
	Do ##class(Contrast.Test.Release).ReleaseWorker(..WorkerHeld)
	Set ..WorkerHeld = 0
	Quit $$$OK
}

}
