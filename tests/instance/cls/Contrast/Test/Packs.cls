/// Instance tests of <code>GET /shortages/{episodeId}/packs</code>, through the gateway as the page calls it: how many
/// packs of a shipment of candy canes are enough, on the base workspace as a first start leaves it.
/// <p>Every test needs the base workspace with nothing received (revision 0) and is skipped otherwise. None changes the
/// workspace for good: the route records nothing, and <method>TestPlanMovedWhileWorkedOut</method> puts back the context
/// it moves through the test hook. The first call for a shipment runs the plan once per quantity, so a test may
/// wait for it; the sweep is then kept under the plan, and <method>TestKeptUnderThePlan</method> removes what it
/// kept so that it starts from nothing.</p>
Class Contrast.Test.Packs Extends %UnitTest.TestCase
{

/// The workspace the scenario friday names.
Parameter WS = "base";

/// The late shipment: 440 packs of candy canes, with 370 of PART002 and 60 of PART015.
Parameter LATE = "d9882c88-e199-4d8b-a7c6-42243814230c";

/// The 117 packs of candy canes expected on the Friday.
Parameter TODAY = "a91f55ee-528e-43a5-9dfc-97b445ea05e6";

/// Lakeview Supermarket's order, queue 93, due today: the order marked on the board.
Parameter MARKED = "ee05a91c-f442-4a86-847b-0d0cd7c277d9";

/// The figures of a quantity, in the answer's order.
Parameter FIGURES = "ordersGained,gainedDueNow,basketsGained,ordersLost,basketsLost,netOrders,netBaskets";

/// Each new plan has the packs of its open shortages' shipments worked out ahead by a job of the instance's own, started
/// by the plan's publication: the job of the current plan ends with every shipment worked out once (or found kept), and
/// asking again for the same plan starts nothing. Then, with the late shipment's and today's sweeps taken away and the
/// job started again for the plan, a read of the late shipment made while the job works it out waits for the job and
/// answers its figures: the read's own timing says it waited and found the sweep kept, the job worked out both, and both
/// are kept, today's though nobody read it.
Method TestAheadOfTheFirstRead()
{
	If '..FirstStart() Quit
	Set planId = ..Ws("currentPlanId"), generation = ..Ws("generation")
	Set mark = $Name(^IRIS.Temp.ContrastPacksAhead($Namespace, ..#WS, generation, planId))
	Set packsNode = ##class(Contrast.Engine).%GetParameter("PACKSNODE")
	If '$$$AssertTrue(..Ended(mark, 900), "the job of the current plan "_planId_" ended within fifteen minutes") Quit
	Set done = @mark@("done")
	Do $$$AssertEquals($List(done, 5), "", "it ran to its end: "_$List(done, 5))
	Do $$$AssertTrue($List(done, 1) >= 2, "it went through the shipments of the open shortages: "_$List(done, 1))
	Do $$$AssertEquals($List(done, 2) + $List(done, 3), $List(done, 1), "each one worked out or found kept: "_$ListToString(done))
	Do $$$AssertEquals(@mark@("asked"), 1, "one job was asked for the plan, by its publication")

	// Never twice for one plan: asked again, nothing starts and what it did stays as it was.
	Do ##class(Contrast.Engine).PacksAhead(..#WS, generation, planId)
	Hang 1
	Do $$$AssertEquals(@mark@("asked")_" "_$Data(@mark@("job"))_" "_$ListToString(@mark@("done")), "2 0 "_$ListToString(done), "asked again for the same plan, no job starts")

	// A read while the job works the late shipment out waits for it.
	Kill ^Contrast.Effect(..#WS, generation, planId, packsNode, ..#LATE, "PART001"), ^Contrast.Effect(..#WS, generation, planId, packsNode, ..#TODAY, "PART001")
	Kill @mark
	Do ##class(Contrast.Engine).PacksAhead(..#WS, generation, planId)
	Set t0 = $ZHorolog
	While ($Get(@mark@("shipment")) '= (..#LATE_" PART001")) && ('$Data(@mark@("done"))) && (($ZHorolog - t0) < 120) { Hang 0.05 }
	If '$$$AssertEquals($Get(@mark@("shipment")), ..#LATE_" PART001", "the job reached the late shipment") Quit
	Hang 0.3
	Set answer = ..Read(..#LATE, "&orderId="_..#MARKED, .headers)
	If $IsObject(answer) {
		Set last = answer.packs.steps.%Get(answer.packs.steps.%Size() - 1)
		Do $$$AssertEquals(..Figures(last), ..Figures(..WhatItFrees(..#LATE)), "the read answers the full shipment's figures, as the shortage gives them")
		Set timing = $Get(headers("SERVER-TIMING"))
		Do $$$AssertEquals(..Timed(timing, "sweep"), 0, "the read found the late shipment's sweep kept instead of working it out beside the job: "_timing)
		Do $$$AssertTrue(..Timed(timing, "wait") > 0, "the read waited for the job's sweep: "_timing)
	}
	If '$$$AssertTrue(..Ended(mark, 900), "the job ended") Quit
	Set done = @mark@("done")
	Do $$$AssertEquals($List(done, 2)_" "_$List(done, 5), "2 ", "the job worked out both sweeps taken away, so the read waited for it instead of working the late one out: "_$ListToString(done))
	Do $$$AssertTrue($Data(^Contrast.Effect(..#WS, generation, planId, packsNode, ..#LATE, "PART001")) # 2, "the late shipment's sweep is kept under the plan")
	Do $$$AssertTrue($Data(^Contrast.Effect(..#WS, generation, planId, packsNode, ..#TODAY, "PART001")) # 2, "today's shipment's sweep is kept under the plan, though nobody read it")
}

/// Waits up to <var>seconds</var> for the instance's own job that works out the packs of the current plan of workspace
/// <var>ws</var> to end, when one was asked for; answers whether none is left running. A test that compares the effect
/// cache before and after something calls it first, since the job adds the plan's packs beside the effects.
ClassMethod AheadEnded(ws As %String = {..#WS}, seconds As %Integer = 900) As %Boolean
{
	Set row = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation, currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", ws)
	If 'row.%Next() Quit 1
	Set mark = $Name(^IRIS.Temp.ContrastPacksAhead($Namespace, ws, row.%GetData(1), row.%GetData(2)))
	If '$Data(@mark@("asked")) Quit 1
	Quit ..Ended(mark, seconds)
}

/// Waits up to <var>seconds</var> for the job whose mark is <var>mark</var> to have ended (its <code>done</code>
/// written); answers whether it has.
ClassMethod Ended(mark As %String, seconds As %Integer) As %Boolean
{
	Set t0 = $ZHorolog
	While '$Data(@mark@("done")) && (($ZHorolog - t0) < seconds) { Hang 0.5 }
	Quit ''$Data(@mark@("done"))
}

/// The answer for the late shipment, the marked order and 120 packs equals the description's example of the route,
/// but the context and what the example leaves out: its steps are the answer's first three and its last, and each list
/// of orders keeps its first three, with the rest counted in more; every other member is the answer's own.
Method TestExampleOnFriday()
{
	If '..FirstStart() Quit
	Set status = ..Http(..Path(..#LATE, "&orderId="_..#MARKED_"&quantity=120"), , .headers, .text)
	If '$$$AssertEquals(status, 200, "the route answers 200: "_$Extract(text, 1, 300)) Quit
	Set answer = {}.%FromJSON(text)
	Set example = ..Example()
	If '$$$AssertTrue($IsObject(example), "the description's example of the route is readable") Quit
	Set steps = answer.packs.steps, cut = []
	For i = 0, 1, 2, steps.%Size() - 1 { Do cut.%Push(steps.%Get(i)) }
	Do answer.packs.%Set("steps", cut)
	Do ..Cut(answer.at.gained)
	Set iter = answer.at.lost.orders.%GetIterator()
	While iter.%GetNext(, .lost) {
		Set shorts = lost.shortOf.%GetIterator()
		While shorts.%GetNext(, .short) { Do ..Cut(short.takenBy) }
	}
	For key = "packs", "order", "at" {
		Do $$$AssertEquals(..Canonical(answer.%Get(key).%ToJSON()), ..Canonical(example.%Get(key).%ToJSON()), "the answer's "_key_" equals the description's example")
	}
	Do $$$AssertEquals(answer.context.workspaceId_" "_answer.context.planId, ..#WS_" "_..Ws("currentPlanId"), "the context is the base workspace's, on its current plan")
	Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "private, no-cache", "workspace data: private, no-cache")
	Set tag = $Get(headers("ETAG"))
	Do $$$AssertTrue($Match(tag, """pl-[0-9]+-[0-9]+\.[0-9]+\.[0-9a-f]{16}"""), "the tag names the plan, the revision and the body's digest: "_tag)
	Set status = ..Http(..Path(..#LATE, "&orderId="_..#MARKED_"&quantity=120"), tag, .headers, .text)
	Do $$$AssertEquals(status_" "_$Length(text), "304 0", "the tag sent back answers 304 with no body")
}

/// The late shipment: its full 440 packs give the figures the shortage's own answer gives the shipment and the
/// reference holds for it (104 more ready, 9 short, net 95 when the last day is too soon; 113, 10 and 103 when it
/// counts); no ready order is lost up to 119 packs, one at 120, and one or more at every quantity
/// from 124; the marked order is made ready by its fewest packs, and the answer is worked out at that quantity when
/// none is asked.
Method TestLateShipment()
{
	If '..FirstStart() Quit
	Set answer = ..Read(..#LATE, "&orderId="_..#MARKED)
	If '$IsObject(answer) Quit
	Set packs = answer.packs
	Do $$$AssertEquals(packs.shipmentId_" "_packs.partId_" "_packs.fullQuantity_" "_packs.basis, ..#LATE_" PART001 440 verified_receipt_with_expiry", "the late shipment's 440 packs of candy canes")
	Do $$$AssertEquals(packs.otherLines.%Size()_" "_packs.otherLines.%Get(0).partId_" "_packs.otherLines.%Get(0).quantity_" "_packs.otherLines.%Get(1).partId_" "_packs.otherLines.%Get(1).quantity, "2 PART002 370 PART015 60", "its other lines, received in full")
	Set last = packs.steps.%Get(packs.steps.%Size() - 1)
	Do $$$AssertEquals(packs.steps.%Get(0).from_" "_last.to, "0 440", "the steps run from 0 to 440")
	Set ref = ..ReferenceEffect(..#LATE)
	If $$$AssertTrue($IsObject(ref), "the reference holds the late shipment's effect") {
		Do $$$AssertEquals(..Figures(last), ref.ordersGained_","_(ref.gainedByDueGroup.overdue + ref.gainedByDueGroup.today)_","_ref.basketsGained_","_ref.ordersLost_","_ref.basketsLost_","_ref.netOrders_","_ref.netBaskets, "the full quantity: the reference's more ready, due now, short and net")
		Do $$$AssertTrue((last.ordersLost > 0) && (last.gainedDueNow = 3), "some ready orders become short, and 3 of those made ready are due now")
	}
	Do $$$AssertEquals(..Figures(last), ..Figures(..WhatItFrees(..#LATE)), "the full quantity's figures are the shortage's own for the shipment")
	Do $$$AssertEquals(..Figures(packs.steps.%Get(0)), "0,0,0,0,0,0,0", "no packs change nothing")
	Do $$$AssertEquals(packs.firstLoss_" "_packs.lossAtEveryQuantityFrom, "120 124", "the first loss at 120 packs, a loss at every quantity from 124")
	Do $$$AssertEquals(..LostAt(packs, 119)_" "_..LostAt(packs, 120)_" "_..LostAt(packs, 122)_" "_..LostAt(packs, 124), "0 1 0 1", "none lost at 119, one at 120, none at 122, one at 124")
	Set order = answer.order
	Do $$$AssertEquals(order.orderId_" "_order.position_" "_order.customerName, ..#MARKED_" 93 Lakeview Supermarket", "the marked order, queue 93")
	Do $$$AssertTrue((order.fewest >= 1) && (order.fewest <= order.readyFrom) && (order.readyFrom <= 440), "its fewest packs and the quantity from which it stays ready: "_order.fewest_", "_order.readyFrom)
	Do $$$AssertEquals(answer.at.quantity, order.fewest, "with no quantity asked, the answer is worked out at the order's fewest")
	Do $$$AssertTrue(..Lists(answer.at.gained, ..#MARKED), "at that quantity the order is among those made ready")
	Do $$$AssertEquals(..Figures(answer.at), ..Figures(..StepAt(packs, order.fewest)), "the quantity's figures are its step's")
	Set e = packs.eachAlone
	Do $$$AssertTrue((e.shipments >= 2) && (e.ordersGained >= last.ordersGained) && (e.ordersGained < e.ordersGainedSum), "the orders the shipments free alone, each counted once, fewer than their sum: "_e.%ToJSON())
}

/// The 117 packs expected today: 56 more ready and none short at the full quantity, and no ready order lost at any
/// quantity.
Method TestTodaysShipment()
{
	If '..FirstStart() Quit
	Set answer = ..Read(..#TODAY, "")
	If '$IsObject(answer) Quit
	Set packs = answer.packs
	Set last = packs.steps.%Get(packs.steps.%Size() - 1)
	Do $$$AssertEquals(packs.fullQuantity_" "_packs.otherLines.%Size()_" "_last.to, "117 0 117", "117 packs, no other line")
	Do $$$AssertEquals(..Figures(last), "56,3,121,0,0,56,121", "the full quantity: 56 more ready, 3 due now, none short")
	Do $$$AssertEquals(..Figures(last), ..Figures(..WhatItFrees(..#TODAY)), "the full quantity's figures are the shortage's own for the shipment")
	Do $$$AssertEquals(packs.%GetTypeOf("firstLoss")_" "_packs.%GetTypeOf("lossAtEveryQuantityFrom"), "null null", "no quantity costs a ready order")
	Set got = answer.%GetTypeOf("order")_" "_answer.at.quantity
	Do $$$AssertEquals(got, "null 117", "no order asked: the answer is worked out at the full quantity (got "_got_")")
}

/// At 120 packs of the late shipment, the first quantity that costs a ready order, one order becomes short: of
/// gingerbread cookies when the last day is too soon, of dark chocolate Santas when it counts (at the full 440 every
/// order lost is short of gingerbread); it names the orders the receipt makes ready earlier in the queue that take that
/// ingredient, nearest first, and the lists are cut at 50 with the rest counted.
Method TestOneQuantityNamesWhoTakesTheIngredient()
{
	If '..FirstStart() Quit
	Set answer = ..Read(..#LATE, "&quantity=120")
	If '$IsObject(answer) Quit
	Set at = answer.at
	Do $$$AssertEquals(at.quantity_" "_at.ordersLost_" "_at.lost.total_" "_at.lost.orders.%Size(), "120 1 1 1", "one order lost at 120 packs")
	Set lost = at.lost.orders.%Get(0)
	Set short = lost.shortOf.%Get(0)
	Set got = lost.shortOf.%Size()_" "_short.partId_" "_short.partName
	// The order the 120th pack costs is short of gingerbread cookies when the last day is too soon (the default), of
	// dark chocolate Santas when it counts.
	Set counts = ##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY") = "counts"
	Set part = $Select(counts: "PART008", 1: "PART004"), name = $Select(counts: "Dark Chocolate Santas", 1: "Gingerbread Cookies (10 ct)")
	Do $$$AssertEquals(got, "1 "_part_" "_name, "it becomes short of "_name_" (got "_got_")")
	Do $$$AssertEquals(at.lostByPart.%Size()_" "_at.lostByPart.%Get(0).partId_" "_at.lostByPart.%Get(0).orders, "1 "_part_" 1", "the lost orders by ingredient say the same")
	Set taken = short.takenBy, ok = (taken.total >= 1) && (taken.orders.%Size() = $Select(taken.total > 50: 50, 1: taken.total)) && (taken.more = (taken.total - taken.orders.%Size())), previous = lost.position
	Set iter = taken.orders.%GetIterator()
	While iter.%GetNext(, .taker) {
		Set ok = ok && (taker.position < previous) && (taker.customerName '= "") && ..Lists(at.gained, taker.orderId, 1)
		Set previous = taker.position
	}
	Do $$$AssertTrue(ok, "each order named is made ready by the receipt, comes earlier, nearest first, with a name: "_$Extract(taken.%ToJSON(), 1, 400))
	Do $$$AssertEquals(at.gained.total_" "_at.gained.orders.%Size()_" "_at.gained.more, at.ordersGained_" "_$Select(at.ordersGained > 50: 50, 1: at.ordersGained)_" "_$Select(at.ordersGained > 50: at.ordersGained - 50, 1: 0), "the orders made ready, cut at 50 with the rest counted")
	Set none = ..Read(..#LATE, "&quantity=0")
	If $IsObject(none) Do $$$AssertEquals(..Figures(none.at)_" "_none.at.gained.total_" "_none.at.lost.total, "0,0,0,0,0,0,0 0 0", "no packs: nothing made ready or short")
}

/// Each order the packs make short says, for the ingredient it lacks, what it needs of it, what is left of it at its turn
/// and what it misses: at 120 packs, under the reading in force, the one order made short misses at least one unit, and
/// what it misses is what it needs less what is left at its turn.
Method TestEachOrderMadeShortSaysWhatItMisses()
{
	If '..FirstStart() Quit
	Set answer = ..Read(..#LATE, "&quantity=120")
	If '$IsObject(answer) Quit
	Set orders = answer.at.lost.orders
	If '$$$AssertEquals(orders.%Size(), 1, "one order made short at 120 packs") Quit
	If '$$$AssertEquals(orders.%Get(0).shortOf.%Size(), 1, "short of one ingredient") Quit
	Set short = orders.%Get(0).shortOf.%Get(0), whole = 1
	For key = "needed", "availableAtTurn", "shortfall" {
		Set whole = whole && (short.%GetTypeOf(key) = "number") && (short.%Get(key) = (short.%Get(key) \ 1)) && (short.%Get(key) >= 0)
	}
	Do $$$AssertTrue(whole, "what it needs, what is left at its turn and what it misses are whole numbers: "_short.%ToJSON())
	Do $$$AssertTrue(short.shortfall >= 1, "it misses at least one unit: "_short.shortfall)
	Do $$$AssertEquals(short.shortfall, short.needed - short.availableAtTurn, "what it misses is what it needs less what is left at its turn")
}

/// The sweep is kept under the plan: the first call stores it under the plan's node of the effect cache, beside the
/// shipments' effects and never read as one, and a second call answers the same figures from it.
Method TestKeptUnderThePlan()
{
	If '..FirstStart() Quit
	If '$$$AssertTrue(..AheadEnded(), "the instance's own work on the plan ended first") Quit
	Set planId = ..Ws("currentPlanId"), generation = ..Ws("generation")
	Set node = $Name(^Contrast.Effect(..#WS, generation, planId, ##class(Contrast.Engine).%GetParameter("PACKSNODE"), ..#TODAY, "PART001"))
	Kill @node
	Set first = ..Read(..#TODAY, "&quantity=10", .headers)
	If '$IsObject(first) Quit
	Set timing = $Get(headers("SERVER-TIMING"))
	Do $$$AssertTrue(..Timed(timing, "sweep") > 0, "the first call worked the sweep out, and its timing says so: "_timing)
	Do $$$AssertTrue($Data(@node) # 2, "the sweep is kept under the plan")
	Do $$$AssertEquals($Extract(##class(Contrast.Engine).%GetParameter("PACKSNODE")), " ", "under a subscript no shipment id can take")
	Set second = ..Read(..#TODAY, "&quantity=10", .headers)
	Set timing = $Get(headers("SERVER-TIMING"))
	Do $$$AssertEquals(..Timed(timing, "sweep"), 0, "the second call found the sweep kept, and its timing says so: "_timing)
	If $IsObject(second) Do $$$AssertEquals(..Canonical(second.packs.%ToJSON())_" "_..Canonical(second.at.%ToJSON()), ..Canonical(first.packs.%ToJSON())_" "_..Canonical(first.at.%ToJSON()), "a second call answers the same from what was kept")
	Set ids = [(..#TODAY)]
	Set cached = ##class(Contrast.Engine).CachedEffects(..#WS, generation, planId, ids)
	Do $$$AssertTrue((cached.%Size() = 0) || (cached.%Get(0).shipmentId = ..#TODAY), "the shipment's own effect is read as before")
	Kill @node
}

/// The refusals: no shipment, a malformed or unknown parameter, a quantity that is not a whole number or above the
/// shipment's units, a shipment the data does not hold, one that carries no candy canes, an episode that is not there.
Method TestRefusals()
{
	If '..FirstStart() Quit
	Set episode = ..Episode()
	Do ..Refused("/shortages/"_episode_"/packs", 400, "shipmentId missing")
	Do ..Refused("/shortages/"_episode_"/packs?shipmentId=", 400, "shipmentId malformed")
	Do ..Refused(..Path(..#TODAY, "&quantity=abc"), 400, "quantity malformed")
	Do ..Refused(..Path(..#TODAY, "&quantity=-1"), 400, "quantity malformed")
	Do ..Refused(..Path(..#TODAY, "&quantity=118"), 400, "quantity out_of_range")
	Do ..Refused(..Path(..#TODAY, "&other=1"), 400, "other unknown")
	Do ..Refused(..Path("00000000-0000-4000-8000-000000000000", ""), 404, "")
	Set other = ..Value("SELECT TOP 1 s.uid FROM SC_Data.SupplyShipment s WHERE s.status = 'Shipped' AND NOT EXISTS (SELECT 1 FROM SC_Data.SupplyShipmentLine l WHERE l.supplyShipmentId = s.uid AND l.productId = 'PART001') AND EXISTS (SELECT 1 FROM SC_Data.SupplyShipmentLine l WHERE l.supplyShipmentId = s.uid) ORDER BY s.uid")
	If $$$AssertNotEquals(other, "", "the data holds a shipment on its way with no candy canes") Do ..Refused(..Path(other, ""), 400, "shipmentId out_of_range")
	Do ..Refused("/shortages/se-9-PART001-9/packs?shipmentId="_..#TODAY, 404, "")
}

/// A plan that moves while the packs are worked out is not an error: with <code>CONTRAST_TEST_MODE</code> 1 the test
/// hook moves the base workspace's context while the answer is worked out. Moved once, the route works the answer out
/// again and answers 200 with the context that holds; moved every time it works it out, <code>409 plan_changed</code>
/// with the current plan. The workspace row is put back at the end.
Method TestPlanMovedWhileWorkedOut()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" {
		Do $$$AssertSkipped("the test needs CONTRAST_TEST_MODE=1: it moves the context through the test hook")
		Quit
	}
	If '..FirstStart() Quit
	If '$$$AssertTrue(..AheadEnded(), "the instance's own work on the plan ended first") Quit
	Set before = ##class(Contrast.Workspace).Context(..#WS)
	Set tries = ##class(Contrast.API.Shortages).%GetParameter("PACKSTRIES")
	Try {
		Set ^Contrast.TestFailAt("context_moves", "packs") = 1
		Set once = ..Read(..#TODAY, "&quantity=10", .headers)
		If $IsObject(once) {
			Do $$$AssertEquals(once.context.revision, before.revision + 1, "moved once: worked out again, on the context that holds")
			Do $$$AssertTrue(##class(Contrast.Evidence).Unchanged(..#WS, once.context), "its context is the one that holds now")
			Do $$$AssertEquals(once.at.quantity, 10, "the answer is the one asked for")
		}
		Do $$$AssertNotTrue($Data(^Contrast.TestFailAt("context_moves", "packs")), "the move was made and its node removed")
		Do $$$AssertTrue(tries >= 2, "the route works the answer out again at least once: "_tries)
		Set ^Contrast.TestFailAt("context_moves", "packs") = tries
		Set status = ..Http(..Path(..#TODAY, "&quantity=10"), , .headers, .text)
		Set body = {}.%FromJSON($Select(text = "": "{}", 1: text))
		Do $$$AssertEquals(status_" "_body.code_" "_body.details.currentPlanId, "409 plan_changed "_before.planId, "moved every time: plan_changed with the current plan's id")
	} Catch ex {
		Do $$$AssertFailure("TestPlanMovedWhileWorkedOut raised "_ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("context_moves")
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET revision = ?, generation = ? WHERE id = ?", before.revision, before.generation, ..#WS)
	Do $$$AssertTrue(##class(Contrast.Evidence).Unchanged(..#WS, before), "the workspace's context is put back")
}

/// One workspace never has two sweeps of the route at once. With the late shipment's and today's sweeps taken away, a
/// read of the late shipment is started in a process of its own; while it works that sweep out, a read of today's
/// shipment waits for it instead of answering busy, then works today's out and answers 200: its
/// <code>Server-Timing</code> wait is above 0, and its sweep starts only after the first read's sweep has ended (half a
/// second allowed for the time a request takes to reach the instance). The first read answers 200 too.
Method TestOneSweepAtATime()
{
	If '..FirstStart() Quit
	If '$$$AssertTrue(..AheadEnded(), "the instance's own work on the plan ended first") Quit
	Set planId = ..Ws("currentPlanId"), generation = ..Ws("generation")
	Set packsNode = ##class(Contrast.Engine).%GetParameter("PACKSNODE")
	Set late = $Name(^Contrast.Effect(..#WS, generation, planId, packsNode, ..#LATE, "PART001"))
	Set today = $Name(^Contrast.Effect(..#WS, generation, planId, packsNode, ..#TODAY, "PART001"))
	Kill @late, @today
	Set result = $Name(^IRIS.Temp.ContrastPacksTest($Job))
	Kill @result
	Set path = ..Path(..#LATE, "&quantity=120")
	Job ##class(Contrast.Test.Packs).ReadInJob(path, result)::10
	If '$$$AssertTrue($Test, "the first read was started in a process of its own") Quit
	// The first read holds the workspace's place for a sweep while it works the late shipment out.
	Set lock = "^Contrast.PacksSweep("""_..#WS_""","_generation_")"
	Set t0 = $ZHorolog
	While '$Data(^$LOCK(lock)) && '$Data(@result@("status")) && (($ZHorolog - t0) < 120) { Hang 0.05 }
	If $$$AssertTrue($Data(^$LOCK(lock)) && '$Data(@result@("status")), "the first read is working the late shipment out") {
		Set started = $ZHorolog
		Set status = ..Http(..Path(..#TODAY, "&quantity=10"), , .headers, .text)
		Set timing = $Get(headers("SERVER-TIMING"))
		Do $$$AssertEquals(status, 200, "a second read for the workspace meanwhile waits for the first and answers: "_$Extract(text, 1, 200))
		Do $$$AssertTrue(..Timed(timing, "wait") > 0, "having waited for the first read's sweep: "_timing)
		Do $$$AssertTrue(..Timed(timing, "sweep") > 0, "and worked today's shipment out itself: "_timing)
		Do $$$AssertTrue($Data(@today) # 2, "which is kept then")
		Set t0 = $ZHorolog
		While '$Data(@result@("status")) && (($ZHorolog - t0) < 180) { Hang 0.5 }
		Set first = $Get(@result@("timing"))
		Set firstEnded = $Get(@result@("started")) + ((..Timed(first, "wait") + ..Timed(first, "sweep")) / 1000)
		Set secondStarted = started + (..Timed(timing, "wait") / 1000)
		Do $$$AssertTrue(secondStarted + 0.5 >= firstEnded, "the two sweeps did not overlap: the second started at "_secondStarted_", the first ended at "_firstEnded)
	}
	Set t0 = $ZHorolog
	While '$Data(@result@("status")) && (($ZHorolog - t0) < 180) { Hang 0.5 }
	Do $$$AssertEquals($Get(@result@("status")), 200, "the first read answers: "_$Extract($Get(@result@("text")), 1, 200))
	Do $$$AssertTrue(..Timed($Get(@result@("timing")), "sweep") > 0, "having worked the late shipment out: "_$Get(@result@("timing")))
	Kill @result
}

/// The route's answer for <var>path</var>, read in a process of its own: when it was sent (<code>$ZHorolog</code>), its
/// status, body and <code>Server-Timing</code> header under <var>result</var>.
ClassMethod ReadInJob(path As %String, result As %String)
{
	Set @result@("started") = $ZHorolog
	Set status = ..Http(path, , .headers, .text)
	Set @result@("timing") = $Get(headers("SERVER-TIMING")), @result@("text") = $Extract(text, 1, 2000)
	Set @result@("status") = status
}

/// Cuts the order list <var>list</var> to its first three orders, as the description's example gives it, the rest
/// counted in <code>more</code>.
ClassMethod Cut(list As %DynamicObject)
{
	Set orders = []
	For i = 0:1:2 { Quit:i>=list.orders.%Size()  Do orders.%Push(list.orders.%Get(i)) }
	Do list.%Set("orders", orders), list.%Set("more", list.total - orders.%Size(), "number")
}

/// The route's answer for <var>shipmentId</var> with <var>query</var> added, parsed; "" after a failed assertion.
/// <var>headers</var> holds the answer's headers, by name in capitals.
Method Read(shipmentId As %String, query As %String, Output headers) As %DynamicObject
{
	Set status = ..Http(..Path(shipmentId, query), , .headers, .text)
	If '$$$AssertEquals(status, 200, "the route answers 200 for "_$Extract(shipmentId, 1, 8)_query_": "_$Extract(text, 1, 300)) Quit ""
	Quit {}.%FromJSON(text)
}

/// Asserts that <var>path</var> answers <var>status</var> with <code>bad_request</code>'s field and reason as
/// <var>detail</var> ("field reason", or the field alone), or <code>not_found</code> for a 404.
Method Refused(path As %String, status As %Integer, detail As %String)
{
	Set got = ..Http(path, , .headers, .text)
	Set body = {}.%FromJSON($Select(text = "": "{}", 1: text))
	If status = 404 {
		Do $$$AssertEquals(got_" "_body.code, "404 not_found", path_": 404 not_found")
		Quit
	}
	Set want = "400 bad_request "_detail
	Set have = got_" "_body.code_" "_body.details.field_$Select($Piece(detail, " ", 2) = "": "", 1: " "_body.details.reason)
	Do $$$AssertEquals(have, want, path_": "_want)
}

/// The route's path for the candy canes' episode and <var>shipmentId</var>, with <var>query</var> added.
ClassMethod Path(shipmentId As %String, query As %String) As %String
{
	Quit "/shortages/"_..Episode()_"/packs?shipmentId="_shipmentId_query
}

/// The candy canes' shortage episode of the base workspace, read from the list of shortages.
ClassMethod Episode() As %String
{
	Set status = ..Http("/shortages", , .headers, .text)
	If status '= 200 Quit ""
	Set iter = {}.%FromJSON(text).items.%GetIterator()
	While iter.%GetNext(, .item) {
		If item.partId = "PART001" Quit
	}
	Quit $Select($IsObject($Get(item)): item.episodeId, 1: "")
}

/// The shortage's own whatItFrees for the shipment, as GET /shortages/{episodeId} gives it.
ClassMethod WhatItFrees(shipmentId As %String) As %DynamicObject
{
	Set status = ..Http("/shortages/"_..Episode(), , .headers, .text)
	If status '= 200 Quit {}
	Set iter = {}.%FromJSON(text).evidence.inbound.%GetIterator()
	While iter.%GetNext(, .shipment) {
		If shipment.shipmentId = shipmentId Quit
	}
	Quit $Select($IsObject($Get(shipment)) && (shipment.shipmentId = shipmentId): shipment.whatItFrees, 1: {})
}

/// The milliseconds a <code>Server-Timing</code> header <var>timing</var> gives for <var>name</var>
/// ("wait;dur=0, sweep;dur=8123, at;dur=41"); "" when it names none.
ClassMethod Timed(timing As %String, name As %String) As %String
{
	For i = 1:1:$Length(timing, ",") {
		Set entry = $ZStrip($Piece(timing, ",", i), "<>W")
		If $Piece(entry, ";") = name Quit
		Set entry = ""
	}
	If $Get(entry) = "" Quit ""
	Quit +$Piece($Piece(entry, "dur=", 2), ";")
}

/// The figures of <var>object</var>, comma separated, in <parameter>FIGURES</parameter>' order.
/// The reference's effect of receiving shipment <var>shipmentId</var> whole (<code>extras.json</code>, effects), or "".
ClassMethod ReferenceEffect(shipmentId As %String) As %DynamicObject
{
	Set extras = ##class(Contrast.Test.Evidence).Reference("extras.json"), found = ""
	If '$IsObject(extras) Quit ""
	Set iter = extras.effects.%GetIterator()
	While iter.%GetNext(, .one) { If one.shipmentId = shipmentId Set found = one }
	Quit found
}

ClassMethod Figures(object As %DynamicObject) As %String
{
	Set out = ""
	For i = 1:1:$Length(..#FIGURES, ",") { Set out = out_$Select(i = 1: "", 1: ",")_object.%Get($Piece(..#FIGURES, ",", i)) }
	Quit out
}

/// The step of <var>packs</var> that holds <var>quantity</var>.
ClassMethod StepAt(packs As %DynamicObject, quantity As %Integer) As %DynamicObject
{
	Set iter = packs.steps.%GetIterator()
	While iter.%GetNext(, .step) {
		If (step.from <= quantity) && (quantity <= step.to) Quit
	}
	Quit step
}

/// The orders lost at <var>quantity</var>.
ClassMethod LostAt(packs As %DynamicObject, quantity As %Integer) As %Integer
{
	Quit ..StepAt(packs, quantity).ordersLost
}

/// Whether the order list <var>list</var> names <var>orderId</var>; with <var>orAll</var>, also when the list is cut and
/// the order may be among those counted only.
ClassMethod Lists(list As %DynamicObject, orderId As %String, orAll As %Boolean = 0) As %Boolean
{
	Set iter = list.orders.%GetIterator()
	While iter.%GetNext(, .order) {
		If order.orderId = orderId Quit
	}
	If $IsObject($Get(order)) && (order.orderId = orderId) Quit 1
	Quit orAll && (list.more > 0)
}

/// Whether the base workspace is as a first start leaves it; the test is skipped otherwise.
Method FirstStart() As %Boolean
{
	If (..Ws("revision") '= 0) || (..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ?", ..#WS) '= 0) {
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
	Quit document.paths.%Get("/shortages/{episodeId}/packs").get.responses.%Get("200").content.%Get("application/json").example
}

/// <var>json</var> with its keys sorted at every level, so two texts of the same value compare equal.
ClassMethod Canonical(json As %String) As %String [ Language = python ]
{
	import json as j
	return j.dumps(j.loads(json), sort_keys=True)
}

/// A GET of <var>path</var> under the API's address, as the page sends it, with <var>tag</var> as If-None-Match when
/// given; returns the status, the headers by upper-case name and the body. The first call for a shipment can take
/// tens of seconds, so it waits up to two minutes.
ClassMethod Http(path As %String, tag As %String = "", Output headers, Output text As %String) As %Integer
{
	Kill headers
	Set text = ""
	Set base = ##class(Contrast.Test.Health).Base()
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece($Piece(base, "/", 3), ":", 1)
	If $Piece($Piece(base, "/", 3), ":", 2) '= "" Set request.Port = $Piece($Piece(base, "/", 3), ":", 2)
	Set request.Timeout = 120, request.FollowRedirect = 0
	Do request.SetHeader("X-Correlation-Id", "c-packs-test-0001")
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
