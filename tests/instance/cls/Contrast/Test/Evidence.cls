/// <p><b>In short.</b> Proves the order and ingredient answers of <code>Contrast.Evidence</code> on the base workspace
/// against the reference and the engine's own bundle. <code>scripts/checks/run.sh</code> runs each test method on the
/// fixture its row of the id table names. It never types a reference figure in, and it changes nothing but the engine's
/// effect cache, except the one test that moves the revision and puts it back.</p>
/// Instance tests of the order and part answers of <code>Contrast.Evidence</code>, the bodies of
/// <code>GET /orders/{orderId}/evidence</code> and <code>GET /parts/{partId}</code>, on the base workspace in F1's state.
/// <p>Every reference figure is read by key from the copied <code>extras.json</code> and <code>board.json</code>, never
/// typed in, and every fact id an answer carries or the page derives is held to the engine's own bundle. None of them
/// changes anything but the engine's effect cache, except <method>TestContextMoves</method>, which needs
/// <code>CONTRAST_TEST_MODE</code> 1, moves the base workspace's revision through the test hook and puts it back.</p>
Class Contrast.Test.Evidence Extends %UnitTest.TestCase
{

/// Where the instance holds the copies of <code>tests/reference/</code>.
Parameter REFERENCE = "/tmp/contrast-reference/";

/// The fields of the answer of <code>GET /orders/{orderId}/evidence</code>, in order.
Parameter ORDERFIELDS = "context,order,lines,parts,picks,blockers,inbound,shortages,rulesInForce,allOrNothing";

/// The fields of the answer of <code>GET /parts/{partId}</code>, in order.
Parameter PARTFIELDS = "context,part,stock,lots,demand,blockedOrders,inbound,episode";

/// The most effects one bundle calculates; the shipments after them in the effect order say they were not calculated.
Parameter EFFECTLIMIT = 12;

/// The fields of one ingredient of the order answer, in order.
Parameter PARTITEMFIELDS = "partId,partName,needed,availableAtTurn,result,blocker,lots,factId,eligibleFreeAtStart,takenByEarlierOrders,runOutPosition";

/// AC-19 on F1: Lakeview Supermarket's order holds every fact AC-19 expects, each with a fact id of the
/// bundle: its row, its two basket lines, its nine ingredients with candy canes short by its needs, the lots at its
/// turn, the ten cane shipments with their effects, the supplier's record, its shortage and the rules.
Method TestLakeviewBundle()
{
	Set extras = ..Reference("extras.json"), board = ..Reference("board.json")
	If '$$$AssertTrue($IsObject(extras), "extras.json is at "_..#REFERENCE) Quit
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#REFERENCE) Quit
	Set demo = extras.demonstrationOrder, orderId = demo.orderId
	If '..Order(orderId, .answer) Quit
	Do $$$AssertEquals(..Keys(answer), ..#ORDERFIELDS, "the answer's fields")
	Do $$$AssertEquals(answer.context.workspaceId_" "_answer.context.planId, "base "_..Plan(), "the base workspace's current plan")
	Do $$$AssertEquals(answer.context.planningDate, board.planningDate, "the reference's planning date")

	// The order: the board's row and the order's own facts, by key.
	Set order = answer.order
	Do $$$AssertEquals(order.orderId, orderId, "order id")
	Do $$$AssertEquals(order.factId, "order:"_orderId, "the order's fact id")
	Do $$$AssertEquals(order.position, demo.position, "queue position")
	Do $$$AssertEquals(order.customerId_" "_order.customerName, demo.customerId_" "_demo.customerName, "the customer and its name")
	Do $$$AssertEquals(order.placedDate, demo.placed, "placed")
	Do $$$AssertEquals(order.requestedShipDate, demo.requested, "requested ship date")
	Do $$$AssertEquals(order.committedShipDate, demo.committed, "committed ship date")
	Do $$$AssertEquals(order.shipDateForPlanning, demo.shipDate, "ship date for planning")
	Do $$$AssertEquals(order.boundary, demo.boundary, "boundary")
	Do $$$AssertEquals(order.expiryBoundary, demo.boundary, "the row's expiryBoundary")
	Do $$$AssertEquals(order.remainingBaskets, demo.remainingBaskets, "baskets left")
	Do $$$AssertEquals(order.dueGroup, demo.dueGroup, "due group")
	Do $$$AssertEquals(order.state, demo.state, "state")
	Do $$$AssertEquals(order.status, demo.status, "the product's status")
	Do $$$AssertEquals(order.value, demo.value, "value, two decimals")
	Do $$$AssertEquals(order.%GetTypeOf("value"), "string", "value is text")
	Do $$$AssertEquals(order.primaryBlocker.partId, demo.primaryBlocker, "the primary blocker")
	Do $$$AssertEquals(order.blockerCount, demo.blockers.%Size(), "blocker count")
	Do $$$AssertEquals(order.%GetTypeOf("releaseId")_" "_order.%GetTypeOf("packingState"), "null null", "not released")
	If ..EpisodeState(demo.primaryBlocker) = "decision_required" {
		Do $$$AssertEquals(order.nextAction, "decide_shortage", "the next action while its shortage waits for a decision")
	} Else {
		Do $$$LogMessage("nextAction not compared: no episode of "_demo.primaryBlocker_" waits for a decision")
	}

	// The basket lines, in line order.
	Do $$$AssertEquals(answer.lines.%Size(), demo.lines.%Size(), "basket lines")
	For i = 0:1:demo.lines.%Size() - 1 {
		Set want = demo.lines.%Get(i), got = answer.lines.%Get(i)
		If '$IsObject(got) Continue
		Do $$$AssertEquals(got.lineNumber_" "_got.basketId_" "_got.basketName, want.lineNumber_" "_want.product_" "_want.productName, "line "_want.lineNumber)
		Do $$$AssertEquals(got.ordered_" "_got.shipped_" "_got.remaining, want.ordered_" "_want.shipped_" "_want.remaining, "line "_want.lineNumber_": ordered, shipped, remaining")
		Do $$$AssertEquals(got.factId, "line:"_got.lineId, "line "_want.lineNumber_": its fact id")
	}

	// The ingredients: what it needs of each, the figures at its turn, the lots behind each.
	Set need = "", iter = demo.need.%GetIterator()
	While iter.%GetNext(.partId) { Set need = need_$ListBuild(partId) }
	Do $$$AssertEquals(answer.parts.%Size(), $ListLength(need), "one item per ingredient it needs")
	Do $$$AssertEquals(answer.parts.%Get(0).partId, demo.primaryBlocker, "the primary blocker comes first")
	Do ..ByPart(answer.parts, .got)
	Set cane = extras.caneRunOut
	Set iter = demo.parts.%GetIterator()
	While iter.%GetNext(.key, .want) {
		Set partId = want.part, part = $Get(got(partId))
		If '$$$AssertTrue($IsObject(part), partId_" is in the answer") Continue
		Do $$$AssertEquals(..Keys(part), ..#PARTITEMFIELDS, partId_": its fields")
		Do $$$AssertEquals(part.factId, "part:"_partId, partId_": its fact id")
		Do $$$AssertEquals(part.partName, ..ProductName(partId), partId_": its name")
		Do $$$AssertEquals(part.needed, demo.need.%Get(partId), partId_": needed")
		Do $$$AssertEquals(part.availableAtTurn, want.availableAtTurn, partId_": available at its turn")
		Do $$$AssertEquals(part.eligibleFreeAtStart, want.eligibleFreeAtStart, partId_": usable and free at the start")
		Do $$$AssertEquals(part.takenByEarlierOrders, want.takenByEarlierOrders, partId_": taken by earlier orders")
		Set blocking = (partId = demo.primaryBlocker)
		Do $$$AssertEquals(part.result, $Select(blocking: "short", 1: "not_attempted"), partId_": result")
		Do $$$AssertEquals(part.%GetTypeOf("blocker"), $Select(blocking: "object", 1: "null"), partId_": blocker")
		If partId = cane.partId {
			Do $$$AssertEquals(part.runOutPosition, cane.runOutPosition, partId_": where it runs out, the plan's stored figure")
		} Else {
			Do $$$AssertEquals(part.%GetTypeOf("runOutPosition"), "null", partId_": no run-out position")
		}
		// Every lot the answer lists has the reference's status at its turn, its quantity and its free units at the start.
		Kill ref
		Set each = want.lots.%GetIterator()
		While each.%GetNext(.k, .lot) { Set ref(lot.lotId) = lot }
		Set each = part.lots.%GetIterator(), shown = 0, candidates = ""
		While each.%GetNext(.k, .lot) {
			Set shown = shown + 1
			If lot.status = "candidate" Set candidates = candidates_$ListBuild(lot.lotId)
			If '$$$AssertTrue($Data(ref(lot.lotId)), partId_": lot "_lot.lotId_" is one of the reference's") Continue
			Do $$$AssertEquals(lot.status, ref(lot.lotId).status, partId_": lot "_lot.lotId_": status")
			Do $$$AssertEquals(lot.quantity_" "_lot.freeQuantity, ref(lot.lotId).quantity_" "_ref(lot.lotId).freeAtStart, partId_": lot "_lot.lotId_": quantity and free units")
			Do $$$AssertEquals(lot.expiry, ..Supplied(ref(lot.lotId).expiry), partId_": lot "_lot.lotId_": expiry")
			Do $$$AssertEquals(lot.%GetTypeOf("pickedQuantity"), "null", partId_": lot "_lot.lotId_": nothing picked")
		}
		If want.%GetTypeOf("firstLotFirstToExpireWouldTake") = "null" {
			Do $$$AssertEquals(candidates, "", partId_": no lot would be taken")
			Do $$$AssertEquals(shown, want.lots.%Size(), partId_": every lot of the reference is listed")
		} Else {
			Do $$$AssertEquals($ListToString(candidates), want.firstLotFirstToExpireWouldTake, partId_": the lot first to expire would take")
		}
	}
	// The candy canes' lots, as AC-19 expects them: every one taken by earlier orders but the empty one.
	Set part = got(demo.primaryBlocker), taken = 0, empty = 0
	Set each = part.lots.%GetIterator()
	While each.%GetNext(.k, .lot) {
		If lot.status = "taken_by_earlier_orders" Set taken = taken + 1
		If lot.status = "empty" Set empty = empty + 1
	}
	Set wantTaken = 0, wantEmpty = 0, each = demo.parts.%Get(0).lots.%GetIterator()
	While each.%GetNext(.k, .lot) {
		If lot.status = "taken_by_earlier_orders" Set wantTaken = wantTaken + 1
		If lot.status = "empty" Set wantEmpty = wantEmpty + 1
	}
	Do $$$AssertEquals(taken_" "_empty, wantTaken_" "_wantEmpty, demo.primaryBlocker_": lots taken by earlier orders, and empty")

	// Its blockers and its picks.
	Do $$$AssertEquals(answer.blockers.%Size(), demo.blockers.%Size(), "blockers")
	Set want = demo.blockers.%Get(0), blocker = answer.blockers.%Get(0)
	If $IsObject(blocker) {
		Do $$$AssertEquals(..Keys(blocker), "partId,partName,needed,availableAtTurn,shortfall,cause", "the blocker's fields")
		Do $$$AssertEquals(blocker.partId_" "_blocker.needed_" "_blocker.availableAtTurn_" "_blocker.shortfall_" "_blocker.cause, want.part_" "_want.needed_" "_want.availableAtTurn_" "_want.shortfall_" "_want.cause, "the blocker: needed, available, shortfall, cause")
		Do $$$AssertEquals(..Json(order.primaryBlocker), ..Json(blocker), "the row's primary blocker is the first blocker")
	}
	Do $$$AssertEquals(answer.picks.%Size(), demo.picks.%Size(), "nothing is picked for a short order")

	// The cane shipments: the reference's order, past the promised date first, then past the expected date, then by
	// expected date; each expected, not stock, with its effect computed and its supplier's record.
	Do ..InboundOrder(demo.inboundForBlockers, .ships)
	Do ..AssertInbound(answer.inbound, .ships, extras, board, "Lakeview")
	Set first = answer.inbound.%Get(0)
	If $IsObject(first) {
		Do $$$AssertTrue(first.pastCommitted && first.pastEta && first.overdue, "the first shipment is past its promised date")
	}

	// Its shortage, linked by the episode's id.
	Do $$$AssertEquals(answer.shortages.%Size(), 1, "one shortage")
	Set shortage = answer.shortages.%Get(0)
	If $IsObject(shortage) {
		Do $$$AssertEquals(shortage.partId, extras.shortageFriday.%Get(0).part, "the shortage is the reference's short part")
		Do $$$AssertEquals(shortage.episodeId_" "_shortage.state, ..EpisodeOf(shortage.partId), "the shortage's episode, as its row holds it")
	}

	// The rules in force and the all-or-nothing flag.
	Set rules = answer.rulesInForce
	Do $$$AssertEquals(rules.planningDate, board.planningDate, "rules: planning date")
	Do $$$AssertEquals(rules.priorityRule_" "_rules.overdueBasis, ..Setting("priorityRule")_" "_..Setting("overdueBasis"), "rules: priority and overdue basis, the workspace's")
	Do $$$AssertEquals(rules.shelfLifeDays, ..Setting("shelfLifeDays"), "rules: shelf life, the workspace's")
	Set lastDay = ##class(Contrast.Stage.Workspace).LastDay(..Setting("shelfLifeLastDay"))
	Do $$$AssertEquals(rules.shelfLifeLastDay, lastDay, "rules: the reading of the shelf life's last day, the workspace's")
	Do $$$AssertEquals(..Joined(rules.factIds), "rule:priorityRule,rule:shelfLifeDays,rule:overdueBasis,rule:planningDate"_$Select(lastDay = "too_soon": ",rule:shelfLifeLastDay", 1: ""), "rules: their fact ids")
	Do $$$AssertEquals(answer.%GetTypeOf("allOrNothing")_" "_answer.allOrNothing, "boolean 1", "all or nothing")

	// Every fact id the answer carries, and every one the page derives by type and key, is a fact of the bundle.
	Do ..AssertFactIds(answer, orderId)
}

/// AC-20's server side on F1: <code>908585fa</code> has no stock that lasts. Its answer names, as its blockers, the
/// ingredients with no lot lasting to its boundary, the reference's, with the boundary its row holds.
Method TestNoLastingStock()
{
	Set board = ..Reference("board.json")
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#REFERENCE) Quit
	Set want = ..BoardOrder(board, "908585fa")
	If '$$$AssertTrue($IsObject(want), "board.json holds the order 908585fa") Quit
	If '..Order(want.id, .answer) Quit
	Set order = answer.order
	Do $$$AssertEquals(order.state, "no_lasting_stock", "its state")
	Do $$$AssertEquals(order.nextAction, "wait_for_lasting_stock", "its next action")
	Do $$$AssertEquals(order.boundary_" "_order.expiryBoundary, want.expiryBoundary_" "_want.expiryBoundary, "the boundary its lots must last to")
	Do $$$AssertEquals(order.position, want.position, "queue position")
	Do $$$AssertEquals(order.committedShipDate_" "_order.remainingBaskets, want.committed_" "_want.remainingBaskets, "committed date and baskets")
	// The ingredients with no lasting lot, and the others, each with its cause as the reference gives it.
	Set wantLasting = "", wantOther = "", iter = want.blockers.%GetIterator()
	While iter.%GetNext(.key, .blocker) {
		If blocker.cause = "shelfLife" { Set wantLasting = wantLasting_$ListBuild(blocker.part) } Else { Set wantOther = wantOther_$ListBuild(blocker.part_":"_..Cause(blocker.cause)) }
	}
	If '$$$AssertTrue(wantLasting '= "", "the reference names ingredients with no lasting lot") Quit
	Set lasting = "", other = "", iter = answer.blockers.%GetIterator()
	While iter.%GetNext(.key, .blocker) {
		If blocker.cause = "shelf_life" { Set lasting = lasting_$ListBuild(blocker.partId) } Else { Set other = other_$ListBuild(blocker.partId_":"_blocker.cause) }
		Do $$$AssertTrue(blocker.shortfall > 0, blocker.partId_": short of what it needs")
	}
	Do $$$AssertEquals($ListToString(..Sorted(lasting)), $ListToString(..Sorted(wantLasting)), "the ingredients with no lot lasting to "_want.expiryBoundary)
	Do $$$AssertEquals($ListToString(..Sorted(other)), $ListToString(..Sorted(wantOther)), "its other blockers and their causes")
	Do $$$AssertEquals(answer.blockers.%Size(), want.blockers.%Size(), "every blocker")
	Do $$$AssertEquals(..Json(order.primaryBlocker), ..Json(answer.blockers.%Get(0)), "the row's primary blocker is the first blocker")
	Do $$$AssertEquals(answer.parts.%Get(0).partId, order.primaryBlocker.partId, "the primary blocker comes first among its ingredients")
	// Each blocking ingredient answers short, with a lot list that shows why.
	Do ..ByPart(answer.parts, .got)
	For i = 1:1:$ListLength(wantLasting) {
		Set part = $Get(got($List(wantLasting, i)))
		If '$$$AssertTrue($IsObject(part), $List(wantLasting, i)_" is in the answer") Continue
		Do $$$AssertEquals(part.result_" "_part.blocker.cause, "short shelf_life", part.partId_": short, no lasting lot")
		Set iter = part.lots.%GetIterator()
		While iter.%GetNext(.key, .lot) {
			Do $$$AssertTrue(lot.status '= "candidate", part.partId_": lot "_lot.lotId_" is not one it could take")
		}
	}
	Do $$$AssertEquals(answer.picks.%Size(), 0, "nothing is picked")
	Do ..AssertFactIds(answer, want.id)
}

/// A ready order (the reference's sample ready order): its picks are the plan's, every ingredient is picked, and it
/// has no blocker, no shipment and no shortage.
Method TestReadyOrder()
{
	Set board = ..Reference("board.json")
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#REFERENCE) Quit
	Set want = ..BoardOrder(board, board.sampleReadyOrder.order.ID)
	If '$$$AssertTrue($IsObject(want), "board.json holds the sample ready order") Quit
	If '..Order(want.id, .answer) Quit
	Do $$$AssertEquals(..Keys(answer), ..#ORDERFIELDS, "the answer's fields")
	Do $$$AssertEquals(answer.order.state_" "_answer.order.position, "ready "_want.position, "a ready order at its place in the queue")
	Do $$$AssertEquals(answer.order.%GetTypeOf("primaryBlocker")_" "_answer.order.blockerCount, "null 0", "no blocker on its row")
	Do $$$AssertEquals(answer.blockers.%Size()_" "_answer.inbound.%Size()_" "_answer.shortages.%Size(), "0 0 0", "no blocker, shipment or shortage")
	// The picks: the reference's, lot by lot.
	Set wantPicks = "", iter = want.picks.%GetIterator()
	While iter.%GetNext(.key, .pick) { Set wantPicks = wantPicks_$ListBuild(pick.part_" "_pick.lot_" "_pick.qty_" "_..Supplied(pick.expiry)) }
	Set gotPicks = "", iter = answer.picks.%GetIterator()
	While iter.%GetNext(.key, .pick) {
		Do $$$AssertEquals(..Keys(pick), "partId,lotId,quantity,expiry,lotKind", "a pick's fields")
		Set gotPicks = gotPicks_$ListBuild(pick.partId_" "_pick.lotId_" "_pick.quantity_" "_pick.expiry)
	}
	Do $$$AssertEquals($ListToString(..Sorted(gotPicks)), $ListToString(..Sorted(wantPicks)), "the picks, the reference's")
	// Every ingredient is picked, its picked lots carry the picked units.
	Set picked = 0, iter = answer.parts.%GetIterator()
	While iter.%GetNext(.key, .part) {
		Do $$$AssertEquals(part.result_" "_part.%GetTypeOf("blocker"), "picked null", part.partId_": picked")
		Do $$$AssertTrue(part.%GetTypeOf("runOutPosition") '= "unassigned", part.partId_": the run-out field is there")
		Set each = part.lots.%GetIterator()
		While each.%GetNext(.k, .lot) {
			If lot.status '= "picked" Continue
			Set picked = picked + lot.pickedQuantity
			Do $$$AssertTrue(lot.pickedQuantity > 0, part.partId_": lot "_lot.lotId_": picked units")
		}
	}
	Set units = 0, iter = want.picks.%GetIterator()
	While iter.%GetNext(.key, .pick) { Set units = units + pick.qty }
	Do $$$AssertEquals(picked, units, "the picked units across its lots")
	Do ..AssertFactIds(answer, want.id)
}

/// An order the current plan does not hold answers <code>not_found</code>, and so does a basket's id; the wrong
/// generation answers <code>generation_ended</code> with the current one.
Method TestUnknownOrder()
{
	Set generation = ..Generation()
	For id = "00000000-0000-4000-8000-000000000000", "PROD007", "" {
		Set sc = ##class(Contrast.Evidence).OrderEvidence("base", generation, id, .answer)
		Do $$$AssertEquals(..Code(sc), "not_found", "order "_$Select(id = "": "(empty)", 1: id)_": not found")
		Do $$$AssertEquals(answer, "", "order "_$Select(id = "": "(empty)", 1: id)_": no answer")
	}
	Set sc = ##class(Contrast.Evidence).OrderEvidence("base", generation + 1, ..Lakeview(), .answer)
	Do $$$AssertEquals(..Code(sc, .details), "generation_ended", "another generation")
	Do $$$AssertEquals($Select($IsObject($Get(details)): details.currentGeneration, 1: ""), generation, "the current generation in its details")
	Set sc = ##class(Contrast.Evidence).OrderEvidence("nobody", 1, ..Lakeview(), .answer)
	Do $$$AssertEquals(..Code(sc), "not_found", "a workspace with no row")
}

/// The part answer of the candy canes, a part with lots: its stock, every lot with its status, its demand, the orders
/// it blocks by due group, its shipments with their effects and its episode, all the reference's.
Method TestPartWithLots()
{
	Set extras = ..Reference("extras.json"), board = ..Reference("board.json")
	If '$$$AssertTrue($IsObject(extras) && $IsObject(board), "extras.json and board.json are at "_..#REFERENCE) Quit
	Set short = extras.shortageFriday.%Get(0), partId = short.part
	Set want = "", iter = board.parts.%GetIterator()
	While iter.%GetNext(.key, .one) { If one.part = partId Set want = one }
	If '$$$AssertTrue($IsObject(want), "board.json holds "_partId) Quit
	Set sc = ##class(Contrast.Evidence).PartEvidence("base", ..Generation(), partId, .answer)
	If '$$$AssertStatusOK(sc, "the part answer of "_partId) Quit
	Do $$$AssertEquals(..Keys(answer), ..#PARTFIELDS, "the answer's fields")
	Do $$$AssertEquals(answer.part.partId_" "_answer.part.name, partId_" "_want.name, "the part and its name")
	Set stock = answer.stock
	Do $$$AssertEquals(..Keys(stock), "onHand,expired,insideWindow,eligible,lots", "stock: its fields")
	Do $$$AssertEquals(stock.onHand, want.onHand, "stock: on hand")
	Do $$$AssertEquals(stock.eligible, want.eligibleUnitsV1, "stock: eligible")
	Do $$$AssertEquals(stock.onHand, stock.expired + stock.insideWindow + stock.eligible, "stock: on hand is expired, inside the window and eligible")
	Do $$$AssertTrue(answer.lots.%Size() > 0, "it has lots")
	Do $$$AssertEquals(stock.lots, answer.lots.%Size(), "stock: every lot is listed")
	// Every lot of the demonstration order's cane list, Friday's statuses before any turn: free lots are candidates.
	Kill ref
	Set iter = extras.demonstrationOrder.parts.%Get(0).lots.%GetIterator()
	While iter.%GetNext(.key, .lot) { Set ref(lot.lotId) = lot }
	Set units = 0, iter = answer.lots.%GetIterator()
	While iter.%GetNext(.key, .lot) {
		Set units = units + lot.quantity
		If '$$$AssertTrue($Data(ref(lot.lotId)), "lot "_lot.lotId_" is one of the reference's") Continue
		Do $$$AssertEquals(lot.status, $Select(ref(lot.lotId).quantity = 0: "empty", 1: "candidate"), "lot "_lot.lotId_": its status against the planning date")
		Do $$$AssertEquals(lot.freeQuantity, ref(lot.lotId).freeAtStart, "lot "_lot.lotId_": free units")
	}
	Do $$$AssertEquals(units, want.onHand, "the lots hold what is on hand")
	Do $$$AssertEquals(answer.demand.allOpen_" "_answer.demand.committedOnOrBeforePlanningDate, want.demandAllOpen_" "_want.demandCommittedOnOrBeforeP, "demand: all open, and committed on or before the planning date")
	// The orders it blocks: by a shortage cause as shortageFriday, by shelf life as the reference's orders.
	Set groups = "overdue:overdue,today:today,next_7_days:next7Days,later:later"
	For g = 1:1:4 {
		Set group = $Piece($Piece(groups, ",", g), ":", 1), key = $Piece($Piece(groups, ",", g), ":", 2)
		Do $$$AssertEquals(answer.blockedOrders.shortageCause.%Get(group), short.ordersByDueGroup.%Get(key), "blocked by a shortage cause, "_group)
	}
	Do $$$AssertEquals(answer.blockedOrders.shortageCause.total, short.ordersBlocked, "blocked by a shortage cause, total")
	Do $$$AssertEquals(answer.blockedOrders.shortageCause.total, want.blockedOrdersWhereBlocker, "board.json's blocked orders")
	Set shelf = 0, iter = board.orders.%GetIterator()
	While iter.%GetNext(.key, .one) {
		Set each = one.blockers.%GetIterator()
		While each.%GetNext(.k, .blocker) { If (blocker.part = partId) && (blocker.cause = "shelfLife") Set shelf = shelf + 1 }
	}
	Do $$$AssertEquals(answer.blockedOrders.shelfLife.total, shelf, "blocked by shelf life, total")
	// Its shipments: the same ten as the demonstration order's, in the same order, with the same effects.
	Do ..InboundOrder(extras.demonstrationOrder.inboundForBlockers, .order)
	Do ..AssertInbound(answer.inbound, .order, extras, board, partId)
	Do $$$AssertEquals(answer.episode.episodeId_" "_answer.episode.state, ..EpisodeOf(partId), "its episode, as its row holds it")
	// Every lot and shipment it lists is a fact of its bundle.
	Set bundle = ##class(Contrast.Engine).Bundle("base", ..Generation(), "part", partId, ..NoEpisode())
	Set facts = ##class(Contrast.Evidence).Facts(bundle)
	Do $$$AssertTrue($IsObject(facts.%Get("part:"_partId)), "part:"_partId_" is a fact of the bundle")
	Set iter = answer.lots.%GetIterator()
	While iter.%GetNext(.key, .lot) { Do $$$AssertTrue($IsObject(facts.%Get("lot:"_lot.lotId)), "lot:"_lot.lotId_" is a fact of the bundle") }
	Set iter = answer.inbound.%GetIterator()
	While iter.%GetNext(.key, .shipment) {
		Do $$$AssertTrue($IsObject(facts.%Get(shipment.factId)), shipment.factId_" is a fact of the bundle")
		Do $$$AssertTrue($IsObject(facts.%Get("effect:"_shipment.shipmentId)), "effect:"_shipment.shipmentId_" is a fact of the bundle")
	}
}

/// Every ingredient of the contest data answers with its own figures, never another's: for each part of board.json,
/// its name, its stock on hand and eligible, its demand, and the orders it blocks by a shortage cause and by shelf
/// life, counted from board.json's orders by their blockers.
Method TestEveryPart()
{
	Set board = ..Reference("board.json")
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#REFERENCE) Quit
	Kill shelf, other
	Set iter = board.orders.%GetIterator()
	While iter.%GetNext(.key, .one) {
		Set each = one.blockers.%GetIterator()
		While each.%GetNext(.k, .blocker) {
			If blocker.cause = "shelfLife" { Set shelf(blocker.part) = $Get(shelf(blocker.part)) + 1 } Else { Set other(blocker.part) = $Get(other(blocker.part)) + 1 }
		}
	}
	Set generation = ..Generation(), seen = 0
	Set iter = board.parts.%GetIterator()
	While iter.%GetNext(.key, .want) {
		Set partId = want.part, seen = seen + 1
		Set sc = ##class(Contrast.Evidence).PartEvidence("base", generation, partId, .answer)
		If '$$$AssertStatusOK(sc, partId_": the part answer") Continue
		Do $$$AssertEquals(answer.part.partId_" "_answer.part.name, partId_" "_want.name, partId_": the part and its name")
		Do $$$AssertEquals(answer.stock.onHand_" "_answer.stock.eligible, want.onHand_" "_want.eligibleUnitsV1, partId_": stock on hand and eligible")
		Do $$$AssertEquals(answer.lots.%Size(), answer.stock.lots, partId_": every lot is listed")
		Do $$$AssertEquals(answer.demand.allOpen_" "_answer.demand.committedOnOrBeforePlanningDate, want.demandAllOpen_" "_want.demandCommittedOnOrBeforeP, partId_": demand, all open and committed on or before the planning date")
		Set blocked = answer.blockedOrders
		Do $$$AssertEquals(blocked.shortageCause.total_" "_blocked.shelfLife.total, +$Get(other(partId))_" "_+$Get(shelf(partId)), partId_": orders blocked by a shortage cause and by shelf life")
		Do $$$AssertEquals(blocked.shortageCause.total + blocked.shelfLife.total, want.blockedOrdersWhereBlocker, partId_": together, board.json's blocked orders")
	}
	Do $$$AssertTrue(seen > 1, "board.json lists the ingredients ("_seen_")")
}

/// An answer is given only on a context that still holds when it is finished: the check is true for the workspace's
/// context as it stands, and false once its plan, revision, plan revision or generation differ.
Method TestContextHeld()
{
	Set context = ##class(Contrast.Workspace).Context("base")
	Do $$$AssertTrue(##class(Contrast.Evidence).Unchanged("base", context), "the context as it stands holds")
	For key = "planId", "revision", "planRevision", "generation" {
		Set moved = ##class(%DynamicObject).%FromJSON(context.%ToJSON())
		If key = "planId" { Do moved.%Set(key, context.planId_"-earlier") } Else { Do moved.%Set(key, context.%Get(key) - 1, "number") }
		Do $$$AssertNotTrue(##class(Contrast.Evidence).Unchanged("base", moved), "a context whose "_key_" differs does not hold")
	}
	Do $$$AssertNotTrue(##class(Contrast.Evidence).Unchanged("nobody", context), "nor one of a workspace with no row")
}

/// An answer is given only on the context it was finished on. With <code>CONTRAST_TEST_MODE</code> 1 the test hook
/// moves the base workspace's revision while an answer is built: moved once, the order and the part answers are built
/// again and carry the moved context; moved twice, <code>plan_changed</code> with the current plan's id; an error met
/// on a context that moved is the move's, so the answer is built again, while one met on a context that holds is
/// given. The workspace row is put back at the end.
Method TestContextMoves()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" {
		Do $$$AssertSkipped("the test needs CONTRAST_TEST_MODE=1: it moves the context through the test hook")
		Quit
	}
	Set generation = ..Generation(), before = ##class(Contrast.Workspace).Context("base"), order = ..Lakeview()
	Try {
		For kind = "order", "part" {
			Set ^Contrast.TestFailAt("context_moves", kind) = 1
			Set now = ##class(Contrast.Workspace).Context("base")
			Set sc = ..Evidence(kind, generation, order, .answer)
			If $$$AssertStatusOK(sc, kind_", moved once: answered") {
				Do $$$AssertEquals(answer.context.revision, now.revision + 1, kind_", moved once: built again on the moved context")
				Do $$$AssertTrue(##class(Contrast.Evidence).Unchanged("base", answer.context), kind_": its context is the one that holds now")
			}
			Do $$$AssertNotTrue($Data(^Contrast.TestFailAt("context_moves", kind)), kind_": the move was made and its node removed")
			Set ^Contrast.TestFailAt("context_moves", kind) = 2
			Set sc = ..Evidence(kind, generation, order, .answer)
			Do $$$AssertEquals(..Code(sc, .details)_" "_$Select($IsObject(details): details.currentPlanId, 1: ""), "plan_changed "_before.planId, kind_", moved twice: plan_changed with the current plan's id")
			Do $$$AssertEquals(answer, "", kind_", moved twice: no answer")
		}
		Set now = ##class(Contrast.Workspace).Context("base")
		Set ^Contrast.TestFailAt("build_fails", "order") = 1, ^Contrast.TestFailAt("context_moves", "order") = 1
		Set sc = ##class(Contrast.Evidence).OrderEvidence("base", generation, order, .answer)
		If $$$AssertStatusOK(sc, "an error met on a context that moved: answered from the moved context") {
			Do $$$AssertEquals(answer.context.revision, now.revision + 1, "the answer built again carries the moved context")
		}
		Set ^Contrast.TestFailAt("build_fails", "order") = 1
		Set sc = ##class(Contrast.Evidence).OrderEvidence("base", generation, order, .answer)
		Do $$$AssertEquals(..Code(sc), "not_found", "an error met on a context that holds is given")
		Do $$$AssertNotTrue($Data(^Contrast.TestFailAt("build_fails", "order")), "the fail point was reached and removed")
	} Catch ex {
		Do $$$AssertFailure("TestContextMoves raised "_ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("context_moves"), ^Contrast.TestFailAt("build_fails")
	Do ..PutBack(before)
	Do $$$AssertTrue(##class(Contrast.Evidence).Unchanged("base", before), "the workspace's context is put back")
}

/// The order answer of <var>id</var>, or for <var>kind</var> <code>part</code> the part answer of its primary blocker.
ClassMethod Evidence(kind As %String, generation As %Integer, id As %String, Output answer As %DynamicObject) As %Status
{
	If kind = "order" Quit ##class(Contrast.Evidence).OrderEvidence("base", generation, id, .answer)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT primaryBlockerPartId FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? AND orderId = ?", ..Plan(), id)
	Set partId = $Select(rs.%Next(): rs.%Get("primaryBlockerPartId"), 1: "")
	Quit ##class(Contrast.Evidence).PartEvidence("base", generation, partId, .answer)
}

/// Puts the base workspace's revision and generation back to those of <var>context</var>.
ClassMethod PutBack(context As %DynamicObject)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET revision = ?, generation = ? WHERE id = 'base'", context.revision, context.generation)
}

/// Ids that are no part of the plan, a basket's among them, answer <code>not_found</code>, with no answer.
/// <p>Every one of the sixteen ingredients holds lots in the contest data, so an id with no lots at all is one the
/// plan holds no part for.</p>
Method TestPartWithoutLots()
{
	Set generation = ..Generation()
	For id = "PROD007", "PART099" {
		Set sc = ##class(Contrast.Evidence).PartEvidence("base", generation, id, .answer)
		Do $$$AssertEquals(..Code(sc), "not_found", "part "_id_": not found")
		Do $$$AssertEquals(answer, "", "part "_id_": no answer")
	}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE productId = ?", "PROD007")
	Do $$$AssertEquals($Select(rs.%Next(): +rs.%GetData(1), 1: -1), 0, "the basket holds no lots of its own")
}

/// AC-71 on F1: the order at queue position 316, blocked by one ingredient whose lots do not last long enough, needs
/// more effects than the limit. Read through the gateway, <code>GET /orders/{orderId}/evidence</code> lists every
/// undelivered shipment of the reference with a line of that ingredient once, and no other, in the display order. The
/// effects calculated are the first <parameter>EFFECTLIMIT</parameter> of the effect order (past the promised date
/// first, then by promised date, then by shipment id), so every shipment past its promised date is among them, and
/// each equals its reference effect, its orders due now gained too. Every other one says <code>computed</code> false,
/// with every count, its orders due now gained, its lost orders, its cost by ingredient and whether it frees this order
/// null, nothing still calculating and no field outside the effect's own, such as a reason; in the engine's bundle its
/// hypothetical lots are null. The bundle lists the effects in the effect order,
/// each calculated as the answer says. A second read gives the same body, and the answer of the ingredient lists the
/// same shipments and calculates the same ones.
Method TestEffectLimit()
{
	Set board = ..Reference("board.json"), extras = ..Reference("extras.json")
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#REFERENCE) Quit
	If '$$$AssertTrue($IsObject(extras), "extras.json is at "_..#REFERENCE) Quit
	Set want = ..BoardOrder(board, "63101d9c")
	If '$$$AssertTrue($IsObject(want), "board.json holds the order 63101d9c") Quit
	Set orderId = want.id
	If '..Route("/orders/"_orderId_"/evidence", .answer, .first) Quit

	// The order: its queue position and its one blocker with its cause, by key.
	Do ..Same(answer.order.position, want.position, "queue position")
	Do ..Same(answer.blockers.%Size()_" "_want.blockers.%Size(), "1 1", "one blocker")
	Set blocker = want.blockers.%Get(0), part = blocker.part, got = answer.blockers.%Get(0)
	If $IsObject(got) Do ..Same(got.partId_" "_got.cause, part_" "_..Cause(blocker.cause), "the blocker and its cause")

	// The set: every undelivered shipment of the reference with a line of the blocker, in the display order.
	Set set = [], iter = board.inbound.%GetIterator()
	While iter.%GetNext(.key, .one) {
		Set has = 0, each = one.lines.%GetIterator()
		While each.%GetNext(.k, .line) { If line.part = part Set has = 1 }
		If has Do set.%Push(one)
	}
	Do $$$AssertTrue(set.%Size() > ..#EFFECTLIMIT, "more shipments with a "_part_" line than the limit ("_set.%Size()_")")
	Do ..InboundOrder(set, .display)
	Set listed = "", iter = answer.inbound.%GetIterator()
	While iter.%GetNext(.key, .one) { Set listed = listed_$ListBuild(one.shipmentId) }
	Do ..Same($ListToString(listed), $ListToString(display), "every shipment with a "_part_" line once and no other, in the display order")

	// The effect order, and the ones calculated: the first of it, up to the limit.
	Set effectOrder = ..EffectOrder(set), past = 0, pastFirst = 1
	For i = 1:1:$ListLength(effectOrder) {
		Set id = $List(effectOrder, i), calculated(id) = (i <= ..#EFFECTLIMIT), one = display(id)
		If one.pastCommitted { Set past = past + 1  Set:i>past pastFirst = 0 }
	}
	Do $$$AssertTrue(pastFirst && (past > 0) && (past <= ..#EFFECTLIMIT), "the "_past_" shipments past their promised date come first in the effect order (got "_$Select(pastFirst: "first", 1: "not all first")_"; wanted 1 to "_..#EFFECTLIMIT_", first)")
	Set iter = extras.effects.%GetIterator()
	While iter.%GetNext(.key, .one) { Set effect(one.shipmentId) = one }

	Set counts = "ordersGained,basketsGained,ordersLost,basketsLost,netOrders,netBaskets"
	Set fields = ",computed,"_counts_",gainedDueNow,basis,lostByPart,lostOrders,calculating,freesThisOrder,"
	Set computed = 0, iter = answer.inbound.%GetIterator()
	While iter.%GetNext(.key, .one) {
		Set id = one.shipmentId, frees = one.whatItFrees
		If '$$$AssertTrue($IsObject(frees), id_": what it frees") Continue
		Set other = "", each = frees.%GetIterator()
		While each.%GetNext(.k) { If fields '[ (","_k_",") Set other = other_$ListBuild(k) }
		Do ..Same($ListToString(other), "", id_": no field outside the effect's own")
		Do ..Same(frees.basis, "verified_receipt_with_expiry", id_": its basis")
		Do ..Same(+frees.calculating, 0, id_": nothing is still calculating")
		If '..Same(+frees.computed, $Get(calculated(id), 0), id_": calculated only within the limit of the effect order") Continue
		If frees.computed {
			Set computed = computed + 1, ref = $Get(effect(id))
			If '$$$AssertTrue($IsObject(ref), id_": the reference holds its effect") Continue
			Set a = "", b = ""
			For n = 1:1:$Length(counts, ",") { Set field = $Piece(counts, ",", n), a = a_" "_frees.%Get(field), b = b_" "_ref.%Get(field) }
			Do ..Same(a, b, id_": gained, lost and net, orders and baskets, as the reference")
			Do ..Same(frees.gainedDueNow, ref.gainedByDueGroup.overdue + ref.gainedByDueGroup.today, id_": of the orders gained, those due now, as the reference")
			Continue
		}
		Set nulls = ""
		For n = 1:1:$Length(counts, ",") { Set nulls = nulls_$ListBuild(frees.%GetTypeOf($Piece(counts, ",", n))) }
		Do ..Same($ListToString(nulls), "null,null,null,null,null,null", id_": not calculated, every count present and null")
		Do ..Same(frees.%GetTypeOf("gainedDueNow"), "null", id_": not calculated, no orders due now gained")
		Do ..Same(frees.%GetTypeOf("lostByPart"), "null", id_": not calculated, no cost by ingredient")
		Do ..Same(frees.%GetTypeOf("freesThisOrder"), "null", id_": not calculated, not said whether it frees this order")
		Do ..Same(frees.%GetTypeOf("lostOrders"), $Select(frees.%IsDefined("lostOrders"): "null", 1: "unassigned"), id_": not calculated, no lost orders")
	}
	Do ..Same(computed, ..#EFFECTLIMIT, "the limit's number of effects are calculated, of "_answer.inbound.%Size())

	// The engine's bundle of the order: its effects in the effect order, each calculated as the answer says, and the
	// hypothetical lots of each one not calculated null.
	Try {
		Set bundle = ##class(Contrast.Engine).Bundle("base", ..Generation(), "order", orderId, ..NoEpisode())
		Set facts = ##class(Contrast.Evidence).Facts(bundle)
		Set ids = ""
		For i = 1:1:$ListLength(effectOrder) { Set ids = ids_$ListBuild("effect:"_$List(effectOrder, i)) }
		Do ..Same(..Joined(bundle.sections.effects), $ListToString(ids), "the bundle's effects, in the effect order")
		For i = 1:1:$ListLength(effectOrder) {
			Set id = $List(effectOrder, i), fact = facts.%Get("effect:"_id)
			If '$$$AssertTrue($IsObject(fact), "effect:"_id_" is a fact of the bundle") Continue
			Do ..Same(+fact.computed, calculated(id), "effect:"_id_": calculated in the bundle as in the answer")
			If 'calculated(id) Do ..Same(fact.%GetTypeOf("hypotheticalLots"), "null", "effect:"_id_": not calculated, its hypothetical lots null")
		}
	} Catch ex {
		Do $$$AssertFailure("the bundle of "_orderId_" raised "_ex.DisplayString())
	}

	// A second read gives the same body: the calculated effects come from the cache and nothing else moves.
	If ..Route("/orders/"_orderId_"/evidence", .again, .second) {
		For at = 1:1:$Length(first) + 1 { Quit:$Extract(second, at)'=$Extract(first, at) }
		Do $$$AssertEquals(second, first, "a second read gives the same body (got "_$Length(second)_" characters; wanted the first read's "_$Length(first)_"; "_$Select(second = first: "the same", 1: "they differ from character "_at_": got "_$Extract(second, at, at + 79)_"; wanted "_$Extract(first, at, at + 79))_")")
	}

	// The ingredient's answer lists the same shipments and calculates the same ones.
	If '..Route("/parts/"_part, .partAnswer) Quit
	Set wantIds = "", wantComputed = ""
	For i = 1:1:$ListLength(effectOrder) {
		Set id = $List(effectOrder, i), wantIds = wantIds_$ListBuild(id)
		If calculated(id) Set wantComputed = wantComputed_$ListBuild(id)
	}
	Set gotIds = "", gotComputed = "", iter = partAnswer.inbound.%GetIterator()
	While iter.%GetNext(.key, .one) {
		Set gotIds = gotIds_$ListBuild(one.shipmentId)
		If $IsObject(one.whatItFrees) && one.whatItFrees.computed Set gotComputed = gotComputed_$ListBuild(one.shipmentId)
	}
	Do ..Same($ListToString(..Sorted(gotIds)), $ListToString(..Sorted(wantIds)), part_"'s answer: the same shipments")
	Do ..Same($ListToString(..Sorted(gotComputed)), $ListToString(..Sorted(wantComputed)), part_"'s answer: the same ones calculated")
}

/// Asserts that <var>got</var> equals <var>wanted</var>, and says both in the assertion's message.
Method Same(got As %String, wanted As %String, what As %String) As %Boolean
{
	Quit $$$AssertEquals(got, wanted, what_" (got "_$Select(got = "": "nothing", 1: got)_"; wanted "_$Select(wanted = "": "nothing", 1: wanted)_")")
}

/// Past the effect limit the engine calculates no effect: such a shipment of <code>908585fa</code>'s answer says
/// <code>computed</code> false, every count null and <code>lostByPart</code> null; the calculated ones carry the
/// engine's list.
Method TestEffectPastLimit()
{
	Set board = ..Reference("board.json")
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#REFERENCE) Quit
	Set want = ..BoardOrder(board, "908585fa")
	If '..Order(want.id, .answer) Quit
	Set bundle = ##class(Contrast.Engine).Bundle("base", ..Generation(), "order", want.id, ..NoEpisode())
	Set facts = ##class(Contrast.Evidence).Facts(bundle)
	Set computed = 0, skipped = 0, iter = answer.inbound.%GetIterator()
	While iter.%GetNext(.key, .shipment) {
		Set frees = shipment.whatItFrees, effect = facts.%Get("effect:"_shipment.shipmentId)
		If '$$$AssertTrue($IsObject(effect), "effect:"_shipment.shipmentId_" is a fact of the bundle") Continue
		Do $$$AssertEquals(frees.computed, effect.computed, shipment.shipmentId_": computed as the bundle says")
		If frees.computed {
			Set computed = computed + 1
			Do $$$AssertEquals(frees.%GetTypeOf("lostByPart"), "array", shipment.shipmentId_": what the orders it costs become short of")
			Do $$$AssertEquals(..Parts(frees.lostByPart), ..Parts(effect.lostByPart), shipment.shipmentId_": the engine's list, in its order")
			Continue
		}
		Set skipped = skipped + 1
		Do $$$AssertEquals(frees.%GetTypeOf("lostByPart"), "null", shipment.shipmentId_": not calculated, so lostByPart is null")
		Set nulls = ""
		For field = "ordersGained", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets" { Set nulls = nulls_$ListBuild(frees.%GetTypeOf(field)) }
		Do $$$AssertEquals($ListToString(nulls), "null,null,null,null,null,null", shipment.shipmentId_": not calculated, every count null")
	}
	Do $$$AssertTrue(skipped > 0, "some shipments are past the limit ("_skipped_" of "_answer.inbound.%Size()_")")
	Do $$$AssertTrue(computed > 0, "the first ones are calculated ("_computed_")")
}

/// What each option of the candy cane shortage would change, and of the orders gained those due now. In the shortage's
/// evidence every cane shipment's <code>gainedDueNow</code> is the reference's gained overdue plus today, where its
/// effect is calculated. An option that names a shipment carries that shipment's effect, its
/// <code>whatItFrees</code> without its list of lost orders: for the late shipment the reference's gained and lost
/// (104 and 9 when the last day is too soon, 113 and 10 when it counts), 3 of the orders due now; for the 117 packs expected on the planning date 56 gained, none lost, the same 3. C names none and
/// carries null, as every option does where the effect is not given. Options built with one shipment both carry its
/// effect; built with the dock's shipment and the chase's, each carries its own. The shortage's own answer asks the
/// dock about the 117 packs and chases the supplier about the late shipment, each option with its own effect.
Method TestOptionEffects()
{
	Set extras = ..Reference("extras.json")
	If '$$$AssertTrue($IsObject(extras), "extras.json is at "_..#REFERENCE) Quit
	Set demo = extras.demonstrationOrder
	Set iter = extras.effects.%GetIterator()
	While iter.%GetNext(, .one) { Set reference(one.shipmentId) = one }
	Set episodeId = $Piece(..EpisodeOf(demo.primaryBlocker), " ")
	If '$$$AssertTrue(episodeId '= "", "the candy canes have an open shortage episode") Quit
	Set sc = ##class(Contrast.Evidence).View("base", ..Generation(), episodeId, .shortage)
	If '$$$AssertStatusOK(sc, "the shortage evidence of "_episodeId) Quit
	Set checked = 0, iter = shortage.inbound.%GetIterator()
	While iter.%GetNext(, .view) {
		Set frees = view.whatItFrees, one = $Get(reference(view.shipmentId))
		If 'frees.computed {
			Do $$$AssertEquals(frees.%GetTypeOf("gainedDueNow"), "null", view.shipmentId_": not calculated, gainedDueNow null")
			Continue
		}
		If '$$$AssertTrue($IsObject(one), "the reference holds the effect of "_view.shipmentId) Continue
		Do $$$AssertEquals(frees.gainedDueNow, one.gainedByDueGroup.overdue + one.gainedByDueGroup.today, view.shipmentId_": gainedDueNow is the reference's gained overdue and today")
		Set checked = checked + 1
	}
	Do $$$AssertTrue(checked > 0, "calculated shipments were checked ("_checked_")")

	Set late = "d9882c88-e199-4d8b-a7c6-42243814230c"
	Set options = ##class(Contrast.Evidence).RowOptions("A,B,C", late, late)
	Set iter = options.%GetIterator()
	While iter.%GetNext(, .option) {
		Do $$$AssertEquals(option.%GetTypeOf("effect"), "null", option.optionId_": with no evidence given, effect is null")
	}
	Do ##class(Contrast.Evidence).OptionEffects(options, shortage.inbound)
	Set frees = ""
	Set iter = shortage.inbound.%GetIterator()
	While iter.%GetNext(, .view) { If view.shipmentId = late Set frees = view.whatItFrees }
	If '$$$AssertTrue($IsObject(frees), "the late shipment is in the evidence") Quit
	Do ..AssertOptionEffects(options, frees, "the options with the evidence")
	// Built with the dock's shipment and the chase's: each option carries the effect of its own.
	Set today = "a91f55ee-528e-43a5-9dfc-97b445ea05e6", dock = ""
	Set iter = shortage.inbound.%GetIterator()
	While iter.%GetNext(, .view) { If view.shipmentId = today Set dock = view.whatItFrees }
	If '$$$AssertTrue($IsObject(dock), "the 117 packs expected on the planning date are in the evidence") Quit
	// A row that does not hold the chase's shipment yet names none for it, and the evidence's options then name it.
	Set options = ##class(Contrast.Evidence).RowOptions("A,B,C", today)
	Do $$$AssertEquals(options.%Get(0).shipmentId _ " " _ options.%Get(1).%GetTypeOf("shipmentId") _ " " _ options.%Get(1).factIds.%ToJSON(), today _ " null [""option:chase_supplier""]", "the options built with the dock's shipment alone: B names none and cites its option only")
	Do ##class(Contrast.Evidence).NameFromEvidence(options, ##class(Contrast.Evidence).RowOptions("A,B,C", late, late))
	Do $$$AssertEquals(options.%Get(0).shipmentId _ " " _ options.%Get(1).shipmentId _ " " _ options.%Get(1).factIds.%ToJSON() _ " " _ options.%Get(2).%GetTypeOf("shipmentId"), today _ " " _ late _ " [""shipment:" _ late _ """,""option:chase_supplier""] null", "named from the evidence: B takes the evidence's shipment and cites it, A keeps its own, C names none")
	Set options = ##class(Contrast.Evidence).RowOptions("A,B,C", today, late)
	Do $$$AssertEquals(options.%Get(0).shipmentId _ " " _ options.%Get(1).shipmentId, today _ " " _ late, "the options built with two shipments: A the dock's, B the chase's")
	Do ##class(Contrast.Evidence).OptionEffects(options, shortage.inbound)
	Do ..AssertOptionEffects(options, frees, "the options with two shipments and the evidence", dock)

	// The shortage's own answer: the dock is asked about the 117 packs, the supplier chased about the late shipment.
	Set sc = ##class(Contrast.Shortage).Read("base", ..Generation(), episodeId, 1, .answer, .evidence)
	If '$$$AssertStatusOK(sc, "the shortage's answer is read") Quit
	If $IsObject(answer.decisionIssue) {
		Set (frees, dock) = ""
		Set iter = evidence.inbound.%GetIterator()
		While iter.%GetNext(, .view) {
			If view.shipmentId = late Set frees = view.whatItFrees
			If view.shipmentId = today Set dock = view.whatItFrees
		}
		Do $$$AssertEquals(answer.decisionIssue.options.%Get(0).shipmentId _ " " _ answer.decisionIssue.options.%Get(1).shipmentId, today _ " " _ late, "the shortage's answer: A names the 117 packs expected today, B the late shipment")
		Do $$$AssertEquals(answer.decisionIssue.options.%Get(0).sentence, "Ask the dock whether a shipment of the part has arrived. Asking commits to nothing; receiving it is a separate step.", "the shortage's answer: the card says that asking commits to nothing and that receiving is a separate step")
		Do ..AssertOptionEffects(answer.decisionIssue.options, frees, "the shortage's answer", dock)
	} Else {
		Do $$$LogMessage("the episode has no decision issue yet; the answer's options were not read")
	}
	Set sc = ##class(Contrast.Shortage).Read("base", ..Generation(), episodeId, 0, .bare, .none)
	If $IsObject(bare.decisionIssue) {
		Set iter = bare.decisionIssue.options.%GetIterator()
		While iter.%GetNext(, .option) {
			Do $$$AssertEquals(option.%GetTypeOf("effect"), "null", option.optionId_": without the evidence the answer gives no effect")
		}
	}
}

/// The options A, B and C of the candy cane shortage with their effects: B the late shipment's <var>frees</var>
/// without <code>lostOrders</code> (the reference's gained, lost and net, and 3 due now); A the same when <var>dock</var> is not given, else
/// <var>dock</var>, the effect of the 117 packs expected on the planning date (56 gained, none lost, the 3 due now,
/// no ingredient lost); C null.
Method AssertOptionEffects(options As %DynamicArray, frees As %DynamicObject, case As %String, dock As %DynamicObject = "")
{
	Set iter = options.%GetIterator()
	While iter.%GetNext(, .option) {
		If option.optionId = "hold_review" {
			Do $$$AssertEquals(option.%GetTypeOf("effect"), "null", case_": C names no shipment, effect null")
			Continue
		}
		If '$$$AssertEquals(option.%GetTypeOf("effect"), "object", case_": "_option.optionId_" carries the effect of its shipment") Continue
		Set own = $Select((option.optionId = "ask_dock") && $IsObject(dock): dock, 1: frees)
		Set want = {}.%FromJSON(own.%ToJSON())
		Do want.%Remove("lostOrders")
		Do $$$AssertEquals(option.effect.%ToJSON(), want.%ToJSON(), case_": "_option.optionId_"'s effect is the shipment's, without its lost orders")
		If own = dock {
			Do $$$AssertEquals(option.effect.ordersGained_" "_option.effect.ordersLost_" "_option.effect.netOrders_" "_option.effect.gainedDueNow, "56 0 56 3", case_": "_option.optionId_": 56 gained, none lost, net 56, 3 of them due now")
			Do $$$AssertEquals(option.effect.lostByPart.%Size(), 0, case_": "_option.optionId_": no order becomes short of any ingredient")
			Continue
		}
		Set ref = ..LateEffect()
		If '$$$AssertTrue($IsObject(ref), "the reference holds the late shipment's effect") Continue
		Do $$$AssertEquals(option.effect.ordersGained_" "_option.effect.ordersLost_" "_option.effect.netOrders_" "_option.effect.gainedDueNow, ref.ordersGained_" "_ref.ordersLost_" "_ref.netOrders_" 3", case_": "_option.optionId_": the reference's gained, lost and net, 3 of them due now")
		Do $$$AssertTrue(option.effect.ordersLost > 0, case_": "_option.optionId_": some ready orders become short")
		Do $$$AssertTrue($ZConvert(option.effect.lostByPart.%Get(0).partName, "L") [ "gingerbread", case_": "_option.optionId_": the lost orders become short of gingerbread first")
	}
}

/// The reference's effect of receiving the late shipment of 440 packs whole (<code>extras.json</code>, effects), or "".
Method LateEffect() As %DynamicObject
{
	Set extras = ..Reference("extras.json"), found = ""
	If '$IsObject(extras) Quit ""
	Set iter = extras.effects.%GetIterator()
	While iter.%GetNext(, .one) { If one.shipmentId = "d9882c88-e199-4d8b-a7c6-42243814230c" Set found = one }
	Quit found
}

/// Whether receiving a shipment frees this order, on the order's own answer, from the effect the cache holds. On
/// Lakeview Supermarket's order every calculated cane shipment frees it. On an order that the late shipment frees but
/// the 117 packs do not (found in the reference), <code>freesThisOrder</code> is true for the one and false for the
/// other, and on every calculated shipment it agrees with the reference's gained orders.
Method TestFreesThisOrder()
{
	Set extras = ..Reference("extras.json")
	If '$$$AssertTrue($IsObject(extras), "extras.json is at "_..#REFERENCE) Quit
	Set iter = extras.effects.%GetIterator()
	While iter.%GetNext(, .one) {
		Set g = one.gained.%GetIterator()
		While g.%GetNext(, .record) { Set gained(one.shipmentId, record.orderId) = "" }
		Set known(one.shipmentId) = ""
	}
	Set late = "d9882c88-e199-4d8b-a7c6-42243814230c", today = "a91f55ee-528e-43a5-9dfc-97b445ea05e6", other = ""
	Set orderId = ""
	For {
		Set orderId = $Order(gained(late, orderId))
		Quit:orderId=""
		If '$Data(gained(today, orderId)) Set other = orderId Quit
	}
	If '$$$AssertTrue(other '= "", "the reference holds an order the late shipment frees and the 117 packs do not") Quit
	For orderId = extras.demonstrationOrder.orderId, other {
		If '..Order(orderId, .answer) Continue
		Set checked = 0, iter = answer.inbound.%GetIterator()
		While iter.%GetNext(, .view) {
			Set frees = view.whatItFrees
			If 'frees.computed {
				Do $$$AssertEquals(frees.%GetTypeOf("freesThisOrder"), "null", orderId_" "_view.shipmentId_": not calculated, null")
				Continue
			}
			Continue:'$Data(known(view.shipmentId))
			If '$$$AssertEquals(frees.%GetTypeOf("freesThisOrder"), "boolean", orderId_" "_view.shipmentId_": a calculated effect says whether it frees the order") Continue
			Do $$$AssertEquals(frees.freesThisOrder, ''$Data(gained(view.shipmentId, orderId)), orderId_" "_view.shipmentId_": as the reference's gained orders say")
			Set seen(orderId, view.shipmentId) = frees.freesThisOrder, checked = checked + 1
		}
		Do $$$AssertTrue(checked > 0, orderId_": calculated shipments were checked ("_checked_")")
	}
	Do $$$AssertEquals($Get(seen(extras.demonstrationOrder.orderId, late)), 1, "the late shipment frees Lakeview Supermarket's order")
	Do $$$AssertEquals($Get(seen(extras.demonstrationOrder.orderId, today)), 1, "so do the 117 packs")
	Do $$$AssertEquals($Get(seen(other, late))_" "_$Get(seen(other, today)), "1 0", "the other order: freed by the late shipment, not by the 117 packs")
}

/// The overdue cane shipment's cost by ingredient: on Lakeview's order, on the candy canes' answer and in the candy
/// cane shortage's evidence, its ten lost orders become short of gingerbread, as the reference's lost orders grouped by
/// the part that blocks each.
Method TestCaneShipmentCostByPart()
{
	Set extras = ..Reference("extras.json")
	If '$$$AssertTrue($IsObject(extras), "extras.json is at "_..#REFERENCE) Quit
	Set demo = extras.demonstrationOrder, shipmentId = demo.inboundForBlockers.%Get(0).shipment
	Set effect = "", iter = extras.effects.%GetIterator()
	While iter.%GetNext(.key, .one) { If one.shipmentId = shipmentId Set effect = one }
	If '$$$AssertTrue($IsObject(effect), "extras.json holds the effect of "_shipmentId) Quit
	// The reference's lost orders, grouped by each part that blocks them: orders and baskets per part.
	Set iter = effect.lost.%GetIterator()
	While iter.%GetNext(.key, .lost) {
		Set each = lost.blockingParts.%GetIterator()
		While each.%GetNext(.k, .partId) {
			Set orders(partId) = $Get(orders(partId)) + 1, baskets(partId) = $Get(baskets(partId)) + lost.remainingBaskets
		}
	}
	// In the engine's order: most orders first, then by part id.
	Set partId = ""
	For { Set partId = $Order(orders(partId)) Quit:partId=""  Set byCount(-orders(partId), partId) = "" }
	Set want = "", n = ""
	For { Set n = $Order(byCount(n)) Quit:n=""
		Set partId = "" For { Set partId = $Order(byCount(n, partId)) Quit:partId=""  Set want = want_$ListBuild(partId_" "_..ProductName(partId)_" "_orders(partId)_" "_baskets(partId)) } }
	Do $$$AssertTrue(want '= "", "the reference's lost orders have blockers")
	Set total = 0, partId = ""
	For { Set partId = $Order(orders(partId)) Quit:partId=""  Set total = total + orders(partId) }
	Do $$$AssertTrue(total >= effect.ordersLost, "every lost order is counted under a part")

	If '..Order(demo.orderId, .answer) Quit
	Set sc = ##class(Contrast.Evidence).PartEvidence("base", ..Generation(), demo.primaryBlocker, .part)
	If '$$$AssertStatusOK(sc, "the part answer of "_demo.primaryBlocker) Quit
	Set episodeId = $Piece(..EpisodeOf(demo.primaryBlocker), " ")
	If '$$$AssertTrue(episodeId '= "", "the candy canes have an open shortage episode") Quit
	Set sc = ##class(Contrast.Evidence).View("base", ..Generation(), episodeId, .shortage)
	If '$$$AssertStatusOK(sc, "the shortage evidence of "_episodeId) Quit
	For which = "order", "part", "shortage" {
		Set inbound = $Case(which, "order": answer.inbound, "part": part.inbound, : shortage.inbound), found = ""
		Set iter = inbound.%GetIterator()
		While iter.%GetNext(.key, .one) { If one.shipmentId = shipmentId Set found = one }
		If '$$$AssertTrue($IsObject(found), which_": the shipment "_shipmentId_" is listed") Continue
		Set lostByPart = found.whatItFrees.lostByPart
		If '$$$AssertEquals(found.whatItFrees.%GetTypeOf("lostByPart"), "array", which_": its cost by part") Continue
		Set got = "", iter = lostByPart.%GetIterator()
		While iter.%GetNext(.key, .entry) {
			Do $$$AssertEquals(..Keys(entry), "partId,partName,orders,baskets", which_": an entry's fields")
			Set got = got_$ListBuild(entry.partId_" "_entry.partName_" "_entry.orders_" "_entry.baskets)
		}
		Do $$$AssertEquals($ListToString(got), $ListToString(want), which_": the orders it costs become short of, by part, with names")
		Do $$$AssertEquals(found.whatItFrees.ordersLost_" "_found.whatItFrees.basketsLost, effect.ordersLost_" "_effect.basketsLost, which_": the cost beside the gain")
		Do $$$AssertEquals(found.whatItFrees.ordersGained_" "_found.whatItFrees.basketsGained, effect.ordersGained_" "_effect.basketsGained, which_": the gain")
	}
}

/// The shortage evidence's blocked orders, every row of every due group, carry the day their lots must last to
/// (<code>expiryBoundary</code>), the plan row's own boundary, with the board row's fields in the board's order; and
/// every shipment of it says what the orders it costs become short of, as the engine's list on its effect.
Method TestShortageRows()
{
	Set episodeId = $Piece(..EpisodeOf("PART001"), " ")
	If '$$$AssertTrue(episodeId '= "", "the candy canes have an open shortage episode") Quit
	Set sc = ##class(Contrast.Evidence).View("base", ..Generation(), episodeId, .evidence)
	If '$$$AssertStatusOK(sc, "the shortage evidence of "_episodeId) Quit
	Set fields = "position,orderId,customerId,customerName,remainingBaskets,placedDate,committedShipDate,dueGroup,state,primaryBlocker,blockerCount,nextAction,releaseId,packingState,expiryBoundary"
	Set rows = 0, wrong = "", keys = ""
	For group = "overdue", "today", "next_7_days", "later" {
		Set iter = evidence.blockedOrdersByGroup.%Get(group).%GetIterator()
		While iter.%GetNext(.key, .row) {
			Set rows = rows + 1
			If ..Keys(row) '= fields Set keys = keys_" "_row.orderId
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %ODBCOUT(boundaryDate) FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? AND orderId = ?", ..Plan(), row.orderId)
			Set want = $Select(rs.%Next(): rs.%GetData(1), 1: "no plan row")
			If (row.%GetTypeOf("expiryBoundary") '= "string") || (row.expiryBoundary '= want) Set wrong = wrong_" "_row.orderId_":"_row.expiryBoundary_"/"_want
		}
	}
	Do $$$AssertTrue(rows > 0, "the shortage blocks orders ("_rows_" rows)")
	Do $$$AssertEquals(keys, "", "every row has the board row's fields, expiryBoundary last")
	Do $$$AssertEquals(wrong, "", "every row's expiryBoundary is its plan row's boundary")
	Set sc = ##class(Contrast.Evidence).ShortageBundle("base", ..Generation(), episodeId, .bundle)
	If '$$$AssertStatusOK(sc, "the shortage bundle of "_episodeId) Quit
	Set facts = ##class(Contrast.Evidence).Facts(bundle), computed = 0, iter = evidence.inbound.%GetIterator()
	While iter.%GetNext(.key, .shipment) {
		Set effect = facts.%Get("effect:"_shipment.shipmentId), frees = shipment.whatItFrees
		If '$$$AssertTrue($IsObject(effect), "effect:"_shipment.shipmentId_" is a fact of the bundle") Continue
		If 'effect.computed {
			Do $$$AssertEquals(frees.%GetTypeOf("lostByPart"), "null", shipment.shipmentId_": not calculated, so lostByPart is null")
			Continue
		}
		Set computed = computed + 1
		Do $$$AssertEquals(frees.%GetTypeOf("lostByPart"), "array", shipment.shipmentId_": what the orders it costs become short of")
		Do $$$AssertEquals(..Parts(frees.lostByPart), ..Parts(effect.lostByPart), shipment.shipmentId_": the engine's list, in its order")
		Set named = 1, each = frees.lostByPart.%GetIterator()
		While each.%GetNext(.k, .entry) { If entry.partName '= ..ProductName(entry.partId) Set named = 0 }
		Do $$$AssertTrue(named, shipment.shipmentId_": each ingredient by the product's name")
	}
	Do $$$AssertTrue(computed > 0, "some shipments' effects are calculated ("_computed_")")
}

/// Every shipment of the shortage's evidence says which orders its effect costs (<code>lostOrders</code>), the field
/// always there: null when the effect was not calculated, otherwise an <code>OrderList</code> of all of them. For the
/// late shipment of candy canes they are the reference's lost orders, in the order of their queue positions in the
/// current plan, each as that plan places it, with its customer's name and the gingerbread cookies that block it once
/// the shipment is received.
Method TestLostOrders()
{
	Set extras = ..Reference("extras.json")
	If '$$$AssertTrue($IsObject(extras), "extras.json is at "_..#REFERENCE) Quit
	Set shipmentId = extras.demonstrationOrder.inboundForBlockers.%Get(0).shipment, effect = ""
	Set iter = extras.effects.%GetIterator()
	While iter.%GetNext(.key, .one) { If one.shipmentId = shipmentId Set effect = one }
	If '$$$AssertTrue($IsObject(effect), "extras.json holds the effect of "_shipmentId) Quit
	Set iter = effect.lost.%GetIterator()
	While iter.%GetNext(.key, .lost) { Set want(lost.orderId) = lost }
	Set episodeId = $Piece(..EpisodeOf("PART001"), " ")
	If '$$$AssertTrue(episodeId '= "", "the candy canes have an open shortage episode") Quit
	Set sc = ##class(Contrast.Evidence).View("base", ..Generation(), episodeId, .evidence)
	If '$$$AssertStatusOK(sc, "the shortage evidence of "_episodeId) Quit
	Set found = "", absent = "", wrong = "", nulls = 0, lists = 0
	Set iter = evidence.inbound.%GetIterator()
	While iter.%GetNext(.key, .shipment) {
		Set frees = shipment.whatItFrees
		If '$Find(","_..Keys(frees)_",", ",lostOrders,") Set absent = absent_" "_shipment.shipmentId Continue
		If 'frees.computed {
			If frees.%GetTypeOf("lostOrders") '= "null" Set wrong = wrong_" "_shipment.shipmentId_":not null"
			Set nulls = nulls + 1
			Continue
		}
		Set list = frees.lostOrders, lists = lists + 1
		If '$IsObject(list) Set wrong = wrong_" "_shipment.shipmentId_":no list" Continue
		If ..Keys(list) '= "total,orders,more" Set wrong = wrong_" "_shipment.shipmentId_":keys "_..Keys(list)
		If (list.total '= frees.ordersLost) || (list.more '= 0) || (list.orders.%Size() '= list.total) Set wrong = wrong_" "_shipment.shipmentId_":"_list.total_"/"_frees.ordersLost_"/"_list.more
		If shipment.shipmentId = shipmentId Set found = list
	}
	Do $$$AssertEquals(absent, "", "lostOrders is on every shipment's whatItFrees")
	Do $$$AssertEquals(wrong, "", "null when not calculated, else every order it costs (ordersLost of them), none left over")
	Do $$$AssertTrue(lists > 0, "some shipments' effects are calculated ("_lists_" listed, "_nulls_" not calculated)")
	If '$$$AssertTrue($IsObject(found), "the late shipment "_shipmentId_" lists the orders it costs") Quit
	Do $$$AssertEquals(found.total_" "_found.more, effect.ordersLost_" 0", "the late shipment costs the reference's "_effect.ordersLost_" orders")
	Set positions = "", previous = 0, fields = "", rows = "", ids = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, name FROM SC_Data.Customer")
	While rs.%Next() { Set customer(" "_rs.%GetData(1)) = rs.%GetData(2) }
	Set iter = found.orders.%GetIterator()
	While iter.%GetNext(.key, .ref) {
		Set positions = positions_$Select(positions = "": "", 1: ",")_ref.position
		If ref.position '> previous Set rows = rows_" "_ref.orderId_":order"
		Set previous = ref.position
		If ..Keys(ref) '= "orderId,position,customerName,committedShipDate,dueGroup,remainingBaskets,shortOf" Set fields = fields_" "_ref.orderId
		If '$Data(want(ref.orderId)) Set ids = ids_" "_ref.orderId Continue
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT position, %ODBCOUT(committedShipDate), dueGroup, customerId, remainingBaskets FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? AND orderId = ?", ..Plan(), ref.orderId)
		If 'rs.%Next() Set rows = rows_" "_ref.orderId_":no line" Continue
		Set line = rs.%GetData(1)_" "_rs.%GetData(2)_" "_rs.%GetData(3)_" "_$Get(customer(" "_rs.%GetData(4)), "no name")_" "_rs.%GetData(5)
		If line '= (ref.position_" "_ref.committedShipDate_" "_ref.dueGroup_" "_ref.customerName_" "_ref.remainingBaskets) Set rows = rows_" "_ref.orderId_":"_line
		Set shortOf = "", each = ref.shortOf.%GetIterator()
		While each.%GetNext(, .part) { Set shortOf = shortOf_$ListBuild(part.partId_" "_part.partName) }
		Set blocking = "", each = want(ref.orderId).blockingParts.%GetIterator()
		While each.%GetNext(, .partId) { Set blocking = blocking_$ListBuild(partId_" "_..ProductName(partId)) }
		If shortOf '= blocking Set rows = rows_" "_ref.orderId_":shortOf "_$ListToString(shortOf)
	}
	Set orderId = "", expected = ""
	For { Set orderId = $Order(want(orderId)) Quit:orderId=""
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT position FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? AND orderId = ?", ..Plan(), orderId)
		If rs.%Next() Set byPosition(+rs.%GetData(1)) = "" }
	Set n = "" For { Set n = $Order(byPosition(n)) Quit:n=""  Set expected = expected_$Select(expected = "": "", 1: ",")_n }
	Do $$$AssertEquals(positions, expected, "the reference's lost orders by queue position, as the plan places them ("_expected_")")
	Do $$$AssertEquals(ids, "", "each is one of the reference's lost orders")
	Do $$$AssertEquals(fields, "", "each is an OrderRef, its fields in the description's order")
	Do $$$AssertEquals(rows, "", "each as the current plan places it, its customer named, short of what blocks it")
	Do $$$AssertEquals(..ProductName("PART004"), "Gingerbread Cookies (10 ct)", "they are short of gingerbread cookies")
}

/// The shortage's evidence lists this generation's receipts that hold a line of its part (<code>receipts</code>,
/// after <code>inbound</code>). A receipt is planted with <code>Contrast.Release.TestReceipt</code> (test mode only):
/// one unit of each part of a shipped shipment that carries no candy canes, with a date that has already passed, so
/// no order's state changes. It is listed for each of its parts as the API's <code>ReceiptView</code>, with every one
/// of its lines; not for the candy canes; and labelled "Simulated event" only while its kind is <code>simulated</code>.
/// The receipt is removed at the end (<method>Unplant</method>).
Method TestReceipts()
{
	Set episodeId = $Piece(..EpisodeOf("PART001"), " ")
	If '$$$AssertTrue(episodeId '= "", "the candy canes have an open shortage episode") Quit
	Set sc = ##class(Contrast.Evidence).View("base", ..Generation(), episodeId, .evidence)
	If '$$$AssertStatusOK(sc, "the shortage evidence of "_episodeId) Quit
	Do $$$AssertTrue(..Keys(evidence) [ "lots,inbound,receipts,options", "receipts follows inbound")
	Do $$$AssertEquals(evidence.%GetTypeOf("receipts"), "array", "receipts is a list")
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" Quit
	Set generation = ..Generation(), planningDate = ##class(Contrast.Data.Workspace).KeyIdxOpen("base").planningDate
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 s.uid, s.supplierId FROM SC_Data.SupplyShipment s WHERE s.status = 'Shipped' AND EXISTS (SELECT 1 FROM SC_Data.SupplyShipmentLine l WHERE l.supplyShipmentId = s.uid) AND NOT EXISTS (SELECT 1 FROM SC_Data.SupplyShipmentLine l WHERE l.supplyShipmentId = s.uid AND l.productId = 'PART001') AND s.uid NOT IN (SELECT r.shipmentId FROM Contrast_Data.Receipt r WHERE r.workspaceId = 'base' AND r.generation = ?) ORDER BY s.uid", generation)
	If '$$$AssertTrue(rs.%Next(), "a shipped shipment with no candy canes and no receipt") Quit
	Set shipmentId = rs.%GetData(1), supplierId = rs.%GetData(2)
	Set lines = [], parts = "", rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT DISTINCT %EXACT(productId) FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ? ORDER BY 1", shipmentId)
	While rs.%Next() {
		Set line = {"partId": (rs.%GetData(1)), "expiryDate": ($ZDate(planningDate - 1, 3))}
		Do line.%Set("quantity", 1, "number"), lines.%Push(line)
		Set parts = parts_$ListBuild(rs.%GetData(1))
	}
	Set sc = ##class(Contrast.Release).TestReceipt("base", shipmentId, lines)
	If '$$$AssertStatusOK(sc, "TestReceipt plants the receipt of "_shipmentId) Quit
	Set receiptId = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, recordedAt FROM Contrast_Data.Receipt WHERE workspaceId = 'base' AND generation = ? AND shipmentId = ?", generation, shipmentId)
	If rs.%Next() Set receiptId = rs.%GetData(1), recordedAt = $Translate($Extract(rs.%GetData(2), 1, 19), " ", "T")_"Z"
	If '$$$AssertTrue(receiptId '= "", "the receipt row exists") Quit
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Supplier WHERE uid = ?", supplierId)
		Set supplierName = $Select(rs.%Next() && (rs.%GetData(1) '= ""): rs.%GetData(1), 1: supplierId)
		Set want = [], iter = lines.%GetIterator()
		While iter.%GetNext(, .line) {
			Set one = {"lotId": (receiptId_"."_line.partId), "partId": (line.partId), "partName": (..ProductName(line.partId))}
			Do one.%Set("quantity", 1, "number"), one.%Set("expiryDate", line.expiryDate), want.%Push(one)
		}
		Set view = {"receiptId": (receiptId), "kind": "dock", "shipmentId": (shipmentId), "supplierName": (supplierName), "receivedDate": ($ZDate(planningDate, 3)), "recordedAt": (recordedAt)}
		Do view.%Set("label", "", "null"), view.%Set("lines", want)
		For i = 1:1:$ListLength(parts) {
			Set got = ##class(Contrast.Evidence).Receipts("base", generation, $List(parts, i)), found = ""
			Set iter = got.%GetIterator()
			While iter.%GetNext(, .one) { If one.receiptId = receiptId Set found = one }
			If '$$$AssertTrue($IsObject(found), "the receipt is listed for its part "_$List(parts, i)) Continue
			Do $$$AssertEquals(found.%ToJSON(), view.%ToJSON(), "as a ReceiptView with all its lines, for "_$List(parts, i))
		}
		Set sc = ##class(Contrast.Evidence).View("base", generation, episodeId, .evidence)
		If '$$$AssertStatusOK(sc, "the shortage evidence again") Quit
		Set listed = 0, iter = evidence.receipts.%GetIterator()
		While iter.%GetNext(, .one) { If one.receiptId = receiptId Set listed = 1 }
		Do $$$AssertEquals(listed, 0, "not listed for the candy canes, which it does not carry")
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Receipt SET kind = 'simulated' WHERE workspaceId = 'base' AND id = ?", receiptId)
		Set got = ##class(Contrast.Evidence).Receipts("base", generation, $List(parts, 1)), label = "none"
		Set iter = got.%GetIterator()
		While iter.%GetNext(, .one) { If one.receiptId = receiptId Set label = one.kind_" "_one.label }
		Do $$$AssertEquals(label, "simulated Simulated event", "a simulated receipt is labelled as one")
	} Catch ex {
		Do $$$AssertFailure("TestReceipts raised "_ex.DisplayString())
	}
	Do $$$AssertStatusOK(..Unplant(receiptId), "the planted receipt "_receiptId_" is removed")
	Set left = 0
	For i = 1:1:$ListLength(parts) {
		Set iter = ##class(Contrast.Evidence).Receipts("base", generation, $List(parts, i)).%GetIterator()
		While iter.%GetNext(, .one) { If one.receiptId = receiptId Set left = left + 1 }
	}
	Do $$$AssertEquals(left, 0, "and listed for none of its parts any more")
}

/// Removes a receipt <method>TestReceipts</method> planted in the base workspace, under the workspace's lock: its
/// lines, the receipt and the lot rows the plan published with it wrote, so no later test or check on the same
/// instance meets it (a receipt recorded after a decision is a re-review trigger). Its lots had expired before the
/// planning date, so the plan published with it placed every order as before and stays current.
ClassMethod Unplant(receiptId As %String) As %Status
{
	If receiptId = "" Quit $$$OK
	If '##class(Contrast.Workspace).Lock("base", .generation) Quit $$$ERROR($$$GeneralError, "the base workspace is busy")
	Set sc = $$$OK
	Try {
		For sql = "DELETE FROM Contrast_Data.ReceiptLine WHERE workspaceId = 'base' AND receiptId = ?", "DELETE FROM Contrast_Data.Receipt WHERE workspaceId = 'base' AND id = ?", "DELETE FROM Contrast_Data.LotEligibility WHERE workspaceId = 'base' AND lotId %STARTSWITH ?" {
			Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, $Select(sql [ "LotEligibility": receiptId_".", 1: receiptId))
			If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "SQLCODE "_rs.%SQLCODE_": "_rs.%Message))
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ##class(Contrast.Workspace).Unlock("base")
	Quit sc
}

/// The receipts of the shortage's evidence come in the order they were recorded (the receipt's number, so 9 before
/// 10), and only this generation's: a receipt of the part recorded in the generation before is left out. The rows are
/// written under a workspace of the test's own, saved out of order, and removed after.
Method TestReceiptsInOrder()
{
	Set ws = "t-evd-rc-"_$Job, generation = ..Generation(), day = $ZDateH("2026-12-11", 3)
	Do ..DropReceipts(ws)
	Try {
		For case = $ListBuild(generation, 10, "PART001"), $ListBuild(generation, 9, "PART001"), $ListBuild(generation, 11, "PART004"), $ListBuild(generation - 1, 1, "PART001") {
			Set g = $List(case, 1), receiptId = "rc-"_g_"-"_$List(case, 2), partId = $List(case, 3)
			Set receipt = ##class(Contrast.Data.Receipt).%New()
			Set receipt.workspaceId = ws, receipt.generation = g, receipt.id = receiptId, receipt.kind = "dock"
			Set receipt.shipmentId = "t-shipment-"_$List(case, 2), receipt.receivedDate = day, receipt.planningDate = day
			Set receipt.recordedAt = "2026-12-11 14:"_$Translate($Justify(g - generation + 1, 2), " ", "0")_":"_$Translate($Justify($List(case, 2), 2), " ", "0")
			$$$ThrowOnError(receipt.%Save())
			Set line = ##class(Contrast.Data.ReceiptLine).%New()
			Set line.workspaceId = ws, line.generation = g, line.receiptId = receiptId, line.partId = partId
			Set line.shipmentLineId = "t-line-"_$List(case, 2), line.lotId = receiptId_"."_partId, line.quantity = 5, line.expiryDate = day + 30
			$$$ThrowOnError(line.%Save())
		}
		Set got = "", iter = ##class(Contrast.Evidence).Receipts(ws, generation, "PART001").%GetIterator()
		While iter.%GetNext(, .one) { Set got = got_$Select(got = "": "", 1: ",")_one.receiptId }
		Do $$$AssertEquals(got, "rc-"_generation_"-9,rc-"_generation_"-10", "this generation's receipts of the part, in the order they were recorded")
	} Catch ex {
		Do $$$AssertFailure("TestReceiptsInOrder raised "_ex.DisplayString())
	}
	Do ..DropReceipts(ws)
}

/// Removes every receipt and receipt line written under the test's own workspace <var>ws</var> (starting
/// <code>t-evd-</code>).
ClassMethod DropReceipts(ws As %String)
{
	Quit:$Extract(ws, 1, 6)'="t-evd-"
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.ReceiptLine WHERE workspaceId = ?", ws)
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Receipt WHERE workspaceId = ?", ws)
}

/// A shipment whose effect was not calculated, and one with no effect fact at all, each have
/// <code>whatItFrees.lostOrders</code>, and it is null, not an empty list. Each is marked <code>calculating</code>
/// only when the bundle was made while a receipt's effects were still being computed. The bundle is built here.
Method TestLostOrdersNotComputed()
{
	Set facts = [], ids = []
	For n = 1, 2 {
		Set id = "5a1e0000-0000-4000-8000-00000000010"_n
		Set fact = {"factId": ("shipment:"_id), "type": "shipment", "shipmentId": (id), "supplierId": "SUP901", "name": "North Pole Sweets"}
		Set fact.shipDate = "2026-12-01", fact.requestedDelivery = "2026-12-05", fact.committedDelivery = "2026-12-08", fact.eta = "2026-12-1"_n
		Do fact.%Set("pastCommitted", 0, "boolean"), fact.%Set("pastEta", 0, "boolean"), fact.%Set("overdue", 0, "boolean")
		Set fact.lines = [{"partId": "PART901", "quantity": 10}]
		Do facts.%Push(fact), ids.%Push("shipment:"_id)
		If n = 1 {
			Set effect = {"factId": ("effect:"_id), "type": "effect", "shipmentId": (id)}
			Do effect.%Set("computed", 0, "boolean"), facts.%Push(effect)
		}
	}
	Set bundle = {"facts": (facts), "sections": {"inbound": (ids)}}
	Set got = "", sc = $$$OK
	Try {
		Set all = ##class(Contrast.Evidence).Facts(bundle)
		Set inbound = ##class(Contrast.Evidence).InboundViews(bundle, all)
		Do ##class(Contrast.Evidence).LostOrders("base", ..Generation(), inbound, all)
		Set iter = inbound.%GetIterator()
		While iter.%GetNext(, .one) {
			Set frees = one.whatItFrees
			Set got = got_$ListBuild($Extract(one.shipmentId, *)_":"_frees.computed_":"_$Find(","_..Keys(frees)_",", ",lostOrders,")_":"_frees.%GetTypeOf("lostOrders"))
		}
		Set calculating = ""
		For pending = 0, 1 {
			Do ##class(Contrast.Evidence).Calculating(inbound, pending)
			Set iter = inbound.%GetIterator()
			While iter.%GetNext(, .one) { Set calculating = calculating_" "_one.whatItFrees.%GetTypeOf("calculating")_":"_one.whatItFrees.calculating }
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If '$$$AssertStatusOK(sc, "the lost orders of shipments not calculated") Quit
	Do $$$AssertEquals($Piece($ListToString(got), ":", 1, 2)_" "_$ListLength(got), "1:0 2", "two shipments, neither calculated")
	Set wrong = ""
	For i = 1:1:$ListLength(got) { If ($Piece($List(got, i), ":", 3) = 0) || ($Piece($List(got, i), ":", 4) '= "null") Set wrong = wrong_" "_$List(got, i) }
	Do $$$AssertEquals(wrong, "", "lostOrders is there and null on each ("_$ListToString(got)_")")
	Do $$$AssertEquals(calculating, " boolean:0 boolean:0 boolean:1 boolean:1", "calculating false on both when nothing is pending, true on both when the receipt's effects are")
}

/// An <code>OrderList</code> lists at most 50 orders, by queue position whatever order the engine gave them in, and
/// counts the rest in <code>more</code>; with no names to hand, a customer and a part are given by their ids, and an
/// order with no blockers is short of nothing. An order that is not a line of the plan is refused as a fault of ours.
Method TestOrderListLimit()
{
	Set orders = [], plan = ..Plan(), n = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT orderId, position, customerId FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? ORDER BY position DESC", plan)
	While rs.%Next() && (n < 60) {
		Set n = n + 1, position(rs.%GetData(2)) = rs.%GetData(3)
		Do orders.%Push({"orderId": (rs.%GetData(1)), "dueGroup": "later", "remainingBaskets": 1, "blockingParts": []})
	}
	If '$$$AssertEquals(n, 60, "the plan has 60 lines to list") Quit
	Do orders.%Get(0).blockingParts.%Push("PART004")
	Set list = ##class(Contrast.Evidence).OrderList("base", plan, orders, .noCustomers, .noProducts)
	Do $$$AssertEquals(list.total_" "_list.orders.%Size()_" "_list.more, "60 50 10", "60 orders: 50 listed, 10 more")
	Set want = "", p = "", i = 0
	For { Set p = $Order(position(p)) Quit:((p = "") || (i = 50))  Set i = i + 1, want = want_$Select(want = "": "", 1: ",")_p }
	Set got = "", names = 1, shortOf = 0
	Set iter = list.orders.%GetIterator()
	While iter.%GetNext(.key, .ref) {
		Set got = got_$Select(got = "": "", 1: ",")_ref.position
		If ref.customerName '= position(ref.position) Set names = 0
		Set shortOf = shortOf + ref.shortOf.%Size()
	}
	Do $$$AssertEquals(got, want, "the first 50 by queue position, though given last first")
	Do $$$AssertTrue(names, "a customer with no name to hand is given by its id")
	Do $$$AssertEquals(shortOf, 0, "the listed orders have no blockers here; the one with a blocker is past the 50")
	Set one = [{"orderId": "00000000-0000-0000-0000-000000000000", "blockingParts": ["PART004"]}]
	Try {
		Set list = ##class(Contrast.Evidence).OrderList("base", plan, one, .noCustomers, .noProducts), code = "none"
	} Catch ex {
		Set code = ..Code(ex.AsStatus())
	}
	Do $$$AssertEquals(code, "server_error", "an order that is not a line of the plan is a fault of ours")
	Set first = [{"orderId": (orders.%Get(59).orderId), "blockingParts": ["PART004"]}]
	Set list = ##class(Contrast.Evidence).OrderList("base", plan, first, .noCustomers, .noProducts)
	Do $$$AssertEquals(list.orders.%Get(0).shortOf.%ToJSON(), "[{""partId"":""PART004"",""partName"":""PART004""}]", "a part with no name to hand is given by its id")
}

/// A shipment with no expected date in a shortage's evidence is listed, not raised as an error: after the one past its
/// promised date and the one past its expected date, before the one with a later date, its <code>eta</code> empty,
/// its cost not calculated. The order is the order and part answers' own. The bundle is built here.
Method TestInboundNoEta()
{
	Set facts = [], ids = []
	For n = 1, 2, 3, 4 {
		Set id = "5a1e0000-0000-4000-8000-00000000000"_n
		Set fact = {"factId": ("shipment:"_id), "type": "shipment", "shipmentId": (id), "supplierId": "SUP901", "name": "North Pole Sweets"}
		Set fact.shipDate = "2026-12-01", fact.requestedDelivery = "2026-12-05", fact.committedDelivery = $Select(n = 3: "2026-12-08", 1: "2026-12-15")
		Set fact.eta = $Select(n = 2: "", n = 4: "2026-12-04", 1: "2026-12-1"_n)
		Do fact.%Set("pastCommitted", (n = 3), "boolean"), fact.%Set("pastEta", (n = 4), "boolean"), fact.%Set("overdue", (n = 3), "boolean")
		Set fact.lines = [{"partId": "PART901", "quantity": 10}]
		Do facts.%Push(fact), ids.%Push("shipment:"_id)
	}
	Set bundle = {"facts": (facts), "sections": {"inbound": (ids)}}
	Set inbound = "", sc = $$$OK
	Try {
		Set inbound = ##class(Contrast.Evidence).InboundViews(bundle, ##class(Contrast.Evidence).Facts(bundle))
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If '$$$AssertStatusOK(sc, "a shipment with no expected date is listed") Quit
	Set got = "", iter = inbound.%GetIterator()
	While iter.%GetNext(.key, .one) { Set got = got_$ListBuild($Extract(one.shipmentId, *)_":"_one.eta_":"_one.whatItFrees.computed_":"_one.whatItFrees.%GetTypeOf("lostByPart")) }
	Do $$$AssertEquals($ListToString(got), "3:2026-12-13T00:00:00:0:null,4:2026-12-04T00:00:00:0:null,2::0:null,1:2026-12-11T00:00:00:0:null", "past its promised date first, then past its expected date, then the one with no expected date, then by expected date")
}

/// Asserts the shipments of an answer: in the order <var>order</var> gives, each expected not stock, with its lines,
/// its dates, its effect (the reference's six counts) and its supplier's record (board.json's).
Method AssertInbound(inbound As %DynamicArray, ByRef order, extras As %DynamicObject, board As %DynamicObject, name As %String)
{
	Set got = "", iter = inbound.%GetIterator()
	While iter.%GetNext(.key, .one) { Set got = got_$ListBuild(one.shipmentId) }
	Do $$$AssertEquals($ListToString(got), $ListToString(order), name_": the shipments, past the promised date first, then past the expected date, then by expected date")
	Set iter = extras.effects.%GetIterator()
	While iter.%GetNext(.key, .one) { Set effect(one.shipmentId) = one }
	Set iter = board.suppliers.%GetIterator()
	While iter.%GetNext(.key, .one) { Set supplier(one.supplierId) = one }
	Set iter = inbound.%GetIterator()
	While iter.%GetNext(.key, .one) {
		Set id = one.shipmentId, ref = order(id)
		Do $$$AssertEquals(one.factId, "shipment:"_id, id_": its fact id")
		Do $$$AssertEquals(one.label_" "_one.status, "expected_not_stock Shipped", id_": expected, not stock")
		Do $$$AssertEquals(one.pastCommitted_" "_one.pastEta, ref.pastCommitted_" "_ref.pastEta, id_": past its promised and its expected date")
		Do $$$AssertEquals(one.eta_" "_one.committed, ..Supplied(ref.eta)_" "_..Supplied(ref.committed), id_": expected and promised dates")
		Do $$$AssertEquals(one.supplierId, ref.supplierId, id_": supplier")
		Kill lines
		Set each = ref.lines.%GetIterator()
		While each.%GetNext(.k, .line) { Set lines(line.part) = $Get(lines(line.part)) + line.qty }
		Set each = one.lines.%GetIterator()
		While each.%GetNext(.k, .line) {
			If $Data(lines(line.partId)) Do $$$AssertEquals(line.quantity, lines(line.partId), id_": "_line.partId_" on board")
		}
		Set frees = one.whatItFrees, want = $Get(effect(id))
		If '$$$AssertTrue($IsObject(want), id_": the reference holds its effect") Continue
		Do $$$AssertEquals(frees.computed, 1, id_": its effect is calculated")
		Set a = "", b = ""
		For field = "ordersGained", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets" { Set a = a_" "_frees.%Get(field), b = b_" "_want.%Get(field) }
		Do $$$AssertEquals(a, b, id_": gained, lost and net, orders and baskets")
		Do $$$AssertEquals(frees.basis, "verified_receipt_with_expiry", id_": its basis")
		Set record = one.supplierRecord, ref = $Get(supplier(one.supplierId))
		If '$$$AssertTrue($IsObject(ref), id_": board.json holds its supplier") Continue
		Do $$$AssertEquals(record.supplierName, ref.supplier, id_": the supplier's name")
		Do $$$AssertEquals(record.delivered, ref.delivered, id_": delivered")
		Do $$$AssertEquals(record.onTimeRequested.numerator_" "_record.onTimeRequested.denominator_" "_record.onTimeRequested.tenths, ref.onTimeVsRequested_" "_ref.delivered_" "_$Number(ref.pctVsRequested * 10, 0), id_": on time against the date we asked, in tenths")
		Do $$$AssertEquals(record.onTimeCommitted.numerator_" "_record.onTimeCommitted.denominator_" "_record.onTimeCommitted.tenths, ref.onTimeVsCommitted_" "_ref.delivered_" "_$Number(ref.pctVsCommitted * 10, 0), id_": on time against the promised date, in tenths")
	}
}

/// Asserts that every fact id <var>answer</var> carries, and every one the page derives by type and key, is a fact of
/// the engine's bundle of the order.
Method AssertFactIds(answer As %DynamicObject, orderId As %String)
{
	Set bundle = ##class(Contrast.Engine).Bundle("base", ..Generation(), "order", orderId, ..NoEpisode())
	Set facts = ##class(Contrast.Evidence).Facts(bundle)
	Set ids = $ListBuild(answer.order.factId)
	Set iter = answer.lines.%GetIterator()
	While iter.%GetNext(.key, .line) { Set ids = ids_$ListBuild(line.factId) }
	Set iter = answer.parts.%GetIterator()
	While iter.%GetNext(.key, .part) {
		Set ids = ids_$ListBuild(part.factId)
		Set each = part.lots.%GetIterator()
		While each.%GetNext(.k, .lot) {
			Set ids = ids_$ListBuild("lot:"_lot.lotId)
			If (lot.status '= "candidate") && (lot.status '= "picked") Set ids = ids_$ListBuild("skip:"_orderId_"/"_lot.lotId)
		}
	}
	Set iter = answer.inbound.%GetIterator()
	While iter.%GetNext(.key, .shipment) {
		Set ids = ids_$ListBuild(shipment.factId, "effect:"_shipment.shipmentId, "supplier:"_shipment.supplierId_"/requested", "supplier:"_shipment.supplierId_"/committed")
	}
	Set iter = answer.rulesInForce.factIds.%GetIterator()
	While iter.%GetNext(.key, .id) { Set ids = ids_$ListBuild(id) }
	Set missing = ""
	For i = 1:1:$ListLength(ids) { If '$IsObject(facts.%Get($List(ids, i))) Set missing = missing_$ListBuild($List(ids, i)) }
	Do $$$AssertEquals($ListToString(missing), "", "every fact id of the answer ("_$ListLength(ids)_") is a fact of the bundle")
}

/// The answer of <code>GET</code> <var>path</var> through the gateway, asserting a 200 with a JSON body. Returns
/// whether it came, with the body as an object and as text.
Method Route(path As %String, Output answer As %DynamicObject, Output text As %String) As %Boolean
{
	Set answer = ""
	Set sc = ##class(Contrast.Test.Board).Http(path, "", .status, .headers, .text)
	If '$$$AssertStatusOK(sc, "GET "_path) Quit 0
	If '$$$AssertEquals(status, 200, "GET "_path_": the status") Do $$$LogMessage($Extract(text, 1, 300)) Quit 0
	Try { Set answer = ##class(%DynamicObject).%FromJSON(text) } Catch { Set answer = "" }
	Quit $$$AssertTrue($IsObject(answer), "GET "_path_" answers JSON")
}

/// The shipment ids of <var>shipments</var> (board.json's <code>inbound</code> records) in the order the engine
/// calculates their effects in: past the promised date first, then by the promised date (the day only; none last),
/// then by shipment id.
ClassMethod EffectOrder(shipments As %DynamicArray) As %List
{
	Set iter = shipments.%GetIterator()
	While iter.%GetNext(.key, .one) {
		Set sorted('one.pastCommitted, $Select(one.committed = "": "b", 1: "a "_$Extract(one.committed, 1, 10)), " "_one.shipment) = ""
	}
	Set order = "", a = ""
	For { Set a = $Order(sorted(a)) Quit:a=""
		Set b = "" For { Set b = $Order(sorted(a, b)) Quit:b=""
			Set c = "" For { Set c = $Order(sorted(a, b, c)) Quit:c=""  Set order = order_$ListBuild($Extract(c, 2, *)) } } }
	Quit order
}

/// The order answer of <var>orderId</var> in the base workspace, asserting it came.
Method Order(orderId As %String, Output answer As %DynamicObject) As %Boolean
{
	Set sc = ##class(Contrast.Evidence).OrderEvidence("base", ..Generation(), orderId, .answer)
	If '$$$AssertStatusOK(sc, "the order answer of "_orderId) Quit 0
	Quit $$$AssertTrue($IsObject(answer), "an answer for "_orderId)
}

/// The shipment ids of <var>shipments</var> (the reference's <code>inboundForBlockers</code>) in the API's order, as a
/// list, with each record as <var>order(shipmentId)</var>.
ClassMethod InboundOrder(shipments As %DynamicArray, Output order)
{
	Kill order
	Set iter = shipments.%GetIterator()
	While iter.%GetNext(.key, .one) {
		Set sorted('one.pastCommitted, 'one.pastEta, " "_one.eta, one.shipment) = one
	}
	Set order = "", a = ""
	For { Set a = $Order(sorted(a)) Quit:a=""
		Set b = "" For { Set b = $Order(sorted(a, b)) Quit:b=""
			Set c = "" For { Set c = $Order(sorted(a, b, c)) Quit:c=""
				Set d = "" For { Set d = $Order(sorted(a, b, c, d), 1, one) Quit:d=""  Set order = order_$ListBuild(d), order(d) = one } } } }
}

/// The items of <var>parts</var> by part id, as <var>got(partId)</var>.
ClassMethod ByPart(parts As %DynamicArray, Output got)
{
	Kill got
	Set iter = parts.%GetIterator()
	While iter.%GetNext(.key, .part) { Set got(part.partId) = part }
}

/// The order of board.json whose id starts with <var>prefix</var>, or "".
ClassMethod BoardOrder(board As %DynamicObject, prefix As %String) As %DynamicObject
{
	Set found = "", iter = board.orders.%GetIterator()
	While iter.%GetNext(.key, .one) { If $Extract(one.id, 1, $Length(prefix)) = prefix Set found = one Quit }
	Quit found
}

/// A reference cause in the API's words.
ClassMethod Cause(cause As %String) As %String
{
	Quit $Case(cause, "takenByEarlierOrders": "taken_by_earlier_orders", "noFreeStock": "no_free_stock", "shelfLife": "shelf_life", : cause)
}

/// The part ids of a <code>lostByPart</code> list with their counts, in its order.
ClassMethod Parts(list As %DynamicArray) As %String
{
	If '$IsObject(list) Quit ""
	Set out = "", iter = list.%GetIterator()
	While iter.%GetNext(.key, .entry) { Set out = out_$ListBuild(entry.partId_" "_entry.orders_" "_entry.baskets) }
	Quit $ListToString(out)
}

/// <var>list</var> sorted.
ClassMethod Sorted(list As %List) As %List
{
	For i = 1:1:$ListLength(list) Set sorted($List(list, i)) = ""
	Set out = "", item = ""
	For { Set item = $Order(sorted(item)) Quit:item=""  Set out = out_$ListBuild(item) }
	Quit out
}

/// The error code of a status made by <code>Contrast.Engine.Error</code>, with its details; "" for an OK status.
ClassMethod Code(sc As %Status, Output details As %DynamicObject) As %String
{
	Set details = ""
	If $$$ISOK(sc) Quit ""
	Quit ##class(Contrast.Engine).ErrorCode(sc, .details)
}

/// The context an order's or a part's bundle is asked with.
ClassMethod NoEpisode() As %DynamicObject
{
	Set context = {}
	Do context.%Set("episodeId", "", "null"), context.%Set("episodeState", "", "null")
	Quit context
}

/// The base workspace's generation.
ClassMethod Generation() As %Integer
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	Quit $Select($IsObject(row): row.generation, 1: "")
}

/// The base workspace's current plan id.
ClassMethod Plan() As %String
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	Quit $Select($IsObject(row): row.currentPlanId, 1: "")
}

/// A rule setting of the base workspace's row.
ClassMethod Setting(name As %String) As %String
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	Quit $Select($IsObject(row): $Property(row, name), 1: "")
}

/// The demonstration order's id, read from the reference.
ClassMethod Lakeview() As %String
{
	Set extras = ..Reference("extras.json")
	Quit $Select($IsObject(extras): extras.demonstrationOrder.orderId, 1: "")
}

/// The state of the base workspace's episode of <var>partId</var> that is not resolved, or "".
ClassMethod EpisodeState(partId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state FROM Contrast_Data.ShortageEpisode WHERE workspaceId = 'base' AND generation = ? AND partId = ? AND state <> 'resolved'", ..Generation(), partId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// "id state" of the base workspace's episode of <var>partId</var> that is not resolved, or "".
ClassMethod EpisodeOf(partId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, state FROM Contrast_Data.ShortageEpisode WHERE workspaceId = 'base' AND generation = ? AND partId = ? AND state <> 'resolved'", ..Generation(), partId)
	Quit $Select(rs.%Next(): rs.%GetData(1)_" "_rs.%GetData(2), 1: "")
}

/// The product's own name of <var>partId</var>, "" when it has none.
ClassMethod ProductName(partId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Product WHERE uid = ?", partId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// A reference date-time (<code>YYYY-MM-DD hh:mm:ss</code>) in the API's form.
ClassMethod Supplied(value As %String) As %String
{
	Quit ##class(Contrast.Evidence).Supplied(value)
}

/// <var>object</var> as JSON text.
ClassMethod Json(object As %DynamicAbstractObject) As %String
{
	Quit $Select($IsObject(object): object.%ToJSON(), 1: "")
}

/// The keys of <var>object</var>, in order, joined by commas.
ClassMethod Keys(object As %DynamicObject) As %String
{
	If '$IsObject(object) Quit ""
	Set keys = "", iter = object.%GetIterator()
	While iter.%GetNext(.key) { Set keys = keys_$ListBuild(key) }
	Quit $ListToString(keys)
}

/// The items of <var>array</var> joined by commas.
ClassMethod Joined(array As %DynamicArray) As %String
{
	If '$IsObject(array) Quit ""
	Set out = "", iter = array.%GetIterator()
	While iter.%GetNext(.key, .value) { Set out = out_$ListBuild(value) }
	Quit $ListToString(out)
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

}
