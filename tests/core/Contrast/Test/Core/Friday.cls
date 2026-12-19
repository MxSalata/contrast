/// The core suite: the unit tests the package manager's own test command runs on an installed Contrast, in namespace
/// <code>SC</code>, with <code>zpm "test contrast -only"</code>. It needs nothing but the install: no test mode, no
/// copied file, no instance of its own. Each test reads Contrast's API on the instance's web server, as the page
/// does, or calls the engine in this process, and changes nothing.
/// <p>The figures are the headline figures of the contest's Friday, 11 December 2026, under the reading of the shelf
/// life's last day the instance started with (<code>CONTRAST_SHELF_LIFE_LAST_DAY</code>); the separate implementation
/// in <code>tests/reference/</code> gives the same ones, and <code>scripts/verify.sh</code> sets the two side by
/// side from outside the instance.</p>
/// <p>A workspace that is no longer as the start left it (a release, a receipt) has other figures: the tests that
/// read them are skipped with a line that says so, and <b>Reset this workspace</b> on the page brings the Friday
/// back.</p>
Class Contrast.Test.Core.Friday Extends %UnitTest.TestCase
{

/// The workspace every installation has.
Parameter WS = "base";

/// Candy canes, the ingredient that is short on the Friday, and gingerbread cookies, the one the late delivery costs.
Parameter CANES = "PART001";

Parameter GINGERBREAD = "PART004";

/// The Friday's figures when a lot that expires exactly 21 days after the ship date is too soon to ship, the start's
/// default: the orders due now that are ready and short; the orders the recommended delivery makes ready and the
/// ready orders it leaves short; the same two for the late delivery; the late delivery's first pack that costs a
/// ready order.
Parameter TOOSOON = "94,3,56,0,104,9,120";

/// The same figures when that lot may ship.
Parameter COUNTS = "94,3,56,0,113,10,120";

/// The lot of gingerbread cookies to use next under each reading, by the first eight characters of its id: the lot
/// that expires on 4 January 2027, and the one that expires on 1 January 2027, the last day itself.
Parameter LOTTOOSOON = "7c6c1fec";

Parameter LOTCOUNTS = "d205327a";

/// The allocation engine runs inside this IRIS process: Embedded Python imports it, and its self-test, one plan of
/// the two-order input the wrapper class keeps in XData, gives the checksum the class keeps beside it.
Method TestEngineSelfTest()
{
	Set ok = ##class(Contrast.Engine).Ready(.detail, .figures)
	Do $$$AssertTrue(ok, "the engine's readiness check passes: "_detail)
	Do $$$AssertEquals(figures.selfTestDigest, ##class(Contrast.Engine).%GetParameter("SELFTESTDIGEST"), "the self-test's plan has the checksum the class keeps")
	Do $$$AssertTrue(figures.pythonVersion '= "", "the engine ran on the Python embedded in IRIS: "_figures.pythonVersion)
}

/// The board's first line: of the orders due on the Friday or overdue, how many are ready to pack and how many are
/// short, and every such order is in one of the four states.
Method TestOrdersDueNow()
{
	If '..FirstStart() Quit
	If '..Get("/board", .board) Quit
	Set due = board.summary.dueNow
	Do $$$AssertEquals(due.ready.orders_" ready, "_due.short.orders_" short", ..Figure(1)_" ready, "_..Figure(2)_" short", "the orders due now")
	Do $$$AssertEquals(due.ready.orders + due.short.orders + due."no_lasting_stock".orders + due.released.orders, due.orders, "every order due now is ready, short, without lasting stock or released")
}

/// The two deliveries of candy canes the shortage weighs, each received alone: the one the rules recommend asking
/// the dock about makes orders ready and costs none; the late one makes more ready and leaves ready orders short,
/// which the page shows before anything is recorded.
Method TestTwoDeliveries()
{
	If '..FirstStart() Quit
	If '..Shortage(.episode, .recommended, .late) Quit
	Do $$$AssertEquals(recommended.effect.ordersGained_" made ready, "_recommended.effect.ordersLost_" left short", ..Figure(3)_" made ready, "_..Figure(4)_" left short", "the recommended delivery")
	Do $$$AssertEquals(late.effect.ordersGained_" made ready, "_late.effect.ordersLost_" left short", ..Figure(5)_" made ready, "_..Figure(6)_" left short", "the late delivery")
	Do $$$AssertEquals(late.effect.netOrders, late.effect.ordersGained - late.effect.ordersLost, "its net is the orders made ready less the ready orders left short")
}

/// How many packs of the late delivery are enough: no ready order is lost up to the pack before the first loss, and
/// one or more at the first loss.
Method TestFirstPackThatCostsAReadyOrder()
{
	If '..FirstStart() Quit
	If '..Shortage(.episode, .recommended, .late) Quit
	If '..Get("/shortages/"_episode_"/packs?shipmentId="_late.shipmentId, .answer) Quit
	Set packs = answer.packs, first = ..Figure(7)
	Do $$$AssertEquals(packs.firstLoss, first, "the first pack that costs a ready order")
	Do $$$AssertEquals(..LostAt(packs, first - 1), 0, "at "_(first - 1)_" packs no ready order becomes short")
	Do $$$AssertTrue(..LostAt(packs, first) > 0, "at "_first_" packs a ready order becomes short")
	Do $$$AssertEquals(..LostAt(packs, packs.fullQuantity), late.effect.ordersLost, "at the full "_packs.fullQuantity_" packs, the late delivery's own figure")
}

/// The next lot of gingerbread cookies under both readings of the shelf life's last day: the answer gives the lot
/// under the reading in force and names the other reading's lot beside it.
Method TestNextLotUnderBothReadings()
{
	If '..FirstStart() Quit
	Set inForce = ..Reading()
	If '..Get("/lots/next?part="_..#GINGERBREAD_"&quantity=1", .next) Quit
	Do $$$AssertEquals(next.shelfLifeLastDay, inForce, "the answer names the reading the instance started with")
	If '$$$AssertTrue($IsObject(next.lot) && $IsObject(next.otherReading) && $IsObject(next.otherReading.lot), "a lot under each reading") Quit
	Set mine = $Extract(next.lot.lotId, 1, 8), theirs = $Extract(next.otherReading.lot.lotId, 1, 8)
	Do $$$AssertEquals($Select(inForce = "counts": theirs, 1: mine), ..#LOTTOOSOON, "when the last day is too soon, the lot that expires on 4 January 2027")
	Do $$$AssertEquals($Select(inForce = "counts": mine, 1: theirs), ..#LOTCOUNTS, "when the last day counts, the lot that expires on 1 January 2027")
}

/// The reading of the shelf life's last day the instance started with: <code>too_soon</code> or <code>counts</code>.
ClassMethod Reading() As %String
{
	Quit ##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY")
}

/// The Friday's figure at place <var>n</var> of the list for the reading in force.
ClassMethod Figure(n As %Integer) As %Integer
{
	Quit $Piece($Select(..Reading() = "counts": ..#COUNTS, 1: ..#TOOSOON), ",", n)
}

/// Whether the base workspace is as a start leaves it: its revision is 0 and it holds no receipt. When it is not, the
/// test is skipped with a line that says how to bring the Friday back.
Method FirstStart() As %Boolean
{
	Set revision = ..Value("SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", ..#WS)
	If (revision '= 0) || (..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ?", ..#WS) '= 0) {
		Do $$$AssertSkipped("the base workspace has changed since the start (revision "_revision_"): press Reset this workspace on the page, then run the tests again")
		Quit 0
	}
	Quit 1
}

/// The candy canes' shortage of the base workspace: its episode, and the two options that name a delivery, the one
/// the rules pick and the late one, each with its effect worked out. The product analyses the shortage within about
/// a minute of the install's end, so this waits for it, two minutes at most.
Method Shortage(Output episode As %String, Output recommended As %DynamicObject, Output late As %DynamicObject) As %Boolean
{
	Set episode = "", recommended = "", late = "", until = $ZHorolog + 120
	For {
		If '..Get("/shortages", .list) Quit
		Set iter = list.items.%GetIterator()
		While iter.%GetNext(, .item) { If item.partId = ..#CANES Set episode = item.episodeId }
		If episode '= "" {
			If '..Get("/shortages/"_episode, .answer) Quit
			Set recommended = "", late = ""
			Set options = answer.shortage.decisionIssue.options.%GetIterator()
			While options.%GetNext(, .option) {
				If (option.shipmentId = "") || '$IsObject(option.effect) || 'option.effect.computed Continue
				If option.optionId = answer.evidence.rulesPick { Set recommended = option } Else { Set late = option }
			}
			If $IsObject(recommended) && $IsObject(late) Quit
		}
		If $ZHorolog > until Quit
		Hang 5
	}
	Quit $$$AssertTrue($IsObject(recommended) && $IsObject(late), "the candy canes' shortage names the recommended delivery and the late one, each with its effect")
}

/// The ready orders lost at <var>quantity</var> packs: the figure of the step of <var>packs</var> that holds it.
ClassMethod LostAt(packs As %DynamicObject, quantity As %Integer) As %Integer
{
	Set lost = "", iter = packs.steps.%GetIterator()
	While iter.%GetNext(, .step) { If (step.from <= quantity) && (quantity <= step.to) Set lost = step.ordersLost }
	Quit lost
}

/// A GET of <var>path</var> under the API's address on the instance's web server, which must answer 200 with JSON;
/// the first read of a delivery's packs can take tens of seconds, so it waits up to three minutes. The request is made
/// by <method>Request</method>, so an https address is reached over TLS with the server's name checked; where the
/// install's client configuration cannot verify a server, the test fails with the reason instead of sending anything.
Method Get(path As %String, Output answer As %DynamicObject) As %Boolean
{
	Set answer = "", base = ..Base()
	Set request = ..Request(base, .root, .why)
	If '$$$AssertTrue($IsObject(request), "a request can be made to "_base_$Select(why'="": ": "_why, 1: "")) Quit 0
	Set request.Timeout = 180
	Set sc = request.Get(root_path)
	If '$$$AssertStatusOK(sc, "GET "_path_" is answered at "_base) Quit 0
	If '$$$AssertEquals(request.HttpResponse.StatusCode, 200, "GET "_path_" answers 200") Quit 0
	Set answer = {}.%FromJSON(request.HttpResponse.Data)
	Quit 1
}

/// A request to the server of the address <var>base</var> (such as http://localhost:52773/contrast/api/v1), with
/// <var>path</var> set to the address's path (/contrast/api/v1). The port is the address's own, else 443 for https and
/// 80 for http. For https the request is a secure one through <method>Contrast.Product.Issues.Secure</method>, the
/// product clients' own way to TLS, which checks the server's name against its certificate; where the install's client
/// configuration cannot verify a server, the answer is "" and <var>why</var> says what is missing.
ClassMethod Request(base As %String, Output path As %String, Output why As %String) As %Net.HttpRequest
{
	Set why = "", scheme = $ZConvert($Piece(base, ":", 1), "L"), host = $Piece(base, "/", 3)
	Set path = "/"_$Piece(base, "/", 4, *)
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece(host, ":", 1)
	Set request.Port = $Select($Piece(host, ":", 2) '= "": $Piece(host, ":", 2), scheme = "https": 443, 1: 80)
	If scheme = "https", '##class(Contrast.Product.Issues).Secure(request, .why) Quit ""
	Quit request
}

/// The address of Contrast's API as this instance reaches its own web server: the address it calls the product's
/// API at, with Contrast's path in place of the product's.
ClassMethod Base() As %String
{
	Quit $Piece(##class(Contrast.Setup).Setting("CONTRAST_PRODUCT_API_BASE"), "/api/SC", 1)_"/contrast/api/v1"
}

/// The first column of the first row of <var>sql</var>, or "".
ClassMethod Value(sql As %String, args...) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

}
