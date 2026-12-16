/// Instance tests of the setting <code>CONTRAST_SHELF_LIFE_LAST_DAY</code>: whether a lot that expires on the last day
/// of the shelf life may ship. Every answer is read through the gateway at <code>Contrast.Test.Health.Base()</code>, on
/// an instance at its first start, and held to the figures of the supplied data for the value the base workspace was
/// made with: <code>too_soon</code> (F1, the default) or <code>counts</code> (F1-lastday). Nothing is changed but a stored setting,
/// which the test that changes it puts back.
Class Contrast.Test.LastDay Extends %UnitTest.TestCase
{

/// The workspace the tests read.
Parameter WS = "base";

/// The gingerbread part, whose next lot on Friday is the one that expires exactly on the last day of the shelf life.
Parameter GINGERBREAD = "PART004";

/// The shipment of 117 packs of candy canes, whose guide gives the date packs must keep until.
Parameter SHIPMENT = "a91f55ee-528e-43a5-9dfc-97b445ea05e6";

/// On the first start, the workspace's rules, the board, the next lot of gingerbread, the stock figure's words and the
/// shipment guide's dates all follow the value the base workspace holds, which is the one the instance started with:
/// <ul><li><code>counts</code>: 178 orders ready (241 baskets), 144 short, 182 whose stock expires too soon;
/// the next lot of gingerbread is <code>d205327a</code>, which expires on 1 January 2027; the stock too close to
/// expiry is the lots expiring to the day before the planning date plus 21 days, to 31 December 2026; packs for the
/// orders due now must keep until 1 January 2027.</li>
/// <li><code>too_soon</code>: 173 ready (231 baskets), 139 short, 192 with no stock that lasts; that lot is skipped as
/// too close to expiry and the next lot is <code>7c6c1fec</code>; the stock figure takes in 1 January 2027 itself;
/// packs must keep until 2 January 2027.</li></ul>
Method TestTheBoardFollowsTheSetting()
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(..#WS)
	If '$$$AssertTrue($IsObject(row), "the base workspace exists") Quit
	If (row.revision '= 0) || (row.generation '= 1) {
		Do $$$AssertSkipped("the base workspace is no longer as a first start leaves it (generation "_row.generation_", revision "_row.revision_")")
		Quit
	}
	Set value = ##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY"), tooSoon = (value = "too_soon")
	Do $$$AssertEquals(##class(Contrast.Stage.Workspace).LastDay(row.shelfLifeLastDay), value, "the base workspace holds the value the instance started with, "_value)
	Do $$$AssertEquals(row.rulesHash, ##class(Contrast.Engine).RulesHash(##class(Contrast.Stage.Workspace).RowSettings(row)), "the workspace's rules digest is the one of its settings")

	// The workspace's rules, as the page's header reads them.
	If ..Get("/workspace", .info) {
		Do $$$AssertEquals(info.rules.shelfLifeLastDay, value, "GET /workspace: rules.shelfLifeLastDay")
		Do $$$AssertEquals(info.rules.shelfLifeDays_" "_info.rules.boundaryForPlanningDate, "21 2027-01-01", "the shelf life and the boundary of the planning date do not move")
	}

	// The board.
	If ..Get("/board", .board) {
		Set want = $Select(tooSoon: "173 231,139,192", 1: "178 241,144,182")
		Set byState = board.summary.byState
		Set got = ..Pair(byState.%Get("ready"))_","_byState.%Get("short").orders_","_byState.%Get("no_lasting_stock").orders
		Do $$$AssertEquals(got, want, "GET /board: ready (orders, baskets), short, stock expires too soon")
		Do $$$AssertEquals(board.summary.openOrders, 504, "504 open orders either way")
		Set iter = board.figures.%GetIterator()
		While iter.%GetNext(, .figure) {
			If figure.id '= "stock_inside_window" Continue
			Set words = "Units expiring from the planning date to "_$Select(tooSoon: "", 1: "the day before ")_"the planning date plus 21 days"
			Do $$$AssertEquals(figure.formula, words, "the stock figure's formula in words")
			Do $$$AssertEquals(figure.lotsExpireBy, $Select(tooSoon: "2027-01-01", 1: "2026-12-31"), "the last day inside the window")
			Do $$$AssertEquals(figure.value, $Select(tooSoon: 64569, 1: 61189), "the units too close to expiry to ship")
		}
	}

	// The next lot of gingerbread, task 2.
	If ..Get("/lots/next?part="_..#GINGERBREAD_"&quantity=1", .next) {
		Do $$$AssertEquals(next.boundary, "2027-01-01", "the boundary is the ship date for planning plus 21 days")
		Set lot = $Select($IsObject(next.lot): $Extract(next.lot.lotId, 1, 8), 1: "")
		Do $$$AssertEquals(lot, $Select(tooSoon: "7c6c1fec", 1: "d205327a"), "the next lot of "_..#GINGERBREAD)
		Set skipped = "", iter = next.skipped.%GetIterator()
		While iter.%GetNext(, .one) { If $Extract(one.lotId, 1, 8) = "d205327a" Set skipped = one.status }
		Do $$$AssertEquals(skipped, $Select(tooSoon: "shelf_life_too_short", 1: ""), "the lot that expires on 1 January 2027 is skipped as too close to expiry only under too_soon")
	}

	// The guide under a shipment's expiry date.
	If ..Get("/shipments/"_..#SHIPMENT, .shipment) {
		Set guide = shipment.lines.%Get(0).guide
		Do $$$AssertEquals(guide.dueNowFrom, $Select(tooSoon: "2027-01-02", 1: "2027-01-01"), "the date packs must keep until for the orders due now")
	}
}

/// A start after the first with a value other than <code>counts</code> and <code>too_soon</code>, as a restart with a
/// misspelt line in <code>.env</code> stores it: check <code>mode</code> fails, naming the setting, its value and its
/// two values, where <code>too_soon</code> gives the verdict the value in force gives; and the rule settings a reset
/// or a visitor's workspace takes read the misspelt value as <code>counts</code>, so the rules hash they store is the
/// one their plan gives. The stored value is put back.
Method TestMisspeltAfterTheFirstStart()
{
	Set name = "CONTRAST_SHELF_LIFE_LAST_DAY", had = $Data(^Contrast.Config("setting", name), stored)
	Try {
		Do $$$AssertTrue(##class(Contrast.Data.Workspace).KeyIdxExists(..#WS), "the base workspace exists, as after the first start")
		Set inForce = ##class(Contrast.Health).ReadyMode(.detail)
		Set ^Contrast.Config("setting", name) = "counts"
		Set counts = ##class(Contrast.Engine).RulesHash(##class(Contrast.Stage.Workspace).Settings())
		Set ^Contrast.Config("setting", name) = "too_soon"
		Do $$$AssertEquals(##class(Contrast.Health).ReadyMode(.detail), inForce, "too_soon gives check mode the verdict of the value in force: "_detail)
		Set ^Contrast.Config("setting", name) = "too-soon"
		Do $$$AssertNotTrue(##class(Contrast.Health).ReadyMode(.detail), "too-soon fails check mode")
		Do $$$AssertEquals($Piece(detail, ":"), name_"=too-soon is not one of its values", "naming the setting and its value: "_detail)
		Do $$$AssertTrue(detail [ " to counts or too_soon.", "and its two values: "_detail)
		Set settings = ##class(Contrast.Stage.Workspace).Settings()
		Do $$$AssertEquals(settings.shelfLifeLastDay, "counts", "a reset or a visitor's workspace reads too-soon as counts")
		Do $$$AssertEquals(##class(Contrast.Engine).RulesHash(settings), counts, "and hashes its rules as counts, as its plan does")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error")
	}
	If had # 2 { Set ^Contrast.Config("setting", name) = stored } Else { Kill ^Contrast.Config("setting", name) }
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
