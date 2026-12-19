/// <p><b>In short.</b> Proves the dock receipt's two routes through the gateway, as the page calls them, on the guide's
/// receipt of candy canes. <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the id
/// table names. It never lets a hand-off be delivered in the background between a test's two counts of the workspace's
/// rows: the worker's production item is held while the tests run.</p>
/// Instance tests of the dock receipt's two routes, <code>POST /receipts/preview</code> and <code>POST /receipts</code>,
/// called through the gateway as the page calls them, on the 117 packs of candy canes of shipment
/// <code>a91f55ee</code> expiring 2028-12-31, the guide's receipt.
/// <p>They run with <code>CONTRAST_TEST_MODE</code> 1 and change the base workspace, and run in any order on one
/// instance. <method>TestPreview</method> and <method>TestRecord</method> need the Friday as a fresh install leaves
/// it (F1): when something was released or the guide's shipment received in the workspace's generation, they reset
/// the workspace first. <method>TestRefusals</method> and <method>TestPlanFails</method> run on any state.
/// <method>TestAfterRelease</method> runs on F2, the install after the release of the 94 orders due now; when the
/// shipment was already received it resets the workspace, and when nothing is released it makes that release first,
/// as the guide's sixth step does; it then resets the workspace and records the shipment again in the other state of
/// the candy canes' decision. The figures asserted are those of the reference's receipt scenarios
/// (<code>tests/reference/receipts.json</code>), written here as numbers.</p>
/// <p>The hand-off worker's production item is held while the tests run, so no hand-off is delivered in the background
/// between a test's two counts of the workspace's rows; only the guide's fourth step lets it go for its own time. Each
/// test holds it again when it starts, and waits for the pass the worker was in to end, then for the product's
/// analyses that pass started (<method>Settle</method>).</p>
Class Contrast.Test.Receipts Extends %UnitTest.TestCase
{

/// 1 when <method>OnBeforeAllTests</method> disabled the worker's production item, so it is enabled again afterwards.
Property WorkerHeld As %Boolean [ InitialExpression = 0 ];

/// The workspace the tests work on: the base workspace, which the scenario friday names.
Parameter WS = "base";

/// The guide's shipment: Prairie Crunch Snacks, 117 packs of candy canes, expected on the planning date.
Parameter SHIPMENT = "a91f55ee-528e-43a5-9dfc-97b445ea05e6";

/// Its one ingredient, and the expiry date the guide gives for the packs.
Parameter PART = "PART001";

Parameter EXPIRY = "2028-12-31";

/// The longest the guide's fourth step waits for the decision issue to reach the planner's choice, and then for the
/// decision to be delivered, in seconds.
Parameter DECIDEWAIT = 240;

/// The overdue shipment the rules ask the dock about for the candy canes after the receipt.
Parameter DOCKCANES = "d9882c88-e199-4d8b-a7c6-42243814230c";

/// The overdue shipment the rules ask the dock about for the dark chocolate Santas after the receipt.
Parameter DOCKSANTAS = "7754ad7c-dda7-4931-b9c2-82673d2e8f26";

/// Whether this instance reads the shelf life's last day as counts (a lot expiring on it may ship), the other reading
/// of the start's default too_soon.
ClassMethod LastDayCounts() As %Boolean
{
	Quit ##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY") = "counts"
}

/// AC-75: the preview of the 117 packs on the untouched Friday equals the reference and stores nothing. 200 with the
/// context, the plan it ran on, and the engine's shipment, line and change: 56 orders (121 baskets) gained, the 3 due
/// now first (positions 92, 93 and 95), none lost, 229 ready after it (234 when the last day counts); candy canes
/// still short for 193 orders, and, only when the last day counts, dark chocolate Santas newly short for 15; the line's date suits all 249 waiting orders. Every name is there. The
/// revision, the plan, the receipts, the stored keys and the effect cache are as they were. <code>conditionalEffect</code>
/// is null while no effect of the shipment is cached for the basis plan; once one is, a second preview gives the same
/// change and the cached effect as the API writes it, field for field.
Method TestPreview()
{
	If '..InTestMode() || '..Fresh() Quit
	Do ..Settle()
	// The start's own decision issue of the candy canes may be raised in the product and analysed at any moment of
	// the test, writing audit events of its own: only the events of the preview's requests are counted.
	Set own = ##class(Contrast.Test.Release).Own("c-receipt-preview-"_$Job_"-")
	If '$$$AssertTrue(##class(Contrast.Test.Packs).AheadEnded(), "the packs of the current plan were worked out before the test") Quit
	Set before = ##class(Contrast.Test.Release).Snapshot(own), effects = ..EffectNodes(), keys = ..StoredKeys()
	Set planId = ..Ws("currentPlanId"), planRevision = ..Ws("planRevision"), revision = ..Ws("revision")
	Set status = ..Http("POST", "/receipts/preview", ..Body(), , , .answer)
	If '$$$AssertEquals(status, 200, "the preview answers 200 ("_..Text(answer)_")") Quit
	Do $$$AssertEquals(..Keys(answer), "context,basis,shipment,lines,change,conditionalEffect,productWrite", "the answer's fields, in their order")
	Do $$$AssertEquals(answer.productWrite.%ToJSON(), ##class(Contrast.Release).ProductWrite("base").%ToJSON(), "productWrite says whether the lot is added, as the switch has it")
	Do $$$AssertEquals(answer.context.planId, planId, "the context names the current plan")
	Do $$$AssertEquals(answer.basis.planId_" "_answer.basis.planRevision_" "_answer.basis.workspaceRevision, planId_" "_planRevision_" "_revision, "the basis is the plan and the revisions it ran on")

	Set shipment = answer.shipment
	Do $$$AssertEquals(shipment.shipmentId_" "_shipment.supplierName, ..#SHIPMENT_" Prairie Crunch Snacks", "the shipment and its supplier's name")
	Do $$$AssertEquals(answer.lines.%Size(), 1, "one line")
	Set line = answer.lines.%Get(0)
	Do $$$AssertEquals(line.partId_" "_line.partName, "PART001 Candy Canes (12 ct)", "the line's part and its name")
	Do $$$AssertEquals(line.quantity_" "_line.shipped_" "_line.expiryDate, "117 117 2028-12-31", "the line's quantity, the shipped quantity and the date")
	Do $$$AssertEquals(line.suitedOrders_" of "_line.waitingOrders_", due now "_line.suitedDueNow_" of "_line.waitingDueNow, "249 of 249, due now 3 of 3", "the date suits every waiting order")
	Do $$$AssertEquals(line.gainedUsingLot_" "_line.unitsPicked, "56 117", "the orders gained that take these packs, and the packs picked")
	Do $$$AssertEquals(line.earliestBoundary_" "_line.everyOrderFrom_" "_line.expiredOnArrival, "2027-01-01 2027-02-15 0", "the two boundaries; not expired on arrival")

	Set change = answer.change
	Do $$$AssertEquals(change.ordersGained_" ("_change.basketsGained_")", "56 (121)", "56 orders, 121 baskets gained")
	Do $$$AssertEquals(change.gainedDueNow, 3, "3 of them due now")
	Do $$$AssertEquals(change.ordersLost_" "_change.basketsLost, "0 0", "none lost")
	Do $$$AssertEquals(change.after.ready.orders, $Select(..LastDayCounts(): 234, 1: 229), "229 ready after it (234 when the last day counts)")
	Do $$$AssertEquals(change.after.dueNow.ready_" of "_change.after.dueNow.orders, "97 of 97", "every order due now ready after it")
	Do $$$AssertEquals(change.gained.total_" "_change.gained.orders.%Size()_" "_change.gained.more, "56 50 6", "the gained list: 56, 50 listed, 6 more")
	Set positions = "", names = 1
	For i = 0:1:2 {
		Set order = change.gained.orders.%Get(i)
		Set positions = positions_$Select(i: ",", 1: "")_order.position
		If order.customerName = "" Set names = 0
	}
	Do $$$AssertEquals(positions, "92,93,95", "the 3 due now come first: positions 92, 93 and 95")
	Do $$$AssertTrue(names && ..Named(change.gained.orders, "customerName"), "every listed order carries its customer's name")
	Do $$$AssertEquals(..Shortages(change.shortages.continuing), "PART001 193 0", "candy canes stay short, for 193 orders, none due now")
	Do $$$AssertEquals(..Shortages(change.shortages.opened), $Select(..LastDayCounts(): "PART008 15 0", 1: ""), "dark chocolate Santas become short for 15 orders, none due now, only when the last day counts")
	Do $$$AssertEquals(change.shortages.closed.%Size(), 0, "no shortage closes")
	Do $$$AssertTrue(..Named(change.shortages.continuing, "partName") && ..Named(change.shortages.opened, "partName"), "every short part carries its name")

	// The table's figure: the effect cached for the basis plan, or null when none is.
	Set generation = ..Ws("generation")
	Set cached = $Get(^Contrast.Effect(..#WS, generation, planId, ..#SHIPMENT))
	If cached = "" {
		Do $$$AssertEquals(answer.%GetTypeOf("conditionalEffect"), "null", "no effect cached for the plan: conditionalEffect is null")
	} Else {
		Do $$$AssertEquals(..Canonical(answer.conditionalEffect), ..ExpectedEffect(cached), "conditionalEffect is the cached effect, field for field")
	}

	Do ..AssertUnchanged(before, "the preview", own)
	Do $$$AssertEquals(..EffectNodes(), effects, "the preview left the effect cache as it was")
	Do $$$AssertEquals(..StoredKeys(), keys, "the preview stored no answer for a key")

	// The shipment's effect cached for the plan, as the shipments' table caches it; then a second preview.
	If cached = "" {
		Try {
			Do ##class(Contrast.Engine).Effect(..#WS, generation, ..#SHIPMENT)
		} Catch ex {
			Do $$$AssertFailure("the shipment's effect is cached: "_ex.DisplayString())
		}
		Set cached = $Get(^Contrast.Effect(..#WS, generation, planId, ..#SHIPMENT))
	}
	If '$$$AssertNotEquals(cached, "", "an effect of the shipment is cached for the plan") Quit
	Set effect = ##class(%DynamicObject).%FromJSON(cached)
	Do $$$AssertTrue(effect.computed && (effect.%GetTypeOf("ordersLost") = "number") && (effect.%GetTypeOf("lostByPart") = "array"), "the cached effect was computed, with its counts and its list")
	Set status = ..Http("POST", "/receipts/preview", ..Body(), , , .again)
	If '$$$AssertEquals(status, 200, "a second preview answers 200 ("_..Text(again)_")") Quit
	Do $$$AssertEquals(..Canonical(again.change), ..Canonical(answer.change), "a second preview gives the same change")
	If $$$AssertEquals(again.%GetTypeOf("conditionalEffect"), "object", "an effect cached for the plan is given") {
		Do $$$AssertEquals(..Canonical(again.conditionalEffect), ..ExpectedEffect(cached), "conditionalEffect is the cached effect, field for field")
	}
}

/// AC-76: the record makes the plan the preview showed. The 117 packs previewed, then recorded with the preview's plan
/// and a key: 201 with no Location; the receipt <code>rc-&lt;generation&gt;-&lt;n&gt;</code> of kind dock received on
/// the planning date, its lot <code>&lt;receiptId&gt;.PART001</code>; the change equal to the preview's; the new plan's
/// lines in the states the preview said, order by order for every order it named; revision and plan revision plus 1,
/// the plan's cause <code>receipt</code>, 229 ready (234 when the last day counts) and the 97 due now all ready; the audit events
/// <code>receipt_recorded</code> and <code>plan_published</code>. The same key and body again give the first answer.
Method TestRecord()
{
	If '..InTestMode() || '..Fresh() Quit
	Set generation = ..Ws("generation"), revision = ..Ws("revision"), planRevision = ..Ws("planRevision"), planningDate = $ZDate(..Ws("planningDate"), 3)
	Set status = ..Http("POST", "/receipts/preview", ..Body(), , , .preview)
	If '$$$AssertEquals(status, 200, "the preview answers 200 ("_..Text(preview)_")") Quit
	Set previousPlanId = preview.basis.planId, key = ##class(Contrast.Test.Release).NewKey()
	Set status = ..Http("POST", "/receipts", ..Body(, , previousPlanId), key, , .answer, .headers, .text)
	If '$$$AssertEquals(status, 201, "the record answers 201 ("_..Text(answer)_")") Quit
	Do $$$AssertEquals($Get(headers("LOCATION")), "", "no Location header")
	Do $$$AssertEquals(..Keys(answer), "context,receipt,planId,previousPlanId,change,productWrite", "the answer's fields, in their order")
	Do $$$AssertEquals(answer.productWrite.%ToJSON(), ##class(Contrast.Release).ProductWrite("base").%ToJSON(), "and its record says the same")

	Set receipt = answer.receipt, receiptId = receipt.receiptId
	Do $$$AssertTrue($Match(receiptId, "rc-"_generation_"-[1-9][0-9]*"), "the receipt id has its form: "_receiptId)
	Do $$$AssertEquals(receipt.kind_" "_receipt.shipmentId_" "_receipt.supplierName, "dock "_..#SHIPMENT_" Prairie Crunch Snacks", "a dock receipt of the shipment, with its supplier's name")
	Do $$$AssertEquals(receipt.receivedDate, planningDate, "received on the planning date")
	Do $$$AssertEquals(receipt.%GetTypeOf("label"), "null", "no label on a dock receipt")
	Do $$$AssertTrue($Match(receipt.recordedAt, "\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z"), "recordedAt is an instant: "_receipt.recordedAt)
	Set line = receipt.lines.%Get(0)
	Do $$$AssertEquals(receipt.lines.%Size()_" "_line.lotId_" "_line.partName_" "_line.quantity_" "_line.expiryDate, "1 "_receiptId_".PART001 Candy Canes (12 ct) 117 2028-12-31", "its one line and lot")
	Do $$$AssertEquals(..Canonical(answer.change), ..Canonical(preview.change), "the change is the preview's")

	Set planId = ..Ws("currentPlanId")
	Do $$$AssertEquals(answer.planId_" "_answer.previousPlanId, planId_" "_previousPlanId, "planId is the plan now in force, previousPlanId the preview's")
	Do $$$AssertEquals(answer.context.planId, planId, "the context names the new plan")
	Do $$$AssertEquals(..Ws("revision"), revision + 1, "revision plus 1")
	Do $$$AssertEquals(..Ws("planRevision"), planRevision + 1, "plan revision plus 1")
	Do $$$AssertEquals(..Value("SELECT cause FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND id = ?", ..#WS, planId), "receipt", "the plan's cause is the receipt")
	Do $$$AssertEquals(##class(Contrast.Test.Release).Audits("receipt_recorded", receiptId), 1, "one receipt_recorded for the receipt")
	Do $$$AssertEquals(##class(Contrast.Test.Release).Audits("plan_published", planId), 1, "one plan_published for the plan")

	// The new plan's lines against the preview's after-run: the counts of each state, and every order it named.
	Do ..AssertAfter(previousPlanId, planId, preview.change)
	Do $$$AssertEquals(preview.change.after.ready.orders, $Select(..LastDayCounts(): 234, 1: 229), "229 ready (234 when the last day counts)")
	Do $$$AssertEquals(preview.change.after.dueNow.ready_" of "_preview.change.after.dueNow.orders, "97 of 97", "the 97 due now all ready")

	// The same key and the same body: the stored answer, byte for byte.
	Set status = ..Http("POST", "/receipts", ..Body(, , previousPlanId), key, , .again, .headers, .textAgain)
	Do $$$AssertEquals(status, 201, "the same key again answers 201")
	Do $$$AssertEquals($Get(headers("IDEMPOTENCY-REPLAYED")), "true", "marked replayed")
	Do $$$AssertEquals(textAgain, text, "the stored answer, byte for byte")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ? AND shipmentId = ?", ..#WS, generation, ..#SHIPMENT), 1, "one receipt of the shipment")
}

/// AC-81: the refusals, each writing nothing. Before the lock, with the lock held elsewhere, each answers 400 at once
/// with the field and the reason: an unknown field in the body or in a line, a missing <code>shipmentId</code>,
/// <code>lines</code> missing or not an array, more than 20 lines, a shipment id that is not a uuid, a malformed
/// <code>basedOnPlanId</code>, a line with no <code>expiryDate</code>, a malformed <code>partId</code> or
/// <code>expiryDate</code>, a quantity that is a string (<code>malformed</code>), one that is not whole (the whole
/// <code>body</code> <code>malformed</code>, since it cannot be hashed for a key; the body check alone says the line's
/// quantity is <code>malformed</code>) and a quantity of 0 (<code>out_of_range</code>). A record with no key answers 400 <code>idempotency_key_required</code>. Under the lock:
/// a shipment id the product does not have 404 <code>not_found</code>; a delivered shipment 409
/// <code>invalid_state</code> with its status; one unit more than shipped 422 <code>bad_receipt_quantity</code>, a
/// date not on the calendar 422 <code>invalid_date</code> and a part given twice 422 <code>duplicate_id</code>; a
/// <code>basedOnPlanId</code> that is not the current plan 409 <code>plan_changed</code> with
/// <code>currentPlanId</code>. Once the shipment is received: another record of it, and its preview, 409
/// <code>invalid_state</code> with <code>received</code>, the receipt's id and the instant it was recorded; its key
/// with another body 409 <code>idempotency_conflict</code>; and after a reset, the preview sent with the old
/// generation 409 <code>generation_ended</code>, and the same key and body of the record too, never replayed.
Method TestRefusals()
{
	If '..InTestMode() Quit
	Set generation = ..Ws("generation")
	Do ..Settle()
	// The start's own decision issue may be raised and analysed at any moment of the test, writing audit events of its
	// own: only the events of the test's requests are counted.
	Set own = ##class(Contrast.Test.Release).Own("c-receipt-refusals-"_$Job_"-")
	Set before = ##class(Contrast.Test.Release).Snapshot(own)

	// Body faults, answered while another process would hold the lock: before it.
	Set lines = []
	For i = 1:1:21 { Do lines.%Push({"partId": (..#PART), "quantity": 1, "expiryDate": (..#EXPIRY)}) }
	// Each body as JSON text: a list keeps no object.
	Set cases = $ListBuild($ListBuild({"shipmentId": (..#SHIPMENT), "lines": [{"partId": (..#PART), "quantity": 117, "expiryDate": (..#EXPIRY)}], "note": "x"}.%ToJSON(), "note", "unknown"))
	Set cases = cases_$ListBuild($ListBuild({"lines": [{"partId": (..#PART), "quantity": 117, "expiryDate": (..#EXPIRY)}]}.%ToJSON(), "shipmentId", "missing"))
	Set cases = cases_$ListBuild($ListBuild({"shipmentId": (..#SHIPMENT)}.%ToJSON(), "lines", "missing"))
	Set cases = cases_$ListBuild($ListBuild({"shipmentId": (..#SHIPMENT), "lines": {"partId": (..#PART)}}.%ToJSON(), "lines", "malformed"))
	Set cases = cases_$ListBuild($ListBuild({"shipmentId": (..#SHIPMENT), "lines": (lines)}.%ToJSON(), "lines", "out_of_range"))
	Set cases = cases_$ListBuild($ListBuild({"shipmentId": "a91f55ee", "lines": [{"partId": (..#PART), "quantity": 117, "expiryDate": (..#EXPIRY)}]}.%ToJSON(), "shipmentId", "malformed"))
	Set cases = cases_$ListBuild($ListBuild(..Body(, , "plan-1").%ToJSON(), "basedOnPlanId", "malformed"))
	Set cases = cases_$ListBuild($ListBuild(..LineCase("lot", "x"), "lines.0.lot", "unknown"))
	Set cases = cases_$ListBuild($ListBuild(..LineCase("expiryDate", "", "remove"), "lines.0.expiryDate", "missing"))
	Set cases = cases_$ListBuild($ListBuild(..LineCase("partId", "part1"), "lines.0.partId", "malformed"))
	Set cases = cases_$ListBuild($ListBuild(..LineCase("expiryDate", "31/12/2028"), "lines.0.expiryDate", "malformed"))
	Set cases = cases_$ListBuild($ListBuild(..LineCase("quantity", "117"), "lines.0.quantity", "malformed"))
	// A number that is not whole cannot be hashed for a key, so the route refuses the whole body before reading it.
	Set cases = cases_$ListBuild($ListBuild(..LineCase("quantity", 1.5, "number"), "body", "malformed"))
	Set cases = cases_$ListBuild($ListBuild(..LineCase("quantity", 0, "number"), "lines.0.quantity", "out_of_range"))
	Lock +^Contrast.Lock(..#WS):5
	If $$$AssertTrue($Test, "the test holds the workspace lock") {
		For i = 1:1:$ListLength(cases) {
			Set case = $List(cases, i)
			For path = "/receipts/preview", "/receipts" {
				Set started = $ZHorolog
				Set status = ..Http("POST", path, $List(case, 1), $Select(path = "/receipts": ##class(Contrast.Test.Release).NewKey(), 1: ""), , .answer)
				Set seconds = $ZHorolog - started
				Do ..AssertError(status, answer, 400, "bad_request", $List(case, 2), $List(case, 3), path_" "_$List(case, 2)_" "_$List(case, 3))
				Do $$$AssertTrue(seconds < 4, path_" "_$List(case, 2)_": answered before the lock is waited for ("_$Justify(seconds, 0, 2)_" s)")
			}
		}
		Lock -^Contrast.Lock(..#WS)
	}
	Set status = ..Http("POST", "/receipts", ..Body(), , , .answer)
	Do ..AssertError(status, answer, 400, "idempotency_key_required", "", "", "a record with no key")
	// The body check itself, as a direct caller meets it: a quantity that is not whole is malformed.
	Set text = $System.Status.GetErrorText(##class(Contrast.API.Receipts).ReceiptBody(##class(%DynamicObject).%FromJSON(..LineCase("quantity", 1.5, "number"))))
	Do $$$AssertTrue(text [ """field"":""lines.0.quantity"",""reason"":""malformed""", "the body check answers a quantity of 1.5 malformed ("_text_")")

	// Under the lock: a shipment the product does not have, and one already delivered.
	Set unknown = $ZConvert(##class(%SYSTEM.Util).CreateGUID(), "L")
	Set delivered = ..Value("SELECT TOP 1 uid FROM SC_Data.SupplyShipment WHERE status = 'Delivered' ORDER BY uid")
	For path = "/receipts/preview", "/receipts" {
		Set key = $Select(path = "/receipts": ##class(Contrast.Test.Release).NewKey(), 1: "")
		Set body = ..Body(), body.shipmentId = unknown
		Set status = ..Http("POST", path, body, key, , .answer)
		Do ..AssertError(status, answer, 404, "not_found", "", "", path_" of a shipment the product does not have")
		If $$$AssertNotEquals(delivered, "", "a delivered shipment exists") {
			Set body = ..Body(), body.shipmentId = delivered
			Set status = ..Http("POST", path, body, $Select(key = "": "", 1: ##class(Contrast.Test.Release).NewKey()), , .answer)
			Do ..AssertError(status, answer, 409, "invalid_state", "", "", path_" of a delivered shipment")
			Do $$$AssertEquals($Select($IsObject(answer) && $IsObject(answer.details): answer.details.state, 1: ""), "Delivered", path_" of a delivered shipment: its status")
		}
	}

	// Under the lock, on a shipment not received yet: the lines against it, and the plan the preview ran on.
	Set other = ..Value("SELECT TOP 1 s.uid FROM SC_Data.SupplyShipment s WHERE s.status = 'Shipped' AND s.uid <> ? AND EXISTS (SELECT 1 FROM SC_Data.SupplyShipmentLine l WHERE l.supplyShipmentId = s.uid) AND s.uid NOT IN (SELECT r.shipmentId FROM Contrast_Data.Receipt r WHERE r.workspaceId = ? AND r.generation = ?) ORDER BY s.uid", ..#SHIPMENT, ..#WS, generation)
	If '$$$AssertNotEquals(other, "", "a shipped shipment with no receipt exists") Quit
	Set lines = ##class(Contrast.Test.Release).ShipmentLines(other), line = lines.%Get(0), id = other_"/"_line.partId
	Set over = {"shipmentId": (other), "lines": [{"partId": (line.partId), "expiryDate": (line.expiryDate)}]}
	Do over.lines.%Get(0).%Set("quantity", line.quantity + 1, "number")
	Set badDate = {"shipmentId": (other), "lines": [{"partId": (line.partId), "expiryDate": "2028-02-30"}]}
	Do badDate.lines.%Get(0).%Set("quantity", line.quantity, "number")
	Set twice = {"shipmentId": (other), "lines": [(line), (line)]}
	Set faults = $ListBuild($ListBuild(over.%ToJSON(), "bad_receipt_quantity", "quantity", "one unit more than shipped"))
	Set faults = faults_$ListBuild($ListBuild(badDate.%ToJSON(), "invalid_date", "expiryDate", "a date not on the calendar"))
	Set faults = faults_$ListBuild($ListBuild(twice.%ToJSON(), "duplicate_id", "partId", "a part given twice"))
	For i = 1:1:$ListLength(faults) {
		Set fault = $List(faults, i)
		For path = "/receipts/preview", "/receipts" {
			Set status = ..Http("POST", path, $List(fault, 1), $Select(path = "/receipts": ##class(Contrast.Test.Release).NewKey(), 1: ""), , .answer)
			Do ..AssertError(status, answer, 422, "data_error", "", "", path_" "_$List(fault, 4))
			Set item = $Select($IsObject(answer) && $IsObject(answer.details) && $IsObject(answer.details.errors): answer.details.errors.%Get(0), 1: "")
			Do $$$AssertEquals($Select($IsObject(item): item.code_" "_item.table_" "_item.id_" "_item.field, 1: ""), $List(fault, 2)_" receiptLines "_id_" "_$List(fault, 3), path_" "_$List(fault, 4)_": the line's fault")
			If i = 1 Do $$$AssertEquals($Select($IsObject(item): item.%GetTypeOf("value")_" "_item.value, 1: ""), "string "_(line.quantity + 1), path_" "_$List(fault, 4)_": the refused quantity is sent as text")
		}
	}
	Set current = ..Ws("currentPlanId"), keys = ..StoredKeys()
	Set status = ..Http("POST", "/receipts", {"shipmentId": (other), "basedOnPlanId": ("pl-"_generation_"-999"), "lines": (lines)}, ##class(Contrast.Test.Release).NewKey(), , .answer)
	Do ..AssertError(status, answer, 409, "plan_changed", "", "", "a record on a plan that is not the current one")
	Do $$$AssertEquals($Select($IsObject(answer) && $IsObject(answer.details): answer.details.currentPlanId, 1: ""), current, "plan_changed names the current plan")
	Do ..AssertUnchanged(before, "the refusals", own)
	Do $$$AssertEquals(..StoredKeys(), keys, "the refusals stored no answer for a key")

	// The shipment received: once here when no earlier test recorded it.
	Set key = ##class(Contrast.Test.Release).NewKey()
	If '..Received() {
		Set status = ..Http("POST", "/receipts", ..Body(), key, , .answer)
		If '$$$AssertEquals(status, 201, "the shipment is recorded ("_..Text(answer)_")") Quit
		// A second passes, so an instant taken at the refusal cannot be the one the receipt was recorded at.
		Hang 1
	} Else {
		Set key = ..Value("SELECT TOP 1 ""key"" FROM Contrast_Data.RequestKey WHERE workspaceId = ? AND generation = ? AND path LIKE '%/receipts' AND httpStatus = 201 ORDER BY ID", ..#WS, generation)
		If '$$$AssertNotEquals(key, "", "the earlier record's key is stored") Quit
	}
	Set receiptId = ..Value("SELECT id FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ? AND shipmentId = ?", ..#WS, generation, ..#SHIPMENT)
	Set recordedAt = ..Value("SELECT recordedAt FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ? AND shipmentId = ?", ..#WS, generation, ..#SHIPMENT)
	Set recordedAt = $Translate($Extract(recordedAt, 1, 19), " ", "T")_"Z"
	Do ..Settle()
	Set before = ##class(Contrast.Test.Release).Snapshot(own)
	For path = "/receipts/preview", "/receipts" {
		Set status = ..Http("POST", path, ..Body(), $Select(path = "/receipts": ##class(Contrast.Test.Release).NewKey(), 1: ""), , .answer)
		Do ..AssertError(status, answer, 409, "invalid_state", "", "", path_" of a shipment already received")
		Set details = $Select($IsObject(answer) && $IsObject(answer.details): answer.details, 1: {})
		Do $$$AssertEquals(details.state_" "_details.receiptId, "received "_receiptId, path_": state received and the receipt's id")
		Do $$$AssertEquals(details.receivedAt, recordedAt, path_": receivedAt is the instant the receipt was recorded")
	}
	Set status = ..Http("POST", "/receipts", ..Body(116), key, , .answer)
	Do ..AssertError(status, answer, 409, "idempotency_conflict", "", "", "the record's key with another body")
	Do ..AssertUnchanged(before, "the refusals of a received shipment", own)

	// After a reset, the preview and the record's key and body sent with the generation they were made in: ended,
	// never replayed.
	Set extra("X-Contrast-Generation") = generation
	Set status = ..Http("POST", "/workspace/reset", "", ##class(Contrast.Test.Release).NewKey(), .extra, .answer)
	If '$$$AssertEquals(status, 200, "the workspace is reset ("_..Text(answer)_")") Quit
	Set now = ..Ws("generation")
	Set status = ..Http("POST", "/receipts/preview", ..Body(), , .extra, .answer)
	Do ..AssertError(status, answer, 409, "generation_ended", "", "", "a preview sent with the generation before the reset")
	Do $$$AssertEquals($Select($IsObject(answer) && $IsObject(answer.details): answer.details.currentGeneration, 1: ""), now, "generation_ended names the generation now")
	Set status = ..Http("POST", "/receipts", ..Body(), key, .extra, .answer, .headers)
	Do ..AssertError(status, answer, 409, "generation_ended", "", "", "the record's key sent again after a reset")
	Do $$$AssertEquals($Get(headers("IDEMPOTENCY-REPLAYED")), "", "not a replay")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ?", ..#WS, now), 0, "no receipt in the new generation")
}

/// AC-83: a plan that cannot be made with the receipt rolls everything back. With the fail point
/// <code>^Contrast.Test("fail", "receiptPlan")</code> set, a record of a shipment not yet received answers 500
/// <code>server_error</code>; no receipt, line, audit or plan is written, the revision, the plan and the receipts' count
/// are as they were, and the key is not stored: the same key and body, once the fail point is gone, record it.
Method TestPlanFails()
{
	If '..InTestMode() Quit
	Set generation = ..Ws("generation")
	Set shipment = ..Value("SELECT TOP 1 s.uid FROM SC_Data.SupplyShipment s WHERE s.status = 'Shipped' AND EXISTS (SELECT 1 FROM SC_Data.SupplyShipmentLine l WHERE l.supplyShipmentId = s.uid) AND s.uid NOT IN (SELECT r.shipmentId FROM Contrast_Data.Receipt r WHERE r.workspaceId = ? AND r.generation = ?) ORDER BY s.uid", ..#WS, generation)
	If '$$$AssertNotEquals(shipment, "", "a shipped shipment with no receipt exists") Quit
	Set body = {"shipmentId": (shipment), "lines": (##class(Contrast.Test.Release).ShipmentLines(shipment))}
	Do ..Settle()
	// Only the audit events of the test's own requests are counted, as in the refusals.
	Set own = ##class(Contrast.Test.Release).Own("c-receipt-plan-fails-"_$Job_"-")
	Set before = ##class(Contrast.Test.Release).Snapshot(own), seq = $Get(^Contrast.Seq(..#WS, generation, "rc"))
	Set key = ##class(Contrast.Test.Release).NewKey()
	Set ^Contrast.Test("fail", "receiptPlan") = 1
	Try {
		Set status = ..Http("POST", "/receipts", body, key, , .answer)
	} Catch ex {
		Set status = "", answer = ex.DisplayString()
	}
	Kill ^Contrast.Test("fail", "receiptPlan")
	Do ..AssertError(status, answer, 500, "server_error", "", "", "a record whose plan fails")
	Do ..AssertUnchanged(before, "the failed record", own)
	Do $$$AssertEquals($Get(^Contrast.Seq(..#WS, generation, "rc")), seq, "the receipt's number is given back")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.RequestKey WHERE workspaceId = ? AND ""key"" = ?", ..#WS, key), 0, "the key is not stored")
	Set status = ..Http("POST", "/receipts", body, key, , .answer, .headers)
	Do $$$AssertEquals(status, 201, "the same key and body record it once the fail point is gone ("_..Text(answer)_")")
	Do $$$AssertEquals($Get(headers("IDEMPOTENCY-REPLAYED")), "", "a new answer, not a replay")
}

/// AC-80: the judges' order, timed, in both of its states. On F2 (on a fresh install, after the release of the orders
/// due now, made here as the guide's sixth step makes it): the 117 packs previewed and recorded gain 56 orders, the 3
/// due now among them, and lose none; candy canes stay short for 193 orders, none due now, and, when the last day
/// counts, dark chocolate Santas open a shortage of their own. The candy canes' shortage follows its machine: where the first decision issue still
/// waits for a decision, the evidence moves to revision 2 with no trigger, the open first issue is superseded and a
/// second one raised; where the decision was already made (the guide's fourth step), the receipt is the trigger of a
/// new decision, its evidence at revision 2, the decided first issue left as it was and a second one raised. The test
/// records the receipt in the state it finds, then resets the workspace and records it again in the other state, so
/// both are asserted in one run: for the decided state it makes the guide's fourth step itself, with the hand-off
/// worker let go until the decision is delivered and then held again. The time the first record held the lock, as
/// its log line gives it, is no longer than the request took and no shorter than the steps it lists, and is written as
/// the timing line of T-AC80 (<code>timing T-AC80 receipt_lock</code> and its seconds), whose limit the harness
/// compares. The effects of the other shipments of the two parts whose decision issues the receipt raised are
/// computed after the commit, by a job of their own: once it has ended, its line names both parts and the new plan,
/// the effect cache holds them under that plan, and a later read of each shortage finds every one of its shipments'
/// effects calculated without computing any again. Each decision issue the receipt raised holds the legal options,
/// rules' pick and shipment of its shortage's bundle on that plan (all three legal, ask the dock about the overdue
/// shipment, for the candy canes and the Santas alike). Then the 3 released: positions 92, 93 and 95, and every order
/// due now is released, none short.
Method TestAfterRelease()
{
	If '..InTestMode() Quit
	If ..Received() && '..Reset() Quit
	Set generation = ..Ws("generation")
	If ..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ? AND generation = ? AND state = 'released'", ..#WS, generation) = 0 {
		If '..Release(94) Quit
	}
	If '..Judged(generation, .was, .cid, .answer, .ms) Quit
	If ms > 0 Do $$$LogMessage("timing T-AC80 receipt_lock "_$FNumber(ms / 1000, "", 3))

	// The effects left for after the commit: the job's line, the cache under the new plan, then a later read of each shortage.
	Set deadline = $ZHorolog + 60
	While $Data(^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid)) && ($ZHorolog < deadline) { Hang 0.5 }
	Do $$$AssertEquals($Data(^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid)), 0, "the job for the effects ended within 60 seconds")
	Set planId = answer.planId
	Set line = ..Value("SELECT TOP 1 Text FROM Ens_Util.Log WHERE Text LIKE ? ORDER BY ID DESC", "%""cid"":"""_cid_"""%""event"":""receipt_effects%")
	Do $$$LogMessage("the job's line: "_$Extract(line, 1, 400))
	// The parts whose decision issues the receipt raised: the candy canes, and the Santas when the last day counts.
	Set parts = $ListBuild("PART001")_$Select(..LastDayCounts(): $ListBuild("PART008"), 1: "")
	Do $$$AssertTrue(line [ ("the effects of "_$ListToString(parts)_" under "_planId_" computed in "), "the job computed the effects of "_$ListToString(parts)_" under the new plan")
	Set nodes = ..PlanEffects(generation, planId)
	Do $$$AssertTrue(nodes > 0, "the effect cache holds the new plan's effects before any read ("_nodes_")")
	Set computed = 0
	For p = 1:1:$ListLength(parts) {
		Set partId = $List(parts, p)
		Set episodeId = ..Value("SELECT id FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND partId = ? AND state <> 'resolved'", ..#WS, generation, partId)
		Set status = ..Http("GET", "/shortages/"_episodeId, "", , , .read)
		If '$$$AssertEquals(status, 200, "the shortage "_episodeId_" answers 200 ("_..Text(read)_")") Continue
		Set iter = read.evidence.inbound.%GetIterator(), shipments = 0, uncomputed = ""
		While iter.%GetNext(, .view) {
			Set shipments = shipments + 1
			If 'view.whatItFrees.computed Set uncomputed = uncomputed_" "_view.shipmentId
			If '$Data(seen(view.shipmentId)) Set seen(view.shipmentId) = "", computed = computed + 1
		}
		Do $$$AssertTrue(shipments > 0, partId_" has undelivered shipments on the read ("_shipments_")")
		Do $$$AssertEquals(uncomputed, "", "every shipment of "_partId_" has its effect calculated on the read")
	}
	Do $$$AssertEquals(..PlanEffects(generation, planId), nodes, "the reads found the effects cached and computed none again")
	Do $$$AssertEquals(nodes, computed, "the cache holds one effect per shipment the reads show, each once")

	// The options and the rules' pick the receipt wrote on each decision issue it raised, read from the plan's input
	// inside the transaction, against those of the shortage's bundle on the same plan, and the guide's own values.
	For p = 1:1:$ListLength(parts) {
		Set partId = $List(parts, p)
		Set episodeId = ..Value("SELECT id FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND partId = ? AND state <> 'resolved'", ..#WS, generation, partId)
		Set issueId = ..Value("SELECT TOP 1 id FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND episodeId = ? AND correlationId = ? ORDER BY evidenceRevision DESC", ..#WS, episodeId, cid)
		If '$$$AssertNotEquals(issueId, "", "the receipt raised a decision issue on "_episodeId) Continue
		Set wrote = ..Value("SELECT legalOptions FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, issueId)
		Set wrote = wrote_" "_..Value("SELECT rulesPick FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, issueId)
		Set wrote = wrote_" "_..Value("SELECT rulesPickShipmentId FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, issueId)
		Do $$$LogMessage(issueId_": legal options, rules' pick and its shipment "_wrote)
		If '$$$AssertStatusOK(##class(Contrast.Evidence).ShortageBundle(..#WS, generation, episodeId, .bundle), episodeId_": its bundle is read") Continue
		If '$$$AssertStatusOK(##class(Contrast.Evidence).Options(bundle, .legal, .pick, .shipmentId), episodeId_": the bundle's options are read") Continue
		Do $$$AssertEquals(wrote, legal_" "_pick_" "_shipmentId, issueId_": the options and pick written are the bundle's")
		Do $$$AssertEquals(wrote, "A,B,C ask_dock "_$Select(partId = "PART001": ..#DOCKCANES, 1: ..#DOCKSANTAS), issueId_": all three options legal, the rules' pick ask the dock about the overdue shipment")
	}
	Do $$$AssertEquals(..PlanEffects(generation, planId), nodes, "reading the bundles for their options computed no effect again")

	// The release of the three.
	If '..Release(3, "92,93,95") Quit
	Set status = ..Http("GET", "/board", "", , , .board)
	If $$$AssertEquals(status, 200, "the board answers 200") {
		Set dueNow = board.summary.dueNow
		Do $$$AssertEquals(dueNow.released.orders_" of "_dueNow.orders_" released, "_dueNow.short.orders_" short", "97 of 97 released, 0 short", "Due now: 97 of 97 orders released, none short.")
	}

	// The other state of the judges' order, on the workspace reset: the guide's fourth step made first when the first
	// receipt met no decision, left out when it met one.
	Set decide = (was '= "action_outstanding")
	If '..Reset() Quit
	Set generation = ..Ws("generation")
	If decide && '..Decide(generation) Quit
	If '..Release(94) Quit
	If '..Judged(generation, .other, .cid, .answer, .ms) Quit
	Do $$$AssertEquals(other, $Select(decide: "action_outstanding", 1: "decision_required"), "the second receipt met the other state of the candy canes' shortage")
}

/// The list "Late deliveries by supplier" follows the workspace's receipts: on the untouched Friday, GET /board sends
/// each supplier's shipments still on the way and those of them past their promised date, Cocoa Ridge Chocolatiers
/// 20 and 8, all suppliers 110 and 22. Once Cocoa Ridge's late shipment (<parameter>DOCKCANES</parameter>, promised
/// Wed 9 Dec, its three lines whole) is recorded as received, the list counts it in neither (19 and 7, all 109 and
/// 21), every other supplier's counts stay, and the report's suppliers view, which works the same rule out from the
/// product's tables, says the same. A receipt of any shipment in the workspace's generation moves these counts, so the
/// workspace is reset first when it holds one (<method>TestPlanFails</method> records one), and again at the end. Each
/// comparison says what it got and what it wanted.
Method TestLateReceiptLeavesTheOverdueCount()
{
	If '..InTestMode() || '..Fresh(1) Quit
	Set friday = "SUP-0001 13 3,SUP-0002 21 3,SUP-0003 20 8,SUP-0004 23 4,SUP-0005 18 3,SUP-0006 15 1,all 110 22"
	Do ..AssertList(..OnTheWay(.why), friday, why, "on the Friday: each supplier's shipments still on the way and past their promised date")
	Do ..AssertList(..OnTheWayInView(), $Piece(friday, ",", 1, 6), "", "the report's suppliers view says the same")
	Set body = {"shipmentId": (..#DOCKCANES)}, lines = []
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT productId, quantityShipped FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ? ORDER BY productId", ..#DOCKCANES)
	While rs.%Next() {
		Set line = {"partId": (rs.productId), "expiryDate": (..#EXPIRY)}
		Do line.%Set("quantity", +rs.quantityShipped, "number"), lines.%Push(line)
	}
	Do $$$AssertEquals(lines.%Size(), 3, "the late shipment has three lines (got "_lines.%Size()_")")
	Do body.%Set("lines", lines)
	Set status = ..Http("POST", "/receipts", body, ##class(Contrast.Test.Release).NewKey(), , .answer)
	If $$$AssertEquals(status, 201, "the late shipment is recorded as received (got "_status_": "_..Text(answer)_")") {
		Do ..Settle()
		Set after = "SUP-0001 13 3,SUP-0002 21 3,SUP-0003 19 7,SUP-0004 23 4,SUP-0005 18 3,SUP-0006 15 1,all 109 21"
		Do ..AssertList(..OnTheWay(.why), after, why, "after it: one shipment fewer still on the way and past its promised date, for Cocoa Ridge Chocolatiers and for all")
		Do ..AssertList(..OnTheWayInView(), $Piece(after, ",", 1, 6), "", "after it: the report's suppliers view says the same")
	}
	Do ..Reset()
}

/// Asserts that the list <var>got</var> is <var>wanted</var>, its message saying both, and <var>why</var> when the list
/// could not be read.
Method AssertList(got As %String, wanted As %String, why As %String, what As %String) As %Boolean
{
	Quit $$$AssertEquals(got, wanted, what_" (got "_$Select(got = "": "nothing"_$Select(why = "": "", 1: ": "_why), 1: got)_"; wanted "_wanted_")")
}

/// The list "Late deliveries by supplier" as GET /board sends it: "supplierId inTransit overdueShipments" for each
/// supplier in supplier id order, then "all" with the row of all suppliers, joined by commas; "" when there is none,
/// and then <var>why</var> says why: the route's status and answer, or that the answer carries no such list.
ClassMethod OnTheWay(Output why As %String) As %String
{
	Set why = "", status = ..Http("GET", "/board?limit=1", "", , , .answer, , .text)
	If (status '= 200) || '$IsObject(answer) Set why = "GET /board?limit=1 answered "_$Select(status = "": "nothing", 1: status)_" ("_$Select($IsObject(answer): ..Text(answer), 1: $Extract(text, 1, 200))_")" Quit ""
	Set list = ""
	If $IsObject(answer.figures) {
		Set iter = answer.figures.%GetIterator()
		While iter.%GetNext(, .figure) { Set:figure.id="supplier_on_time" list = figure.bySupplier }
	}
	If '$IsObject(list) Set why = "GET /board?limit=1 answered 200 with no figure supplier_on_time holding bySupplier" Quit ""
	Set iter = list.rows.%GetIterator()
	While iter.%GetNext(, .row) { Set one(row.supplierId) = row.inTransit_" "_row.overdueShipments }
	Set out = "", id = ""
	For {
		Set id = $Order(one(id), 1, counts)
		Quit:id=""
		Set out = out_id_" "_counts_","
	}
	Quit out_"all "_list.all.inTransit_" "_list.all.overdueShipments
}

/// The report's suppliers view as <method>OnTheWay</method> writes the list's rows: "supplierId
/// outstandingShipments overdueShipments", in supplier id order, joined by commas.
ClassMethod OnTheWayInView() As %String
{
	Set out = "", rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT supplierId, outstandingShipments, overdueShipments FROM Contrast_Report.Suppliers ORDER BY supplierId")
	While rs.%Next() { Set out = out_$Select(out = "": "", 1: ",")_rs.supplierId_" "_rs.outstandingShipments_" "_rs.overdueShipments }
	Quit out
}

/// Previews and records the 117 packs on the base workspace's generation <var>generation</var>, after the release of
/// the orders due now, and asserts the change and the candy canes' shortage machine for the state it was in before:
/// <var>was</var> returns that state, <var>cid</var> the record's correlation id, <var>answer</var> its answer and
/// <var>ms</var> the time it held the lock, from its own log line (0 when there is none). Returns 1 when the record
/// answered 201.
Method Judged(generation As %Integer, Output was As %String, Output cid As %String, Output answer As %DynamicObject, Output ms As %Integer) As %Boolean
{
	Set ms = 0, answer = ""
	Set episode = "se-"_generation_"-PART001-1", first = "di-"_generation_"-PART001-1-r1"
	Set was = ..Value("SELECT %EXACT(state) FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND id = ?", ..#WS, episode)
	Set firstWas = ..Value("SELECT %EXACT(state) FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, first)
	Do $$$LogMessage("before the receipt: the candy canes' episode "_was_", its first decision issue "_firstWas)
	Set status = ..Http("POST", "/receipts/preview", ..Body(), , , .preview)
	If '$$$AssertEquals(status, 200, "the preview answers 200 ("_..Text(preview)_")") Quit 0
	Set cid = "c-receipt-timed-"_$Translate($ZTimeStamp, ",.")
	Set extra("X-Correlation-Id") = cid
	Set started = $ZHorolog
	Set status = ..Http("POST", "/receipts", ..Body(, , preview.basis.planId), ##class(Contrast.Test.Release).NewKey(), .extra, .answer)
	Set wall = ($ZHorolog - started) * 1000 \ 1
	If '$$$AssertEquals(status, 201, "the record answers 201 ("_..Text(answer)_")") Quit 0
	Set change = answer.change
	Do $$$AssertEquals(change.ordersGained_" ("_change.basketsGained_"), due now "_change.gainedDueNow_", lost "_change.ordersLost, "56 (121), due now 3, lost 0", "56 orders gained, the 3 due now among them, none lost")
	Do $$$AssertEquals(change.after.ready.orders_" ready, "_change.after.short.orders_" short, "_change.after.released.orders_" released", $Select(..LastDayCounts(): "140 ready, 88 short, 94 released", 1: "135 ready, 83 short, 94 released"), "the board after it")
	Do $$$AssertEquals(change.after.dueNow.ready_" ready to release, "_change.after.dueNow.short_" short", "3 ready to release, 0 short", "due now after it")
	Do $$$AssertEquals(..Shortages(change.shortages.continuing), "PART001 193 0", "candy canes: none due now; 193 orders due later blocked")
	Do $$$AssertEquals(..Shortages(change.shortages.opened), $Select(..LastDayCounts(): "PART008 15 0", 1: ""), "dark chocolate Santas: a shortage of their own, none due now, only when the last day counts")
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND partId = 'PART008'", ..#WS, generation) '= "", ..LastDayCounts(), "the Santas' shortage has its episode only when the last day counts")

	// The candy canes' shortage after the receipt, by the state it was in before.
	Set got = ..Value("SELECT evidenceRevision||' '||%EXACT(state)||' '||ISNULL(lastTrigger, 'none') FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND id = ?", ..#WS, episode)
	Set firstNow = ..Value("SELECT %EXACT(state) FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, first)
	Do $$$LogMessage("after the receipt: the candy canes' episode (evidence revision, state, last trigger) "_got_", its first decision issue "_firstNow)
	If was = "action_outstanding" {
		Do $$$AssertTrue((firstWas = "deciding") || (firstWas = "decided"), "the decision made: the first decision issue was decided ("_firstWas_")")
		Do $$$AssertEquals(got, "2 decision_required receipt", "the decision made, the receipt triggers a new one: evidence revision 2, a decision required, trigger receipt")
		Do $$$AssertEquals(firstNow, firstWas, "the first decision issue is left as it was ("_firstWas_")")
	} ElseIf $$$AssertEquals(was, "decision_required", "the candy canes' shortage waited for a decision or had one made before the receipt") {
		Do $$$AssertEquals(got, "2 decision_required none", "no decision made yet: the evidence moves to revision 2, a decision still required, no trigger")
		If $$$AssertTrue((firstWas '= "") && (",deciding,decided,superseded,cancelled,failed," '[ (","_firstWas_",")), "no decision made yet: the first decision issue was open ("_firstWas_")") {
			Do $$$AssertEquals(firstNow, "superseded", "the first decision issue, still open, is superseded")
		}
	}
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, "di-"_generation_"-PART001-1-r2"), 1, "its second decision issue is raised")

	// The time under the lock, from the record's own log line, against the request's own time and the steps listed.
	Set line = ..Value("SELECT TOP 1 Text FROM Ens_Util.Log WHERE Text LIKE ? ORDER BY ID DESC", "%""cid"":"""_cid_"""%""event"":""receipt_timed""%")
	If $$$AssertNotEquals(line, "", "the record wrote its timing line") {
		Set ms = +$Piece($Piece(line, " recorded in ", 2), " ms", 1), split = $Piece($Piece(line, "under the lock: ", 2), """", 1)
		Do $$$LogMessage("POST /receipts held the lock "_ms_" ms of the request's "_wall_" ms: "_split)
		Set parts = "", sum = 0, negative = ""
		For label = "input", "preview's run", "checks and preview", "rows", "plan", "publish", "figures", "plan rows", "shortage step", "answer and commit" {
			Set part(label) = ..Part(split, label)
			Set parts = parts_$Select(parts = "": "", 1: ", ")_label_" "_part(label)
			If (part(label) = "") || (part(label) < 0) Set negative = negative_" "_label
		}
		Do $$$AssertEquals(negative, "", "every step of the split is there and none is negative ("_parts_")")
		Set sum = part("checks and preview") + part("rows") + part("plan") + part("publish") + part("answer and commit")
		Do $$$AssertTrue(ms > 0, "the time under the lock is measured ("_ms_" ms)")
		Do $$$AssertTrue(ms <= wall, "the time under the lock ("_ms_" ms) is no longer than the request took ("_wall_" ms)")
		Do $$$AssertTrue(sum <= (ms + 5), "the steps listed ("_sum_" ms) fit in the time under the lock ("_ms_" ms)")
		Do $$$AssertTrue((part("input") + part("preview's run")) <= (part("checks and preview") + 2), "the preview's input and run fit in the checks and preview")
		Do $$$AssertTrue((part("figures") + part("plan rows") + part("shortage step")) <= (part("publish") + 3), "the publication's three steps fit in it")
	}
	Quit 1
}

/// The guide's fourth step on generation <var>generation</var>: the candy canes' first decision issue decided with the
/// rules' pick through the route, as the page sends it. The issue reaches the planner's choice, and the decision its
/// end, only through the hand-off worker, held while these tests run: the worker is let go until the decision is
/// delivered, at most <parameter>DECIDEWAIT</parameter> seconds for each, and held again afterwards. Returns 1 when
/// the decision is delivered.
Method Decide(generation As %Integer) As %Boolean
{
	Set episode = "se-"_generation_"-PART001-1", first = "di-"_generation_"-PART001-1-r1", decided = 0
	Set held = ..Value("SELECT Enabled FROM Ens_Config.Item WHERE Name = 'Contrast.BS.HandoffWorker' AND Production = 'SC.Core.BP.SCDefaultProduction'") = 0
	If held Do ##class(Contrast.Test.Release).ReleaseWorker(1)
	Try {
		Set state = ..Await(first, "awaiting_decision")
		If '$$$AssertEquals(state, "awaiting_decision", "the candy canes' first decision issue waits for the planner's choice within "_..#DECIDEWAIT_" seconds") Quit
		Set body = {"decisionIssueId": (first), "optionId": (..Value("SELECT rulesPick FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, first))}
		Do body.%Set("evidenceRevision", +..Value("SELECT evidenceRevision FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, first), "number")
		Set status = ..Http("POST", "/shortages/"_episode_"/decide", body, ##class(Contrast.Test.Release).NewKey(), , .answer)
		If '$$$AssertEquals(status, 202, "the guide's fourth step: the rules' pick is accepted ("_..Text(answer)_")") Quit
		Set decided = $$$AssertEquals(..Await(first, "decided"), "decided", "the decision is delivered within "_..#DECIDEWAIT_" seconds")
	} Catch ex {
		Do $$$AssertFailure("the fourth step threw: "_ex.DisplayString())
	}
	If held Do ##class(Contrast.Test.Release).HoldWorker()
	Do ..Settle()
	Quit decided
}

/// Waits, at most <parameter>DECIDEWAIT</parameter> seconds, until decision issue <var>id</var> of the base workspace
/// reads <var>state</var>, or a state past it; returns the state it reads then.
ClassMethod Await(id As %String, state As %String) As %String
{
	Set deadline = $ZHorolog + ..#DECIDEWAIT, past = ",superseded,cancelled,failed,"_$Select(state = "awaiting_decision": "deciding,decided,", 1: "")
	For {
		Set now = ..Value("SELECT %EXACT(state) FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, id)
		Quit:(now = state)||(past [ (","_now_","))||($ZHorolog > deadline)
		Hang 1
	}
	Quit now
}

/// Previews the release of the orders due now and approves it. <var>orders</var> is the count the preview must
/// give, and <var>positions</var>, when given, their queue positions. Returns 1 when the release stands.
Method Release(orders As %Integer, positions As %String = "") As %Boolean
{
	Set status = ..Http("POST", "/releases/preview", {"selection": "due_now"}, , , .preview)
	If '$$$AssertEquals(status, 200, "the release preview answers 200 ("_..Text(preview)_")") Quit 0
	Do $$$AssertEquals(preview.totals.orders, orders, "the release preview holds "_orders_" orders")
	If positions '= "" {
		Set got = "", iter = preview.orders.%GetIterator()
		While iter.%GetNext(, .order) { Set got = got_$Select(got = "": "", 1: ",")_order.position }
		Do $$$AssertEquals(got, positions, "the orders released are at positions "_positions)
	}
	Set status = ..Http("POST", "/releases", {"previewToken": (preview.previewToken)}, ##class(Contrast.Test.Release).NewKey(), , .answer)
	Quit $$$AssertEquals(status, 201, "the release answers 201 ("_..Text(answer)_")")
}

/// The new plan's lines against a preview's change: the orders and baskets in each state and the due-now counts are
/// the change's <code>after</code>; every order the change lists as gained is ready in the new plan, every one it lists
/// as lost is short or has no lasting stock, and every other order that was ready before is ready still.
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
		Set named(order.orderId) = "gained"
		If $ListGet($Get(b(order.orderId)), 2) = "ready" { Set gained = gained + 1 } Else { Set wrong = order.orderId }
	}
	Set iter = change.lost.orders.%GetIterator()
	While iter.%GetNext(, .order) {
		Set named(order.orderId) = "lost"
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
	Do $$$AssertEquals(kept + change.gained.total, +$Get(got("ready", "orders")), "the ready orders are those ready before less those lost ("_kept_"), plus those gained ("_change.gained.total_")")
}

/// An error answer: its status, its code and, when given, its field and reason.
Method AssertError(status As %Integer, answer, httpStatus As %Integer, code As %String, field As %String, reason As %String, what As %String)
{
	Do $$$AssertEquals(status, httpStatus, what_": HTTP "_httpStatus_" ("_..Text(answer)_")")
	Do $$$AssertEquals($Select($IsObject(answer) && (answer.%GetTypeOf("code") = "string"): answer.code, 1: ""), code, what_": "_code)
	If field '= "" {
		Set details = $Select($IsObject(answer) && (answer.%GetTypeOf("details") = "object"): answer.details, 1: {})
		Do $$$AssertEquals(details.field_" "_details.reason, field_" "_reason, what_": field and reason")
	}
}

/// Asserts that nothing of the snapshot of <class>Contrast.Test.Release</class> moved since <var>before</var>; with
/// <var>own</var>, the audit events counted are only those of the test's own requests, as
/// <method>Contrast.Test.Release:Own</method> names them.
Method AssertUnchanged(before As %List, what As %String, own As %String = "")
{
	Set now = ##class(Contrast.Test.Release).Snapshot(own)
	For i = 1:1:$ListLength(before) {
		Set entry = $List(before, i)
		Do $$$AssertEquals($List($List(now, i), 2), $List(entry, 2), what_" left "_$List(entry, 1)_" as it was")
	}
}

/// The number of answers stored for keys in the base workspace's generation.
ClassMethod StoredKeys() As %Integer
{
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.RequestKey WHERE workspaceId = ? AND generation = ?", ..#WS, ..Ws("generation"))
}

/// 1 when the base workspace is as a fresh install leaves it for these tests: nothing released and the guide's
/// shipment not received in its generation; with <var>untouched</var> 1, no shipment at all received in it. When it is
/// not, the workspace is reset first.
Method Fresh(untouched As %Boolean = 0) As %Boolean
{
	Set released = ..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ? AND generation = ?", ..#WS, ..Ws("generation"))
	If (released = 0) && '..Received(untouched) Quit 1
	If '..Reset() Quit 0
	Set released = ..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ? AND generation = ?", ..#WS, ..Ws("generation"))
	Quit $$$AssertEquals(released_" "_..Received(untouched), "0 0", "after the reset nothing is released and "_$Select(untouched: "no shipment is", 1: "the guide's shipment is not")_" received")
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

/// Waits, at most 30 seconds, until the workspace's audit trail has stood still for three seconds, no receipt's
/// effects are still being computed and no decision issue of the workspace is being analysed, so the work a reset or
/// an earlier change set off is done before a test counts the rows or the effect cache: the effects an earlier receipt
/// left for after its commit, and the analyses the product runs for the decision issues a receipt raised. The product
/// ends an analysis by itself, held worker or not, and its end writes the analysis's audit rows, at intervals the
/// audit trail's stillness alone does not tell from the end of the work.
ClassMethod Settle()
{
	Set deadline = $ZHorolog + 30, last = -1, still = 0
	While ($ZHorolog < deadline) && ((still < 3) || $Data(^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS)) || ..Analysing()) {
		Set count = ..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ?", ..#WS)
		Set still = $Select(count = last: still + 1, 1: 0), last = count
		Hang 1
	}
}

/// 1 while a decision issue of the workspace, of any generation, is being analysed by the product.
ClassMethod Analysing() As %Boolean
{
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND state = 'analysing'", ..#WS) > 0
}

/// 1 when the guide's shipment has a receipt in the workspace's generation; with <var>any</var> 1, when any shipment
/// has one.
ClassMethod Received(any As %Boolean = 0) As %Boolean
{
	If any Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ?", ..#WS, ..Ws("generation")) > 0
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ? AND shipmentId = ?", ..#WS, ..Ws("generation"), ..#SHIPMENT) > 0
}

/// A receipt's body: the guide's shipment and its one line, with <var>quantity</var> and <var>expiry</var>, and
/// <code>basedOnPlanId</code> when <var>planId</var> is given.
ClassMethod Body(quantity As %Integer = 117, expiry As %String = {..#EXPIRY}, planId As %String = "") As %DynamicObject
{
	Set line = {"partId": (..#PART), "expiryDate": (expiry)}
	Do line.%Set("quantity", quantity, "number")
	Set body = {"shipmentId": (..#SHIPMENT)}
	If planId '= "" Do body.%Set("basedOnPlanId", planId)
	Do body.%Set("lines", [(line)])
	Quit body
}

/// The body of <method>Body</method> as JSON text with its line's <var>name</var> set to <var>value</var> (of JSON
/// type <var>type</var> when given), or removed when <var>type</var> is <code>remove</code>.
ClassMethod LineCase(name As %String, value As %String, type As %String = "") As %String
{
	Set body = ..Body(), line = body.lines.%Get(0)
	If type = "remove" {
		Do line.%Remove(name)
	} ElseIf type = "" {
		Do line.%Set(name, value)
	} Else {
		Do line.%Set(name, value, type)
	}
	Quit body.%ToJSON()
}

/// The cached effect <var>text</var> as the API's <code>ConditionalEffect</code> should carry it, as canonical JSON:
/// <code>computed</code>, the six counts (null when it was not computed), the basis, and the parts the orders it
/// costs become short of, each with the product's name (null when it was not computed).
ClassMethod ExpectedEffect(text As %String) As %String
{
	Set effect = ##class(%DynamicObject).%FromJSON(text), computed = ''effect.computed
	Set out = {}
	Do out.%Set("computed", computed, "boolean")
	For key = "ordersGained", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets" {
		If computed { Do out.%Set(key, effect.%Get(key), "number") } Else { Do out.%Set(key, "", "null") }
	}
	Do out.%Set("basis", "verified_receipt_with_expiry")
	If computed {
		Set lost = [], iter = effect.lostByPart.%GetIterator()
		While iter.%GetNext(, .entry) {
			Set one = {"partId": (entry.partId)}
			Set name = ..Value("SELECT name FROM SC_Data.Product WHERE uid = ?", entry.partId)
			If name = "" { Do one.%Set("partName", "", "null") } Else { Do one.%Set("partName", name) }
			Do one.%Set("orders", entry.orders, "number"), one.%Set("baskets", entry.baskets, "number")
			Do lost.%Push(one)
		}
		Do out.%Set("lostByPart", lost)
	} Else {
		Do out.%Set("lostByPart", "", "null")
	}
	Quit ..Canonical(out)
}

/// The milliseconds a timing line's split gives the step <var>label</var> ("<var>label</var> 123 ms"), or "" when it
/// gives none.
ClassMethod Part(split As %String, label As %String) As %String
{
	Set matcher = ##class(%Regex.Matcher).%New("(?:^|, |\()"_label_" (-?[0-9]+) ms")
	Set matcher.Text = split
	Quit $Select(matcher.Locate(): +matcher.Group(1), 1: "")
}

/// One request through the gateway, as <class>Contrast.Test.Release</class> sends it.
ClassMethod Http(method As %String, path As %String, body = "", key As %String = "", ByRef extra, Output answer As %DynamicObject, Output headers, Output text As %String) As %Integer
{
	Quit ##class(Contrast.Test.Release).Http(method, path, body, key, .extra, .answer, .headers, .text)
}

/// The short parts of a change's list as "partId ordersBlocked dueNowBlocked", one per part, joined by "; ".
ClassMethod Shortages(parts As %DynamicArray) As %String
{
	Set out = "", iter = parts.%GetIterator()
	While iter.%GetNext(, .part) { Set out = out_$Select(out = "": "", 1: "; ")_part.partId_" "_part.ordersBlocked_" "_part.dueNowBlocked }
	Quit out
}

/// 1 when every item of <var>items</var> has <var>field</var> as a string that is not empty.
ClassMethod Named(items As %DynamicArray, field As %String) As %Boolean
{
	Set ok = 1, iter = items.%GetIterator()
	While iter.%GetNext(, .item) { If (item.%GetTypeOf(field) '= "string") || (item.%Get(field) = "") Set ok = 0 }
	Quit ok
}

/// The keys of an object, in their order, joined by commas.
ClassMethod Keys(object) As %String
{
	If '$IsObject(object) Quit ""
	Set out = "", iter = object.%GetIterator()
	While iter.%GetNext(.key) { Set out = out_$Select(out = "": "", 1: ",")_key }
	Quit out
}

/// The canonical JSON text of a value, so two answers compare whatever the order of their keys.
ClassMethod Canonical(value As %DynamicAbstractObject) As %String
{
	Quit ##class(Contrast.Engine).Module().canonical."canonical_json"(value.%ToJSON())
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

/// The number of effects the base workspace's cache holds under the plan <var>planId</var> of <var>generation</var>.
ClassMethod PlanEffects(generation As %Integer, planId As %String) As %Integer
{
	Set n = 0, id = ""
	For {
		Set id = $Order(^Contrast.Effect(..#WS, generation, planId, id))
		Quit:id=""
		Set n = n + 1
	}
	Quit n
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
	Do ##class(Contrast.Test.Release).Own("")
	Kill ^Contrast.Test("fail", "receiptPlan")
	Quit $$$OK
}

/// Before each test, stops the correlation ids an earlier test gave its own requests, and waits up to 30 seconds for
/// the checks the receipt routes ask for.
Method OnBeforeOneTest(testname As %String) As %Status
{
	Do ##class(Contrast.Test.Release).Own("")
	Do ##class(Contrast.Test.Release).Ready("data,python,plan", 30, .failing)
	Quit $$$OK
}

}
