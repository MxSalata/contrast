/// Instance tests of the shelf life's last day read both ways: the next lot's answer with the other reading's lots
/// beside it, and <code>GET /rules/last-day</code>, both readings side by side. Each test reads the reading in force
/// from the base workspace, so it holds on an instance started with either value of
/// <code>CONTRAST_SHELF_LIFE_LAST_DAY</code> (F1, <code>too_soon</code>; F1-lastday, <code>counts</code>). Every figure
/// is read from the board or the engine; the lots named are the three that expire on 1 January 2027 in the supplied
/// data. Nothing is changed.
Class Contrast.Test.LastDayBoth Extends %UnitTest.TestCase
{

/// The workspace the tests read.
Parameter WS = "base";

/// The ingredients with a lot that expires on the last day of the shelf life for the planning date, each with the first
/// eight characters of that lot's id.
Parameter ONTHEDAY = "PART004:d205327a,PART007:9127f772,PART011:d087019c";

/// Candy canes: no lot of theirs expires on that day, so both readings give them the same lots.
Parameter CANES = "PART001";

/// For each ingredient with a lot on the last day, the next lot's answer names the reading in force and the other
/// reading's lots: when the last day counts, the lot on the day is the next lot and the other reading's lot is a later
/// one; when it is too soon, the other way round. The other reading's lot is the one <code>GET /rules/last-day</code>
/// names for it, and the one <code>next_lots_json</code> gives under that reading. Candy canes, with no lot on the day,
/// carry null.
Method TestTheNextLotCarriesTheOtherReading()
{
	Set inForce = ..InForce(), other = $Select(inForce = "too_soon": "counts", 1: "too_soon")
	If '..Get("/rules/last-day", .both) Quit
	For i = 1:1:$Length(..#ONTHEDAY, ",") {
		Set part = $Piece($Piece(..#ONTHEDAY, ",", i), ":", 1), onDay = $Piece($Piece(..#ONTHEDAY, ",", i), ":", 2)
		If '..Get("/lots/next?part="_part_"&quantity=1", .next) Continue
		Do $$$AssertEquals(next.shelfLifeLastDay, inForce, part_": the answer names the reading in force")
		If '$$$AssertTrue($IsObject(next.otherReading), part_": the other reading's lots are given") Continue
		Set mine = $Extract(next.lot.lotId, 1, 8), theirs = $Extract(next.otherReading.lot.lotId, 1, 8)
		Do $$$AssertEquals(next.otherReading.shelfLifeLastDay, other, part_": the other reading is named")
		Do $$$AssertEquals($Select(inForce = "counts": mine, 1: theirs), onDay, part_": the lot on the last day is the next lot when it counts")
		Do $$$AssertNotEquals($Select(inForce = "counts": theirs, 1: mine), onDay, part_": and not when it is too soon")
		Do $$$AssertEquals(next.otherReading.picks.%Get(0).lotId, next.otherReading.lot.lotId, part_": the other reading picks its first lot")
		// The same lot from the readings' own answer, and from the engine under the other reading.
		Set named = ""
		Set iter = both.lotsOnTheLastDay.%GetIterator()
		While iter.%GetNext(, .lot) { If lot.partId = part Set named = lot.nextLot }
		If $$$AssertTrue($IsObject(named), part_": GET /rules/last-day lists its lot") {
			Do $$$AssertEquals(named.%Get(inForce)_" "_named.%Get(other), next.lot.lotId_" "_next.otherReading.lot.lotId, part_": both answers name the same lots for each reading")
		}
		Set engine = ..EngineLot(part, other)
		Do $$$AssertEquals(next.otherReading.lot.lotId, engine, part_": the engine gives that lot under "_other)
	}
	If ..Get("/lots/next?part="_..#CANES_"&quantity=1", .canes) {
		Do $$$AssertEquals(canes.shelfLifeLastDay, inForce, "candy canes: the reading in force")
		Do $$$AssertEquals(canes.%GetTypeOf("otherReading"), "null", "candy canes: no lot of theirs is on the last day, so no other lots")
	}
}

/// <code>GET /rules/last-day</code> works both readings out and changes nothing: the workspace's row, its plan, its
/// board figures, its lots' eligibility and its record of events are the same before and after, and the board answers
/// the same context and summary. The reading in force has the board's own counts; the other has what the engine's plan gives under
/// it, and differs. The lots on the last day are the three of the supplied data.
Method TestBothReadingsChangeNothing()
{
	Set inForce = ..InForce(), other = $Select(inForce = "too_soon": "counts", 1: "too_soon")
	If '..Get("/board", .board) Quit
	Set before = ..Rows(), boardBefore = board.context.%ToJSON()_board.summary.%ToJSON()
	If '..Get("/rules/last-day", .both) Quit
	If '..Get("/rules/last-day", .again) Quit
	Set after = ..Rows()
	Do $$$AssertEquals(after, before, "the workspace's rows are as they were (before: "_before_"; after: "_after_")")
	If ..Get("/board", .board) Do $$$AssertEquals(board.context.%ToJSON()_board.summary.%ToJSON(), boardBefore, "GET /board answers the same context and summary")
	Do $$$AssertEquals(again.%ToJSON(), both.%ToJSON(), "asked twice, the same answer")

	Do $$$AssertEquals(both.shelfLifeLastDay, inForce, "the reading in force")
	Do $$$AssertEquals(both.boundary, $ZDate($ZDateH(both.context.planningDate, 3) + both.shelfLifeDays, 3), "the last day is the planning date plus the shelf life")
	If '$$$AssertEquals(both.readings.%Size(), 2, "two readings") Quit
	Set first = both.readings.%Get(0), second = both.readings.%Get(1)
	Do $$$AssertEquals(first.shelfLifeLastDay_" "_second.shelfLifeLastDay, "counts too_soon", "counts first, then too_soon")
	Set mine = $Select(inForce = "counts": first, 1: second), theirs = $Select(inForce = "counts": second, 1: first)
	Do $$$AssertEquals(mine.inForce_" "_theirs.inForce, "1 0", "inForce marks the reading in force")
	Set byState = board.summary.byState
	For state = "ready", "short", "no_lasting_stock", "released" {
		Set key = $Case(state, "no_lasting_stock": "noLastingStock", : state)
		Do $$$AssertEquals(..Pair(mine.%Get(key)), ..Pair(byState.%Get(state)), inForce_": "_state_" as the board counts it")
	}
	Do $$$AssertEquals(mine.openOrders, board.summary.openOrders, inForce_": the open orders as the board counts them")
	// The other reading as the engine's plan gives it on the workspace's data.
	Set input = ##class(Contrast.Engine).BuildInput(both.context.workspaceId, both.context.generation, "full")
	Set sc = ##class(Contrast.Engine).Unwrap(##class(Contrast.Engine).Call("plan_json", ##class(Contrast.Engine).WithLastDay(input, other)), .plan)
	If $$$AssertStatusOK(sc, "the engine's plan under "_other) {
		Set iter = plan.summary.byState.%GetIterator()
		While iter.%GetNext(, .one) {
			Set key = $Case(one.state, "no_lasting_stock": "noLastingStock", : one.state)
			Do $$$AssertEquals(..Pair(theirs.%Get(key)), one.orders_" "_one.baskets, other_": "_one.state_" as the engine's plan gives it")
		}
		Do $$$AssertEquals(theirs.openOrders, plan.summary.openOrders, other_": the open orders")
	}
	Do $$$AssertNotEquals(..Pair(theirs.ready), ..Pair(mine.ready), "the two readings make different orders ready")

	Set got = "", iter = both.lotsOnTheLastDay.%GetIterator()
	While iter.%GetNext(, .lot) {
		Set got = got_$Select(got = "": "", 1: ",")_lot.partId_":"_$Extract(lot.lotId, 1, 8)
		Do $$$AssertEquals($Extract(lot.expiry, 1, 10), both.boundary, lot.partId_": its lot expires on the last day")
		Do $$$AssertTrue(lot.partName '= "", lot.partId_": named")
	}
	Do $$$AssertEquals(got, ..#ONTHEDAY, "the lots on the last day, by ingredient")
}

/// The reading the base workspace holds, which is the one the instance started with.
Method InForce() As %String
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(..#WS)
	If '$$$AssertTrue($IsObject(row), "the base workspace exists") Quit ""
	Set value = ##class(Contrast.Stage.Workspace).LastDay(row.shelfLifeLastDay)
	Do $$$AssertEquals(value, ##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY"), "the base workspace holds the value the instance started with")
	Quit value
}

/// The next lot's id that <code>next_lots_json</code> gives for one unit of <var>part</var> on the planning date, on
/// the base workspace's data under the reading <var>lastDay</var>.
Method EngineLot(part As %String, lastDay As %String) As %String
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(..#WS)
	Set input = ##class(Contrast.Engine).BuildInput(row.id, row.generation, part)
	Set request = {"partId": (part), "quantity": 1}
	Do request.%Set("shipDate", "", "null")
	Set sc = ##class(Contrast.Engine).Unwrap(##class(Contrast.Engine).Call("next_lots_json", ##class(Contrast.Engine).WithLastDay(input, lastDay), request.%ToJSON()), .answer)
	If '$$$AssertStatusOK(sc, part_": the engine answers under "_lastDay) Quit ""
	Quit $Select($IsObject(answer.lot): answer.lot.lotId, 1: "")
}

/// What the base workspace has written: its row's revision, plan revision, current plan and rules digest, and its rows
/// of plans, plan lines, board figures, lot eligibility and events.
Method Rows() As %String
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(..#WS)
	If '$IsObject(row) Quit ""
	Set out = row.revision_" "_row.planRevision_" "_row.currentPlanId_" "_row.rulesHash
	For table = "PlanRun", "PlanLine", "BoardFigure", "LotEligibility", "AuditEvent" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data."_table_" WHERE workspaceId = ?", row.id)
		Do rs.%Next()
		Set out = out_", "_table_" "_rs.%GetData(1)
	}
	Quit out
}

/// Calls <code>GET</code> <var>path</var> through the gateway and asserts 200 and a JSON body.
Method Get(path As %String, Output body As %DynamicObject) As %Boolean
{
	Set body = ""
	Set sc = ##class(Contrast.Test.Board).Http(path, "", .status, .headers, .text)
	If '$$$AssertStatusOK(sc, "GET "_path) Quit 0
	If '$$$AssertEquals(status, 200, "GET "_path_": the status") Do $$$LogMessage($Extract(text, 1, 300)) Quit 0
	Try { Set body = ##class(%DynamicObject).%FromJSON(text) } Catch { Set body = "" }
	Quit $$$AssertTrue($IsObject(body), "GET "_path_" answers JSON")
}

/// <code>{"orders", "baskets"}</code> as "orders baskets".
ClassMethod Pair(counts As %DynamicObject) As %String
{
	If '$IsObject(counts) Quit ""
	Quit counts.orders_" "_counts.baskets
}

}
