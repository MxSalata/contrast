/// <p><b>In short.</b> Proves the three hand-offs of a shortage decision against the product itself: the raise, the
/// choice sent to the product and the flag sync. <code>scripts/checks/run.sh</code> runs each test method on the
/// fixture its row of the id table names. It never leaves a pass to the installed worker: the worker's production item
/// is held for the whole class, so each pass is the test's own.</p>
/// Tests of the three hand-offs of a shortage decision: the raise, the choice sent to the product and the flag sync,
/// against the product itself, with the hand-off worker run through its test hook.
/// <p>Needs a fresh instance in F1's state with the issue API's route (<code>CONTRAST_ISSUE_ROUTE=api</code>) and
/// test mode on (<code>CONTRAST_TEST_MODE=1</code>), which serves no sheet evidence and is removed afterwards. The
/// worker's production item is held for the whole class, so each pass is the test's own
/// (<method>Contrast.BS.HandoffWorker.TestRun</method>). The analysis process runs as installed.</p>
/// <p>Each method brings the base workspace's PART001 shortage to the state it needs: a decision issue still raising,
/// one awaiting a decision, or one decided. A fresh decision issue comes from the planning date moved forward a day
/// through the settings hook, once the last one is decided, which is the next day's review. The methods can run in any
/// order and alone. An analysis reaches the product's workflow at its next full minute, so a method waits up to
/// <parameter>ANALYSISWAIT</parameter> seconds for it.</p>
Class Contrast.Test.DecisionHandoffs Extends %UnitTest.TestCase
{

/// The part whose shortage F1 holds.
Parameter PART = "PART001";

/// Seconds a method waits for an analysis to reach the product's workflow.
Parameter ANALYSISWAIT = 150;

/// Seconds a method waits for a choice to be confirmed and the flag synced: past the decision's 60-second deadline, so
/// a choice that misses it is seen failed.
Parameter DECISIONWAIT = 75;

/// The correlation ids of the requests the tests send start with this.
Parameter CIDPREFIX = "c-handoff-test-";

/// A part the product does not hold, for the rows of a test workspace.
Parameter TESTPART = "PARTDT1";

/// 1 when <method>OnBeforeAllTests</method> disabled the worker's production item, so it is enabled again afterwards.
Property WorkerHeld As %Boolean [ InitialExpression = 0 ];

Method OnBeforeAllTests() As %Status
{
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" Quit $$$ERROR($$$GeneralError, "these tests need CONTRAST_TEST_MODE=1")
	If ##class(Contrast.Setup).Setting("CONTRAST_ISSUE_ROUTE") '= "api" Quit $$$ERROR($$$GeneralError, "these tests need CONTRAST_ISSUE_ROUTE=api")
	Set ..WorkerHeld = ##class(Contrast.Test.Worker).HoldWorker()
	Quit $$$OK
}

Method OnAfterAllTests() As %Status
{
	Do ##class(Contrast.Test.Worker).ReleaseWorker(..WorkerHeld)
	Set ..WorkerHeld = 0
	Quit $$$OK
}

/// Each handler's second run finds its work done and writes nothing: the raise reads the issue and sends no create
/// and no analysis; the choice reads the closed issue and sends nothing; the flag sync reads the record and sends no
/// write. Each answers as the first run did, and no audit row is added. The raise's second run comes once the
/// product has moved the issue's analysis on, at most 120 seconds after the first.
Method TestSecondRunFindsWorkDone()
{
	Try {
		Quit:'..ReachAwaiting(.row)
		Set raise = ..HandoffOf(row.id, "decision_issue_raise")
		Quit:'$$$AssertTrue(raise '= "", "the raise of "_row.id_" has a hand-off row")
		Do $$$AssertEquals(..Col(raise, "state"), "delivered", "the raise was delivered")
		// The raise is delivered once the issue has its analysis, which may still be running; while it runs the product
		// answers a read of the issue with 500. So the second run waits for the product to move the analysis on, and its
		// one call is then the read of a settled issue.
		Set waited = $ZHorolog, status = ..Analysed(row.productIssueUid, 120), waited = $ZHorolog - waited \ 1
		Quit:'$$$AssertTrue('..Running(status), "the product's analysis of the issue has moved on ("_status_", after "_waited_" s)")
		Set mark = ..LastLogId(), audits = ..LastAudit()
		Set answer = ..RunAgain(raise, .ref, .message)
		Do $$$AssertEquals(answer, "raised", "the raise run again answers raised ("_message_")")
		Do $$$AssertEquals(ref, row.productIssueUid, "with the same product issue")
		Do $$$AssertEquals(..Calls(mark, ..Col(raise, "correlationId")), "GET "_..IssuePath(row.productIssueUid)_" 200", "and makes one call, the read of its issue")
		Do $$$AssertEquals(..AuditsAfter(audits), "", "and adds no audit row")

		Quit:'..ReachDecided(.row)
		Set complete = ..HandoffOf(row.id, "decision_complete")
		Set sync = ..SyncAfter(row)
		Quit:'$$$AssertTrue((complete '= "") && (sync '= ""), "the decision has its complete and flag sync hand-offs")
		Set mark = ..LastLogId(), audits = ..LastAudit()
		Set answer = ..RunAgain(complete, .ref, .message)
		Do $$$AssertEquals(answer, "done", "the choice run again answers done ("_message_")")
		Do $$$AssertEquals(..Calls(mark, ..Col(complete, "correlationId")), "", "and sends nothing: the decision issue is decided")
		Do $$$AssertEquals(..State(row.id), "decided", "the decision issue stays decided")

		Set mark = ..LastLogId()
		Set answer = ..RunAgain(sync, .ref, .message)
		Do $$$AssertEquals(answer, "done", "the flag sync run again answers done ("_message_")")
		Do $$$AssertEquals(..Calls(mark, ..Col(sync, "correlationId")), "GET "_..RecordPath()_" 200", "and makes one call, the read of the record")
		Do $$$AssertEquals(..AuditsAfter(audits), "", "neither adds an audit row")
	} Catch ex {
		Do $$$AssertFailure("TestSecondRunFindsWorkDone raised "_ex.DisplayString())
	}
}

/// A decision's request writes its info line to the event log, and the hand-off it queued carries the request's
/// correlation id into the product calls, each with an info line of its own in the event log.
Method TestInfoLineReachesEventLog()
{
	Try {
		Quit:'..ReachAwaiting(.row)
		Set mark = ..LastLogId(), cid = ..NewCid()
		Set code = ..Decide(row, ..Key(), cid, .body, .headers)
		Quit:'$$$AssertEquals(code, 202, "the decision is accepted ("_$Select($IsObject(body): body.%ToJSON(), 1: "")_")")
		Set lines = ..Lines(mark, cid, "request")
		Do $$$AssertEquals($ListLength(lines), 1, "one request line with the request's correlation id reaches the event log")
		If $ListLength(lines) Do $$$AssertTrue($List(lines, 1) [ ("POST /contrast/api/v1/shortages/"_row.episodeId_"/decide 202 "), "it names the method, the path and the status ("_$List(lines, 1)_")")
		Quit:'..Deliver(row.id, "decision_complete", ..#DECISIONWAIT)
		Set calls = ..Lines(mark, cid, "product_call")
		Do $$$AssertTrue($ListLength(calls) >= 2, "the hand-off's product calls write info lines with the same correlation id ("_$ListLength(calls)_")")
		Set sent = 0
		For i = 1:1:$ListLength(calls) { If $List(calls, i) [ ("POST "_..BasePath()_"/scbi/v1/completeissueworkflow/"_row.productIssueUid_" 200") Set sent = sent + 1 }
		Do $$$AssertEquals(sent, 1, "one of them is the choice sent to the product")
		Do $$$AssertEquals(..LineLevel(mark, cid, "request"), "info", "the request line is written at level info")
		Do ..Settle(row.id)
	} Catch ex {
		Do $$$AssertFailure("TestInfoLineReachesEventLog raised "_ex.DisplayString())
	}
}

/// After the decision on PART001 the product's issue reads closed with our letter, the decision issue is decided,
/// the record's contrastDecisionRequired reads false and the product holds no open issue for the part.
Method TestFlagClearedAfterDecision()
{
	Try {
		Quit:'..ReachDecided(.row)
		Set sync = ..SyncAfter(row)
		Do $$$AssertEquals(..Col(sync, "state"), "delivered", "the flag sync queued by the decision was delivered")
		Set issue = ..ProductIssue(row.productIssueUid)
		Quit:'$$$AssertTrue($IsObject(issue), "the product's issue is read")
		Do $$$AssertEquals(issue.status, "closed", "the product's issue reads closed")
		Do $$$AssertEquals(issue.resolutionType, "bpl", "closed by the analysis process")
		Do $$$AssertEquals($Select($IsObject(issue.latestAnalysis): issue.latestAnalysis.actionTaken, 1: ""), ##class(Contrast.Evidence).Letter(row.selectedOption), "with the letter of the choice as its analysis's action")
		Do $$$AssertEquals(..Flag(), "false", "the record of "_..#PART_" reads contrastDecisionRequired false")
		Do $$$AssertEquals(..OpenIssues(), 0, "the product holds no open issue for "_..#PART)
		Do $$$AssertEquals(..EpisodeState(row.episodeId), "action_outstanding", "the episode waits on the action chosen")
	} Catch ex {
		Do $$$AssertFailure("TestFlagClearedAfterDecision raised "_ex.DisplayString())
	}
}

/// The worker's pass fails each shortage decision issue still raising or analysing 120 seconds after its raise was
/// first tried: the row reads failed, its analysis operation failed with product_call_failed, and handoff_failed is
/// audited. A younger one is left as it was. Made on a workspace of the test's own, with no product call.
Method TestLateAnalysisFails()
{
	Set ws = "t-dh-late-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Do ..MakeIssue(ws, "di-1-PART001-1-r1", "raising", 121, .late)
		Do ..MakeIssue(ws, "di-1-PART002-1-r1", "analysing", 30, .young)
		Set sc = ##class(Contrast.BS.HandoffWorker).TestRun()
		Do $$$AssertStatusOK(sc, "the worker's pass runs")
		Do $$$AssertEquals(..StateIn(ws, "di-1-PART001-1-r1"), "failed", "the late analysis is failed")
		Do $$$AssertEquals(..OperationOf(ws, late), "failed product_call_failed", "its operation failed with product_call_failed")
		Do $$$AssertEquals(..Audited(ws, "handoff_failed", "di-1-PART001-1-r1"), 1, "handoff_failed is audited once")
		Do $$$AssertEquals(..StateIn(ws, "di-1-PART002-1-r1"), "analysing", "an analysis within its 120 seconds is left as it was")
		Do $$$AssertEquals(..OperationOf(ws, young), "running ", "and its operation still runs")
		Set sc = ##class(Contrast.BS.HandoffWorker).TestRun()
		Do $$$AssertEquals(..Audited(ws, "handoff_failed", "di-1-PART001-1-r1"), 1, "a second pass fails nothing again")
	} Catch ex {
		Do $$$AssertFailure("TestLateAnalysisFails raised "_ex.DisplayString())
	}
	Do ..CleanTest(ws)
}

/// A raise hand-off that fails for good fails its decision issue in the same record: the hand-off reads failed with
/// its last error, a sentence that ends with where the log lines are, and the decision issue reads failed with
/// handoff_failed audited. Made on a workspace of the test's own whose decision issue has no product uid, so the
/// handler fails without a product call.
Method TestFailedHandoffFailsIssue()
{
	Set ws = "t-dh-fail-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Do ..MakeIssue(ws, "di-1-PART001-1-r1", "raising", "", .operationId, .handoffId)
		Set max = ##class(Contrast.Setup).Setting("CONTRAST_HANDOFF_MAX_ATTEMPTS") \ 1
		Set:max<1 max = 8
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET attempts = ? WHERE workspaceId = ? AND id = ?", max - 1, ws, handoffId)
		Set sc = ##class(Contrast.BS.HandoffWorker).TestRun()
		Do $$$AssertStatusOK(sc, "the worker's pass runs")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state, attempts, lastError FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, handoffId)
		Do rs.%Next()
		Do $$$AssertEquals(rs.state_" "_rs.attempts, "failed "_max, "the hand-off fails at its last attempt")
		Do $$$AssertTrue(rs.lastError [ "has no product issue to create", "its last error says why ("_rs.lastError_")")
		Do $$$AssertTrue(rs.lastError [ "; see ", "and ends with where to look")
		Do $$$AssertEquals(..StateIn(ws, "di-1-PART001-1-r1"), "failed", "the decision issue is failed with it")
		Do $$$AssertEquals(..OperationOf(ws, operationId), "failed product_call_failed", "its operation failed with product_call_failed")
		Do $$$AssertEquals(..Audited(ws, "handoff_failed", "di-1-PART001-1-r1"), 1, "handoff_failed is audited for the decision issue")
	} Catch ex {
		Do $$$AssertFailure("TestFailedHandoffFailsIssue raised "_ex.DisplayString())
	}
	Do ..CleanTest(ws)
}

/// A decision whose answer is lost after its commit: the same request with the same key gets the first answer again
/// and decides nothing more; another key is refused as already decided. The choice is recorded and sent once.
Method TestDecisionAnswerLost()
{
	Try {
		Quit:'..ReachAwaiting(.row)
		Set key = ..Key(), cid = ..NewCid()
		Set code = ..Decide(row, key, cid, .first)
		Quit:'$$$AssertEquals(code, 202, "the decision is accepted")
		// The answer is lost: the client sends the same request again.
		Set code = ..Decide(row, key, ..NewCid(), .again, .headers)
		Do $$$AssertEquals(code, 202, "the same key answers 202 again")
		Do $$$AssertEquals($Get(headers("IDEMPOTENCY-REPLAYED")), "true", "as a replay")
		Do $$$AssertEquals($Select($IsObject(again): again.%ToJSON(), 1: ""), first.%ToJSON(), "with the first answer")
		Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/operations/"_first.operation.operationId, "and the first answer's Location")
		Set code = ..Decide(row, ..Key(), ..NewCid(), .other)
		Do $$$AssertEquals(code, 409, "another key is refused")
		Do $$$AssertEquals($Select($IsObject(other): other.code, 1: ""), "already_decided", "as already decided")
		Do $$$AssertEquals(..Audited("base", "decision_recorded", row.id), 1, "the choice is recorded once")
		Do $$$AssertEquals(..HandoffCount(row.id, "decision_complete"), 1, "and one hand-off sends it")
		Quit:'..Deliver(row.id, "decision_complete", ..#DECISIONWAIT)
		Do $$$AssertEquals(..State(row.id), "decided", "the decision issue is decided")
		Do ..Settle(row.id)
	} Catch ex {
		Do $$$AssertFailure("TestDecisionAnswerLost raised "_ex.DisplayString())
	}
}

/// A raise whose answer from the product is lost: the issue exists in the product before the hand-off runs, as when
/// an earlier attempt's create reached the product and its answer did not come back. The hand-off reads the issue by
/// its stable uid first and creates nothing; it asks for the analysis at most once and is raised, counted once.
Method TestRaiseAnswerLost()
{
	Try {
		Quit:'..ReachFreshRaise(.row, .raise)
		Set uid = row.productIssueUid, cid = ..Col(raise, "correlationId")
		Set body = {"uid": (uid), "triggerType": "API", "impactedObjectType": "Product", "impactedObjectId": (..#PART), "processName": "Contrast.BP.ShortageAnalysis"}
		Do body.%Set("severity", ##class(Contrast.Shortage).Severity("base", row.generation, row.episodeId), "number")
		Set sc = ##class(Contrast.Product.Issues).Create(body, ..NewCid(), .code, .message)
		Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 201), "the issue exists in the product before the hand-off runs (HTTP "_code_")")
		Set raised = ..IssuesRaised(), mark = ..LastLogId()
		Quit:'..Deliver(row.id, "decision_issue_raise", ..#ANALYSISWAIT)
		// The raises of other parts found short that day may still be waiting for their analyses; once they are linked
		// too, each one asked for is counted.
		Quit:'..Settled()
		// The review that raised the row shares its correlation id with what else it queued: the raises of other parts
		// found short that day and the close of the issue it left behind. Their calls name their own issues.
		Set all = ..Calls(mark, cid), calls = ..CallsNaming(all, uid, .others, .otherCreates)
		Do $$$AssertEquals($Piece(calls, ",", 1), "GET "_..IssuePath(uid)_" 200", "the first call reads the issue by its uid")
		Do $$$AssertTrue(($Length(all, "POST "_..BasePath()_"/scdata/v1/issues ") - 1) = otherCreates, "no create is sent for it ("_all_")")
		Do $$$AssertTrue($Length(calls, "runissueanalysis") - 1 <= 1, "the analysis is asked for at most once")
		Do $$$AssertEquals(..Col(raise, "productRef"), uid, "the hand-off records the product issue")
		// The product answers 500 while the analysis it was asked for runs: those reads are not counted as attempts.
		If calls [ (..IssuePath(uid)_" 500") {
			Do $$$AssertEquals(..Col(raise, "attempts")_" "_..Col(raise, "lastError"), "1 ", "the 500s of the running analysis were not yet, not failed attempts ("_calls_")")
			Do $$$AssertTrue(..Col(raise, "firstNotYetAt") '= "", "and the first of them is kept on the hand-off")
		}
		Do $$$AssertEquals(..IssuesRaised(), raised, "the workspace does not count the issue at its delivery")
		Do $$$AssertTrue(",analysing,awaiting_decision," [ (","_..State(row.id)_","), "the decision issue is linked ("_..State(row.id)_")")
	} Catch ex {
		Do $$$AssertFailure("TestRaiseAnswerLost raised "_ex.DisplayString())
	}
}

/// The product's 500 on a read of an issue. The one it answers while its analysis of the issue runs is "not yet" for
/// both hand-offs that read an issue, in the form the product's REST layer reports it (an error of GetIssueById). A
/// bare 500, which names no running analysis, and any other 500 fail the attempt with the product's message, from the
/// first. The bound of 120 seconds from the first "not yet" is the
/// worker's (Contrast.Test.Worker, TestNotYet); TestRaiseAnswerLost sees the first case live.
Method TestProduct500()
{
	Try {
		Set raise = "Contrast.Handoff.DecisionIssueRaise", uid = "CONTRAST-D-TEST"
		Set seen = "500 ERROR #5002: ObjectScript error: <UNDEFINED>GetIssueById+2^datamodelAPI.impl.1 *statusCode"
		Do $$$AssertEquals($ClassMethod(raise, "ReadAnswer", 500, seen, uid, .message), "not_yet", "a 500 that names GetIssueById is not yet")
		Do $$$AssertTrue(message [ "is still running", "and says the analysis is still running ("_message_")")
		Do $$$AssertEquals($ClassMethod(raise, "ReadAnswer", 500, "500", uid, .message), "failed", "a bare 500 names no running analysis and fails the attempt")
		Do $$$AssertTrue(message [ "with 500", "with the status as the product's message ("_message_")")
		Do $$$AssertNotTrue($ClassMethod(raise, "AnalysisRunning", 500, "500"), "a bare 500 is not read as a running analysis")
		Do $$$AssertTrue($ClassMethod(raise, "AnalysisRunning", 500, seen), "the error that names GetIssueById is")
		Set other = "500 ERROR #5001: the issue was not saved"
		Do $$$AssertEquals($ClassMethod(raise, "ReadAnswer", 500, other, uid, .message), "failed", "a 500 with any other message fails the attempt")
		Do $$$AssertTrue(message [ other, "with the product's message ("_message_")")
		Do $$$AssertTrue(message [ "; see ", "and where to look")
		Do $$$AssertEquals($ClassMethod(raise, "ReadAnswer", 503, "503", uid, .message), "failed", "another status fails the attempt")
		Do $$$AssertEquals($ClassMethod(raise, "ReadAnswer", 200, "", uid, .message), "", "a 200 lets the run go on")
		Do $$$AssertEquals(message, "", "with no message")
	} Catch ex {
		Do $$$AssertFailure("TestProduct500 raised "_ex.DisplayString())
	}
}

/// A clearing flag sync waits while a decision issue of the part is not final, and while a cancel of one is queued:
/// it answers not yet and makes no product call. Once nothing waits, the same sync goes to the product's record.
/// Made on a workspace of the test's own, marked base, for a part the product does not hold.
Method TestClearingSyncWaits()
{
	Set ws = "t-dh-sync-"_$Job, part = ..#TESTPART, id = "di-1-"_..#TESTPART_"-1-r1"
	Try {
		Do ..MakeBase(ws)
		Do ..MakeEpisode(ws, part, "action_outstanding")
		Do ..MakeRow(ws, id, "awaiting_decision", "", "")
		Set sync = ..QueueRow(ws, "decision_flag_sync", "product_part", part)
		Set cid = ##class(Contrast.Test.API).Column("correlationId", ws, sync)
		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(ws, sync, .message), "not_yet", "the clearing sync waits while the decision issue awaits a decision")
		Do $$$AssertTrue(message [ "is cleared once", "and says so ("_message_")")
		Do $$$AssertEquals(..Calls(mark, cid), "", "with no product call")

		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = 'decided' WHERE workspaceId = ? AND id = ?", ws, id)
		Set cancel = ..QueueRow(ws, "decision_task_cancel", "decision_issue", id)
		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(ws, sync, .message), "not_yet", "it waits while a cancel of the decided issue is queued")
		Do $$$AssertEquals(..Calls(mark, cid), "", "with no product call")

		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'delivered' WHERE workspaceId = ? AND id = ?", ws, cancel)
		Set mark = ..LastLogId()
		Set answer = ..RunRow(ws, sync, .message)
		Do $$$AssertTrue(answer '= "not_yet", "once the cancel is delivered nothing waits ("_answer_")")
		Set calls = ..Calls(mark, cid)
		Do $$$AssertEquals($Piece($Piece(calls, ",", 1), " ", 1, 2), "GET "_..BasePath()_"/scdata/v1/products/"_part, "and the sync reads the part's record ("_calls_")")
	} Catch ex {
		Do $$$AssertFailure("TestClearingSyncWaits raised "_ex.DisplayString())
	}
	Do ..CleanTest(ws)
}

/// On the KPI's route, with the decision KPI posted, the flag sync forces the product's issue check after the
/// rebuild: the record reads the wanted value, the check answers 201 with its four counts, one info line gives them,
/// and the sync is done. The check raises one issue of the KPI for the part. A second run forces the check again,
/// raises nothing and finds that issue open. The check counts every record whose flag is set, and on a later planning
/// date other parts may be short and flagged too, so the line's counts are compared with the issues the product
/// holds, and the part alone is asked for exactly one issue of its own. The same sync on the issue API's route forces
/// nothing. The route is set for the test, the KPI is posted from its file when the instance does
/// not hold it, and the issues the check raised, the KPI when the test posted it, and the test's syncs are removed
/// afterwards, so the KPI's issue never reaches the part's later decisions. With the KPI posted, the check of a sync
/// whose generation has ended is cancelled before any product call.
Method TestForcedCheck()
{
	Set kpi = "ContrastDecisionRequired", made = ""
	Set held = ##class(Contrast.Product.Kpi).IsPosted(kpi), before = ..KpiIssueIds(kpi), mine = ""
	Set saved = ..Route()
	Try {
		Quit:'..ReachAwaiting(.row)
		Set mine = ..KpiIssueIds(kpi, ..#PART)
		If 'held {
			Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).PostFile(kpi, ..NewCid(), .outcome, .detail), kpi_" posts from its file ("_$Get(detail)_")")
		}
		Set ^Contrast.Config("setting", "CONTRAST_ISSUE_ROUTE") = "kpi"
		For run = 1, 2 {
			Set sync = ..QueueRow("base", "decision_flag_sync", "product_part", ..#PART), made = made_$ListBuild(sync)
			Set cid = ..Col(sync, "correlationId"), mark = ..LastLogId()
			Do $$$AssertEquals(..RunRow("base", sync, .message), "done", "run "_run_" of the sync on the KPI's route is done ("_message_")")
			Set calls = ..Calls(mark, cid)
			Do $$$AssertTrue(calls [ ("POST "_..BasePath()_"/scbi/v1/kpiissues 201"), "run "_run_" forced the check, which answered 201 ("_calls_")")
			Do $$$AssertEquals(..CallsOf(mark, "GET "_..BasePath()_"/scbi/v1/kpi/definitions/"_kpi_" 200 "), 1, "after one read that the KPI is posted")
			Set lines = ..Lines(mark, cid, "kpi_check_forced")
			Do $$$AssertEquals($ListLength(lines), 1, "one info line gives the counts")
			Set line = $ListGet(lines, 1)
			Do $$$AssertTrue(line [ (kpi_" checked after "_..#PART_"'s flag was written: "), "run "_run_": the line gives the check after "_..#PART_"'s flag ("_line_")")
			Set all = ..Added(..KpiIssueIds(kpi), before), own = ..Added(..KpiIssueIds(kpi, ..#PART), mine)
			If run = 1 {
				Set first = all
				Do $$$AssertEquals(..Count(line, "issues raised"), $ListLength(all), "run 1: the issues raised are those the product now holds ("_line_")")
				Do $$$AssertEquals(..Count(line, "found open"), 0, "run 1: 0 found open ("_line_")")
				Do $$$AssertEquals($ListLength(own), 1, "run 1 raised one issue of "_kpi_" for "_..#PART_" ("_$ListToString(own)_")")
				Set ownIssue = $ListGet(own, 1)
			} Else {
				Do $$$AssertEquals(..Count(line, "issues raised"), 0, "run 2: 0 issues raised ("_line_")")
				Do $$$AssertEquals(..Count(line, "found open"), $ListLength(first), "run 2: the issues run 1 raised are found open ("_line_")")
				Do $$$AssertEquals($ListToString(own), ownIssue, "run 2 raised no other issue for "_..#PART)
				Do $$$AssertTrue($ListFind(..KpiIssueIds(kpi, ..#PART, 1), ownIssue) > 0, "and "_..#PART_"'s issue "_ownIssue_" is found open")
			}
			Do $$$AssertEquals(..Flag(), "true", "the record reads the wanted value, true")
			Do $$$AssertNotTrue(..Col(sync, "lastError") [ "not posted", "and the row notes nothing about the KPI")
		}
		Set sync = ..QueueRow("base", "decision_flag_sync", "product_part", ..#PART), made = made_$ListBuild(sync)
		Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen("base", sync, 0), handoff.generation = handoff.generation + 1
		Set cid = handoff.correlationId, mark = ..LastLogId()
		Do $$$AssertEquals(##class(Contrast.Handoff.DecisionFlagSync).ForceCheck(handoff, ..#PART, kpi, .message, .counts), "cancelled", "with the KPI posted, the check of a sync whose generation has ended is cancelled")
		Set calls = ..Calls(mark, cid)
		Do $$$AssertNotTrue(calls [ "/scbi/v1/kpi", "and the KPI is neither read nor checked ("_calls_")")
		Do $$$AssertEquals(..Lines(mark, cid, "kpi_check_forced"), "", "and no counts are written")
		Do $$$AssertEquals($ListLength(..Added(..KpiIssueIds(kpi, ..#PART), mine)), 1, "the two checks raised one issue of "_kpi_" for "_..#PART_" in all")
		Do $$$AssertEquals($ListLength(..Added(..KpiIssueIds(kpi), before)), $ListLength(first), "and every issue of "_kpi_" they raised came from run 1")

		Set ^Contrast.Config("setting", "CONTRAST_ISSUE_ROUTE") = "api"
		Set sync = ..QueueRow("base", "decision_flag_sync", "product_part", ..#PART), made = made_$ListBuild(sync)
		Set cid = ..Col(sync, "correlationId"), mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow("base", sync, .message), "done", "on the issue API's route the sync is done")
		Set calls = ..Calls(mark, cid)
		Do $$$AssertNotTrue(calls [ "/scbi/v1/kpi", "with the KPI posted, it forces no check ("_calls_")")
		Do $$$AssertEquals(..CallsOf(mark, "/scbi/v1/kpi"), 0, "and reads no KPI")
	} Catch ex {
		Do $$$AssertFailure("TestForcedCheck raised "_ex.DisplayString())
	}
	Do ..SetRoute(saved)
	Do ..RemoveKpiIssues(kpi, before)
	If 'held {
		Do ##class(Contrast.Product.Kpi).DeleteDefinition(kpi, ..NewCid(), .code, .text)
		Do $$$AssertEquals(code, 200, kpi_", posted by this test, is removed again")
	}
	Do ..RemoveRows(made)
}

/// On the KPI's route with the decision KPI not posted (as on the issue API's install), the flag sync reads the KPI's
/// definition with its own correlation id, is answered 404, forces no check, says so in its row's lastError and in one
/// info line, and is done. On the issue API's route it reads no KPI at all and notes nothing. On an instance that
/// holds the decision KPI, the KPI's route is run past the record with a KPI name that is never posted, through the
/// same steps. Then, on the KPI's route: the check of a sync whose generation has ended is cancelled before any
/// product call, and a read of the definition that gets no answer fails the attempt, since whether the KPI is posted
/// is not known, and notes nothing.
Method TestNotPostedNoForce()
{
	Set kpi = "ContrastDecisionRequired", made = "", saved = ..Route(), savedBase = ..Route("CONTRAST_PRODUCT_API_BASE")
	Set cls = "Contrast.Handoff.DecisionFlagSync"
	Try {
		Set held = ##class(Contrast.Product.Kpi).IsPosted(kpi)
		If held {
			Set kpi = "ContrastNoSuchKpi"
			Do $$$LogMessage("The instance holds ContrastDecisionRequired, so the KPI's route is run past the record with "_kpi)
		}
		Quit:'..ReachAwaiting(.row)
		Set read = "GET "_..BasePath()_"/scbi/v1/kpi/definitions/"_kpi_" 404"
		For route = "kpi", "api" {
			Set ^Contrast.Config("setting", "CONTRAST_ISSUE_ROUTE") = route
			Set sync = ..QueueRow("base", "decision_flag_sync", "product_part", ..#PART), made = made_$ListBuild(sync)
			Set cid = ..Col(sync, "correlationId"), mark = ..LastLogId()
			If held && (route = "kpi") {
				Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen("base", sync, 0)
				Set answer = $ClassMethod(cls, "AfterWrite", handoff, ..#PART, "ContrastDecisionProduct", kpi, "", .message, .counts)
			} Else {
				Set answer = ..RunRow("base", sync, .message)
			}
			Do $$$AssertEquals(answer, "done", "on route "_route_" the sync is done ("_message_")")
			Set calls = ..Calls(mark, cid)
			Do $$$AssertNotTrue(calls [ "/scbi/v1/kpiissues", "on route "_route_" no check is forced ("_calls_")")
			Do $$$AssertEquals(calls [ read, (route = "kpi"), "on route "_route_" the KPI is "_$Select(route = "kpi": "read and answered 404", 1: "never read")_" ("_calls_")")
			Do $$$AssertEquals(..Col(sync, "lastError") [ ("The KPI "_kpi_" is not posted, so no check was forced"), (route = "kpi"), "on route "_route_" the row "_$Select(route = "kpi": "says", 1: "does not say")_" that the KPI is not posted ("_..Col(sync, "lastError")_")")
			Do $$$AssertEquals($ListLength(..Lines(mark, cid, "kpi_check_not_forced")), (route = "kpi"), "on route "_route_" "_$Select(route = "kpi": "one line says", 1: "no line says")_" that no check was forced")
			Do $$$AssertEquals(..Lines(mark, cid, "kpi_check_forced"), "", "and no counts are written")
		}

		Set ^Contrast.Config("setting", "CONTRAST_ISSUE_ROUTE") = "kpi"
		Set sync = ..QueueRow("base", "decision_flag_sync", "product_part", ..#PART), made = made_$ListBuild(sync)
		Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen("base", sync, 0), handoff.generation = handoff.generation + 1
		Set cid = handoff.correlationId, mark = ..LastLogId()
		Do $$$AssertEquals($ClassMethod(cls, "ForceCheck", handoff, ..#PART, kpi, .message, .counts), "cancelled", "the check of a sync whose generation has ended is cancelled")
		Set calls = ..Calls(mark, cid)
		Do $$$AssertNotTrue(calls [ "/scbi/v1/kpi", "and the KPI is not read ("_calls_")")
		Do $$$AssertEquals(..Lines(mark, cid, "kpi_check_not_forced"), "", "and nothing is noted")

		Set handoff.generation = handoff.generation - 1, mark = ..LastLogId()
		Set ^Contrast.Config("setting", "CONTRAST_PRODUCT_API_BASE") = "http://127.0.0.1:1/api/SC"
		Set answer = $ClassMethod(cls, "ForceCheck", handoff, ..#PART, kpi, .message, .counts)
		Do ..SetRoute(savedBase, "CONTRAST_PRODUCT_API_BASE")
		Do $$$AssertEquals(answer, "failed", "a read of the definition that gets no answer fails the attempt")
		Do $$$AssertTrue((message [ "could not be read") && (message [ "did not answer"), "and says whether the KPI is posted could not be read ("_message_")")
		Do $$$AssertNotTrue(..Col(sync, "lastError") [ "not posted", "with nothing noted on the row")
		Do $$$AssertEquals(..Lines(mark, cid, "kpi_check_not_forced"), "", "and no line saying the KPI is not posted")
	} Catch ex {
		Do $$$AssertFailure("TestNotPostedNoForce raised "_ex.DisplayString())
	}
	Do ..SetRoute(savedBase, "CONTRAST_PRODUCT_API_BASE")
	Do ..SetRoute(saved)
	Do ..RemoveRows(made)
}

/// The answers of the forced check, as the product sends them: a 2xx lets the sync be done; the 500 that names
/// GetIssueById, sent while an issue's analysis runs, is not yet and says so; a bare 500, a 500 with any other text,
/// a 400 and no answer at all fail the attempt with the product's text or with what happened. The running analysis's
/// 500 is the product's answer as it was seen, its Message empty and the name in its first error, read into a message
/// by Contrast.Product.Issues.Message; the bare 500 is the message that drops that error.
Method TestKpiCheckAnswers()
{
	Set sync = "Contrast.Handoff.DecisionFlagSync", kpi = "ContrastDecisionRequired"
	Set product = {"Message": "", "errors": [{"error": "ERROR #5002: ObjectScript error: <UNDEFINED>GetIssueById+2^datamodelAPI.impl.1 *statusCode"}]}
	Set seen = ##class(Contrast.Product.Issues).Message(500, product)
	Do $$$AssertTrue(seen [ "GetIssueById", "setup: the message of the running analysis's answer carries its first error ("_seen_")")
	Do $$$AssertEquals($ClassMethod(sync, "CheckAnswer", 201, "", kpi, .message), "done", "a 201 is done")
	Do $$$AssertEquals(message, "", "with no message")
	Do $$$AssertEquals($ClassMethod(sync, "CheckAnswer", 200, "", kpi, .message), "done", "a 200 is done too")
	Do $$$AssertEquals($ClassMethod(sync, "CheckAnswer", 500, seen, kpi, .message), "not_yet", "the 500 that names GetIssueById is not yet")
	Do $$$AssertTrue((message [ "still running") && (message [ kpi), "and says an analysis is still running ("_message_")")
	For text = "500", "500 ERROR #5001: the issue was not saved" {
		Do $$$AssertEquals($ClassMethod(sync, "CheckAnswer", 500, text, kpi, .message), "failed", "the 500 '"_text_"' fails the attempt")
		Do $$$AssertTrue(message [ ("with "_text), "with the product's answer ("_message_")")
	}
	Do $$$AssertEquals($ClassMethod(sync, "CheckAnswer", 400, "400 KPI not found", kpi, .message), "failed", "a 400 fails the attempt")
	Do $$$AssertEquals($ClassMethod(sync, "CheckAnswer", 0, "0 the product did not answer: could not connect", kpi, .message), "failed", "no answer fails the attempt")
	Do $$$AssertTrue((message [ "did not answer the check") && (message [ "; see "), "saying the product did not answer, and where to look ("_message_")")
}

/// On the KPI's route, a rebuild that is skipped forces no check: with the rebuild failing while readiness check bi
/// does not pass, the sync is done with its row saying why, and the KPI is neither read nor checked, since the check
/// would read the old cube; with the same failure while bi passes, the attempt fails, and again nothing is read. Made
/// on a workspace of the test's own, with the name of a cube that does not exist.
Method TestSkippedRebuildNoForce()
{
	Set ws = "t-dh-skip-"_$Job, part = ..#TESTPART, cube = "ContrastNoSuchCube", kpi = "ContrastDecisionRequired"
	Set cls = "Contrast.Handoff.DecisionFlagSync", saved = ..Route()
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set ^Contrast.Config("setting", "CONTRAST_ISSUE_ROUTE") = "kpi"
		Set id = ..QueueRow(ws, "decision_flag_sync", "product_part", part)
		Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, id, 0), cid = handoff.correlationId
		For bi = 0, 1 {
			Set mark = ..LastLogId()
			Set answer = $ClassMethod(cls, "AfterWrite", handoff, part, cube, kpi, bi, .message, .counts)
			Do $$$AssertEquals(answer, $Select(bi: "failed", 1: "done"), "with bi "_$Select(bi: "passing", 1: "not passing")_" a skipped rebuild "_$Select(bi: "fails the attempt", 1: "leaves the sync done")_" ("_message_")")
			Do:'bi $$$AssertTrue(##class(Contrast.Test.API).Column("lastError", ws, id) [ "readiness check bi is not passing", "and its row says why")
			Set calls = ..Calls(mark, cid)
			Do $$$AssertNotTrue(calls [ "/scbi/v1/kpi", "and the KPI is neither read nor checked ("_calls_")")
			Do $$$AssertEquals(counts, "", "with no counts")
			Kill ^Contrast.CubeRebuild(cube, part)
		}
	} Catch ex {
		Do $$$AssertFailure("TestSkippedRebuildNoForce raised "_ex.DisplayString())
	}
	Kill ^Contrast.CubeRebuild(cube, part)
	Do ..SetRoute(saved)
	Do ..CleanTest(ws)
}

/// The flag sync's not yet is bounded by the worker at 120 seconds from the first one, whatever its attempts: a
/// clearing sync that waits on a decision issue not yet final stays queued, its attempt not counted, with its first
/// not yet 61 and 115 seconds old, and fails at once at 125 seconds, with its sentence as the last error. Made on a
/// workspace of the test's own, marked base, for a part the product does not hold, so no product call is made.
Method TestNotYetBounded()
{
	Set ws = "t-dh-bound-"_$Job, part = ..#TESTPART, id = "di-1-"_..#TESTPART_"-1-r1"
	Try {
		Do ..MakeBase(ws)
		Do ..MakeEpisode(ws, part, "action_outstanding")
		Do ..MakeRow(ws, id, "awaiting_decision", "", "")
		Set sync = ..QueueRow(ws, "decision_flag_sync", "product_part", part)
		Do $$$AssertEquals(..RunRow(ws, sync, .message), "not_yet", "setup: the clearing sync answers not yet")
		For age = 61, 115, 125 {
			Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'queued', attempts = 1, firstNotYetAt = ?, nextAttemptAt = ? WHERE workspaceId = ? AND id = ?", ..Utc(-age), ..Utc(-1), ws, sync)
			Do ##class(Contrast.BS.HandoffWorker).TestRun()
			Set got = ##class(Contrast.Test.API).Column("state", ws, sync)_" "_##class(Contrast.Test.API).Column("attempts", ws, sync)
			If age < 120 {
				Do $$$AssertEquals(got, "queued 1", "with the first not yet "_age_" seconds old the row stays queued, its attempt not counted")
			} Else {
				Do $$$AssertEquals(got, "failed 2", "with the first not yet "_age_" seconds old the row fails at once, at its second attempt")
				Do $$$AssertTrue(##class(Contrast.Test.API).Column("lastError", ws, sync) [ "is cleared once", "with the sync's sentence as its last error")
			}
		}
	} Catch ex {
		Do $$$AssertFailure("TestNotYetBounded raised "_ex.DisplayString())
	}
	Do ..CleanTest(ws)
}

/// The raise asks for the analysis once for each hand-off, and takes its mark back only when the request started
/// nothing: a 201 and the 400 of an analysis still running count as started and keep it; a 503, a 404 and a 400 of
/// another kind were refused, fail the attempt and take it back, so the next attempt asks again; the 500 of a running
/// analysis, a bare 500, a 502 and a 504 leave open whether the request was taken, fail the attempt and keep it, and so
/// does a call with no answer. Made with a hand-off that is not saved, so no product call is made.
Method TestAskRefused()
{
	Set ws = "t-dh-ask-"_$Job, id = "ho-1-1"
	Try {
		Set handoff = ##class(Contrast.Data.Handoff).%New(), handoff.workspaceId = ws, handoff.id = id, handoff.createdAt = "2026-12-11 03:00:00"
		Set uid = "CONTRAST-D-TEST", raise = "Contrast.Handoff.DecisionIssueRaise", n = 0
		Set case($Increment(n)) = $ListBuild(201, "", "", 1, "a 201")
		Set case($Increment(n)) = $ListBuild(400, "400 The last analysis for the issue with id [CONTRAST-D-TEST] is still running. Wait for the analysis to complete.", "", 1, "the 400 of an analysis still running")
		Set case($Increment(n)) = $ListBuild(503, "503 Service Unavailable", "failed", 0, "a 503")
		Set case($Increment(n)) = $ListBuild(404, "404 Unable to find Issue with uid [CONTRAST-D-TEST]", "failed", 0, "a 404")
		Set case($Increment(n)) = $ListBuild(400, "400 Unexpected format for value of field, processName", "failed", 0, "a 400 of another kind")
		Set case($Increment(n)) = $ListBuild(500, "500 ERROR #5002: ObjectScript error: <UNDEFINED>GetIssueById+2^datamodelAPI.impl.1 *statusCode", "failed", 1, "the 500 of an analysis running")
		Set case($Increment(n)) = $ListBuild(500, "500", "failed", 1, "a bare 500")
		Set case($Increment(n)) = $ListBuild(502, "502 Bad Gateway", "failed", 1, "a 502")
		Set case($Increment(n)) = $ListBuild(504, "504 Gateway Timeout", "failed", 1, "a 504")
		For i = 1:1:n {
			Set code = $ListGet(case(i), 1), text = $ListGet(case(i), 2), expected = $ListGet(case(i), 3), kept = $ListGet(case(i), 4), what = $ListGet(case(i), 5)
			Set ^Contrast.RaiseAsked(ws, id) = handoff.createdAt
			Set answer = $ClassMethod(raise, "Asking", handoff, uid, $$$OK, code, text, .message)
			Do $$$AssertEquals(answer, expected, what_" answers "_$Select(expected = "": "as started", 1: expected)_" ("_message_")")
			Do $$$AssertEquals($Data(^Contrast.RaiseAsked(ws, id)) > 0, kept, what_" "_$Select(kept: "keeps", 1: "takes back")_" the hand-off's mark")
			If expected = "failed" Do $$$AssertTrue(message [ text, "and the failure carries the product's answer")
		}
		Set ^Contrast.RaiseAsked(ws, id) = handoff.createdAt
		Set sc = $$$ERROR($$$GeneralError, "The product did not answer POST scbi/v1/runissueanalysis/CONTRAST-D-TEST: no answer within 15 s.")
		Set answer = $ClassMethod(raise, "Asking", handoff, uid, sc, 0, "0 the product did not answer: no answer within 15 s", .message)
		Do $$$AssertEquals(answer, "failed", "a call with no answer fails the attempt ("_message_")")
		Do $$$AssertEquals($Get(^Contrast.RaiseAsked(ws, id)), handoff.createdAt, "and keeps the hand-off's mark, as the request may have reached the product")
	} Catch ex {
		Do $$$AssertFailure("TestAskRefused raised "_ex.DisplayString())
	}
	Kill ^Contrast.RaiseAsked(ws)
}

/// On the KPI's route, what the product closed is recorded after the sync's forced check. Made on a workspace of the
/// test's own marked base, for the part F1 holds, with the decision KPI posted from its file when the instance does not
/// hold it, early in a minute so the product's own schedule starts no analysis of the issue the test makes.
/// <p>First the check closes a KPI issue of ours: with the part's flag set the check raises the part's issue, which
/// the test links to the part's raising row as the analysis would; with the flag cleared the next check closes it as
/// no longer valid. A second row of the KPI's route, on another product, is linked to an issue of the test's own that
/// stays open. While another process holds the workspace's lock, the sync's step for the issues its check closed
/// answers not yet, with its sentence, and changes nothing. With the lock free it reads both issues and records the
/// close of the closed one only: the row, which the part still wants, is raised again through the issue API (route
/// <code>api</code>, its own uid, its resolution kept, a cancel of the old issue's task and a raise queued, and one
/// <code>decision_issue_raised</code> audit row naming the old uid), while the row whose issue is open is left as it
/// was, with no cancel and no raise. Run again, it reads only the open issue and writes nothing.</p>
/// <p>Then the part's next row waits for its KPI issue while the product holds only closed ones, which keeps the KPI
/// from raising another: the one the check closed, and a second the test makes and closes a moment later. The sync
/// sets the flag, its check raises nothing, and its search finds both closed issues: it keeps the one closed last in
/// <code>^Contrast.KpiIssued</code> and records its close, so the row is raised again through the issue API, with no
/// cancel, since it never had an issue. A second run of the sync changes nothing. No KPI issue is raised for the part
/// by a check after the first. The issues, the KPI when the test posted it, the route, the part's flag and the global
/// are put back afterwards.</p>
Method TestKpiIssueClosed()
{
	Set kpi = "ContrastDecisionRequired", ws = "t-dh-kpi-"_$Job, part = ..#PART, cls = "Contrast.Handoff.DecisionFlagSync"
	Set held = ##class(Contrast.Product.Kpi).IsPosted(kpi), before = ..KpiIssueIds(kpi), saved = ..Route(), flag = ..Flag()
	Set hadIssued = ($Data(^Contrast.KpiIssued("Product", part)) # 2), issued = $Get(^Contrast.KpiIssued("Product", part))
	Set r1 = "di-1-"_part_"-1-r1", r2 = "di-1-"_part_"-1-r2", uid = "", openUid = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 uid FROM SC_Data.Product ORDER BY uid DESC")
	Set other = $Select(rs.%Next(): rs.uid, 1: ""), r3 = "di-1-"_other_"-1-r1"
	Try {
		Quit:'$$$AssertTrue((other '= "") && (other '= part), "setup: another product than "_part_" is found ("_other_")")
		Set ^Contrast.Config("setting", "CONTRAST_ISSUE_ROUTE") = "kpi"
		Do ..MakeBase(ws)
		Do ..MakeEpisode(ws, part, "decision_required")
		Do ..KpiRow(ws, r1, 1)

		// The check raises the part's KPI issue, which the row links; then, with the flag cleared, closes it. The
		// product's own minute task checks a posted KPI too and starts an issue's analysis at its next run, so the KPI
		// is posted early in a minute and both checks run before the minute ends.
		Hang:$Piece($Horolog, ",", 2)#60>15 60-($Piece($Horolog, ",", 2)#60)+1
		If 'held {
			Quit:'$$$AssertStatusOK(##class(Contrast.Product.Kpi).PostFile(kpi, ..NewCid(), .outcome, .detail), "setup: "_kpi_" posts from its file ("_$Get(detail)_")")
		}
		Quit:'..Check(part, 1, .counts)
		// Another part the base workspace's later reviews found short may be flagged too, and get its own issue.
		Quit:'$$$AssertTrue(counts.newIssue >= 1, "setup: with the flag set the check raises the part's KPI issue ("_counts.%ToJSON()_")")
		Set others = counts.newIssue - 1
		Set raised = ..KpiIssueIds(kpi, part)
		For i = 1:1:$ListLength(raised) { Set:'$ListFind(before, $List(raised, i)) uid = $List(raised, i) }
		Quit:'$$$AssertTrue(uid '= "", "setup: the issue is found")
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET productIssueUid = ?, state = 'analysing', linkedAt = ? WHERE workspaceId = ? AND id = ?", uid, ..Utc(0), ws, r1)
		// A second linked row, whose issue no check closes: an issue of the test's own, with no process named.
		Set openUid = "CONTRAST-TEST-DH-OPEN-"_$Job_"-"_$Increment(^IRIS.Temp.ContrastHandoffTest("uid"))
		Set body = {"uid": (openUid), "triggerType": "API", "impactedObjectType": "Product", "impactedObjectId": (other), "severity": 2, "description": "Contrast test issue"}
		Set sc = ##class(Contrast.Product.Issues).Create(body, ..NewCid(), .code, .text)
		Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 201), "setup: an open issue of the test's own is made (HTTP "_code_" "_text_")")
		Do ..KpiRow(ws, r3, 1)
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET productIssueUid = ?, state = 'analysing', linkedAt = ? WHERE workspaceId = ? AND id = ?", openUid, ..Utc(0), ws, r3)
		Quit:'..Check(part, 0, .counts)
		Quit:'$$$AssertEquals(counts.closedIssue, 1, "setup: with the flag cleared the check closes it ("_counts.%ToJSON()_")")
		Set issue = ..ProductIssue(uid)
		Quit:'$$$AssertEquals(issue.status_" "_issue.resolutionType, "closed noLongerValid", "setup: the issue reads closed, no longer valid")

		// The sync's step for the issues its check closed.
		Set sync = ..QueueRow(ws, "decision_flag_sync", "product_part", part)
		Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, sync, 0), cid = handoff.correlationId
		Set hold = ##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS") + 4, handoffs = ##class(Contrast.Test.API).Count("Handoff", ws)
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.API).HoldLock(ws, hold, $Job)
		Quit:'$$$AssertEquals($System.Event.Wait("", 20), 1, "setup: another process holds the workspace's lock")
		Do $$$AssertEquals($ClassMethod(cls, "AfterCheck", handoff, part, 1, counts, .message), "not_yet", "while the workspace is busy the step answers not yet")
		Do $$$AssertTrue(message [ ("The close of issue "_uid_" is recorded on decision issue "_r1_" once its workspace is free"), "and says so ("_message_")")
		Set row = ..RowOf(ws, r1)
		Do $$$AssertEquals(row.state_" "_row.route_" "_row.productIssueUid_" "_##class(Contrast.Test.API).Count("Handoff", ws), "analysing kpi "_uid_" "_handoffs, "with the row and the hand-offs as they were")
		Quit:'$$$AssertEquals($System.Event.Wait("", hold + 10), 1, "setup: the other process lets the lock go")
		Set mark = ..LastLogId()
		Do $$$AssertEquals($ClassMethod(cls, "AfterCheck", handoff, part, 1, counts, .message), "done", "after a check that closed an issue the step is done ("_message_")")
		Set calls = ..Calls(mark, cid)
		Do $$$AssertTrue((calls [ ("GET "_..IssuePath(uid)_" 200")) && (calls [ ("GET "_..IssuePath(openUid)_" 200")), "it read both linked issues ("_calls_")")
		Set row = ..RowOf(ws, r3)
		Do $$$AssertEquals(row.state_" "_row.route_" "_row.productIssueUid, "analysing kpi "_openUid, "the row whose issue is open is left as it was")
		Do $$$AssertEquals(..KindOf(ws, "decision_task_cancel", openUid)_" "_..KindOf(ws, "decision_issue_raise", r3), "0 0", "with no cancel and no raise")
		Set row = ..RowOf(ws, r1)
		Do $$$AssertEquals(row.state_" "_row.route_" "_$Extract(row.productIssueUid, 1, 11)_" "_row.productResolutionType, "raising api CONTRAST-D- noLongerValid", "the row, still wanted, is raised again through the issue API with its own uid")
		Do $$$AssertEquals(..KindOf(ws, "decision_task_cancel", uid)_" "_..NoteOf(ws, "decision_task_cancel", uid), "1 Contrast: closed by the product, raised again", "a cancel of the old issue's task is queued")
		Do $$$AssertEquals(..KindOf(ws, "decision_issue_raise", r1, "queued"), 1, "and a raise of the row")
		Do $$$AssertEquals(..Audited(ws, "decision_issue_raised", r1), 1, "one decision_issue_raised audit row")
		Do $$$AssertTrue(..AuditDetail(ws, "decision_issue_raised", r1) [ uid, "naming the old uid")
		Set mark = ..LastLogId(), handoffs = ##class(Contrast.Test.API).Count("Handoff", ws)
		Do $$$AssertEquals($ClassMethod(cls, "AfterCheck", handoff, part, 1, counts, .message), "done", "run again, the step is done ("_message_")")
		Do $$$AssertEquals(..Calls(mark, cid)_" "_##class(Contrast.Test.API).Count("Handoff", ws), "GET "_..IssuePath(openUid)_" 200 "_handoffs, "reading only the open issue and writing nothing, as the raised row is no longer on the KPI's route")

		// The part's next row waits for its KPI issue while the product holds only closed ones: the one the check
		// closed, and one the test makes and closes a moment later, which is the newest.
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = 'superseded' WHERE workspaceId = ? AND id IN (?, ?)", ws, r1, r3)
		Do ..KpiRow(ws, r2, 2)
		Kill ^Contrast.KpiIssued("Product", part)
		Set newest = "CONTRAST-TEST-DH-KPI-"_$Job_"-"_$Increment(^IRIS.Temp.ContrastHandoffTest("uid"))
		Set body = {"uid": (newest), "triggerType": "KPI", "triggerObjectId": (kpi), "impactedObjectType": "Product", "impactedObjectId": (part), "severity": 2, "description": "Contrast test issue"}
		Set sc = ##class(Contrast.Product.Issues).Create(body, ..NewCid(), .code, .text)
		Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 201), "setup: a second KPI issue of the part is made (HTTP "_code_" "_text_")")
		Hang 1.1
		Set sc = ##class(Contrast.Product.Issues).Close(newest, "Contrast test", ..NewCid(), .code, .text)
		Quit:'$$$AssertTrue($$$ISOK(sc) && (code >= 200) && (code <= 299), "setup: and closed (HTTP "_code_" "_text_")")
		Quit:'$$$AssertEquals(..ProductIssue(newest).status, "closed", "setup: it reads closed")
		Set sync = ..QueueRow(ws, "decision_flag_sync", "product_part", part)
		Set cid = ..ColOf(ws, sync, "correlationId"), mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(ws, sync, .message), "done", "the sync is done ("_message_")")
		Set calls = ..Calls(mark, cid)
		Do $$$AssertTrue(calls [ ("POST "_..BasePath()_"/scbi/v1/kpiissues 201"), "it forced the check ("_calls_")")
		Do $$$AssertTrue(calls [ "GET "_..BasePath()_"/scdata/v1/issues?triggerType=KPI&triggerObjectId="_kpi_"&impactedObjectType=Product&impactedObjectId="_part_" 200", "searched the part's KPI issues")
		Do $$$AssertTrue((calls [ ("GET "_..IssuePath(uid)_" 200")) && (calls [ ("GET "_..IssuePath(newest)_" 200")), "and read both closed ones")
		Do $$$AssertTrue($ListGet(..Lines(mark, cid, "kpi_check_forced"), 1) [ "0 issues raised", "the check raised nothing ("_$ListGet(..Lines(mark, cid, "kpi_check_forced"), 1)_")")
		Do $$$AssertEquals($Get(^Contrast.KpiIssued("Product", part)), newest, "the issue closed last is kept as the part's KPI issue")
		Set row = ..RowOf(ws, r2)
		Do $$$AssertEquals(row.state_" "_row.route_" "_$Extract(row.productIssueUid, 1, 11), "raising api CONTRAST-D-", "the row is raised again through the issue API")
		Do $$$AssertEquals(..KindOf(ws, "decision_task_cancel", uid), 1, "with no second cancel of the closed issue")
		Do $$$AssertEquals(..KindOf(ws, "decision_issue_raise", r2, "queued"), 1, "and a raise of the row")
		Do $$$AssertTrue(..AuditDetail(ws, "decision_issue_raised", r2) [ newest, "audited with that issue's uid")
		Set mark = ..LastLogId(), handoffs = ##class(Contrast.Test.API).Count("Handoff", ws), audits = ##class(Contrast.Test.API).Count("AuditEvent", ws)
		Do $$$AssertEquals(..RunRow(ws, sync, .message), "done", "a second run of the sync is done ("_message_")")
		Set calls = ..Calls(mark, cid)
		Do $$$AssertNotTrue(calls [ "/scdata/v1/issues?", "and searches nothing, the row being raised through the issue API now ("_calls_")")
		Do $$$AssertEquals(##class(Contrast.Test.API).Count("Handoff", ws)_" "_##class(Contrast.Test.API).Count("AuditEvent", ws), handoffs_" "_audits, "and writes nothing")
		Do $$$AssertEquals($ListLength(..KpiIssueIds(kpi)) - $ListLength(before) - others, 2, "the product holds the issue the first check raised and the test's own, and no other: no check raised a second one")
	} Catch ex {
		Do $$$AssertFailure("TestKpiIssueClosed raised "_ex.DisplayString())
	}
	Do ..SetRoute(saved)
	If openUid '= "" Do $$$AssertTrue(",200,404," [ (","_..Delete(openUid)_","), "the open issue of the test's own is removed")
	Do ..RemoveKpiIssues(kpi, before)
	If 'held {
		Do ##class(Contrast.Product.Kpi).DeleteDefinition(kpi, ..NewCid(), .code, .text)
		Do $$$AssertEquals(code, 200, kpi_", posted by this test, is removed again")
	}
	If flag '= "" Do ..Check(part, (flag = "true"), .counts, 0)
	If hadIssued { Set ^Contrast.KpiIssued("Product", part) = issued } Else { Kill ^Contrast.KpiIssued("Product", part) }
	Do ..CleanTest(ws)
}

/// Writes the part's flag <var>value</var> on its product record, rebuilds the decision cube and, when
/// <var>check</var> is 1, forces the decision KPI's check, whose four counts come back in <var>counts</var>. Returns 0
/// after a failed assertion.
Method Check(part As %String, value As %Boolean, Output counts As %DynamicObject, check As %Boolean = 1) As %Boolean
{
	Set counts = "", cid = ..NewCid()
	Set sc = ##class(Contrast.Product.Attributes).SetFlag("products", part, "contrastDecisionRequired", value, cid, .code, .text)
	Quit:'$$$AssertTrue($$$ISOK(sc) && (text = ""), "setup: the flag of "_part_" is written "_value_" ("_$Get(text)_")") 0
	Quit:'$$$AssertStatusOK(##class(%DeepSee.Utils).%BuildCube("ContrastDecisionProduct", 0, 0), "setup: the decision cube is rebuilt") 0
	Quit:'check 1
	Set sc = ##class(Contrast.Product.Kpi).ForceIssueCheck("ContrastDecisionRequired", cid, .code, .text, .counts)
	Quit $$$AssertTrue($$$ISOK(sc) && (code >= 200) && (code <= 299) && $IsObject(counts), "setup: the check answers 2xx (HTTP "_code_" "_text_")")
}

/// Writes a shortage decision issue <var>id</var> of the test workspace <var>ws</var>, of evidence revision
/// <var>revision</var>, raising on the KPI's route with no product issue and with its analysis operation pending, and
/// makes it the current one of its episode.
ClassMethod KpiRow(ws As %String, id As %String, revision As %Integer)
{
	Set cid = ..NewCid(), episode = "se-1-"_$Piece(id, "-", 3)_"-1"
	Quit:'##class(Contrast.Workspace).Lock(ws)
	Try {
		TStart
		Set operationId = ""
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(ws, 1, .operationId, "analysis", "decision_issue", id, "pending", cid))
		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = ws, row.generation = 1, row.id = id, row.subjectKind = "shortage", row.episodeId = episode
		Set row.evidenceRevision = revision, row.route = "kpi", row.simulated = 0, row.state = "raising"
		Set row.decisionDigest = "test", row.legalOptions = "A,B,C", row.rulesPick = "ask_dock"
		Set row.analysisOperationId = operationId, row.raisedAt = ..Utc(0), row.correlationId = cid
		$$$ThrowOnError(row.%Save())
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.ShortageEpisode SET lastDecisionIssueId = ?, evidenceRevision = ? WHERE workspaceId = ? AND id = ?", id, revision, ws, episode)
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock(ws)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
}

/// The decision issue <var>id</var> of <var>ws</var>, read fresh.
ClassMethod RowOf(ws As %String, id As %String) As Contrast.Data.DecisionIssue
{
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(ws, id, 0)
	If $IsObject(row) Do row.%Reload()
	Quit row
}

/// The hand-offs of <var>kind</var> on the object <var>objectId</var> in <var>ws</var>, in state <var>state</var> when
/// one is given.
ClassMethod KindOf(ws As %String, kind As %String, objectId As %String, state As %String = "") As %Integer
{
	Set sql = "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = ? AND objectId = ?"_$Select(state '= "": " AND state = ?", 1: "")
	Set rs = $Select(state '= "": ##class(%SQL.Statement).%ExecDirect(, sql, ws, kind, objectId, state), 1: ##class(%SQL.Statement).%ExecDirect(, sql, ws, kind, objectId))
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

/// The note in the payload of the newest hand-off of <var>kind</var> on the object <var>objectId</var> in <var>ws</var>.
ClassMethod NoteOf(ws As %String, kind As %String, objectId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 payload FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = ? AND objectId = ? ORDER BY createdAt DESC, %ID DESC", ws, kind, objectId)
	Quit:'rs.%Next() ""
	Quit {}.%FromJSON(rs.%GetData(1)).%Get("note")
}

/// The details of the audit rows of <var>type</var> on the decision issue <var>id</var> in <var>ws</var>, joined.
ClassMethod AuditDetail(ws As %String, type As %String, id As %String) As %String
{
	Set out = "", rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ? AND objectId = ?", ws, type, id)
	While rs.%Next() { Set out = out_rs.%GetData(1) }
	Quit out
}

/// A column of the hand-off <var>id</var> of <var>ws</var>, read by SQL.
ClassMethod ColOf(ws As %String, id As %String, column As %String) As %String
{
	Quit ##class(Contrast.Test.API).Column(column, ws, id)
}

/// The calls of <var>calls</var> (as <method>Calls</method> gives them) that name the issue <var>uid</var>, in order.
/// <var>others</var> counts the other issues that were asked for an analysis, which the same passes raised, and
/// <var>otherCreates</var> those that were created first, each read as missing just before.
ClassMethod CallsNaming(calls As %String, uid As %String, Output others As %Integer, Output otherCreates As %Integer) As %String
{
	Set own = "", others = 0, otherCreates = 0
	For i = 1:1:$Length(calls, ",") {
		Set call = $Piece(calls, ",", i)
		If call [ uid {
			Set own = own_$Select(own = "": "", 1: ",")_call
		} ElseIf call [ "/runissueanalysis/" {
			Set other = $Piece($Piece(call, "/runissueanalysis/", 2), " ")
			Set:'$Data(seen(other)) seen(other) = "", others = others + 1
		} ElseIf (call [ "/scdata/v1/issues/") && ($Piece(call, " ", 3) = "404") {
			Set otherCreates = otherCreates + 1
		}
	}
	Quit own
}

/// How many product calls written after <var>mark</var>, whatever their correlation id, hold <var>text</var>: the
/// read of whether a KPI is posted carries none.
ClassMethod CallsOf(mark As %Integer, text As %String) As %Integer
{
	Set n = 0, rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? ORDER BY ID", mark)
	While rs.%Next() {
		Set line = ##class(Contrast.Test.API).Parse(rs.%GetData(1))
		Continue:'$IsObject(line)
		Set:(line.event = "product_call")&&(line.detail [ text) n = n + 1
	}
	Quit n
}

/// The stored value of setting <var>name</var>, the issue route unless named, for <method>SetRoute</method>: "" when
/// no value is stored.
ClassMethod Route(name As %String = "CONTRAST_ISSUE_ROUTE") As %String
{
	Quit $Select($Data(^Contrast.Config("setting", name), value) # 2: $ListBuild(value), 1: "")
}

/// Puts back the stored value of setting <var>name</var> that <method>Route</method> gave.
ClassMethod SetRoute(saved As %String, name As %String = "CONTRAST_ISSUE_ROUTE")
{
	If saved = "" { Kill ^Contrast.Config("setting", name) } Else { Set ^Contrast.Config("setting", name) = $List(saved) }
}

/// The uids of the product's issues of KPI <var>kpi</var>, whatever their status; only those on part <var>part</var>
/// when one is given, and only those not closed when <var>open</var> is 1.
ClassMethod KpiIssueIds(kpi As %String, part As %String = "", open As %Boolean = 0) As %List
{
	Set sql = "SELECT uid FROM SC_Data.Issue WHERE triggerType = 'KPI' AND triggerObjectId = ?"_$Select(open: " AND status <> 'closed'", 1: "")
	Set rs = $Select(part = "": ##class(%SQL.Statement).%ExecDirect(, sql, kpi), 1: ##class(%SQL.Statement).%ExecDirect(, sql_" AND impactedObjectId = ?", kpi, part)), ids = ""
	While rs.%Next() { Set ids = ids_$ListBuild(rs.uid) }
	Quit ids
}

/// The uids of <var>ids</var> that are not in <var>before</var>, in their order.
ClassMethod Added(ids As %List, before As %List) As %List
{
	Set out = ""
	For i = 1:1:$ListLength(ids) {
		Set:'$ListFind(before, $List(ids, i)) out = out_$ListBuild($List(ids, i))
	}
	Quit out
}

/// The number a kpi_check_forced line gives before <var>what</var> ("issues raised", "found open"), as in
/// "2 records counted, 2 issues raised, 0 found open, 0 closed"; -1 when the line does not give it.
ClassMethod Count(line As %String, what As %String) As %Integer
{
	Quit:'(line [ (" "_what)) -1
	Set head = $Piece(line, " "_what, 1)
	Quit +$Piece(head, " ", $Length(head, " "))
}

/// Removes the product's issues of KPI <var>kpi</var> that are not in <var>before</var>, once their analysis has
/// ended, and asserts that the issues left are those of <var>before</var>. A closed issue of the KPI left on the part
/// would keep the product from raising another for it.
Method RemoveKpiIssues(kpi As %String, before As %List)
{
	Set ids = ..KpiIssueIds(kpi)
	For i = 1:1:$ListLength(ids) {
		Set uid = $List(ids, i)
		Continue:$ListFind(before, uid)
		Set deadline = $ZHorolog + ..#ANALYSISWAIT, code = 0
		While $ZHorolog < deadline {
			Set code = ..Delete(uid)
			Quit:(code = 200)||(code = 404)
			Hang 2
		}
		Do $$$AssertEquals(code, 200, "the issue "_uid_" the check raised is removed")
	}
	Set left = ..KpiIssueIds(kpi), extra = 0
	For i = 1:1:$ListLength(left) { Set:'$ListFind(before, $List(left, i)) extra = extra + 1 }
	Do $$$AssertEquals(extra, 0, "the issues of "_kpi_" are those before the test")
}

/// Deletes the product's issue <var>uid</var> with the production credential and answers the HTTP status. Only a test
/// deletes an issue.
ClassMethod Delete(uid As %String) As %Integer
{
	Set base = ##class(Contrast.Setup).Setting("CONTRAST_PRODUCT_API_BASE"), rest = $Piece(base, "://", 2, *)
	Set scheme = $ZConvert($Piece(base, "://"), "L"), hostPort = $Piece(rest, "/")
	Set credential = ##class(Ens.Config.Credentials).%OpenId("ContrastProductAPI")
	Set request = ##class(%Net.HttpRequest).%New()
	// The address as the product's client reads it: the port given, else the scheme's own.
	Set request.Server = $Piece(hostPort, ":"), request.Port = $Select($Piece(hostPort, ":", 2) '= "": $Piece(hostPort, ":", 2), scheme = "https": 443, 1: 80)
	If scheme = "https" Set request.Https = 1, request.SSLConfiguration = "ISC.FeatureTracker.SSL.Config"
	Set request.Username = credential.Username, request.Password = credential.Password, request.Timeout = 15
	Quit:$$$ISERR(request.Send("DELETE", "/"_$Piece(rest, "/", 2, *)_"/scdata/v1/issues/"_$ZConvert(uid, "O", "URL"))) 0
	Quit request.HttpResponse.StatusCode
}

/// Removes the base workspace's hand-off rows <var>ids</var> a test queued.
ClassMethod RemoveRows(ids As %List)
{
	For i = 1:1:$ListLength(ids) {
		Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND id = ?", $List(ids, i))
	}
}

/// The decision task offers no actions of its own, and its text says where the decision is made: on Contrast's page,
/// at the shortage's address there. Told by its role, it is still found as a decision task, never as an inspection
/// task, and the calls that name no kind still find it.
Method TestNoActionsDecisionTask()
{
	Try {
		Quit:'..ReachAwaiting(.row)
		Set subject = "base/"_row.id
		Set task = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision")
		Quit:'$$$AssertTrue(task '= "", "the open decision task is found by its subject and kind")
		Set response = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task, 0)
		Do $$$AssertEquals(response.%Actions, "", "it offers no actions of its own")
		Do $$$AssertEquals(..RoleName(response), "ContrastDecisions", "it went to ContrastDecisions")
		Do $$$AssertEquals(..RowOf("base", row.id).workflowTaskId, task, "the decision issue recorded its task when the task was made")
		// The address the install's closing line printed, built from the container's own settings.
		Set address = ..ClosingAddress(row.episodeId)
		Do $$$AssertEquals(##class(Contrast.Shortage).PageAddress(row.episodeId), address, "the shortage's address is the page's, as the closing line gives it")
		Do $$$AssertTrue(response.%Message [ ("Decide on Contrast's page: "_address), "the task's text says the decision is made on the page, at its address ("_address_")")
		Do $$$AssertTrue(response.%Message [ ##class(Contrast.Shortage).#TASKWORDS, "and that an answer in the worklist is not the decision")
		Do $$$AssertTrue(response.%Message [ ("cid "_row.correlationId), "and keeps the correlation id")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection"), "", "it is never taken for an inspection task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject), task, "and the calls that name no kind still find it")
	} Catch ex {
		Do $$$AssertFailure("TestNoActionsDecisionTask raised "_ex.DisplayString())
	}
}

/// An answer given in the product's worklist is not the decision: the worklist's own answer to a task with no
/// actions (Approve) and a choice letter each fail the decision issue, its failureCause naming the worklist, with the
/// decision operation the failure made read with the sentence that says where decisions are made, and handoff_failed
/// audited with the cause worklist. The product may carry the answer out itself at its next full minute and close its
/// issue with it, or not yet, so both are accepted as the retry's own plan reads them: an issue still waiting has its
/// close queued, one the product closed already with the answer has none. Each time the retry recovers the decision
/// issue: a new issue on its own uid and a new decision task open. Each answer logs which of the two it met.
Method TestWorklistAnswerFails()
{
	Try {
		Quit:'..ReachAwaiting(.row)
		For answer = "Approve", "A" {
			Set task = ##class(Contrast.Product.Workflow).FindOpenTask("base/"_row.id, "decision")
			Quit:'$$$AssertTrue(task '= "", "the decision task is open before the answer "_answer)
			Set before = $Length(..AuditDetail("base", "handoff_failed", row.id), "worklist")
			Set response = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task)
			Set sc = ##class(EnsLib.Workflow.Engine).CompleteTask(response, answer)
			Quit:'$$$AssertStatusOK(sc, "the task is answered "_answer_" as the worklist's form answers it")
			Set deadline = $ZHorolog + 60
			While ($ZHorolog < deadline) && (..State(row.id) = "awaiting_decision") { Hang 1 }
			Quit:'$$$AssertEquals(..State(row.id), "failed", "the answer "_answer_" given in the worklist fails the decision issue")
			Set failed = ..RowOf("base", row.id)
			Do $$$AssertEquals(##class(Contrast.API.Shortages).FailureCause("base", failed.generation, row.id, failed.state), "worklist", "its failureCause names the worklist")
			Set detail = ..AuditDetail("base", "handoff_failed", row.id)
			Do $$$AssertEquals($Length(detail, "worklist"), before + 1, "handoff_failed is audited once more, with the cause worklist")
			Set operationId = ..DecisionOperation(row.id)
			Set view = ##class(Contrast.Shortage).OperationView("base", operationId)
			Do $$$AssertEquals(view.kind_" "_view.state_" "_view.error.code, "decision failed product_call_failed", "the failure made a decision operation of its own, failed")
			Do $$$AssertEquals(view.error.message, "The task was answered in Supply Chain Orchestrator's worklist. Decisions are made here: try again to open a new one.", "read with the sentence that says where a decision is made")
			Do $$$AssertEquals(..HandoffOf(row.id, "decision_complete"), "", "nothing was sent to the product as a choice")
			Set oldUid = failed.productIssueUid
			Set met = ..IssueSeen(oldUid)
			Quit:'..Recover(row.id)
			Set again = ..RowOf("base", row.id)
			Do $$$AssertTrue(again.productIssueUid '= oldUid, "the retry raised a new issue of its own ("_again.productIssueUid_")")
			Set closes = ..KindOf("base", "decision_task_cancel", oldUid)
			If closes = 1 {
				Do $$$AssertTrue($Piece(met, " ") '= "closed", "a close was queued only for an issue the product had not closed before the retry ("_met_")")
				Do $$$LogMessage("Answer "_answer_": the product's issue "_oldUid_" was still waiting when the retry read it ("_met_" before the retry), so its close was queued")
			} Else {
				Do $$$AssertEquals(closes, 0, "the retry queued at most one close of the issue answered in the worklist")
				Do $$$AssertEquals(..IssueSeen(oldUid), "closed bpl "_answer, "with no close queued, the product had closed its issue already, carrying out the answer "_answer)
				Do $$$LogMessage("Answer "_answer_": the product had closed its issue "_oldUid_" with the answer when the retry read it ("_met_" before the retry), so no close was queued")
			}
			Set next = ##class(Contrast.Product.Workflow).FindOpenTask("base/"_row.id, "decision")
			Do $$$AssertTrue((next '= "") && (next '= task), "Try again opened a new decision task ("_next_")")
			Do $$$AssertEquals(again.workflowTaskId, next, "and the decision issue records it")
		}
	} Catch ex {
		Do $$$AssertFailure("TestWorklistAnswerFails raised "_ex.DisplayString())
	}
}

/// The product's issue <var>uid</var> as its own tables hold it: its status, how it was resolved, and the action its
/// latest analysis took, separated by spaces.
ClassMethod IssueSeen(uid As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 i.status, i.resolutionType, a.actionTaken FROM SC_Data.Issue i LEFT JOIN SC_Core_Data_Internal.IssueAnalysis a ON a.issueId = i.ID WHERE i.uid = ? ORDER BY a.ID DESC", uid)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): rs.%GetData(1)_" "_rs.%GetData(2)_" "_rs.%GetData(3), 1: "(none)")
}

/// The status of the latest analysis of the product's issue <var>uid</var>, read from the product's own tables once a
/// second until it is no longer running or <var>seconds</var> have passed; "" when the issue has none.
ClassMethod Analysed(uid As %String, seconds As %Integer) As %String
{
	Set deadline = $ZHorolog + seconds
	For {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 a.status FROM SC_Core_Data_Internal.IssueAnalysis a, SC_Data.Issue i WHERE a.issueId = i.ID AND i.uid = ? ORDER BY a.ID DESC", uid)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		Set status = $Select(rs.%Next(): rs.%GetData(1), 1: "")
		Quit:'..Running(status)
		Quit:($ZHorolog '< deadline)
		Hang 1
	}
	Quit status
}

/// 1 for an analysis status of the product's that means the analysis is still running.
ClassMethod Running(status As %String) As %Boolean
{
	Quit ''$ListFind($ListBuild("created", "in progress", "running custom bp", "awaiting sam run", "running sam"), status)
}

/// An answer the process could not record because the workspace stayed busy through every attempt of its last step is
/// kept, not lost: with another process holding the base workspace's lock, an answer given in the worklist leaves
/// <code>^Contrast.KeptChoice(uid)</code> holding the callbacks' class, the step <code>failed</code>, the answer, the
/// failure's sentence and the UTC time, and the decision issue unchanged. Once the lock is free, the callback the
/// step would have called, named by the node as the worker's pass calls it, records the failure with the cause
/// worklist. The process keeps a choice of the step <code>decided</code> in the same shape, with no failure.
Method TestKeptAnswer()
{
	Set uid = "", zone = $ZTimeZone
	Try {
		Quit:'..ReachAwaiting(.row)
		Quit:'..Settled()
		Set uid = row.productIssueUid
		Set task = ##class(Contrast.Product.Workflow).FindOpenTask("base/"_row.id, "decision")
		Quit:'$$$AssertTrue(task '= "", "the decision task is open")
		Kill ^Contrast.KeptChoice(uid)
		Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
		Set hold = ((##class(Contrast.BP.ShortageAnalysis).#RETRIES + 1) * (wait + 1)) + 20
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.API).HoldLock("base", hold, $Job)
		Quit:'$$$AssertEquals($System.Event.Wait("", 20), 1, "another process holds the base workspace's lock")
		Set response = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task)
		Quit:'$$$AssertStatusOK(##class(EnsLib.Workflow.Engine).CompleteTask(response, "Approve"), "the task is answered in the worklist")
		Set deadline = $ZHorolog + hold
		While ($ZHorolog < deadline) && '$Data(^Contrast.KeptChoice(uid)) { Hang 1 }
		Set kept = $Get(^Contrast.KeptChoice(uid))
		Quit:'$$$AssertTrue($ListValid(kept) && ($ListLength(kept) = 5), "the answer is kept once the workspace stayed busy")
		Do $$$AssertEquals($List(kept, 1)_" "_$List(kept, 2)_" "_$List(kept, 3), "Contrast.Shortage failed Approve", "with the callbacks' class, the step and the answer")
		Do $$$AssertTrue($List(kept, 4) [ "worklist", "and the failure's sentence ("_$List(kept, 4)_")")
		Do $$$AssertTrue($List(kept, 5) ? 4N1"-"2N1"-"2N1" "2N1":"2N1":"2N, "and when, in UTC ("_$List(kept, 5)_")")
		Do $$$AssertEquals(..State(row.id), "awaiting_decision", "nothing is recorded while the workspace is busy")
		Quit:'$$$AssertEquals($System.Event.Wait("", hold + 10), 1, "the other process let the lock go")
		// What the worker's pass does with the node, in a process of its own as the worker's is.
		Kill ^IRIS.Temp.ContrastHandoffTest("swept")
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.DecisionHandoffs).Sweep(uid, $Job)
		Do $$$AssertEquals($System.Event.Wait("", 30), 1, "the stand-in for the worker's pass ended")
		Set answer = $Get(^IRIS.Temp.ContrastHandoffTest("swept"))
		Do $$$AssertEquals(answer, "go", "the callback the step would have called records the kept answer ("_answer_", the row "_..State(row.id)_")")
		Do $$$AssertEquals(..State(row.id), "failed", "the decision issue reads failed")
		Do $$$AssertTrue(..AuditDetail("base", "handoff_failed", row.id) [ """cause"":""worklist""", "with the cause worklist")
		Kill ^Contrast.KeptChoice(uid)
		// The step decided keeps the letter, with no failure, and the time in UTC whatever the process's own time zone:
		// this process is put two hours away from UTC while it keeps the answer.
		Set $ZTimeZone = $Select(zone = -120: 120, 1: -120)
		Do ##class(Contrast.BP.ShortageAnalysis).KeepAnswer(uid, "decided", "B", "unused", row.id, "base", row.generation)
		Set utc = $ZDateTime($ZTimeStamp, 3, 1, 0)
		Set $ZTimeZone = zone
		Set kept = $Get(^Contrast.KeptChoice(uid))
		Do $$$AssertEquals($List(kept, 1)_" "_$List(kept, 2)_" "_$List(kept, 3)_" ["_$List(kept, 4)_"]", "Contrast.Shortage decided B []", "a choice of the step decided is kept with its letter and no failure")
		Do $$$AssertTrue(..SecondsApart($List(kept, 5), utc) <= 5, "kept with the time in UTC, not in the process's own time zone ("_$List(kept, 5)_", UTC "_utc_")")
		Kill ^Contrast.KeptChoice(uid)
		Quit:'..Recover(row.id)
	} Catch ex {
		Do $$$AssertFailure("TestKeptAnswer raised "_ex.DisplayString())
	}
	Set $ZTimeZone = zone
	Kill:uid'="" ^Contrast.KeptChoice(uid)
}

/// A page's choice the process could not record because the workspace stayed busy through every attempt of its step
/// decided is kept, not lost: with another process holding the base workspace's lock from just after the choice was
/// accepted, the worker's pass sends the choice (no lock is held for that call), the product completes the task with
/// its letter, and <code>^Contrast.KeptChoice(uid)</code> holds the callbacks' class, the step <code>decided</code>, the
/// letter, no failure and the time, while the decision issue is still deciding. Once the lock is free, the callback
/// the node names, called as the worker's pass calls it, records the decision, and the choice's hand-off is then
/// delivered. The lock wait is one second for the test, so all of it ends within the choice's deadline. Before the
/// choice is sent, every hand-off of the base workspace still waiting is run to its end (<method>Drained</method>).
Method TestKeptChoice()
{
	Set uid = "", saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_LOCK_WAIT_SECONDS")
	Kill ^IRIS.Temp.ContrastHandoffTest("release")
	Try {
		Quit:'..ReachAwaiting(.row)
		Quit:'..Settled()
		Quit:'..Drained()
		Set uid = row.productIssueUid, letter = ##class(Contrast.Evidence).Letter(row.rulesPick)
		Quit:'$$$AssertTrue(letter '= "", "the rules' pick has a letter ("_row.rulesPick_")")
		Kill ^Contrast.KeptChoice(uid)
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", 1)
		Set code = ..Decide(row, ..Key(), ..NewCid(), .body)
		Quit:'$$$AssertEquals(code, 202, "the page's choice is accepted")
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.DecisionHandoffs).HoldUntilReleased("base", ..#DECISIONWAIT, $Job)
		Quit:'$$$AssertEquals($System.Event.Wait("", 20), 1, "another process holds the base workspace's lock")
		Set deadline = $ZHorolog + 50
		While ($ZHorolog < deadline) && '$Data(^Contrast.KeptChoice(uid)) {
			Do ##class(Contrast.BS.HandoffWorker).TestRun()
			Hang 1
		}
		Set kept = $Get(^Contrast.KeptChoice(uid))
		Set ^IRIS.Temp.ContrastHandoffTest("release") = 1
		Quit:'$$$AssertTrue($ListValid(kept) && ($ListLength(kept) = 5), "the choice is kept once the workspace stayed busy")
		Do $$$AssertEquals($List(kept, 1)_" "_$List(kept, 2)_" "_$List(kept, 3)_" ["_$List(kept, 4)_"]", "Contrast.Shortage decided "_letter_" []", "with the callbacks' class, the step decided, the choice's letter and no failure")
		Do $$$AssertTrue(..SecondsApart($List(kept, 5), $ZDateTime($ZTimeStamp, 3, 1, 0)) <= 120, "and when, in UTC ("_$List(kept, 5)_")")
		Do $$$AssertEquals(..State(row.id), "deciding", "nothing is recorded while the workspace is busy")
		Quit:'$$$AssertEquals($System.Event.Wait("", 20), 1, "the other process let the lock go")
		Kill ^IRIS.Temp.ContrastHandoffTest("swept")
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.DecisionHandoffs).Sweep(uid, $Job)
		Do $$$AssertEquals($System.Event.Wait("", 30), 1, "the stand-in for the worker's pass ended")
		Set answer = $Get(^IRIS.Temp.ContrastHandoffTest("swept"))
		Do $$$AssertEquals(answer, "go", "the callback the step would have called records the kept choice ("_answer_")")
		Do $$$AssertEquals(..State(row.id), "decided", "the decision issue reads decided")
		Kill ^Contrast.KeptChoice(uid)
		Do ##class(Contrast.Test.API).RestoreSettings(saved)
		Quit:'..Deliver(row.id, "decision_complete", ..#DECISIONWAIT)
		Do ..Settle(row.id)
	} Catch ex {
		Do $$$AssertFailure("TestKeptChoice raised "_ex.DisplayString())
	}
	Set ^IRIS.Temp.ContrastHandoffTest("release") = 1
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Kill:uid'="" ^Contrast.KeptChoice(uid)
}

/// Runs the worker until no shortage decision issue of the base workspace is still raising or analysing and no raise
/// of the base workspace is still queued or running, at most <parameter>ANALYSISWAIT</parameter> seconds. A day's review may raise the decisions of other parts too, and their
/// analysis processes ask for the workspace's lock until their tasks are open; a test that holds the lock waits for
/// them first, so that only the process it is about is kept waiting, and a test that counts the issues raised waits
/// until each is linked. Returns 0 after a failed assertion.
Method Settled() As %Boolean
{
	Set deadline = $ZHorolog + ..#ANALYSISWAIT, open = ""
	While $ZHorolog < deadline {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, state FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND subjectKind = 'shortage' AND state IN ('raising', 'analysing') ORDER BY id")
		Set open = ""
		While rs.%Next() { Set open = open_$Select(open = "": "", 1: ", ")_rs.%GetData(1)_" "_rs.%GetData(2) }
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, objectId FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'decision_issue_raise' AND state IN ('queued', 'running') ORDER BY id")
		While rs.%Next() { Set open = open_$Select(open = "": "", 1: ", ")_"raise "_rs.%GetData(1)_" of "_rs.%GetData(2) }
		Quit:open=""
		Hang 1
	}
	Quit $$$AssertEquals(open, "", "no other decision issue of the base workspace is still raising or analysing, and no raise is waiting")
}

/// Runs the worker until no hand-off of the base workspace is queued or running. The methods before can leave a
/// hand-off waiting for a later attempt, such as the cancel of a product issue a retry replaced. Met while a test holds
/// the workspace's lock, such a row is claimed and run, its record waits for the lock and is put back due two seconds
/// later, so one pass keeps finding a due row and runs to its limit while the test waits on that pass. The wait lasts
/// at least <parameter>ANALYSISWAIT</parameter> seconds, and while a row is put back for a later attempt it goes on
/// until 30 seconds past the latest attempt a queued row is due for, so a row put back again near the end still gets
/// its attempt; never more than twice <parameter>ANALYSISWAIT</parameter>, since the worker's backoff and its limit of
/// attempts end every row. Returns 0 after a failed assertion.
Method Drained() As %Boolean
{
	Set started = $ZHorolog, deadline = started + ..#ANALYSISWAIT, cap = started + (2 * ..#ANALYSISWAIT), open = "", first = ""
	While $ZHorolog < deadline {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, kind, state FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND state IN ('queued', 'running') ORDER BY id")
		Set open = ""
		While rs.%Next() { Set open = open_$Select(open = "": "", 1: ", ")_rs.%GetData(1)_" "_rs.%GetData(2)_" "_rs.%GetData(3) }
		Set:first="" first = $Select(open = "": "none", 1: open)
		Quit:open=""
		// The table keeps due times in UTC, so the seconds to the latest one are counted from UTC now.
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(nextAttemptAt) AS due FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND state = 'queued'")
		Set due = $Select(rs.%Next(): rs.due, 1: "")
		Set h = $Select(due = "": "", 1: $ZDateTimeH(due, 3, , , , , , , , ""))
		If h '= "" {
			Set ts = $ZTimeStamp, until = $ZHorolog + ((+h * 86400) + $Piece(h, ",", 2)) - ((+ts * 86400) + ($Piece(ts, ",", 2) \ 1)) + 30
			Set:until>deadline deadline = $Select(until > cap: cap, 1: until)
		}
		Hang 1
	}
	Do:first'="none" $$$LogMessage("waited "_$Justify($ZHorolog - started, 0, 1)_" s for the base workspace's hand-offs to end ("_first_")")
	Quit $$$AssertEquals(open, "", "no hand-off of the base workspace is still queued or running")
}

/// Holds workspace <var>workspaceId</var>'s lock, run as a job, until the test sets
/// <code>^IRIS.Temp.ContrastHandoffTest("release")</code> or <var>seconds</var> have passed; signals <var>parent</var>
/// once the lock is held, and again once it is let go.
ClassMethod HoldUntilReleased(workspaceId As %String, seconds As %Integer, parent As %Integer)
{
	If ##class(Contrast.Workspace).Lock(workspaceId) {
		Do $System.Event.Signal(parent)
		Set until = $ZHorolog + seconds
		While '$Data(^IRIS.Temp.ContrastHandoffTest("release")) && ($ZHorolog < until) { Hang 0.2 }
		Do ##class(Contrast.Workspace).Unlock(workspaceId)
	}
	Do $System.Event.Signal(parent)
}

/// How many seconds lie between two times written <code>YYYY-MM-DD hh:mm:ss</code>.
ClassMethod SecondsApart(one As %String, other As %String) As %Integer
{
	Set a = $ZDateTimeH(one, 3, 1), b = $ZDateTimeH(other, 3, 1)
	Quit $ZAbs((($Piece(a, ",") - $Piece(b, ",")) * 86400) + $Piece(a, ",", 2) - $Piece(b, ",", 2))
}

/// The page's address of shortage <var>episodeId</var> as the install's closing line gives the page's address, built
/// from the container's own environment by the closing line's rule: on the Docker route
/// <code>http://&lt;host&gt;:&lt;CONTRAST_WEB_PORT, 8080 when unset&gt;/contrast/</code>, the host
/// <method>HostOf</method> the bind address; on the package manager's route the page's path at the Management Portal's
/// address.
ClassMethod ClosingAddress(episodeId As %String) As %String
{
	Set view = "#/shortages/"_episodeId
	If $Get(^Contrast.Config("route")) '= "docker" Quit "/contrast/index.html"_view_" at this instance's Management Portal address"
	Set port = $SYSTEM.Util.GetEnviron("CONTRAST_WEB_PORT")
	Set:port="" port = 8080
	Quit "http://"_..HostOf($SYSTEM.Util.GetEnviron("CONTRAST_BIND_ADDRESS"))_":"_port_"/contrast/"_view
}

/// The host the closing line prints for bind address <var>bind</var>: <code>localhost</code> for none, a loopback
/// address or every address; an IPv6 address in brackets; any other address as it is.
ClassMethod HostOf(bind As %String) As %String
{
	If (bind = "") || ($Extract(bind, 1, 4) = "127.") || (bind = "localhost") || (bind = "0.0.0.0") Quit "localhost"
	If (bind = "::") || (bind = "[::]") || (bind = "::1") || (bind = "[::1]") Quit "localhost"
	If ($Extract(bind) = "[") && ($Extract(bind, *) = "]") Quit bind
	If bind [ ":" Quit "["_bind_"]"
	Quit bind
}

/// The shortage's address on the page for each kind of bind address and port setting: a loopback, every address
/// (IPv4 and IPv6, with and without brackets) and none give localhost; a LAN address is given as it is; an IPv6
/// address in brackets; the port is the one set, and a setting that is not a port number gives 8080. On the package
/// manager's route the address is the page's path at the Management Portal's address. A task's message gives the same
/// address, except on the public demo, where it gives the shortage's path on the page and the page's address is left
/// as it is. The settings and the route are put back afterwards.
Method TestPageAddress()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_WEB_PORT,CONTRAST_BIND_ADDRESS,CONTRAST_DEMO")
	Set route = $Get(^Contrast.Config("route")), id = "se-1-PARTX-1", view = "/contrast/#/shortages/"_id
	Try {
		Set ^Contrast.Config("route") = "docker"
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_WEB_PORT", "26123")
		For case = $ListBuild("", "localhost"), $ListBuild("127.0.0.1", "localhost"), $ListBuild("127.0.1.1", "localhost"), $ListBuild("0.0.0.0", "localhost"), $ListBuild("::", "localhost"), $ListBuild("[::]", "localhost"), $ListBuild("::1", "localhost"), $ListBuild("[::1]", "localhost"), $ListBuild("192.168.1.20", "192.168.1.20"), $ListBuild(" 10.0.0.7 ", "10.0.0.7"), $ListBuild("fd00::5", "[fd00::5]"), $ListBuild("[fd00::5]", "[fd00::5]") {
			Set bind = $List(case, 1)
			Do ##class(Contrast.Test.API).PutSetting("CONTRAST_BIND_ADDRESS", bind)
			Do $$$AssertEquals(##class(Contrast.Shortage).PageAddress(id), "http://"_$List(case, 2)_":26123"_view, "the bind address """_bind_""" gives the host "_$List(case, 2))
		}
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_BIND_ADDRESS", "")
		For port = "80a", "", "123456" {
			Do ##class(Contrast.Test.API).PutSetting("CONTRAST_WEB_PORT", port)
			Do $$$AssertEquals(##class(Contrast.Shortage).PageAddress(id), "http://localhost:8080"_view, "the port setting """_port_""" gives the page's default port")
		}
		Set ^Contrast.Config("route") = "package"
		Do $$$AssertEquals(##class(Contrast.Shortage).PageAddress(id), "/contrast/index.html#/shortages/"_id_" at this instance's Management Portal address", "on the package manager's route the page's path at the Management Portal's address")
		// A task's message gives the same address on an installation. On the public demo the instance is published at
		// an address inside the demo's host: the message gives the page's path, while the page's address itself, which
		// the start's own lines print, stays as the settings give it.
		Set ^Contrast.Config("route") = "docker"
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_WEB_PORT", "8080")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_BIND_ADDRESS", "10.88.0.2")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DEMO", "0")
		Do $$$AssertEquals(##class(Contrast.Shortage).TaskAddress(id), "http://10.88.0.2:8080"_view, "on an installation the task's address is the page's")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DEMO", "1")
		Do $$$AssertEquals(##class(Contrast.Shortage).TaskAddress(id), view, "on the demo the task's address is the shortage's path on the page")
		Do $$$AssertEquals(##class(Contrast.Shortage).PageAddress(id), "http://10.88.0.2:8080"_view, "and the page's address the start prints is unchanged")
		Set ^Contrast.Config("route") = "package"
		Do $$$AssertEquals(##class(Contrast.Shortage).TaskAddress(id), view, "on the demo the path, whatever the route")
	} Catch ex {
		Do $$$AssertFailure("TestPageAddress raised "_ex.DisplayString())
	}
	If route = "" {
		Kill ^Contrast.Config("route")
	} Else {
		Set ^Contrast.Config("route") = route
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
}

/// What the worker's pass does with the answer kept for issue <var>uid</var>, run as a job: calls the callback the
/// node names, keeps its answer and signals <var>parent</var>.
ClassMethod Sweep(uid As %String, parent As %Integer)
{
	Set kept = $Get(^Contrast.KeptChoice(uid)), answer = "(nothing kept)"
	If kept '= "" {
		Set answer = $Select($List(kept, 2) = "failed": $ClassMethod($List(kept, 1), "AnalysisFailed", uid, $List(kept, 4)), 1: $ClassMethod($List(kept, 1), "DecisionCompleted", uid, $List(kept, 3)))
	}
	Set ^IRIS.Temp.ContrastHandoffTest("swept") = answer
	Do $System.Event.Signal(parent)
}

/// The product's request for the analysis of a shortage issue delivered a second time, with the same analysis record,
/// once while the decision task is open and once while the page's choice is being sent: each delivery ends at its
/// first step. The row keeps its state, the one decision task stays open, the record keeps its scenarios and no
/// "no action" is saved over it, and nothing is audited. The decision then completes as usual.
Method TestDuplicateAnalysis()
{
	Try {
		Quit:'..ReachAwaiting(.row)
		Set subject = "base/"_row.id, uid = row.productIssueUid
		Set task = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision")
		Set record = ..AnalysisRecord(uid)
		Quit:'$$$AssertTrue((task '= "") && (record '= ""), "the decision task is open and the product's request named the analysis record")
		Set scenarios = ..Scenarios(record)
		Do $$$AssertTrue(scenarios > 0, "the analysis record holds its scenarios ("_scenarios_")")
		For state = "awaiting_decision", "deciding" {
			If state = "deciding" {
				Set code = ..Decide(row, ..Key(), ..NewCid(), .body)
				Quit:'$$$AssertEquals(code, 202, "the page's choice is accepted")
			}
			Set audits = ..CountOf("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE objectId = ?", row.id)
			Quit:'..Duplicate(uid, record)
			Do $$$AssertEquals(..State(row.id), state, "after a second delivery the decision issue is still "_state)
			Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision")_" "_..Tasks(subject), task_" 1", "its decision task is still the one task on the subject, open")
			Do $$$AssertTrue(..Resolution(record) '= "noAction", "no action is not saved over the analysis that holds the task ("_..Resolution(record)_")")
			Do $$$AssertEquals(..Scenarios(record), scenarios, "no scenario is written again")
			Do $$$AssertEquals(..CountOf("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE objectId = ?", row.id), audits, "and nothing is audited")
		}
		Quit:'..Deliver(row.id, "decision_complete", ..#DECISIONWAIT)
		Do $$$AssertEquals(..State(row.id), "decided", "the decision then completes as usual")
		Do ..Settle(row.id)
	} Catch ex {
		Do $$$AssertFailure("TestDuplicateAnalysis raised "_ex.DisplayString())
	}
}

/// Sends the product's request for the analysis of issue <var>uid</var> to the analysis process again, with the
/// analysis record <var>record</var>, from one of Contrast's production items, and waits for that delivery to end.
Method Duplicate(uid As %String, record As %String) As %Boolean
{
	Set sc = ##class(Ens.Director).CreateBusinessService("Contrast.BS.WeatherService", .service)
	Quit:'$$$AssertStatusOK(sc, "a production item can send to the analysis process") 0
	Set request = ##class(SC.Core.BP.Message.IssueAnalysisRequest).%New()
	Set request.issueId = uid, request.issueAnalysisId = record
	Set sc = service.SendRequestSync("Contrast.BP.ShortageAnalysis", request, .response, 60)
	Kill service
	Quit $$$AssertStatusOK(sc, "the analysis of "_uid_" is delivered a second time, and that delivery ends")
}

/// The analysis record the product's newest request for issue <var>uid</var> named.
ClassMethod AnalysisRecord(uid As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 issueAnalysisId FROM SC_Core_BP_Message.IssueAnalysisRequest WHERE issueId = ? ORDER BY ID DESC", uid)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// How many scenarios the analysis record <var>record</var> holds, -1 for no record.
ClassMethod Scenarios(record As %String) As %Integer
{
	Set analysis = ##class(SC.Core.Data.Internal.IssueAnalysis).%OpenId(record)
	Quit $Select($IsObject(analysis): analysis.scenarios.Count(), 1: -1)
}

/// The resolution saved on the analysis record <var>record</var>.
ClassMethod Resolution(record As %String) As %String
{
	Set analysis = ##class(SC.Core.Data.Internal.IssueAnalysis).%OpenId(record)
	Quit $Select($IsObject(analysis): analysis.resolution, 1: "(no record)")
}

/// How many workflow tasks have the key <var>subject</var>, as their whole subject or in the brackets that end it.
ClassMethod Tasks(subject As %String) As %Integer
{
	Quit ..CountOf("SELECT COUNT(*) FROM EnsLib_Workflow.TaskResponse WHERE %Subject = ? OR %Subject [ ?", subject, " ["_subject_"]")
}

/// The count an SQL query of one <code>COUNT(*)</code> gives with <var>args</var>.
ClassMethod CountOf(sql As %String, args...) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

/// The newest decision operation of the base workspace's decision issue <var>decisionIssueId</var>.
ClassMethod DecisionOperation(decisionIssueId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 id FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND kind = 'decision' AND objectId = ? ORDER BY createdAt DESC, %ID DESC", decisionIssueId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The role a workflow task was sent to.
ClassMethod RoleName(task As EnsLib.Workflow.TaskResponse) As %String
{
	Set role = task.%TaskStatus.Role
	Quit $Select($IsObject(role): role.Name, 1: task.%RoleName)
}

/// Tries the failed decision issue <var>decisionIssueId</var> again, as the page's "Try again" does, and runs the
/// worker until it awaits a decision again with its raise delivered. Returns 0 after a failed assertion.
Method Recover(decisionIssueId As %String) As %Boolean
{
	// This process may hold the row from before another process failed it; the retry reads it as it is now.
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", decisionIssueId, 0)
	Do:$IsObject(row) row.%Reload()
	Kill row
	Set sc = ##class(Contrast.Operator).RetryDecisionIssue("base", decisionIssueId)
	Quit:'$$$AssertStatusOK(sc, "the retry of "_decisionIssueId_" is accepted") 0
	Set deadline = $ZHorolog + ..#ANALYSISWAIT
	While $ZHorolog < deadline {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Quit:..State(decisionIssueId)="awaiting_decision"
		Quit:",failed,superseded,cancelled,"[(","_..State(decisionIssueId)_",")
		Hang 1
	}
	Quit:'$$$AssertEquals(..State(decisionIssueId), "awaiting_decision", "the retry brings "_decisionIssueId_" to a decision again") 0
	Quit ..Deliver(decisionIssueId, "decision_issue_raise", ..#ANALYSISWAIT)
}

/// The rebuild after a flag is written. A rebuild that fails while readiness check bi does not pass leaves the sync
/// done, says why in its row's lastError, writes a warn line and marks the part; while bi passes, the same failure
/// fails the attempt; Finish says the cube was rebuilt only when it was. While bi does not pass, QueueRebuild leaves the marks; once it passes, QueueRebuild queues one
/// flag sync in the base workspace for each marked part and removes the marks. The failure is made with the name of a
/// cube that does not exist, and the state of check bi is given to both methods.
Method TestRebuildSkipped()
{
	Set ws = "t-dh-cube-"_$Job, part = ..#TESTPART, cube = "ContrastNoSuchCube", sync = "Contrast.Handoff.DecisionFlagSync"
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set id = ..QueueRow(ws, "decision_flag_sync", "product_part", part)
		Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, id, 0)
		Set mark = ..LastLogId()
		Do $$$AssertEquals($ClassMethod(sync, "Finish", handoff, part, cube, 0, .message, .rebuilt), "done", "a rebuild that fails while bi does not pass leaves the sync done")
		Do $$$AssertEquals(rebuilt, 0, "and says the cube was not rebuilt")
		Do $$$AssertTrue(##class(Contrast.Test.API).Column("lastError", ws, id) [ "readiness check bi is not passing", "its row says why ("_##class(Contrast.Test.API).Column("lastError", ws, id)_")")
		Do $$$AssertTrue($Data(^Contrast.CubeRebuild(cube, part)) # 2, "the part is marked for one rebuild")
		Do $$$AssertEquals($ListLength(..Lines(mark, handoff.correlationId, "cube_rebuild_skipped")), 1, "and a line says the rebuild was skipped")
		Kill ^Contrast.CubeRebuild(cube, part)
		Do $$$AssertEquals($ClassMethod(sync, "Finish", handoff, part, cube, 1, .message, .rebuilt), "failed", "the same failure while bi passes fails the attempt")
		Do $$$AssertTrue(message [ "was not rebuilt", "and says the cube was not rebuilt ("_message_")")
		Do $$$AssertEquals(rebuilt, 0, "with rebuilt 0")
		Do $$$AssertEquals($Data(^Contrast.CubeRebuild(cube, part)), 0, "with no mark")
		Do $$$AssertEquals($ClassMethod(sync, "Finish", handoff, part, "ContrastDecisionProduct", 1, .message, .rebuilt), "done", "the cube that exists is rebuilt and the sync is done ("_message_")")
		Do $$$AssertEquals(rebuilt, 1, "with rebuilt 1")

		Set ^Contrast.CubeRebuild("ContrastDecisionProduct", part) = ..Utc(0)
		Do $$$AssertStatusOK($ClassMethod(sync, "QueueRebuild", 0), "QueueRebuild runs while bi does not pass")
		Do $$$AssertEquals(..BaseSyncs(part), 0, "and queues nothing")
		Do $$$AssertTrue($Data(^Contrast.CubeRebuild("ContrastDecisionProduct", part)) # 2, "the mark stays")
		Set sc = $ClassMethod(sync, "QueueRebuild", 1)
		Do $$$AssertStatusOK(sc, "QueueRebuild runs")
		Do $$$AssertEquals(..BaseSyncs(part, "queued"), 1, "one flag sync of the marked part is queued in the base workspace")
		Do $$$AssertEquals($Data(^Contrast.CubeRebuild("ContrastDecisionProduct", part)), 0, "and the mark is removed")
		Do $$$AssertStatusOK($ClassMethod(sync, "QueueRebuild", 1), "a second call with nothing marked")
		Do $$$AssertEquals(..BaseSyncs(part), 1, "queues nothing more")
	} Catch ex {
		Do $$$AssertFailure("TestRebuildSkipped raised "_ex.DisplayString())
	}
	Kill ^Contrast.CubeRebuild(cube, part), ^Contrast.CubeRebuild("ContrastDecisionProduct", part)
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'decision_flag_sync' AND objectId = ?", part)
	Do ..CleanTest(ws)
}

/// A busy workspace lock answers not yet and records nothing. The decided PART001 decision is put back to deciding
/// for the test, and its product issue reads closed with its letter, so the record of the decision is asked for; with
/// another option chosen the product closed it without that choice, and a cancel of its task is asked for. While
/// another process holds the base workspace's lock, both answer not yet, with nothing recorded and nothing written; the
/// first leaves the mark that the product has confirmed the choice. Once the lock is free, the second writes its cancel and fails; a second run writes no second cancel. The row is
/// restored and the cancel removed afterwards.
Method TestBusyLock()
{
	Set id = "", saved = ""
	Try {
		Quit:'..ReachDecided(.row)
		Set id = row.id, saved = row.selectedOption, uid = row.productIssueUid
		Set other = $Select(##class(Contrast.Evidence).Letter(saved) = "A": "chase_supplier", 1: "ask_dock")
		Set complete = ..HandoffOf(id, "decision_complete"), cid = ..Col(complete, "correlationId")
		Set recorded = ..Audited("base", "decision_recorded", id)
		// Each refused lock waits CONTRAST_LOCK_WAIT_SECONDS, so the lock is held past both runs.
		Set hold = (3 * ##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")) + 10
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.API).HoldLock("base", hold, $Job)
		Quit:'$$$AssertEquals($System.Event.Wait("", 20), 1, "another process holds the base workspace's lock")
		Do ..SetRow(id, "deciding", saved)
		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunAgain(complete, .ref, .message), "not_yet", "the record of the decision answers not yet while the lock is busy ("_message_")")
		Do $$$AssertEquals(..State(id), "deciding", "the decision issue still reads deciding")
		Do $$$AssertEquals(..Audited("base", "decision_recorded", id), recorded, "no decision is recorded")
		Do $$$AssertEquals(..Calls(mark, cid), "GET "_..IssuePath(uid)_" 200", "and the product is only read")
		Do $$$AssertEquals($Get(^Contrast.DecisionConfirmed("base", complete)) '= "", 1, "the attempt marks that the product confirmed the choice, so the deadline spares it")
		Do ..SetRow(id, "deciding", other)
		Do $$$AssertEquals(..RunAgain(complete, .ref, .message), "not_yet", "the cancel of the task answers not yet while the lock is busy ("_message_")")
		Do $$$AssertEquals(..CancelsOf(id), 0, "no cancel is written")
		Quit:'$$$AssertEquals($System.Event.Wait("", hold + 10), 1, "the other process let the lock go")
		Do $$$AssertEquals(..RunAgain(complete, .ref, .message), "failed", "with the lock free, an issue closed without the choice fails the attempt")
		Do $$$AssertTrue(message [ "without the choice", "and says so ("_message_")")
		Do $$$AssertEquals($Data(^Contrast.DecisionConfirmed("base", complete)), 0, "the mark goes when the attempt ends")
		Do $$$AssertEquals(..CancelsOf(id), 1, "and one cancel of its task is queued")
		Do $$$AssertEquals(..RunAgain(complete, .ref, .message), "failed", "a second run fails again")
		Do $$$AssertEquals(..CancelsOf(id), 1, "and writes no second cancel")
	} Catch ex {
		Do $$$AssertFailure("TestBusyLock raised "_ex.DisplayString())
	}
	If id '= "" {
		Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'decision_task_cancel' AND objectId = ?", id)
		Do ..SetRow(id, "decided", saved)
		Do $$$AssertEquals(..State(id), "decided", "the decision issue is decided again")
	}
}

/// The mark of the product's status step that a raise left on its issue goes at the end of a later raise's run once
/// nothing else will remove it: the issue's decision issue was superseded with no cancel run, or failed by its
/// deadline with no completion run. Every other mark stays: a raise's mark on a decision issue still awaiting its
/// decision; one whose cancel is still queued, in either shape the product writes (on the decision issue, as a
/// superseded issue's close is queued, or on the product's issue); one whose raise is still queued or running; one
/// set by a completion that has ended, which that completion owns; and one whose decision issue has a completion still
/// queued. Made on a workspace of the test's own, with no product call: the later raise is one of a decided decision
/// issue, which answers done without one.
Method TestLeftRaiseMarksRemoved()
{
	Set ws = "t-dh-mark-"_$Job, uids = ""
	Set states = "superseded,failed,awaiting_decision,superseded,decided,superseded,superseded,superseded,failed,failed"
	Try {
		Do ..MakeBase(ws)
		For n = 1:1:10 {
			Set id(n) = "di-1-"_..#TESTPART_"-1-r"_n, uid(n) = "CONTRAST-T-MARK-"_$Job_"-"_n, uids = uids_$ListBuild(uid(n))
			Do ..MakeRow(ws, id(n), $Piece(states, ",", n), uid(n), "")
			// Each row of the one episode is of evidence of its own, as each new decision issue is.
			Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET evidenceRevision = ? WHERE workspaceId = ? AND id = ?", n + 1, ws, id(n))
			Set raise(n) = ..QueueRow(ws, "decision_issue_raise", "decision_issue", id(n))
		}
		// Every raise but the fifth (run below), the seventh (still queued) and the eighth (still running) has ended.
		For n = 1, 2, 3, 4, 6, 8, 9, 10 {
			Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = ? WHERE workspaceId = ? AND id = ?", $Select(n = 8: "running", 1: "delivered"), ws, raise(n))
		}
		// The raises linked their issues and started the step on them, so each left its mark; the ninth issue's mark
		// was set by its completion instead, which has failed since.
		For n = 1, 2, 3, 4, 6, 7, 8, 10 {
			Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, raise(n), 0)
			Do handoff.%Reload()
			Set ^Contrast.StepStarted(uid(n)) = ##class(Contrast.Handoff.DecisionComplete).Mark(handoff)
		}
		Set complete9 = ..QueueRow(ws, "decision_complete", "decision_issue", id(9))
		Quit:'$$$AssertTrue(complete9 '= "", "the ninth issue's completion is written")
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'failed' WHERE workspaceId = ? AND id = ?", ws, complete9)
		Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, complete9, 0)
		Do handoff.%Reload()
		Set ^Contrast.StepStarted(uid(9)) = ##class(Contrast.Handoff.DecisionComplete).Mark(handoff)
		Set cancel4 = ..QueueRow(ws, "decision_task_cancel", "decision_issue", id(4))
		Quit:'$$$AssertTrue(cancel4 '= "", "the fourth issue's cancel is queued on its decision issue")
		Set cancel6 = ..QueueRow(ws, "decision_task_cancel", "product_issue", uid(6))
		Quit:'$$$AssertTrue(cancel6 '= "", "the sixth issue's cancel is queued on the product's issue")
		Set complete10 = ..QueueRow(ws, "decision_complete", "decision_issue", id(10))
		Quit:'$$$AssertTrue(complete10 '= "", "the tenth issue's completion is queued")
		Do $$$AssertEquals(..RunRow(ws, raise(5), .message), "done", "the later raise, of a decided decision issue, answers done ("_message_")")
		Do $$$AssertEquals($Data(^Contrast.StepStarted(uid(1))), 0, "the mark on the superseded issue with no cancel run is gone")
		Do $$$AssertEquals($Data(^Contrast.StepStarted(uid(2))), 0, "the mark on the issue failed by its deadline with no completion run is gone")
		Do $$$AssertEquals($ListGet($Get(^Contrast.StepStarted(uid(3))), 2), raise(3), "the mark on the issue still awaiting its decision stays")
		Do $$$AssertEquals($ListGet($Get(^Contrast.StepStarted(uid(4))), 2), raise(4), "the mark on the superseded issue whose cancel is queued on its decision issue stays")
		Do $$$AssertEquals($ListGet($Get(^Contrast.StepStarted(uid(6))), 2), raise(6), "the mark on the superseded issue whose cancel is queued on the product's issue stays")
		Do $$$AssertEquals($ListGet($Get(^Contrast.StepStarted(uid(7))), 2), raise(7), "the mark of a raise still queued stays")
		Do $$$AssertEquals($ListGet($Get(^Contrast.StepStarted(uid(8))), 2), raise(8), "the mark of a raise still running stays")
		Do $$$AssertEquals($ListGet($Get(^Contrast.StepStarted(uid(9))), 2), complete9, "the mark set by a completion that has ended stays")
		Do $$$AssertEquals($ListGet($Get(^Contrast.StepStarted(uid(10))), 2), raise(10), "the mark on the failed issue whose completion is queued stays")
	} Catch ex {
		Do $$$AssertFailure("TestLeftRaiseMarksRemoved raised "_ex.DisplayString())
	}
	For n = 1:1:$ListLength(uids) { Kill ^Contrast.StepStarted($List(uids, n)) }
	Do ..CleanTest(ws)
}

/// A choice not confirmed within the decision's 60 seconds: the worker's pass fails the decision_complete hand-off
/// and, with it, the decision issue: the row reads failed, its decision operation failed with product_call_failed,
/// and handoff_failed is audited once for it. Made on a workspace of the test's own, with no product call.
Method TestDecisionDeadlineFailsIssue()
{
	Set ws = "t-dh-dead-"_$Job, id = "di-1-"_..#TESTPART_"-1-r1"
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Do ..MakeRow(ws, id, "deciding", "", "ask_dock", .operationId)
		Set complete = ..QueueRow(ws, "decision_complete", "decision_issue", id)
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET attempts = 1, firstAttemptAt = ?, nextAttemptAt = ? WHERE workspaceId = ? AND id = ?", ..Utc(-70), ..Utc(60), ws, complete)
		Set sc = ##class(Contrast.BS.HandoffWorker).TestRun()
		Do $$$AssertStatusOK(sc, "the worker's pass runs")
		Do $$$AssertEquals(##class(Contrast.Test.API).Column("state", ws, complete), "failed", "the hand-off fails by its deadline")
		Do $$$AssertEquals(..StateIn(ws, id), "failed", "the decision issue is failed with it")
		Do $$$AssertEquals(..OperationOf(ws, operationId), "failed product_call_failed", "its decision operation failed with product_call_failed")
		Do $$$AssertEquals(..Audited(ws, "handoff_failed", id), 1, "handoff_failed is audited once for the decision issue")
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Do $$$AssertEquals(..Audited(ws, "handoff_failed", id), 1, "a second pass fails nothing again")
	} Catch ex {
		Do $$$AssertFailure("TestDecisionDeadlineFailsIssue raised "_ex.DisplayString())
	}
	Do ..CleanTest(ws)
}

/// The decision's deadline spares a choice the product has already confirmed, as on a loaded server where the product
/// closes the issue with the choice within seconds but the workspace stays busy past the minute: a row an attempt
/// found closed with its choice (the mark the attempt leaves) stays queued past its deadline, and so does a row whose
/// decision issue already reads decided; one line says so, once. With neither, the same row fails by its deadline.
Method TestDecisionDeadlineSparesConfirmedChoice()
{
	Set ws = "t-dh-spare-"_$Job, id = "di-1-"_..#TESTPART_"-1-r1"
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Do ..MakeRow(ws, id, "deciding", "", "ask_dock", .operationId)
		Set complete = ..QueueRow(ws, "decision_complete", "decision_issue", id)
		Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, complete, 0)
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET attempts = 1, firstAttemptAt = ?, nextAttemptAt = ? WHERE workspaceId = ? AND id = ?", ..Utc(-70), ..Utc(60), ws, complete)
		Set ^Contrast.DecisionConfirmed(ws, complete) = handoff.createdAt
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).TestRun(), "the worker's pass runs")
		Do $$$AssertEquals(##class(Contrast.Test.API).Column("state", ws, complete)_" "_..StateIn(ws, id), "queued deciding", "a choice an attempt found confirmed is spared by the deadline")
		Do $$$AssertEquals(..Audited(ws, "handoff_failed", id), 0, "and nothing is failed")
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Do $$$AssertEquals(..Logged("decision_deadline_spared", ws), 1, "one line says so, once")

		Kill ^Contrast.DecisionConfirmed(ws, complete)
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = 'decided' WHERE workspaceId = ? AND id = ?", ws, id)
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Do $$$AssertEquals(##class(Contrast.Test.API).Column("state", ws, complete), "queued", "a row whose decision issue reads decided is spared too")

		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = 'deciding' WHERE workspaceId = ? AND id = ?", ws, id)
		Set ^Contrast.DecisionConfirmed(ws, complete) = "2020-01-01 00:00:00"
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Do $$$AssertEquals(##class(Contrast.Test.API).Column("state", ws, complete)_" "_..StateIn(ws, id), "failed failed", "with neither (a mark of another row of that id), it fails by its deadline")
	} Catch ex {
		Do $$$AssertFailure("TestDecisionDeadlineSparesConfirmedChoice raised "_ex.DisplayString())
	}
	Kill ^Contrast.DecisionConfirmed(ws)
	If $IsObject($Get(handoff)) Kill ^Contrast.HandoffWorker("spared", handoff.%Id())
	Do ..CleanTest(ws)
}

/// A choice made on the page whose decision failed while it waited is recorded decided when the product confirms it
/// afterwards (closed, by its process, with the letter sent); the product confirming another letter, or a failed row
/// that holds no choice, leaves the row failed.
Method TestLateConfirmationRecordsChoice()
{
	Set ws = "t-dh-late-"_$Job, id = "di-1-"_..#TESTPART_"-1-r1"
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Do ..MakeEpisode(ws, ..#TESTPART, "action_outstanding")
		Do ..MakeRow(ws, id, "failed", "CONTRAST-TEST-LATE-1", "ask_dock")
		Set sc = ##class(Contrast.Shortage).RecordDecided(ws, id, "closed", "bpl", "B", ..NewCid(), .outcome)
		Do $$$AssertEquals($System.Status.IsOK(sc)_" "_outcome_" "_..StateIn(ws, id), "1 final failed", "another letter leaves the row failed")
		Set sc = ##class(Contrast.Shortage).RecordDecided(ws, id, "closed", "bpl", "A", ..NewCid(), .outcome)
		Do $$$AssertEquals($System.Status.IsOK(sc)_" "_outcome_" "_..StateIn(ws, id), "1 recorded decided", "the letter sent, confirmed late, records the row decided")
		Do $$$AssertEquals(..Logged("decision_confirmed_late", ws), 1, "and one line says it was confirmed late")
		Do ##class(Contrast.Test.API).Delete("DecisionIssue", ws)
		Do ..MakeRow(ws, id, "failed", "CONTRAST-TEST-LATE-1", "")
		Set sc = ##class(Contrast.Shortage).RecordDecided(ws, id, "closed", "bpl", "A", ..NewCid(), .outcome)
		Do $$$AssertEquals($System.Status.IsOK(sc)_" "_outcome_" "_..StateIn(ws, id), "1 final failed", "a failed row with no choice of the page stays failed")
	} Catch ex {
		Do $$$AssertFailure("TestLateConfirmationRecordsChoice raised "_ex.DisplayString())
	}
	Do ..CleanTest(ws)
}

/// How many of Contrast's log lines of <var>event</var> name <var>what</var> (a test workspace, say), in the interoperability
/// event log.
ClassMethod Logged(event As %String, what As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Ens_Util.Log WHERE Text [ ? AND Text [ ?", """event"":"""_event_"""", what)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: 0)
}

// ---- Bringing the base workspace's shortage to a state ----

/// The current decision issue of the part, read fresh, or "".
ClassMethod Current() As Contrast.Data.DecisionIssue
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 d.id FROM Contrast_Data.DecisionIssue d, Contrast_Data.ShortageEpisode e WHERE e.workspaceId = d.workspaceId AND e.id = d.episodeId AND d.workspaceId = 'base' AND d.subjectKind = 'shortage' AND e.partId = ? ORDER BY d.generation DESC, d.evidenceRevision DESC", ..#PART)
	If 'rs.%Next() Quit ""
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", rs.%GetData(1), 0)
	If $IsObject(row) Do row.%Reload()
	Quit row
}

/// Brings the part to a decision issue still raising whose raise hand-off has not run yet; when the current one has
/// run, it is decided first and the planning date moved forward a day. Returns 0 after a failed assertion.
Method ReachFreshRaise(Output row As Contrast.Data.DecisionIssue, Output raise As %String) As %Boolean
{
	Set row = ..Current(), raise = ""
	If $IsObject(row) && (row.state = "raising") {
		Set raise = ..HandoffOf(row.id, "decision_issue_raise")
		If (raise '= "") && (..Col(raise, "state") = "queued") && (+..Col(raise, "attempts") = 0) Quit 1
	}
	Quit:'..ReachDecided(.row) 0
	Quit:'..NextDay(.row) 0
	Set raise = ..HandoffOf(row.id, "decision_issue_raise")
	Quit $$$AssertTrue((raise '= "") && (..Col(raise, "state") = "queued"), "the new decision issue "_row.id_" has its raise queued")
}

/// Brings the part to a decision issue awaiting a decision, through the worker's passes and the product's analysis.
Method ReachAwaiting(Output row As Contrast.Data.DecisionIssue) As %Boolean
{
	Set row = ..Current()
	If '$$$AssertTrue($IsObject(row), "the base workspace holds a decision issue for "_..#PART) Quit 0
	If row.state = "awaiting_decision" Quit ..Deliver(row.id, "decision_issue_raise", ..#ANALYSISWAIT)
	If (row.state = "deciding") || (row.state = "decided") {
		Quit:'..ReachDecided(.row) 0
		Quit:'..NextDay(.row) 0
	} ElseIf (row.state = "failed") && (..EpisodeState(row.episodeId) = "action_outstanding") {
		// A decision that failed after its choice was recorded: the next day's review asks again.
		Quit:'..NextDay(.row) 0
	}
	If '$$$AssertTrue(",raising,analysing," [ (","_row.state_","), "the decision issue "_row.id_" can reach a decision ("_row.state_")") Quit 0
	Set deadline = $ZHorolog + ..#ANALYSISWAIT
	While $ZHorolog < deadline {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Quit:..State(row.id)="awaiting_decision"
		Quit:",failed,superseded,cancelled,"[(","_..State(row.id)_",")
		Hang 1
	}
	Do row.%Reload()
	Quit:'$$$AssertEquals(row.state, "awaiting_decision", "the decision issue "_row.id_" awaits a decision") 0
	// The product answers 500 on the issue until its next full minute, so the raise is delivered a little later.
	Quit ..Deliver(row.id, "decision_issue_raise", ..#ANALYSISWAIT)
}

/// Brings the part to a decided decision issue whose flag sync has been delivered.
Method ReachDecided(Output row As Contrast.Data.DecisionIssue) As %Boolean
{
	Set row = ..Current()
	If '$$$AssertTrue($IsObject(row), "the base workspace holds a decision issue for "_..#PART) Quit 0
	If row.state '= "decided" {
		If row.state '= "deciding" {
			Quit:'..ReachAwaiting(.row) 0
			Set code = ..Decide(row, ..Key(), ..NewCid(), .body)
			Quit:'$$$AssertEquals(code, 202, "the decision on "_row.id_" is accepted ("_$Select($IsObject(body): body.%ToJSON(), 1: "")_")") 0
		}
		Quit:'..Deliver(row.id, "decision_complete", ..#DECISIONWAIT) 0
	}
	Do row.%Reload()
	Quit:'$$$AssertEquals(row.state, "decided", "the decision issue "_row.id_" is decided") 0
	Quit ..Settle(row.id)
}

/// Runs the worker until the flag sync written after the decision on <var>decisionIssueId</var> is delivered.
Method Settle(decisionIssueId As %String) As %Boolean
{
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", decisionIssueId, 0)
	Set deadline = $ZHorolog + ..#DECISIONWAIT
	While $ZHorolog < deadline {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Set sync = ..SyncAfter(row)
		Quit:(sync'="")&&(",delivered,failed,cancelled,"[(","_..Col(sync, "state")_","))
		Hang 1
	}
	Quit $$$AssertEquals(..Col(..SyncAfter(row), "state"), "delivered", "the flag sync after "_decisionIssueId_" is delivered ("_..Col(..SyncAfter(row), "lastError")_")")
}

/// Moves the planning date forward a day, the next day's review: the part's episode wants a decision again, with a
/// new decision issue raising.
Method NextDay(Output row As Contrast.Data.DecisionIssue) As %Boolean
{
	Set before = ..Current()
	Set ws = ##class(Contrast.Data.Workspace).KeyIdxOpen("base", 0)
	Do ws.%Reload()
	Set sc = ##class(Contrast.Workspace).TestSettings("base", {"planningDate": ($ZDate(ws.planningDate + 1, 3))})
	Quit:'$$$AssertStatusOK(sc, "the planning date moves forward a day") 0
	Set row = ..Current()
	Quit $$$AssertTrue($IsObject(row) && (row.id '= before.id) && (row.state = "raising"), "the next day's review raises a new decision issue ("_$Select($IsObject(row): row.id_" "_row.state, 1: "none")_")")
}

/// Runs the worker until the hand-off of <var>kind</var> for <var>decisionIssueId</var> is delivered, at most
/// <var>seconds</var> seconds.
Method Deliver(decisionIssueId As %String, kind As %String, seconds As %Integer) As %Boolean
{
	Set deadline = $ZHorolog + seconds, id = ""
	While $ZHorolog < deadline {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Set id = ..HandoffOf(decisionIssueId, kind)
		Quit:(id'="")&&(",delivered,failed,cancelled,"[(","_..Col(id, "state")_","))
		Hang 1
	}
	Quit $$$AssertEquals(..Col(id, "state"), "delivered", "the "_kind_" of "_decisionIssueId_" is delivered ("_..Col(id, "lastError")_")")
}

/// Sends the decision on <var>row</var> through the gateway: the rules' pick, with the key and correlation id given.
/// Returns the HTTP status, the parsed body and the headers by upper-case name.
ClassMethod Decide(row As Contrast.Data.DecisionIssue, key As %String, cid As %String, Output body As %DynamicObject, Output headers) As %Integer
{
	Kill headers
	Set body = ""
	Set payload = {"decisionIssueId": (row.id), "optionId": (row.rulesPick)}
	Do payload.%Set("evidenceRevision", row.evidenceRevision, "number")
	Set base = ##class(Contrast.Test.Health).Base()
	Set request = ##class(%Net.HttpRequest).%New()
	Set hostport = $Piece(base, "/", 3)
	Set request.Server = $Piece(hostport, ":", 1)
	If $Piece(hostport, ":", 2) '= "" Set request.Port = $Piece(hostport, ":", 2)
	Set request.Timeout = 30, request.ContentType = "application/json"
	Do request.SetHeader("X-Correlation-Id", cid)
	Do request.SetHeader("X-Contrast-Request", "1")
	Do request.SetHeader("Idempotency-Key", key)
	Do request.EntityBody.Write(payload.%ToJSON())
	Set sc = request.Post("/"_$Piece(base, "/", 4, *)_"/shortages/"_row.episodeId_"/decide")
	If $$$ISERR(sc) Quit 0
	Set response = request.HttpResponse
	Set name = "" For { Set name = response.GetNextHeader(name) Quit:name=""  Set headers($ZConvert(name, "U")) = response.GetHeader(name) }
	Set text = ""
	If $IsObject(response.Data) {
		While 'response.Data.AtEnd { Set text = text_response.Data.Read(32000) }
	} Else {
		Set text = response.Data
	}
	Set body = ##class(Contrast.Test.API).Parse($ZConvert(text, "I", "UTF8"))
	Quit response.StatusCode
}

// ---- Rows of a test workspace ----

/// Writes a shortage decision issue <var>id</var> in state <var>state</var> in the test workspace <var>ws</var>,
/// with no product uid, its analysis operation, and a raise hand-off first tried <var>age</var> seconds ago ("" for
/// never tried, left queued). A tried hand-off is cancelled, so no pass runs it.
ClassMethod MakeIssue(ws As %String, id As %String, state As %String, age As %String, Output operationId As %String, Output handoffId As %String)
{
	Set cid = ..NewCid(), now = ..Utc(0)
	Quit:'##class(Contrast.Workspace).Lock(ws)
	Try {
		TStart
		Set operationId = ""
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(ws, 1, .operationId, "analysis", "decision_issue", id, $Select(state = "raising": "pending", 1: "running"), cid))
		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = ws, row.generation = 1, row.id = id, row.subjectKind = "shortage"
		Set row.episodeId = "se-1-"_$Piece(id, "-", 3)_"-1", row.evidenceRevision = 1, row.route = "api", row.simulated = 0
		Set row.state = state, row.decisionDigest = "test", row.legalOptions = "A,B,C", row.rulesPick = "ask_dock"
		Set row.analysisOperationId = operationId, row.raisedAt = now, row.correlationId = cid
		$$$ThrowOnError(row.%Save())
		Set handoffId = ##class(Contrast.Handoff).Enqueue(ws, 1, "decision_issue_raise", "decision_issue", id, {}, cid)
		If age '= "" {
			// The row was raised, and its operation made, before the hand-off's first attempt.
			Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'cancelled', firstAttemptAt = ? WHERE workspaceId = ? AND id = ?", ..Utc(-age), ws, handoffId)
			Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Operation SET createdAt = ? WHERE workspaceId = ? AND id = ?", ..Utc(-age - 5), ws, operationId)
			Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET raisedAt = ? WHERE workspaceId = ? AND id = ?", ..Utc(-age - 5), ws, id)
		}
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock(ws)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
}

/// Writes a shortage decision issue <var>id</var> of <parameter>TESTPART</parameter> in state <var>state</var> in the
/// test workspace <var>ws</var>, with the product uid <var>uid</var> and the option <var>option</var> chosen on the
/// panel (none when ""), and its operation: the decision's for a row in deciding, else the analysis's.
ClassMethod MakeRow(ws As %String, id As %String, state As %String, uid As %String, option As %String, Output operationId As %String)
{
	Set cid = ..NewCid(), now = ..Utc(0), operationId = ""
	Quit:'##class(Contrast.Workspace).Lock(ws)
	Try {
		TStart
		Set deciding = (state = "deciding")
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(ws, 1, .operationId, $Select(deciding: "decision", 1: "analysis"), "decision_issue", id, "running", cid))
		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = ws, row.generation = 1, row.id = id, row.subjectKind = "shortage"
		Set row.episodeId = "se-1-"_..#TESTPART_"-1", row.evidenceRevision = 1, row.route = "api", row.simulated = 0
		Set row.state = state, row.decisionDigest = "test", row.legalOptions = "A,B,C", row.rulesPick = "ask_dock"
		Set row.productIssueUid = uid, row.raisedAt = now, row.correlationId = cid
		If 'deciding Set row.analysisOperationId = operationId
		If option '= "" Set row.selectedOption = option, row.choiceSource = "panel"
		$$$ThrowOnError(row.%Save())
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock(ws)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
}

/// Writes the open episode of <var>part</var> in state <var>state</var> in the test workspace <var>ws</var>.
ClassMethod MakeEpisode(ws As %String, part As %String, state As %String)
{
	Set row = ##class(Contrast.Data.ShortageEpisode).%New()
	Set row.workspaceId = ws, row.generation = 1, row.id = "se-1-"_part_"-1", row.partId = part, row.state = state
	Set row.openSlot = part, row.evidenceRevision = 1, row.decisionDigest = "test", row.openedPlanId = "pl-1-1"
	Set row.openedPlanningDate = $ZDateH("2026-12-11", 3), row.openedAt = ..Utc(0)
	$$$ThrowOnError(row.%Save())
}

/// Makes the test workspace <var>ws</var> and marks it base, as the flag sync asks of its workspace.
ClassMethod MakeBase(ws As %String)
{
	Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET kind = 'base' WHERE id = ?", ws)
}

/// Queues a hand-off of <var>kind</var> on the object <var>objectId</var> in the test workspace <var>ws</var>, under
/// its lock and in a transaction of its own, and returns its id. No pass runs it unless the test runs one.
ClassMethod QueueRow(ws As %String, kind As %String, objectType As %String, objectId As %String) As %String
{
	Set id = ""
	Quit:'##class(Contrast.Workspace).Lock(ws) ""
	Try {
		TStart
		Set id = ##class(Contrast.Handoff).Enqueue(ws, 1, kind, objectType, objectId, {}, ..NewCid())
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock(ws)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit id
}

/// Runs the handler of the hand-off <var>id</var> of the test workspace <var>ws</var> once, as the worker would.
ClassMethod RunRow(ws As %String, id As %String, Output message As %String) As %String
{
	Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, id, 0)
	Do handoff.%Reload()
	Quit $ClassMethod(##class(Contrast.BS.HandoffWorker).HandlerClass(handoff.kind), "Run", handoff, .productRef, .message)
}

/// Sets the state and the chosen option of the base workspace's decision issue <var>id</var>, for a test.
ClassMethod SetRow(id As %String, state As %String, option As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = ?, selectedOption = ? WHERE workspaceId = 'base' AND id = ?", state, option, id)
}

/// The cancels of the base workspace's decision issue <var>id</var>.
ClassMethod CancelsOf(id As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'decision_task_cancel' AND objectId = ?", id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: 0)
}

/// The base workspace's flag syncs of <var>part</var>, in state <var>state</var> when one is given.
ClassMethod BaseSyncs(part As %String, state As %String = "") As %Integer
{
	Set sql = "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'decision_flag_sync' AND objectId = ?"
	If state '= "" Set sql = sql_" AND state = '"_state_"'"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, part)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: 0)
}

ClassMethod StateIn(ws As %String, id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// An operation's state and error code, joined by a space.
ClassMethod OperationOf(ws As %String, operationId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state, errorCode FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ws, operationId)
	Quit $Select(rs.%Next(): rs.%GetData(1)_" "_rs.%GetData(2), 1: "")
}

/// The audit rows of <var>type</var> on the decision issue <var>id</var> in <var>ws</var>.
ClassMethod Audited(ws As %String, type As %String, id As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ? AND objectId = ?", ws, type, id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: 0)
}

/// Removes a test workspace and every row the tests wrote for it.
ClassMethod CleanTest(ws As %String)
{
	For table = "Handoff", "AuditEvent", "DecisionIssue", "Operation", "ShortageEpisode" { Do ##class(Contrast.Test.API).Delete(table, ws) }
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
	Kill ^Contrast.Seq(ws), ^Contrast.RaiseAsked(ws)
}

// ---- Reading what happened ----

/// The id of the newest hand-off of <var>kind</var> for the base workspace's decision issue <var>decisionIssueId</var>.
ClassMethod HandoffOf(decisionIssueId As %String, kind As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = ? AND objectType = 'decision_issue' AND objectId = ? ORDER BY createdAt DESC, %ID DESC", kind, decisionIssueId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

ClassMethod HandoffCount(decisionIssueId As %String, kind As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = ? AND objectId = ?", kind, decisionIssueId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: 0)
}

/// The flag sync of the part written by the decision on <var>row</var>: the newest one written at or after its
/// decision.
ClassMethod SyncAfter(row As Contrast.Data.DecisionIssue) As %String
{
	Set complete = ..HandoffOf(row.id, "decision_complete")
	If complete = "" Quit ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'decision_flag_sync' AND objectId = ? AND createdAt >= ? AND state <> 'cancelled' ORDER BY createdAt DESC, %ID DESC", ..#PART, ..Col(complete, "createdAt"))
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// A column of a base workspace hand-off, read by SQL.
ClassMethod Col(id As %String, column As %String) As %String
{
	If id = "" Quit ""
	Quit ##class(Contrast.Test.API).Column(column, "base", id)
}

ClassMethod EpisodeState(episodeId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state FROM Contrast_Data.ShortageEpisode WHERE workspaceId = 'base' AND id = ?", episodeId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

ClassMethod State(decisionIssueId As %String) As %String
{
	Quit ..StateIn("base", decisionIssueId)
}

/// Runs the handler of the base hand-off <var>id</var> once more, as the worker would, outside any transaction.
ClassMethod RunAgain(id As %String, Output productRef As %String, Output message As %String) As %String
{
	Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen("base", id, 0)
	Do handoff.%Reload()
	Quit $ClassMethod(##class(Contrast.BS.HandoffWorker).HandlerClass(handoff.kind), "Run", handoff, .productRef, .message)
}

/// The newest audit row's sequence number in the base workspace.
ClassMethod LastAudit() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(seq) FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base'")
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

/// The base workspace's audit rows after sequence number <var>seq</var>, each as its type and object, joined by
/// commas: "" when there are none.
ClassMethod AuditsAfter(seq As %Integer) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT type, objectId FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND seq > ? ORDER BY seq", seq)
	Set out = ""
	While rs.%Next() { Set out = out_$Select(out = "": "", 1: ", ")_rs.%GetData(1)_" "_rs.%GetData(2) }
	Quit out
}

ClassMethod IssuesRaised() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT issuesRaised FROM Contrast_Data.Workspace WHERE id = 'base'")
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

ClassMethod LastLogId() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) FROM Ens_Util.Log")
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

/// The details of the log lines of <var>event</var> written after <var>mark</var> with the correlation id
/// <var>cid</var>, oldest first.
ClassMethod Lines(mark As %Integer, cid As %String, event As %String) As %List
{
	Set out = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? ORDER BY ID", mark)
	While rs.%Next() {
		Set line = ##class(Contrast.Test.API).Parse(rs.%GetData(1))
		Continue:'$IsObject(line)
		If (line.cid = cid) && (line.event = event) Set out = out_$ListBuild(line.detail)
	}
	Quit out
}

/// The level of the first log line of <var>event</var> after <var>mark</var> with the correlation id <var>cid</var>.
ClassMethod LineLevel(mark As %Integer, cid As %String, event As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? ORDER BY ID", mark)
	While rs.%Next() {
		Set line = ##class(Contrast.Test.API).Parse(rs.%GetData(1))
		If $IsObject(line) && (line.cid = cid) && (line.event = event) Return line.level
	}
	Quit ""
}

/// The product calls with the correlation id <var>cid</var> after <var>mark</var>, each without its milliseconds and
/// transaction level, joined by commas.
ClassMethod Calls(mark As %Integer, cid As %String) As %String
{
	Set lines = ..Lines(mark, cid, "product_call"), out = ""
	For i = 1:1:$ListLength(lines) {
		Set line = $Piece($List(lines, i), " tlevel=", 1)
		Set out = out_$Select(out = "": "", 1: ",")_$Piece(line, " ", 1, $Length(line, " ") - 1)
	}
	Quit out
}

/// The path of the product's REST API, as the product calls' lines name it.
ClassMethod BasePath() As %String
{
	Set base = ##class(Contrast.Setup).Setting("CONTRAST_PRODUCT_API_BASE")
	Set path = "/"_$Piece($Piece(base, "://", 2), "/", 2, *)
	If $Extract(path, *) = "/" Set path = $Extract(path, 1, *-1)
	Quit path
}

ClassMethod IssuePath(uid As %String) As %String
{
	Quit ..BasePath()_"/scdata/v1/issues/"_uid
}

ClassMethod RecordPath() As %String
{
	Quit ..BasePath()_"/scdata/v1/products/"_..#PART
}

/// The product's issue <var>uid</var>, or "".
ClassMethod ProductIssue(uid As %String) As %DynamicObject
{
	Set sc = ##class(Contrast.Product.Issues).Read(uid, ..NewCid(), .code, .message, .issue)
	Quit $Select($$$ISOK(sc) && (code = 200): issue, 1: "")
}

/// The part's contrastDecisionRequired as the product's record holds it: "true", "false", or "" when not set.
ClassMethod Flag() As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT contrastDecisionRequired FROM SC_Data.Product WHERE uid = ?", ..#PART)
	If 'rs.%Next() Quit ""
	Set value = rs.%GetData(1)
	Quit $Select(value = "": "", value: "true", 1: "false")
}

/// The product's issues of the part that are not closed.
ClassMethod OpenIssues() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM SC_Data.Issue WHERE impactedObjectId = ? AND status <> 'closed'", ..#PART)
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: -1)
}

ClassMethod NewCid() As %String
{
	Quit ..#CIDPREFIX_$ZConvert($Translate($System.Util.CreateGUID(), "-"), "L")
}

/// A new lower-case version 4 UUID, for an idempotency key.
ClassMethod Key() As %String
{
	Set hex = $ZConvert($Translate($System.Util.CreateGUID(), "-"), "L")
	Set variant = $Extract("89ab", $Random(4) + 1)
	Quit $Extract(hex, 1, 8)_"-"_$Extract(hex, 9, 12)_"-4"_$Extract(hex, 14, 16)_"-"_variant_$Extract(hex, 18, 20)_"-"_$Extract(hex, 21, 32)
}

/// UTC now plus <var>seconds</var>, as the hand-off table stores it.
ClassMethod Utc(seconds As %Integer) As %String
{
	Set ts = $ZTimeStamp, total = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1) + seconds
	Quit $ZDateTime((total \ 86400)_","_(total # 86400), 3, 1, 0)
}

}
