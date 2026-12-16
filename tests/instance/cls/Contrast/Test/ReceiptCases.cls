/// Instance tests of the dock receipt's harder cases, through the gateway as the page calls the routes
/// <code>POST /receipts/preview</code> and <code>POST /receipts</code>: dates that suit few or none of the waiting orders
/// (AC-77), a date too short after the release of the orders due now (AC-78), the late shipment's three lines (AC-79), and a
/// receipt that is repeat-safe and serialised (AC-82).
/// <p>They run with <code>CONTRAST_TEST_MODE</code> 1 and change the base workspace, and run in any order on one
/// instance: each method makes the state it needs through the routes. A method that needs the Friday as a fresh install
/// leaves it (F1: nothing released, nothing received) resets the workspace when it is not; the method that needs the
/// release of the 94 orders due now (F2) resets when anything was received or another release made, then makes that
/// release as the guide's sixth step does. The figures asserted are those of the reference's receipt scenarios, written
/// here as numbers for each reading of the shelf life's last day: the default's, too_soon, as in
/// <code>tests/reference/receipts.json</code>, and those of an instance started with
/// <code>CONTRAST_SHELF_LIFE_LAST_DAY=counts</code>, as <code>allocation.py --last-day counts</code> gives them. No
/// method asserts a refusal's message or the time a record took.</p>
/// <p>The hand-off worker's production item is held while the tests run, so no hand-off is delivered in the background
/// between a test's two counts of the workspace's rows.</p>
Class Contrast.Test.ReceiptCases Extends %UnitTest.TestCase
{

/// 1 when <method>OnBeforeAllTests</method> disabled the worker's production item, so it is enabled again afterwards.
Property WorkerHeld As %Boolean [ InitialExpression = 0 ];

/// The workspace the tests work on: the base workspace, which the scenario friday names.
Parameter WS = "base";

/// The guide's shipment: Prairie Crunch Snacks, 117 packs of candy canes, expected on the planning date.
Parameter GUIDE = "a91f55ee-528e-43a5-9dfc-97b445ea05e6";

/// The late shipment: Cocoa Ridge Chocolatiers, candy canes, gingerbread cookies and a third ingredient.
Parameter LATE = "d9882c88-e199-4d8b-a7c6-42243814230c";

/// The seconds another process holds the workspace lock while two records are sent at once.
Parameter PAUSE = 3;

/// The seconds a record may wait for the workspace lock while two are sent at once: room for the pause and for the
/// first record's own time under the lock.
Parameter LOCKWAIT = 30;

/// The seconds allowed between the instance's clock as two processes read it and the time an answer takes to reach the
/// caller, when the order of two moments is asserted.
Parameter MARGIN = 0.5;

/// Whether this instance reads the shelf life's last day as counts (a lot expiring on it may ship), the other reading
/// of the start's default too_soon.
ClassMethod LastDayCounts() As %Boolean
{
	Quit ##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY") = "counts"
}

/// AC-77: dates that suit few or none of the waiting orders, on the untouched Friday. Packs of the guide's shipment
/// expiring 2026-12-31, a day before the earliest boundary, suit none of the 249 orders waiting for candy canes: nothing
/// is gained, nothing lost, the board is as it is (173 ready, 139 short, 192 whose stock expires too soon; 178, 144 and
/// 182 when the last day counts) and candy canes stay short for all 249, the 3 due now among them. Expiring on the
/// first day that suits the orders due now (2027-01-02; 2027-01-01, the boundary itself, when the last day counts) they
/// suit only those 3, which take 78 of the packs; yet 39 orders become ready, since the orders ahead switch to the packs
/// that expire first and leave the stock that keeps longer for 36 later ones. Neither preview stores anything: no
/// receipt, plan, key or cache row, and the revision and the plan are as they were.
Method TestPreviewShortDates()
{
	If '..InTestMode() || '..Friday() Quit
	Do ..Settle()
	If '$$$AssertTrue(##class(Contrast.Test.Packs).AheadEnded(), "the packs of the current plan were worked out before the test") Quit
	Set before = ##class(Contrast.Test.Release).Snapshot(), effects = ..EffectNodes(), keys = ..StoredKeys()
	Set planId = ..Ws("currentPlanId"), seq = $Get(^Contrast.Seq(..#WS, ..Ws("generation"), "rc"))

	// 2026-12-31: suits none.
	Set status = ..Http("POST", "/receipts/preview", ..Guide("2026-12-31"), , , .answer)
	If '$$$AssertEquals(status, 200, "the preview of 2026-12-31 answers 200 ("_..Text(answer)_")") Quit
	Do $$$AssertEquals(answer.basis.planId, planId, "2026-12-31: it ran on the plan in force")
	Do $$$AssertEquals(answer.lines.%Size(), 1, "2026-12-31: one line")
	Set line = answer.lines.%Get(0)
	Do $$$AssertEquals(line.partId_" "_line.quantity_" "_line.shipped_" "_line.expiryDate, "PART001 117 117 2026-12-31", "2026-12-31: the line's part, quantity, shipped quantity and date")
	Do $$$AssertEquals(..Suits(line), "0 of 249, due now 0 of 3", "2026-12-31: the date suits none of the 249 waiting orders")
	Do $$$AssertEquals(line.gainedUsingLot_" "_line.unitsPicked, "0 0", "2026-12-31: no order takes these packs, none are picked")
	Do $$$AssertEquals(line.earliestBoundary_" "_line.everyOrderFrom_" "_line.expiredOnArrival, "2027-01-01 2027-02-15 0", "2026-12-31: the two boundaries; in date on arrival")
	Set change = answer.change
	Do $$$AssertEquals(..Counts(change), "gained 0 (0), lost 0 (0), net 0 (0), due now 0", "2026-12-31: nothing gained, nothing lost")
	Do $$$AssertEquals(change.otherChanges.shortToNoLastingStock_" "_change.otherChanges.noLastingStockToShort, "0 0", "2026-12-31: no other order changes state")
	Do $$$AssertEquals(change.gained.total_" "_change.lost.total, "0 0", "2026-12-31: both lists empty")
	Set counts = ..LastDayCounts()
	Do $$$AssertEquals(..After(change.after), $Select(counts: "ready 178 (241), short 144 (314), no lasting stock 182 (361)", 1: "ready 173 (231), short 139 (305), no lasting stock 192 (380)")_", released 0 (0); due now 97: ready 94, released 0, short 3", "2026-12-31: the board after it is the board now")
	Do $$$AssertEquals(..Shortages(change.shortages.continuing), "PART001 249 3", "2026-12-31: candy canes stay short for 249 orders, 3 due now")
	Do $$$AssertEquals(change.shortages.opened.%Size()_" "_change.shortages.closed.%Size(), "0 0", "2026-12-31: no shortage opens or closes")

	// The first day that suits only the 3 due now: the boundary when the last day counts, the day after it otherwise.
	Set day = $Select(counts: "2027-01-01", 1: "2027-01-02")
	Set status = ..Http("POST", "/receipts/preview", ..Guide(day), , , .answer)
	If '$$$AssertEquals(status, 200, "the preview of "_day_" answers 200 ("_..Text(answer)_")") Quit
	Do $$$AssertEquals(answer.basis.planId, planId, day_": it ran on the plan in force")
	Set line = answer.lines.%Get(0)
	Do $$$AssertEquals(..Suits(line), "3 of 249, due now 3 of 3", day_": the date suits only the 3 waiting orders due now")
	Do $$$AssertEquals(line.gainedUsingLot_" "_line.unitsPicked, "3 78", day_": 3 orders gained take these packs, 78 picked")
	Set change = answer.change
	Do $$$AssertEquals(..Counts(change), "gained 39 (79), lost 0 (0), net 39 (79), due now 3", day_": 39 orders gained (79 baskets), the 3 due now among them, none lost")
	Do $$$AssertEquals(..Groups(change.gainedByDueGroup), "overdue 0, today 3, next_7_days 36, later 0, total 39", day_": the gained by due group")
	Do $$$AssertEquals(change.gained.total_" "_change.gained.orders.%Size()_" "_change.gained.more, "39 39 0", day_": the gained list: 39, all listed")
	Do $$$AssertEquals(..Positions(change.gained, 3), "92,93,95", day_": the 3 due now come first: positions 92, 93 and 95")
	Do $$$AssertEquals(..After(change.after), $Select(counts: "ready 217 (320), short 105 (235), no lasting stock 182 (361)", 1: "ready 212 (310), short 100 (226), no lasting stock 192 (380)")_", released 0 (0); due now 97: ready 97, released 0, short 0", day_": the board after it")
	Do $$$AssertEquals(..Shortages(change.shortages.continuing), "PART001 210 0", day_": candy canes stay short for 210 orders, none due now")
	Do $$$AssertEquals(change.shortages.opened.%Size()_" "_change.shortages.closed.%Size(), "0 0", day_": no shortage opens or closes")

	// Nothing stored by either preview.
	Do ..AssertUnchanged(before, "the two previews")
	Do $$$AssertEquals(..EffectNodes(), effects, "the previews left the effect cache as it was")
	Do $$$AssertEquals(..StoredKeys(), keys, "the previews stored no answer for a key")
	Do $$$AssertEquals($Get(^Contrast.Seq(..#WS, ..Ws("generation"), "rc")), seq, "no receipt number was taken")
	Do $$$AssertEquals(..Count("Receipt"), 0, "no receipt")
}

/// AC-78: after the release of the 94 orders due now (F2), packs of the guide's shipment expiring 2026-12-31. They are in
/// date on the planning date but suit no order, and they are the only candy canes not yet reserved, so the preview says
/// that nothing is gained or lost, that the 139 short orders would have stock that expires too soon instead, and that
/// the candy canes' shortage closes: 79 ready, none short, 331 whose stock expires too soon, 94 released (144 short
/// orders, and 84 ready and 326 whose stock expires too soon, when the last day counts). Recorded with the
/// preview's plan, the change is the preview's, the plan's lines are in the states it said, and the candy canes' shortage
/// episode of the generation is resolved by the receipt's plan, with its audit; no shortage stays open.
Method TestTooShortAfterRelease()
{
	If '..InTestMode() || '..AfterRelease() Quit
	Set generation = ..Ws("generation"), episode = "se-"_generation_"-PART001-1"
	Set was = ..EpisodeState(episode)
	Do $$$AssertTrue((was '= "") && (was '= "resolved"), "the candy canes' shortage is open before the receipt ("_was_")")

	Set status = ..Http("POST", "/receipts/preview", ..Guide("2026-12-31"), , , .preview)
	If '$$$AssertEquals(status, 200, "the preview answers 200 ("_..Text(preview)_")") Quit
	Set line = preview.lines.%Get(0)
	Do $$$AssertEquals(..Suits(line), "0 of 249, due now 0 of 3", "the date suits none of the 249 waiting orders")
	Do $$$AssertEquals(line.gainedUsingLot_" "_line.unitsPicked, "0 0", "no order takes these packs, none are picked")
	Set change = preview.change
	Do $$$AssertEquals(..Counts(change), "gained 0 (0), lost 0 (0), net 0 (0), due now 0", "nothing gained, nothing lost")
	Set counts = ..LastDayCounts(), short = $Select(counts: 144, 1: 139)
	Do $$$AssertEquals(change.otherChanges.shortToNoLastingStock_" "_change.otherChanges.noLastingStockToShort, short_" 0", short_" short orders would have stock that expires too soon")
	Do $$$AssertEquals(..After(change.after), $Select(counts: "ready 84 (125), short 0 (0), no lasting stock 326 (675)", 1: "ready 79 (115), short 0 (0), no lasting stock 331 (685)")_", released 94 (116); due now 97: ready 0, released 94, short 0", "the board after it: none short")
	Do $$$AssertEquals(change.shortages.continuing.%Size()_" "_change.shortages.opened.%Size(), "0 0", "no shortage goes on or opens")
	Do $$$AssertEquals(..Parts(change.shortages.closed), "PART001", "the candy canes' shortage closes")
	Do $$$AssertTrue(..Named(change.shortages.closed, "partName"), "the closed shortage carries its part's name")

	Set status = ..Http("POST", "/receipts", ..Guide("2026-12-31", preview.basis.planId), ##class(Contrast.Test.Release).NewKey(), , .answer)
	If '$$$AssertEquals(status, 201, "the record answers 201 ("_..Text(answer)_")") Quit
	Do $$$AssertEquals(..Canonical(answer.change), ..Canonical(preview.change), "the change is the preview's")
	Set planId = ..Ws("currentPlanId")
	Do $$$AssertEquals(answer.planId_" "_answer.previousPlanId, planId_" "_preview.basis.planId, "planId is the plan now in force, previousPlanId the preview's")
	Do ..AssertAfter(preview.basis.planId, planId, change)
	Do $$$AssertEquals(..Value("SELECT %EXACT(state)||' '||ISNULL(resolvedPlanId, '') FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND id = ?", ..#WS, episode), "resolved "_planId, episode_" is resolved by the receipt's plan")
	Do $$$AssertEquals(##class(Contrast.Test.Release).Audits("shortage_resolved", episode), 1, "one shortage_resolved for "_episode)
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND state <> 'resolved'", ..#WS, generation), 0, "no shortage stays open")
}

/// AC-79: the late shipment's three lines on the untouched Friday, with the dates of the Monday scenario: candy canes 440
/// expiring 2028-12-31, and its two other lines, 370 and 60, both expiring 2027-03-31. The preview: 104 orders (225
/// baskets) gained, the 3 due now first; 9 (15) lost, all short of gingerbread cookies and all due later, at positions
/// 250, 251, 254, 255, 257, 261, 273, 281 and 287; net 95 (210); 268 ready after it; the candy canes' shortage closes and
/// gingerbread cookies' opens, for 95 orders, none due now. When the last day counts: 113 (240) gained, 10 (16) lost at
/// positions 255, 257, 261, 273, 281, 287, 302, 305, 306 and 313, net 103 (224), 281 ready after it, and two shortages
/// open, gingerbread cookies for 93 orders and dark chocolate Santas for 2. Each line's date suits every order waiting
/// for its part; of the candy canes the plan picks 229 (244 when the last day counts), of the other two none. Recorded
/// with the preview's plan: the change is the preview's, the plan's lines are in the states it said, the candy canes'
/// episode is resolved, and each part newly short has an open episode.
Method TestLateShipment()
{
	If '..InTestMode() || '..Friday() Quit
	Set generation = ..Ws("generation")
	Set status = ..Http("POST", "/receipts/preview", ..Late(), , , .preview)
	If '$$$AssertEquals(status, 200, "the preview answers 200 ("_..Text(preview)_")") Quit
	Do $$$AssertEquals(preview.shipment.shipmentId, ..#LATE, "the late shipment")
	Set got = ""
	Set iter = preview.lines.%GetIterator()
	While iter.%GetNext(, .line) {
		Set got = got_$Select(got = "": "", 1: "; ")_line.partId_" "_line.quantity_" "_line.expiryDate_": "_..Suits(line)_", gained using it "_line.gainedUsingLot_", picked "_line.unitsPicked
	}
	Set counts = ..LastDayCounts()
	Set want = "PART001 440 2028-12-31: 249 of 249, due now 3 of 3, gained using it "_$Select(counts: "113, picked 244", 1: "104, picked 229")
	Set want = want_"; PART002 370 2027-03-31: "_$Select(counts: "59 of 59", 1: "62 of 62")_", due now 0 of 0, gained using it 0, picked 0"
	Set want = want_"; PART015 60 2027-03-31: "_$Select(counts: "54 of 54", 1: "61 of 61")_", due now 0 of 0, gained using it 0, picked 0"
	Do $$$AssertEquals(got, want, "each line suits every order waiting for its part; the plan picks "_$Select(counts: 244, 1: 229)_" candy canes and none of the rest")
	Do $$$AssertTrue(..Named(preview.lines, "partName"), "every line carries its part's name")

	Set change = preview.change
	Set want = $Select(counts: "gained 113 (240), lost 10 (16), net 103 (224)", 1: "gained 104 (225), lost 9 (15), net 95 (210)")
	Do $$$AssertEquals(..Counts(change), want_", due now 3", want_", the 3 due now among the gained")
	Do $$$AssertEquals(..Positions(change.gained, 3), "92,93,95", "the 3 due now come first: positions 92, 93 and 95")
	Do $$$AssertEquals(change.gained.total_" "_change.gained.orders.%Size()_" "_change.gained.more, $Select(counts: "113 50 63", 1: "104 50 54"), "the gained list: 50 listed, the rest counted")
	Set lost = $Select(counts: 10, 1: 9)
	Do $$$AssertEquals(..Positions(change.lost, 50), $Select(counts: "255,257,261,273,281,287,302,305,306,313", 1: "250,251,254,255,257,261,273,281,287"), "the "_lost_" lost, by queue position")
	Do $$$AssertEquals(change.lost.total_" "_change.lost.more, lost_" 0", "the lost list: "_lost_", all listed")
	Do $$$AssertEquals(..Groups(change.lostByDueGroup), "overdue 0, today 0, next_7_days 0, later "_lost_", total "_lost, "every order lost is due later")
	Set byPart = ""
	Set iter = change.lostByPart.%GetIterator()
	While iter.%GetNext(, .part) { Set byPart = byPart_$Select(byPart = "": "", 1: "; ")_part.partId_" "_part.orders_" ("_part.baskets_")" }
	Do $$$AssertEquals(byPart, $Select(counts: "PART004 10 (16)", 1: "PART004 9 (15)"), "the "_lost_" lost are short of gingerbread cookies")
	Do $$$AssertTrue(..Named(change.lostByPart, "partName"), "the part lost by carries its name")
	Set shortOf = 1
	Set iter = change.lost.orders.%GetIterator()
	While iter.%GetNext(, .order) {
		If (order.shortOf.%Size() '= 1) || (order.shortOf.%Get(0).partId '= "PART004") Set shortOf = 0
	}
	Do $$$AssertTrue(shortOf, "each order lost is short of gingerbread cookies only")
	Do $$$AssertEquals(..After(change.after), $Select(counts: "ready 281 (465), short 41 (90), no lasting stock 182 (361)", 1: "ready 268 (441), short 44 (95), no lasting stock 192 (380)")_", released 0 (0); due now 97: ready 97, released 0, short 0", "the board after it, every order due now ready")
	Do $$$AssertEquals(change.shortages.continuing.%Size(), 0, "no shortage goes on")
	Set opened = $Select(counts: "PART004 93 0; PART008 2 0", 1: "PART004 95 0")
	Do $$$AssertEquals(..Shortages(change.shortages.opened), opened, "gingerbread cookies short, and dark chocolate Santas only when the last day counts, none due now: "_opened)
	Do $$$AssertEquals(..Parts(change.shortages.closed), "PART001", "the candy canes' shortage closes")

	Set status = ..Http("POST", "/receipts", ..Late(preview.basis.planId), ##class(Contrast.Test.Release).NewKey(), , .answer)
	If '$$$AssertEquals(status, 201, "the record answers 201 ("_..Text(answer)_")") Quit
	Do $$$AssertEquals(..Canonical(answer.change), ..Canonical(preview.change), "the change is the preview's")
	Do $$$AssertEquals(answer.receipt.lines.%Size(), 3, "the receipt holds the three lines")
	Set planId = ..Ws("currentPlanId")
	Do ..AssertAfter(preview.basis.planId, planId, change)
	Set episode = "se-"_generation_"-PART001-1"
	Do $$$AssertEquals(..EpisodeState(episode), "resolved", episode_" is resolved")
	For part = "PART004", $Select(counts: "PART008", 1: "") {
		If part = "" Continue
		Set open = ..Value("SELECT COUNT(*) FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND partId = ? AND state <> 'resolved'", ..#WS, generation, part)
		Do $$$AssertEquals(open, 1, part_" has one open shortage episode")
	}
}

/// AC-82, repeat-safe: the same key and the same body sent twice at once, while another process holds the workspace lock,
/// then once more. One receipt is recorded: one answer is the first, the other is the stored answer, marked
/// <code>Idempotency-Replayed: true</code>, byte for byte the same; the revision moves once, one
/// <code>receipt_recorded</code> is written and one answer is stored for the key. Sent again afterwards, the same.
Method TestTwice()
{
	If '..InTestMode() || '..Friday() Quit
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_LOCK_WAIT_SECONDS")
	Kill ^IRIS.Temp.ContrastCasesTest("job")
	Try {
		Set generation = ..Ws("generation"), revision = ..Ws("revision"), recorded = ##class(Contrast.Test.Release).Audits("receipt_recorded")
		Set status = ..Http("POST", "/receipts/preview", ..Guide("2028-12-31"), , , .preview)
		If '$$$AssertEquals(status, 200, "the preview answers 200 ("_..Text(preview)_")") Quit
		Set body = ..Guide("2028-12-31", preview.basis.planId).%ToJSON(), key = ##class(Contrast.Test.Release).NewKey()
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", ..#LOCKWAIT)
		If '$$$AssertStatusOK(##class(Contrast.Workspace).TestPause(..#WS, ..#PAUSE), "another process holds the workspace lock") Quit
		Job ##class(Contrast.Test.ReceiptCases).RecordJob(body, key, "a")
		Job ##class(Contrast.Test.ReceiptCases).RecordJob(body, key, "b")
		If '..Answers(.a, .b) Quit
		Do $$$LogMessage("the two answers: "_$List(a, 1)_" replayed '"_$List(a, 3)_"', "_$List(b, 1)_" replayed '"_$List(b, 3)_"'")
		Do $$$AssertEquals($List(a, 1)_" "_$List(b, 1), "201 201", "both answer 201")
		Set marks = $Select($List(a, 3) = "true": $List(b, 3)_","_$List(a, 3), 1: $List(a, 3)_","_$List(b, 3))
		Do $$$AssertEquals(marks, ",true", "one is the first answer, the other is marked Idempotency-Replayed: true")
		Do $$$AssertEquals($List(b, 2), $List(a, 2), "the two bodies are the same, byte for byte")
		Set answer = ##class(Contrast.Test.Release).Json($List(a, 2))
		Set receiptId = $Select($IsObject(answer) && $IsObject(answer.receipt): answer.receipt.receiptId, 1: "")
		Do $$$AssertNotEquals(receiptId, "", "the answer names the receipt")
		Do $$$AssertEquals(..Count("Receipt"), 1, "one receipt in the generation")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ? AND shipmentId = ?", ..#WS, generation, ..#GUIDE), 1, "one receipt of the shipment")
		Do $$$AssertEquals(..Ws("revision"), revision + 1, "the revision moved once")
		Do $$$AssertEquals(##class(Contrast.Test.Release).Audits("receipt_recorded"), recorded + 1, "one receipt_recorded")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.RequestKey WHERE workspaceId = ? AND ""key"" = ?", ..#WS, key), 1, "one answer stored for the key")

		// Once more, the answer lost after the commit: the stored answer again.
		Set status = ..Http("POST", "/receipts", body, key, , , .headers, .text)
		Do $$$AssertEquals(status, 201, "the same key and body once more answer 201")
		Do $$$AssertEquals($Get(headers("IDEMPOTENCY-REPLAYED")), "true", "marked Idempotency-Replayed: true")
		Do $$$AssertEquals(text, $List(a, 2), "the stored answer, byte for byte")
		Do $$$AssertEquals(..Count("Receipt")_" "_..Ws("revision"), "1 "_(revision + 1), "still one receipt, and the revision as it was after it")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Kill ^IRIS.Temp.ContrastCasesTest("job")
}

/// AC-82, serialised: two shipments recorded at once, each with the plan both were previewed on, while another process
/// holds the workspace lock. Both wait for the lock; the one that takes it first records its receipt and makes a new
/// plan, and the other then answers 409 <code>plan_changed</code> naming that plan. Only one receipt is written, the
/// revision moves once, and nothing is stored for the refused key. The record took the lock no earlier than the pause's
/// end, by its own timing line, and the refused one answered no earlier than the record. The guide's 117 packs are sent
/// first and the late shipment a second later; which takes the lock first is the lock's to decide, and either way is
/// right.
Method TestAtOnce()
{
	If '..InTestMode() || '..Friday() Quit
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_LOCK_WAIT_SECONDS")
	Kill ^IRIS.Temp.ContrastCasesTest("job")
	Try {
		Set generation = ..Ws("generation"), revision = ..Ws("revision"), recorded = ##class(Contrast.Test.Release).Audits("receipt_recorded")
		Set status = ..Http("POST", "/receipts/preview", ..Guide("2028-12-31"), , , .first)
		If '$$$AssertEquals(status, 200, "the guide's shipment is previewed ("_..Text(first)_")") Quit
		Set status = ..Http("POST", "/receipts/preview", ..Late(), , , .second)
		If '$$$AssertEquals(status, 200, "the late shipment is previewed ("_..Text(second)_")") Quit
		Set planId = first.basis.planId
		Do $$$AssertEquals(second.basis.planId, planId, "both previews ran on the plan in force")
		Set keyA = ##class(Contrast.Test.Release).NewKey(), keyB = ##class(Contrast.Test.Release).NewKey()
		Set bodyA = ..Guide("2028-12-31", planId).%ToJSON(), bodyB = ..Late(planId).%ToJSON()
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", ..#LOCKWAIT)
		If '$$$AssertStatusOK(##class(Contrast.Workspace).TestPause(..#WS, ..#PAUSE), "another process holds the workspace lock") Quit
		Set held = ..Now()
		Set cid = "c-cases-at-once-"_$Translate($ZTimeStamp, ",.")
		Job ##class(Contrast.Test.ReceiptCases).RecordJob(bodyA, keyA, "a", cid_"-a")
		Hang 1
		Job ##class(Contrast.Test.ReceiptCases).RecordJob(bodyB, keyB, "b", cid_"-b")
		If '..Answers(.a, .b) Quit
		Set waitedA = $Justify($List(a, 4) - held, 0, 2), waitedB = $Justify($List(b, 4) - held, 0, 2)
		Do $$$LogMessage("the guide's shipment answered "_$List(a, 1)_" after "_waitedA_" s, the late shipment "_$List(b, 1)_" after "_waitedB_" s")
		Do $$$AssertEquals(($List(a, 1) = 201) + ($List(b, 1) = 201), 1, "one record answers 201 ("_$List(a, 1)_", "_$List(b, 1)_")")

		// The waiting itself: the record took the lock only once the pause let it go, and the refused one answered only
		// once the record had let it go. The record's own log line gives its time under the lock, so the second it
		// took the lock is its answer less that time; a record that did not wait would have taken it about a second
		// after the pause began.
		Set winner = $Select($List(a, 1) = 201: a, 1: b), refused = $Select($List(a, 1) = 201: b, 1: a)
		Set line = ..Value("SELECT TOP 1 Text FROM Ens_Util.Log WHERE Text LIKE ? ORDER BY ID DESC", "%""cid"":"""_cid_"-"_$Select($List(a, 1) = 201: "a", 1: "b")_"""%""event"":""receipt_timed""%")
		If $$$AssertNotEquals(line, "", "the record wrote its timing line") {
			Set ms = +$Piece($Piece(line, " recorded in ", 2), " ms", 1), took = $Justify($List(winner, 4) - (ms / 1000) - held, 0, 2)
			Do $$$LogMessage("the record held the lock "_ms_" ms and took it "_took_" s after the pause began")
			Do $$$AssertTrue(took >= (..#PAUSE - ..#MARGIN), "the record took the lock only once the pause of "_..#PAUSE_" s let it go ("_took_" s after it began, "_..#MARGIN_" s allowed for the clock)")
		}
		Set after = $Justify($List(refused, 4) - $List(winner, 4), 0, 2)
		Do $$$AssertTrue(after >= -..#MARGIN, "the refused record answered only once the record had let the lock go ("_after_" s after the record's answer, "_..#MARGIN_" s allowed)")
		Set current = ..Ws("currentPlanId")
		For pair = $ListBuild(a, ..#GUIDE, keyA), $ListBuild(b, ..#LATE, keyB) {
			Set job = $List(pair, 1), shipment = $List(pair, 2), key = $List(pair, 3)
			Set answer = ##class(Contrast.Test.Release).Json($List(job, 2))
			If $List(job, 1) = 201 {
				Do $$$AssertEquals(answer.planId_" "_answer.previousPlanId, current_" "_planId, "the one recorded made the plan now in force from the previewed one")
				Do $$$AssertEquals(answer.receipt.shipmentId, shipment, "its receipt is of its shipment")
			} Else {
				Do ..AssertError($List(job, 1), answer, 409, "plan_changed", "the other record")
				Do $$$AssertEquals($Select($IsObject(answer) && $IsObject(answer.details): answer.details.currentPlanId, 1: ""), current, "plan_changed names the plan the first record made")
				Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ? AND shipmentId = ?", ..#WS, generation, shipment), 0, "the refused shipment has no receipt")
				Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.RequestKey WHERE workspaceId = ? AND ""key"" = ?", ..#WS, key), 0, "nothing is stored for the refused key")
			}
		}
		Do $$$AssertEquals(..Count("Receipt"), 1, "one receipt in the generation")
		Do $$$AssertEquals(..Ws("revision"), revision + 1, "the revision moved once")
		Do $$$AssertEquals(##class(Contrast.Test.Release).Audits("receipt_recorded"), recorded + 1, "one receipt_recorded")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Kill ^IRIS.Temp.ContrastCasesTest("job")
}

/// The record one process of <method>TestTwice</method> or <method>TestAtOnce</method> sends, with <var>cid</var> as
/// its correlation id when given: its status, its body as text, its <code>Idempotency-Replayed</code> header and the
/// second it answered go in a temporary global under <var>slot</var>.
ClassMethod RecordJob(body As %String, key As %String, slot As %String, cid As %String = "")
{
	Set status = "", text = "", replayed = ""
	If cid '= "" Set extra("X-Correlation-Id") = cid
	Try {
		Set status = ..Http("POST", "/receipts", body, key, .extra, , .headers, .text)
		Set replayed = $Get(headers("IDEMPOTENCY-REPLAYED"))
	} Catch ex {
		Set text = ex.DisplayString()
	}
	Set ^IRIS.Temp.ContrastCasesTest("job", slot) = $ListBuild(status, text, replayed, ..Now())
}

/// Waits, at most 90 seconds, for the answers of the two processes started with <method>RecordJob</method>. Returns 1
/// when both answered.
Method Answers(Output a As %List, Output b As %List) As %Boolean
{
	For i = 1:1:900 {
		Quit:$Data(^IRIS.Temp.ContrastCasesTest("job", "a"))&&$Data(^IRIS.Temp.ContrastCasesTest("job", "b"))
		Hang 0.1
	}
	Set a = $Get(^IRIS.Temp.ContrastCasesTest("job", "a")), b = $Get(^IRIS.Temp.ContrastCasesTest("job", "b"))
	Quit $$$AssertTrue((a '= "") && (b '= ""), "both records answered")
}

/// Previews the release of the orders due now and approves it. <var>orders</var> is the count the preview must give.
/// Returns 1 when the release stands.
Method Release(orders As %Integer) As %Boolean
{
	Set status = ..Http("POST", "/releases/preview", {"selection": "due_now"}, , , .preview)
	If '$$$AssertEquals(status, 200, "the release preview answers 200 ("_..Text(preview)_")") Quit 0
	If '$$$AssertEquals(preview.totals.orders, orders, "the release preview holds "_orders_" orders") Quit 0
	Set status = ..Http("POST", "/releases", {"previewToken": (preview.previewToken)}, ##class(Contrast.Test.Release).NewKey(), , .answer)
	Quit $$$AssertEquals(status, 201, "the release answers 201 ("_..Text(answer)_")")
}

/// 1 when the base workspace is the Friday as a fresh install leaves it: nothing released and nothing received in its
/// generation. When it is not, the workspace is reset first.
Method Friday() As %Boolean
{
	If (..Count("Release") = 0) && (..Count("Receipt") = 0) Quit 1
	If '..Reset() Quit 0
	Quit $$$AssertEquals(..Count("Release")_" "_..Count("Receipt"), "0 0", "after the reset nothing is released and nothing received")
}

/// 1 when the base workspace holds the release of the 94 orders due now and nothing else: one release, of 94 orders,
/// and no receipt. When anything else was released or received, the workspace is reset; then the release is made.
Method AfterRelease() As %Boolean
{
	Set generation = ..Ws("generation")
	Set orders = ..Value("SELECT SUM(orderCount) FROM Contrast_Data.Release WHERE workspaceId = ? AND generation = ? AND state = 'released'", ..#WS, generation)
	If (..Count("Receipt") = 0) && (..Count("Release") = 1) && (orders = 94) Quit 1
	If (..Count("Receipt") > 0) || (..Count("Release") > 0) {
		If '..Reset() Quit 0
	}
	Quit ..Release(94)
}

/// Resets the base workspace through its route, then waits up to 30 seconds for the checks the receipt routes ask
/// for, and for <method>Settle</method>. Returns 1 when the reset answered 200.
Method Reset() As %Boolean
{
	Set generation = ..Ws("generation")
	Set extra("X-Contrast-Generation") = generation
	Set status = ..Http("POST", "/workspace/reset", "", ##class(Contrast.Test.Release).NewKey(), .extra, .answer)
	If '$$$AssertEquals(status, 200, "the workspace is reset from generation "_generation_" ("_..Text(answer)_")") Quit 0
	Do ##class(Contrast.Test.Release).Ready("data,python,plan", 30, .failing)
	Do ..Settle()
	Quit 1
}

/// Waits, at most 30 seconds, until the workspace's audit trail has stood still for three seconds, so the work a reset
/// or an earlier change set off is done before a test counts the rows.
ClassMethod Settle()
{
	Set deadline = $ZHorolog + 30, last = -1, still = 0
	While ($ZHorolog < deadline) && (still < 3) {
		Set count = ..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ?", ..#WS)
		Set still = $Select(count = last: still + 1, 1: 0), last = count
		Hang 1
	}
}

/// The new plan's lines against a preview's change: the orders and baskets in each state and the due-now counts are
/// the change's <code>after</code>; every order the change lists as gained is ready in the new plan, every one it lists
/// as lost is not, every other order that was ready before is ready still, and the ready orders are those, plus every
/// order gained (the change lists every order lost on the contest's data, at most 10).
Method AssertAfter(planBefore As %String, planAfter As %String, change As %DynamicObject)
{
	Do ##class(Contrast.Test.Release).Lines(planBefore, .a)
	Do ##class(Contrast.Test.Release).Lines(planAfter, .b)
	Set id = ""
	For {
		Set id = $Order(b(id), 1, line)
		Quit:id=""
		Continue:id="position"
		Set state = $List(line, 2), group = $List(line, 3)
		Set got(state, "orders") = $Get(got(state, "orders")) + 1, got(state, "baskets") = $Get(got(state, "baskets")) + $List(line, 4)
		If (group = "overdue") || (group = "today") Set due(state) = $Get(due(state)) + 1, due = $Get(due) + 1
	}
	Set after = change.after
	For pair = "ready:ready", "short:short", "noLastingStock:no_lasting_stock", "released:released" {
		Set key = $Piece(pair, ":", 1), state = $Piece(pair, ":", 2), counts = after.%Get(key)
		Do $$$AssertEquals(+$Get(got(state, "orders"))_" ("_(+$Get(got(state, "baskets")))_")", counts.orders_" ("_counts.baskets_")", "the plan's "_state_" orders (baskets) are the preview's")
	}
	Set dueNow = after.dueNow
	Do $$$AssertEquals(+$Get(due)_" "_(+$Get(due("ready")))_" "_(+$Get(due("released")))_" "_(+$Get(due("short")))_" "_(+$Get(due("no_lasting_stock"))), dueNow.orders_" "_dueNow.ready_" "_dueNow.released_" "_dueNow.short_" "_dueNow.noLastingStock, "the plan's orders due now by state are the preview's")
	Set gained = 0, lost = 0, kept = 0, wrong = ""
	Set iter = change.gained.orders.%GetIterator()
	While iter.%GetNext(, .order) {
		Set named(order.orderId) = ""
		If $ListGet($Get(b(order.orderId)), 2) = "ready" { Set gained = gained + 1 } Else { Set wrong = order.orderId }
	}
	Set iter = change.lost.orders.%GetIterator()
	While iter.%GetNext(, .order) {
		Set named(order.orderId) = ""
		If $ListGet($Get(b(order.orderId)), 2) '= "ready" { Set lost = lost + 1 } Else { Set wrong = order.orderId }
	}
	Set id = ""
	For {
		Set id = $Order(a(id), 1, line)
		Quit:id=""
		Continue:(id="position")||$Data(named(id))
		If $List(line, 2) '= "ready" Continue
		If $ListGet($Get(b(id)), 2) = "ready" { Set kept = kept + 1 } Else { Set wrong = id }
	}
	Do $$$AssertEquals(gained_" "_lost, change.gained.orders.%Size()_" "_change.lost.orders.%Size(), "every order the change lists is in the state it says in the new plan")
	Do $$$AssertEquals(wrong, "", "no order is in another state than the preview said")
	// kept leaves out the orders lost, which were ready before.
	Do $$$AssertEquals(kept + change.gained.total, +$Get(got("ready", "orders")), "the ready orders are those ready before less those lost ("_kept_"), plus those gained ("_change.gained.total_")")
}

/// An error answer: its status and its code.
Method AssertError(status As %Integer, answer, httpStatus As %Integer, code As %String, what As %String)
{
	Do $$$AssertEquals(status, httpStatus, what_": HTTP "_httpStatus_" ("_..Text(answer)_")")
	Do $$$AssertEquals($Select($IsObject(answer) && (answer.%GetTypeOf("code") = "string"): answer.code, 1: ""), code, what_": "_code)
}

/// Asserts that nothing of the snapshot of <class>Contrast.Test.Release</class> moved since <var>before</var>.
Method AssertUnchanged(before As %List, what As %String)
{
	Set now = ##class(Contrast.Test.Release).Snapshot()
	For i = 1:1:$ListLength(before) {
		Set entry = $List(before, i)
		Do $$$AssertEquals($List($List(now, i), 2), $List(entry, 2), what_" left "_$List(entry, 1)_" as it was")
	}
}

/// The guide's shipment as a receipt's body: 117 packs of candy canes expiring <var>expiry</var>, with
/// <code>basedOnPlanId</code> when <var>planId</var> is given.
ClassMethod Guide(expiry As %String, planId As %String = "") As %DynamicObject
{
	Quit ..Body(..#GUIDE, $ListBuild($ListBuild("PART001", 117, expiry)), planId)
}

/// The late shipment as a receipt's body, its three lines in full with the Monday scenario's dates, with
/// <code>basedOnPlanId</code> when <var>planId</var> is given.
ClassMethod Late(planId As %String = "") As %DynamicObject
{
	Set lines = $ListBuild($ListBuild("PART001", 440, "2028-12-31"), $ListBuild("PART002", 370, "2027-03-31"), $ListBuild("PART015", 60, "2027-03-31"))
	Quit ..Body(..#LATE, lines, planId)
}

/// A receipt's body: <var>shipment</var>, its <var>lines</var> (a list of part, quantity and expiry date), and
/// <code>basedOnPlanId</code> when <var>planId</var> is given.
ClassMethod Body(shipment As %String, lines As %List, planId As %String = "") As %DynamicObject
{
	Set body = {"shipmentId": (shipment)}
	If planId '= "" Do body.%Set("basedOnPlanId", planId)
	Set out = []
	For i = 1:1:$ListLength(lines) {
		Set entry = $List(lines, i)
		Set line = {"partId": ($List(entry, 1)), "expiryDate": ($List(entry, 3))}
		Do line.%Set("quantity", $List(entry, 2), "number")
		Do out.%Push(line)
	}
	Do body.%Set("lines", out)
	Quit body
}

/// A preview line's suit figures as "suited of waiting, due now suited of waiting".
ClassMethod Suits(line As %DynamicObject) As %String
{
	Quit line.suitedOrders_" of "_line.waitingOrders_", due now "_line.suitedDueNow_" of "_line.waitingDueNow
}

/// A change's counts as "gained n (baskets), lost n (baskets), net n (baskets), due now n".
ClassMethod Counts(change As %DynamicObject) As %String
{
	Quit "gained "_change.ordersGained_" ("_change.basketsGained_"), lost "_change.ordersLost_" ("_change.basketsLost_"), net "_change.netOrders_" ("_change.netBaskets_"), due now "_change.gainedDueNow
}

/// A change's <code>after</code> as one line: each state's orders (baskets), then the orders due now by state.
ClassMethod After(after As %DynamicObject) As %String
{
	Set out = ""
	For pair = "ready:ready", "short:short", "noLastingStock:no lasting stock", "released:released" {
		Set counts = after.%Get($Piece(pair, ":", 1))
		Set out = out_$Select(out = "": "", 1: ", ")_$Piece(pair, ":", 2)_" "_counts.orders_" ("_counts.baskets_")"
	}
	Set dueNow = after.dueNow
	Quit out_"; due now "_dueNow.orders_": ready "_dueNow.ready_", released "_dueNow.released_", short "_dueNow.short
}

/// A due-group count as "overdue n, today n, next_7_days n, later n, total n".
ClassMethod Groups(groups As %DynamicObject) As %String
{
	Set out = ""
	For key = "overdue", "today", "next_7_days", "later", "total" { Set out = out_$Select(out = "": "", 1: ", ")_key_" "_groups.%Get(key) }
	Quit out
}

/// The queue positions of the first <var>n</var> orders of an <code>OrderList</code>, joined by commas.
ClassMethod Positions(list As %DynamicObject, n As %Integer) As %String
{
	Set out = ""
	For i = 0:1:(n - 1) {
		Quit:i>=list.orders.%Size()
		Set out = out_$Select(i: ",", 1: "")_list.orders.%Get(i).position
	}
	Quit out
}

/// The short parts of a change's list as "partId ordersBlocked dueNowBlocked", one per part, joined by "; ".
ClassMethod Shortages(parts As %DynamicArray) As %String
{
	Set out = "", iter = parts.%GetIterator()
	While iter.%GetNext(, .part) { Set out = out_$Select(out = "": "", 1: "; ")_part.partId_" "_part.ordersBlocked_" "_part.dueNowBlocked }
	Quit out
}

/// The part ids of a list of parts, joined by "; ".
ClassMethod Parts(parts As %DynamicArray) As %String
{
	Set out = "", iter = parts.%GetIterator()
	While iter.%GetNext(, .part) { Set out = out_$Select(out = "": "", 1: "; ")_part.partId }
	Quit out
}

/// 1 when every item of <var>items</var> has <var>field</var> as a string that is not empty.
ClassMethod Named(items As %DynamicArray, field As %String) As %Boolean
{
	Set ok = 1, iter = items.%GetIterator()
	While iter.%GetNext(, .item) { If (item.%GetTypeOf(field) '= "string") || (item.%Get(field) = "") Set ok = 0 }
	Quit ok
}

/// The state of a shortage episode of the base workspace, or "".
ClassMethod EpisodeState(episode As %String) As %String
{
	Quit ..Value("SELECT %EXACT(state) FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND id = ?", ..#WS, episode)
}

/// The base workspace's rows of <var>table</var> in its generation.
ClassMethod Count(table As %String) As %Integer
{
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data."_table_" WHERE workspaceId = ? AND generation = ?", ..#WS, ..Ws("generation"))
}

/// The number of answers stored for keys in the base workspace's generation.
ClassMethod StoredKeys() As %Integer
{
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.RequestKey WHERE workspaceId = ? AND generation = ?", ..#WS, ..Ws("generation"))
}

/// The number of nodes in the base workspace's effect cache.
ClassMethod EffectNodes() As %Integer
{
	Set n = 0, node = $Name(^Contrast.Effect(..#WS))
	For {
		Set node = $Query(@node)
		Quit:(node = "")||($QSubscript(node, 1) '= ..#WS)
		Set n = n + 1
	}
	Quit n
}

/// The canonical JSON text of a value, so two answers compare whatever the order of their keys.
ClassMethod Canonical(value As %DynamicAbstractObject) As %String
{
	Quit ##class(Contrast.Engine).Module().canonical."canonical_json"(value.%ToJSON())
}

/// The seconds of the instance's clock in UTC, as one number every process reads alike.
ClassMethod Now() As %Numeric
{
	Set now = $ZTimeStamp
	Quit ($Piece(now, ",", 1) * 86400) + $Piece(now, ",", 2)
}

/// One request through the gateway, as <class>Contrast.Test.Release</class> sends it.
ClassMethod Http(method As %String, path As %String, body = "", key As %String = "", ByRef extra, Output answer As %DynamicObject, Output headers, Output text As %String) As %Integer
{
	Quit ##class(Contrast.Test.Release).Http(method, path, body, key, .extra, .answer, .headers, .text)
}

/// A column of the base workspace's row.
ClassMethod Ws(column As %String) As %String
{
	Quit ##class(Contrast.Test.Release).Ws(column)
}

/// The first column of the first row of a query, or "".
ClassMethod Value(sql As %String, args...) As %String
{
	Quit ##class(Contrast.Test.Release).Value(sql, args...)
}

/// An answer as text for a message, cut short.
ClassMethod Text(answer) As %String
{
	Quit ##class(Contrast.Test.Release).Text(answer)
}

/// 1 when test mode is on, as these tests need; otherwise a failure says so.
Method InTestMode() As %Boolean
{
	Quit $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "this test runs with CONTRAST_TEST_MODE 1")
}

Method OnBeforeAllTests() As %Status
{
	Set ..WorkerHeld = ##class(Contrast.Test.Release).HoldWorker()
	Quit $$$OK
}

Method OnAfterAllTests() As %Status
{
	Do ##class(Contrast.Test.Release).ReleaseWorker(..WorkerHeld)
	Set ..WorkerHeld = 0
	Kill ^IRIS.Temp.ContrastCasesTest("job")
	Quit $$$OK
}

/// Before each test, waits up to 30 seconds for the checks the receipt routes ask for.
Method OnBeforeOneTest(testname As %String) As %Status
{
	Do ##class(Contrast.Test.Release).Ready("data,python,plan", 30, .failing)
	Quit $$$OK
}

}
