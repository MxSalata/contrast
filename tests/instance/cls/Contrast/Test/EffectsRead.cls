/// Instance tests of the shortage's read while a recorded receipt's effects are still being computed after its
/// commit: the read answers at once, each effect not ready marked <code>calculating</code> with its figures, the
/// ingredients the orders become short of and the orders it costs all null; once the effects are computed the same read
/// gives every figure, equal to those computed before.
/// <p>They run with <code>CONTRAST_TEST_MODE</code> 1 on the base workspace. <method>TestReadAfterReceipt</method>
/// records the guide's receipt (117 packs of candy canes of shipment <code>a91f55ee</code>) through the gateway as the
/// page does, resetting the workspace first when it was already received in its generation.
/// <method>TestRealJob</method> watches the node the real job writes and keeps current, and
/// <method>TestNextBundleComputes</method> that a read with no effect computed leaves its process computing effects
/// again. <method>TestVisitorReceipt</method> makes a visitor's workspace of its own with Create, records the same
/// receipt there as the route does, in this process, so it runs on a local start as on a demo start, and removes the
/// workspace after; it changes nothing in the base workspace. <method>TestStoreGuard</method> holds the job with the
/// store's test point and resets or removes its own visitor's workspace meanwhile. Neither removes a workspace while its
/// effects job still runs: if the job has not ended within 90 seconds the test fails saying so and leaves the workspace
/// for the next start to remove. The hand-off worker's production item is held while they run.</p>
Class Contrast.Test.EffectsRead Extends %UnitTest.TestCase
{

/// 1 when <method>OnBeforeAllTests</method> disabled the worker's production item, so it is enabled again afterwards.
Property WorkerHeld As %Boolean [ InitialExpression = 0 ];

/// The workspace the tests work on.
Parameter WS = "base";

/// The guide's shipment and its one ingredient.
Parameter SHIPMENT = "a91f55ee-528e-43a5-9dfc-97b445ea05e6";

Parameter PART = "PART001";

/// The counts of an effect, each null while it is not calculated.
Parameter COUNTS = "ordersGained,basketsGained,ordersLost,basketsLost,netOrders,netBaskets";

/// Whether a receipt's job is still to compute a part's effects: only for the parts its node has left, in its
/// generation, while its process is alive (or not yet started) and for at most a minute.
Method TestEffectsDue()
{
	Set generation = ..Ws("generation"), cid = "c-test-effects-due"
	Kill ^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid)
	Try {
		If '$$$AssertEquals(..Due(generation), "PART001 0, PART008 0", "no node: nothing is due") Quit
		Set ^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid) = $ListBuild(generation, "pl-x", "PART001,PART008", "", ..Seconds())
		Do $$$AssertEquals(..Due(generation), "PART001 1, PART008 1", "a job about to start: both its parts are due")
		Do $$$AssertEquals(##class(Contrast.Release).EffectsDue(..#WS, generation, "PART002"), 0, "a part the job does not have is not due")
		Do $$$AssertEquals(##class(Contrast.Release).EffectsDue(..#WS, generation + 1, ..#PART), 0, "nor is the part in another generation")
		Do $$$AssertEquals(##class(Contrast.Release).EffectsDue("demo-none", generation, ..#PART), 0, "nor in another workspace")
		Set ^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid) = $ListBuild(generation, "pl-x", "PART008", $Job, ..Seconds())
		Do $$$AssertEquals(..Due(generation), "PART001 0, PART008 1", "a live job with the candy canes done: only the Santas are due")
		Set ^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid) = $ListBuild(generation, "pl-x", "PART001,PART008", ..DeadProcess(), ..Seconds())
		Do $$$AssertEquals(..Due(generation), "PART001 0, PART008 0", "a job whose process has gone holds no read back")
		Set ^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid) = $ListBuild(generation, "pl-x", "PART001,PART008", $Job, ..Seconds() - ##class(Contrast.Release).#EFFECTSWAIT)
		Do $$$AssertEquals(..Due(generation), "PART001 0, PART008 0", "nor a job begun a minute ago or more")
		Set ^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid) = $ListBuild(generation, "pl-x", "", $Job, ..Seconds())
		Do $$$AssertEquals(..Due(generation), "PART001 0, PART008 0", "nor a job with no part left")
	} Catch ex {
		Do $$$AssertFailure("TestEffectsDue raised "_ex.DisplayString())
	}
	Kill ^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid)
}

/// Across a real receipt: the guide's receipt is recorded through the routes, and its job is let end. The candy
/// canes' shortage then answers with every effect calculated (the reference). Its effects under the new plan are taken
/// out of the cache and a node says the job still has the part to do: the read answers at once, sooner than a read
/// that computes them, with every shipment's <code>whatItFrees</code> calculating, its counts,
/// <code>lostByPart</code> and <code>lostOrders</code> null, and nothing written to the cache; the Santas' shortage,
/// which the node does not name, answers with its effects as usual. Then the job's own method computes the part's
/// effects, the node gone: the same read gives every figure and every list of the reference, calculating false.
Method TestReadAfterReceipt()
{
	If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "this test runs with CONTRAST_TEST_MODE 1") Quit
	Set cid = "c-test-effects-read"
	Try {
		If ..Received() && '..Reset() Quit
		If '..Record() Quit
		If '$$$AssertTrue(..JobsEnd(60), "the receipt's effects job ended within 60 seconds") Quit
		If '$$$AssertTrue(##class(Contrast.Test.Packs).AheadEnded(), "the packs of the current plan were worked out before the test") Quit
		Set generation = ..Ws("generation"), planId = ..Ws("currentPlanId")
		Set episodeId = ..Episode(generation, ..#PART)
		If '$$$AssertNotEquals(episodeId, "", "the candy canes have an open shortage after the receipt") Quit

		// The reference: every effect calculated, read from the cache the job filled.
		Set nodes = ..PlanNodes(generation, planId)
		Set status = ..Read(episodeId, .reference, .msCached)
		If '$$$AssertEquals(status, 200, "the shortage answers 200 after the job ("_..Text(reference)_")") Quit
		Set shipments = "", wrong = ""
		Set iter = reference.evidence.inbound.%GetIterator()
		While iter.%GetNext(, .view) {
			Set shipments = shipments_$ListBuild(view.shipmentId)
			If 'view.whatItFrees.computed || view.whatItFrees.calculating || (view.whatItFrees.%GetTypeOf("lostOrders") '= "object") Set wrong = wrong_" "_view.shipmentId
		}
		If '$$$AssertTrue($ListLength(shipments) > 0, "the candy canes have undelivered shipments ("_$ListLength(shipments)_")") Quit
		Do $$$AssertEquals(wrong, "", "after the job every effect is calculated, none calculating, each with its lost orders")
		Do $$$AssertTrue(nodes > 0, "the job filled the cache under the new plan ("_nodes_" effects)")
		Do $$$AssertEquals(..PlanNodes(generation, planId), nodes, "and the read found them there, computing none")
		Do $$$LogMessage("read after the job, from the cache: "_msCached_" ms, "_$ListLength(shipments)_" shipments")

		// The job's window, held open: the part's effects not cached, and a node naming the part for a live process.
		Do ..Uncache(generation, planId, shipments)
		Set ^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid) = $ListBuild(generation, planId, ..#PART, $Job, ..Seconds())
		Set status = ..Read(episodeId, .pending, .msPending)
		If $$$AssertEquals(status, 200, "the shortage answers 200 in the job's window ("_..Text(pending)_")") {
			Set wrong = ""
			Set iter = pending.evidence.inbound.%GetIterator()
			While iter.%GetNext(, .view) {
				Set frees = view.whatItFrees, nulls = 1
				For i = 1:1:$Length(..#COUNTS, ",") { If frees.%GetTypeOf($Piece(..#COUNTS, ",", i)) '= "null" Set nulls = 0 }
				If frees.computed || 'frees.calculating || 'nulls || (frees.%GetTypeOf("lostByPart") '= "null") || (frees.%GetTypeOf("lostOrders") '= "null") Set wrong = wrong_" "_view.shipmentId
			}
			Do $$$AssertEquals(pending.evidence.inbound.%Size(), $ListLength(shipments), "the same shipments are listed")
			Do $$$AssertEquals(wrong, "", "each effect is marked calculating, with its counts, lostByPart and lostOrders null")
			Do $$$AssertEquals(..Cached(generation, planId, shipments), 0, "the read computed and stored no effect")
		}
		Set santas = ..Episode(generation, "PART008")
		If santas '= "" {
			Set status = ..Read(santas, .other)
			If $$$AssertEquals(status, 200, "the Santas' shortage answers 200 in the candy canes' window") {
				Set wrong = ""
				Set iter = other.evidence.inbound.%GetIterator()
				While iter.%GetNext(, .view) { If 'view.whatItFrees.computed || view.whatItFrees.calculating Set wrong = wrong_" "_view.shipmentId }
				Do $$$AssertEquals(wrong, "", "a part the job does not have left is read as usual, every effect calculated")
			}
		}

		// The job ends: its own method computes the part's effects, then the same read gives every figure.
		Kill ^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid)
		Do ##class(Contrast.Release).ReceiptEffects(..#WS, generation, planId, ..#PART, cid)
		Do $$$AssertEquals(..Cached(generation, planId, shipments), $ListLength(shipments), "the job's method stored the part's effects")
		Set status = ..Read(episodeId, .after, .msAfter)
		If $$$AssertEquals(status, 200, "the shortage answers 200 after the job ("_..Text(after)_")") {
			Do $$$AssertEquals(..Effects(after), ..Effects(reference), "every figure, lostByPart and lostOrders as in the reference, calculating false")
		}
		Do $$$LogMessage("read in the window: "_msPending_" ms; after the job: "_msAfter_" ms")

		// A read with no job left computes the effects itself, and takes longer than the read in the window.
		Do ..Uncache(generation, planId, shipments)
		Set status = ..Read(episodeId, .computed, .msComputing)
		If $$$AssertEquals(status, 200, "the shortage answers 200 when it computes the effects itself") {
			Do $$$AssertEquals(..Effects(computed), ..Effects(reference), "and gives the same figures")
		}
		// Logged, not compared: on a loaded machine the two times can come close without anything being wrong; the
		// assertions above already show the read in the window computed no effect.
		Do $$$LogMessage("read that computes the effects: "_msComputing_" ms; in the window: "_msPending_" ms")
	} Catch ex {
		Do $$$AssertFailure("TestReadAfterReceipt raised "_ex.DisplayString())
	}
	Kill ^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid)
}

/// The real job, with no node planted: the effects of the candy canes and of a second part with an open shortage are
/// taken out of the cache and <method>EffectsAfter</method> of <class>Contrast.Release</class> starts the job for both,
/// as a recorded receipt does. When no second part is short (the guide's receipt opens the Santas' shortage only when
/// the last day counts), the test makes one: from the Friday, it records the late shipment with 120 of its 440 packs of
/// candy canes and its other lines in full, the first quantity at which a ready order becomes short, so the candy canes
/// stay short and a second ingredient (gingerbread cookies, or the Santas when the last day counts) opens a shortage. Straight after the start both parts are due; once started, the job's node names its own
/// live process; when the candy canes are done and the second part is not, only the second part is still due; the
/// node goes when the job ends, and the cache then holds the effects it computed.
Method TestRealJob()
{
	Set cid = "c-test-effects-job"
	Kill ^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid)
	Try {
		If '$$$AssertTrue(..JobsEnd(60), "no other effects job is running") Quit
		Set generation = ..Ws("generation")
		If ..OtherPart(generation, ..#PART) = "" {
			If (..Receipts() > 0) && '..Reset() Quit
			If '..RecordLate(120) Quit
			If '$$$AssertTrue(..JobsEnd(60), "the late receipt's effects job ended within 60 seconds") Quit
			Set generation = ..Ws("generation")
		}
		Set planId = ..Ws("currentPlanId")
		If '$$$AssertNotEquals(..Episode(generation, ..#PART), "", "the candy canes have an open shortage") Quit
		Set second = ..OtherPart(generation, ..#PART)
		If '$$$AssertNotEquals(second, "", "a second part has an open shortage") Quit
		Kill ^Contrast.Effect(..#WS, generation, planId)
		Do ##class(Contrast.Release).EffectsAfter(..#WS, generation, planId, ..#PART_","_second, cid)
		Do $$$AssertEquals(..DueOf(generation, second), "1 1", "straight after the start both parts are due")

		// Watch the node until it goes, noting each state it passes through.
		Set deadline = $ZHorolog + 60, livePid = 0, secondOnly = 0, states = ""
		While $Data(^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid), node) && ($ZHorolog < deadline) {
			Set left = $ListGet(node, 3), pid = $ListGet(node, 4)
			If (pid '= "") && (pid '= $Job) && $Data(^$JOB(pid)) Set livePid = 1
			If (left = second) && (..DueOf(generation, second) = "0 1") Set secondOnly = 1
			Set state = left_"/"_$Select(pid = "": "no pid", 1: "pid")
			If $ListFind(states, state) = 0 Set states = states_$ListBuild(state)
			Hang 0.05
		}
		Do $$$LogMessage("the node's states: "_$ListToString(states, "; "))
		Do $$$AssertTrue(livePid, "the started job wrote its own live process id on its node")
		Do $$$AssertTrue(secondOnly, "with the candy canes done, only "_second_" was still due")
		If '$$$AssertTrue('$Data(^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid)), "the node went when the job ended, within 60 seconds") Quit
		Do $$$AssertEquals(..DueOf(generation, second), "0 0", "nothing is due once the job has ended")
		Do $$$AssertTrue(..PlanNodes(generation, planId) > 0, "the job stored the effects under the plan ("_..PlanNodes(generation, planId)_")")
	} Catch ex {
		Do $$$AssertFailure("TestRealJob raised "_ex.DisplayString())
	}
	Kill ^IRIS.Temp.ContrastEffectsDue($Namespace, ..#WS, cid)
}

/// In one process, a shortage bundle made with no effect computed leaves the engine as it found it: the next bundle
/// made in the same process with the effects asked for computes every one, and the engine's limit on the effects a
/// bundle computes is what it was before.
Method TestNextBundleComputes()
{
	Try {
		Set generation = ..Ws("generation"), planId = ..Ws("currentPlanId")
		Set episodeId = ..Episode(generation, ..#PART)
		If '$$$AssertNotEquals(episodeId, "", "the candy canes have an open shortage") Quit
		Set limit = ..EffectLimit()
		Kill ^Contrast.Effect(..#WS, generation, planId)
		Set sc = ##class(Contrast.Evidence).ShortageBundle(..#WS, generation, episodeId, .first, 0, .pending)
		If '$$$AssertStatusOK(sc, "the bundle with no effect computed") Quit
		Set total = $Piece(..ComputedOf(first), " ", 3)
		If '$$$AssertTrue(total > 0, "the candy canes' bundle has effects ("_total_")") Quit
		Do $$$AssertEquals(pending_" "_..ComputedOf(first), "1 0 of "_total, "it is pending and computes none")
		Do $$$AssertEquals(..EffectLimit(), limit, "the engine's limit is put back after it ("_limit_")")
		Set sc = ##class(Contrast.Evidence).ShortageBundle(..#WS, generation, episodeId, .second, 1, .pending)
		If '$$$AssertStatusOK(sc, "the next bundle in the same process") Quit
		Do $$$AssertEquals(pending_" "_..ComputedOf(second), "0 "_total_" of "_total, "it computes every effect")
	} Catch ex {
		Do $$$AssertFailure("TestNextBundleComputes raised "_ex.DisplayString())
	}
}

/// A visitor's workspace, made by Create as the demo makes one: the guide's receipt, recorded there by
/// <method>Receive</method> of <class>Contrast.Release</class> as <code>POST /receipts</code> calls it, starts the
/// effects job for that workspace alone, naming each short part with an undelivered shipment under the new plan, and
/// leaves the base workspace with nothing due. The read straight after it, of the part the job does last, answers with
/// every effect marked calculating and stores none. Once the job has ended, every open shortage of the workspace gives
/// every figure, each part with shipments having been named, nothing was added to the base workspace's effects, and
/// the figures equal those of a read that computes the effects itself, as every visitor's read did before.
Method TestVisitorReceipt()
{
	Set ws = "", cid = "c-test-visitor-effects-0001"
	Try {
		Set ws = ##class(Contrast.Test.Workspace).Visitor("fx")
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made by Create") Quit
		Set generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ws)
		If '$$$AssertTrue(##class(Contrast.Test.Packs).AheadEnded(), "the packs of the current plan were worked out before the test") Quit
		Set baseGeneration = ..Ws("generation"), basePlan = ..Ws("currentPlanId"), baseNodes = ..PlanNodes(baseGeneration, basePlan)

		// The receipt, as the route records it in the visitor's workspace.
		Set w = {"workspaceId": (ws), "kind": "visitor", "scenario": "friday", "state": "active", "readOnly": false}
		Do w.%Set("generation", +generation, "number"), w.%Set("revision", 0, "number")
		Kill ^||Contrast.Request
		Set ^||Contrast.Request("cid") = cid, ^||Contrast.Request("workspaceId") = ws
		Set ^||Contrast.Request("generation") = generation, ^||Contrast.Request("carried") = generation
		Set body = {"shipmentId": (..#SHIPMENT), "lines": [{"partId": (..#PART), "expiryDate": "2028-12-31"}]}
		Do body.lines.%Get(0).%Set("quantity", 117, "number")
		Set started = $ZHorolog
		Set sc = ##class(Contrast.Release).Receive(w, body, .answer, .answered)
		Set msReceipt = ($ZHorolog - started) * 1000 \ 1
		Kill ^||Contrast.Request
		If '$$$AssertStatusOK(sc, "the receipt is recorded in the visitor's workspace") Quit
		Set planId = ..Value("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", ws)

		// Straight after it: the job's node, under the visitor's workspace only.
		Set node = $Get(^IRIS.Temp.ContrastEffectsDue($Namespace, ws, cid))
		If '$$$AssertTrue(node '= "", "the receipt started the effects job of the visitor's workspace") Quit
		Set parts = $ListGet(node, 3)
		Do $$$AssertEquals($ListGet(node, 1)_" "_$ListGet(node, 2), generation_" "_planId, "for its generation and the new plan")
		Do $$$AssertTrue((","_parts_",") [ (","_..#PART_","), "the candy canes are among the parts it names ("_parts_")")
		Set due = ""
		For i = 1:1:$Length(parts, ",") { If ##class(Contrast.Release).EffectsDue("base", baseGeneration, $Piece(parts, ",", i)) Set due = due_" "_$Piece(parts, ",", i) }
		Do $$$AssertEquals(due, "", "the base workspace has none of them due")

		// The read straight after, of the part the job does last.
		Set last = $Piece(parts, ",", $Length(parts, ",")), episodeId = ..Episode(generation, last, ws)
		If '$$$AssertNotEquals(episodeId, "", "the part the job does last ("_last_") has an open shortage") Quit
		Set wasDue = ##class(Contrast.Release).EffectsDue(ws, generation, last)
		Set sc = ..ReadIn(ws, generation, episodeId, .pending, .msPending)
		If $$$AssertStatusOK(sc, "the shortage of "_last_" answers straight after the receipt") {
			Set shipments = ..Shipments(pending)
			Do $$$AssertTrue($ListLength(shipments) > 0, "it has undelivered shipments ("_$ListLength(shipments)_")")
			Do $$$AssertEquals(..Unmarked(pending), "", "each effect is marked calculating, with its counts, lostByPart and lostOrders null")
			Do $$$AssertEquals(..Cached(generation, planId, shipments, ws), 0, "the read computed and stored no effect")
		}
		Do $$$LogMessage("receipt "_msReceipt_" ms; read of "_last_" straight after it "_msPending_" ms (due before the read: "_wasDue_"); parts "_parts)

		// The job ends: every open shortage of the workspace gives every figure.
		If '$$$AssertTrue(..JobsEnd(90, ws), "the visitor's job ended within 90 seconds") Quit
		Do $$$AssertTrue(..PlanNodes(generation, planId, ws) > 0, "the job stored the visitor's effects under the new plan ("_..PlanNodes(generation, planId, ws)_")")
		Do $$$AssertEquals(..PlanNodes(baseGeneration, basePlan), baseNodes, "and added none to the base workspace's ("_baseNodes_")")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, partId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND state <> 'resolved' ORDER BY partId", ws, generation)
		Set wrong = "", unnamed = "", read = 0, reference = ""
		While rs.%Next() {
			Set sc = ..ReadIn(ws, generation, rs.%GetData(1), .after, .ms)
			If '$$$AssertStatusOK(sc, "the shortage of "_rs.%GetData(2)_" answers after the job") Continue
			Set read = read + 1
			If (after.evidence.inbound.%Size() > 0) && ((","_parts_",") '[ (","_rs.%GetData(2)_",")) Set unnamed = unnamed_" "_rs.%GetData(2)
			If ..Uncomputed(after) '= "" Set wrong = wrong_" "_rs.%GetData(2)_":"_..Uncomputed(after)
			If rs.%GetData(2) = last Set reference = after
		}
		Do $$$AssertTrue(read > 0, "the workspace's open shortages were read ("_read_")")
		Do $$$AssertEquals(unnamed, "", "every part with an undelivered shipment was named for the job")
		Do $$$AssertEquals(wrong, "", "every effect is calculated, none calculating, each with its lost orders")

		// The same figures as a read that computes the effects itself, with no job.
		If '$$$AssertTrue($IsObject(reference), "the part the job did last was read after it") Quit
		Do ..Uncache(generation, planId, ..Shipments(reference), ws)
		Set sc = ..ReadIn(ws, generation, episodeId, .computed, .msComputing)
		If $$$AssertStatusOK(sc, "the shortage answers when it computes the effects itself") {
			Do $$$AssertEquals(..Effects(computed), ..Effects(reference), "the figures the job left equal those the read computes")
		}
		Do $$$LogMessage("read of "_last_" that computes the effects itself: "_msComputing_" ms")
	} Catch ex {
		Do $$$AssertFailure("TestVisitorReceipt raised "_ex.DisplayString())
	}
	Kill ^||Contrast.Request
	If ws '= "" Do ..Remove(ws)
}

/// The effects job of a workspace whose state changes between its computing and its store keeps nothing of what it
/// computed. In each of three cases a visitor's workspace is made by Create, its effect cache emptied, and the
/// receipt's job (<method>EffectsAfter</method> of <class>Contrast.Release</class>) started for the candy canes; the
/// store's test point holds the job once the effects are computed, until the test lets it go. Let go with nothing
/// changed, the job stores the part's effects under the plan and writes no line that it did not. Reset meanwhile, it
/// leaves nothing under the generation that ended. Removed meanwhile, it leaves nothing of the workspace. Each of the
/// last two ends with one log line <code>effects_outdated</code>. Needs <code>CONTRAST_TEST_MODE=1</code>, as the test
/// point does.
Method TestStoreGuard()
{
	If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "this test runs with CONTRAST_TEST_MODE 1") Quit
	Do ..GuardCase("kept", "gk")
	Do ..GuardCase("reset", "gs")
	Do ..GuardCase("removed", "gd")
}

/// One case of <method>TestStoreGuard</method>: <var>case</var> <code>kept</code>, <code>reset</code> or
/// <code>removed</code>, on a visitor's workspace of the tag <var>tag</var>.
Method GuardCase(case As %String, tag As %String)
{
	Set ws = "", cid = "c-test-store-guard-"_case
	Try {
		Set ws = ##class(Contrast.Test.Workspace).Visitor(tag)
		If '$$$AssertTrue(ws '= "", case_": a visitor's workspace is made by Create") Quit
		Set generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ws)
		Set planId = ..Value("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", ws)
		If '$$$AssertNotEquals(..Episode(generation, ..#PART, ws), "", case_": the candy canes are short there") Quit
		Kill ^Contrast.Effect(ws)
		Set mark = ##class(Contrast.Test.DecisionHandoffs).LastLogId()
		Set ^Contrast.Test("hold", "storeEffects", ws) = 1
		Do ##class(Contrast.Release).EffectsAfter(ws, generation, planId, ..#PART, cid)
		If '$$$AssertTrue(..Held(ws, 60), case_": the job computed the candy canes' effects and was held before storing them") Quit
		If case = "reset" {
			Do $$$AssertStatusOK(##class(Contrast.Test.Workspace).ResetOnce(ws, generation), "reset: the workspace is reset meanwhile")
			Kill ^||Contrast.Request
			Do $$$AssertEquals(..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ws), generation + 1, "reset: it is in its next generation")
		} ElseIf case = "removed" {
			Do ##class(Contrast.Test.Workspace).Forget(ws)
			Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Workspace WHERE id = ?", ws), 0, "removed: its row is gone")
		}
		Kill ^Contrast.Test("hold", "storeEffects", ws)
		If '$$$AssertTrue(..JobsEnd(60, ws), case_": the job ended once let go") Quit
		Set lines = ..Lines(mark, ws, "effects_outdated")
		If case = "kept" {
			Do $$$AssertTrue(..PlanNodes(generation, planId, ws) > 0, "kept: the job stored the part's effects under the plan ("_..PlanNodes(generation, planId, ws)_")")
			Do $$$AssertEquals(lines, 0, "kept: no line says they were not stored")
		} ElseIf case = "reset" {
			Do $$$AssertEquals($Data(^Contrast.Effect(ws, generation)), 0, "reset: no effect is left under the generation that ended")
			Do $$$AssertEquals(lines, 1, "reset: one line says why nothing was stored")
		} Else {
			Do $$$AssertEquals($Data(^Contrast.Effect(ws)), 0, "removed: no effect is left of the removed workspace")
			Do $$$AssertEquals(lines, 1, "removed: one line says why nothing was stored")
		}
	} Catch ex {
		Do $$$AssertFailure("TestStoreGuard "_case_" raised "_ex.DisplayString())
	}
	Kill ^||Contrast.Request
	If ws '= "" {
		Kill ^Contrast.Test("hold", "storeEffects", ws)
		Do ..Remove(ws)
	}
}

/// Removes a test's visitor workspace <var>ws</var> once no effects job of it is left, waiting at most 90 seconds;
/// when one is still running then, the test fails saying so and the workspace is left for the next start to remove,
/// never taken away under a running job.
Method Remove(ws As %String)
{
	If $$$AssertTrue(..JobsEnd(90, ws), "the effects job of "_ws_" ended before its workspace was removed (if it has not, the workspace is left for the next start to remove)") {
		Do ##class(Contrast.Test.Workspace).Forget(ws)
	}
}

/// Waits at most <var>seconds</var> for an effects job of workspace <var>ws</var> to reach the store's test point; 1
/// when one is held there.
ClassMethod Held(ws As %String, seconds As %Integer) As %Boolean
{
	Set deadline = $ZHorolog + seconds
	While '$Data(^Contrast.Test("held", "storeEffects", ws)) && ($ZHorolog < deadline) { Hang 0.2 }
	Quit ''$Data(^Contrast.Test("held", "storeEffects", ws))
}

/// How many log lines of <var>event</var> for workspace <var>ws</var> were written after <var>mark</var>.
ClassMethod Lines(mark As %Integer, ws As %String, event As %String) As %Integer
{
	Set n = 0, rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? ORDER BY ID", mark)
	While rs.%Next() {
		Set line = ##class(Contrast.Test.API).Parse(rs.%GetData(1))
		If $IsObject(line) && (line.ws = ws) && (line.event = event) Set n = n + 1
	}
	Quit n
}

/// The shortage read of episode <var>episodeId</var> of workspace <var>ws</var> in <var>generation</var>, in this
/// process, as the route makes it: its status, the answer as <code>{evidence}</code> and the milliseconds it took.
ClassMethod ReadIn(ws As %String, generation As %Integer, episodeId As %String, Output answer As %DynamicObject, Output ms As %Integer) As %Status
{
	Set answer = "", started = $ZHorolog
	Set sc = ##class(Contrast.Shortage).Read(ws, generation, episodeId, 1, .shortage, .evidence)
	Set ms = ($ZHorolog - started) * 1000 \ 1
	If $$$ISOK(sc) Set answer = {"evidence": (evidence)}
	Quit sc
}

/// The shipment ids of a shortage's answer, as a list.
ClassMethod Shipments(answer As %DynamicObject) As %List
{
	Set out = "", iter = answer.evidence.inbound.%GetIterator()
	While iter.%GetNext(, .view) { Set out = out_$ListBuild(view.shipmentId) }
	Quit out
}

/// The shipments of a shortage's answer whose effect is not marked as not yet calculated: <code>computed</code> false,
/// <code>calculating</code> true, its counts, <code>lostByPart</code> and <code>lostOrders</code> null.
ClassMethod Unmarked(answer As %DynamicObject) As %String
{
	Set wrong = "", iter = answer.evidence.inbound.%GetIterator()
	While iter.%GetNext(, .view) {
		Set frees = view.whatItFrees, nulls = 1
		For i = 1:1:$Length(..#COUNTS, ",") { If frees.%GetTypeOf($Piece(..#COUNTS, ",", i)) '= "null" Set nulls = 0 }
		If frees.computed || 'frees.calculating || 'nulls || (frees.%GetTypeOf("lostByPart") '= "null") || (frees.%GetTypeOf("lostOrders") '= "null") Set wrong = wrong_" "_view.shipmentId
	}
	Quit wrong
}

/// The shipments of a shortage's answer whose effect is not calculated: <code>computed</code> false,
/// <code>calculating</code> true or <code>lostOrders</code> not a list.
ClassMethod Uncomputed(answer As %DynamicObject) As %String
{
	Set wrong = "", iter = answer.evidence.inbound.%GetIterator()
	While iter.%GetNext(, .view) {
		If 'view.whatItFrees.computed || view.whatItFrees.calculating || (view.whatItFrees.%GetTypeOf("lostOrders") '= "object") Set wrong = wrong_" "_view.shipmentId
	}
	Quit wrong
}

/// "computed of total" for the effect facts of <var>bundle</var>.
ClassMethod ComputedOf(bundle As %DynamicObject) As %String
{
	Set computed = 0, total = 0
	Set iter = bundle.facts.%GetIterator()
	While iter.%GetNext(, .fact) {
		If fact.type '= "effect" Continue
		Set total = total + 1
		If fact.computed Set computed = computed + 1
	}
	Quit computed_" of "_total
}

/// The engine's limit on the effects one bundle computes, as it is now in this process.
ClassMethod EffectLimit() As %Integer
{
	Do ##class(Contrast.Engine).Module()
	Quit ..EffectLimitNow()
}

ClassMethod EffectLimitNow() As %Integer [ Language = python ]
{
    from contrast_engine import evidence
    return evidence.EFFECT_LIMIT
}

/// The first part other than <var>partId</var>, in part order, with an open shortage in <var>generation</var>, or "".
ClassMethod OtherPart(generation As %Integer, partId As %String) As %String
{
	Quit ..Value("SELECT TOP 1 partId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND partId <> ? AND state <> 'resolved' ORDER BY partId", ..#WS, generation, partId)
}

/// "d e": whether the candy canes, then <var>partId</var>, are due in <var>generation</var>.
Method DueOf(generation As %Integer, partId As %String) As %String
{
	Quit ##class(Contrast.Release).EffectsDue(..#WS, generation, ..#PART)_" "_##class(Contrast.Release).EffectsDue(..#WS, generation, partId)
}

/// "PART001 d, PART008 d" for whether each is due in <var>generation</var>.
Method Due(generation As %Integer) As %String
{
	Quit "PART001 "_##class(Contrast.Release).EffectsDue(..#WS, generation, "PART001")_", PART008 "_##class(Contrast.Release).EffectsDue(..#WS, generation, "PART008")
}

/// A process id that no process of the instance has now.
ClassMethod DeadProcess() As %Integer
{
	For pid = 999999:-1:2 { Quit:'$Data(^$JOB(pid)) }
	Quit pid
}

/// The time now in whole seconds, as the receipt's job writes it.
ClassMethod Seconds() As %Integer
{
	Set now = $ZTimeStamp
	Quit ($Piece(now, ",") * 86400) + ($Piece(now, ",", 2) \ 1)
}

/// The guide's receipt, previewed then recorded through the routes with the preview's plan and a key, as the page does.
Method Record() As %Boolean
{
	Set body = {"shipmentId": (..#SHIPMENT), "lines": [{"partId": (..#PART), "expiryDate": "2028-12-31"}]}
	Do body.lines.%Get(0).%Set("quantity", 117, "number")
	Set status = ..Http("POST", "/receipts/preview", body, , , .preview)
	If '$$$AssertEquals(status, 200, "the preview answers 200 ("_..Text(preview)_")") Quit 0
	Do body.%Set("basedOnPlanId", preview.basis.planId)
	Set status = ..Http("POST", "/receipts", body, ##class(Contrast.Test.Release).NewKey(), , .answer)
	Quit $$$AssertEquals(status, 201, "the record answers 201 ("_..Text(answer)_")")
}

/// Records the late shipment through the routes, previewed first: <var>packs</var> of its candy canes expiring
/// 2028-12-31, and its other two lines in full, expiring 2027-03-31. Returns 1 when the record answered 201.
Method RecordLate(packs As %Integer) As %Boolean
{
	Set body = {"shipmentId": "d9882c88-e199-4d8b-a7c6-42243814230c", "lines": [{"partId": (..#PART), "expiryDate": "2028-12-31"}, {"partId": "PART002", "expiryDate": "2027-03-31"}, {"partId": "PART015", "expiryDate": "2027-03-31"}]}
	Do body.lines.%Get(0).%Set("quantity", packs, "number"), body.lines.%Get(1).%Set("quantity", 370, "number"), body.lines.%Get(2).%Set("quantity", 60, "number")
	Set status = ..Http("POST", "/receipts/preview", body, , , .preview)
	If '$$$AssertEquals(status, 200, "the late shipment's preview answers 200 ("_..Text(preview)_")") Quit 0
	Do body.%Set("basedOnPlanId", preview.basis.planId)
	Set status = ..Http("POST", "/receipts", body, ##class(Contrast.Test.Release).NewKey(), , .answer)
	Quit $$$AssertEquals(status, 201, "the late shipment's record answers 201 ("_..Text(answer)_")")
}

/// The receipts recorded in the base workspace's generation.
ClassMethod Receipts() As %Integer
{
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ?", ..#WS, ..Ws("generation"))
}

/// Waits at most <var>seconds</var> for every receipt's effects job of workspace <var>ws</var> to end; 1 when none is
/// left.
ClassMethod JobsEnd(seconds As %Integer, ws As %String = {..#WS}) As %Boolean
{
	Set deadline = $ZHorolog + seconds
	While $Data(^IRIS.Temp.ContrastEffectsDue($Namespace, ws)) && ($ZHorolog < deadline) { Hang 0.5 }
	Quit '$Data(^IRIS.Temp.ContrastEffectsDue($Namespace, ws))
}

/// <code>GET /shortages/{episodeId}</code>: its status, its answer and the milliseconds it took.
ClassMethod Read(episodeId As %String, Output answer As %DynamicObject, Output ms As %Integer) As %Integer
{
	Set started = $ZHorolog
	Set status = ..Http("GET", "/shortages/"_episodeId, "", , , .answer)
	Set ms = ($ZHorolog - started) * 1000 \ 1
	Quit status
}

/// Takes the effects of <var>shipments</var> (a list of ids) under the plan of workspace <var>ws</var> out of the
/// cache.
ClassMethod Uncache(generation As %Integer, planId As %String, shipments As %List, ws As %String = {..#WS})
{
	For i = 1:1:$ListLength(shipments) { Kill ^Contrast.Effect(ws, generation, planId, $List(shipments, i)) }
}

/// How many of <var>shipments</var> have an effect cached under the plan of workspace <var>ws</var>.
ClassMethod Cached(generation As %Integer, planId As %String, shipments As %List, ws As %String = {..#WS}) As %Integer
{
	Set n = 0
	For i = 1:1:$ListLength(shipments) { If $Data(^Contrast.Effect(ws, generation, planId, $List(shipments, i))) Set n = n + 1 }
	Quit n
}

/// How many effects the cache holds under the plan of workspace <var>ws</var>.
ClassMethod PlanNodes(generation As %Integer, planId As %String, ws As %String = {..#WS}) As %Integer
{
	Set n = 0, id = ""
	For {
		Set id = $Order(^Contrast.Effect(ws, generation, planId, id))
		Quit:id=""
		Set n = n + 1
	}
	Quit n
}

/// Each shipment's <code>whatItFrees</code> of a shortage's answer as canonical JSON, one line per shipment.
ClassMethod Effects(answer As %DynamicObject) As %String
{
	Set out = "", canonical = ##class(Contrast.Engine).Module().canonical
	Set iter = answer.evidence.inbound.%GetIterator()
	While iter.%GetNext(, .view) { Set out = out_view.shipmentId_" "_canonical."canonical_json"(view.whatItFrees.%ToJSON())_$Char(10) }
	Quit out
}

/// The open shortage episode of <var>partId</var> in <var>generation</var> of workspace <var>ws</var>, or "".
ClassMethod Episode(generation As %Integer, partId As %String, ws As %String = {..#WS}) As %String
{
	Quit ..Value("SELECT id FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND partId = ? AND state <> 'resolved'", ws, generation, partId)
}

/// 1 when the guide's shipment has a receipt in the workspace's generation.
ClassMethod Received() As %Boolean
{
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ? AND shipmentId = ?", ..#WS, ..Ws("generation"), ..#SHIPMENT) > 0
}

/// Resets the base workspace through its route and waits for the checks the receipt routes ask for and for any
/// effects job. Returns 1 when the reset answered 200.
Method Reset() As %Boolean
{
	Set extra("X-Contrast-Generation") = ..Ws("generation")
	Set status = ..Http("POST", "/workspace/reset", "", ##class(Contrast.Test.Release).NewKey(), .extra, .answer)
	If '$$$AssertEquals(status, 200, "the workspace is reset ("_..Text(answer)_")") Quit 0
	Do ##class(Contrast.Test.Release).Ready("data,python,plan", 30, .failing)
	Do ..JobsEnd(30)
	Quit 1
}

ClassMethod Http(method As %String, path As %String, body = "", key As %String = "", ByRef extra, Output answer As %DynamicObject) As %Integer
{
	Quit ##class(Contrast.Test.Release).Http(method, path, body, key, .extra, .answer)
}

ClassMethod Ws(column As %String) As %String
{
	Quit ##class(Contrast.Test.Release).Ws(column)
}

ClassMethod Value(sql As %String, args...) As %String
{
	Quit ##class(Contrast.Test.Release).Value(sql, args...)
}

ClassMethod Text(answer) As %String
{
	Quit ##class(Contrast.Test.Release).Text(answer)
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
	Quit $$$OK
}

/// Before each test, waits up to 30 seconds for the checks the receipt routes ask for.
Method OnBeforeOneTest(testname As %String) As %Status
{
	Do ##class(Contrast.Test.Release).Ready("data,python,plan", 30, .failing)
	Quit $$$OK
}

}
