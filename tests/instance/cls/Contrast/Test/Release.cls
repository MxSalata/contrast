/// <p><b>In short.</b> Proves a release on the table route through the gateway, and the test hooks of the workspace,
/// the release and the hand-off worker. <code>scripts/checks/run.sh</code> runs each test method on the fixture its row
/// of the id table names. It never types a reference figure in (each is read by its key from the copied
/// <code>extras.json</code>), and no two cases that release or cancel share a method.</p>
/// Instance tests of a release on the table route, and of the test hooks of the workspace, the release and the
/// hand-off worker.
/// <p><method>TestThinSlice</method> runs on a fresh install in its first state (the base workspace of the friday
/// scenario, generation 1, plan revision 1, no events) with the hooks off. It previews and approves the orders at queue
/// positions 1 to 3 through the gateway, as a person on the page does, and compares what the approval wrote with the
/// reference's figures, every one read by its key from the copy of <code>extras.json</code> the harness puts in the
/// container.</p>
/// <p>The other tests run with <code>CONTRAST_TEST_MODE</code> 1 on an instance of their own, which they change: they
/// release orders and record receipts in the base workspace. Each reads the order ids and counts it needs from the
/// current plan and from the answers, never from the reference, so they may run in any order on one instance; only
/// <method>TestLongPreview</method> needs every open order still unreleased, so it runs before any release.</p>
/// <p>The hand-off worker's production item is held while the tests run, so no hand-off is delivered in the background
/// between a test's two counts of the workspace's rows.</p>
/// <p>The tests of the release of the orders due now each need an instance as their row in the id table makes it, and
/// say so when they find another: on F1, <method>TestPreviewReservesNothing</method>; on a fresh F1 in test mode, each
/// on its own, <method>TestApprove</method>, <method>TestNoExternalCallInTransaction</method>,
/// <method>TestIdempotency</method>, <method>TestIdempotencyShortPause</method>,
/// <method>TestIdempotencyLongPause</method>, <method>TestTwoTabs</method>, <method>TestParallel</method>,
/// <method>TestStale</method> and <method>TestFailBeforeCommit</method>; on F2, the release of the orders due now
/// already made through the routes, <method>TestNothingReady</method>, <method>TestReservationMirror</method> and
/// <method>TestAfterDueNow</method>, which only read, and on an F2 of its own each, <method>TestCancel</method> and
/// <method>TestCancelAfterPackingStart</method>. Every case that releases or cancels has a method of its own, so it
/// starts on a fixture no other case has touched; only <method>TestStale</method> runs four refusals on one F1, each
/// with its setting put back and the instance ready again before the next. Every figure they compare is read by its
/// key from the reference's <code>extras.json</code>.</p>
Class Contrast.Test.Release Extends %UnitTest.TestCase
{

/// 1 when <method>OnBeforeAllTests</method> disabled the worker's production item, so it is enabled again afterwards.
Property WorkerHeld As %Boolean [ InitialExpression = 0 ];

/// The workspace the tests work on: the base workspace, which the scenario friday names.
Parameter WS = "base";

/// Where the harness copies the reference's figures before every test.
Parameter EXTRAS = "/tmp/contrast-reference/extras.json";

/// A workspace of the worker's test, removed afterwards.
Parameter WORKERWS = "release-test-worker";

/// A workspace of the settings test that is not active, removed afterwards.
Parameter EXPIREDWS = "release-test-expired";

/// The correlation id of the rows the tests write themselves.
Parameter CID = "c-release-test-000000000000001";

/// The role of the product's workflow that holds the packing tasks.
Parameter ROLE = "ContrastPacking";

/// The product's cube of its inventory lots, whose measure <code>availableQuantity</code> is the lots' quantity less
/// their reserved quantity.
Parameter INVENTORYCUBE = "ProductInventoryCube";

/// The tables whose rows of the workspace a refused or failed change must leave as they were.
Parameter TABLES = "Release,Reservation,PackingTask,Handoff,Operation,Preview,AuditEvent,Receipt,ReceiptLine,PlanRun,RequestKey";

/// The tables among <parameter>TABLES</parameter> whose rows' states only a request changes.
Parameter STATES = "Release,Reservation,Preview";

/// The audit events only a request writes (an approval, a cancellation, a reset), never the hand-off worker or the
/// product's loop, so none may appear while a refused request runs, whatever correlation id it carries.
Parameter REQUESTONLY = "release_approved,release_cancelled,workspace_reset";

/// AC-22: positions 1 to 3 previewed by id and approved on F1. The release, its 17 reservations and its packing task;
/// plan revision 2 against the reference; the hand-off rows the packing route and the mirror setting call for.
Method TestThinSlice()
{
	Set x = ..Extras()
	If '$$$AssertTrue($IsObject(x), "the reference's figures are readable at "_..#EXTRAS) Quit
	Set rf = x.releaseOfFirstThree

	// The first state: the base workspace's generation, revisions and plan, and the plan against Friday's figures.
	Set generation = ..Ws("generation"), revision = ..Ws("revision"), planRevision = ..Ws("planRevision")
	Set planBefore = ..Ws("currentPlanId"), releasesTotal = ..Ws("releasesTotal")
	Do $$$AssertEquals(generation, 1, "F1: generation 1")
	Do $$$AssertEquals(revision, 0, "F1: workspace revision 0")
	Do $$$AssertEquals(planRevision, 1, "F1: plan revision 1")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS), 0, "F1: no release yet")
	Do ..AssertStates(planBefore, x.fridayStatesByDueGroup, "F1's plan")
	Do ..AssertShort(planBefore, x.shortageFriday, "F1's plan")

	// The orders, in queue order, read from the reference; they are positions 1 to 3 of the plan in force.
	Set ids = [], picks = 0, units = 0, baskets = 0
	Set iter = rf.orders.%GetIterator()
	While iter.%GetNext(, .order) {
		Do ids.%Push(order.orderId)
		Do $$$AssertEquals(..Value("SELECT position FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND orderId = ?", ..#WS, planBefore, order.orderId), order.position, "order "_order.orderId_" is at position "_order.position)
		Set baskets = baskets + order.remainingBaskets
		Set it2 = order.picks.%GetIterator()
		While it2.%GetNext(, .pick) {
			Set picks = picks + 1, units = units + pick.qty
			Set want(order.orderId, pick.lot) = $ListBuild(pick.part, pick.qty)
			If pick.kind = "supplied" Set supplied(pick.lot) = ""
		}
	}
	Set lots = rf.reservations.%Size()
	Do $$$AssertEquals(ids.%Size(), rf.counts.released.orders, "the reference's orders are its released orders")
	Do $$$AssertEquals(baskets, rf.counts.released.baskets, "the reference's baskets are its released baskets")

	// POST /releases/preview, then POST /releases with a new key, once the checks the routes ask for pass.
	If '..AwaitReady("data,python,plan", 30) Quit
	Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .answer, .headers)
	If '$$$AssertEquals(status, 200, "the preview answers 200: "_..Text(answer)) Quit
	Set token = answer.previewToken
	Do $$$AssertTrue($Match(token, "pv-[0-9a-f]{32}"), "the preview token has its form")
	Do ..AssertTotals(answer.totals, ids.%Size(), baskets, units, lots, "the preview")
	Do $$$AssertEquals(answer.excluded.%Size(), 0, "the preview excludes nothing")
	Set key = ..NewKey()
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, key, , .answer, .headers)
	If '$$$AssertEquals(status, 201, "the approval answers 201: "_..Text(answer)) Quit
	Set releaseId = answer.release.releaseId, n = ..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS)
	Do $$$AssertEquals(releaseId, "rel-"_generation_"-1", "the first release of the generation")
	Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/releases/"_releaseId, "Location names the release")
	Do $$$AssertEquals(n, 1, "one release row")

	// The release row and its reservations, by lot equal to the reference's.
	Set rs = ..Rows("SELECT state, orderCount, basketCount, unitCount, lotCount, planIdBefore, planIdAfter FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ..#WS, releaseId)
	If '$$$AssertTrue(rs.%Next(), "the release row exists") Quit
	Do $$$AssertEquals(rs.state, "released", "the release is released")
	Do $$$AssertEquals(rs.orderCount, ids.%Size(), "the release's orders")
	Do $$$AssertEquals(rs.basketCount, baskets, "the release's baskets")
	Do $$$AssertEquals(rs.unitCount, units, "the release's units")
	Do $$$AssertEquals(rs.lotCount, lots, "the release's lots")
	Do $$$AssertEquals(rs.planIdBefore, planBefore, "planIdBefore is the plan the release was approved on")
	Set planAfter = rs.planIdAfter
	Do $$$AssertEquals(planAfter, "pl-"_generation_"-"_(planRevision + 1), "planIdAfter is the next plan revision")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ? AND state = 'active'", ..#WS, releaseId), picks, "one active reservation per pick")
	Set rs = ..Rows("SELECT orderId, lotId, partId, quantity FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ?", ..#WS, releaseId)
	While rs.%Next() {
		Set w = $Get(want(rs.orderId, rs.lotId))
		Do $$$AssertEquals($ListBuild(rs.partId, rs.quantity), w, "reservation "_rs.orderId_" "_rs.lotId_" is the reference's pick")
		Set byLot(rs.lotId) = $Get(byLot(rs.lotId)) + rs.quantity
	}
	Set iter = rf.reservations.%GetIterator()
	While iter.%GetNext(, .r) {
		Do $$$AssertEquals($Get(byLot(r.lotId)), r.quantity, "units reserved on lot "_r.lotId)
		Kill byLot(r.lotId)
	}
	Do $$$AssertEquals($Order(byLot("")), "", "no lot reserved beyond the reference's")

	// The packing task with its manifest and subject.
	Set taskId = "pk-"_generation_"-1"
	Set rs = ..Rows("SELECT releaseId, state, subject FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND id = ?", ..#WS, taskId)
	If $$$AssertTrue(rs.%Next(), "the packing task "_taskId_" exists") {
		Do $$$AssertEquals(rs.releaseId, releaseId, "the packing task is the release's")
		Do $$$AssertEquals(rs.subject, "Contrast packing "_..#WS_"/"_taskId, "the packing task's subject")
		Set taskState = rs.state
	}
	Set manifest = ..Manifest(taskId)
	If $$$AssertTrue($IsObject(manifest), "the packing task holds its manifest") {
		Do $$$AssertEquals(manifest.orders.%Size(), ids.%Size(), "the manifest's orders")
		Do ..AssertTotals(manifest.totals, ids.%Size(), baskets, units, lots, "the manifest")
	}

	// Plan revision 2 against the reference.
	Do $$$AssertEquals(..Ws("planRevision"), planRevision + 1, "plan revision "_(planRevision + 1))
	Do $$$AssertEquals(..Ws("currentPlanId"), planAfter, "the plan in force is the release's planIdAfter")
	Set rs = ..Rows("SELECT readyOrders, shortOrders, noLastingStockOrders, releasedOrders, readyBaskets, cause FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND id = ?", ..#WS, planAfter)
	If $$$AssertTrue(rs.%Next(), "the plan run "_planAfter_" exists") {
		Do $$$AssertEquals(rs.readyOrders, rf.counts.ready.orders, "ready orders")
		Do $$$AssertEquals(rs.shortOrders, rf.counts.short.orders, "short orders")
		Do $$$AssertEquals(rs.noLastingStockOrders, rf.counts."no_lasting_stock".orders, "orders with no lasting stock")
		Do $$$AssertEquals(rs.releasedOrders, rf.counts.released.orders, "released orders")
		Do $$$AssertEquals(rs.readyBaskets, rf.counts.ready.baskets, "ready baskets")
		Do $$$AssertEquals(rs.cause, "release", "the plan's cause is the release")
	}
	Do ..AssertStates(planAfter, rf.statesByDueGroup, "plan revision "_(planRevision + 1))
	Do ..AssertChanges(planBefore, planAfter, rf.againstFriday)
	Do ..AssertShort(planAfter, rf.shortParts, "plan revision "_(planRevision + 1))

	// The workspace and its audit.
	Do $$$AssertEquals(..Ws("revision"), 1, "workspace revision 1")
	Do $$$AssertEquals(..Ws("releasesTotal"), releasesTotal + 1, "releases total plus 1")
	Do $$$AssertEquals(..Audits("release_approved", releaseId), 1, "one audit release_approved")
	Do $$$AssertEquals(..Audits("plan_published", planAfter), 1, "one audit plan_published for "_planAfter)

	// GET /releases/{releaseId} answers the same release.
	Set status = ..Http("GET", "/releases/"_releaseId, "", "", , .answer)
	If $$$AssertEquals(status, 200, "GET /releases/{releaseId} answers 200: "_..Text(answer)) {
		Do $$$AssertEquals(answer.release.releaseId, releaseId, "GET /releases/{releaseId} answers the release")
		Do $$$AssertEquals(answer.release.state, "released", "GET /releases/{releaseId}: released")
		Do ..AssertTotals(answer.release.totals, ids.%Size(), baskets, units, lots, "GET /releases/{releaseId}")
		Do $$$AssertEquals(answer.release.orders.%Size(), ids.%Size(), "GET /releases/{releaseId}: the orders")
		Do $$$AssertEquals(answer.release.packingTask.packingTaskId, taskId, "GET /releases/{releaseId}: the packing task")
	}

	// The hand-off rows, by existence: the worker may have taken them already.
	Set route = ##class(Contrast.Setup).Setting("CONTRAST_PACKING_ROUTE")
	Set packingRows = ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND objectId = ? AND kind %STARTSWITH 'packing_task_'", ..#WS, taskId)
	Set createRows = ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND objectId = ? AND kind = 'packing_task_create'", ..#WS, taskId)
	If route = "table" {
		Do $$$AssertEquals($Get(taskState), "open", "table route: the packing task is open")
		Do $$$AssertEquals(packingRows, 0, "table route: no packing hand-off")
	} Else {
		Do $$$AssertTrue((",pending,open,") [ (","_$Get(taskState)_","), "workflow route: the packing task is pending or open")
		Do $$$AssertEquals(createRows, 1, "workflow route: one packing_task_create row")
	}
	Set mirrorRows = ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'reservation_mirror'", ..#WS)
	Set lot = "", count = 0, mirrored = 0
	For { Set lot = $Order(supplied(lot)) Quit:lot=""  Set count = count + 1, mirrored = mirrored + ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'reservation_mirror' AND objectId = ?", ..#WS, lot) }
	If ##class(Contrast.Setup).Setting("CONTRAST_RESERVATION_MIRROR") = "1" {
		Do $$$AssertEquals(mirrorRows, count, "mirror on: one reservation_mirror row per supplied lot touched")
		Do $$$AssertEquals(mirrored, count, "mirror on: each supplied lot touched has its row")
	} Else {
		Do $$$AssertEquals(mirrorRows, 0, "mirror off: no reservation_mirror row")
	}
}

/// Each hook refused with test mode 0, writing nothing, and the fail point not read: an approval with
/// <code>release_commit</code> set goes through and leaves the node. The stored test mode is put back on every path.
Method TestHooksRefusedOutsideTestMode()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_TEST_MODE")
	Set holder = $Data(^Contrast.TestFailAt("release_commit"), was)
	Try {
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_TEST_MODE", "0")
		Do $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "0", "test mode is 0 for this test")
		Set before = ..Snapshot()
		Set shelf = ..Ws("shelfLifeDays")
		Do ..AssertRefusedOff(##class(Contrast.Workspace).TestSettings(..#WS, {"shelfLifeDays": ($Select(shelf < 365: shelf + 1, 1: shelf - 1))}), "TestSettings")
		Do ..AssertRefusedOff(##class(Contrast.Workspace).TestPause(..#WS, 5), "TestPause")
		Lock +^Contrast.Lock(..#WS):0
		Set free = $Test
		If free Lock -^Contrast.Lock(..#WS)
		Do $$$AssertTrue(free, "TestPause refused: nobody holds the workspace lock")
		Set shipment = ..Shipment("SHIPPED")
		Do ..AssertRefusedOff(..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, ..ShipmentLines(shipment)), "TestReceipt")
		Do ..AssertRefusedOff(..Hook("Contrast.BS.HandoffWorker", "TestRun"), "TestRun")
		Do ..AssertUnchanged(before, "the refused hooks")

		// The fail point is never read with test mode 0.
		Set ^Contrast.TestFailAt("release_commit") = 1
		Set ids = ..ReadyOrders(1)
		Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .answer)
		If $$$AssertEquals(status, 200, "a preview answers 200: "_..Text(answer)) {
			Set status = ..Http("POST", "/releases", {"previewToken": (answer.previewToken)}, ..NewKey(), , .answer)
			Do $$$AssertEquals(status, 201, "with test mode 0 the approval ignores release_commit: "_..Text(answer))
		}
		Do $$$AssertEquals($Data(^Contrast.TestFailAt("release_commit")), 1, "the node is left as it was")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("release_commit")
	If holder Set ^Contrast.TestFailAt("release_commit") = was
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "test mode is 1 again")
}

/// TestSettings: one settings event writes the setting, revision plus 1, a new plan whose rules digest the workspace
/// takes, and the audits <code>settings_changed</code> and <code>plan_published</code>. Equal values write nothing;
/// each refusal writes nothing: the settings' own, a workspace with no row, a call inside a transaction, a workspace
/// that is not active. The other changeable keys, each changed and put back; only <code>aiPreference</code> leaves the
/// rules digest alone. Every setting is put back by a second event.
Method TestSettingsEvent()
{
	If '..InTestMode() Quit
	Set shelf = ..Ws("shelfLifeDays"), hash = ..Ws("rulesHash"), revision = ..Ws("revision"), planRevision = ..Ws("planRevision")
	Set generation = ..Ws("generation"), changed = ..Audits("settings_changed")
	Set other = $Select(shelf < 365: shelf + 1, 1: shelf - 1)
	Set sc = ##class(Contrast.Workspace).TestSettings(..#WS, {"shelfLifeDays": (other)})
	If '$$$AssertStatusOK(sc, "TestSettings answers OK") Quit
	Set planId = ..Ws("currentPlanId")
	Do $$$AssertEquals(..Ws("shelfLifeDays"), other, "the setting is written")
	Do $$$AssertEquals(..Ws("revision"), revision + 1, "revision plus 1")
	Do $$$AssertEquals(..Ws("planRevision"), planRevision + 1, "plan revision plus 1")
	Do $$$AssertEquals(planId, "pl-"_generation_"-"_(planRevision + 1), "the new plan is in force")
	Do $$$AssertNotEquals(..Ws("rulesHash"), hash, "the rules digest moved with the setting")
	Do $$$AssertEquals(..Ws("rulesHash"), ..Value("SELECT rulesHash FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND id = ?", ..#WS, planId), "the workspace's rules digest is the plan's")
	Do $$$AssertEquals(..Value("SELECT cause FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND id = ?", ..#WS, planId), "settings", "the plan's cause is the settings")
	Do $$$AssertEquals(..Audits("settings_changed"), changed + 1, "one audit settings_changed")
	Do $$$AssertEquals(..Audits("plan_published", planId), 1, "one audit plan_published")
	// An audit row's seq counts within its generation: the newest row is read in the generation the change was made in.
	Set detail = ..Json(..Value("SELECT TOP 1 detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND generation = ? AND type = 'settings_changed' ORDER BY seq DESC", ..#WS, generation))
	If $$$AssertTrue($IsObject(detail), "the audit's detail is JSON") {
		Do $$$AssertEquals(detail.before.shelfLifeDays, shelf, "the audit holds the value before")
		Do $$$AssertEquals(detail.after.shelfLifeDays, other, "the audit holds the value after")
	}

	// Equal values: nothing written.
	Set before = ..Snapshot()
	Do $$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(..#WS, {"shelfLifeDays": (other)}), "equal values answer OK")
	Do ..AssertUnchanged(before, "equal values")

	// The refusals, each writing nothing.
	Set cases = 0
	Set cases($Increment(cases)) = $ListBuild("{""scenario"": ""monday""}", "scenario", "unknown")
	Set cases($Increment(cases)) = $ListBuild("{""colour"": ""red""}", "colour", "unknown")
	Set cases($Increment(cases)) = $ListBuild("{""shelfLifeDays"": 366}", "shelfLifeDays", "out_of_range")
	Set cases($Increment(cases)) = $ListBuild("{""shelfLifeDays"": ""30""}", "shelfLifeDays", "malformed")
	Set cases($Increment(cases)) = $ListBuild("{}", "settings", "missing")
	Set cases($Increment(cases)) = $ListBuild("{""priorityRule"": ""newest_first""}", "priorityRule", "out_of_range")
	Set cases($Increment(cases)) = $ListBuild("{""planningDate"": ""11/12/2026""}", "planningDate", "malformed")
	For i = 1:1:cases {
		Set text = $List(cases(i), 1), sc = ##class(Contrast.Workspace).TestSettings(..#WS, ..Json(text))
		Do ..AssertRefused(sc, "bad_request", $List(cases(i), 2), $List(cases(i), 3), "settings "_text)
	}
	Set sc = ##class(Contrast.Workspace).TestSettings("no-such-workspace", {"shelfLifeDays": 30})
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "not_found", "a workspace with no row is not_found")
	TStart
	Set sc = ##class(Contrast.Workspace).TestSettings(..#WS, {"shelfLifeDays": (shelf)})
	Set level = $TLevel
	TRollback
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "server_error", "a call inside a transaction is server_error")
	Do $$$AssertEquals(level, 1, "and leaves the caller's transaction as it was")
	Set ws = ..#EXPIREDWS
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
	Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 0)
	Do ..Exec("UPDATE Contrast_Data.Workspace SET state = 'expired' WHERE id = ?", ws)
	Set sc = ##class(Contrast.Workspace).TestSettings(ws, {"shelfLifeDays": ($Select(..Value("SELECT shelfLifeDays FROM Contrast_Data.Workspace WHERE id = ?", ws) < 365: 365, 1: 0))})
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details), "invalid_state", "a workspace that is not active is invalid_state")
	Do $$$AssertEquals($Select($IsObject($Get(details)): details.state, 1: ""), "expired", "details.state is the row's state")
	Do $$$AssertEquals(..Value("SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", ws), 0, "the workspace that is not active is left as it was")
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
	Do ..AssertUnchanged(before, "the refused settings")

	// Put back: the rules digest is the first one again.
	Do $$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(..#WS, {"shelfLifeDays": (shelf)}), "the setting is put back")
	Do $$$AssertEquals(..Ws("rulesHash"), hash, "the rules digest is the first one again")

	// The other keys: each change is one event; aiPreference alone leaves the rules digest as it was.
	Set basis = ..Ws("overdueBasis"), zone = ..Ws("timeZone"), ai = ..Ws("aiPreference")
	Set cases = 0
	Set cases($Increment(cases)) = $ListBuild("overdueBasis", basis, $Select(basis = "past_committed": "past_eta", 1: "past_committed"), 1)
	Set cases($Increment(cases)) = $ListBuild("timeZone", zone, $Select(zone = "Europe/London": "Europe/Dublin", 1: "Europe/London"), 1)
	Set cases($Increment(cases)) = $ListBuild("aiPreference", ai, $Select(ai = "live": "rules", 1: "live"), 0)
	For i = 1:1:cases {
		Set name = $List(cases(i), 1), was = $List(cases(i), 2), next = $List(cases(i), 3), moves = $List(cases(i), 4)
		Set revision = ..Ws("revision"), changed = ..Audits("settings_changed")
		Set settings = {}
		Do settings.%Set(name, next)
		If '$$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(..#WS, settings), name_" "_next_" answers OK") Continue
		Do $$$AssertEquals(..Ws(name), next, name_" is written")
		Do $$$AssertEquals(..Ws("revision"), revision + 1, name_": revision plus 1")
		Do $$$AssertEquals(..Audits("settings_changed"), changed + 1, name_": one audit settings_changed")
		If moves {
			Do $$$AssertNotEquals(..Ws("rulesHash"), hash, name_": the rules digest moved")
		} Else {
			Do $$$AssertEquals(..Ws("rulesHash"), hash, name_": the rules digest is left as it was")
		}
		Do settings.%Set(name, was)
		Do $$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(..#WS, settings), name_" is put back")
		Do $$$AssertEquals(..Ws("rulesHash"), hash, name_" put back: the rules digest is the first one again")
	}
}

/// TestPause: while another process holds the workspace lock, POST /releases/preview and a settings event answer
/// <code>workspace_busy</code>; once it lets go the route works. The hook's own refusals, and its
/// <code>workspace_busy</code> when its process cannot take the lock.
Method TestPauseHoldsTheLock()
{
	If '..InTestMode() Quit
	Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
	Set ids = ..ReadyOrders(1)
	Set sc = ##class(Contrast.Workspace).TestPause(..#WS, wait + 6)
	If '$$$AssertStatusOK(sc, "TestPause answers OK once the lock is held") Quit
	Lock +^Contrast.Lock(..#WS):0
	Set free = $Test
	If free Lock -^Contrast.Lock(..#WS)
	Do $$$AssertNotTrue(free, "the workspace lock is held by another process")
	Set sc = ##class(Contrast.Workspace).TestSettings(..#WS, {"shelfLifeDays": (..Ws("shelfLifeDays") + 1)})
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "workspace_busy", "a settings event answers workspace_busy")
	Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .answer)
	Do $$$AssertEquals(status, 503, "POST /releases/preview answers 503 while the lock is held")
	Do $$$AssertEquals(..Code(answer), "workspace_busy", "POST /releases/preview answers workspace_busy")
	Lock +^Contrast.Lock(..#WS):(wait + 20)
	Set got = $Test
	If got Lock -^Contrast.Lock(..#WS)
	Do $$$AssertTrue(got, "the holder lets go of the lock")
	Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .answer)
	Do $$$AssertEquals(status, 200, "POST /releases/preview answers 200 afterwards: "_..Text(answer))

	For seconds = 0, 121 {
		Set sc = ##class(Contrast.Workspace).TestPause(..#WS, seconds)
		Set code = ##class(Contrast.Engine).ErrorCode(sc, .details)
		Do $$$AssertEquals(code, "bad_request", seconds_" seconds refused as bad_request")
		Do $$$AssertEquals($Select($IsObject($Get(details)): details.field, 1: ""), "seconds", seconds_" seconds: the field")
		Do $$$AssertEquals($Select($IsObject($Get(details)): details.reason, 1: ""), "out_of_range", seconds_" seconds: the reason")
	}
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(##class(Contrast.Workspace).TestPause("no-such-workspace", 2)), "not_found", "a workspace with no row is not_found")

	// The pause's own process cannot take the lock this process holds: workspace_busy.
	Lock +^Contrast.Lock(..#WS):(wait + 20)
	If $$$AssertTrue($Test, "this process holds the workspace lock") {
		Set sc = ##class(Contrast.Workspace).TestPause(..#WS, 2)
		Lock -^Contrast.Lock(..#WS)
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "workspace_busy", "a pause that cannot take the lock answers workspace_busy")
	}
}

/// TestReceipt: the receipt of a shipped shipment, its lines and lots, revision plus 1, the audit and a new plan. The
/// same shipment again is refused as received.
Method TestReceiptRecorded()
{
	If '..InTestMode() Quit
	Set shipment = ..Shipment("SHIPPED")
	If '$$$AssertNotEquals(shipment, "", "a shipped shipment with no receipt exists") Quit
	Set lines = ..ShipmentLines(shipment)
	Set generation = ..Ws("generation"), revision = ..Ws("revision"), planRevision = ..Ws("planRevision"), planningDate = ..Ws("planningDate")
	Set recorded = ..Audits("receipt_recorded")
	Set sc = ..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, lines)
	If '$$$AssertStatusOK(sc, "TestReceipt answers OK") Quit
	Set rs = ..Rows("SELECT id, kind, receivedDate, planningDate FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ? AND shipmentId = ?", ..#WS, generation, shipment)
	If '$$$AssertTrue(rs.%Next(), "the receipt row exists") Quit
	Set receiptId = rs.id
	Do $$$AssertTrue($Match(receiptId, "rc-"_generation_"-[1-9][0-9]*"), "the receipt id has its form: "_receiptId)
	Do $$$AssertEquals(rs.kind, "dock", "a dock receipt")
	Do $$$AssertEquals(rs.receivedDate, planningDate, "received on the planning date in force")
	Do $$$AssertEquals(rs.planningDate, planningDate, "the planning date in force")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND receiptId = ?", ..#WS, receiptId), lines.%Size(), "one receipt line per line")
	Set iter = lines.%GetIterator()
	While iter.%GetNext(, .line) {
		Set rs = ..Rows("SELECT lotId, quantity, expiryDate FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND receiptId = ? AND partId = ?", ..#WS, receiptId, line.partId)
		If $$$AssertTrue(rs.%Next(), "the line of "_line.partId) {
			Do $$$AssertEquals(rs.lotId, receiptId_"."_line.partId, "the lot of "_line.partId)
			Do $$$AssertEquals(rs.quantity, line.quantity, "the quantity of "_line.partId)
			Do $$$AssertEquals(rs.expiryDate, $ZDateH(line.expiryDate, 3), "the expiry of "_line.partId)
		}
	}
	Set planId = ..Ws("currentPlanId")
	Do $$$AssertEquals(..Ws("revision"), revision + 1, "revision plus 1")
	Do $$$AssertEquals(..Ws("planRevision"), planRevision + 1, "plan revision plus 1")
	Do $$$AssertEquals(..Value("SELECT cause FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND id = ?", ..#WS, planId), "receipt", "the plan's cause is the receipt")
	Do $$$AssertEquals(..Audits("receipt_recorded"), recorded + 1, "one audit receipt_recorded")
	Do $$$AssertEquals(..Audits("receipt_recorded", receiptId), 1, "the audit names the receipt")
	Do $$$AssertEquals(..Audits("plan_published", planId), 1, "one audit plan_published")

	Set before = ..Snapshot()
	Set sc = ..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, lines)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details), "invalid_state", "the same shipment again is invalid_state")
	Do $$$AssertEquals($Select($IsObject($Get(details)): details.state, 1: ""), "received", "its state is received")
	Do ..AssertUnchanged(before, "the second receipt")
}

/// TestReceipt's refusals: the shipment (none, not shipped), the lines' form, the lines against the shipment, a busy
/// workspace and a workspace with no row. Each writes nothing. The hook gives each call a correlation id of its own,
/// so the audit events are not compared whole, since the instance's own work writes others while the busy case waits
/// out the lock: the events only a request writes are counted under any id, and the receipt's own event,
/// <code>receipt_recorded</code>, is counted by itself.
Method TestReceiptRefusals()
{
	If '..InTestMode() Quit
	Set shipment = ..Shipment("SHIPPED")
	If '$$$AssertNotEquals(shipment, "", "a shipped shipment with no receipt exists") Quit
	Set lines = ..ShipmentLines(shipment), line = lines.%Get(0), expiry = line.expiryDate
	Set own = "c-receipt-refusals-"_$Job_"-", before = ..Snapshot(own), recorded = ..Audits("receipt_recorded")

	Do ..AssertRefused(..Hook("Contrast.Release", "TestReceipt", ..#WS, "00000000-0000-4000-8000-000000000000", lines), "not_found", "", "", "no such shipment")
	Set delivered = ..Shipment("DELIVERED")
	Set sc = ..Hook("Contrast.Release", "TestReceipt", ..#WS, delivered, ..ShipmentLines(delivered))
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details), "invalid_state", "a delivered shipment is invalid_state")
	Do $$$AssertEquals($ZConvert($Select($IsObject($Get(details)): details.state, 1: ""), "L"), "delivered", "its state is the shipment's status")
	Do ..AssertRefused(..Hook("Contrast.Release", "TestReceipt", "no-such-workspace", shipment, lines), "not_found", "", "", "a workspace with no row")

	// The form of the lines: bad_request with the first fault's field.
	Do ..AssertRefused(..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, []), "bad_request", "lines", "missing", "no line")
	Do ..AssertRefused(..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, {"lines": 1}), "bad_request", "lines", "malformed", "lines not an array")
	Do ..AssertRefused(..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, [{"partId": (line.partId), "expiryDate": (expiry)}]), "bad_request", "lines.0.quantity", "missing", "a line with no quantity")
	Do ..AssertRefused(..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, [{"partId": (line.partId), "quantity": ("1"), "expiryDate": (expiry)}]), "bad_request", "lines.0.quantity", "malformed", "a quantity that is text")
	Do ..AssertRefused(..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, [{"partId": (line.partId), "quantity": 0, "expiryDate": (expiry)}]), "bad_request", "lines.0.quantity", "out_of_range", "a quantity of 0")
	Do ..AssertRefused(..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, [{"partId": (line.partId), "quantity": 1, "expiryDate": "2027/01/31"}]), "bad_request", "lines.0.expiryDate", "malformed", "a date not YYYY-MM-DD")
	Do ..AssertRefused(..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, [{"quantity": 1, "expiryDate": (expiry)}]), "bad_request", "lines.0.partId", "missing", "a line with no part")

	// The values against the shipment: data_error, one item per fault, every fault reported at once in line order.
	Do ..AssertDataError(..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, [{"partId": "PART999", "quantity": 1, "expiryDate": (expiry)}]), "unknown_reference", "partId", "a part not on the shipment")
	Do ..AssertDataError(..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, [{"partId": (line.partId), "quantity": 1, "expiryDate": (expiry)}, {"partId": (line.partId), "quantity": 1, "expiryDate": (expiry)}]), "duplicate_id", "partId", "a part given twice")
	Do ..AssertDataError(..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, [{"partId": (line.partId), "quantity": 1, "expiryDate": "2027-02-30"}]), "invalid_date", "expiryDate", "a date that is not a calendar date")
	Do ..AssertDataError(..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, [{"partId": (line.partId), "quantity": (line.quantity + 1), "expiryDate": (expiry)}]), "bad_receipt_quantity", "quantity", "a quantity above the shipment's")
	Do ..AssertDataErrors(..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, [{"partId": "PART999", "quantity": 1, "expiryDate": (expiry)}, {"partId": (line.partId), "quantity": 1, "expiryDate": "2027-02-30"}]), $ListBuild($ListBuild("unknown_reference", "partId"), $ListBuild("invalid_date", "expiryDate")), "two faults on two lines")

	// A busy workspace.
	Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
	If $$$AssertStatusOK(##class(Contrast.Workspace).TestPause(..#WS, wait + 4), "TestPause holds the lock") {
		Do ..AssertRefused(..Hook("Contrast.Release", "TestReceipt", ..#WS, shipment, lines), "workspace_busy", "", "", "a busy workspace")
		Lock +^Contrast.Lock(..#WS):(wait + 20)
		If $Test Lock -^Contrast.Lock(..#WS)
	}
	Do ..AssertUnchanged(before, "the refused receipts", own)
	Do $$$AssertEquals(..Audits("receipt_recorded"), recorded, "the refused receipts wrote no audit receipt_recorded")
}

/// While the class runs, the worker's production item is held, so no row of the workspace moves between a test's two
/// counts but by the test's own calls.
Method TestWorkerHeldWhileTestsRun()
{
	Do $$$AssertEquals(+..Value("SELECT Enabled FROM Ens_Config.Item WHERE Name = 'Contrast.BS.HandoffWorker' AND Production = 'SC.Core.BP.SCDefaultProduction'"), 0, "the worker's item is disabled while the release tests run")
}

/// TestRun with the worker's item held: a row that is due is claimed, run by its kind's own handler and recorded in
/// that one pass; a row due only in an hour stays queued and is not attempted. Every kind has a handler, so both rows
/// are of kind <code>decision_task_cancel</code> for a decision issue the test's workspace does not hold, which the
/// handler finishes as done with no product issue to act on: the delivered row records no product reference. A pass
/// runs every due row of every workspace, so every other row that is due when the pass starts, such as the rows the
/// class's other tests leave queued while the worker is held, is first made due an hour later and given back its own
/// next attempt time after the pass, on every path: the pass runs the test's row alone on any instance of the class,
/// and the other rows are left as they were. The test's rows and workspace are removed afterwards.
Method TestWorkerPassOnce()
{
	If '..InTestMode() Quit
	Set kind = "decision_task_cancel", ws = ..#WORKERWS
	If '$$$AssertTrue(##class(Contrast.BS.HandoffWorker).HandlerCompiled(kind), "the "_kind_" handler is compiled") Quit
	Set held = ..HoldWorker()
	Try {
		Do ..CleanWorker(ws)
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 0)
		Set a = ..Queue(ws, kind, "dec-absent-a"), b = ..Queue(ws, kind, "dec-absent-b")
		Set later = ..Later(3600)
		Do ..Rows("UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE workspaceId = ? AND id = ?", later, ws, b)
		Do $$$AssertEquals(..Value("SELECT nextAttemptAt FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, b), later, "the second row is due in an hour")
		// Every other row due now, of any workspace, waits until after the pass; each gets its own time back below.
		Set rs = ..Rows("SELECT %ID AS rid, nextAttemptAt FROM Contrast_Data.Handoff WHERE state = 'queued' AND nextAttemptAt <= ? AND NOT (workspaceId = ? AND id = ?)", ..Later(0), ws, a)
		While rs.%Next() { Set kept(rs.rid) = rs.nextAttemptAt }
		Set rid = "", moved = 0
		For {
			Set rid = $Order(kept(rid), 1, at)  Quit:rid=""
			Set moved = moved + ..Rows("UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE %ID = ? AND state = 'queued' AND nextAttemptAt = ?", later, rid, at).%ROWCOUNT
		}
		Do $$$LogMessage(moved_" other hand-off rows were due before the pass and wait until after it")
		Set others = +..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE state = 'queued' AND nextAttemptAt <= ? AND NOT (workspaceId = ? AND id = ?)", ..Later(0), ws, a)
		If '$$$AssertEquals(others, 0, "no other hand-off row of any workspace is due before the pass, so the pass runs the test's row alone") Quit
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).TestRun(), "TestRun answers the pass's status")
		Do $$$AssertEquals(..HandoffState(ws, a), "delivered", "the due row is delivered in one pass")
		Do $$$AssertEquals(+..Value("SELECT attempts FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, a), 1, "in one attempt")
		Do $$$AssertEquals(..Value("SELECT productRef FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, a), "", "with no product reference, since the handler had no product issue to act on")
		Do $$$AssertEquals(..HandoffState(ws, b), "queued", "the row due in an hour stays queued")
		Do $$$AssertEquals(+..Value("SELECT attempts FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, b), 0, "and is not attempted")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Try {
		Set rid = "", back = 0
		For {
			Set rid = $Order(kept(rid), 1, at)  Quit:rid=""
			Set back = back + ..Rows("UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE %ID = ? AND state = 'queued' AND nextAttemptAt = ?", at, rid, later).%ROWCOUNT
		}
		Do $$$AssertEquals(back, +$Get(moved), "each other row has its own next attempt time back")
	} Catch ex {
		Do $$$AssertFailure("the other rows' times were not all given back: "_ex.DisplayString())
	}
	Do ..CleanWorker(ws)
	Do ..ReleaseWorker(held)
}

/// With the worker's item held, the hand-off rows of a release on the workflow route stay queued: one
/// <code>packing_task_create</code> for its packing task and, with the mirror on, one <code>reservation_mirror</code> per
/// supplied lot. The packing route is put back afterwards.
Method TestHandoffsQueuedAfterRelease()
{
	If '..InTestMode() Quit
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_PACKING_ROUTE")
	Set held = ..HoldWorker()
	Try {
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_PACKING_ROUTE", "workflow")
		Set ids = ..ReadyOrders(2)
		Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .answer)
		If '$$$AssertEquals(status, 200, "the preview answers 200: "_..Text(answer)) Quit
		Set iter = answer.orders.%GetIterator()
		While iter.%GetNext(, .order) {
			Set it2 = order.picks.%GetIterator()
			While it2.%GetNext(, .pick) { If pick.lotKind = "supplied" Set supplied(pick.lotId) = "" }
		}
		Set status = ..Http("POST", "/releases", {"previewToken": (answer.previewToken)}, ..NewKey(), , .answer)
		If '$$$AssertEquals(status, 201, "the approval answers 201: "_..Text(answer)) Quit
		Set taskId = answer.release.packingTask.packingTaskId
		Do $$$AssertEquals(answer.handoffOperation.state, "pending", "workflow route: the hand-off operation is pending")
		Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND id = ?", ..#WS, taskId), "pending", "workflow route: the packing task is pending")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_create' AND objectId = ? AND state = 'queued'", ..#WS, taskId), 1, "one queued packing_task_create row")
		Set lot = "", count = 0, queued = 0
		For { Set lot = $Order(supplied(lot)) Quit:lot=""  Set count = count + 1, queued = queued + ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'reservation_mirror' AND objectId = ? AND state = 'queued' AND correlationId = (SELECT correlationId FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?)", ..#WS, lot, ..#WS, answer.release.releaseId) }
		Do $$$AssertTrue(count > 0, "the release picks from a supplied lot, so the mirror case is tested: "_count)
		If ##class(Contrast.Setup).Setting("CONTRAST_RESERVATION_MIRROR") = "1" {
			Do $$$AssertEquals(queued, count, "mirror on: one queued reservation_mirror row per supplied lot")
		} Else {
			Do $$$AssertEquals(queued, 0, "mirror off: no reservation_mirror row")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..ReleaseWorker(held)
}

/// <code>release_commit</code>: the approval fails at its commit with <code>server_error</code>, nothing of it stays
/// (its key's answer included), the node is cleared and one log line says so; the same key then approves.
Method TestCommitFailPoint()
{
	If '..InTestMode() Quit
	Set ids = ..ReadyOrders(1)
	Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .answer)
	If '$$$AssertEquals(status, 200, "the preview answers 200: "_..Text(answer)) Quit
	Set token = answer.previewToken, key = ..NewKey()
	Do ..AssertCommitFails(token, key, "the approval of one order")
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, key, , .answer)
	Do $$$AssertEquals(status, 201, "the same key then approves: "_..Text(answer))
}

/// The approval of preview <var>token</var> with key <var>key</var> while <code>release_commit</code> is set: it fails
/// at its commit with <code>500 server_error</code>, nothing of it stays (its key's answer included), the node is
/// cleared, the preview is still valid and one <code>fail_point</code> log line says so. The node is cleared on every
/// path.
Method AssertCommitFails(token As %String, key As %String, what As %String)
{
	Set previewId = ..PreviewId(token)
	Set before = ..Snapshot(), log = ##class(Contrast.Test.API).LastLogId()
	Set ^Contrast.TestFailAt("release_commit") = 1
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, key, , .answer)
	Do $$$AssertEquals(status, 500, what_" fails at its commit")
	Do $$$AssertEquals(..Code(answer), "server_error", what_" answers server_error")
	Do $$$AssertEquals($Data(^Contrast.TestFailAt("release_commit")), 0, what_": the node is cleared")
	Kill ^Contrast.TestFailAt("release_commit")
	Do ..AssertUnchanged(before, what_" that failed")
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Preview WHERE workspaceId = ? AND id = ?", ..#WS, previewId), "valid", what_": the preview is still valid")
	Do $$$AssertEquals($ListLength(##class(Contrast.Test.API).LogLines(log, "fail_point")), 1, what_": one fail_point log line")
}

/// A <code>due_now</code> preview and its approval: every ready order of the due groups overdue and today is
/// released, the others are excluded, and the next plan holds no ready order in those groups.
Method TestApproveDueNow()
{
	If '..InTestMode() Quit
	Set planId = ..Ws("currentPlanId")
	Set due = ..Value("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state = 'ready' AND dueGroup IN ('overdue', 'today')", ..#WS, planId)
	Set dueOthers = ..Value("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state IN ('short', 'no_lasting_stock') AND dueGroup IN ('overdue', 'today')", ..#WS, planId)
	If '$$$AssertTrue(due > 0, "the plan holds ready orders due now") Quit
	Set status = ..Http("POST", "/releases/preview", {"selection": "due_now"}, "", , .answer)
	If '$$$AssertEquals(status, 200, "the preview answers 200: "_..Text(answer)) Quit
	Do $$$AssertEquals(answer.totals.orders, due, "every ready order due now is in the release")
	Do $$$AssertEquals(answer.excluded.%Size(), dueOthers, "the orders due now that are not ready are excluded")
	Set totals = answer.totals, picks = 0
	Set iter = answer.orders.%GetIterator()
	While iter.%GetNext(, .order) { Set picks = picks + order.picks.%Size() }
	Set status = ..Http("POST", "/releases", {"previewToken": (answer.previewToken)}, ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 201, "the approval answers 201: "_..Text(answer)) Quit
	Set releaseId = answer.release.releaseId
	Do ..AssertTotals(answer.release.totals, totals.orders, totals.baskets, totals.units, totals.lots, "the release")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ? AND state = 'active'", ..#WS, releaseId), picks, "one active reservation per pick")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state = 'ready' AND dueGroup IN ('overdue', 'today')", ..#WS, ..Ws("currentPlanId")), 0, "no ready order due now remains")
}

/// An approval whose picks changed after the preview: <code>409 stale_preview</code> with a <code>picks_changed</code>
/// entry, its picks before and after, and nothing written. The orders are those whose picks a shelf-life change moves;
/// the setting is put back afterwards. The audit events counted are only those of its own request, since the plans the
/// shelf-life changes publish set the instance's own work going meanwhile.
Method TestPicksChanged()
{
	If '..InTestMode() Quit
	Set shelf = ..Ws("shelfLifeDays"), ids = [], other = ""
	Do ..Lines(..Ws("currentPlanId"), .first)
	For step = 1, 3, 7, 14, -3, -7 {
		Set try = shelf + step
		Continue:(try < 0)||(try > 365)
		If $$$ISERR(##class(Contrast.Workspace).TestSettings(..#WS, {"shelfLifeDays": (try)})) Continue
		Do ..Lines(..Ws("currentPlanId"), .second)
		Set position = ""
		For {
			Set position = $Order(first("position", position), 1, orderId)
			Quit:(position = "")||(ids.%Size() = 3)
			Set a = first(orderId), b = $Get(second(orderId))
			If ($List(a, 2) = "ready") && (b '= "") && ($List(b, 2) = "ready") && ($List(a, 5) '= $List(b, 5)) Do ids.%Push(orderId)
		}
		Kill second
		If ids.%Size() Set other = try  Quit
	}
	Do $$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(..#WS, {"shelfLifeDays": (shelf)}), "the setting is put back before the preview")
	If '$$$AssertTrue(ids.%Size() > 0, "a shelf-life change moves the picks of a ready order") Quit
	// Each route call after a settings event waits for the plan check first: a readiness answer read while the event
	// was being written is kept for a few seconds.
	If '..AwaitReady("data,python,plan", 30) Quit
	Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .answer)
	If '$$$AssertEquals(status, 200, "the preview answers 200: "_..Text(answer)) Quit
	Set token = answer.previewToken
	Do $$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(..#WS, {"shelfLifeDays": (other)}), "the shelf life changes after the preview")
	If '..AwaitReady("data,python,plan", 30) Quit
	Set own = ..Own("c-picks-changed-"_$Job_"-"), before = ..Snapshot(own)
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, ..NewKey(), , .answer)
	Do ..Own("")
	Do $$$AssertEquals(status, 409, "the approval answers 409")
	Do $$$AssertEquals(..Code(answer), "stale_preview", "it answers stale_preview")
	Set changes = $Select($IsObject(answer) && $IsObject(answer.details): answer.details.changes, 1: "")
	If $$$AssertTrue($IsObject(changes) && changes.%Size(), "details.changes lists the changes") {
		Set iter = changes.%GetIterator(), seen = 0
		While iter.%GetNext(, .change) {
			Continue:(change.change '= "picks_changed")
			Set seen = seen + 1
			Do $$$AssertTrue($IsObject(change.before) && $IsObject(change.after), "picks_changed of "_change.orderId_" gives the picks before and after")
			Do $$$AssertEquals(change.before.%ToJSON() = change.after.%ToJSON(), 0, "picks_changed of "_change.orderId_": the picks differ")
		}
		Do $$$AssertTrue(seen > 0, "a picks_changed entry")
	}
	Do ..AssertUnchanged(before, "the stale approval", own)
	Do $$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(..#WS, {"shelfLifeDays": (shelf)}), "the setting is put back")
}

/// The errors of POST /releases/preview that local mode reaches, the body checks among them. <code>read_only</code>
/// is the demo's and <code>not_ready</code> needs a failed readiness check, so neither is here.
Method TestPreviewErrors()
{
	If '..InTestMode() Quit
	Set ids = ..ReadyOrders(1), id = ids.%Get(0)
	Kill extra Set extra("X-Contrast-Request") = ""
	Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", .extra, .answer)
	Do ..AssertAnswer(status, answer, 403, "csrf", "", "", "no X-Contrast-Request")
	Set many = []
	For i = 1:1:505 { Do many.%Push(..NewKey()) }
	Set cases = 0
	Set cases($Increment(cases)) = $ListBuild("{}", "body", "missing")
	Set cases($Increment(cases)) = $ListBuild("{""selection"": ""due_now"", ""orderIds"": []}", "body", "unknown")
	Set cases($Increment(cases)) = $ListBuild("{""selection"": ""due_now"", ""extra"": 1}", "body", "unknown")
	Set cases($Increment(cases)) = $ListBuild("{""selection"": ""overdue""}", "selection", "out_of_range")
	Set cases($Increment(cases)) = $ListBuild("{""orderIds"": ""x""}", "orderIds", "malformed")
	Set cases($Increment(cases)) = $ListBuild("{""orderIds"": [""ABC""]}", "orderIds", "malformed")
	Set cases($Increment(cases)) = $ListBuild("{""orderIds"": ["""_$ZConvert(id, "U")_"""]}", "orderIds", "malformed")
	Set cases($Increment(cases)) = $ListBuild("{""orderIds"": []}", "orderIds", "out_of_range")
	Set cases($Increment(cases)) = $ListBuild("{""orderIds"": ["""_id_""", """_id_"""]}", "orderIds", "out_of_range")
	Set cases($Increment(cases)) = $ListBuild("{""orderIds"": "_many.%ToJSON()_"}", "orderIds", "out_of_range")
	For i = 1:1:cases {
		Set text = $List(cases(i), 1)
		Set status = ..Http("POST", "/releases/preview", text, "", , .answer)
		Do ..AssertAnswer(status, answer, 400, "bad_request", $List(cases(i), 2), $List(cases(i), 3), "body "_$Extract(text, 1, 60))
	}
	Set status = ..Http("POST", "/releases/preview", {"orderIds": [(..NewKey())]}, "", , .answer)
	Do ..AssertAnswer(status, answer, 404, "not_found", "", "", "an id that is no order")
	Set closed = ..Value("SELECT TOP 1 uid FROM SC_Data.SalesOrder WHERE orderStatus NOT IN ('Open', 'PartialShip')")
	If $$$AssertNotEquals(closed, "", "the data holds an order that is not open") {
		Set status = ..Http("POST", "/releases/preview", {"orderIds": [($ZConvert(closed, "L"))]}, "", , .answer)
		Do ..AssertAnswer(status, answer, 404, "not_found", "", "", "an order that is not open")
	}
	Set released = ..Value("SELECT TOP 1 orderId FROM Contrast_Data.Reservation WHERE workspaceId = ? AND state = 'active'", ..#WS)
	If $$$AssertNotEquals(released, "", "an order is released (an earlier approval of this instance)") {
		Set status = ..Http("POST", "/releases/preview", {"orderIds": [(released)]}, "", , .answer)
		Do ..AssertAnswer(status, answer, 409, "already_released", "", "", "a released order")
		If $IsObject(answer) && $IsObject(answer.details) {
			Do $$$AssertEquals(answer.details.orderIds.%ToJSON(), [(released)].%ToJSON(), "already_released names the order")
			Do $$$AssertEquals(answer.details.releaseIds.%Size(), 1, "already_released names its release")
		}
	}
	Set short = ..Value("SELECT TOP 1 orderId FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state = 'short' ORDER BY position", ..#WS, ..Ws("currentPlanId"))
	Set status = ..Http("POST", "/releases/preview", {"orderIds": [(short)]}, "", , .answer)
	Do ..AssertAnswer(status, answer, 409, "invalid_state", "", "", "an order that is not ready")
	If $IsObject(answer) && $IsObject(answer.details) {
		Do $$$AssertEquals(answer.details.state, "nothing_ready", "details.state nothing_ready")
		Do $$$AssertEquals(answer.details.allowed.%ToJSON(), ["ready"].%ToJSON(), "details.allowed ready")
	}
	Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
	If $$$AssertStatusOK(##class(Contrast.Workspace).TestPause(..#WS, wait + 4), "TestPause holds the lock") {
		Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .answer)
		Do ..AssertAnswer(status, answer, 503, "workspace_busy", "", "", "a busy workspace")
		Lock +^Contrast.Lock(..#WS):(wait + 20)
		If $Test Lock -^Contrast.Lock(..#WS)
	}
}

/// The errors of POST /releases that local mode reaches, the body checks among them. <code>read_only</code> and
/// <code>quota_exceeded</code> are the demo's, and <code>not_ready</code> needs a failed readiness check. The audit
/// events counted around the refusals are only those of the refused requests, since the instance's own work writes
/// others meanwhile.
Method TestApproveErrors()
{
	If '..InTestMode() Quit
	Set ids = ..ReadyOrders(1)
	Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .answer)
	If '$$$AssertEquals(status, 200, "the preview answers 200: "_..Text(answer)) Quit
	Set token = answer.previewToken
	Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .answer)
	Set second = answer.previewToken
	Set own = ..Own("c-approve-errors-"_$Job_"-a-"), before = ..Snapshot(own)

	Kill extra Set extra("X-Contrast-Request") = ""
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, ..NewKey(), .extra, .answer)
	Do ..AssertAnswer(status, answer, 403, "csrf", "", "", "no X-Contrast-Request")
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, "", , .answer)
	Do ..AssertAnswer(status, answer, 400, "idempotency_key_required", "", "", "no key")
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, "not-a-key", , .answer)
	Do ..AssertAnswer(status, answer, 400, "bad_request", "Idempotency-Key", "malformed", "a malformed key")
	Set cases = 0
	Set cases($Increment(cases)) = $ListBuild("{}", "previewToken", "missing")
	Set cases($Increment(cases)) = $ListBuild("{""previewToken"": 5}", "previewToken", "malformed")
	Set cases($Increment(cases)) = $ListBuild("{""previewToken"": ""pv-XYZ""}", "previewToken", "malformed")
	Set cases($Increment(cases)) = $ListBuild("{""previewToken"": """_token_""", ""orderIds"": []}", "body", "unknown")
	For i = 1:1:cases {
		Set text = $List(cases(i), 1)
		Set status = ..Http("POST", "/releases", text, ..NewKey(), , .answer)
		Do ..AssertAnswer(status, answer, 400, "bad_request", $List(cases(i), 2), $List(cases(i), 3), "body "_text)
	}
	Set status = ..Http("POST", "/releases", {"previewToken": ("pv-"_$Translate($Justify("", 32), " ", "0"))}, ..NewKey(), , .answer)
	Do ..AssertAnswer(status, answer, 409, "preview_expired", "", "", "an unknown preview")
	Kill extra Set extra("X-Contrast-Generation") = ..Ws("generation") + 1
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, ..NewKey(), .extra, .answer)
	Do ..AssertAnswer(status, answer, 409, "generation_ended", "", "", "another generation")
	Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
	If $$$AssertStatusOK(##class(Contrast.Workspace).TestPause(..#WS, wait + 4), "TestPause holds the lock") {
		Set status = ..Http("POST", "/releases", {"previewToken": (token)}, ..NewKey(), , .answer)
		Do ..AssertAnswer(status, answer, 503, "workspace_busy", "", "", "a busy workspace")
		Lock +^Contrast.Lock(..#WS):(wait + 20)
		If $Test Lock -^Contrast.Lock(..#WS)
	}
	Set expiring = ..PreviewId(second)
	Do ..Exec("UPDATE Contrast_Data.Preview SET expiresAt = ? WHERE workspaceId = ? AND id = ?", $ZDateTime($ZTimeStamp - 1, 3, 1, 0), ..#WS, expiring)
	Set status = ..Http("POST", "/releases", {"previewToken": (second)}, ..NewKey(), , .answer)
	Do ..AssertAnswer(status, answer, 409, "preview_expired", "", "", "an expired preview")
	Do ..Exec("UPDATE Contrast_Data.Preview SET expiresAt = ? WHERE workspaceId = ? AND id = ?", $ZDateTime($ZTimeStamp + 1, 3, 1, 0), ..#WS, expiring)
	Do ..AssertUnchanged(before, "the refused approvals", own)

	// One approval, then the second preview of the same order, and a key used for another body.
	Do ..Own("")
	Set key = ..NewKey()
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, key, , .answer)
	If '$$$AssertEquals(status, 201, "the approval answers 201: "_..Text(answer)) Quit
	Set own = ..Own("c-approve-errors-"_$Job_"-b-"), releaseId = answer.release.releaseId, before = ..Snapshot(own)
	Set status = ..Http("POST", "/releases", {"previewToken": (second)}, ..NewKey(), , .answer)
	Do ..AssertAnswer(status, answer, 409, "already_released", "", "", "a preview of an order released since")
	If $IsObject(answer) && $IsObject(answer.details) {
		Do $$$AssertEquals(answer.details.orderIds.%ToJSON(), ids.%ToJSON(), "already_released names the order")
		Do $$$AssertEquals(answer.details.releaseIds.%ToJSON(), [(releaseId)].%ToJSON(), "already_released names the release")
	}
	Set status = ..Http("POST", "/releases", {"previewToken": (second)}, key, , .answer)
	Do ..AssertAnswer(status, answer, 409, "idempotency_conflict", "", "", "a key used for another body")
	Do ..AssertUnchanged(before, "the refusals after the approval", own)
	Do ..Own("")
}

/// GET /releases and GET /releases/{releaseId} answer <code>304</code> with no body to the entity tag they gave.
Method TestNotModified()
{
	If '..InTestMode() Quit
	Set releaseId = ..AnyRelease()
	If '$$$AssertNotEquals(releaseId, "", "a release exists") Quit
	For path = "/releases", "/releases/"_releaseId {
		Set status = ..Http("GET", path, "", "", , .answer, .headers)
		If '$$$AssertEquals(status, 200, "GET "_path_" answers 200: "_..Text(answer)) Continue
		Set tag = $Get(headers("ETAG"))
		Do $$$AssertTrue($Match(tag, """pl-[0-9]+-[0-9]+\.[0-9]+\.[0-9a-f]{16}"""), "GET "_path_": the entity tag is the plan, the revision and a digest of the body: "_tag)
		Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "private, no-cache", "GET "_path_": Cache-Control")
		Kill extra Set extra("If-None-Match") = tag
		Set status = ..Http("GET", path, "", "", .extra, .answer, .headers, .text)
		Do $$$AssertEquals(status, 304, "GET "_path_" with its tag answers 304")
		Do $$$AssertEquals(text, "", "GET "_path_": 304 has no body")
	}
}

/// GET /releases with a cursor it did not mint: <code>400 bad_request</code>, field <code>cursor</code>.
Method TestUnmintedCursor()
{
	If '..InTestMode() Quit
	For cursor = "abc", "eyJuIjoxfQ", "%%%" {
		Set status = ..Http("GET", "/releases?cursor="_$ZConvert(cursor, "O", "URL"), "", "", , .answer)
		Do ..AssertAnswer(status, answer, 400, "bad_request", "cursor", "malformed", "the cursor "_cursor)
	}
	Set status = ..Http("GET", "/releases?limit=1", "", "", , .answer)
	If $$$AssertEquals(status, 200, "a first page answers 200: "_..Text(answer)) {
		Do $$$AssertEquals(answer.page.limit, 1, "the page's limit")
		Do $$$AssertEquals(answer.page.total, ..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ? AND generation = ?", ..#WS, ..Ws("generation")), "the page's total")
		If answer.%GetTypeOf("page") = "object", answer.page.%GetTypeOf("nextCursor") = "string" {
			Set status = ..Http("GET", "/releases?limit=1&cursor="_$ZConvert(answer.page.nextCursor, "O", "URL"), "", "", , .next)
			Do $$$AssertEquals(status, 200, "the cursor it minted answers 200: "_..Text(next))
		}
	}
}

/// A preview of every open order by id, 504 of them, saves and answers; the orders that are not ready are excluded.
Method TestLongPreview()
{
	If '..InTestMode() Quit
	Set planId = ..Ws("currentPlanId"), ids = []
	Set rs = ..Rows("SELECT orderId FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? ORDER BY position", ..#WS, planId)
	While rs.%Next() { Do ids.%Push(rs.orderId) }
	Set ready = ..Value("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state = 'ready'", ..#WS, planId)
	Set released = ..Value("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state = 'released'", ..#WS, planId)
	If '$$$AssertEquals(ids.%Size(), 504, "the plan holds 504 open orders") Quit
	If '$$$AssertEquals(released, 0, "none of them released yet: this test runs alone before any release, see the class comment") Quit
	Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .answer)
	If '$$$AssertEquals(status, 200, "a 504-id preview answers 200: "_..Text(answer)) Quit
	Do $$$AssertEquals(answer.totals.orders, ready, "every ready order is in the release")
	Do $$$AssertEquals(answer.excluded.%Size(), 504 - ready, "every other order is excluded")
	Set previewId = ..PreviewId(answer.previewToken)
	Set rs = ..Rows("SELECT orderCount FROM Contrast_Data.Preview WHERE workspaceId = ? AND id = ?", ..#WS, previewId)
	If $$$AssertTrue(rs.%Next(), "the preview row is saved") {
		Do $$$AssertEquals(rs.orderCount, ready, "the preview row's orders")
		Set row = ##class(Contrast.Data.Preview).KeyIdxOpen(..#WS, previewId)
		Set excluded = ..Json(row.excluded.Read(row.excluded.Size + 1))
		Do $$$AssertEquals($Select($IsObject(excluded): excluded.%Size(), 1: -1), 504 - ready, "the preview row keeps every excluded order")
	}
}

/// An approval whose answer is lost after its commit: the same key replays the 201 and writes nothing; another key
/// on the same preview answers <code>stale_preview</code> (<code>used</code>) and writes nothing.
Method TestApprovalAnswerLost()
{
	If '..InTestMode() Quit
	Set ids = ..ReadyOrders(1)
	Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .answer)
	If '$$$AssertEquals(status, 200, "the preview answers 200: "_..Text(answer)) Quit
	Set token = answer.previewToken, key = ..NewKey()
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, key, , .first)
	If '$$$AssertEquals(status, 201, "the approval answers 201: "_..Text(first)) Quit
	Set before = ..Snapshot()
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, key, , .again, .headers)
	Do $$$AssertEquals(status, 201, "the same key answers 201 again")
	Do $$$AssertEquals($Get(headers("IDEMPOTENCY-REPLAYED")), "true", "the answer is the stored one")
	Do $$$AssertEquals(..Text(again), ..Text(first), "the stored answer equals the first")
	Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/releases/"_$Select($IsObject(first) && $IsObject(first.release): first.release.releaseId, 1: "-"), "with the first Location")
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, ..NewKey(), , .other)
	Do ..AssertAnswer(status, other, 409, "stale_preview", "", "", "another key on the used preview")
	If $IsObject(other) && $IsObject(other.details) {
		Do $$$AssertEquals(other.details.previewState, "used", "details.previewState used")
		Do $$$AssertEquals(other.details.changes.%Size(), 0, "no change listed")
	}
	Do ..AssertUnchanged(before, "the replay and the second key")
}

/// Two approvals of one preview with different keys at once, from two processes that wait on the lock TestPause
/// holds: one release and one set of reservations; the other reaches the check under the lock and answers
/// <code>stale_preview</code> with <code>previewState</code> <code>used</code>. The stored lock wait is raised for the
/// test's length, so neither approval gives up on the lock, and put back on every path.
Method TestTwoKeysAtOnce()
{
	If '..InTestMode() Quit
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_LOCK_WAIT_SECONDS")
	Kill ^IRIS.Temp.ContrastReleaseTest("job")
	Try {
		Set ids = ..ReadyOrders(2)
		Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .answer)
		If '$$$AssertEquals(status, 200, "the preview answers 200: "_..Text(answer)) Quit
		Set token = answer.previewToken, picks = 0
		Set iter = answer.orders.%GetIterator()
		While iter.%GetNext(, .order) { Set picks = picks + order.picks.%Size() }
		Set releases = ..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS)
		Set reservations = ..Value("SELECT COUNT(*) FROM Contrast_Data.Reservation WHERE workspaceId = ?", ..#WS)
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", "30")
		If '$$$AssertStatusOK(##class(Contrast.Workspace).TestPause(..#WS, 2), "TestPause holds the lock") Quit
		Set k1 = ..NewKey(), k2 = ..NewKey()
		Job ##class(Contrast.Test.Release).ApproveJob(token, k1, "a")
		Job ##class(Contrast.Test.Release).ApproveJob(token, k2, "b")
		For i = 1:1:900 { Quit:$Data(^IRIS.Temp.ContrastReleaseTest("job", "a"))&&$Data(^IRIS.Temp.ContrastReleaseTest("job", "b"))  Hang 0.1 }
		Set a = $Get(^IRIS.Temp.ContrastReleaseTest("job", "a")), b = $Get(^IRIS.Temp.ContrastReleaseTest("job", "b"))
		If '$$$AssertTrue((a '= "") && (b '= ""), "both approvals answered") Quit
		Set statuses = $ListBuild(+$List(a, 1), +$List(b, 1))
		Set created = ($List(statuses, 1) = 201) + ($List(statuses, 2) = 201)
		Do $$$AssertEquals(created, 1, "one approval answers 201: "_$ListToString(statuses))
		For job = a, b {
			Continue:(+$List(job, 1) = 201)
			Set other = ..Json($List(job, 2))
			Do $$$AssertEquals(+$List(job, 1), 409, "the other answers 409")
			Do $$$AssertEquals(..Code(other), "stale_preview", "the other answers stale_preview")
			Do $$$AssertEquals($Select($IsObject(other) && $IsObject(other.details): other.details.previewState, 1: ""), "used", "the other finds the preview used")
		}
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS), releases + 1, "one release")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Reservation WHERE workspaceId = ?", ..#WS), reservations + picks, "one set of reservations")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Kill ^IRIS.Temp.ContrastReleaseTest("job")
}

/// The approval one process of <method>TestTwoKeysAtOnce</method> sends; its status and body go in a temporary
/// global under <var>slot</var>.
ClassMethod ApproveJob(token As %String, key As %String, slot As %String)
{
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, key, , .answer, , .text)
	Set ^IRIS.Temp.ContrastReleaseTest("job", slot) = $ListBuild(status, text)
}

/// The cancel's limit on a generation's events, by <method>Contrast.Release:Cancel</method> as
/// <code>POST /releases/{releaseId}/cancel</code> calls it, on a visitor's workspace made by Create with one release of
/// one ready order: with the limit at the workspace's revision the cancel answers <code>quota_exceeded</code> with
/// <code>events</code> and that value, and changes nothing (the release, its reservations and its packing task as
/// they were, the revision and the plan unmoved, no hand-off, operation or audit event added, the lock released); with
/// room for one more it is cancelled, and its move of the revision is the take. The limit applies in both modes, so
/// the test runs on a local start as on a demo start. The worker is held, so nothing reaches the product.
Method TestCancelQuota()
{
	Set names = "CONTRAST_MAX_EVENTS_PER_GENERATION,CONTRAST_MAX_RELEASES_PER_GENERATION,CONTRAST_MAX_VISITOR_TASKS_PER_DAY"
	Set saved = ##class(Contrast.Test.API).SaveSettings(names), ws = "", held = ..HoldWorker()
	Set today = $ZDate($ZTimeStamp, 3), tasks = $Get(^Contrast.Count("tasks", today))
	Try {
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_EVENTS_PER_GENERATION", 100)
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_RELEASES_PER_GENERATION", 10)
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_VISITOR_TASKS_PER_DAY", tasks + 10)
		Set ws = ##class(Contrast.Test.Workspace).Visitor("cq")
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made by Create") Quit
		Set w = ##class(Contrast.Test.Workspace).Ws(ws, 1)
		Set token = ##class(Contrast.Test.Workspace).PreviewOne(w)
		If '$$$AssertTrue(token '= "", "a preview of one ready order") Quit
		If '$$$AssertStatusOK(##class(Contrast.Test.Workspace).Approve(w, token), "its release is approved") Quit
		Set releaseId = ..Value("SELECT id FROM Contrast_Data.Release WHERE workspaceId = ?", ws)
		Set revision = +..Value("SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", ws)
		If '$$$AssertTrue((releaseId '= "") && (revision > 0), "the release "_releaseId_" moved the revision to "_revision) Quit
		Set before = ..CancelState(ws, releaseId)

		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_EVENTS_PER_GENERATION", revision)
		Set sc = ..CancelOnce(w, releaseId)
		If $$$AssertStatusNotOK(sc, "the cancel at the limit of events is refused") {
			Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
			Do $$$AssertEquals(code, "quota_exceeded", "quota_exceeded")
			Do $$$AssertEquals($Select($IsObject(details): details.%ToJSON(), 1: ""), {"limit": "events", "value": (revision)}.%ToJSON(), "details.limit events and details.value the limit in force")
		}
		Do $$$AssertEquals(..CancelState(ws, releaseId), before, "the refused cancel changed nothing")
		Do $$$AssertEquals($Get(^||Contrast.Request("locked")), "", "the lock was released")

		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_EVENTS_PER_GENERATION", revision + 1)
		If $$$AssertStatusOK(..CancelOnce(w, releaseId), "with room for one event the cancel is made") {
			Set after = ..CancelState(ws, releaseId)
			Do $$$AssertEquals($Piece(after, " ", 1, 4), "cancelled cancelled 0 "_(revision + 1), "the release and its packing task cancelled, no reservation active, the revision one more")
		}
	} Catch ex {
		Do $$$AssertFailure("TestCancelQuota raised "_ex.DisplayString())
	}
	Kill ^||Contrast.Request
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	If ws '= "" Do ##class(Contrast.Test.Workspace).Forget(ws)
	Do ##class(Contrast.Test.Workspace).PutCount("tasks", today, tasks)
	Do ..ReleaseWorker(held)
}

/// <method>Contrast.Release:Cancel</method> of release <var>releaseId</var> of the visitor's workspace <var>w</var>
/// with an empty body, as its route calls it: with a key, under the request's state that
/// <method>Contrast.Workspace:Resolve</method> leaves. Returns its status.
ClassMethod CancelOnce(w As %DynamicObject, releaseId As %String) As %Status
{
	Do ##class(Contrast.Test.Workspace).Request(w.workspaceId, w.generation)
	Set ^||Contrast.Request("key") = ..NewKey(), ^||Contrast.Request("requestHash") = "cancel-quota-test"
	New %request
	Set %request = ##class(%CSP.Request).%New(), %request.Method = "POST", %request.URL = "/contrast/api/v1/releases/"_releaseId_"/cancel"
	Quit ##class(Contrast.Release).Cancel(w, releaseId, {}, .answer, .answered)
}

/// What a cancel changes in workspace <var>ws</var>, in words: the release's state, its packing task's, its active
/// reservations, the revision, the current plan, then the counts of the workspace's hand-offs, operations and audit
/// events.
ClassMethod CancelState(ws As %String, releaseId As %String) As %String
{
	Set out = ..Value("SELECT state FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ws, releaseId)
	Set out = out_" "_..Value("SELECT state FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND releaseId = ?", ws, releaseId)
	Set out = out_" "_..Value("SELECT COUNT(*) FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ? AND state = 'active'", ws, releaseId)
	Set out = out_" "_..Value("SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Set out = out_" "_..Value("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", ws)
	For table = "Handoff", "Operation", "AuditEvent" {
		Set out = out_" "_table_":"_..Value("SELECT COUNT(*) FROM Contrast_Data."_table_" WHERE workspaceId = ?", ws)
	}
	Quit out
}

/// AC-24 on a fresh F1 in test mode, the worker held: the preview of the selection <code>due_now</code> approved with a
/// new key makes one release, <code>rel-1-1</code>, of the reference's 94 orders, with 813 units of active reservations
/// on 23 lots, per part and per lot as the reference's <code>dueNowReleaseTakes</code>, and leaves the 3 orders it
/// excludes in no release. Its packing task <code>pk-1-1</code> is pending until one pass of the worker's test hook
/// sends <code>packing_task_create</code>, then open, with exactly one task of the product's workflow in role
/// <code>ContrastPacking</code> whose subject holds <code>base/pk-1-1</code> and the approval's operation succeeded.
/// The handler answers "not yet" on the pass that sends and "done" on a later one that finds the task recorded, so
/// passes run, each with the row made due, until the creation is delivered: then the audit
/// <code>release_approved</code> comes before the one <code>handoff_delivered</code> of that creation. The plan and the
/// board are the reference's <code>afterReleaseOfDueNow</code>.
Method TestApprove()
{
	If '..InTestMode() Quit
	Set x = ..Extras()
	If '$$$AssertTrue($IsObject(x), "the reference's figures are readable at "_..#EXTRAS) Quit
	If '..FirstRelease() Quit
	Set generation = ..Ws("generation"), planBefore = ..Ws("currentPlanId")
	Set status = ..Http("POST", "/releases/preview", {"selection": "due_now"}, "", , .answer)
	If '$$$AssertEquals(status, 200, "the preview of the selection due_now answers 200: "_..Text(answer)) Quit
	Set status = ..Http("POST", "/releases", {"previewToken": (answer.previewToken)}, ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 201, "the approval answers 201: "_..Text(answer)) Quit
	Set releaseId = answer.release.releaseId, taskId = answer.release.packingTask.packingTaskId
	Set operationId = answer.handoffOperation.operationId
	Do $$$AssertEquals(releaseId, "rel-"_generation_"-1", "the first release of the generation")
	Do $$$AssertEquals(taskId, "pk-"_generation_"-1", "its packing task")
	Do $$$AssertEquals(answer.handoffOperation.state, "pending", "the approval's operation is pending")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS), 1, "one release")
	Do ..AssertDueNowRelease(releaseId, x)

	// The packing task: pending until the pass delivers its creation, then open, with one task in the product.
	Do $$$AssertEquals(..TaskState(taskId), "pending", "the packing task is pending before the pass")
	Do $$$AssertEquals(..PackingTasks(..#WS_"/"_taskId), 0, "no task of the product's workflow holds "_..#WS_"/"_taskId_" before the pass")
	If '$$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).TestRun(), "one pass of the worker's test hook") Quit
	Do $$$AssertEquals(..AwaitTask(taskId, "open", 30), "open", "the packing task is open after the pass")
	Set createId = ..Value("SELECT id FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_create' AND objectId = ?", ..#WS, taskId)
	Do $$$AssertEquals(..Deliver(createId, 10), "delivered", "packing_task_create is delivered")
	Do $$$AssertEquals(..PackingTasks(..#WS_"/"_taskId), 1, "exactly one task in role "_..#ROLE_" whose subject holds "_..#WS_"/"_taskId)
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ..#WS, operationId), "succeeded", "the approval's operation succeeded once the task opened")

	// The audits in order: the approval, then one delivery of the packing task's creation.
	Set approved = ..Value("SELECT seq FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'release_approved' AND objectId = ?", ..#WS, releaseId)
	Set delivered = ..Value("SELECT seq FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'handoff_delivered' AND objectId = ?", ..#WS, createId)
	Do $$$AssertEquals(..Audits("release_approved", releaseId), 1, "one audit release_approved")
	Do $$$AssertEquals(..Audits("handoff_delivered", createId), 1, "one audit handoff_delivered for the packing task's creation")
	Do $$$AssertTrue((approved '= "") && (delivered '= "") && (+approved < +delivered), "release_approved ("_approved_") comes before handoff_delivered ("_delivered_")")

	// The plan and the board after the release.
	Set planAfter = ..Value("SELECT planIdAfter FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ..#WS, releaseId)
	Do $$$AssertEquals(..Ws("currentPlanId"), planAfter, "the plan in force is the release's planIdAfter")
	Do ..AssertAfterDueNow(planBefore, planAfter, x, "the plan after the release")
	Do ..AssertBoard(x.afterReleaseOfDueNow.statesByDueGroup, "GET /board after the release")
}

/// AC-24 on a fresh F1 in test mode: every call to the product writes one line to the instance's event log, a call to
/// its lots or its workflow with the caller's transaction level, and a call that never runs inside a transaction says
/// so when it is refused there. The approval of the orders due now and the worker's pass that hands its packing task
/// and its reserved quantities over make such calls, and the record of every line written meanwhile holds none made
/// inside a transaction.
Method TestNoExternalCallInTransaction()
{
	If '..InTestMode() Quit
	If '..FirstRelease() Quit
	Set log = ##class(Contrast.Test.API).LastLogId()
	Set status = ..Http("POST", "/releases/preview", {"selection": "due_now"}, "", , .answer)
	If '$$$AssertEquals(status, 200, "the preview of the selection due_now answers 200: "_..Text(answer)) Quit
	Set status = ..Http("POST", "/releases", {"previewToken": (answer.previewToken)}, ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 201, "the approval answers 201: "_..Text(answer)) Quit
	If '$$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).TestRun(), "one pass of the worker's test hook") Quit
	Do $$$AssertEquals(..AwaitTask(answer.release.packingTask.packingTaskId, "open", 30), "open", "the pass handed the packing task over")
	Set lines = ..CallLines(log), n = $ListLength(lines), inside = 0, levels = 0, example = "", bare = 0, bareExample = ""
	For i = 1:1:n {
		Set line = $List(lines, i)
		If line [ "tlevel=" {
			Set levels = levels + 1
			If +$Piece(line, "tlevel=", 2) '= 0 Set inside = inside + 1, example = line
		} ElseIf line [ "never runs inside a transaction" {
			Set inside = inside + 1, example = line
		} Else {
			Set bare = bare + 1
			If bareExample = "" Set bareExample = line
		}
	}
	Do $$$LogMessage(n_" calls to the product were recorded during the approval and its pass, "_levels_" of them with the caller's transaction level")
	// A call path that writes no level cannot be judged from its line: each is named, so a new one is seen.
	Do $$$LogMessage(bare_" of them carry no transaction level and were not refused"_$Select(bare: " (e.g. "_$Extract(bareExample, 1, 300)_")", 1: ""))
	Do $$$AssertTrue(levels > 0, "the approval's hand-offs called the product's lots or workflow, so the record holds calls with a transaction level: "_levels)
	Do $$$AssertEquals(inside, 0, "no call to the product was made inside a transaction (e.g. "_example_")")
}

/// AC-26 on F1 in test mode: the approval of the orders due now sent twice with key K is one release, the second answer
/// the first again with <code>Idempotency-Replayed: true</code> and its <code>Location</code>; K sent with the preview of
/// queue positions 1 to 3 answers <code>409 idempotency_conflict</code> with <code>currentRevision</code>, and that body
/// with no key <code>400 idempotency_key_required</code>, neither writing anything. The two pauses of the lock are
/// <method>TestIdempotencyShortPause</method> and <method>TestIdempotencyLongPause</method>, each on a fresh F1 of its
/// own.
Method TestIdempotency()
{
	If '..InTestMode() Quit
	Set x = ..Extras()
	If '$$$AssertTrue($IsObject(x), "the reference's figures are readable at "_..#EXTRAS) Quit
	If '..FirstRelease() Quit
	Set first3 = []
	Set iter = x.releaseOfFirstThree.orders.%GetIterator()
	While iter.%GetNext(, .order) { Do first3.%Push(order.orderId) }
	Set status = ..Http("POST", "/releases/preview", {"selection": "due_now"}, "", , .answer)
	If '$$$AssertEquals(status, 200, "the preview of the selection due_now answers 200: "_..Text(answer)) Quit
	Set due = answer.previewToken
	Set status = ..Http("POST", "/releases/preview", {"orderIds": (first3)}, "", , .answer)
	If '$$$AssertEquals(status, 200, "the preview of positions 1 to 3 answers 200: "_..Text(answer)) Quit
	Set other = answer.previewToken, key = ..NewKey()

	Set status = ..Http("POST", "/releases", {"previewToken": (due)}, key, , .first, .headers, .firstText)
	If '$$$AssertEquals(status, 201, "the approval with K answers 201: "_..Text(first)) Quit
	Set location = $Get(headers("LOCATION")), releaseId = first.release.releaseId
	Set own = ..Own("c-idempotency-"_$Job_"-"), before = ..Snapshot(own)
	Set status = ..Http("POST", "/releases", {"previewToken": (due)}, key, , .again, .headers, .againText)
	Do $$$AssertEquals(status, 201, "the same approval with K answers 201 again")
	Do $$$AssertEquals($Get(headers("IDEMPOTENCY-REPLAYED")), "true", "Idempotency-Replayed: true")
	Do $$$AssertEquals(againText, firstText, "the second answer is the first, byte for byte")
	Do $$$AssertEquals($Get(headers("LOCATION")), location, "with the first Location")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS), 1, "still one release")

	Set status = ..Http("POST", "/releases", {"previewToken": (other)}, key, , .answer)
	Do ..AssertAnswer(status, answer, 409, "idempotency_conflict", "", "", "K with another body")
	If $IsObject(answer) Do $$$AssertEquals(answer.currentRevision, ..Ws("revision"), "the conflict names the current revision")
	Set status = ..Http("POST", "/releases", {"previewToken": (other)}, "", , .answer)
	Do ..AssertAnswer(status, answer, 400, "idempotency_key_required", "", "", "the approval with no key")
	Do ..AssertUnchanged(before, "the replay and the refusals", own)
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Preview WHERE workspaceId = ? AND id = ?", ..#WS, ..PreviewId(other)), "valid", "the preview of positions 1 to 3 is still valid")
	Do ..Own("")
}

/// AC-26's short pause, on a fresh F1 in test mode: while <code>TestPause</code> holds the workspace lock for less than
/// the lock wait, the approval of the orders due now is sent twice at once with one key, from two processes; both wait
/// on the lock, one makes the release and the other answers its answer again. The lock wait is raised for the case, so
/// the second request still waits while the first approves, and put back on every path.
Method TestIdempotencyShortPause()
{
	If '..InTestMode() Quit
	If '..FirstRelease() Quit
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_LOCK_WAIT_SECONDS")
	Kill ^IRIS.Temp.ContrastReleaseTest("send")
	Try {
		Set token = ..DueNowToken("the short pause")
		If token = "" Quit
		Set key = ..NewKey(), pause = 3
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", "30")
		If '$$$AssertStatusOK(##class(Contrast.Workspace).TestPause(..#WS, pause), "TestPause holds the lock for "_pause_" seconds, less than the lock wait") Quit
		Job ##class(Contrast.Test.Release).SendJob(token, key, "a", 0)
		Job ##class(Contrast.Test.Release).SendJob(token, key, "b", 0)
		If '..AwaitJobs($ListBuild("a", "b"), 120, .sent) Quit
		Set created = 0, replayed = 0
		For slot = "a", "b" {
			Set one = sent(slot)
			Do $$$AssertEquals($List(one, 3), 201, "request "_slot_" answers 201: "_$Extract($List(one, 4), 1, 300))
			If $List(one, 5) = "true" { Set replayed = replayed + 1 } Else { Set created = created + 1 }
			Do $$$AssertTrue($List(one, 7) >= 1, "request "_slot_" waited on the lock: answered after "_$FNumber($List(one, 7), "", 1)_" s")
		}
		Do $$$AssertEquals(created_" "_replayed, "1 1", "one request made the release and the other answered its answer again")
		Do $$$AssertEquals($List(sent("a"), 4), $List(sent("b"), 4), "both answers are the same body")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS), 1, "exactly one release")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Kill ^IRIS.Temp.ContrastReleaseTest("send")
}

/// AC-26's long pause, on a fresh F1 in test mode: while <code>TestPause</code> holds the workspace lock for longer than
/// the lock wait, the approval of the orders due now with key K answers <code>503 workspace_busy</code> with
/// <code>Retry-After</code> and writes nothing; once the lock is free, K again makes the release, and a third time
/// answers it again: exactly one release. The audit events compared are those of the test's own requests, since the
/// instance's own work writes others while the request waits out the lock.
Method TestIdempotencyLongPause()
{
	If '..InTestMode() Quit
	If '..FirstRelease() Quit
	Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
	Set token = ..DueNowToken("the long pause")
	If token = "" Quit
	Set key = ..NewKey()
	If '$$$AssertStatusOK(##class(Contrast.Workspace).TestPause(..#WS, wait + 4), "TestPause holds the lock for longer than the lock wait") Quit
	Set own = ..Own("c-long-pause-"_$Job_"-"), before = ..Snapshot(own)
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, key, , .answer, .headers)
	Do ..AssertAnswer(status, answer, 503, "workspace_busy", "", "", "the approval while the lock is held")
	Do $$$AssertTrue(+$Get(headers("RETRY-AFTER")) > 0, "with Retry-After: "_$Get(headers("RETRY-AFTER")))
	Do ..AssertUnchanged(before, "the refused approval", own)
	Do ..Own("")
	Lock +^Contrast.Lock(..#WS):(wait + 20)
	Set got = $Test
	If got Lock -^Contrast.Lock(..#WS)
	If '$$$AssertTrue(got, "the holder lets go of the lock") Quit
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, key, , .answer, .headers, .text)
	Do $$$AssertEquals(status, 201, "the retry with K makes the release: "_..Text(answer))
	Do $$$AssertEquals($Get(headers("IDEMPOTENCY-REPLAYED")), "", "and is no replay")
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, key, , .answer, .headers, .again)
	Do $$$AssertEquals(status_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "201 true", "K a third time answers the release again")
	Do $$$AssertEquals(again, text, "with the same body")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS), 1, "exactly one release")
}

/// AC-27 on a fresh F1 in test mode: tabs X and Y each preview the selection <code>due_now</code>; X approves; Y's
/// approval with its own key answers <code>409 already_released</code> (checked before the release digest is compared)
/// with the 94 orders in <code>details.orderIds</code> and X's release in <code>details.releaseIds</code>, and writes
/// nothing: Y's preview stays valid.
Method TestTwoTabs()
{
	If '..InTestMode() Quit
	If '..FirstRelease() Quit
	Set status = ..Http("POST", "/releases/preview", {"selection": "due_now"}, "", , .answer)
	If '$$$AssertEquals(status, 200, "tab X's preview answers 200: "_..Text(answer)) Quit
	Set x = answer.previewToken
	Set status = ..Http("POST", "/releases/preview", {"selection": "due_now"}, "", , .answer)
	If '$$$AssertEquals(status, 200, "tab Y's preview answers 200: "_..Text(answer)) Quit
	Set y = answer.previewToken
	Set status = ..Http("POST", "/releases", {"previewToken": (x)}, ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 201, "X's approval answers 201: "_..Text(answer)) Quit
	Set releaseId = answer.release.releaseId
	Set orders = ##class(%DynamicArray).%FromJSON(..Value("SELECT orderIds FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ..#WS, releaseId))
	Set own = ..Own("c-two-tabs-"_$Job_"-"), before = ..Snapshot(own)
	Set status = ..Http("POST", "/releases", {"previewToken": (y)}, ..NewKey(), , .answer)
	Do ..AssertAnswer(status, answer, 409, "already_released", "", "", "Y's approval with its own key")
	Set details = $Select($IsObject(answer) && (answer.%GetTypeOf("details") = "object"): answer.details, 1: {})
	Do $$$AssertEquals(..SameIds(details.orderIds, orders), "0/0", "details.orderIds lists the release's "_orders.%Size()_" orders (missing/extra)")
	Do $$$AssertEquals($Select(details.%GetTypeOf("releaseIds") = "array": details.releaseIds.%ToJSON(), 1: ""), [(releaseId)].%ToJSON(), "details.releaseIds names X's release")
	Do ..AssertUnchanged(before, "Y's refused approval", own)
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Preview WHERE workspaceId = ? AND id = ?", ..#WS, ..PreviewId(y)), "valid", "Y's preview is still valid")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS), 1, "one release")
	Do ..Own("")
}

/// AC-27 on a fresh F1 in test mode: while <code>TestPause</code> holds the lock for less than the lock wait, ten
/// approvals of ten single ready orders are sent at once, each with its own key, from ten processes. Each answers
/// <code>201</code>, or <code>503 workspace_busy</code> with <code>Retry-After</code> and is sent again with its key
/// after it, until it answers 201. Then exactly ten releases exist, each order is in one of them, and on no lot do the
/// active reservations exceed its quantity.
Method TestParallel()
{
	If '..InTestMode() Quit
	Kill ^IRIS.Temp.ContrastReleaseTest("send")
	Try {
		Set ids = ..ReadyOrders(10), slots = ""
		Set releases = ..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS)
		If '$$$AssertEquals(ids.%Size(), 10, "the plan holds ten ready orders") Quit
		For i = 1:1:10 {
			Set status = ..Http("POST", "/releases/preview", {"orderIds": [(ids.%Get(i - 1))]}, "", , .answer)
			If '$$$AssertEquals(status, 200, "the preview of order "_i_" answers 200: "_..Text(answer)) Quit
			Set token(i) = answer.previewToken, slots = slots_$ListBuild(i)
		}
		If $ListLength(slots) '= 10 Quit
		Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS"), pause = $Select(wait > 2: wait - 2, 1: 1)
		If '$$$AssertStatusOK(##class(Contrast.Workspace).TestPause(..#WS, pause), "TestPause holds the lock for "_pause_" seconds, less than the lock wait of "_wait) Quit
		For i = 1:1:10 {
			Set key = ..NewKey(), one = token(i)
			Job ##class(Contrast.Test.Release).SendJob(one, key, i, 30)
		}
		If '..AwaitJobs(slots, 600, .sent) Quit
		Set busy = 0
		For i = 1:1:10 {
			Set one = sent(i), first = $List(one, 1)
			Do $$$AssertTrue((first = 201) || (first = 503), "approval "_i_" first answers 201 or 503: "_first)
			If first = 503 {
				Set busy = busy + 1
				Do $$$AssertTrue(+$List(one, 2) > 0, "approval "_i_": its 503 carries Retry-After: "_$List(one, 2))
			}
			Do $$$AssertEquals($List(one, 3), 201, "approval "_i_" answers 201 in the end, after "_$List(one, 6)_" tries: "_$Extract($List(one, 4), 1, 300))
		}
		Do $$$LogMessage(busy_" of the ten approvals first answered 503 workspace_busy and were sent again")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS), releases + 10, "exactly ten releases more")
		Set generation = ..Ws("generation"), inOne = 0
		For i = 1:1:10 {
			Set orderId = ids.%Get(i - 1)
			Set n = ..Value("SELECT COUNT(DISTINCT releaseId) FROM Contrast_Data.Reservation WHERE workspaceId = ? AND orderId = ? AND state = 'active'", ..#WS, orderId)
			If (n = 1) && ($Get(^Contrast.OrderRelease(..#WS, generation, orderId)) '= "") Set inOne = inOne + 1
		}
		Do $$$AssertEquals(inOne, 10, "each of the ten orders is in one release")
		Do $$$AssertEquals(..OverReserved(generation, .example), 0, "on no lot do the active reservations exceed its quantity (e.g. "_$Get(example)_")")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Kill ^IRIS.Temp.ContrastReleaseTest("send")
}

/// AC-28 on F1 in test mode, each case refused with nothing written: (b) a preview whose row's <code>expiresAt</code> the
/// test sets back answers <code>409 preview_expired</code>; (d) after <code>TestSettings</code> sets
/// <code>overdueBasis</code> to <code>past_eta</code>, which is part of the rules digest and moves no pick,
/// <code>409 stale_preview</code> with one change, <code>rules_changed</code>, its <code>orderId</code> null and its
/// <code>before</code> and <code>after</code> the old and the new rules digest; (a) after <code>TestSettings</code> moves
/// the planning date on until the first of the reference's lots of the order at queue position 1 to expire is too
/// short-lived for it (a day on, to 2026-12-12, when the last day of the shelf life counts; three days on, to 2026-12-14,
/// by default, when it is too soon), <code>409 stale_preview</code> with changes per order, among them one for that
/// order, whose lot it can no longer take;
/// (c) a used preview approved with a new key, <code>409 stale_preview</code> with no change. Each setting is put back
/// before the next case; (c), the one case that releases, runs last. Every change of a setting plans again, so after
/// each the test waits until the checks our routes ask for pass before it sends the next request. In (a), the order's
/// evidence then shows each such lot <code>shelf_life_too_short</code> at the new boundary.
Method TestStale()
{
	If '..InTestMode() Quit
	Set x = ..Extras()
	If '$$$AssertTrue($IsObject(x), "the reference's figures are readable at "_..#EXTRAS) Quit
	If '..FirstRelease() Quit
	Set first = ""
	Set iter = x.releaseOfFirstThree.orders.%GetIterator()
	While iter.%GetNext(, .order) { If order.position = 1 Set first = order }
	If '$$$AssertTrue($IsObject(first), "the reference names the order at queue position 1") Quit
	Set own = ..Own("c-stale-"_$Job_"-")

	// (b) An expired preview.
	Set token = ..DueNowToken("(b)")
	If token = "" Quit
	Do ..Exec("UPDATE Contrast_Data.Preview SET expiresAt = ? WHERE workspaceId = ? AND id = ?", ..Later(-60), ..#WS, ..PreviewId(token))
	Set before = ..Snapshot(own)
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, ..NewKey(), , .answer)
	Do ..AssertAnswer(status, answer, 409, "preview_expired", "", "", "(b) a preview past its expiry")
	Do ..AssertUnchanged(before, "(b)", own)

	// (d) A rule that is part of the digest and moves no pick.
	Set basis = ..Ws("overdueBasis"), hash = ..Ws("rulesHash")
	Set token = ..DueNowToken("(d)")
	If token = "" Quit
	If '$$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(..#WS, {"overdueBasis": "past_eta"}), "(d) TestSettings sets overdueBasis past_eta") Quit
	If '..AwaitReady("data,python,plan", 60) Quit
	Set newHash = ..Ws("rulesHash")
	Do $$$AssertNotEquals(newHash, hash, "(d) the rules digest moves")
	Set before = ..Snapshot(own)
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, ..NewKey(), , .answer)
	Do ..AssertAnswer(status, answer, 409, "stale_preview", "", "", "(d) a preview of other rules")
	Set changes = ..Changes(answer)
	If $$$AssertEquals(changes.%Size(), 1, "(d) one change: "_changes.%ToJSON()) {
		Set change = changes.%Get(0)
		Do $$$AssertEquals(change.change, "rules_changed", "(d) rules_changed")
		Do $$$AssertEquals(change.%GetTypeOf("orderId"), "null", "(d) its orderId is null")
		Do $$$AssertEquals(change.before, hash, "(d) before is the old rules digest")
		Do $$$AssertEquals(change.after, newHash, "(d) after is the new rules digest")
	}
	Do ..AssertUnchanged(before, "(d)", own)
	Do $$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(..#WS, {"overdueBasis": (basis)}), "(d) overdueBasis is put back")
	Do $$$AssertEquals(..Ws("rulesHash"), hash, "(d) the rules digest is the first one again")
	If '..AwaitReady("data,python,plan", 60) Quit

	// (a) The planning date moved on until the order at position 1 can no longer take the first of its lots to expire:
	// its boundary reaches that lot's expiry date, and passes it by a day when the last day of the shelf life counts.
	Set planningDate = ..Ws("planningDate"), tooSoon = (##class(Contrast.Stage.Workspace).LastDay(..Ws("shelfLifeLastDay")) = "too_soon")
	Set earliest = "", iter = first.picks.%GetIterator()
	While iter.%GetNext(, .pick) {
		Set day = $ZDateH($Extract(pick.expiry, 1, 10), 3)
		If (earliest = "") || (day < earliest) Set earliest = day
	}
	Set moved = $ZDate(earliest - ..Ws("shelfLifeDays") + 'tooSoon, 3)
	Set token = ..DueNowToken("(a)")
	If token = "" Quit
	If '$$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(..#WS, {"planningDate": (moved)}), "(a) TestSettings sets planningDate "_moved) Quit
	If '..AwaitReady("data,python,plan", 60) Quit
	Set boundary = ..Ws("planningDate") + ..Ws("shelfLifeDays"), short = ""
	Set iter = first.picks.%GetIterator()
	While iter.%GetNext(, .pick) {
		Set day = $ZDateH($Extract(pick.expiry, 1, 10), 3)
		If (day < boundary) || (tooSoon && (day = boundary)) Set short = short_$ListBuild(pick.lot)
	}
	Do $$$AssertTrue(short '= "", "(a) the reference's picks of the order at position 1 hold a lot too short-lived at the boundary "_$ZDate(boundary, 3)_": "_$ListToString(short))
	Set before = ..Snapshot(own)
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, ..NewKey(), , .answer)
	Do ..AssertAnswer(status, answer, 409, "stale_preview", "", "", "(a) a preview of another planning date")
	Set changes = ..Changes(answer), entry = "", kinds = ",state_changed,picks_changed,no_longer_open,", odd = ""
	Set iter = changes.%GetIterator()
	While iter.%GetNext(, .change) {
		If kinds '[ (","_change.change_",") Set odd = odd_" "_change.change
		If change.orderId = first.orderId Set entry = change
	}
	Do $$$AssertTrue(changes.%Size() > 0, "(a) the changes are listed per order: "_changes.%Size())
	Do $$$AssertEquals(odd, "", "(a) every change is state_changed, picks_changed or no_longer_open")
	If $$$AssertTrue($IsObject(entry), "(a) one change names the order at position 1, "_first.orderId) {
		If entry.change = "picks_changed" {
			Set held = ..PickLots(entry.before), holds = ..PickLots(entry.after)
			For i = 1:1:$ListLength(short) {
				Set lot = $List(short, i)
				Do $$$AssertTrue($ListFind(held, lot), "(a) its picks before hold lot "_lot)
				Do $$$AssertNotTrue($ListFind(holds, lot), "(a) its picks after no longer hold lot "_lot)
			}
		} Else {
			Do $$$AssertEquals(entry.change, "state_changed", "(a) the order at position 1 changed its picks or its state: "_entry.%ToJSON())
			Do $$$AssertNotEquals(entry.after, "ready", "(a) it is no longer ready")
		}
	}
	Do ..AssertUnchanged(before, "(a)", own)
	// Why it changed, as the order's panel shows it: each such lot is too short-lived at the new boundary.
	Set status = ..Http("GET", "/orders/"_first.orderId_"/evidence", "", "", , .answer)
	If $$$AssertEquals(status, 200, "(a) GET /orders/"_first.orderId_"/evidence answers 200: "_..Text(answer)) {
		Kill lotStatus
		Set parts = answer.parts.%GetIterator()
		While parts.%GetNext(, .part) {
			Set lots = part.lots.%GetIterator()
			While lots.%GetNext(, .lot) { Set lotStatus(lot.lotId) = lot.status }
		}
		For i = 1:1:$ListLength(short) {
			Set lot = $List(short, i)
			Do $$$AssertEquals($Get(lotStatus(lot)), "shelf_life_too_short", "(a) at boundary "_$ZDate(boundary, 3)_" the order's lot "_lot_" is shelf_life_too_short")
		}
	}
	Do $$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(..#WS, {"planningDate": ($ZDate(planningDate, 3))}), "(a) the planning date is put back")
	If '..AwaitReady("data,python,plan", 60) Quit

	// (c) A used preview with a new key.
	Set token = ..DueNowToken("(c)")
	If token = "" Quit
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 201, "(c) the preview is approved: "_..Text(answer)) Quit
	Set before = ..Snapshot(own)
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, ..NewKey(), , .answer)
	Do ..AssertAnswer(status, answer, 409, "stale_preview", "", "", "(c) the used preview with a new key")
	Do $$$AssertEquals(..Changes(answer).%Size(), 0, "(c) no change listed")
	Do ..AssertUnchanged(before, "(c)", own)
	Do ..Own("")
}

/// AC-29's third case, on a fresh F1 in test mode: with <code>release_commit</code> set, the approval of the orders due
/// now with key K answers <code>500 server_error</code> and writes nothing (<method>AssertCommitFails</method>); K again
/// makes exactly one release, with one active reservation per pick of the preview.
Method TestFailBeforeCommit()
{
	If '..InTestMode() Quit
	If '..FirstRelease() Quit
	Set status = ..Http("POST", "/releases/preview", {"selection": "due_now"}, "", , .answer)
	If '$$$AssertEquals(status, 200, "the preview of the selection due_now answers 200: "_..Text(answer)) Quit
	Set token = answer.previewToken, key = ..NewKey(), picks = 0
	Set iter = answer.orders.%GetIterator()
	While iter.%GetNext(, .order) { Set picks = picks + order.picks.%Size() }
	Do ..AssertCommitFails(token, key, "the approval of the orders due now")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS), 0, "no release after the failed approval")
	Set status = ..Http("POST", "/releases", {"previewToken": (token)}, key, , .answer)
	If '$$$AssertEquals(status, 201, "the same key then approves: "_..Text(answer)) Quit
	Set releaseId = answer.release.releaseId
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS), 1, "exactly one release")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ? AND state = 'active'", ..#WS, releaseId), picks, "one active reservation per pick")
	Do $$$AssertEquals(..Audits("release_approved"), 1, "one audit release_approved")
}

/// AC-23 on F1, no hook: the preview of the selection <code>due_now</code> answers a token of its form; of the
/// reference's 97 orders due now, its 94 in the release with 116 baskets and 813 units from 23 lots, per part as
/// <code>dueNowReleaseTakes</code>; <code>excluded</code> lists the reference's 3, each short with its primary blocker.
/// It reserves nothing: no reservation row, the revision unchanged, no quantity reserved on any of the product's lots.
Method TestPreviewReservesNothing()
{
	Set x = ..Extras()
	If '$$$AssertTrue($IsObject(x), "the reference's figures are readable at "_..#EXTRAS) Quit
	Set after = x.afterReleaseOfDueNow
	If '..FirstRelease() Quit
	If '..AwaitReady("data,python,plan", 30) Quit
	Set revision = ..Ws("revision")
	Set status = ..Http("POST", "/releases/preview", {"selection": "due_now"}, "", , .answer)
	If '$$$AssertEquals(status, 200, "the preview of the selection due_now answers 200: "_..Text(answer)) Quit
	Do $$$AssertTrue($Match(answer.previewToken, "pv-[0-9a-f]{32}"), "the token is pv- and 32 hex characters: "_answer.previewToken)
	Do $$$AssertEquals(answer.totals.orders + answer.excluded.%Size(), after.dueNowSelected, "the orders due now the selection holds")
	Do ..AssertTotals(answer.totals, after.releasedOrders, after.releasedBaskets, ..Sum(after.reservedUnitsByPart), after.reservedLots, "the preview")
	Set ids = []
	Set iter = answer.orders.%GetIterator()
	While iter.%GetNext(, .order) { Do ids.%Push(order.orderId) }
	Do $$$AssertEquals(..SameIds(ids, ..DueNowIds(x)), "0/0", "the preview's orders are the reference's by id (missing/extra)")
	Do ..AssertPerPart(answer.perPart, x.dueNowReleaseTakes, "the preview")
	Do ..AssertExcluded(answer.excluded, after.excluded, "the preview")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Reservation WHERE workspaceId = ?", ..#WS), 0, "afterwards no reservation row")
	Do $$$AssertEquals(..Ws("revision"), revision, "the workspace revision unchanged")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE quantityReserved IS NOT NULL AND quantityReserved <> 0"), 0, "no quantity reserved on any of the product's lots")
}

/// AC-23 on F2, which it only reads: the selection <code>due_now</code> now holds only the 3 short orders, so its
/// preview answers <code>409 invalid_state</code> with <code>details.state</code> <code>nothing_ready</code>; a selection
/// name the route does not know answers <code>400 bad_request</code>. Neither writes anything.
Method TestNothingReady()
{
	Set x = ..Extras()
	If '$$$AssertTrue($IsObject(x), "the reference's figures are readable at "_..#EXTRAS) Quit
	If '..OnF2(.releaseId) Quit
	Set planId = ..Ws("currentPlanId"), left = []
	Set rs = ..Rows("SELECT orderId FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND dueGroup IN ('overdue', 'today') AND state <> 'released'", ..#WS, planId)
	While rs.%Next() { Do left.%Push(rs.orderId) }
	Set want = []
	Set iter = x.afterReleaseOfDueNow.excluded.%GetIterator()
	While iter.%GetNext(, .entry) { Do want.%Push(entry.orderId) }
	Do $$$AssertEquals(..SameIds(left, want), "0/0", "the orders due now not released are the reference's 3 short ones (missing/extra)")
	Set own = ..Own("c-nothing-ready-"_$Job_"-"), before = ..Snapshot(own)
	Set status = ..Http("POST", "/releases/preview", {"selection": "due_now"}, "", , .answer)
	Do ..AssertAnswer(status, answer, 409, "invalid_state", "", "", "F2: the preview of the selection due_now")
	Do $$$AssertEquals($Select($IsObject(answer) && (answer.%GetTypeOf("details") = "object"): answer.details.state, 1: ""), "nothing_ready", "details.state nothing_ready")
	Set status = ..Http("POST", "/releases/preview", {"selection": "due_tomorrow"}, "", , .answer)
	Do ..AssertAnswer(status, answer, 400, "bad_request", "selection", "out_of_range", "a selection name the route does not know")
	Do ..AssertUnchanged(before, "the refused previews", own)
	Do ..Own("")
}

/// AC-25's base half on F2, which it only reads but for the cube: each lot the release reserves on carries in the
/// product's <code>quantityReserved</code> its active reservations, 813 in all on 23 lots and no other lot reserved; the
/// reference's 7 lots of PART001 carry 10 each. After the test synchronises the product's inventory cube, its MDX
/// <code>availableQuantity</code> for PART001 is 0. The cube is built first when it holds no facts, as on an install
/// that has never built it, since a synchronisation only adds the changes to a cube already built.
Method TestReservationMirror()
{
	Set x = ..Extras()
	If '$$$AssertTrue($IsObject(x), "the reference's figures are readable at "_..#EXTRAS) Quit
	Set takes = x.dueNowReleaseTakes
	If '..OnF2(.releaseId) Quit
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'reservation_mirror' AND state <> 'delivered'", ..#WS), 0, "every reservation_mirror hand-off of F2's pass is delivered")
	Set rs = ..Rows("SELECT %EXACT(lotId) AS lotId, SUM(quantity) AS units FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ? AND state = 'active' GROUP BY %EXACT(lotId)", ..#WS, releaseId)
	Set total = 0, lots = 0, equal = 0, example = ""
	While rs.%Next() {
		Set lots = lots + 1, reserved = +..Value("SELECT quantityReserved FROM SC_Data.ProductInventory WHERE uid = ?", rs.lotId)
		Set total = total + reserved
		If reserved = rs.units { Set equal = equal + 1 } Else { Set example = rs.lotId_" "_reserved_" of "_rs.units }
	}
	Do $$$AssertEquals(lots, ..LotCount(takes), "the release reserves on the reference's number of lots")
	Do $$$AssertEquals(equal, lots, "each lot's quantityReserved equals its active reservations (e.g. "_example_")")
	Do $$$AssertEquals(total, ..Units(takes), "the lots carry the reference's units in all")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE quantityReserved > 0"), lots, "no other lot of the product is reserved")
	Set iter = takes.PART001.lots.%GetIterator()
	While iter.%GetNext(, .lot) {
		Do $$$AssertEquals(+..Value("SELECT quantityReserved FROM SC_Data.ProductInventory WHERE uid = ?", lot.lotId), lot.quantity, "PART001 lot "_lot.lotId_" carries "_lot.quantity)
	}
	Do $$$AssertEquals(takes.PART001.lots.%Size(), takes.PART001.lotCount, "the reference's PART001 lots")

	// The product's own cube of its lots.
	Set facts = +##class(%DeepSee.Utils).%GetCubeFactCount(..#INVENTORYCUBE)
	If facts = 0 {
		Do $$$LogMessage("the cube "_..#INVENTORYCUBE_" holds no facts on this install, so it is built first")
		If '$$$AssertStatusOK(##class(%DeepSee.Utils).%BuildCube(..#INVENTORYCUBE, 0, 0), "the cube "_..#INVENTORYCUBE_" is built") Quit
	}
	If '$$$AssertStatusOK(##class(%DeepSee.Utils).%SynchronizeCube(..#INVENTORYCUBE, 0), "the test synchronises the cube "_..#INVENTORYCUBE) Quit
	Set available = ..Measure("availableQuantity", "PART001"), reservedUnits = ..Measure("reservedQuantity", "PART001")
	Do $$$AssertEquals(reservedUnits, takes.PART001.units, "MDX reservedQuantity for PART001 is the reference's units")
	Do $$$AssertEquals(available, 0, "MDX availableQuantity for PART001 is 0")
}

/// AC-30 on F2: release <code>rel-1-1</code> cancelled twice with one key; the second answer is the first again. Then
/// passes of the worker's test hook until no hand-off is queued: the release <code>cancelled</code>, its reservations
/// <code>released</code>, its packing task <code>cancelled</code>, no open task of the product's workflow for it, every
/// lot it held back at no reserved quantity, the board back to the reference's Friday ready orders; and a new preview
/// of one cancelled order is accepted, not <code>already_released</code>. The cancel once packing has started is
/// <method>TestCancelAfterPackingStart</method>, on a second F2.
Method TestCancel()
{
	If '..InTestMode() Quit
	Set x = ..Extras()
	If '$$$AssertTrue($IsObject(x), "the reference's figures are readable at "_..#EXTRAS) Quit
	If '..OnF2(.releaseId) Quit
	Set task = ..Rows("SELECT id, subject, state FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND releaseId = ?", ..#WS, releaseId)
	If '$$$AssertTrue(task.%Next(), "the release's packing task exists") Quit
	Set taskId = task.id, subject = task.subject
	Do $$$AssertEquals(task.state, "open", "F2: the packing task is open")
	Do $$$AssertNotEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject), "", "F2: the product holds the open task of "_subject)
	Set picks = ..Value("SELECT COUNT(*) FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ? AND state = 'active'", ..#WS, releaseId)
	Set rs = ..Rows("SELECT DISTINCT %EXACT(lotId) AS lotId FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ?", ..#WS, releaseId), lots = ""
	While rs.%Next() { Set lots = lots_$ListBuild(rs.lotId) }
	Set orders = ##class(%DynamicArray).%FromJSON(..Value("SELECT orderIds FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ..#WS, releaseId))

	Set key = ..NewKey()
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {}, key, , .answer, , .text)
	If '$$$AssertEquals(status, 200, "the cancel answers 200: "_..Text(answer)) Quit
	Do $$$AssertEquals(answer.release.state, "cancelled", "the answer's release is cancelled")
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {}, key, , .again, .headers, .againText)
	Do $$$AssertEquals(status_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "200 true", "the same cancel with the same key answers again")
	Do $$$AssertEquals(againText, text, "with the first answer, byte for byte")
	Do $$$AssertEquals(..Audits("release_cancelled", releaseId), 1, "one audit release_cancelled")

	If '..PassesUntilNoneQueued(10) Quit
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ..#WS, releaseId), "cancelled", "the release is cancelled")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ? AND state = 'active'", ..#WS, releaseId), 0, "no reservation of it is active")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ? AND state = 'released'", ..#WS, releaseId), picks, "each of its reservations is released")
	Do $$$AssertEquals(..TaskState(taskId), "cancelled", "its packing task is cancelled")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject), "", "no open task of the product's workflow has the subject "_subject)
	Set held = 0, example = ""
	For i = 1:1:$ListLength(lots) {
		Set reserved = +..Value("SELECT quantityReserved FROM SC_Data.ProductInventory WHERE uid = ?", $List(lots, i))
		If reserved '= 0 Set held = held + 1, example = $List(lots, i)_" "_reserved
	}
	Do $$$AssertEquals(held, 0, "every lot it held is back at no reserved quantity (e.g. "_example_")")
	If ..AssertBoard({"all": {"ready": (x.fridayStatesByDueGroup.all.ready)}}, "GET /board after the cancel") {
		Do $$$LogMessage("the board is back to "_x.fridayStatesByDueGroup.all.ready.orders_" ready orders")
	}
	Set status = ..Http("POST", "/releases/preview", {"orderIds": [(orders.%Get(0))]}, "", , .answer)
	Do $$$AssertEquals(status, 200, "a new preview of one cancelled order is accepted, not already_released: "_..Text(answer))
}

/// AC-30's second case, on an F2 of its own: <code>POST /releases/rel-1-1/packing/start</code> for F2's release, whose
/// packing task is open, then one pass of the worker's test hook delivers <code>packing_task_start</code> and the
/// packing task is <code>started</code>; the cancel then answers <code>409 cancel_refused</code> and nothing changes.
Method TestCancelAfterPackingStart()
{
	If '..InTestMode() Quit
	If '..OnF2(.releaseId) Quit
	Set taskId = ..Value("SELECT id FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND releaseId = ?", ..#WS, releaseId)
	If '$$$AssertNotEquals(taskId, "", "the release's packing task exists") Quit
	Do $$$AssertEquals(..TaskState(taskId), "open", "F2: the packing task of "_releaseId_" is open")
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the start of packing answers 202: "_..Text(answer)) Quit
	Set startId = ..Value("SELECT TOP 1 id FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ? ORDER BY %ID DESC", ..#WS, taskId)
	If '$$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).TestRun(), "one pass of the worker's test hook") Quit
	Do $$$AssertEquals(..HandoffState(..#WS, startId), "delivered", "the pass delivered packing_task_start")
	// The packing process records the start once the product's task has answered; wait for it a short while.
	If '$$$AssertEquals(..AwaitTask(taskId, "started", 30), "started", "the packing task is started") Quit
	Set own = ..Own("c-cancel-started-"_$Job_"-"), before = ..Snapshot(own)
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {}, ..NewKey(), , .answer)
	Do ..AssertAnswer(status, answer, 409, "cancel_refused", "", "", "the cancel once packing has started")
	Do ..AssertUnchanged(before, "the refused cancel", own)
	Do $$$AssertEquals(..TaskState(taskId)_" "_..Value("SELECT state FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ..#WS, releaseId), "started released", "the packing task still started and the release still released")
	Do ..Own("")
}

/// AC-69's instance half on F2, which it only reads: the plan in force is the reference's
/// <code>afterReleaseOfDueNow</code> (its orders and baskets by due group and state, the only change against Friday
/// the 94 orders from ready to released, the short parts, every part's blocker causes, PART001's 249 blockers keeping
/// their needed and shortfall), with 23 lots reserved per part as AC-23; the answers of the routes the page reads:
/// <code>GET /board</code>; <code>GET /shortages</code>, where episode <code>se-1-PART001-1</code> keeps Friday's
/// figures and the evidence revision it opened with; <code>GET /orders/{orderId}/evidence</code> for Lakeview
/// Supermarket's order, short of PART001 with no free stock while the usable units of its lots are reserved for
/// released orders, and for a released order, whose ingredients are available at its turn as the units it holds, with
/// the two figures about earlier orders null; and <code>GET /lots/next</code> for 4 of PART001 as the reference's
/// example after the release.
Method TestAfterDueNow()
{
	Set x = ..Extras()
	If '$$$AssertTrue($IsObject(x), "the reference's figures are readable at "_..#EXTRAS) Quit
	Set after = x.afterReleaseOfDueNow, demo = x.demonstrationOrder
	If '..OnF2(.releaseId) Quit
	Set planBefore = ..Value("SELECT planIdBefore FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ..#WS, releaseId)
	Set planId = ..Ws("currentPlanId")
	Do ..AssertAfterDueNow(planBefore, planId, x, "F2's plan")
	Do ..AssertTakes(releaseId, x.dueNowReleaseTakes, "F2's reservations")
	Do ..AssertBoard(after.statesByDueGroup, "GET /board on F2")

	// GET /shortages: the candy canes' episode keeps its figures and its evidence revision.
	Set friday = ""
	Set iter = x.shortageFriday.%GetIterator()
	While iter.%GetNext(, .entry) { If entry.part = "PART001" Set friday = entry }
	Set status = ..Http("GET", "/shortages", "", "", , .answer)
	If $$$AssertEquals(status, 200, "GET /shortages answers 200: "_..Text(answer)) {
		Set episode = ""
		Set iter = answer.items.%GetIterator()
		While iter.%GetNext(, .item) { If item.partId = "PART001" Set episode = item }
		If $$$AssertTrue($IsObject(episode), "GET /shortages lists PART001's episode") {
			Do $$$AssertEquals(episode.episodeId, "se-"_..Ws("generation")_"-PART001-1", "the episode is se-1-PART001-1")
			Set opened = ..Value("SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'shortage_opened' AND objectId = ?", ..#WS, episode.episodeId)
			Set opened = ..Json(opened)
			Do $$$AssertEquals(episode.evidenceRevision, $Select($IsObject(opened): opened.evidenceRevision, 1: "none"), "the episode keeps the evidence revision it opened with")
			Do $$$AssertEquals(..Audits("decision_superseded", episode.episodeId), 0, "no decision of the episode was superseded")
			Set counts = episode.figures.blockedOrders
			Do $$$AssertEquals(counts.total, friday.ordersBlocked, "the episode's blocked orders are Friday's")
			For group = "overdue", "today", "next_7_days", "later" {
				Do $$$AssertEquals(counts.%Get(group), friday.ordersByDueGroup.%Get($Case(group, "next_7_days": "next7Days", : group)), "the episode's blocked orders "_group_" are Friday's")
			}
			Do $$$AssertEquals(episode.figures.unitsShort, friday.unitsShort, "the episode's units short are Friday's")
		}
	}

	// GET /orders/{orderId}/evidence for Lakeview Supermarket's order.
	Set status = ..Http("GET", "/orders/"_demo.orderId_"/evidence", "", "", , .answer)
	If $$$AssertEquals(status, 200, "GET /orders/"_demo.orderId_"/evidence answers 200: "_..Text(answer)) {
		Set want = demo.afterReleaseOfDueNow
		Do $$$AssertEquals(answer.order.state, want.state, demo.customerName_"'s order is "_want.state)
		Do $$$AssertEquals(answer.blockers.%Size(), want.blockers.%Size(), demo.customerName_": its blockers")
		Set iter = want.blockers.%GetIterator()
		While iter.%GetNext(.k, .blocker) {
			Set got = answer.blockers.%Get(k)
			If '$$$AssertTrue($IsObject(got), demo.customerName_": blocker "_blocker.part) Continue
			Do $$$AssertEquals(got.partId_" "_got.cause_" "_got.needed_" "_got.availableAtTurn_" "_got.shortfall, blocker.part_" "_blocker.cause_" "_blocker.needed_" "_blocker.availableAtTurn_" "_blocker.shortfall, demo.customerName_": the blocker's part, cause, needed, available at its turn and shortfall")
			Set part = ..Part(answer.parts, blocker.part)
			Do $$$AssertEquals(..ReservedUsable(part), after.reservedUnitsByPart.%Get(blocker.part), demo.customerName_": the usable units of "_blocker.part_" reserved for released orders")
		}
	}

	// A released order: each ingredient available at its turn as the units it holds, the figures about earlier orders null.
	Set orderId = ""
	Set iter = after.againstFriday.orders.%GetIterator()
	While iter.%GetNext(, .order) { If (orderId = "") && (order.to = "released") Set orderId = order.orderId }
	Set status = ..Http("GET", "/orders/"_orderId_"/evidence", "", "", , .answer)
	If $$$AssertEquals(status, 200, "GET /orders/"_orderId_"/evidence answers 200: "_..Text(answer)) {
		Do $$$AssertEquals(answer.order.state, "released", "order "_orderId_" is released")
		Set iter = answer.parts.%GetIterator(), wrong = ""
		While iter.%GetNext(, .part) {
			Set holds = +..Value("SELECT SUM(quantity) FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ? AND orderId = ? AND partId = ? AND state = 'active'", ..#WS, releaseId, orderId, part.partId)
			If (part.availableAtTurn '= holds) || (part.%GetTypeOf("eligibleFreeAtStart") '= "null") || (part.%GetTypeOf("takenByEarlierOrders") '= "null") Set wrong = wrong_" "_part.partId
		}
		Do $$$AssertTrue(answer.parts.%Size() > 0, "the released order has ingredients")
		Do $$$AssertEquals(wrong, "", "each ingredient of the released order is available at its turn as the units it holds, with eligibleFreeAtStart and takenByEarlierOrders null")
	}

	// GET /lots/next for 4 of PART001, as the reference's example after the release.
	Set want = ""
	Set iter = x.lotExamples.%GetIterator()
	While iter.%GetNext(, .entry) {
		If (entry.label = "afterReleaseOfDueNow") && (entry.example.partId = "PART001") && (entry.example.quantity = 4) Set want = entry.example
	}
	If '$$$AssertTrue($IsObject(want), "the reference has the example after the release for 4 of PART001") Quit
	Set status = ..Http("GET", "/lots/next?part=PART001&quantity=4", "", "", , .answer)
	If $$$AssertEquals(status, 200, "GET /lots/next for 4 of PART001 answers 200: "_..Text(answer)) {
		For key = "partId", "quantity", "result", "freeEligibleUnits", "shortfall" {
			Do $$$AssertEquals(answer.%Get(key), want.%Get(key), "GET /lots/next: "_key)
		}
		For key = "candidates", "skipped" {
			Set got = "", wanted = ""
			Set lots = answer.%Get(key).%GetIterator()
			While lots.%GetNext(, .lot) { Set got = got_$ListBuild(lot.lotId_" "_lot.status_" "_lot.quantity_" "_lot.freeQuantity) }
			Set lots = want.%Get(key).%GetIterator()
			While lots.%GetNext(, .lot) { Set wanted = wanted_$ListBuild(lot.lotId_" "_lot.status_" "_lot.quantity_" "_lot.freeQuantity) }
			Do $$$AssertEquals($ListToString(got, "; "), $ListToString(wanted, "; "), "GET /lots/next: "_key)
		}
	}
}

/// Sends one request to our routes through the gateway and returns its HTTP status ("" when it could not be sent).
/// <var>body</var> is a dynamic object or JSON text; <var>key</var> the Idempotency-Key, if any. Every request carries
/// <code>X-Contrast-Request: 1</code> unless <var>extra</var> gives that header as "". <var>extra</var> holds more
/// headers by name; <var>headers</var> returns the answer's by name in capitals, <var>answer</var> its JSON (or ""),
/// <var>text</var> its body as text.
ClassMethod Http(method As %String, path As %String, body = "", key As %String = "", ByRef extra, Output answer As %DynamicObject, Output headers, Output text As %String) As %Integer
{
	Kill headers
	Set answer = "", text = ""
	Set base = ##class(Contrast.Test.Health).Base()
	Set request = ##class(%Net.HttpRequest).%New()
	Set hostport = $Piece(base, "/", 3)
	Set request.Server = $Piece(hostport, ":", 1)
	If $Piece(hostport, ":", 2) '= "" Set request.Port = $Piece(hostport, ":", 2)
	Set request.Timeout = 60
	If '$Data(extra("X-Contrast-Request")) Do request.SetHeader("X-Contrast-Request", "1")
	If '$Data(extra("X-Correlation-Id")) && ($Get(^||Contrast.TestOwn("cid")) '= "") Do request.SetHeader("X-Correlation-Id", ^||Contrast.TestOwn("cid")_$Increment(^||Contrast.TestOwn("n")))
	Set name = ""
	For { Set name = $Order(extra(name), 1, value) Quit:name=""  If value '= "" Do request.SetHeader(name, value) }
	If key '= "" Do request.SetHeader("Idempotency-Key", key)
	If $IsObject(body) Set body = body.%ToJSON()
	If body '= "" {
		Set request.ContentType = "application/json"
		Do request.EntityBody.Write($ZConvert(body, "O", "UTF8"))
	}
	Set sc = request.Send(method, "/"_$Piece(base, "/", 4, *)_path)
	If $$$ISERR(sc) Set text = $System.Status.GetErrorText(sc) Quit ""
	Set response = request.HttpResponse
	Set name = ""
	For { Set name = response.GetNextHeader(name) Quit:name=""  Set headers($ZConvert(name, "U")) = response.GetHeader(name) }
	If $IsObject(response.Data) {
		While 'response.Data.AtEnd { Set text = text_response.Data.Read(32000) }
	} Else {
		Set text = response.Data
	}
	Set text = $ZConvert(text, "I", "UTF8"), answer = ..Json(text)
	Quit response.StatusCode
}

/// A new request key: a version-4 UUID in lower case.
ClassMethod NewKey() As %String
{
	Set hex = ""
	Set bytes = $System.Encryption.GenCryptRand(16)
	For i = 1:1:16 { Set hex = hex_$ZConvert($Translate($Justify($ZHex($Ascii(bytes, i)), 2), " ", "0"), "L") }
	Quit $Extract(hex, 1, 8)_"-"_$Extract(hex, 9, 12)_"-4"_$Extract(hex, 14, 16)_"-"_$Extract("89ab", ($Ascii(bytes, 9) # 4) + 1)_$Extract(hex, 18, 20)_"-"_$Extract(hex, 21, 32)
}

/// The reference's figures, from the copy the harness puts in the container; "" when it is missing or not JSON.
ClassMethod Extras() As %DynamicObject
{
	If '##class(%File).Exists(..#EXTRAS) Quit ""
	Set file = ##class(%Stream.FileCharacter).%New()
	Set file.TranslateTable = "UTF8"
	If $$$ISERR(file.LinkToFile(..#EXTRAS)) Quit ""
	Try {
		Set x = ##class(%DynamicAbstractObject).%FromJSON(file)
	} Catch {
		Set x = ""
	}
	Quit x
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

/// An answer as text for a message, cut short.
ClassMethod Text(answer) As %String
{
	Quit $Extract($Select($IsObject(answer): answer.%ToJSON(), 1: answer), 1, 400)
}

/// The error code of an answer, or "".
ClassMethod Code(answer) As %String
{
	Quit $Select($IsObject(answer) && (answer.%GetTypeOf("code") = "string"): answer.code, 1: "")
}

/// 1 when test mode is on, as the own tests need; otherwise a failure says so.
Method InTestMode() As %Boolean
{
	Quit $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "this test runs with CONTRAST_TEST_MODE 1")
}

/// A column of the base workspace's row.
ClassMethod Ws(column As %String) As %String
{
	Quit ..Value("SELECT "_column_" FROM Contrast_Data.Workspace WHERE id = ?", ..#WS)
}

/// The first column of the first row of a query, or "".
ClassMethod Value(sql As %String, args...) As %String
{
	Set rs = ..Rows(sql, args...)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The rows of a query; an SQL error throws.
ClassMethod Rows(sql As %String, args...) As %SQL.StatementResult
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit rs
}

/// Runs an SQL change; an SQL error throws.
ClassMethod Exec(sql As %String, args...)
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
}

/// The number of audit rows of the base workspace of one type, and of one object when <var>objectId</var> is given.
ClassMethod Audits(type As %String, objectId As %String = "") As %Integer
{
	If objectId = "" Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ?", ..#WS, type)
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ? AND objectId = ?", ..#WS, type, objectId)
}

/// The ids of the first <var>n</var> ready orders of the plan in force, in queue order.
ClassMethod ReadyOrders(n As %Integer) As %DynamicArray
{
	Set ids = []
	Set rs = ..Rows("SELECT TOP "_(+n)_" orderId FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state = 'ready' ORDER BY position", ..#WS, ..Ws("currentPlanId"))
	While rs.%Next() { Do ids.%Push(rs.orderId) }
	Quit ids
}

/// The lines of a plan: <var>lines(orderId)</var> is <code>$ListBuild(position, state, dueGroup, remainingBaskets,
/// picks, blockers)</code>, and <var>lines("position", position)</var> the order id. Returns the number of lines.
ClassMethod Lines(planId As %String, Output lines) As %Integer
{
	Kill lines
	Set n = 0
	Set rs = ..Rows("SELECT orderId, position, state, dueGroup, remainingBaskets, picks, blockers FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ?", ..#WS, planId)
	While rs.%Next() {
		Set n = n + 1, lines(rs.orderId) = $ListBuild(rs.position, rs.state, rs.dueGroup, rs.remainingBaskets, rs.picks, rs.blockers)
		Set lines("position", rs.position) = rs.orderId
	}
	Quit n
}

/// The plan's orders and baskets by due group and state against the reference's <code>statesByDueGroup</code> form
/// (its due group <code>next7Days</code> is our <code>next_7_days</code>; <code>all</code> is every line).
Method AssertStates(planId As %String, expected As %DynamicObject, what As %String)
{
	Do ..Lines(planId, .lines)
	Set id = ""
	For {
		Set id = $Order(lines(id), 1, line)
		Quit:id=""
		Continue:id="position"
		Set state = $List(line, 2)
		For group = $List(line, 3), "all" {
			Set got(group, state, "orders") = $Get(got(group, state, "orders")) + 1
			Set got(group, state, "baskets") = $Get(got(group, state, "baskets")) + $List(line, 4)
		}
	}
	Set iter = expected.%GetIterator()
	While iter.%GetNext(.group, .states) {
		Set ours = $Case(group, "next7Days": "next_7_days", : group)
		Set it2 = states.%GetIterator()
		While it2.%GetNext(.state, .figures) {
			Do $$$AssertEquals(+$Get(got(ours, state, "orders")), figures.orders, what_": "_group_" "_state_" orders")
			Do $$$AssertEquals(+$Get(got(ours, state, "baskets")), figures.baskets, what_": "_group_" "_state_" baskets")
		}
	}
}

/// The plan's short parts against the reference's <code>shortParts</code> form: the parts some order is blocked on
/// for a shortage cause; for each, the orders blocked on it, their causes and the units short.
Method AssertShort(planId As %String, expected As %DynamicArray, what As %String)
{
	Do ..Lines(planId, .lines)
	Set id = ""
	For {
		Set id = $Order(lines(id), 1, line)
		Quit:id=""
		Continue:id="position"
		Set blockers = ..Json($List(line, 6))
		Continue:'$IsObject(blockers)
		Set iter = blockers.%GetIterator()
		While iter.%GetNext(, .blocker) {
			Set part = blocker.partId
			Set got(part, "orders") = $Get(got(part, "orders")) + 1
			Set got(part, "units") = $Get(got(part, "units")) + blocker.shortfall
			Set got(part, "cause", blocker.cause) = $Get(got(part, "cause", blocker.cause)) + 1
			Set got(part, "ids", id) = ""
			If (blocker.cause = "taken_by_earlier_orders") || (blocker.cause = "no_free_stock") Set short(part) = ""
		}
	}
	Set iter = expected.%GetIterator(), parts = ""
	While iter.%GetNext(, .entry) {
		Set part = entry.part, parts = parts_$ListBuild(part)
		Do $$$AssertEquals(+$Get(got(part, "orders")), entry.ordersBlocked, what_": orders blocked on "_part)
		Do $$$AssertEquals(+$Get(got(part, "units")), entry.unitsShort, what_": units short of "_part)
		Set it2 = entry.causes.%GetIterator()
		While it2.%GetNext(.cause, .count) {
			Do $$$AssertEquals(+$Get(got(part, "cause", cause)), count, what_": "_part_" blocked by "_cause)
		}
		Set total = 0, cause = ""
		For { Set cause = $Order(got(part, "cause", cause), 1, count) Quit:cause=""  If entry.causes.%IsDefined(cause) Set total = total + count }
		Do $$$AssertEquals(total, +$Get(got(part, "orders")), what_": every blocker on "_part_" has a cause the reference counts")
		If entry.%GetTypeOf("orderIds") = "array" {
			Kill theirs
			Set it2 = entry.orderIds.%GetIterator()
			While it2.%GetNext(, .orderId) { Set theirs(orderId) = "" }
			Set missing = 0, extra = 0, orderId = "", example = ""
			For { Set orderId = $Order(theirs(orderId)) Quit:orderId=""  If '$Data(got(part, "ids", orderId)) Set missing = missing + 1, example = orderId }
			For { Set orderId = $Order(got(part, "ids", orderId)) Quit:orderId=""  If '$Data(theirs(orderId)) Set extra = extra + 1, example = orderId }
			Do $$$AssertEquals(missing_"/"_extra, "0/0", what_": the orders blocked on "_part_" are the reference's by id (missing/extra; e.g. "_example_")")
		}
	}
	Set part = "", ours = ""
	For { Set part = $Order(short(part)) Quit:part=""  Set ours = ours_$ListBuild(part) }
	Do $$$AssertEquals($ListToString(ours), $ListToString(parts), what_": the short parts")
}

/// The orders whose state moved between two plans against the reference's <code>againstFriday</code> form.
Method AssertChanges(planBefore As %String, planAfter As %String, expected As %DynamicObject)
{
	Do ..Lines(planBefore, .a)
	Do ..Lines(planAfter, .b)
	Set id = "", changed = 0
	For {
		Set id = $Order(a(id), 1, line)
		Quit:id=""
		Continue:id="position"
		Set after = $Get(b(id))
		Set to = $Select(after = "": "gone", 1: $List(after, 2))
		If $List(line, 2) '= to Set changed = changed + 1, moved(id) = $List(line, 2)_"->"_to, transitions($List(line, 2)_"->"_to) = $Get(transitions($List(line, 2)_"->"_to)) + 1
	}
	Do $$$AssertEquals(changed, expected.ordersChanged, "the orders whose state changed against Friday")
	Set iter = expected.orders.%GetIterator()
	While iter.%GetNext(, .order) {
		Do $$$AssertEquals($Get(moved(order.orderId)), order.from_"->"_order.to, "order "_order.orderId_" moved "_order.from_" to "_order.to)
	}
	Set iter = expected.transitions.%GetIterator()
	While iter.%GetNext(.transition, .count) {
		Do $$$AssertEquals(+$Get(transitions(transition)), count, "transitions "_transition)
	}
}

/// The totals of an answer or a manifest against the figures expected.
Method AssertTotals(totals As %DynamicObject, orders As %Integer, baskets As %Integer, units As %Integer, lots As %Integer, what As %String)
{
	If '$$$AssertTrue($IsObject(totals), what_" gives totals") Quit
	Do $$$AssertEquals(totals.orders, orders, what_": orders")
	Do $$$AssertEquals(totals.baskets, baskets, what_": baskets")
	Do $$$AssertEquals(totals.units, units, what_": units")
	Do $$$AssertEquals(totals.lots, lots, what_": lots")
}

/// An error answer of a route: its status, its code and, when given, its <code>field</code> and <code>reason</code>.
Method AssertAnswer(status As %Integer, answer, httpStatus As %Integer, code As %String, field As %String, reason As %String, what As %String)
{
	Do $$$AssertEquals(status, httpStatus, what_": HTTP "_httpStatus_" ("_..Text(answer)_")")
	Do $$$AssertEquals(..Code(answer), code, what_": "_code)
	If field '= "" {
		Set details = $Select($IsObject(answer) && (answer.%GetTypeOf("details") = "object"): answer.details, 1: {})
		Do $$$AssertEquals(details.field, field, what_": field "_field)
		Do $$$AssertEquals(details.reason, reason, what_": reason "_reason)
	}
}

/// A hook's refusal: its code and, when given, the field and reason of a <code>bad_request</code>.
Method AssertRefused(sc As %Status, code As %String, field As %String, reason As %String, what As %String)
{
	Set got = ##class(Contrast.Engine).ErrorCode(sc, .details)
	Do $$$AssertEquals(got, code, what_": "_code_" ("_$Select($$$ISERR(sc): $System.Status.GetErrorText(sc), 1: "OK")_")")
	If field '= "" {
		Do $$$AssertEquals($Select($IsObject($Get(details)): details.field, 1: ""), field, what_": field "_field)
		If reason '= "" Do $$$AssertEquals($Select($IsObject($Get(details)): details.reason, 1: ""), reason, what_": reason "_reason)
	}
}

/// A hook's <code>data_error</code> whose one item has <var>code</var> and <var>field</var>.
Method AssertDataError(sc As %Status, code As %String, field As %String, what As %String)
{
	Do ..AssertDataErrors(sc, $ListBuild($ListBuild(code, field)), what)
}

/// A hook's <code>data_error</code> whose items are, in order, those of <var>expected</var>, a list of
/// <code>$ListBuild(code, field)</code>; each item names the table <code>receiptLines</code>.
Method AssertDataErrors(sc As %Status, expected As %List, what As %String)
{
	Set got = ##class(Contrast.Engine).ErrorCode(sc, .details)
	Do $$$AssertEquals(got, "data_error", what_": data_error ("_$Select($$$ISERR(sc): $System.Status.GetErrorText(sc), 1: "OK")_")")
	Set errors = $Select($IsObject($Get(details)) && (details.%GetTypeOf("errors") = "array"): details.errors, 1: [])
	Do $$$AssertEquals(errors.%Size(), $ListLength(expected), what_": "_$ListLength(expected)_" item(s)")
	For i = 1:1:$ListLength(expected) {
		Set code = $List($List(expected, i), 1), field = $List($List(expected, i), 2), item = errors.%Get(i - 1)
		If '$$$AssertTrue($IsObject(item), what_": item "_i_" is there") Continue
		Do $$$AssertEquals(item.code, code, what_": item "_i_" "_code)
		Do $$$AssertEquals(item.field, field, what_": item "_i_" field "_field)
		Do $$$AssertEquals(item.table, "receiptLines", what_": item "_i_" table receiptLines")
	}
}

/// A hook refused because test mode is off: <code>not_found</code>, as for a thing that is not there, with no details
/// and the gate's own message, so a real "no such thing" is not taken for the gate.
Method AssertRefusedOff(sc As %Status, hook As %String)
{
	Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
	Do $$$AssertEquals(code, "not_found", hook_" with test mode 0 is not_found ("_$Select($$$ISERR(sc): $System.Status.GetErrorText(sc), 1: "OK")_")")
	Do $$$AssertEquals(message, "test hooks are off (CONTRAST_TEST_MODE is not 1)", hook_" with test mode 0: the gate's message")
	Do $$$AssertTrue('$IsObject(details) || (details.%Size() = 0), hook_" with test mode 0: no details ("_..Text(details)_")")
}

/// Calls a hook by name, so that a class not loaded reads as a failed status rather than stopping the test.
ClassMethod Hook(class As %String, method As %String, args...) As %Status
{
	Try {
		Set sc = $ClassMethod(class, method, args...)
	} Catch ex {
		Set sc = $$$ERROR($$$GeneralError, class_":"_method_" could not be called: "_ex.DisplayString())
	}
	Quit sc
}

/// What a refused or failed change must leave as it was: the base workspace's changeable columns, and for each table of
/// <parameter>TABLES</parameter> the count of the workspace's rows and their highest row id; for the tables in
/// <parameter>STATES</parameter>, a digest of every row's state as well, so an update of a state is seen. The states
/// the hand-off worker moves by itself (hand-offs, operations, packing tasks) are counted, not compared. With
/// <var>own</var>, the audit events are only those of the requests whose correlation id starts with it
/// (<method>Own</method>), counted: the instance's own work writes others meanwhile. So that a row written under some
/// other id is still seen, the events of <parameter>REQUESTONLY</parameter>, which only a request writes, are counted
/// as well whatever their id, less the test's own.
ClassMethod Snapshot(own As %String = "") As %List
{
	Set out = ""
	For column = "generation", "revision", "planRevision", "currentPlanId", "state", "planningDate", "shelfLifeDays", "priorityRule", "overdueBasis", "timeZone", "aiPreference", "rulesHash", "releasesTotal", "decisionsTotal", "resetsTotal" {
		Set out = out_$ListBuild($ListBuild(column, ..Ws(column)))
	}
	For i = 1:1:$Length(..#TABLES, ",") {
		Set table = $Piece(..#TABLES, ",", i)
		If (table = "AuditEvent") && (own '= "") {
			Set out = out_$ListBuild($ListBuild(table_" rows of "_own, ..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND correlationId %STARTSWITH ?", ..#WS, own)))
			Set out = out_$ListBuild($ListBuild(table_" rows of "_..#REQUESTONLY_" under any other id", ..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type %INLIST ? AND (correlationId IS NULL OR NOT (correlationId %STARTSWITH ?))", ..#WS, $ListFromString(..#REQUESTONLY), own)))
			Continue
		}
		Set out = out_$ListBuild($ListBuild(table_" rows", ..Value("SELECT COUNT(*) FROM Contrast_Data."_table_" WHERE workspaceId = ?", ..#WS)))
		Set out = out_$ListBuild($ListBuild(table_" highest id", ..Value("SELECT MAX(ID) FROM Contrast_Data."_table_" WHERE workspaceId = ?", ..#WS)))
	}
	For i = 1:1:$Length(..#STATES, ",") {
		Set table = $Piece(..#STATES, ",", i), text = ""
		Set rs = ..Rows("SELECT ID, state FROM Contrast_Data."_table_" WHERE workspaceId = ? ORDER BY ID", ..#WS)
		While rs.%Next() { Set text = text_rs.%GetData(1)_":"_rs.%GetData(2)_"," }
		Set out = out_$ListBuild($ListBuild(table_" states", $System.Encryption.Base64Encode($System.Encryption.SHAHash(256, text))))
	}
	Quit out
}

/// Asserts that nothing of <method>Snapshot</method> moved since <var>before</var>; with <var>own</var>, the audit
/// events counted are only those of the test's own requests, as <method>Own</method> names them.
Method AssertUnchanged(before As %List, what As %String, own As %String = "")
{
	Set now = ..Snapshot(own)
	For i = 1:1:$ListLength(before) {
		Set entry = $List(before, i)
		Do $$$AssertEquals($List($List(now, i), 2), $List(entry, 2), what_" left "_$List(entry, 1)_" as it was")
	}
}

/// The preview row's id for a preview token (the token is the row's id, or names it).
ClassMethod PreviewId(token As %String) As %String
{
	If ..Value("SELECT COUNT(*) FROM Contrast_Data.Preview WHERE workspaceId = ? AND id = ?", ..#WS, token) Quit token
	Quit ..Value("SELECT TOP 1 id FROM Contrast_Data.Preview WHERE workspaceId = ? ORDER BY createdAt DESC, ID DESC", ..#WS)
}

/// The packing task's manifest as a dynamic object, or "".
ClassMethod Manifest(taskId As %String) As %DynamicObject
{
	Set row = ##class(Contrast.Data.PackingTask).KeyIdxOpen(..#WS, taskId)
	If '$IsObject(row) Quit ""
	Do row.manifest.Rewind()
	Set text = ""
	While 'row.manifest.AtEnd { Set text = text_row.manifest.Read(32000) }
	Quit ..Json(text)
}

/// Any release of the base workspace; one is made from the first ready order when there is none.
ClassMethod AnyRelease() As %String
{
	Set id = ..Value("SELECT TOP 1 id FROM Contrast_Data.Release WHERE workspaceId = ? AND generation = ?", ..#WS, ..Ws("generation"))
	If id '= "" Quit id
	If ..Http("POST", "/releases/preview", {"orderIds": (..ReadyOrders(1))}, "", , .answer) '= 200 Quit ""
	If ..Http("POST", "/releases", {"previewToken": (answer.previewToken)}, ..NewKey(), , .answer) '= 201 Quit ""
	Quit answer.release.releaseId
}

/// A supply shipment of the product with <var>status</var> that has no receipt in the base workspace's generation.
ClassMethod Shipment(status As %String) As %String
{
	Quit ..Value("SELECT TOP 1 s.uid FROM SC_Data.SupplyShipment s WHERE s.status = ? AND EXISTS (SELECT 1 FROM SC_Data.SupplyShipmentLine l WHERE l.supplyShipmentId = s.uid) AND s.uid NOT IN (SELECT r.shipmentId FROM Contrast_Data.Receipt r WHERE r.workspaceId = ? AND r.generation = ?) ORDER BY s.uid", status, ..#WS, ..Ws("generation"))
}

/// A shipment's lines as the receipt hook takes them: each part once, with the quantity shipped on all its lines,
/// expiring 90 days after the planning date.
ClassMethod ShipmentLines(shipmentId As %String) As %DynamicArray
{
	Set lines = [], expiry = $ZDate(..Ws("planningDate") + 90, 3)
	Set rs = ..Rows("SELECT productId, SUM(quantityShipped) AS shipped FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ? GROUP BY productId ORDER BY productId", shipmentId)
	While rs.%Next() {
		Set line = {"partId": (rs.productId), "expiryDate": (expiry)}
		Do line.%Set("quantity", +rs.shipped, "number")
		Do lines.%Push(line)
	}
	Quit lines
}

/// Every approval queues hand-offs (the packing task's, and the reservation mirror's in the base workspace), and a
/// running worker delivers them, writing audits and moving rows, while a test compares the workspace's rows before and
/// after a refused change. So the worker's item is held for the whole class; the tests that run a pass themselves call
/// <method>TestRun</method>.
Method OnBeforeAllTests() As %Status
{
	Set ..WorkerHeld = ..HoldWorker()
	Quit $$$OK
}

Method OnAfterAllTests() As %Status
{
	Do ..ReleaseWorker(..WorkerHeld)
	Set ..WorkerHeld = 0
	Quit $$$OK
}

/// Before each test, waits up to 30 seconds for the checks our routes ask for, without an assertion of its own: the
/// readiness answer is kept for a few seconds, and one read while a first start or an event was still writing can
/// fail the plan check for those seconds. A test whose routes then still meet <code>not_ready</code> fails there.
Method OnBeforeOneTest(testname As %String) As %Status
{
	Do ..Own("")
	Do ..Ready("data,python,plan", 30, .failing)
	Quit $$$OK
}

/// <method>Ready</method> as an assertion: a failure names the checks that still do not pass.
Method AwaitReady(checks As %String, seconds As %Integer) As %Boolean
{
	Do ..Ready(checks, seconds, .failing)
	Quit $$$AssertEquals(failing, "", "the checks "_checks_" pass within "_seconds_" seconds (still failing: "_failing_")")
}

/// Waits up to <var>seconds</var> until every check in <var>checks</var> passes in the readiness answer, as a route's
/// guard reads it. Returns 1 when they pass; <var>failing</var> holds the checks that still do not.
ClassMethod Ready(checks As %String, seconds As %Integer, Output failing As %String) As %Boolean
{
	Set failing = checks
	For try = 0:1:seconds {
		Set failing = "", answer = ""
		Try {
			Set answer = ##class(Contrast.Health).Answer()
		} Catch {
			Set answer = ""
		}
		Kill state
		If $IsObject(answer) && (answer.%GetTypeOf("checks") = "array") {
			Set iter = answer.checks.%GetIterator()
			While iter.%GetNext(, .entry) { If $IsObject(entry) Set state(entry.id) = entry.state }
		}
		For i = 1:1:$Length(checks, ",") {
			Set id = $Piece(checks, ",", i)
			If $Get(state(id)) '= "pass" Set failing = failing_$Select(failing = "": "", 1: ",")_id
		}
		Quit:(failing = "")||(try = seconds)
		Hang 1
	}
	Quit (failing = "")
}

/// The time stamp <var>seconds</var> from now, in UTC, in the form of a hand-off row's <code>nextAttemptAt</code>.
ClassMethod Later(seconds As %Integer) As %TimeStamp
{
	Set ts = $ZTimeStamp, total = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1) + seconds
	Quit $ZDateTime((total \ 86400)_","_(total # 86400), 3, 1, 0)
}

/// Writes one queued hand-off row of the worker's test workspace through Enqueue, in a transaction of its own.
ClassMethod Queue(ws As %String, kind As %String, objectId As %String) As %String
{
	Set type = $Case($Piece(kind, "_", 1, 2), "packing_task": "packing_task", "reservation_mirror": "product_lot", "decision_flag": "product_part", "humidity_flag": "product_location", : "decision_issue")
	TStart
	Set id = ##class(Contrast.Handoff).Enqueue(ws, 1, kind, type, objectId, {}, ..#CID)
	TCommit
	Quit id
}

/// A hand-off's state, read by SQL.
ClassMethod HandoffState(ws As %String, id As %String) As %String
{
	Quit ..Value("SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, id)
}

/// Removes the worker test's rows and workspace.
ClassMethod CleanWorker(ws As %String)
{
	For table = "Handoff", "AuditEvent" { Do ##class(Contrast.Test.API).Delete(table, ws) }
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
	Kill ^Contrast.Seq(ws)
}

/// Gives every request <method>Http</method> sends from now on, in this process, a correlation id of its own that
/// starts with <var>prefix</var>, so the audit events those requests write can be told from the ones the instance's
/// own work writes meanwhile (the analysis of a new plan's decision issues, the hand-offs it sends); "" stops it.
/// Returns the prefix.
ClassMethod Own(prefix As %String) As %String
{
	Kill ^||Contrast.TestOwn
	If prefix '= "" Set ^||Contrast.TestOwn("cid") = prefix
	Quit prefix
}

/// The most <method>HoldWorker</method> lets a pass of the worker already under way run to its end, in seconds. The
/// hold returns as soon as the production has stopped the item's job; this is only its bound.
Parameter HOLDSECONDS = 120;

/// Holds the hand-off worker: disables its production item when the production has it enabled, and returns 1 then,
/// so that <method>ReleaseWorker</method> enables it again. It returns once the running production has stopped the
/// item's job, which happens when the pass the job is in has ended (at most <parameter>HOLDSECONDS</parameter>): a
/// hold that returned while a pass still ran would let that pass deliver hand-offs, and write their audit rows, inside
/// the test that asked for it. The item is disabled in the production's settings first and the running production
/// brought to them after, so an item whose job is slow to stop is still held as far as the settings go and enabled
/// again by the release, never left disabled in the settings with its job running and nobody to enable it. The
/// running production is brought to the settings even when the item was already disabled there. When the job has not
/// stopped by then, the hold says so in the test's output, since a pass still running can write rows in the test.
ClassMethod HoldWorker() As %Boolean
{
	Set held = 0
	Try {
		Set enabled = ..Value("SELECT Enabled FROM Ens_Config.Item WHERE Name = 'Contrast.BS.HandoffWorker' AND Production = 'SC.Core.BP.SCDefaultProduction'")
		If enabled Set held = $$$ISOK(##class(Ens.Director).EnableConfigItem("Contrast.BS.HandoffWorker", 0, 0))
		Set sc = ##class(Ens.Director).UpdateProduction(..#HOLDSECONDS)
		If $$$ISERR(sc) Write "the hand-off worker's job did not stop within ",..#HOLDSECONDS," s: ",$System.Status.GetErrorText(sc),!
	} Catch {
	}
	Quit held
}

/// Enables the worker's item again when <method>HoldWorker</method> disabled it.
ClassMethod ReleaseWorker(held As %Boolean)
{
	If held Do ##class(Ens.Director).EnableConfigItem("Contrast.BS.HandoffWorker", 1, 1)
}

/// 1 when the base workspace holds no release yet, as a test that starts on a fresh F1 of its own needs; otherwise a
/// failure says so.
Method FirstRelease() As %Boolean
{
	Quit $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS), 0, "no release yet: this test starts on a fresh F1 of its own")
}

/// 1 on F2: the base workspace holds one release, released, whose packing task is not cancelled; <var>releaseId</var>
/// is its id. Otherwise a failure says so.
Method OnF2(Output releaseId As %String) As %Boolean
{
	Set releaseId = ..Value("SELECT TOP 1 id FROM Contrast_Data.Release WHERE workspaceId = ? AND state = 'released'", ..#WS)
	If '$$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS)_" "_..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ? AND state = 'released'", ..#WS), "1 1", "F2: one release of the orders due now, released") Quit 0
	Quit $$$AssertEquals(releaseId, "rel-"_..Ws("generation")_"-1", "F2: the release is the generation's first")
}

/// The state of packing task <var>taskId</var> of the base workspace.
ClassMethod TaskState(taskId As %String) As %String
{
	Quit ..Value("SELECT state FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND id = ?", ..#WS, taskId)
}

/// The state of packing task <var>taskId</var> once it is <var>state</var>, or as it stands after <var>seconds</var>:
/// the packing process records what the product's task did by a callback of its own, after the pass that sent it.
ClassMethod AwaitTask(taskId As %String, state As %String, seconds As %Integer) As %String
{
	For i = 1:1:seconds { Quit:..TaskState(taskId)=state  Hang 1 }
	Quit ..TaskState(taskId)
}

/// Runs passes of the worker's test hook, each after hand-off <var>handoffId</var> of the base workspace is made due
/// now while it is queued, until it is no longer queued, at most <var>max</var> passes. Returns its state.
Method Deliver(handoffId As %String, max As %Integer) As %String
{
	For pass = 1:1:max {
		Quit:..HandoffState(..#WS, handoffId)'="queued"
		Do ..Exec("UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE workspaceId = ? AND id = ? AND state = 'queued'", ..Later(-1), ..#WS, handoffId)
		If '$$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).TestRun(), "pass "_pass_" for "_handoffId) Quit
		Hang 1
	}
	Quit ..HandoffState(..#WS, handoffId)
}

/// The number of tasks of the product's workflow, in any state, held by role <parameter>ROLE</parameter>, whose subject
/// holds <var>holds</var> not followed by a digit (so <code>base/pk-1-1</code> is not found in <code>base/pk-1-10</code>).
ClassMethod PackingTasks(holds As %String) As %Integer
{
	Set n = 0
	Set rs = ..Rows("SELECT ID, %Subject AS Subject FROM EnsLib_Workflow.TaskResponse WHERE %Subject [ ?", holds)
	While rs.%Next() {
		If $Extract($Piece(rs.Subject, holds, 2), 1) ? 1N Continue
		Do ##class(Contrast.Product.Workflow).TaskState(rs.ID, .role)
		If role = ..#ROLE Set n = n + 1
	}
	Quit n
}

/// The release <var>releaseId</var> against the reference's release of the orders due now: its row's counts, its
/// active reservations per part and per lot, its orders by id, and the orders the preview left out in no release.
Method AssertDueNowRelease(releaseId As %String, x As %DynamicObject)
{
	Set after = x.afterReleaseOfDueNow
	Set rs = ..Rows("SELECT state, orderCount, basketCount, unitCount, lotCount FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ..#WS, releaseId)
	If '$$$AssertTrue(rs.%Next(), "the release row "_releaseId_" exists") Quit
	Do $$$AssertEquals(rs.state, "released", "the release is released")
	Do $$$AssertEquals(rs.orderCount_" "_rs.basketCount_" "_rs.unitCount_" "_rs.lotCount, after.releasedOrders_" "_after.releasedBaskets_" "_..Sum(after.reservedUnitsByPart)_" "_after.reservedLots, "the release's orders, baskets, units and lots")
	Do ..AssertTakes(releaseId, x.dueNowReleaseTakes, "the release's active reservations")
	Set ids = []
	Set rs = ..Rows("SELECT DISTINCT %EXACT(orderId) AS orderId FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ?", ..#WS, releaseId)
	While rs.%Next() { Do ids.%Push(rs.orderId) }
	Do $$$AssertEquals(..SameIds(ids, ..DueNowIds(x)), "0/0", "the release's orders are the reference's by id (missing/extra)")
	Set generation = ..Ws("generation")
	Set iter = after.excluded.%GetIterator()
	While iter.%GetNext(, .entry) {
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Reservation WHERE workspaceId = ? AND orderId = ?", ..#WS, entry.orderId)_" "_$Get(^Contrast.OrderRelease(..#WS, generation, entry.orderId)), "0 ", "order "_entry.orderId_", left out, is in no release")
	}
}

/// The active reservations of release <var>releaseId</var> against the reference's <var>takes</var>
/// (<code>dueNowReleaseTakes</code>): per part its units and its number of lots, per lot its units, and in all.
Method AssertTakes(releaseId As %String, takes As %DynamicObject, what As %String)
{
	Set total = 0, count = 0
	Set rs = ..Rows("SELECT %EXACT(partId) AS partId, %EXACT(lotId) AS lotId, SUM(quantity) AS units FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ? AND state = 'active' GROUP BY %EXACT(partId), %EXACT(lotId)", ..#WS, releaseId)
	While rs.%Next() {
		Set got(rs.partId, rs.lotId) = +rs.units, total = total + rs.units, count = count + 1
		Set units(rs.partId) = $Get(units(rs.partId)) + rs.units, lots(rs.partId) = $Get(lots(rs.partId)) + 1
	}
	Set iter = takes.%GetIterator()
	While iter.%GetNext(.part, .take) {
		Do $$$AssertEquals(+$Get(units(part))_" on "_+$Get(lots(part)), take.units_" on "_take.lotCount, what_": units of "_part_" on its lots")
		Set it2 = take.lots.%GetIterator()
		While it2.%GetNext(, .lot) {
			Do $$$AssertEquals(+$Get(got(part, lot.lotId)), lot.quantity, what_": units of "_part_" on lot "_lot.lotId)
			Kill got(part, lot.lotId)
		}
	}
	Set part = $Order(got("")), extra = $Select(part = "": "", 1: part_" "_$Order(got(part, "")))
	Do $$$AssertEquals(extra, "", what_": no lot reserved beyond the reference's")
	Do $$$AssertEquals(total_" on "_count, ..Units(takes)_" on "_..LotCount(takes), what_": units on lots in all")
}

/// The plan <var>planAfter</var> against the reference's state after the release of the orders due now, and against the
/// plan <var>planBefore</var> it was approved on: the orders and baskets by due group and state, the orders whose
/// state moved, the short parts, every part's blocker causes, and PART001's blockers keeping their needed and shortfall
/// order by order.
Method AssertAfterDueNow(planBefore As %String, planAfter As %String, x As %DynamicObject, what As %String)
{
	Set after = x.afterReleaseOfDueNow
	Do ..AssertStates(planAfter, after.statesByDueGroup, what)
	Do ..AssertChanges(planBefore, planAfter, after.againstFriday)
	Do ..AssertShort(planAfter, after.shortParts, what)
	Do ..AssertCauses(planAfter, after.blockerCausesByPart, what)
	Do ..Blockers(planBefore, "PART001", .before)
	Do ..Blockers(planAfter, "PART001", .now)
	Set id = "", same = 0, short = 0, n = 0
	For {
		Set id = $Order(now(id), 1, b)
		Quit:id=""
		Set n = n + 1, short = short + $List(b, 2)
		If $List(b, 1, 2) = $List($Get(before(id), $ListBuild("", "")), 1, 2) Set same = same + 1
	}
	Do $$$AssertEquals(n, after.part001Blockers.after, what_": orders blocked on PART001")
	Do $$$AssertEquals(same, after.part001Blockers.neededAndShortfallUnchanged, what_": PART001 blockers whose needed and shortfall are those of the plan before")
	Do $$$AssertEquals(short, after.part001Blockers.unitsShortAfter, what_": units short of PART001")
}

/// Every blocker of plan <var>planId</var> counted by part and cause against the reference's
/// <code>blockerCausesByPart</code> form, both ways.
Method AssertCauses(planId As %String, expected As %DynamicObject, what As %String)
{
	Do ..Lines(planId, .lines)
	Set id = ""
	For {
		Set id = $Order(lines(id), 1, line)
		Quit:id=""
		Continue:id="position"
		Set blockers = ..Json($List(line, 6))
		Continue:'$IsObject(blockers)
		Set iter = blockers.%GetIterator()
		While iter.%GetNext(, .blocker) { Set got(blocker.partId, blocker.cause) = $Get(got(blocker.partId, blocker.cause)) + 1 }
	}
	Set iter = expected.%GetIterator()
	While iter.%GetNext(.part, .causes) {
		Set it2 = causes.%GetIterator()
		While it2.%GetNext(.cause, .count) {
			Do $$$AssertEquals(+$Get(got(part, cause)), count, what_": blockers on "_part_" for "_cause)
			Kill got(part, cause)
		}
	}
	Set part = $Order(got("")), extra = $Select(part = "": "", 1: part_" "_$Order(got(part, "")))
	Do $$$AssertEquals(extra, "", what_": no blocker of a part or cause the reference does not count")
}

/// The blockers on part <var>partId</var> of plan <var>planId</var>: <var>out(orderId)</var> is
/// <code>$ListBuild(needed, shortfall, cause)</code>.
ClassMethod Blockers(planId As %String, partId As %String, Output out)
{
	Kill out
	Do ..Lines(planId, .lines)
	Set id = ""
	For {
		Set id = $Order(lines(id), 1, line)
		Quit:id=""
		Continue:id="position"
		Set blockers = ..Json($List(line, 6))
		Continue:'$IsObject(blockers)
		Set iter = blockers.%GetIterator()
		While iter.%GetNext(, .blocker) {
			If blocker.partId = partId Set out(id) = $ListBuild(blocker.needed, blocker.shortfall, blocker.cause)
		}
	}
}

/// <code>GET /board</code>'s summary against the reference's <code>statesByDueGroup</code> form (<code>all</code> is the
/// summary's <code>byState</code>, each other group its item of <code>dueGroups</code>): the orders and baskets of each
/// state the reference names. Returns 0 when the board did not answer.
Method AssertBoard(states As %DynamicObject, what As %String) As %Boolean
{
	Set status = ..Http("GET", "/board", "", "", , .answer)
	If '$$$AssertEquals(status, 200, what_": 200 ("_..Text(answer)_")") Quit 0
	Set summary = answer.summary
	Set iter = states.%GetIterator()
	While iter.%GetNext(.group, .byState) {
		Set ours = $Case(group, "next7Days": "next_7_days", : group), item = ""
		If ours = "all" {
			Set item = summary.byState
		} Else {
			Set it2 = summary.dueGroups.%GetIterator()
			While it2.%GetNext(, .one) { If one.group = ours Set item = one }
		}
		If '$$$AssertTrue($IsObject(item), what_": the due group "_ours) Continue
		Set it2 = byState.%GetIterator()
		While it2.%GetNext(.state, .figures) {
			Set counts = item.%Get(state)
			Do $$$AssertEquals($Select($IsObject(counts): counts.orders_" orders, "_counts.baskets_" baskets", 1: "none"), figures.orders_" orders, "_figures.baskets_" baskets", what_": "_group_" "_state)
		}
	}
	Quit 1
}

/// The sum of the values of an object of numbers, such as the reference's <code>reservedUnitsByPart</code>.
ClassMethod Sum(numbers As %DynamicObject) As %Integer
{
	Set total = 0, iter = numbers.%GetIterator()
	While iter.%GetNext(, .n) { Set total = total + n }
	Quit total
}

/// The units of the reference's <code>dueNowReleaseTakes</code> in all.
ClassMethod Units(takes As %DynamicObject) As %Integer
{
	Set total = 0, iter = takes.%GetIterator()
	While iter.%GetNext(, .take) { Set total = total + take.units }
	Quit total
}

/// The lots of the reference's <code>dueNowReleaseTakes</code> in all.
ClassMethod LotCount(takes As %DynamicObject) As %Integer
{
	Set total = 0, iter = takes.%GetIterator()
	While iter.%GetNext(, .take) { Set total = total + take.lotCount }
	Quit total
}

/// The ids of the reference's orders released with the orders due now: those that move to released against Friday.
ClassMethod DueNowIds(x As %DynamicObject) As %DynamicArray
{
	Set ids = [], iter = x.afterReleaseOfDueNow.againstFriday.orders.%GetIterator()
	While iter.%GetNext(, .order) { If order.to = "released" Do ids.%Push(order.orderId) }
	Quit ids
}

/// Two arrays of ids compared as sets: "<missing>/<extra>", the ids of <var>want</var> not in <var>got</var> and the
/// ids of <var>got</var> not in <var>want</var>, so "0/0" when they hold the same ids; a missing array counts as empty.
ClassMethod SameIds(got, want) As %String
{
	If $IsObject(got) { Set iter = got.%GetIterator() While iter.%GetNext(, .id) { Set a(id) = "" } }
	If $IsObject(want) { Set iter = want.%GetIterator() While iter.%GetNext(, .id) { Set b(id) = "" } }
	Set missing = 0, extra = 0, id = ""
	For { Set id = $Order(b(id)) Quit:id=""  If '$Data(a(id)) Set missing = missing + 1 }
	For { Set id = $Order(a(id)) Quit:id=""  If '$Data(b(id)) Set extra = extra + 1 }
	Quit missing_"/"_extra
}

/// An answer's <code>perPart</code> against the reference's <code>dueNowReleaseTakes</code>: each part's units and lots,
/// and no other part.
Method AssertPerPart(perPart As %DynamicArray, takes As %DynamicObject, what As %String)
{
	If '$$$AssertTrue($IsObject(perPart), what_" gives perPart") Quit
	Set iter = perPart.%GetIterator()
	While iter.%GetNext(, .one) { Set got(one.partId) = one.units_" units from "_one.lots_" lots" }
	Set iter = takes.%GetIterator(), parts = 0
	While iter.%GetNext(.part, .take) {
		Set parts = parts + 1
		Do $$$AssertEquals($Get(got(part)), take.units_" units from "_take.lotCount_" lots", what_": "_part)
	}
	Do $$$AssertEquals(perPart.%Size(), parts, what_": one entry per part the reference names")
}

/// An answer's <code>excluded</code> against the reference's: the same orders, each with its state and the part of its
/// primary blocker.
Method AssertExcluded(excluded As %DynamicArray, expected As %DynamicArray, what As %String)
{
	If '$$$AssertTrue($IsObject(excluded), what_" gives excluded") Quit
	Do $$$AssertEquals(excluded.%Size(), expected.%Size(), what_": the orders left out")
	Set iter = excluded.%GetIterator()
	While iter.%GetNext(, .entry) {
		Set got(entry.orderId) = entry.state_" "_$Select($IsObject(entry.primaryBlocker): entry.primaryBlocker.partId, 1: "none")
	}
	Set iter = expected.%GetIterator()
	While iter.%GetNext(, .entry) {
		Do $$$AssertEquals($Get(got(entry.orderId)), entry.state_" "_entry.primaryBlocker, what_": order "_entry.orderId_" left out, its state and primary blocker")
	}
}

/// The <code>details.changes</code> of a <code>stale_preview</code> answer, or an empty array.
ClassMethod Changes(answer) As %DynamicArray
{
	If $IsObject(answer) && (answer.%GetTypeOf("details") = "object") && (answer.details.%GetTypeOf("changes") = "array") Quit answer.details.changes
	Quit []
}

/// The lot ids of an array of picks, as a list.
ClassMethod PickLots(picks) As %List
{
	Set out = ""
	If '$IsObject(picks) Quit out
	Set iter = picks.%GetIterator()
	While iter.%GetNext(, .pick) { Set out = out_$ListBuild(pick.lotId) }
	Quit out
}

/// A new preview of the selection <code>due_now</code>: its token, or "" with a failure that names <var>what</var>.
/// A change of the settings plans again, and a readiness answer read meanwhile is kept for a few seconds, so the
/// preview is sent once the checks our routes ask for pass (a minute at most), and sent again while it answers
/// <code>not_ready</code>, for at most another minute.
Method DueNowToken(what As %String) As %String
{
	Do ..Ready("data,python,plan", 60, .failing)
	For try = 1:1:30 {
		Set status = ..Http("POST", "/releases/preview", {"selection": "due_now"}, "", , .answer)
		Quit:..Code(answer)'="not_ready"
		Hang 2
	}
	If '$$$AssertEquals(status, 200, what_": the preview of the selection due_now answers 200: "_..Text(answer)) Quit ""
	Quit answer.previewToken
}

/// One approval of preview <var>token</var> with key <var>key</var>, sent from a process of its own; while it answers
/// <code>503</code> it is sent again with the same key after the answer's <code>Retry-After</code>, at most
/// <var>retries</var> times. Its outcome goes in a temporary global under <var>slot</var>:
/// <code>$ListBuild(first status, first Retry-After, last status, last body, last Idempotency-Replayed, tries,
/// seconds from the first send to the last answer)</code>.
ClassMethod SendJob(token As %String, key As %String, slot As %String, retries As %Integer)
{
	Set start = $ZHorolog, tries = 0, first = "", firstRetry = ""
	For {
		Set tries = tries + 1
		Set status = ..Http("POST", "/releases", {"previewToken": (token)}, key, , .answer, .headers, .text)
		If tries = 1 Set first = status, firstRetry = $Get(headers("RETRY-AFTER"))
		Quit:(status '= 503)||(tries > retries)
		Hang $Select(+$Get(headers("RETRY-AFTER")) > 0: +headers("RETRY-AFTER"), 1: 1)
	}
	Set ^IRIS.Temp.ContrastReleaseTest("send", slot) = $ListBuild(first, firstRetry, status, text, $Get(headers("IDEMPOTENCY-REPLAYED")), tries, $ZHorolog - start)
}

/// Waits up to <var>seconds</var> for every slot of <var>slots</var> of <method>SendJob</method>; <var>sent(slot)</var>
/// is its outcome. 1 when all answered; otherwise a failure names the slots that did not.
Method AwaitJobs(slots As %List, seconds As %Integer, Output sent) As %Boolean
{
	Kill sent
	For i = 1:1:(seconds * 10) {
		Set done = 1
		For j = 1:1:$ListLength(slots) { If '$Data(^IRIS.Temp.ContrastReleaseTest("send", $List(slots, j))) Set done = 0 Quit }
		Quit:done
		Hang 0.1
	}
	Set missing = ""
	For j = 1:1:$ListLength(slots) {
		Set slot = $List(slots, j)
		If $Data(^IRIS.Temp.ContrastReleaseTest("send", slot), one) { Set sent(slot) = one } Else { Set missing = missing_" "_slot }
	}
	Quit $$$AssertEquals(missing, "", "every request answered within "_seconds_" seconds")
}

/// The number of lots of generation <var>generation</var> of the base workspace whose active reservations exceed the
/// lot's quantity (the product's lot, or the receipt line's); <var>example</var> names one.
ClassMethod OverReserved(generation As %Integer, Output example As %String) As %Integer
{
	Set over = 0, example = ""
	Set rs = ..Rows("SELECT %EXACT(lotId) AS lotId, SUM(quantity) AS units FROM Contrast_Data.Reservation WHERE workspaceId = ? AND generation = ? AND state = 'active' GROUP BY %EXACT(lotId)", ..#WS, generation)
	While rs.%Next() {
		Set held = ..Value("SELECT quantity FROM SC_Data.ProductInventory WHERE uid = ?", rs.lotId)
		If held = "" Set held = ..Value("SELECT quantity FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND generation = ? AND lotId = ?", ..#WS, generation, rs.lotId)
		If rs.units > held Set over = over + 1, example = rs.lotId_" "_rs.units_" of "_held
	}
	Quit over
}

/// Runs passes of the worker's test hook, each after every queued hand-off row of the base workspace is made due now,
/// until none is queued, at most <var>max</var> passes. 1 when none is queued; otherwise a failure says so.
Method PassesUntilNoneQueued(max As %Integer) As %Boolean
{
	For pass = 1:1:max {
		Do ..Exec("UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE workspaceId = ? AND state = 'queued'", ..Later(-1), ..#WS)
		If '$$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).TestRun(), "pass "_pass_" of the worker's test hook") Quit
		Quit:..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND state = 'queued'", ..#WS)=0
	}
	Quit $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND state = 'queued'", ..#WS), 0, "no hand-off row is queued after "_pass_" passes")
}

/// Every line a call to the product wrote in the instance's event log after line <var>after</var>, whichever process
/// wrote it (a request, the worker's pass): the calls to its REST API (<code>product_call</code>) and to its workflow
/// (<code>workflow_call</code>). A call to the lots or the workflow says the caller's transaction level
/// (<code>tlevel=</code>); a call that never runs inside a transaction refuses to be sent there and says so.
ClassMethod CallLines(after As %Integer) As %List
{
	Set out = ""
	Set rs = ..Rows("SELECT Text FROM Ens_Util.Log WHERE ID > ? AND SourceMethod IN ('product_call', 'workflow_call') ORDER BY ID", after)
	While rs.%Next() { Set out = out_$ListBuild(rs.Text) }
	Quit out
}

/// A measure of the product's inventory cube for one product, by MDX; "" when the query gives no value.
ClassMethod Measure(measure As %String, productId As %String) As %String
{
	Set rs = ##class(%DeepSee.ResultSet).%New()
	Set sc = rs.%PrepareMDX("SELECT [Measures].["_measure_"] ON 0 FROM ["_..#INVENTORYCUBE_"] WHERE [productCategory].[H1].[productId].&["_productId_"]")
	If $$$ISOK(sc) Set sc = rs.%Execute()
	If $$$ISERR(sc) Quit ""
	Quit rs.%GetOrdinalValue(1, 1)
}

/// The ingredient <var>partId</var> of an evidence answer's <code>parts</code>, or "".
ClassMethod Part(parts, partId As %String) As %DynamicObject
{
	Set found = ""
	If '$IsObject(parts) Quit found
	Set iter = parts.%GetIterator()
	While iter.%GetNext(, .part) { If part.partId = partId Set found = part }
	Quit found
}

/// The usable units of an ingredient's lots that are reserved for released orders, as the order's panel counts them:
/// on each lot it could use (picked, a candidate, taken by earlier orders or fully reserved), its quantity less its free
/// quantity. "" for no ingredient.
ClassMethod ReservedUsable(part) As %String
{
	If '$IsObject(part) || (part.%GetTypeOf("lots") '= "array") Quit ""
	Set total = 0, iter = part.lots.%GetIterator()
	While iter.%GetNext(, .lot) {
		If ",picked,candidate,taken_by_earlier_orders,fully_reserved," '[ (","_lot.status_",") Continue
		Set held = lot.quantity - lot.freeQuantity
		If held > 0 Set total = total + held
	}
	Quit total
}

}
