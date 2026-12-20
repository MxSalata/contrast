/// <p><b>In short.</b> Proves <code>GET /board</code> through the gateway against the reference's figures and the
/// plan's own rows. <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the id table
/// names. It never types a reference figure in and never leaves a change: the one it makes is rolled back, and the row
/// it moves is put back.</p>
/// Instance tests of <code>GET /board</code>, called through the gateway at <code>Contrast.Test.Health.Base()</code>.
/// <p>Every reference figure is read by key from the copied <code>extras.json</code> and <code>board.json</code>,
/// never typed in; the rows are also held to the plan's own <code>PlanLine</code> rows. <method>TestMatchesPlan</method>, <method>TestStockLots</method>,
/// <method>TestStockLotsStoredBefore</method> and the cursor and query methods need an instance in F1's state;
/// <method>TestNotReadyBeforeData</method> one stopped before stage <code>data</code> is done, and
/// <method>TestFigureMissing</method> one whose <code>humidity</code> figure row was taken away. None of them changes
/// anything: the one change <method>TestStockLotsStoredBefore</method> makes is rolled back, and
/// <method>TestNextLotContextMoves</method>, which needs <code>CONTRAST_TEST_MODE</code> 1, puts back the workspace row
/// it moves.</p>
Class Contrast.Test.Board Extends %UnitTest.TestCase
{

/// Where the instance holds the copies of <code>tests/reference/</code>.
Parameter REFERENCE = "/tmp/contrast-reference/";

/// AC-17 on F1: the summary, the tabs, the due-now page and the window around the demonstration order equal the
/// reference, figure by figure, and every row of every tab equals the plan's row for its order.
Method TestMatchesPlan()
{
	Set extras = ..Reference("extras.json"), board = ..Reference("board.json")
	If '$$$AssertTrue($IsObject(extras), "extras.json is at "_..#REFERENCE) Quit
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#REFERENCE_" (the harness copies it beside extras.json)") Quit
	If '..Get("/board", 200, .answer, .headers) Quit
	Set context = answer.context
	Do $$$AssertEquals(context.workspaceId_" "_context.planId, "base "_..Current(), "the answer is the base workspace's current plan")
	Do $$$AssertEquals(context.planningDate, board.planningDate, "the reference's planning date")
	Do $$$AssertEquals(..Keys(answer), "context,summary,tabs,items,page,figures,runOut,nextLot", "the answer's fields")

	// The summary and the tabs, every figure read by its key in fridayStatesByDueGroup.
	Set states = "ready,short,no_lasting_stock,released", byGroup = extras.fridayStatesByDueGroup
	Set summary = answer.summary, open = 0, baskets = 0
	For s = 1:1:$Length(states, ",") {
		Set state = $Piece(states, ",", s), want = byGroup.all.%Get(state), got = summary.byState.%Get(state)
		Do $$$AssertEquals(..Pair(got), ..Pair(want), "byState "_state)
		Set open = open + want.orders, baskets = baskets + want.baskets
	}
	Do $$$AssertEquals(summary.openOrders_" "_summary.openBaskets, open_" "_baskets, "the open orders and baskets")
	Set groups = "overdue:overdue,today:today,next_7_days:next7Days,later:later"
	Do $$$AssertEquals(summary.dueGroups.%Size(), 4, "four due groups")
	For g = 1:1:4 {
		Set group = $Piece($Piece(groups, ",", g), ":", 1), want = byGroup.%Get($Piece($Piece(groups, ",", g), ":", 2))
		Set got = summary.dueGroups.%Get(g - 1), orders = 0, baskets = 0
		If '$$$AssertEquals(got.group, group, "due group "_g_" is "_group) Continue
		For s = 1:1:$Length(states, ",") {
			Set state = $Piece(states, ",", s)
			Do $$$AssertEquals(..Pair(got.%Get(state)), ..Pair(want.%Get(state)), group_" "_state)
			Set orders = orders + want.%Get(state).orders, baskets = baskets + want.%Get(state).baskets
			Set now(state) = $Get(now(state)) + $Select((group = "overdue") || (group = "today"): want.%Get(state).orders, 1: 0)
			Set nowBaskets(state) = $Get(nowBaskets(state)) + $Select((group = "overdue") || (group = "today"): want.%Get(state).baskets, 1: 0)
		}
		Do $$$AssertEquals(got.orders_" "_got.baskets, orders_" "_baskets, group_": its orders and baskets")
		Set tab(group) = orders - want.released.orders
	}
	Set dueNow = 0, dueNowBaskets = 0
	For s = 1:1:$Length(states, ",") {
		Set state = $Piece(states, ",", s), dueNow = dueNow + now(state), dueNowBaskets = dueNowBaskets + nowBaskets(state)
		Do $$$AssertEquals(..Pair(summary.dueNow.%Get(state)), now(state)_" "_nowBaskets(state), "due now "_state)
	}
	Do $$$AssertEquals(summary.dueNow.orders_" "_summary.dueNow.baskets, dueNow_" "_dueNowBaskets, "due now: overdue and today together")
	Set release = extras.afterReleaseOfDueNow
	Do $$$AssertEquals(..Pair(summary.todaysRelease), release.releasedOrders_" "_release.releasedBaskets, "today's release: the ready orders due now")
	Do $$$AssertEquals(summary.%GetTypeOf("partsShort"), "array", "partsShort is a list")
	Do $$$AssertEquals(..Joined(summary.partsShort), ..OpenEpisodeParts(), "partsShort: the parts with an episode not resolved")
	// The shortage episodes are written by stage product_loop; once it is done the list is the reference's own.
	If ..StageDone("product_loop") {
		Set parts = "", iter = extras.shortageFriday.%GetIterator()
		While iter.%GetNext(.key, .part) { Set parts = parts_$ListBuild(part.part) }
		Do $$$AssertEquals(..Joined(summary.partsShort), $ListToString(parts), "partsShort: the parts of shortageFriday")
	} Else {
		Do $$$LogMessage("partsShort not compared with shortageFriday: stage product_loop is not done, so no episode is written")
	}
	// Where the candy canes run out: the plan's stored figure, by key against the reference's caneRunOut.
	Set cane = extras.caneRunOut, found = 0
	If $$$AssertEquals(answer.%GetTypeOf("runOut"), "array", "runOut is the plan's list") {
		Set iter = answer.runOut.%GetIterator(), last = ""
		While iter.%GetNext(.key, .part) {
			Do $$$AssertEquals(..Keys(part), "partId,partName,position,usableUnits", "runOut "_part.partId_": its fields")
			Do $$$AssertTrue(part.partId ]] last, "runOut "_part.partId_": in part id order")
			Set last = part.partId
			If part.partId '= cane.partId Continue
			Set found = 1
			Do $$$AssertEquals(part.position, cane.runOutPosition, "runOut "_cane.partId_": the position, the reference's runOutPosition")
			Do $$$AssertEquals(part.usableUnits, cane.usableUnits, "runOut "_cane.partId_": the reference's usableUnits")
			Do $$$AssertEquals(part.partName, ..ProductName(cane.partId), "runOut "_cane.partId_": shown by the part's name")
		}
		Do $$$AssertTrue(found, "runOut holds "_cane.partId)
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT runOut FROM Contrast_Data.PlanRun WHERE workspaceId = 'base' AND id = ?", ..Current())
		Do $$$AssertEquals(answer.runOut.%Size(), $Select(rs.%Next(): ##class(%DynamicArray).%FromJSON(rs.runOut).%Size(), 1: -1), "one item per part the plan stored")
	}
	Set tabs = answer.tabs
	Do $$$AssertEquals(..Keys(tabs), "due_now,next_7_days,later,released", "the four tabs")
	Do $$$AssertEquals(tabs."due_now", tab("overdue") + tab("today"), "tab due_now")
	Do $$$AssertEquals(tabs."next_7_days", tab("next_7_days"), "tab next_7_days")
	Do $$$AssertEquals(tabs.later, tab("later"), "tab later")
	Do $$$AssertEquals(tabs.released, byGroup.all.released.orders, "tab released")

	// The due-now page: every due-now order of board.json, in queue order, field by field.
	Do ..ByPosition(board, .reference)
	Set planned = $ZDateH(board.planningDate, 3)
	Set want = []
	Set position = ""
	For {
		Set position = $Order(reference(position), 1, order)
		Quit:position=""
		If $ZDateH(order.committed, 3) <= planned Do want.%Push(order)
	}
	Do $$$AssertEquals(answer.page.total, want.%Size(), "the due-now page counts every due-now order")
	Do $$$AssertEquals(answer.page.limit, 100, "the default limit")
	Do $$$AssertEquals(answer.page.%GetTypeOf("nextCursor"), "null", "the due-now orders fit on one page")
	Do ..AssertRows(answer.items, want, "due now")

	// The window around the demonstration order: two rows before it, limit 5.
	Set demo = extras.demonstrationOrder
	If ..Get("/board?tab=due_now&around="_demo.orderId_"&limit=5", 200, .window) {
		Set want = []
		For position = demo.position - 2:1:demo.position + 2 Do want.%Push(reference(position))
		Do ..AssertRows(window.items, want, "around "_$Extract(demo.orderId, 1, 8))
		Do $$$AssertEquals(window.items.%Get(2).orderId, demo.orderId, "the demonstration order is the third row")
		Do $$$AssertEquals(window.items.%Get(2).customerName, demo.customerName, "shown by its store's name")
		Do $$$AssertEquals(window.items.%Get(2).nextAction, "decide_shortage", "its next action sends the reader to the shortage")
		Do $$$AssertEquals(window.page.total, answer.page.total, "the window has the tab's total")
		Do $$$AssertEquals(window.page.%GetTypeOf("nextCursor"), "string", "and a cursor to the rest")
	}

	// Every row of every tab equals the plan's row for its order.
	Do ..PlanRows(..Current(), .line)
	Set seen = 0, differ = 0, undated = 0
	For tabId = "due_now", "next_7_days", "later", "released" {
		If '..Get("/board?tab="_tabId_"&limit=504", 200, .one) Continue
		Do $$$AssertEquals(one.items.%Size(), tabs.%Get(tabId), "tab "_tabId_": its count of rows")
		Set iter = one.items.%GetIterator()
		While iter.%GetNext(.key, .item) {
			Set seen = seen + 1, row = $Get(line(" "_item.orderId))
			Set got = $ListBuild(item.position, item.state, item.dueGroup, item.customerId, item.remainingBaskets, item.placedDate, item.committedShipDate, item.expiryBoundary, $Select($IsObject(item.primaryBlocker): item.primaryBlocker.partId, 1: ""), item.blockerCount, item.releaseId)
			If got '= row Set differ = differ + 1 If differ < 4 Do $$$LogMessage("differs from its PlanLine: "_item.orderId)
			If (item.%GetTypeOf("expiryBoundary") '= "string") || (item.expiryBoundary '? 4N1"-"2N1"-"2N) Set undated = undated + 1
		}
	}
	Do $$$AssertEquals(undated, 0, "every row carries expiryBoundary, a date")
	Do $$$AssertEquals(seen, ..Count("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ?", ..Current()), "the four tabs hold every row of the plan once")
	Do $$$AssertEquals(differ, 0, "every row equals its PlanLine")

	// The four figures, each read by its key in fridayStrip.
	Set strip = extras.fridayStrip
	Do $$$AssertEquals(answer.figures.%Size(), 4, "four figures")
	Set iter = answer.figures.%GetIterator()
	While iter.%GetNext(.key, .figure) { Set figure(figure.id) = figure }
	Set ids = "supplier_on_time,stock_inside_window,orders_past_committed,humidity"
	For f = 1:1:4 {
		Set id = $Piece(ids, ",", f)
		If '$$$AssertTrue($Data(figure(id)), "figure "_id) Continue
		Do $$$AssertEquals(answer.figures.%Get(f - 1).id, id, "figure "_f_" is "_id)
		Do $$$AssertEquals(figure(id).formulaId, id_"_v1", id_": its formula id")
		// The tile's title and unit are the words on screen, not reference figures, so they are written here.
		Do $$$AssertEquals(figure(id).label, $Piece("Suppliers on time,Stock too close to expiry to ship,Orders past their ship date,Humidity", ",", f), id_": its tile title")
		Do $$$AssertEquals(figure(id).unit, $Piece("percent,units,orders,hours", ",", f), id_": its unit")
		Do $$$AssertEquals(figure(id).planId, $Select((id = "stock_inside_window") || (id = "orders_past_committed"): context.planId, 1: ""), id_": the plan it was computed for")
		Do $$$AssertEquals(figure(id).%GetTypeOf("planId"), $Select((id = "stock_inside_window") || (id = "orders_past_committed"): "string", 1: "null"), id_": planId is null on a figure no plan computes")
		Do $$$AssertEquals(figure(id).source, "ours", id_": computed by us")
		Do $$$AssertEquals(figure(id).%GetTypeOf("calculatedAt"), "string", id_": calculatedAt")
		If id '= "supplier_on_time" Do $$$AssertEquals(figure(id).%GetTypeOf("bySupplier"), "null", id_": no supplier list")
	}
	Set sot = strip.%Get("supplier_on_time")
	If $Data(figure("supplier_on_time")) {
		Set got = figure("supplier_on_time")
		Do $$$AssertEquals(got.numerator_" "_got.denominator_" "_got.tenths, sot.numerator_" "_sot.denominator_" "_$Translate(sot.percentVsRequested, "."), "supplier_on_time against the requested date")
		Do $$$AssertEquals(got.secondary.numerator_" "_got.secondary.denominator_" "_got.secondary.tenths, sot.secondNumerator_" "_sot.denominator_" "_$Translate(sot.percentVsCommitted, "."), "supplier_on_time against the committed date")
		// A supplier's date is its promised date on the page; "committed" is the order's own date.
		Do $$$AssertEquals(got.secondary.label, "Supplier on time (promised date)", "the second share's label says promised date")
		Do $$$AssertEquals(got.%GetTypeOf("bySupplier"), $Select(..Stored("supplier_on_time", "bySupplier") = "": "null", 1: "object"), "bySupplier as stored")
	}
	If $Data(figure("stock_inside_window")) Do $$$AssertEquals(figure("stock_inside_window").value, strip.%Get("stock_inside_window").value, "stock_inside_window")
	If $Data(figure("orders_past_committed")) Do $$$AssertEquals(figure("orders_past_committed").value, strip.%Get("orders_past_committed").value, "orders_past_committed")
	If $Data(figure("humidity")) Do $$$AssertEquals(figure("humidity").value, ..Stored("humidity", "value"), "humidity as stored")
	// Shares in tenths of a per cent are rounded half up, and a share of nothing is null.
	Set cases = $ListBuild($ListBuild(2, 3, 667), $ListBuild(1, 16, 63), $ListBuild(1, 8, 125), $ListBuild(1381, 1667, 828), $ListBuild(1, 0, ""), $ListBuild("", 5, ""))
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i)
		Do $$$AssertEquals(##class(Contrast.API.Board).Tenths($List(case, 1), $List(case, 2)), $List(case, 3), "tenths of "_$List(case, 1)_" over "_$List(case, 2))
	}

	// Workspace data: private, no-cache, the tag of the plan, the revision and the whole body, and 304 for a request
	// that holds it.
	Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "private, no-cache", "Cache-Control")
	Do $$$AssertTrue($Match($Get(headers("ETAG")), """"_context.planId_"\."_context.revision_"\.[0-9a-f]{16}"""), "ETag: the plan, the revision and the body's digest: "_$Get(headers("ETAG")))
	Set sc = ..Http("/board", $ListBuild("If-None-Match", $Get(headers("ETAG"))), .status, , .text)
	Do $$$AssertEquals(status_" "_$Length(text), "304 0", "a matching If-None-Match answers 304 with no body")
}

/// AC-17 on F2, once the ready orders due now are released (the one canonical state after the release): the summary,
/// the due groups and the four tabs equal the reference's <code>afterReleaseOfDueNow</code>
/// <code>statesByDueGroup</code> figure by figure, read by key: released 94 orders, due now only the short ones and
/// nothing left in today's release, ready over all tabs 84. Every row of every tab equals the plan's row for its order,
/// the four tabs hold every row of the plan once, and each released row names the fixture's one release. It changes
/// nothing.
Method TestMatchesPlanAfterRelease()
{
	Set extras = ..Reference("extras.json")
	If '$$$AssertTrue($IsObject(extras), "extras.json is at "_..#REFERENCE) Quit
	If '..Get("/board", 200, .answer, .headers) Quit
	Do $$$AssertEquals(answer.context.workspaceId_" "_answer.context.planId, "base "_..Current(), "the answer is the base workspace's current plan")
	Set release = ..Count("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = 'base' AND state = 'released'")
	If '$$$AssertEquals(release, 1, "the fixture holds one release") Quit
	Set releaseId = ##class(Contrast.Test.Release).Value("SELECT id FROM Contrast_Data.Release WHERE workspaceId = 'base' AND state = 'released'")
	Set reference = extras.afterReleaseOfDueNow, byGroup = reference.statesByDueGroup
	Set states = "ready,short,no_lasting_stock,released", summary = answer.summary, open = 0, baskets = 0
	For s = 1:1:$Length(states, ",") {
		Set state = $Piece(states, ",", s), want = byGroup.all.%Get(state)
		Do $$$AssertEquals(..Pair(summary.byState.%Get(state)), ..Pair(want), "byState "_state)
		Set open = open + want.orders, baskets = baskets + want.baskets
	}
	Do $$$AssertEquals(..Pair(summary.byState.released), reference.releasedOrders_" "_reference.releasedBaskets, "released: the orders and baskets of the release")
	Do $$$AssertEquals(summary.openOrders_" "_summary.openBaskets, open_" "_baskets, "the open orders and baskets")
	Set groups = "overdue:overdue,today:today,next_7_days:next7Days,later:later"
	Do $$$AssertEquals(summary.dueGroups.%Size(), 4, "four due groups")
	For g = 1:1:4 {
		Set group = $Piece($Piece(groups, ",", g), ":", 1), want = byGroup.%Get($Piece($Piece(groups, ",", g), ":", 2))
		Set got = summary.dueGroups.%Get(g - 1), orders = 0, baskets = 0
		If '$$$AssertEquals(got.group, group, "due group "_g_" is "_group) Continue
		For s = 1:1:$Length(states, ",") {
			Set state = $Piece(states, ",", s)
			Do $$$AssertEquals(..Pair(got.%Get(state)), ..Pair(want.%Get(state)), group_" "_state)
			Set orders = orders + want.%Get(state).orders, baskets = baskets + want.%Get(state).baskets
			Set now(state) = $Get(now(state)) + $Select((group = "overdue") || (group = "today"): want.%Get(state).orders, 1: 0)
			Set nowBaskets(state) = $Get(nowBaskets(state)) + $Select((group = "overdue") || (group = "today"): want.%Get(state).baskets, 1: 0)
		}
		Do $$$AssertEquals(got.orders_" "_got.baskets, orders_" "_baskets, group_": its orders and baskets")
		Set tab(group) = orders - want.released.orders
	}
	For s = 1:1:$Length(states, ",") {
		Set state = $Piece(states, ",", s)
		Do $$$AssertEquals(..Pair(summary.dueNow.%Get(state)), now(state)_" "_nowBaskets(state), "due now "_state)
	}
	Do $$$AssertEquals(now("ready"), 0, "by the reference no order due now is ready any more")
	Do $$$AssertEquals(..Pair(summary.todaysRelease), now("ready")_" "_nowBaskets("ready"), "today's release: nothing left to release")
	Set tabs = answer.tabs
	Do $$$AssertEquals(..Keys(tabs), "due_now,next_7_days,later,released", "the four tabs")
	Do $$$AssertEquals(tabs."due_now", tab("overdue") + tab("today"), "tab due_now: the orders due now that are not released")
	Do $$$AssertEquals(tabs."due_now", now("short") + now("no_lasting_stock"), "which are the short ones")
	Do $$$AssertEquals(tabs."next_7_days", tab("next_7_days"), "tab next_7_days")
	Do $$$AssertEquals(tabs.later, tab("later"), "tab later")
	Do $$$AssertEquals(tabs.released, reference.releasedOrders, "tab released")

	// Every row of every tab equals the plan's row for its order.
	Do ..PlanRows(..Current(), .line)
	Set seen = 0, differ = 0, ready = 0, readyBaskets = 0, named = 0
	For tabId = "due_now", "next_7_days", "later", "released" {
		If '..Get("/board?tab="_tabId_"&limit=504", 200, .one) Continue
		Do $$$AssertEquals(one.items.%Size(), tabs.%Get(tabId), "tab "_tabId_": its count of rows")
		Set iter = one.items.%GetIterator()
		While iter.%GetNext(.key, .item) {
			Set seen = seen + 1, row = $Get(line(" "_item.orderId))
			Set got = $ListBuild(item.position, item.state, item.dueGroup, item.customerId, item.remainingBaskets, item.placedDate, item.committedShipDate, item.expiryBoundary, $Select($IsObject(item.primaryBlocker): item.primaryBlocker.partId, 1: ""), item.blockerCount, item.releaseId)
			If got '= row Set differ = differ + 1 If differ < 4 Do $$$LogMessage("differs from its PlanLine: "_item.orderId)
			If item.state = "ready" Set ready = ready + 1, readyBaskets = readyBaskets + item.remainingBaskets
			If (tabId = "released") && (item.releaseId = releaseId) && (item.state = "released") Set named = named + 1
		}
	}
	Do $$$AssertEquals(differ, 0, "every row equals its PlanLine")
	Do $$$AssertEquals(seen, ..Count("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ?", ..Current()), "the four tabs hold every row of the plan once")
	Do $$$AssertEquals(ready_" "_readyBaskets, ..Pair(byGroup.all.ready), "ready over all tabs: the reference's orders and baskets")
	Do $$$AssertEquals(named, reference.releasedOrders, "every released row names the release "_releaseId)
}

/// The board's tag follows its body: a figure the plan stored can change while the plan and the revision stay, and
/// a request that holds the earlier tag then gets the new body with a new tag, never <code>304</code>; once the body is
/// the same again the earlier tag answers <code>304</code> again. The humidity figure's stored value is changed for the
/// test and put back after it.
Method TestTagFollowsBody()
{
	Set sc = ..Http("/board?limit=1", "", .status, .headers, .text)
	If '$$$AssertEquals(status, 200, "GET /board") Quit
	Set tag = $Get(headers("ETAG")), context = ##class(%DynamicObject).%FromJSON(text).context
	Do $$$AssertEquals(tag, ##class(Contrast.API.Board).Tag(context, text), "the tag is the plan, the revision and the digest of the whole body")
	Set sc = ..Http("/board?limit=1", $ListBuild("If-None-Match", tag), .status, , .same)
	Do $$$AssertEquals(status_" "_$Length(same), "304 0", "its own tag answers 304 with no body")
	Set was = ..Stored("humidity", "value")
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.BoardFigure SET value = ? WHERE workspaceId = 'base' AND figureId = 'humidity'", $Select(was = "": 7, 1: was + 7))
		If '$$$AssertEquals(rs.%SQLCODE, 0, "the humidity figure is changed for the test") Quit
		Do $$$AssertEquals(##class(Contrast.Workspace).Context("base").%ToJSON(), context.%ToJSON(), "the context is the same: plan, revision and generation")
		Set sc = ..Http("/board?limit=1", $ListBuild("If-None-Match", tag), .status, .newHeaders, .fresh)
		Do $$$AssertEquals(status, 200, "the earlier tag gets an answer, not 304, once the body changed")
		Do $$$AssertTrue(fresh '= text, "a new body")
		Set newTag = $Get(newHeaders("ETAG"))
		Do $$$AssertEquals($Piece(newTag, ".", 1, 2), $Piece(tag, ".", 1, 2), "with the same plan and revision in its tag")
		Do $$$AssertTrue(newTag '= tag, "and another tag: "_newTag)
		Do $$$AssertEquals(newTag, ##class(Contrast.API.Board).Tag(context, fresh), "the new tag is the new body's")
	} Catch ex {
		Do $$$AssertFailure("TestTagFollowsBody raised "_ex.DisplayString())
	}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.BoardFigure SET value = ? WHERE workspaceId = 'base' AND figureId = 'humidity'", was)
	Do $$$AssertEquals(rs.%SQLCODE, 0, "the humidity figure is put back")
	Set sc = ..Http("/board?limit=1", $ListBuild("If-None-Match", tag), .status, , .same)
	Do $$$AssertEquals(status_" "_$Length(same), "304 0", "the same body again: the earlier tag answers 304 again")
}

/// AC-43's lot line on F1: the stock figure carries the lots inside the shelf-life window and the last day inside it,
/// equal to <code>extras.json</code> <code>fridayStrip.stock_inside_window</code> (51 lots, expiring by 31 Dec), to the
/// stored row, to the base workspace's own lot rows in that band and to its window, so "51 lots expire by 31 Dec" is
/// true as written; the other three figures carry both as null, and no figure row but the stock one stores them.
Method TestStockLots()
{
	Set extras = ..Reference("extras.json")
	If '$$$AssertTrue($IsObject(extras), "extras.json is at "_..#REFERENCE) Quit
	Set want = extras.fridayStrip.%Get("stock_inside_window")
	If '..Get("/board?limit=1", 200, .answer) Quit
	Set iter = answer.figures.%GetIterator()
	While iter.%GetNext(.key, .figure) { Set figure(figure.id) = figure }
	If '$$$AssertTrue($Data(figure("stock_inside_window")), "the stock figure is sent") Quit
	Set got = figure("stock_inside_window")
	Do $$$AssertEquals(got.%GetTypeOf("lots")_" "_got.%GetTypeOf("lotsExpireBy"), "number string", "lots is a number and lotsExpireBy a date")
	Do $$$AssertEquals(got.lots, want.lots, "lots: the reference's lots inside the window")
	Do $$$AssertEquals(got.lotsExpireBy, want.to, "lotsExpireBy: the reference's last day inside the window")
	Do $$$AssertEquals(got.lots, ..Stored("stock_inside_window", "lotCount"), "lots as stored")
	Do $$$AssertEquals(got.lotsExpireBy, $ZDate(..Stored("stock_inside_window", "lotsExpireBy"), 3), "lotsExpireBy as stored")
	Do $$$AssertEquals(got.lots, ..Count("SELECT COUNT(*) FROM Contrast_Data.LotEligibility WHERE workspaceId = 'base' AND band = 'inside_window'"), "lots: the base workspace's lot rows inside the window")
	// The same units as a share of every unit on hand, so the tile says what they are part of: the base workspace's
	// lot rows in every band, and the reference's units on hand, ingredient by ingredient.
	Set onHand = 0, board = ..Reference("board.json")
	If $$$AssertTrue($IsObject(board), "board.json is at "_..#REFERENCE) {
		Set iter = board.parts.%GetIterator()
		While iter.%GetNext(.key, .part) { Set onHand = onHand + part.onHand }
	}
	Do $$$AssertEquals(got.numerator, got.value, "numerator: the units inside the window")
	Do $$$AssertEquals(got.denominator, onHand, "denominator: the reference's units on hand, every ingredient")
	Do $$$AssertEquals(got.denominator, ..Count("SELECT SUM(quantity) FROM Contrast_Data.LotEligibility WHERE workspaceId = 'base'"), "denominator: the base workspace's lot rows, every band")
	Do $$$AssertEquals(got.tenths, ##class(Contrast.API.Board).Tenths(got.numerator, got.denominator), "tenths: the share, rounded half up")
	Set ws = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	If $$$AssertTrue($IsObject(ws), "the base workspace") {
		// A lot that expires on the last day is inside the window under the default reading (too soon), and may ship
		// when the last day counts.
		Set counts = (##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY") = "counts")
		Do $$$AssertEquals(got.lotsExpireBy, $ZDate(ws.planningDate + ws.shelfLifeDays - counts, 3), "lotsExpireBy: the planning date plus the shelf life, a day less when the last day counts")
	}
	For id = "supplier_on_time", "orders_past_committed", "humidity" {
		If '$$$AssertTrue($Data(figure(id)), "figure "_id) Continue
		Do $$$AssertEquals(figure(id).%GetTypeOf("lots")_" "_figure(id).%GetTypeOf("lotsExpireBy"), "null null", id_": no lots")
	}
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId <> 'stock_inside_window' AND (lotCount IS NOT NULL OR lotsExpireBy IS NOT NULL)"), 0, "only the stock row stores lots")
}

/// A plan stored before the lots were kept: with the stock row's two lot columns emptied inside a transaction that is
/// rolled back, the stock figure carries both as null, so the tile shows its units alone; the row is as it was after.
Method TestStockLotsStoredBefore()
{
	Set lots = ..Stored("stock_inside_window", "lotCount"), expireBy = ..Stored("stock_inside_window", "lotsExpireBy")
	If '$$$AssertTrue((lots '= "") && (expireBy '= ""), "the stock row stores its lots") Quit
	Set level = $TLevel, got = ""
	TStart
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.BoardFigure SET lotCount = NULL, lotsExpireBy = NULL WHERE workspaceId = 'base' AND figureId = 'stock_inside_window'")
		If $$$AssertEquals(rs.%SQLCODE_" "_rs.%ROWCOUNT, "0 1", "the stock row's lots emptied") {
			Set iter = ##class(Contrast.API.Board).Figures("base").%GetIterator()
			While iter.%GetNext(.key, .figure) { Set:(figure.id = "stock_inside_window") got = figure }
		}
	} Catch error {
		Do $$$AssertFailure("reading the figures: "_error.DisplayString())
	}
	TRollback:($TLevel > level) 1
	If $IsObject(got) {
		Do $$$AssertEquals(got.%GetTypeOf("lots")_" "_got.%GetTypeOf("lotsExpireBy"), "null null", "a stock row stored without lots sends both as null")
		Do $$$AssertEquals(got.%GetTypeOf("value"), "number", "and still sends its units")
	}
	Do $$$AssertEquals(..Stored("stock_inside_window", "lotCount")_" "_..Stored("stock_inside_window", "lotsExpireBy"), lots_" "_expireBy, "the stock row is as it was")
}

/// Pages follow each other through their cursors, with no row left out or repeated, and the last page has none.
Method TestPages()
{
	If '..Get("/board?tab=later&limit=100", 200, .page) Quit
	Set total = page.page.total, rows = page.items.%Size(), last = page.items.%Get(rows - 1).position, pages = 1
	While page.page.%GetTypeOf("nextCursor") = "string" {
		If '..Get("/board?tab=later&limit=100&cursor="_page.page.nextCursor, 200, .page) Quit
		Do $$$AssertTrue(page.items.%Get(0).position > last, "page "_(pages + 1)_" starts after the last row of the page before")
		Set rows = rows + page.items.%Size(), last = page.items.%Get(page.items.%Size() - 1).position, pages = pages + 1
		Quit:pages>10
	}
	Do $$$AssertEquals(rows, total, "the pages hold the tab's total")
	Do $$$AssertEquals(pages, (total + 99) \ 100, "in as many pages as the limit gives")
	If ..Get("/board?tab=later&state=short&blockedBy=PART001&limit=504", 200, .short) {
		Set wrong = 0, iter = short.items.%GetIterator()
		While iter.%GetNext(.key, .item) {
			If (item.state '= "short") || '..HasBlocker(item.orderId, "PART001") Set wrong = wrong + 1
		}
		Do $$$AssertEquals(wrong, 0, "state and blockedBy keep only the short rows held up by PART001")
		Do $$$AssertEquals(short.page.total, ..Count("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? AND dueGroup = 'later' AND state = 'short' AND blockers [ '""partId"":""PART001""'", ..Current()), "and count them all")
	}
	// blockedBy alone: the later tab holds rows not held up by PART001 (shelf life only, or ready), and the filter
	// leaves them out.
	Set want = ..Count("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? AND dueGroup = 'later' AND blockers [ '""partId"":""PART001""'", ..Current())
	If $$$AssertTrue(want < total, "the later tab holds rows PART001 does not hold up ("_want_" of "_total_")") {
		If ..Get("/board?tab=later&blockedBy=PART001&limit=504", 200, .held) {
			Do $$$AssertEquals(held.page.total_" "_held.items.%Size(), want_" "_want, "blockedBy=PART001 keeps only the rows PART001 holds up")
		}
	}
	// Another part: it holds up later rows by shelf life only, so it keeps those and, with state=short, none.
	Set want = ..Count("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? AND dueGroup = 'later' AND blockers [ '""partId"":""PART004""'", ..Current())
	Do $$$AssertTrue((want > 0) && (want < total), "PART004 holds up some later rows ("_want_" of "_total_")")
	If ..Get("/board?tab=later&blockedBy=PART004&limit=504", 200, .held) {
		Do $$$AssertEquals(held.page.total_" "_held.items.%Size(), want_" "_want, "blockedBy=PART004 keeps only the rows PART004 holds up")
	}
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? AND state = 'short' AND blockers [ '""partId"":""PART004""'", ..Current()), 0, "PART004 holds up no short row")
	If ..Get("/board?tab=later&state=short&blockedBy=PART004", 200, .none) {
		Do $$$AssertEquals(none.page.total_" "_none.items.%Size(), "0 0", "state=short and blockedBy=PART004 answer no rows")
	}
}

/// A plan that stored fewer than its four figures answers <code>500 server_error</code>, never a strip with a tile
/// missing. Needs an instance whose <code>humidity</code> figure row was taken away by hand.
Method TestFigureMissing()
{
	If '$$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId = 'humidity'"), 0, "this instance holds no humidity figure") Quit
	If ..Get("/board?limit=1", 500, .answer) {
		Do $$$AssertEquals(answer.code, "server_error", "the code")
		Do $$$AssertEquals(answer.%IsDefined("figures"), 0, "no figures are sent")
	}
}

/// A cursor of a plan that is not the current one answers <code>409 plan_changed</code> with the current plan.
Method TestStaleCursor()
{
	If '..Get("/board?limit=5", 200, .page) Quit
	Set cursor = page.page.nextCursor
	If '$$$AssertEquals(page.page.%GetTypeOf("nextCursor"), "string", "the first page has a cursor") Quit
	Set pin = ##class(Contrast.API.Board).Unmint(cursor)
	If '$$$AssertTrue($IsObject(pin), "the cursor reads back") Quit
	Do $$$AssertEquals(pin.w_" "_pin.g_" "_pin.p_" "_pin.o, page.context.workspaceId_" "_page.context.generation_" "_page.context.planId_" "_(page.items.%Get(4).position + 1), "it pins the workspace, the generation, the plan and the next row's position")
	Set other = $Piece(pin.p, "-", 1, 2)_"-"_($Piece(pin.p, "-", 3) + 1)
	Set stale = ##class(Contrast.API.Board).Mint(pin.w, pin.g, other, pin.o)
	If ..Get("/board?limit=5&cursor="_stale, 409, .answer) {
		Do $$$AssertEquals(answer.code, "plan_changed", "the code")
		Do $$$AssertEquals(answer.details.currentPlanId, page.context.planId, "details.currentPlanId names the current plan")
		Do $$$AssertEquals(answer.%GetTypeOf("currentRevision"), "number", "currentRevision, as on every 409")
	}
}

/// A cursor this workspace's generation did not mint answers <code>400 bad_request</code> on <code>cursor</code>.
Method TestForeignCursor()
{
	If '..Get("/board?limit=5", 200, .page) Quit
	Set context = page.context
	Set cases = $ListBuild(
		$ListBuild("not base64url JSON", "bm90LWEtY3Vyc29y", "malformed"),
		$ListBuild("another workspace", ##class(Contrast.API.Board).Mint("v-0123456789abcdef-friday", context.generation, context.planId, 6), "unknown"),
		$ListBuild("another generation", ##class(Contrast.API.Board).Mint(context.workspaceId, context.generation + 1, "pl-"_(context.generation + 1)_"-1", 6), "unknown"),
		$ListBuild("a plan id of another generation", ##class(Contrast.API.Board).Mint(context.workspaceId, context.generation, "pl-"_(context.generation + 1)_"-1", 6), "malformed"),
		$ListBuild("characters outside base64url", "abc%2Bdef", "malformed"))
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i)
		If ..Get("/board?cursor="_$List(case, 2), 400, .answer) {
			Do $$$AssertEquals(answer.code_" "_answer.details.field_" "_answer.details.reason, "bad_request cursor "_$List(case, 3), $List(case, 1))
		}
	}
}

/// <code>around</code> with <code>cursor</code>, and each parameter that is not valid, answer
/// <code>400 bad_request</code> naming it, in plain words.
Method TestBadQuery()
{
	If '..Get("/board?limit=5", 200, .page) Quit
	Set demo = page.items.%Get(0).orderId
	Set cases = $ListBuild(
		$ListBuild("around="_demo_"&cursor="_page.page.nextCursor, "around"),
		$ListBuild("tab=today", "tab"), $ListBuild("state=blocked", "state"), $ListBuild("blockedBy=part001", "blockedBy"),
		$ListBuild("around=EE05A91C-F442-4A86-847B-0D0CD7C277D9", "around"), $ListBuild("limit=0", "limit"),
		$ListBuild("limit=505", "limit"), $ListBuild("limit=ten", "limit"), $ListBuild("tab=", "tab"),
		$ListBuild("around=00000000-0000-4000-8000-000000000000", "around"))
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i)
		If ..Get("/board?"_$List(case, 1), 400, .answer) {
			Do $$$AssertEquals(answer.code_" "_answer.details.field, "bad_request "_$List(case, 2), $List(case, 1))
			Do $$$AssertTrue(answer.message [ $List(case, 2), $List(case, 1)_": the message names the parameter: "_answer.message)
		}
	}
}

/// A scenario the build does not list answers <code>404 not_found</code>: the first build lists <code>friday</code>
/// only, so <code>scenario=monday</code> has no board.
Method TestScenarioNotListed()
{
	If ..Get("/board?scenario=monday", 404, .answer) {
		Do $$$AssertEquals(answer.code, "not_found", "scenario=monday: the code")
	}
	If ..Get("/board?scenario=friday&limit=1", 200, .answer) {
		Do $$$AssertEquals(answer.context.workspaceId, "base", "scenario=friday is the base workspace's board")
	}
}

/// Before stage <code>data</code> is done the board, an order's evidence, a part and the next lot all answer
/// <code>503 not_ready</code> naming check <code>data</code>, with <code>Retry-After: 5</code>, rather than a
/// <code>404</code> for an id the data does not hold yet. Needs an instance stopped before that stage.
Method TestNotReadyBeforeData()
{
	Set stage = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	If '$$$AssertTrue('$IsObject(stage) || (stage.state '= "done"), "this instance stopped before stage data was done") Quit
	For path = "/board", "/orders/ee05a91c-f442-4a86-847b-0d0cd7c277d9/evidence", "/parts/PART001", "/lots/next?part=PART004" {
		If '..Get(path, 503, .answer, .headers) Continue
		Do $$$AssertEquals(answer.code, "not_ready", path_": the code")
		Do $$$AssertEquals(..Joined(answer.details.failedChecks), "data", path_": details.failedChecks names check data")
		Do $$$AssertEquals($Get(headers("RETRY-AFTER")), 5, path_": Retry-After 5")
	}
}

/// <code>GET /orders/{orderId}/evidence</code> on F1 for Lakeview Supermarket's order: through the gateway, the answer
/// is exactly what <code>Contrast.Evidence.OrderEvidence</code> builds from the engine's bundle of the order, with the
/// whole-body tag; an id that is not an open order of the plan answers <code>404 not_found</code>.
Method TestOrderEvidenceRoute()
{
	Set extras = ..Reference("extras.json")
	If '$$$AssertTrue($IsObject(extras), "extras.json is at "_..#REFERENCE) Quit
	Set orderId = extras.demonstrationOrder.orderId, path = "/orders/"_orderId_"/evidence"
	If '..Get(path, 200, .answer, .headers) Quit
	Set sc = ##class(Contrast.Evidence).OrderEvidence("base", ..Generation(), orderId, .direct)
	If '$$$AssertStatusOK(sc, "the order's answer built in the instance") Quit
	Do $$$AssertEquals(answer.%ToJSON(), direct.%ToJSON(), "the route answers exactly the order's answer built from the engine's bundle")
	Do $$$AssertEquals(answer.order.orderId_" "_answer.order.state_" "_answer.order.position, orderId_" "_extras.demonstrationOrder.state_" "_extras.demonstrationOrder.position, "the demonstration order, its state and its queue position")
	Do $$$AssertEquals(answer.context.workspaceId_" "_answer.context.planId, "base "_..Current(), "the base workspace's current plan")

	// The tag covers the whole body: an episode's state can move while the plan and the revision stay.
	Set before = ##class(%DynamicObject).%FromJSON(answer.%ToJSON())
	If $$$AssertTrue(before.shortages.%Size() > 0, "the order has a shortage episode") {
		Do before.shortages.%Get(0).%Set("state", $Select(before.shortages.%Get(0).state = "decision_required": "decision_recorded", 1: "decision_required"))
	}
	Do ..AssertTagged(path, before, "order "_$Extract(orderId, 1, 8))

	Set cases = $ListBuild("00000000-0000-4000-8000-000000000000", $ZConvert(orderId, "U"), "not-an-order", "PROD007")
	For i = 1:1:$ListLength(cases) {
		If ..Get("/orders/"_$List(cases, i)_"/evidence", 404, .refused) {
			Do $$$AssertEquals(refused.code_": "_refused.message, "not_found: No open order with this id in the current plan.", $List(cases, i)_" names no open order")
		}
	}
}

/// <code>GET /suppliers/{supplierId}/deliveries</code> on F1 for every row of the board's list of late deliveries by
/// supplier: the answer is exactly what <code>Contrast.API.Board.SupplierDeliveries</code> builds, its supplier is the
/// board's row as sent, and its shipments add up to that row's figures and to the reference's counts for the supplier
/// (delivered, late against each date, overdue and not yet delivered), newest delivery first and the longest overdue
/// first. It changes nothing (the workspace's revision and plan stay), it carries the whole-body tag, and an id that is
/// no row of the list answers <code>404 not_found</code>.
Method TestSupplierDeliveriesRoute()
{
	Set ref = ..Reference("board.json")
	If '$$$AssertTrue($IsObject(ref), "board.json is at "_..#REFERENCE) Quit
	Set iter = ref.suppliers.%GetIterator()
	While iter.%GetNext(, .one) { Set expected(one.supplierId) = one }
	If '..Get("/board", 200, .board) Quit
	Set list = ""
	Set iter = board.figures.%GetIterator()
	While iter.%GetNext(, .figure) { If figure.id = "supplier_on_time" Set list = figure.bySupplier }
	If '$$$AssertTrue($IsObject(list) && (list.rows.%Size() > 0), "the board's list of late deliveries by supplier has rows") Quit
	Set rows = list.rows.%GetIterator(), seen = 0
	While rows.%GetNext(, .row) {
		Set id = row.supplierId, path = "/suppliers/"_id_"/deliveries", name = id_" ("_row.supplierName_")"
		If '..Get(path, 200, .answer, .headers) Continue
		Set seen = seen + 1
		Do $$$AssertEquals(..Keys(answer), "context,supplier,overdue,deliveries,deliveriesTotal,rule", name_": the answer's fields, in the description's order")
		Do $$$AssertEquals(answer.supplier.%ToJSON(), row.%ToJSON(), name_": the supplier is the board's row, as sent")
		Do $$$AssertEquals(answer.context.planId_" "_answer.context.revision, board.context.planId_" "_board.context.revision, name_": the board's plan and revision")
		Set direct = ##class(Contrast.API.Board).SupplierDeliveries("base", ..Generation(), answer.context, id)
		If $$$AssertTrue($IsObject(direct), name_": built in the instance") {
			Do $$$AssertEquals(answer.%ToJSON(), direct.%ToJSON(), name_": the route answers exactly the record built in the instance")
		}
		// The record's shipments add up to the row pressed.
		Set lateC = 0, lateR = 0, last = "", ordered = 1, whole = 1
		Set each = answer.deliveries.%GetIterator()
		While each.%GetNext(, .s) {
			Set lateC = lateC + (s.daysLateCommitted > 0), lateR = lateR + (s.daysLateRequested > 0)
			If (last '= "") && (s.delivered ] last) Set ordered = 0
			Set last = s.delivered
			If (s.lines.%Size() = 0) || (s.%GetTypeOf("daysOverdue") '= "null") || (s.delivered ] answer.context.planningDate) Set whole = 0
		}
		Do $$$AssertEquals(answer.deliveriesTotal, row.delivered, name_": deliveries counted equal the row's delivered")
		Do $$$AssertEquals(answer.deliveries.%Size(), $Select(row.delivered > 400: 400, 1: row.delivered), name_": every delivery listed, up to 400")
		Do $$$AssertEquals(lateC, row.lateCommitted.numerator, name_": deliveries after the promised date equal the row's")
		Do $$$AssertEquals(lateR, row.lateRequested.numerator, name_": deliveries after the date asked for equal the row's")
		Do $$$AssertEquals(answer.overdue.%Size(), row.overdueShipments, name_": overdue shipments still on the way equal the row's")
		Do $$$AssertTrue(ordered, name_": newest delivery first")
		Do $$$AssertTrue(whole, name_": each delivery carries its lines and its dates, on or before the planning date")
		Set most = "", ordered = 1
		Set each = answer.overdue.%GetIterator()
		While each.%GetNext(, .s) {
			If (most '= "") && (s.daysOverdue > most) Set ordered = 0
			Set most = s.daysOverdue
			Do $$$AssertTrue((s.%GetTypeOf("delivered") = "null") && (s.daysOverdue > 0) && (answer.context.planningDate ] s.committed), name_": "_s.shipmentId_" is on its way, past its promised date")
		}
		Do $$$AssertTrue(ordered, name_": the longest overdue first")
		// And to the reference's counts for the supplier, read by key.
		If $$$AssertTrue($Data(expected(id)), name_": the reference holds the supplier") {
			Set want = expected(id)
			Do $$$AssertEquals(answer.deliveriesTotal_" "_lateC_" "_lateR, want.delivered_" "_(want.delivered - want.onTimeVsCommitted)_" "_(want.delivered - want.onTimeVsRequested), name_": delivered and late against each date, as the reference counts them")
		}
		If seen = 1 {
			// The tag covers the whole body: a shipment's record can change while the plan and the revision stay.
			Set before = ##class(%DynamicObject).%FromJSON(answer.%ToJSON())
			Do before.%Set("deliveriesTotal", before.deliveriesTotal + 1, "number")
			Do ..AssertTagged(path, before, name)
		}
	}
	Do $$$AssertEquals(seen, list.rows.%Size(), "every row of the list opens its record")
	If ..Get("/board", 200, .again) {
		Do $$$AssertEquals(again.context.planId_" "_again.context.revision, board.context.planId_" "_board.context.revision, "reading the records changed neither the plan nor the workspace's revision")
	}
	Set cases = $ListBuild("SUP-9999", "ALL", "sup-0001")
	For i = 1:1:$ListLength(cases) {
		If ..Get("/suppliers/"_$List(cases, i)_"/deliveries", 404, .refused) {
			Do $$$AssertEquals(refused.code_": "_refused.message, "not_found: No supplier with this id in the current plan's list of late deliveries.", $List(cases, i)_" names no row of the list")
		}
	}
}

/// <code>GET /parts/{partId}</code> on F1 for PART001: the answer is exactly what
/// <code>Contrast.Evidence.PartEvidence</code> builds from the engine's bundle of the part, with the whole-body tag;
/// a basket id, an unknown part and a text that is no id answer <code>404 not_found</code>.
Method TestPartRoute()
{
	If '..Get("/parts/PART001", 200, .answer, .headers) Quit
	Set sc = ##class(Contrast.Evidence).PartEvidence("base", ..Generation(), "PART001", .direct)
	If '$$$AssertStatusOK(sc, "the part's answer built in the instance") Quit
	Do $$$AssertEquals(answer.%ToJSON(), direct.%ToJSON(), "the route answers exactly the part's answer built from the engine's bundle")
	Do $$$AssertEquals(answer.part.partId_" "_answer.part.name, "PART001 "_..ProductName("PART001"), "the part and its name")

	// A product name can change while the plan and the revision stay.
	Set before = ##class(%DynamicObject).%FromJSON(answer.%ToJSON())
	Do before.part.%Set("name", before.part.name_" (old name)")
	Do ..AssertTagged("/parts/PART001", before, "part PART001")

	Set cases = $ListBuild("PROD007", "PART099", "PART001.json")
	For i = 1:1:$ListLength(cases) {
		If ..Get("/parts/"_$List(cases, i), 404, .refused) {
			Do $$$AssertEquals(refused.code_": "_refused.message, "not_found: No ingredient with this id in this workspace's data.", $List(cases, i)_" names no ingredient")
		}
	}
}

/// <code>GET /lots/next</code> on F1, the call of the judges' guide (PART004, one unit, shipping on the planning
/// date): every engine field equals the reference's lot example for it by key, the added fields are the workspace's,
/// and the answer is the engine's own <code>NextLots</code> written in the API's forms. The README's shorter call
/// gives the same answer and tag; a ship date before the planning date is raised to it.
Method TestNextLotRoute()
{
	If '..Get("/lots/next?part=PART004&quantity=1&shipDate=2026-12-11", 200, .answer, .headers) Quit
	Set context = answer.context
	Do $$$AssertEquals(..Keys(answer), "context,partId,partName,quantity,shipDate,shipDateForPlanning,shipDateRaised,boundary,shelfLifeDays,shelfLifeLastDay,result,lot,picks,freeEligibleUnits,shortfall,candidates,skipped,otherReading", "the answer's fields, in the description's order")
	If '..AssertLotExample(answer, "friday", "PART004", 1, "", "the guide's call") Quit
	Set ws = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	Do $$$AssertEquals(answer.shipDate_" "_answer.shipDateRaised, context.planningDate_" 0", "shipDate is the planning date, not raised")
	Do $$$AssertEquals(answer.shelfLifeDays, ws.shelfLifeDays, "shelfLifeDays is the workspace's")
	Do $$$AssertEquals(answer.partName, ..ProductName("PART004"), "partName is the product's name of the part")
	Set direct = ##class(Contrast.API.Board).NextLot(context, ##class(Contrast.Engine).NextLots("base", ..Generation(), "PART004", 1, "2026-12-11"))
	Do $$$AssertEquals(answer.%ToJSON(), direct.%ToJSON(), "the route answers the engine's NextLots in the API's forms")

	Do ..AssertTagged("/lots/next?part=PART004&quantity=1&shipDate=2026-12-11", ..Changed(answer, "freeEligibleUnits", answer.freeEligibleUnits + 10), "next lot PART004")
	If ..Get("/lots/next?part=PART004", 200, .readme, .readmeHeaders) {
		Do $$$AssertEquals(readme.%ToJSON(), answer.%ToJSON(), "the README's call (part only) answers as the guide's call")
		Do $$$AssertEquals($Get(readmeHeaders("ETAG")), $Get(headers("ETAG")), "with the same tag")
	}
	If ..Get("/lots/next?part=PART004&quantity=1&shipDate=2026-12-01", 200, .raised) {
		If ..AssertLotExample(raised, "friday", "PART004", 1, "2026-12-01", "a ship date before the planning date") {
			Do $$$AssertEquals(raised.shipDate_" "_raised.shipDateRaised_" "_raised.shipDateForPlanning, "2026-12-01 1 "_context.planningDate, "the ship date as asked, raised to the planning date")
		}
	}
	If ..Get("/lots/next?part=PART004&quantity=100&shipDate=2026-12-11", 200, .hundred) {
		Do ..AssertLotExample(hundred, "friday", "PART004", 100, "", "a hundred of PART004")
	}
	// A ship date after the planning date is kept: its boundary, and so the lots that last to it, move with it.
	Set later = $ListBuild($ListBuild("PART001", 4, "2027-01-20"), $ListBuild("PART002", 1, "2027-01-20"), $ListBuild("PART004", 1, "2026-12-12"))
	For i = 1:1:$ListLength(later) {
		Set case = $List(later, i), name = $ListToString(case, " ")
		If '..Get("/lots/next?part="_$List(case, 1)_"&quantity="_$List(case, 2)_"&shipDate="_$List(case, 3), 200, .kept) Continue
		If ..AssertLotExample(kept, "friday", $List(case, 1), $List(case, 2), $List(case, 3), "shipping later, "_name) {
			Do $$$AssertEquals(kept.shipDate_" "_kept.shipDateRaised_" "_kept.shipDateForPlanning, $List(case, 3)_" 0 "_$List(case, 3), name_": the ship date as asked, not raised")
		}
	}
}

/// <code>GET /parts/:partId/next-lot</code> answers as <code>GET /lots/next?part=</code> for the same part, on F1, for
/// three parts: one covered (PART004, one unit), one short (PART001, 71 units, one more than it holds free) and one no
/// ingredient of the data (PART099). The status, the body and the tag are the same; the two found ones are the
/// reference's lot examples; a part in the path route's query is not read, and its query is checked as the other's.
Method TestPartNextLotRoute()
{
	For case = $ListBuild("PART004", 1, 200, 0), $ListBuild("PART001", 71, 200, 1), $ListBuild("PART099", 1, 404, 0) {
		Set part = $List(case, 1), quantity = $List(case, 2), want = $List(case, 3), short = $List(case, 4), name = part_" "_quantity
		If '..Get("/lots/next?part="_part_"&quantity="_quantity, want, .byQuery, .queryHeaders) Continue
		If '..Get("/parts/"_part_"/next-lot?quantity="_quantity, want, .byPath, .pathHeaders) Continue
		If want = 404 {
			// An error carries its own correlation id: every other field is the same.
			Do byQuery.%Remove("correlationId"), byPath.%Remove("correlationId")
		}
		Do $$$AssertEquals(byPath.%ToJSON(), byQuery.%ToJSON(), name_": the path route answers as the query route")
		Do $$$AssertEquals($Get(pathHeaders("ETAG")), $Get(queryHeaders("ETAG")), name_": with the same tag")
		If want = 200 {
			Do ..AssertLotExample(byPath, "friday", part, quantity, "", name_" by the path route")
			Do $$$AssertEquals(byPath.shortfall > 0, short, name_": "_$Select(short: "short", 1: "covered")_", shortfall "_byPath.shortfall)
		} Else {
			Do $$$AssertEquals(byPath.code_": "_byPath.message, "not_found: No ingredient with this id in this workspace's data.", name_" by the path route")
		}
	}
	If ..Get("/parts/PART004/next-lot?part=PART001", 200, .path) && ..Get("/lots/next?part=PART004", 200, .query) {
		Do $$$AssertEquals(path.%ToJSON(), query.%ToJSON(), "a part in the path route's query is not read")
	}
	If ..Get("/parts/PART004/next-lot?quantity=0", 400, .refused) {
		Do $$$AssertEquals(refused.code_" "_refused.details.field_" "_refused.details.reason, "bad_request quantity out_of_range", "the path route's query is checked as the other's")
	}
}

/// The refusals of <code>GET /lots/next</code>, in the description's order: the query is checked (part, quantity,
/// shipDate; <code>400 bad_request</code> naming the parameter) before the part is looked up (<code>404
/// not_found</code>); a scenario the build does not list answers <code>404</code> on all three routes.
Method TestNextLotRefusals()
{
	Set cases = $ListBuild(
		$ListBuild("quantity=1", 400, "part missing"), $ListBuild("part=", 400, "part missing"),
		$ListBuild("part=PART004&quantity=0", 400, "quantity out_of_range"), $ListBuild("part=PART004&quantity=1000001", 400, "quantity out_of_range"),
		$ListBuild("part=PART004&quantity=ten", 400, "quantity malformed"), $ListBuild("part=PART004&quantity=1.5", 400, "quantity malformed"),
		$ListBuild("part=PART004&quantity=", 400, "quantity malformed"), $ListBuild("part=PART099&quantity=-1", 400, "quantity malformed"),
		$ListBuild("part=PART004&shipDate=2026-02-30", 400, "shipDate malformed"), $ListBuild("part=PART004&shipDate=11/12/2026", 400, "shipDate malformed"),
		$ListBuild("part=PART099&shipDate=2026-13-01", 400, "shipDate malformed"),
		$ListBuild("part=PART099", 404, ""), $ListBuild("part=PROD007", 404, ""), $ListBuild("part=PART004%3B", 404, ""))
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i), query = $List(case, 1)
		If '..Get("/lots/next?"_query, $List(case, 2), .refused) Continue
		If $List(case, 2) = 400 {
			Do $$$AssertEquals(refused.code_" "_refused.details.field_" "_refused.details.reason, "bad_request "_$List(case, 3), query)
			Do $$$AssertTrue(refused.message [ ("parameter "_refused.details.field), query_": the message names the parameter: "_refused.message)
		} Else {
			Do $$$AssertEquals(refused.code_": "_refused.message, "not_found: No ingredient with this id in this workspace's data.", query)
		}
	}
	If ..Get("/lots/next?part=PART004&quantity=1000000", 200, .most) {
		Do $$$AssertEquals(most.result_" "_most.shortfall, "not_enough "_(1000000 - most.freeEligibleUnits), "the largest quantity is accepted and answered not_enough")
	}
	// Leading zeros are a whole number's too: eight digits that make 1 are 1.
	If ..Get("/lots/next?part=PART004&quantity=00000001", 200, .zeros) && ..Get("/lots/next?part=PART004&quantity=1", 200, .one) {
		Do $$$AssertEquals(zeros.%ToJSON(), one.%ToJSON(), "quantity=00000001 answers as quantity=1")
	}
	// The latest ship date is a stated number of days after the planning date; a valid date past it is refused, never
	// a server error, and an early date of any year is raised to the planning date.
	Set planningDate = ##class(Contrast.Workspace).Context("base").planningDate
	Set latest = $ZDate($ZDateH(planningDate, 3) + $Parameter("Contrast.API.Board", "LATESTSHIPDAYS"), 3)
	Set past = $ZDate($ZDateH(latest, 3) + 1, 3)
	If ..Get("/lots/next?part=PART004&shipDate="_latest, 200, .last) {
		Do $$$AssertEquals(last.shipDate_" "_last.shipDateRaised_" "_last.shipDateForPlanning, latest_" 0 "_latest, "the latest ship date "_latest_" is answered")
	}
	For query = "part=PART004&shipDate="_past, "part=PART004&shipDate=9999-12-20", "part=PART004&shipDate=9999-12-31", "part=PART099&shipDate=9999-12-31" {
		If ..Get("/lots/next?"_query, 400, .refused) {
			Do $$$AssertEquals(refused.code_" "_refused.details.field_" "_refused.details.reason, "bad_request shipDate out_of_range", query)
			Do $$$AssertTrue(refused.message [ "parameter shipDate", query_": the message names the parameter: "_refused.message)
		}
	}
	For shipDate = "1800-01-01", "0001-01-01" {
		If ..Get("/lots/next?part=PART004&shipDate="_shipDate, 200, .early) {
			Do $$$AssertEquals(early.shipDate_" "_early.shipDateRaised_" "_early.shipDateForPlanning, shipDate_" 1 "_planningDate, shipDate_" is raised to the planning date")
		}
	}
	If ..Get("/lots/next?part=PART004&shipDate=0000-01-01", 400, .refused) {
		Do $$$AssertEquals(refused.details.field_" "_refused.details.reason, "shipDate malformed", "0000-01-01 is no calendar date")
	}
	For path = "/lots/next?part=PART004", "/parts/PART001", "/orders/ee05a91c-f442-4a86-847b-0d0cd7c277d9/evidence" {
		If ..Get(path_$Select(path [ "?": "&", 1: "?")_"scenario=monday", 404, .refused) {
			Do $$$AssertEquals(refused.code, "not_found", path_" with scenario=monday")
		}
	}
}

/// The next lot is answered only on the context it was finished on. With <code>CONTRAST_TEST_MODE</code> 1 the test
/// hook moves the base workspace while the answer is built: its revision moved once, the answer is built again and
/// carries the moved context; moved twice, <code>409 plan_changed</code> with the current plan's id; its generation
/// moved, <code>409 generation_ended</code> with the current generation. The workspace row is put back at the end.
Method TestNextLotContextMoves()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" {
		Do $$$AssertSkipped("the test needs CONTRAST_TEST_MODE=1: it moves the context through the test hook")
		Quit
	}
	Set path = "/lots/next?part=PART004&quantity=1&shipDate=2026-12-11"
	Set before = ##class(Contrast.Workspace).Context("base")
	Try {
		Set ^Contrast.TestFailAt("context_moves", "next_lot") = 1
		If ..Get(path, 200, .once) {
			Do $$$AssertEquals(once.context.revision, before.revision + 1, "moved once: built again on the moved context")
			Do $$$AssertTrue(##class(Contrast.Evidence).Unchanged("base", once.context), "its context is the one that holds now")
		}
		Do $$$AssertNotTrue($Data(^Contrast.TestFailAt("context_moves", "next_lot")), "the move was made and its node removed")
		Set ^Contrast.TestFailAt("context_moves", "next_lot") = 2
		If ..Get(path, 409, .twice) {
			Do $$$AssertEquals(twice.code_" "_twice.details.currentPlanId, "plan_changed "_before.planId, "moved twice: plan_changed with the current plan's id")
		}
		Set ^Contrast.TestFailAt("context_moves", "next_lot") = 1, ^Contrast.TestFailAt("context_moves", "next_lot", "field") = "generation"
		If ..Get(path, 409, .reset) {
			Do $$$AssertEquals(reset.code_" "_reset.details.currentGeneration, "generation_ended "_(before.generation + 1), "the generation moved: generation_ended with the current generation")
		}
	} Catch ex {
		Do $$$AssertFailure("TestNextLotContextMoves raised "_ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("context_moves"), ^Contrast.TestFailAt("build_fails")
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET revision = ?, generation = ? WHERE id = 'base'", before.revision, before.generation)
	Do $$$AssertTrue(##class(Contrast.Evidence).Unchanged("base", before), "the workspace's context is put back")
}

/// Asserts the tag of a read whose body holds more than the plan, at <var>path</var>: the current answer's
/// <code>ETag</code> is the plan, the revision and the digest of the whole body; the same tag answers
/// <code>304</code> with no body; the tag of <var>before</var>, the body as it was before something in it changed while
/// the plan and the revision stayed, gets the whole current body with the current tag.
Method AssertTagged(path As %String, before As %DynamicObject, name As %String)
{
	Set sc = ..Http(path, "", .status, .headers, .text)
	If '$$$AssertStatusOK(sc, name_": GET") Quit
	Set answer = ##class(%DynamicObject).%FromJSON(text), tag = $Get(headers("ETAG"))
	Set context = answer.context
	Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "private, no-cache", name_": Cache-Control")
	Do $$$AssertTrue($Match(tag, """"_context.planId_"\."_context.revision_"\.[0-9a-f]{16}"""), name_": the tag holds the plan, the revision and a digest: "_tag)
	Do $$$AssertEquals(tag, ##class(Contrast.API.Board).Tag(context, text), name_": the digest is of the whole body")
	Set sc = ..Http(path, $ListBuild("If-None-Match", tag), .status, , .same)
	Do $$$AssertEquals(status_" "_$Length(same), "304 0", name_": its own tag answers 304 with no body")
	Set old = ##class(Contrast.API.Board).Tag(before.context, before.%ToJSON())
	Do $$$AssertEquals($Piece(old, ".", 1, 2), $Piece(tag, ".", 1, 2), name_": the earlier body had the same plan and revision")
	Do $$$AssertTrue(old '= tag, name_": and another tag")
	Set sc = ..Http(path, $ListBuild("If-None-Match", old), .status, .newHeaders, .fresh)
	Do $$$AssertEquals(status, 200, name_": the earlier body's tag gets an answer")
	Do $$$AssertEquals(fresh, text, name_": the whole current body")
	Do $$$AssertEquals($Get(newHeaders("ETAG")), tag, name_": with the current tag")
}

/// Asserts that the answer <var>answer</var> of <code>GET /lots/next</code> equals, by key, the reference's lot
/// example of <var>label</var> for <var>partId</var>, <var>quantity</var> and the requested ship date
/// <var>shipDate</var> ("" for none). Returns 0 when there is no such example.
Method AssertLotExample(answer As %DynamicObject, label As %String, partId As %String, quantity As %Integer, shipDate As %String, name As %String) As %Boolean
{
	Set want = ""
	Set iter = ..Reference("extras.json").lotExamples.%GetIterator()
	While iter.%GetNext(.key, .entry) {
		Set example = entry.example
		If (entry.label = label) && (example.partId = partId) && (example.quantity = quantity) && (example.requestedShipDate = shipDate) Set want = example Quit
	}
	If '$$$AssertTrue($IsObject(want), name_": the reference has the example "_label_" "_partId_" "_quantity_" "_shipDate) Quit 0
	For key = "partId", "quantity", "result", "freeEligibleUnits", "shortfall" {
		Do $$$AssertEquals(answer.%Get(key), want.%Get(key), name_": "_key)
	}
	For key = "shipDateForPlanning", "boundary" {
		Do $$$AssertEquals(answer.%Get(key), $Extract(want.%Get(key), 1, 10), name_": "_key)
	}
	Do $$$AssertEquals(..LotText(answer.lot), ..LotText(want.lot, 1), name_": lot")
	For key = "candidates", "skipped" {
		Set got = "", wanted = ""
		Set lots = answer.%Get(key).%GetIterator()
		While lots.%GetNext(, .lot) { Set got = got_$ListBuild(..LotText(lot)) }
		Set lots = want.%Get(key).%GetIterator()
		While lots.%GetNext(, .lot) { Set wanted = wanted_$ListBuild(..LotText(lot, 1)) }
		Do $$$AssertEquals($ListToString(got, "; "), $ListToString(wanted, "; "), name_": "_key)
	}
	Set got = "", wanted = ""
	Set picks = answer.picks.%GetIterator()
	While picks.%GetNext(, .pick) { Set got = got_$ListBuild(pick.partId_" "_pick.lotId_" "_pick.quantity_" "_pick.expiry_" "_pick.lotKind) }
	Set picks = want.picks.%GetIterator()
	While picks.%GetNext(, .pick) { Set wanted = wanted_$ListBuild(pick.partId_" "_pick.lotId_" "_pick.quantity_" "_..Supplied(pick.expiry)_" "_pick.lotKind) }
	Do $$$AssertEquals($ListToString(got, "; "), $ListToString(wanted, "; "), name_": picks")
	Quit 1
}

/// One lot of a lot answer as text, every field by key; <var>reference</var> 1 for a lot of the reference, whose
/// expiry is written <code>YYYY-MM-DD hh:mm:ss</code>. "" for no lot.
ClassMethod LotText(lot As %DynamicObject, reference As %Boolean = 0) As %String
{
	If '$IsObject(lot) Quit ""
	Set expiry = $Select(reference: ..Supplied(lot.expiry), 1: lot.expiry)
	Quit lot.lotId_" "_lot.partId_" "_expiry_" "_lot.quantity_" "_lot.freeQuantity_" "_lot.lotKind_" simulated "_lot.simulated_" "_lot.status_" picked "_lot.pickedQuantity
}

/// A supplied date-time of the reference (<code>YYYY-MM-DD hh:mm:ss</code>) in the API's form.
ClassMethod Supplied(value As %String) As %String
{
	Quit $Translate(value, " ", "T")
}

/// A copy of <var>answer</var> with <var>key</var> set to the number <var>value</var>.
ClassMethod Changed(answer As %DynamicObject, key As %String, value As %Integer) As %DynamicObject
{
	Set copy = ##class(%DynamicObject).%FromJSON(answer.%ToJSON())
	Do copy.%Set(key, value, "number")
	Quit copy
}

/// The base workspace's generation.
ClassMethod Generation() As %Integer
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	Quit $Select($IsObject(row): row.generation, 1: "")
}

/// Asserts that the rows <var>items</var> equal the reference orders <var>want</var> of board.json, one by one.
Method AssertRows(items As %DynamicArray, want As %DynamicArray, name As %String)
{
	Do $$$AssertEquals(items.%Size(), want.%Size(), name_": the number of rows")
	Set differ = 0
	For i = 0:1:want.%Size() - 1 {
		Set order = want.%Get(i), item = items.%Get(i)
		If '$IsObject(item) Set differ = differ + 1 Continue
		Set primary = "", count = order.blockers.%Size()
		Set iter = order.blockers.%GetIterator()
		While iter.%GetNext(.key, .blocker) {
			If blocker.part = order.primaryBlocker Set primary = $ListBuild(blocker.part, blocker.needed, blocker.availableAtTurn, blocker.shortfall, ..Cause(blocker.cause))
		}
		Set wantRow = $ListBuild(order.position, order.id, order.customerId, order.customerName, order.remainingBaskets, order.placed, order.committed, ..State(order), order.expiryBoundary, count, primary)
		Set got = item.primaryBlocker, gotPrimary = ""
		If $IsObject(got) Set gotPrimary = $ListBuild(got.partId, got.needed, got.availableAtTurn, got.shortfall, got.cause)
		Set gotRow = $ListBuild(item.position, item.orderId, item.customerId, item.customerName, item.remainingBaskets, item.placedDate, item.committedShipDate, item.state, item.expiryBoundary, item.blockerCount, gotPrimary)
		If gotRow '= wantRow {
			Set differ = differ + 1
			If differ < 4 Do $$$LogMessage(name_": row "_order.position_" is "_$ListToString(gotRow, " ")_", the reference "_$ListToString(wantRow, " "))
		}
		If $IsObject(got) && (got.partName = got.partId) Set differ = differ + 1 Do $$$LogMessage(name_": row "_order.position_" shows its ingredient by id")
		Set action = $Case(item.state, "ready": $Select((item.dueGroup = "overdue") || (item.dueGroup = "today"): "release_today", 1: "ready_not_due"), "short": "decide_shortage,action_outstanding", "no_lasting_stock": "wait_for_lasting_stock", : "packing_pending,packing_open,packing_started")
		If (","_action_",") '[ (","_item.nextAction_",") Set differ = differ + 1 Do $$$LogMessage(name_": row "_order.position_" has next action "_item.nextAction)
	}
	Do $$$AssertEquals(differ, 0, name_": every row equals its order in board.json, with names and its next action")
}

/// The state of a board.json order in our words: <code>blocked</code> is <code>no_lasting_stock</code> when a blocker
/// is a shelf-life one, otherwise <code>short</code>.
ClassMethod State(order As %DynamicObject) As %String
{
	If order.state = "ready" Quit "ready"
	Set state = "short", iter = order.blockers.%GetIterator()
	While iter.%GetNext(.key, .blocker) {
		If blocker.cause = "shelfLife" Set state = "no_lasting_stock"
	}
	Quit state
}

/// A board.json blocker cause in our words.
ClassMethod Cause(cause As %String) As %String
{
	Quit $Case(cause, "takenByEarlierOrders": "taken_by_earlier_orders", "shelfLife": "shelf_life", "noFreeStock": "no_free_stock", : cause)
}

/// The orders of board.json by queue position, in <var>byPosition(position)</var>.
ClassMethod ByPosition(board As %DynamicObject, Output byPosition)
{
	Kill byPosition
	Set iter = board.orders.%GetIterator()
	While iter.%GetNext(.key, .order) { Set byPosition(order.position) = order }
}

/// The plan's rows of plan <var>planId</var> as the board compares them, by order id, in <var>line(" "_orderId)</var>.
ClassMethod PlanRows(planId As %String, Output line)
{
	Kill line
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT orderId, position, state, dueGroup, customerId, remainingBaskets, %ODBCOUT(placedDate) AS placed, %ODBCOUT(committedShipDate) AS committed, %ODBCOUT(boundaryDate) AS boundary, primaryBlockerPartId, blockers, releaseId FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ?", planId)
	While rs.%Next() {
		Set line(" "_rs.orderId) = $ListBuild(rs.position, rs.state, rs.dueGroup, rs.customerId, rs.remainingBaskets, rs.placed, rs.committed, rs.boundary, rs.primaryBlockerPartId, ##class(%DynamicArray).%FromJSON(rs.blockers).%Size(), rs.releaseId)
	}
}

/// Whether the plan's row of order <var>orderId</var> holds a blocker of part <var>partId</var>.
ClassMethod HasBlocker(orderId As %String, partId As %String) As %Boolean
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT blockers FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? AND orderId = ?", ..Current(), orderId)
	If 'rs.%Next() Quit 0
	Set found = 0, iter = ##class(%DynamicArray).%FromJSON(rs.blockers).%GetIterator()
	While iter.%GetNext(.key, .blocker) { If blocker.partId = partId Set found = 1 }
	Quit found
}

/// Whether install stage <var>stage</var> is done.
ClassMethod StageDone(stage As %String) As %Boolean
{
	Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen(stage)
	Quit $IsObject(row) && (row.state = "done")
}

/// The base workspace's current plan id.
ClassMethod Current() As %String
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	Quit $Select($IsObject(row): row.currentPlanId, 1: "")
}

/// The parts with a shortage episode not resolved in the base workspace's generation, sorted, joined by commas.
ClassMethod OpenEpisodeParts() As %String
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base"), parts = ""
	If '$IsObject(row) Quit ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT DISTINCT partId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = 'base' AND generation = ? AND state <> 'resolved' ORDER BY partId", row.generation)
	While rs.%Next() { Set parts = parts_$ListBuild(rs.partId) }
	Quit $ListToString(parts)
}

/// Column <var>column</var> of the base workspace's stored figure <var>figureId</var>.
ClassMethod Stored(figureId As %String, column As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT "_column_" FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId = ?", figureId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The product's own name of the part <var>partId</var>, "" when it has none.
ClassMethod ProductName(partId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Product WHERE uid = ?", partId)
	Quit $Select(rs.%Next(): rs.name, 1: "")
}

/// The first column of the first row of <var>sql</var>, a count, as a number.
ClassMethod Count(sql As %String, args...) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Quit -1
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: -1)
}

/// <code>{"orders", "baskets"}</code> as "orders baskets".
ClassMethod Pair(counts As %DynamicObject) As %String
{
	If '$IsObject(counts) Quit ""
	Quit counts.orders_" "_counts.baskets
}

/// The items of <var>array</var> joined by commas.
ClassMethod Joined(array As %DynamicArray) As %String
{
	If '$IsObject(array) Quit ""
	Set out = "", iter = array.%GetIterator()
	While iter.%GetNext(.key, .value) { Set out = out_$ListBuild(value) }
	Quit $ListToString(out)
}

/// The keys of <var>object</var>, in order, joined by commas.
ClassMethod Keys(object As %DynamicObject) As %String
{
	If '$IsObject(object) Quit ""
	Set keys = "", iter = object.%GetIterator()
	While iter.%GetNext(.key) { Set keys = keys_$ListBuild(key) }
	Quit $ListToString(keys)
}

/// A copied reference file of <code>tests/reference/</code>, or "" when it is not there.
ClassMethod Reference(name As %String) As %DynamicObject
{
	If '##class(%File).Exists(..#REFERENCE_name) Quit ""
	Set stream = ##class(%Stream.FileCharacter).%New()
	Set stream.TranslateTable = "UTF8"
	Do stream.LinkToFile(..#REFERENCE_name)
	Quit ##class(%DynamicObject).%FromJSON(stream)
}

/// Calls <code>GET</code> <var>path</var> through the gateway and asserts the status <var>want</var>, a JSON body and
/// the headers every answer carries. Returns whether it got them, with the body and the headers by upper-case name.
Method Get(path As %String, want As %Integer, Output body As %DynamicObject, Output headers) As %Boolean
{
	Set body = ""
	Set sc = ..Http(path, "", .status, .headers, .text)
	If '$$$AssertStatusOK(sc, "GET "_path) Quit 0
	If '$$$AssertEquals(status, want, "GET "_path_": the status") Do $$$LogMessage($Extract(text, 1, 300)) Quit 0
	Try { Set body = ##class(%DynamicObject).%FromJSON(text) } Catch { Set body = "" }
	If '$$$AssertTrue($IsObject(body), "GET "_path_" answers JSON") Quit 0
	Do $$$AssertEquals($ZConvert($Translate($Get(headers("CONTENT-TYPE")), " "), "L"), "application/json;charset=utf-8", "GET "_path_": Content-Type")
	Do $$$AssertEquals($Get(headers("X-CONTENT-TYPE-OPTIONS")), "nosniff", "GET "_path_": X-Content-Type-Options")
	Do $$$AssertTrue($Get(headers("X-CORRELATION-ID")) '= "", "GET "_path_": X-Correlation-Id")
	Quit 1
}

/// Sends <code>GET</code> <var>path</var> to the gateway, with the header pairs of <var>extra</var>. Returns the
/// status, the headers by upper-case name and the body as text.
ClassMethod Http(path As %String, extra As %List = "", Output status As %Integer, Output headers, Output text As %String) As %Status
{
	Kill headers
	Set status = "", text = ""
	Set base = ##class(Contrast.Test.Health).Base(), hostport = $Piece(base, "/", 3)
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece(hostport, ":", 1)
	If $Piece(hostport, ":", 2) '= "" Set request.Port = $Piece(hostport, ":", 2)
	Set request.Timeout = 30
	For i = 1:2:$ListLength(extra) Do request.SetHeader($List(extra, i), $List(extra, i + 1))
	Set sc = request.Get("/"_$Piece(base, "/", 4, *)_path)
	If $$$ISERR(sc) Quit sc
	Set response = request.HttpResponse, status = response.StatusCode
	Set name = "" For { Set name = response.GetNextHeader(name) Quit:name=""  Set headers($ZConvert(name, "U")) = response.GetHeader(name) }
	If $IsObject(response.Data) {
		Do response.Data.Rewind()
		While 'response.Data.AtEnd { Set text = text_response.Data.Read(32000) }
	} Else {
		Set text = response.Data
	}
	Set text = $ZConvert(text, "I", "UTF8")
	Quit $$$OK
}

}
