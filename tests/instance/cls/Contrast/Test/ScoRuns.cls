/// <p><b>In short.</b> Proves the runs of a shortage's shown deliveries in Supply Chain Orchestrator's Scenario
/// Analysis: the two routes, the run's row through its states, the read that waits two seconds at most, the limits, the
/// stale and failed answers, the comparison row by row, and the clean-up of an earlier run.</p>
/// Tests of <class>Contrast.SAM.Runs</class> and <class>Contrast.API.ScoRuns</class> on a real start with the template
/// <code>ContrastDeliveries</code> installed and verified. The tests that run in the product start real runs of the
/// candy canes' two deliveries in the base workspace and wait for them; the others write rows of their own (marked with
/// the correlation id <parameter>CID</parameter>) and give the product a record of their own where the product's answer
/// itself is under test. The routes are called in this process (<method>Call</method>). Every test removes its rows and
/// cleans its runs in the product, and puts back every setting it changes.
Class Contrast.Test.ScoRuns Extends %UnitTest.TestCase
{

/// The correlation id of every row a test writes itself.
Parameter CID = "c-test-sco-runs";

/// The candy canes' delivery of 117 packs expected today.
Parameter TODAY = "a91f55ee-528e-43a5-9dfc-97b445ea05e6";

/// The candy canes' late delivery of 440 packs, which carries two more ingredients.
Parameter LATE = "d9882c88-e199-4d8b-a7c6-42243814230c";

/// The settings a test may change.
Parameter SETTINGS = "CONTRAST_SCO_RUNS,CONTRAST_MAX_ACTIVE_SCO_RUNS,CONTRAST_MAX_SCO_RUNS_PER_GENERATION,CONTRAST_SCO_SINGLE_PART,CONTRAST_DEMO,CONTRAST_PRODUCT_API_BASE,CONTRAST_SCO_RUN_TIMEOUT_SECONDS";

/// The seconds a test waits for a real run to complete.
Parameter WAIT = 75;

Property Saved As %List;

/// The first idempotency key number of the test, new for each test so a key is never one an earlier test used.
Property KeyBase As %Integer;

Method OnBeforeOneTest(testname As %String) As %Status
{
	Set ..Saved = ##class(Contrast.Test.API).SaveSettings(..#SETTINGS)
	Set ..KeyBase = $Random(100000000) * 100
	Kill ^Contrast.Test("scoRuns")
	Do ..Forget()
	Quit $$$OK
}

Method OnAfterOneTest(testname As %String) As %Status
{
	Kill ^Contrast.Test("scoRuns")
	Do ##class(Contrast.Test.API).RestoreSettings(..Saved)
	Do ..Forget()
	Quit $$$OK
}

/// A real run of both deliveries, started by the route and read back by the route until it is complete: the run's
/// figures, read from the product's record and notes, are 56 made ready and none short for the 117, and 104 made ready
/// and 9 short for the 440, the same orders as Contrast's plan; receiving neither changes nothing; the product
/// recommends the 117.
Method TestCreatePollComplete()
{
	If '..Ready() Quit
	Set answer = ..Start($ListBuild(..#TODAY, ..#LATE), 1, .status)
	If '$$$AssertEquals(status, 202, "the start answers 202") Quit
	Do $$$AssertEquals(answer.state, "requested", "the run is requested")
	Do $$$AssertEquals(answer.run.productStatus, "", "the product has not been read yet")
	Set done = ..UntilFinal(.seconds)
	If '$$$AssertEquals(done.state, "complete", "the run completes within "_..#WAIT_" s (it took "_seconds_" s)") Quit
	Set run = done.run
	Do $$$AssertEquals(run.productStatus, "Complete", "the product's own status")
	Do $$$AssertEquals(run.rows.%Size(), 3, "a row per delivery and one for neither")
	Set today = run.rows.%Get(0), late = run.rows.%Get(1), neither = run.rows.%Get(2)
	Do $$$AssertEquals(today.role_" "_today.shipmentId, "receive "_..#TODAY, "the 117 first, as sent")
	Do $$$AssertEquals(late.role_" "_late.shipmentId, "receive "_..#LATE, "the 440 second")
	Do $$$AssertEquals(neither.role_" "_neither.%GetTypeOf("shipmentId"), "neither null", "neither last")
	Do $$$AssertEquals(today.run.ordersMadeReady_" "_today.run.readyOrdersMadeShort, "56 0", "the 117 in the run: 56 made ready, none short")
	Do $$$AssertEquals(today.contrast.ordersMadeReady_" "_today.contrast.readyOrdersMadeShort, "56 0", "the 117 in Contrast's plan")
	Do $$$AssertEquals(late.run.ordersMadeReady_" "_late.run.readyOrdersMadeShort, "104 9", "the 440 in the run: 104 made ready, 9 short")
	Do $$$AssertEquals(late.contrast.ordersMadeReady_" "_late.contrast.readyOrdersMadeShort, "104 9", "the 440 in Contrast's plan")
	Do $$$AssertEquals(late.run.madeShortOrderIds.%ToJSON(), late.contrast.madeShortOrderIds.%ToJSON(), "the run noted the same 9 orders, in the same order")
	Do $$$AssertEquals(late.run.madeReadyOrderIds.%Size(), 104, "and the 104 made ready")
	Do $$$AssertEquals(neither.run.ordersMadeReady_" "_neither.run.readyOrdersMadeShort, "0 0", "receiving neither changes nothing")
	Do $$$AssertEquals(today.agreement_" "_late.agreement_" "_neither.agreement, "same_orders same_orders same_orders", "every row has the same orders")
	Do $$$AssertEquals(run.agreement, "same_orders", "so has the run")
	Do $$$AssertTrue(run.orderIdsCompared, "order ids were compared")
	Do $$$AssertEquals(run.recommendedShipmentId, ..#TODAY, "the product recommends the 117")
	Do $$$AssertEquals(late.received.%Size(), 3, "the 440 received three lots, one per ingredient")
	Do $$$AssertEquals($Extract(today.received.%Get(0).lotUid, 1, 4)_" "_today.received.%Get(0).quantity, "sam- 117", "the 117's lot as the run noted it")
	Set row = ##class(Contrast.Data.ScenarioRun).KeyIdxOpen(run.runId)
	Do $$$AssertTrue($IsObject(row) && (row.holdSnapshotId = neither.snapshotId), "the snapshot that receives nothing is kept for the clean-up")
}

/// The start's 202 and the read's 200 have the same shape: the same members in the same order, at the top, in the run
/// and in each row.
Method TestPostAnswerIsAnswerShape()
{
	If '..Ready() Quit
	Set posted = ..Start($ListBuild(..#TODAY, ..#LATE), 2, .status)
	If '$$$AssertEquals(status, 202, "the start answers 202") Quit
	Set read = ..Latest(.status)
	If '$$$AssertEquals(status, 200, "the read answers 200") Quit
	Do $$$AssertEquals(..Keys(posted), ..Keys(read), "the same members at the top")
	Do $$$AssertEquals(..Keys(posted), "context,state,stale,staleReason,untouched,canStart,cannotStart,productAnswered,run,baseRun", "the members of ScoRunAnswer")
	Do $$$AssertEquals(..Keys(posted.run), ..Keys(read.run), "the same members in the run")
	Do $$$AssertEquals(..Keys(posted.run), "runId,productRunUid,templateName,kind,state,productStatus,requestedAt,startedAt,endedAt,readAt,elapsedSeconds,generation,planId,failure,rows,agreement,recommendedShipmentId,orderIdsCompared", "the members of ScoRun")
	Do $$$AssertEquals(..Keys(posted.run.rows.%Get(0)), "role,shipmentId,snapshotId,failure,received,run,contrast,agreement,difference", "the members of a row")
	Do $$$AssertEquals(posted.run.runId, read.run.runId, "the same run")
	Do $$$AssertEquals(posted.run.rows.%Get(0).contrast.ordersMadeReady, 56, "Contrast's own figures are there from the start")
	Do ..UntilFinal()
}

/// The same start sent again with the same key gets the first answer back and starts no second run.
Method TestIdempotentReplay()
{
	If '..Ready() Quit
	Set first = ..Start($ListBuild(..#TODAY), 3, .status)
	If '$$$AssertEquals(status, 202, "the start answers 202") Quit
	Set again = ..Start($ListBuild(..#TODAY), 3, .status2)
	Do $$$AssertEquals(status2, 202, "sent again with its key, it answers 202")
	Do $$$AssertEquals(again.run.runId, first.run.runId, "with the first run")
	Do $$$AssertEquals(..Rows("own"), 1, "one run was written")
	Do ..UntilFinal()
}

/// While a run of the workspace is going, a second start answers 409 run_active naming it.
Method TestOneActivePerWorkspace()
{
	If '..Ready() Quit
	Set first = ..Start($ListBuild(..#TODAY), 4, .status)
	If '$$$AssertEquals(status, 202, "the start answers 202") Quit
	Set second = ..Start($ListBuild(..#LATE), 5, .status2)
	Do $$$AssertEquals(status2, 409, "a second start answers 409")
	Do $$$AssertEquals(second.code, "run_active", "run_active")
	Do $$$AssertEquals(second.details.runId, first.run.runId, "naming the run still going")
	Do $$$AssertEquals(second.message, "A run for this workspace is still going; its result will show here.", "in the person's words")
	Set read = ..Latest()
	Do $$$AssertEquals(read.canStart_" "_read.cannotStart, "0 active", "the read says a run is still going")
	Do ..UntilFinal()
}

/// On the demo a visitor's workspace may start CONTRAST_MAX_SCO_RUNS_PER_GENERATION runs in a generation: at that
/// count the limit refuses with quota_exceeded, limit runs, and the read says quota; below it the limit lets one more
/// through. Own runs of the current generation count, and no others.
Method TestQuotaRuns()
{
	Set ws = "v-testscoquota-friday"
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
	Do ##class(Contrast.Test.API).MakeWorkspace(ws, 2, 0)
	Try {
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DEMO", "1")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_SCO_RUNS_PER_GENERATION", "2")
		Do ..Plant(ws, 2, "complete")
		Do ..Plant(ws, 1, "complete")
		Set sc = ..TakeQuota(ws)
		Do $$$AssertStatusOK(sc, "one own run of this generation: one more may start")
		Do ..Plant(ws, 2, "failed")
		Set sc = ..TakeQuota(ws)
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details), "quota_exceeded", "two own runs of this generation: quota_exceeded")
		Do $$$AssertEquals($Get(details).limit_" "_$Get(details).value, "runs 2", "the limit runs and its value")
		Do $$$AssertEquals(##class(Contrast.API.Errors).QuotaSentence({"limit": "runs"}), "This workspace has started all the runs it may; reset the workspace to start again.", "the refusal's sentence")
		Set context = ##class(Contrast.Workspace).Context(ws)
		Do $$$AssertEquals(##class(Contrast.SAM.Runs).CannotStart({"workspaceId": (ws)}, context, 1), "quota", "the read says quota")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DEMO", "0")
		Do $$$AssertStatusOK(..TakeQuota(ws), "on a local install the limit does not apply")
	} Catch ex {
		Do $$$AssertFailure("raised "_ex.DisplayString())
	}
	Do ..Remove(ws)
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
}

/// With CONTRAST_MAX_ACTIVE_SCO_RUNS runs going, a start answers 503 product_busy with the count and the cap, and the
/// read says busy.
Method TestCapBusy()
{
	If '..Ready() Quit
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_ACTIVE_SCO_RUNS", "0")
	Set answer = ..Start($ListBuild(..#TODAY), 6, .status, .resp)
	Do $$$AssertEquals(status, 503, "the start answers 503")
	Do $$$AssertEquals(answer.code, "product_busy", "product_busy")
	Do $$$AssertEquals(answer.details.cap_" "_answer.details.%GetTypeOf("activeRuns"), "0 number", "with the cap and the count")
	Do $$$AssertEquals(answer.message, "Supply Chain Orchestrator is busy; try again in a moment.", "in the person's words")
	Do $$$AssertEquals(resp.GetHeader("Retry-After"), 15, "try again in 15 s")
	Do $$$AssertEquals(..Rows("own"), 0, "no run was written")
	Do $$$AssertEquals(..Latest().cannotStart, "busy", "the read says busy")
}

/// A run made under an earlier plan of the generation (a release publishes a new plan) reads stale, plan_changed.
Method TestStaleAfterRelease()
{
	Set context = ##class(Contrast.Workspace).Context("base")
	Set rowId = ..Plant("base", context.generation, "complete", "pl-"_context.generation_"-0", ..Episode())
	Set read = ..Latest()
	Do $$$AssertEquals(read.run.runId, rowId, "the run is read")
	Do $$$AssertEquals(read.stale_" "_read.staleReason, "1 plan_changed", "stale: made before the current plan")
}

/// A run made under a plan the generation has since replaced by a receipt's (a receipt publishes a new plan too) reads
/// stale the same way, while a run of the current plan does not.
Method TestStaleAfterReceipt()
{
	Set context = ##class(Contrast.Workspace).Context("base")
	Set rowId = ..Plant("base", context.generation, "complete", context.planId, ..Episode())
	Do $$$AssertEquals(..Latest().stale, 0, "a run of the current plan is not stale")
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.ScenarioRun SET planId = ? WHERE id = ?", context.planId_"-receipt", rowId)
	Set read = ..Latest()
	Do $$$AssertEquals(read.stale_" "_read.staleReason, "1 plan_changed", "made under a replaced plan: stale")
}

/// With no run in the current generation, the newest run of the same part in an earlier generation is read, stale
/// with reason reset.
Method TestStaleAfterReset()
{
	Set context = ##class(Contrast.Workspace).Context("base"), earlier = context.generation - 1
	Set rowId = ..Plant("base", earlier, "complete", "pl-"_earlier_"-1", "se-"_earlier_"-PART001-1")
	Set read = ..Latest()
	Do $$$AssertEquals(read.run.runId, rowId, "the earlier generation's run is read")
	Do $$$AssertEquals(read.stale_" "_read.staleReason, "1 reset", "stale: made before the reset")
	Do $$$AssertEquals(read.state, "complete", "in its own state")
}

/// A reset of the workspace (<code>POST /workspace/reset</code>, for real) retires the old generation's runs still
/// going (reset) and leaves its finished ones as they are; the read then gives the old generation's newest run, stale
/// with reason reset. A purge retires a workspace's runs as expired and notes them for the clean-up before its rows go.
Method TestResetRetiresActive()
{
	Set context = ##class(Contrast.Workspace).Context("base"), generation = context.generation
	Set going = ..Plant("base", generation, "running", context.planId, ..Episode())
	Set done = ..Plant("base", generation, "complete", context.planId, ..Episode())
	Set answer = ..Call("POST", "/workspace/reset", "{}", ##class(Contrast.Test.API).Change(##class(Contrast.Test.API).Key(..KeyBase + 20), "application/json", generation), .status)
	If '$$$AssertEquals(status, 200, "the reset answers 200") Quit
	Do $$$AssertEquals(answer.context.generation, generation + 1, "the workspace is in its next generation")
	Do $$$AssertEquals(..State(going)_" "_..Column(going, "failureCode"), "retired reset", "the run still going is retired, reset")
	Do $$$AssertEquals(..State(done), "complete", "a finished run stays")
	Set read = ..Latest()
	Do $$$AssertEquals(read.run.runId, done, "the read gives the old generation's newest run")
	Do $$$AssertEquals(read.stale_" "_read.staleReason, "1 reset", "stale: made before the reset")

	Set other = ..Plant("base", 91, "running"), kept = ..Plant("base", 91, "complete")
	Do ##class(Contrast.SAM.Runs).Retire("base", 91, "expired")
	Do $$$AssertEquals(..State(other)_" "_..Column(other, "failureCode"), "retired expired", "a purge retires them as expired")
	Do $$$AssertEquals(..State(kept), "complete", "and leaves a finished one")
	Do $$$AssertTrue($Data(^Contrast.ScoClean(..Column(kept, "productRunUid"))), "and notes the workspace's runs for the clean-up before its rows go")
	For id = going, done, other, kept { Kill ^Contrast.ScoClean(..Column(id, "productRunUid")) }
}

/// A run of another workspace for the same shortage is never read by this one.
Method TestOtherWorkspaceCannotRead()
{
	Set context = ##class(Contrast.Workspace).Context("base")
	Set rowId = ..Plant("v-testscoother-friday", context.generation, "complete", context.planId, ..Episode())
	Set read = ..Latest()
	Do $$$AssertEquals(read.state, "idle", "the base workspace has no run of its own")
	Do $$$AssertEquals(read.%GetTypeOf("run"), "null", "and the other workspace's run is not given")
	Do ..Remove("v-testscoother-friday")
}

/// A run still going after CONTRAST_SCO_RUN_TIMEOUT_SECONDS fails with timeout, without a read of the product.
Method TestTimeoutFails()
{
	Set context = ##class(Contrast.Workspace).Context("base")
	Set rowId = ..Plant("base", context.generation, "queued", context.planId, ..Episode())
	Set old = $ZDateTime($ZTimeStamp - 1, 3, 1, 0)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.ScenarioRun SET requestedAt = ? WHERE id = ?", old, rowId)
	Set read = ..Latest()
	Do $$$AssertEquals(read.state, "failed", "the run has failed")
	Do $$$AssertEquals(read.run.failure.code, "timeout", "timeout")
	Do $$$AssertNotEquals(..Column(rowId, "lastReadAt"), "", "the product was read before the run was failed")
	// A run the product was never asked for is failed without a read.
	Do ..Forget()
	Set rowId = ..Plant("base", context.generation, "requested", context.planId, ..Episode())
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.ScenarioRun SET requestedAt = ? WHERE id = ?", old, rowId)
	Set read = ..Latest()
	Do $$$AssertEquals(read.state_" "_read.run.failure.code, "failed timeout", "a requested run times out")
	Do $$$AssertEquals(..Column(rowId, "lastReadAt"), "", "without a read")
}

/// A real run that nobody reads until its time is up is taken as the product holds it: complete, with its figures,
/// never failed for the time. The product's record is read here directly until it says Complete, the row left unread;
/// then the timeout is set to one second and the route reads the run.
Method TestCompleteReadAfterTimeout()
{
	If '..Ready() Quit
	Set answer = ..Start($ListBuild(..#TODAY, ..#LATE), 1, .status)
	If '$$$AssertEquals(status, 202, "the start answers 202") Quit
	Set rowId = answer.run.runId, until = $ZHorolog + ..#WAIT, done = 0
	While 'done && ($ZHorolog < until) {
		Hang 1
		If ..State(rowId) '= "queued" Continue
		Kill record
		Do ##class(Contrast.Product.Scenario).ReadRun(..Column(rowId, "productRunUid"), ..#CID, .httpStatus, .message, .record, 2)
		Set done = $IsObject($Get(record)) && (record.%Get("status") = "Complete")
	}
	If '$$$AssertTrue(done, "the product completed the run") Quit
	Do $$$AssertEquals(..Column(rowId, "lastReadAt"), "", "the row was not read meanwhile")
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_SCO_RUN_TIMEOUT_SECONDS", "1")
	Set read = ..Latest()
	Do $$$AssertEquals(read.state_" "_read.run.productStatus, "complete Complete", "the run is complete, as the product holds it")
	Do $$$AssertEquals(read.run.%GetTypeOf("failure"), "null", "with no failure")
	Do $$$AssertEquals(read.run.rows.%Get(0).run.ordersMadeReady_" "_read.run.rows.%Get(1).run.readyOrdersMadeShort, "56 9", "and the figures the product stored")
}

/// When the product does not answer, the read still answers within 2.5 seconds, with productAnswered false and the
/// run as last stored. For the time of the test the product's address names a server that takes the connection and
/// never answers.
Method TestGetWaitsAtMostTwoSeconds()
{
	Set context = ##class(Contrast.Workspace).Context("base")
	Set rowId = ..Plant("base", context.generation, "running", context.planId, ..Episode())
	// Asked five seconds ago and never read: the read goes to the product.
	Set ts = $ZTimeStamp, before = $ZDateTime((+ts)_","_($Piece(ts, ",", 2) - 5), 3, 1, 0)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.ScenarioRun SET requestedAt = ? WHERE id = ?", before, rowId)
	Set port = 47000 + ($Job # 1000)
	Job ##class(Contrast.Test.ScoRuns).Silent(port, 8)::5
	If '$$$AssertTrue($Test, "the silent server started") Quit
	Hang 0.5
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_PRODUCT_API_BASE", "http://127.0.0.1:"_port_"/api/SC")
	Set started = $ZHorolog
	Set read = ..Latest(.status)
	Set took = $ZHorolog - started
	Do ##class(Contrast.Test.API).RestoreSettings(..Saved)
	Do $$$AssertEquals(status, 200, "the read answers 200")
	Do $$$AssertTrue(took < 2.5, "within 2.5 s ("_$FNumber(took, "", 2)_" s)")
	Do $$$AssertEquals(read.productAnswered, 0, "productAnswered is false")
	Do $$$AssertEquals(read.state_" "_read.run.productStatus, "running ", "the run stands as stored")
}

/// When the job that asks the product cannot start, the start's answer already says failed, start_refused.
Method TestSpawnFailureMarksFailed()
{
	If '..Ready() Quit
	If '..HooksOn() Quit
	Set ^Contrast.Test("scoRuns", "refuseJob") = 1
	Set answer = ..Start($ListBuild(..#TODAY), 7, .status)
	Do $$$AssertEquals(status, 202, "the start answers 202")
	Do $$$AssertEquals(answer.state, "failed", "the run is failed at once")
	Do $$$AssertEquals(answer.run.failure.code, "start_refused", "start_refused")
	Do $$$AssertEquals(..State(answer.run.runId), "failed", "on its row too")
}

/// Whatever the start job meets, its row does not stay requested: a throw marks it failed, start_refused.
Method TestStartJobCatchMarksFailed()
{
	If '..HooksOn() Quit
	Set context = ##class(Contrast.Workspace).Context("base")
	Set rowId = ..Plant("base", context.generation, "requested", context.planId, ..Episode())
	Set ^Contrast.Test("scoRuns", "throw") = 1
	Do ##class(Contrast.SAM.Runs).StartJob(rowId)
	Do $$$AssertEquals(..State(rowId)_" "_..Column(rowId, "failureCode"), "failed start_refused", "the row is failed, start_refused")
	Do $$$AssertEquals($TLevel, 0, "and no transaction is left open")
}

/// A record that says Complete with no option is a failed run, no_option, never a run that changes nothing.
Method TestEmptyReportFails()
{
	Set context = ##class(Contrast.Workspace).Context("base")
	Set rowId = ..Plant("base", context.generation, "running", context.planId, ..Episode())
	Do $$$AssertStatusOK(##class(Contrast.SAM.Runs).Take(rowId, {"status": "Complete", "contextId": "X", "report": []}), "the record is taken")
	Do $$$AssertEquals(..State(rowId)_" "_..Column(rowId, "failureCode"), "failed no_option", "failed, no_option")
	Do $$$AssertEquals(..Latest().run.failure.code, "no_option", "as the read gives it")
	Set rowId = ..Plant("base", context.generation, "running", context.planId, ..Episode())
	Do ##class(Contrast.SAM.Runs).Take(rowId, {"status": "Error"})
	Do $$$AssertEquals(..State(rowId)_" "_..Column(rowId, "failureCode"), "failed product_failed", "any other status the product gives: product_failed")
}

/// A report with the 117's option and the option of neither but none for the 440 makes a complete run whose 440 row
/// failed: no_option, or multi_part while runs try deliveries of one ingredient (the 440 carries three).
Method TestMissingOptionRowFailed()
{
	Set context = ##class(Contrast.Workspace).Context("base")
	Set rowId = ..Plant("base", context.generation, "running", context.planId, ..Episode())
	Set record = {"status": "Complete", "contextId": "TEST-NO-CONTEXT", "recommendation": "S-HOLD", "report": [
		{"snapshotId": "S-TODAY", "transformationRuleName": ("ContrastReceive ( shipmentId : "_..#TODAY_" )"), "optionNumber": 1, "impactResultItems": [{"impactName": "ContrastOrdersMadeReady", "impactResult": "56"}, {"impactName": "ContrastReadyOrdersMadeShort", "impactResult": "0"}]},
		{"snapshotId": "S-HOLD", "transformationRuleName": "ContrastHold", "optionNumber": 2, "impactResultItems": [{"impactName": "ContrastOrdersMadeReady", "impactResult": "0"}, {"impactName": "ContrastReadyOrdersMadeShort", "impactResult": "0"}]}]}
	Do $$$AssertStatusOK(##class(Contrast.SAM.Runs).Take(rowId, record), "the record is taken")
	Do $$$AssertEquals(..State(rowId), "complete", "the run is complete")
	Set run = ..Latest().run
	Set late = run.rows.%Get(1)
	Do $$$AssertEquals(late.shipmentId_" "_late.%GetTypeOf("run")_" "_late.failure.code, ..#LATE_" null no_option", "the 440's row failed: no_option")
	Do $$$AssertEquals(run.rows.%Get(0).run.ordersMadeReady, 56, "the 117's row has its figures")
	Do $$$AssertEquals(run.rows.%Get(0).agreement, "same_counts", "with no notes, the counts are compared")
	Do $$$AssertEquals(run.%GetTypeOf("recommendedShipmentId")_" "_run.rows.%Get(2).run.recommended, "null 1", "the recommended option is neither")
	Do $$$AssertEquals(run.orderIdsCompared, 0, "order ids were not compared")
	Do $$$AssertEquals(run.%GetTypeOf("agreement"), "null", "with a delivery not tried, the run as a whole is not said to agree")
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_SCO_SINGLE_PART", "1")
	Do $$$AssertEquals(..Latest().run.rows.%Get(1).failure.code, "multi_part", "multi_part while runs try deliveries of one ingredient")
}

/// A real run of one delivery has two rows: the delivery and neither.
Method TestOneShipmentTwoRows()
{
	If '..Ready() Quit
	Set answer = ..Start($ListBuild(..#TODAY), 8, .status)
	If '$$$AssertEquals(status, 202, "the start answers 202") Quit
	Do $$$AssertEquals(answer.run.rows.%Size(), 2, "two rows from the start")
	Set done = ..UntilFinal(.seconds)
	If '$$$AssertEquals(done.state, "complete", "the run completes ("_seconds_" s)") Quit
	Set rows = done.run.rows
	Do $$$AssertEquals(rows.%Size(), 2, "two rows")
	Do $$$AssertEquals(rows.%Get(0).role_" "_rows.%Get(1).role, "receive neither", "the delivery, then neither")
	Do $$$AssertEquals(rows.%Get(0).run.ordersMadeReady_" "_rows.%Get(0).agreement, "56 same_orders", "the 117 alone: 56, the same orders")
	Do $$$AssertEquals(done.run.recommendedShipmentId, ..#TODAY, "recommended: the 117")
}

/// A base run made for the untouched snapshot (<method>Contrast.SAM.Runs.MakeBaseRun</method>, for real) is offered to
/// a workspace that has changed nothing and has no run of its own: the read is idle, with the base run complete beside
/// Contrast's own figures, 56 made ready for the 117 and 104 made ready and 9 short for the 440.
Method TestBaseRunOfferedUntouched()
{
	If '..Ready() Quit
	Set rowId = ..BaseRun(.seconds)
	If '$$$AssertTrue(rowId '= "", "a base run of the candy canes was made") Quit
	If '$$$AssertEquals(..State(rowId), "complete", "and completed ("_seconds_" s)") Quit
	Set read = ..Latest()
	Do $$$AssertEquals(read.state_" "_read.%GetTypeOf("run")_" "_read.untouched, "idle null 1", "no run of the workspace's own; it has changed nothing")
	If '$$$AssertTrue($IsObject(read.baseRun), "the base run is offered") Quit
	Set base = read.baseRun
	Do $$$AssertEquals(base.kind_" "_base.state_" "_base.runId, "base complete "_rowId, "the base run, complete")
	Set today = base.rows.%Get(0), late = base.rows.%Get(1)
	Do $$$AssertEquals(today.shipmentId_" "_late.shipmentId, ..#TODAY_" "_..#LATE, "the two deliveries of the table, in its order")
	Do $$$AssertEquals(today.run.ordersMadeReady_" "_late.run.ordersMadeReady_" "_late.run.readyOrdersMadeShort, "56 104 9", "its figures")
	Do $$$AssertEquals(base.agreement, "same_orders", "the same orders as Contrast's plan")
}

/// A workspace that has changed something (its revision moved, as a release or a receipt moves it) is not offered the
/// base run.
Method TestBaseRunNotOfferedAfterRelease()
{
	If '..Ready() Quit
	Set rowId = ..BaseRun()
	If '$$$AssertEquals(..State(rowId), "complete", "a base run completed") Quit
	Do $$$AssertTrue($IsObject(..Latest().baseRun), "it is offered while the workspace is untouched")
	Set revision = ##class(Contrast.Workspace).Context("base").revision
	Do ##class(Contrast.Test.API).SetRevision("base", revision + 1)
	Try {
		Set read = ..Latest()
		Do $$$AssertEquals(read.untouched_" "_read.%GetTypeOf("baseRun"), "0 null", "once it has changed something, it is not offered")
	} Catch ex {
		Do $$$AssertFailure("raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).SetRevision("base", revision)
}

/// With runs switched off, the read answers state off and the start 503 not_ready naming scenario_template.
Method TestOffAnswersOff()
{
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_SCO_RUNS", "0")
	Set read = ..Latest(.status)
	Do $$$AssertEquals(status, 200, "the read answers 200")
	Do $$$AssertEquals(read.state_" "_read.canStart_" "_read.cannotStart_" "_read.%GetTypeOf("run"), "off 0 off null", "state off, nothing to start, no run")
	Set answer = ..Start($ListBuild(..#TODAY), 9, .status)
	Do $$$AssertEquals(status, 503, "the start answers 503")
	Do $$$AssertEquals(answer.code_" "_answer.details.failedChecks.%ToJSON(), "not_ready [""scenario_template""]", "not_ready, scenario_template")
	Do $$$AssertEquals(..Rows("own"), 0, "no run was written")
}

/// A stored result whose 440 noted one order other than Contrast's plan: that row differs (orders), naming the first
/// order of Contrast's plan the run does not hold, and so does the run.
Method TestDiffersFirstOrder()
{
	Set context = ##class(Contrast.Workspace).Context("base")
	Set today = ##class(Contrast.Engine).Effect("base", context.generation, ..#TODAY)
	Set late = ##class(Contrast.Engine).Effect("base", context.generation, ..#LATE)
	Set lost = late.lost, changed = lost.%Get(3).orderId
	Set ids = []
	For i = 0:1:lost.%Size() - 1 { Do ids.%Push($Select(i = 3: "00000000-0000-4000-8000-000000000000", 1: lost.%Get(i).orderId)) }
	Set result = [(..Option("S-TODAY", ..#TODAY, today, today.lost)), (..Option("S-LATE", ..#LATE, late, ids)), (..Option("S-HOLD", "", "", []))]
	Set rowId = ..Plant("base", context.generation, "complete", context.planId, ..Episode(), result)
	Set run = ..Latest().run
	Set row = run.rows.%Get(1)
	Do $$$AssertEquals(row.agreement, "differs", "the 440's row differs")
	Do $$$AssertEquals(row.difference.code, "orders", "by its orders, the counts agreeing")
	Do $$$AssertEquals(row.difference.firstOrderId, changed, "the first order that differs is Contrast's fourth made short")
	Do $$$AssertEquals(run.rows.%Get(0).agreement, "same_orders", "the 117's row agrees")
	Do $$$AssertEquals(run.agreement, "differs", "so the run differs")
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.ScenarioRun WHERE id = ?", rowId)
	Set late2 = {}.%FromJSON(late.%ToJSON())
	Do late2.%Set("ordersLost", 8, "number")
	Set result = [(..Option("S-TODAY", ..#TODAY, today, today.lost)), (..Option("S-LATE", ..#LATE, late2, lost)), (..Option("S-HOLD", "", "", []))]
	Do ..Plant("base", context.generation, "complete", context.planId, ..Episode(), result)
	Set row = ..Latest().run.rows.%Get(1)
	Do $$$AssertEquals(row.agreement_" "_row.difference.code, "differs counts", "a count that differs: counts")
}

/// A new run of the workspace's shortage cleans its earlier run in the product first: the earlier run is resolved
/// with its snapshot that receives nothing and gets cleanedAt; the product's record of it then says Resolved.
Method TestCleanOnNewRun()
{
	If '..Ready() Quit
	Set first = ..Start($ListBuild(..#TODAY), 10, .status)
	If '$$$AssertEquals(status, 202, "the first start answers 202") Quit
	Set done = ..UntilFinal()
	If '$$$AssertEquals(done.state, "complete", "the first run completes") Quit
	Set firstId = first.run.runId
	Do $$$AssertEquals(..Column(firstId, "cleanedAt"), "", "it is not cleaned yet")
	Set second = ..Start($ListBuild(..#TODAY), 11, .status)
	If '$$$AssertEquals(status, 202, "the second start answers 202") Quit
	Set done = ..UntilFinal()
	Do $$$AssertEquals(done.run.runId, second.run.runId, "the second run is the one read")
	Do $$$AssertTrue(..Column(firstId, "cleanedAt") '= "", "the first run was cleaned before the second was asked for")
	Set sc = ##class(Contrast.Product.Scenario).ReadRun(..Column(firstId, "productRunUid"), ..#CID, .httpStatus, .message, .record, 5)
	Do $$$AssertEquals($Get(httpStatus)_" "_$Select($IsObject($Get(record)): record.status, 1: ""), "200 Resolved", "the product holds the first run as Resolved")
}

/// The housekeeping pass's work on runs (<method>Contrast.SAM.Runs.Sweep</method>), on a real run: it reads a run
/// nobody reads and moves it to complete, and once the run belongs to an ended generation it hands its snapshots back
/// to the product, which then holds the run as Resolved.
Method TestSweepAdvancesAndCleans()
{
	If '..Ready() Quit
	Set answer = ..Start($ListBuild(..#TODAY), 12, .status)
	If '$$$AssertEquals(status, 202, "the start answers 202") Quit
	Set rowId = answer.run.runId, started = $ZHorolog
	While ##class(Contrast.SAM.Runs).IsActive(..State(rowId)) && (($ZHorolog - started) < ..#WAIT) {
		Hang 1
		Do ##class(Contrast.SAM.Runs).Sweep()
	}
	If '$$$AssertEquals(..State(rowId), "complete", "the pass alone moves the run to complete") Quit
	Do ##class(Contrast.SAM.Runs).Sweep()
	Do $$$AssertEquals(..Column(rowId, "cleanedAt"), "", "a complete run of the current generation is kept")
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.ScenarioRun SET generation = generation - 1 WHERE id = ?", rowId)
	Do ##class(Contrast.SAM.Runs).Sweep()
	Do $$$AssertTrue(..Column(rowId, "cleanedAt") '= "", "once its generation has ended, the pass cleans it")
	// The product marks the run resolved by its own call action, a moment after it answers.
	Set until = $ZHorolog + 15, held = ""
	While (held '= "200 Resolved") && ($ZHorolog < until) {
		Kill record
		Set sc = ##class(Contrast.Product.Scenario).ReadRun(..Column(rowId, "productRunUid"), ..#CID, .httpStatus, .message, .record, 5)
		Set held = $Get(httpStatus)_" "_$Select($IsObject($Get(record)): record.status, 1: "")
		If held '= "200 Resolved" Hang 1
	}
	Do $$$AssertEquals(held, "200 Resolved", "the product holds it as Resolved")
}

// ---------------------------------------------------------------- helpers

/// Makes the base runs for real, with this class's correlation id, and waits for the candy canes' to end; returns its
/// id ("" when none was made), with the seconds waited in <var>seconds</var>.
Method BaseRun(Output seconds As %Integer) As %String
{
	Set started = $ZHorolog
	Do $$$AssertStatusOK(##class(Contrast.SAM.Runs).MakeBaseRun(..#CID), "the base runs are made")
	Set rowId = ..Value("SELECT id FROM Contrast_Data.ScenarioRun WHERE workspaceId = 'base' AND kind = 'base' AND partId = 'PART001' AND correlationId = ? ORDER BY requestedAt DESC, %ID DESC", ..#CID)
	While (rowId '= "") && ##class(Contrast.SAM.Runs).IsActive(..State(rowId)) && (($ZHorolog - started) < ..#WAIT) {
		Hang 1
		Do ##class(Contrast.SAM.Runs).Advance(rowId, 2)
	}
	Set seconds = ($ZHorolog - started) \ 1
	Quit rowId
}

/// Whether runs are on, so the tests that start real runs can run; otherwise it fails, naming why.
Method Ready() As %Boolean
{
	Quit $$$AssertTrue(##class(Contrast.SAM.Runs).Enabled(), "runs are on: the template is installed and verified ("_$Get(^Contrast.Config("scoTemplate"))_")")
}

/// Whether the test hooks are on (CONTRAST_TEST_MODE 1); otherwise it fails, naming why.
Method HooksOn() As %Boolean
{
	Quit $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test hooks are on")
}

/// Calls <code>POST /shortages/{episodeId}/sco-runs</code> for the base workspace's candy-cane shortage with the
/// shipments of <var>ids</var> and idempotency key number <var>key</var>; returns the parsed answer.
Method Start(ids As %List, key As %Integer, Output status As %Integer, Output resp As %CSP.Response) As %DynamicObject
{
	Set body = {"shipmentIds": []}
	For i = 1:1:$ListLength(ids) { Do body.shipmentIds.%Push($List(ids, i)) }
	Quit ..Call("POST", "/shortages/"_..Episode()_"/sco-runs", body.%ToJSON(), ##class(Contrast.Test.API).Change(##class(Contrast.Test.API).Key(..KeyBase + key), "application/json"), .status, .resp)
}

/// Calls <code>GET /shortages/{episodeId}/sco-runs/latest</code> for the base workspace's candy-cane shortage.
Method Latest(Output status As %Integer) As %DynamicObject
{
	Quit ..Call("GET", "/shortages/"_..Episode()_"/sco-runs/latest", "", "", .status)
}

/// One request to the API's dispatcher, in this process, as a browser of a local install sends it.
ClassMethod Call(method As %String, path As %String, text As %String, headers As %List, Output status As %Integer, Output resp As %CSP.Response) As %DynamicObject
{
	New %request, %response, %session
	Do ##class(Contrast.Test.API).Prepare(method, "/contrast/api/v1"_path, "", headers, text)
	Do ##class(Contrast.Test.API).Begin(.io, .file)
	Try {
		Do ##class(Contrast.API.Dispatch).OnPreDispatch(path, method, .continue)
	} Catch ex {
		Set failure = ex.DisplayString()
	}
	Set out = ##class(Contrast.Test.API).End(io, file)
	If $Data(failure) Write !, "the dispatcher raised ", failure, !
	Set status = +%response.Status, resp = %response
	Kill ^||Contrast.Request
	Quit ##class(Contrast.Test.API).Parse(out)
}

/// Reads the run back every second until it is final or <parameter>WAIT</parameter> seconds have passed; returns the
/// last answer, with the seconds waited in <var>seconds</var>.
Method UntilFinal(Output seconds As %Integer) As %DynamicObject
{
	Set started = $ZHorolog, answer = ""
	For {
		Set answer = ..Latest()
		If '$IsObject(answer) || '$IsObject(answer.run) Quit
		If '##class(Contrast.SAM.Runs).IsActive(answer.run.state) Quit
		If ($ZHorolog - started) > ..#WAIT Quit
		Hang 1
	}
	Set seconds = ($ZHorolog - started) \ 1
	Quit answer
}

/// The base workspace's shortage episode of the candy canes in its current generation.
ClassMethod Episode() As %String
{
	Set generation = ##class(Contrast.Data.Workspace).KeyIdxOpen("base").generation
	Quit ..Value("SELECT id FROM Contrast_Data.ShortageEpisode WHERE workspaceId = 'base' AND generation = ? AND partId = 'PART001'", generation)
}

/// Writes a run's row for a test, in state <var>state</var>, with the stored <var>result</var> when given; returns its
/// id. The run names the 117 and the 440 and a product uid no run of the product has.
ClassMethod Plant(workspaceId As %String, generation As %Integer, state As %String, planId As %String = "pl-1-1", episodeId As %String = "", result As %DynamicArray = "") As %String
{
	Set row = ##class(Contrast.Data.ScenarioRun).%New()
	Set row.id = "sr-"_generation_"-"_$ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(6)), "L")
	Set row.workspaceId = workspaceId, row.generation = generation
	Set row.episodeId = $Select(episodeId '= "": episodeId, 1: "se-"_generation_"-PART001-1"), row.partId = "PART001"
	Set row.kind = "own", row.planId = planId, row.inputDigest = $Translate($Justify("", 64), " ", "0")
	Set row.shipmentIds = ..#TODAY_","_..#LATE
	Set row.productRunUid = "TEST-"_$ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(12)), "U")
	Set row.state = state, row.requestedAt = $ZDateTime($ZTimeStamp, 3, 1, 0), row.correlationId = ..#CID
	If (state = "failed") || (state = "retired") Set row.failureCode = "product_failed", row.failureText = "test"
	If $IsObject(result) {
		Do row.result.Write(result.%ToJSON())
		Set row.holdSnapshotId = "S-HOLD"
	}
	$$$ThrowOnError(row.%Save())
	Quit row.id
}

/// A stored option as <method>Contrast.SAM.Runs.FromProduct</method> writes it, from Contrast's effect
/// <var>effect</var> ("" for neither) with <var>shortIds</var> the order ids noted made short (an array of ids, or of
/// the effect's lost orders).
ClassMethod Option(snapshotId As %String, shipmentId As %String, effect, shortIds As %DynamicArray) As %DynamicObject
{
	Set option = {"snapshotId": (snapshotId), "rule": ($Select(shipmentId = "": "ContrastHold", 1: "ContrastReceive"))}
	Do option.%Set("shipmentId", shipmentId, $Select(shipmentId = "": "null", 1: "string"))
	Do option.%Set("ordersMadeReady", $Select($IsObject(effect): +effect.ordersGained, 1: 0), "number")
	Do option.%Set("readyOrdersMadeShort", $Select($IsObject(effect): +effect.ordersLost, 1: 0), "number")
	Do option.%Set("recommended", shipmentId = ..#TODAY, "boolean")
	Do option.%Set("received", [])
	Set ready = [], short = []
	If $IsObject(effect) {
		Set iter = effect.gained.%GetIterator()
		While iter.%GetNext(.key, .order) { Do ready.%Push(order.orderId) }
	}
	Set iter = shortIds.%GetIterator()
	While iter.%GetNext(.key, .id) { Do short.%Push($Select($IsObject(id): id.orderId, 1: id)) }
	Do option.%Set("madeReadyOrderIds", ready), option.%Set("madeShortOrderIds", short)
	Quit option
}

/// Takes the limit runs for workspace <var>ws</var> as the start does: under its lock and inside a transaction, which
/// is rolled back.
ClassMethod TakeQuota(ws As %String) As %Status
{
	If '##class(Contrast.Workspace).Lock(ws) Quit $$$ERROR($$$GeneralError, "the test workspace's lock was not granted")
	TStart
	Set sc = ##class(Contrast.Workspace).Quota({"workspaceId": (ws), "kind": "visitor"}, "runs", $ZDate($ZTimeStamp, 3))
	TRollback 1
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit sc
}

/// A server on <var>port</var> that takes one connection and answers nothing for <var>seconds</var>.
ClassMethod Silent(port As %Integer, seconds As %Integer)
{
	Set device = "|TCP|"_port
	Open device:(:port:"S"):5
	If '$Test Quit
	Use device
	Read text:seconds
	Hang seconds
	Close device
}

/// Every own run of the base workspace, and every row a test wrote or a base run it made, removed; each real run is
/// first cleaned in the product.
ClassMethod Forget()
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.ScenarioRun WHERE correlationId = ? OR (workspaceId = 'base' AND kind = 'own')", ..#CID)
	Set ids = ""
	While rs.%Next() { Set ids = ids_$ListBuild(rs.%GetData(1)) }
	Set p = 0
	While $ListNext(ids, p, rowId) {
		Set row = ##class(Contrast.Data.ScenarioRun).KeyIdxOpen(rowId, 0)
		If $IsObject(row) && ($Extract(row.productRunUid, 1, 5) '= "TEST-") {
			// A real run still going is waited for, so its snapshots can be handed back.
			Set until = $ZHorolog + ..#WAIT
			While ##class(Contrast.SAM.Runs).IsActive(row.state) && ($ZHorolog < until) {
				Hang 1
				Do ##class(Contrast.SAM.Runs).Advance(rowId, 2)
				Set row = ##class(Contrast.Data.ScenarioRun).KeyIdxOpen(rowId, 0)
			}
			Do ##class(Contrast.SAM.Runs).Clean(rowId)
		}
		Kill row
		Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.ScenarioRun WHERE id = ?", rowId)
	}
}

/// Every row of workspace <var>workspaceId</var> removed (a test workspace's).
ClassMethod Remove(workspaceId As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.ScenarioRun WHERE workspaceId = ?", workspaceId)
}

/// The base workspace's runs of kind <var>kind</var>.
ClassMethod Rows(kind As %String) As %Integer
{
	Quit +..Value("SELECT COUNT(*) FROM Contrast_Data.ScenarioRun WHERE workspaceId = 'base' AND kind = ?", kind)
}

ClassMethod State(rowId As %String) As %String
{
	Quit ..Column(rowId, "state")
}

ClassMethod Column(rowId As %String, column As %String) As %String
{
	Quit ..Value("SELECT "_column_" FROM Contrast_Data.ScenarioRun WHERE id = ?", rowId)
}

/// The member names of <var>object</var> in order, as a comma list.
ClassMethod Keys(object As %DynamicObject) As %String
{
	Set out = "", iter = object.%GetIterator()
	While iter.%GetNext(.key) { Set out = out_$Select(out = "": "", 1: ",")_key }
	Quit out
}

ClassMethod Value(sql As %String, args...) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

}
