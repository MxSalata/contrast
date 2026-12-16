/// <p><b>In short.</b> Proves the hand-off that closes a product issue Contrast no longer wants and ends the tasks left
/// open on it, against the product itself. <code>scripts/checks/run.sh</code> runs each test method on the fixture its
/// row of the id table names. It never runs a handler only once: every case runs it twice, and the second run must find
/// the work done and change nothing.</p>
/// Tests of the hand-off that closes a product issue Contrast no longer wants and ends the tasks left open on it
/// (<class>Contrast.Handoff.DecisionTaskCancel</class>), against the product itself.
/// <p>Needs a fresh instance in F1's state with the issue API's route (<code>CONTRAST_ISSUE_ROUTE=api</code>) and
/// test mode on (<code>CONTRAST_TEST_MODE=1</code>), which the published checks never use and which is removed afterwards. The
/// worker's production item is held for the whole class, so each pass is the test's own. Every case runs the handler
/// twice, and the second run must find the work done and change nothing.</p>
/// <p><method>TestSuperseded</method> uses the base workspace's PART001 shortage: it brings its decision issue to a
/// decision awaited in the product's workflow through the real analysis, then moves the planning date forward a day,
/// which supersedes it. The other cases use workspaces of their own, with product issues made for the test (uids that
/// start <code>CONTRAST-TEST-TCN-</code>) and tasks sent by the small items that
/// <class>Contrast.Test.ProductCalls</class> compiles, which this class adds to the production and removes
/// afterwards. A failed assertion whose text starts "setup:" is a miss of the case's preparation, before the hand-off
/// under test ran.</p>
Class Contrast.Test.DecisionTaskCancel Extends %UnitTest.TestCase
{

/// The part whose shortage F1 holds.
Parameter PART = "PART001";

/// A part the product does not hold, for the rows of a test workspace.
Parameter TESTPART = "PARTTC1";

/// Seconds a method waits for an analysis to reach the product's workflow.
Parameter ANALYSISWAIT = 240;

/// The correlation ids of the hand-offs the tests write start with this.
Parameter CIDPREFIX = "c-task-cancel-test-";

/// The answer the product gives a read while its analysis of the issue runs, as seen on the pinned image.
Parameter RUNNING500 = "500 ERROR #5002: ObjectScript error: <UNDEFINED>GetIssueById+2^datamodelAPI.impl.1 *statusCode";

/// 1 when <method>OnBeforeAllTests</method> disabled the worker's production item, so it is enabled again afterwards.
Property WorkerHeld As %Boolean [ InitialExpression = 0 ];

Method OnBeforeAllTests() As %Status
{
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" Quit $$$ERROR($$$GeneralError, "these tests need CONTRAST_TEST_MODE=1")
	If ##class(Contrast.Setup).Setting("CONTRAST_ISSUE_ROUTE") '= "api" Quit $$$ERROR($$$GeneralError, "these tests need CONTRAST_ISSUE_ROUTE=api")
	Set ..WorkerHeld = ##class(Contrast.Test.Worker).HoldWorker()
	Kill ^IRIS.Temp.ContrastProductCallsTest
	Set sc = ##class(Contrast.Test.ProductCalls).CompileItems()
	Set:$$$ISOK(sc) sc = ##class(Contrast.Test.ProductCalls).AddItems()
	Quit sc
}

Method OnAfterAllTests() As %Status
{
	Do ##class(Contrast.Test.ProductCalls).RemoveItems()
	For class = "SENDER", "PROCESS", "ANALYSIS" {
		Set name = $Parameter("Contrast.Test.ProductCalls", class)
		If ##class(%Dictionary.ClassDefinition).%ExistsId(name) Do $System.OBJ.Delete(name, "-d")
	}
	Kill ^IRIS.Temp.ContrastProductCallsTest
	Do ##class(Contrast.Test.Worker).ReleaseWorker(..WorkerHeld)
	Set ..WorkerHeld = 0
	Quit $$$OK
}

/// A decision issue superseded by new evidence, while its issue waits in the product's workflow on the real analysis
/// process. The step writes the cancel with the note "Contrast: superseded by r..."; its first run closes the issue
/// with that note and the hand-off's correlation id, and the product cancels the decision task, so none is left open.
/// The second run reads the closed issue and sends nothing. The worker's own pass then delivers the row.
Method TestSuperseded()
{
	Try {
		Quit:'..ReachAwaiting(.row)
		Set ws = row.workspaceId, old = row.id, uid = row.productIssueUid, subject = ws_"/"_old
		Set before = ..ProductIssue(uid)
		Quit:'$$$AssertTrue($IsObject(before) && (before.status = "workflow"), "setup: the issue of "_old_" waits in the product's workflow")
		Set task = $Select($IsObject(before.latestAnalysis): before.latestAnalysis.workflowId, 1: "")
		Quit:'$$$AssertTrue(..TaskOpen(task), "setup: its decision task "_task_" is open")

		Quit:'..NextDay(.next)
		Do $$$AssertEquals(..IssueState(ws, old), "superseded", "the next day's evidence supersedes "_old)
		Set cancel = ..HandoffOf(ws, old, "decision_task_cancel")
		Quit:'$$$AssertTrue(cancel '= "", "and writes a cancel for it")
		Set note = {}.%FromJSON(##class(Contrast.Test.API).Column("payload", ws, cancel)).note
		Do $$$AssertTrue(note [ "superseded by r", "whose note says so ("_note_")")
		Set cid = ##class(Contrast.Test.API).Column("correlationId", ws, cancel)

		Set mark = ..LastLogId()
		Set answer = ..RunUntil(ws, cancel, .productRef, .message, .waits)
		Do $$$AssertEquals(answer, "done", "the first run is done ("_message_"; "_waits_" not yet first)")
		Do $$$AssertEquals(productRef, uid, "and names the product issue")
		Set path = ..IssuePath(uid)
		Do $$$AssertEquals(..Calls(mark, cid), "GET "_path_" 200,POST "_..ClosePath(uid)_" 200,GET "_path_" 200", "it read the issue, closed it and read it again")
		Set after = ..ProductIssue(uid)
		Do $$$AssertEquals(after.status_" "_after.resolutionType, "closed manual", "the issue reads closed, manual")
		Do $$$AssertEquals($Extract(after.resolutionNote, 1, $Length(note)), note, "its note starts with ours ("_after.resolutionNote_")")
		Do $$$AssertTrue(after.resolutionNote [ ("(cid "_cid_")"), "and carries the hand-off's correlation id")
		Do $$$AssertTrue('..TaskOpen(task), "the decision task is no longer open")
		Do $$$AssertEquals(..OpenTasks(subject), "|", "no decision or inspection task with its subject is open")
		Do $$$AssertEquals(..Ended(mark, task), "", "the product cancelled the task itself: Contrast ended none")
		Do $$$AssertEquals($Piece(..RowColumns(ws, old), "|", 1, 3), "superseded|closed|manual", "our row keeps the product's status and resolution type, and stays superseded")

		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "done", "the second run finds the work done ("_message_")")
		Do $$$AssertEquals(..Calls(mark, cid), "GET "_path_" 200", "with one read and nothing sent")
		Do $$$AssertEquals(..OpenTasks(subject), "|", "and no task open")

		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Do $$$AssertEquals(##class(Contrast.Test.API).Column("state", ws, cancel)_" "_##class(Contrast.Test.API).Column("attempts", ws, cancel), "delivered 1", "the worker's pass delivers the row at its first attempt")
	} Catch ex {
		Do $$$AssertFailure("TestSuperseded raised "_ex.DisplayString())
	}
}

/// A decision issue cancelled because its shortage resolved, whose product issue is still open and whose decision task
/// the product does not know: the first run closes the issue, finds the task by the issue's exact subject and ends it,
/// so the process waiting on it resumes with Cancelled. Our row keeps what the product then holds, its status and
/// resolution type, and nothing else of it changes. The second run sends nothing, ends nothing and writes nothing.
/// The mark of the product's status step that a raise left on the issue goes with a run that is done, and stays
/// through a run that answers not yet.
Method TestResolved()
{
	Set ws = "t-tc-res-"_$Job, id = "di-1-"_..#TESTPART_"-1-r1", subject = ws_"/"_id
	Try {
		Set uid = ..NewIssue("resolved")
		Quit:'$$$AssertTrue(uid '= "", "setup: a product issue is made for the row")
		Do ..MakeIssueRow(ws, id, "shortage", "cancelled", uid, "")
		Set task = ..Send(subject, "ContrastDecisions", "A,B,C", 1)
		Quit:'$$$AssertTrue(task '= "", "setup: a decision task with its subject waits in the worklist")
		Set cancel = ..QueueCancel(ws, "decision_issue", id, "Contrast: resolved", .cid)
		Set kept = ..RowColumns(ws, id)
		// The mark a raise leaves when it started the product's step for the issue and no decision followed.
		Set ^Contrast.StepStarted(uid) = $ListBuild(ws, "ho-raise-test", "2026-11-30 12:00:00")

		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "done", "the first run is done ("_message_")")
		Do $$$AssertEquals(productRef, uid, "and names the product issue")
		Do $$$AssertEquals($Data(^Contrast.StepStarted(uid)), 0, "the mark of the product's step on the issue is gone with the close")
		Set path = ..IssuePath(uid)
		Do $$$AssertEquals(..Calls(mark, cid), "GET "_path_" 200,POST "_..ClosePath(uid)_" 200,GET "_path_" 200", "it read the issue, closed it and read it again")
		Set after = ..ProductIssue(uid)
		Do $$$AssertEquals(after.status_" "_after.resolutionType, "closed manual", "the issue reads closed, manual")
		Do $$$AssertEquals($Piece(after.resolutionNote, " (cid "), "Contrast: resolved", "with our note ("_after.resolutionNote_")")
		Do $$$AssertEquals(..Ended(mark, task), "EndTask "_task_" ok", "the task the product left open is ended")
		Do $$$AssertEquals(##class(Contrast.Test.ProductCalls).Answer(subject), "Cancelled", "and its process resumed with Cancelled")
		Do $$$AssertEquals(..OpenTasks(subject), "|", "no task with its subject is open")
		// The product's issue carries no time of close, so its last-updated time stands for it on our row.
		Do $$$AssertEquals(after.%Get("closedAt"), "", "the product's issue gives no time of close")
		Set columns = ..RowColumns(ws, id), closed = $Piece(columns, "|", 4)
		Set want = "cancelled|closed|manual|"_closed_"|"_$Piece(kept, "|", 5)
		Do $$$AssertEquals(columns, want, "our row keeps the product's status and resolution type, and nothing else changes but its closing time ("_kept_")")
		Set updated = $Translate($Extract(after.%Get("lastUpdatedTime"), 1, 19), "T", " ")
		Do $$$AssertTrue((closed ? 4N1"-"2N1"-"2N1" "2N1":"2N1":"2N) && (closed ']] updated) && (closed ]] $Piece(kept, "|", 4)), "its closing time is the product's last-updated time as the run read it ("_closed_", the issue reads "_after.%Get("lastUpdatedTime")_" now)")

		// While another process holds the workspace's lock, the record waits: the run answers not yet and says so.
		Set hold = ##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS") + 4
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.API).HoldLock(ws, hold, $Job)
		Quit:'$$$AssertEquals($System.Event.Wait("", 20), 1, "setup: another process holds the workspace's lock")
		Set ^Contrast.StepStarted(uid) = $ListBuild(ws, "ho-raise-test", "2026-11-30 12:00:00")
		Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "not_yet", "while the workspace is busy the run answers not yet")
		Do $$$AssertEquals($Data(^Contrast.StepStarted(uid)), 1, "and leaves the mark")
		Do $$$AssertTrue(message [ ("Issue "_uid_" reads closed, and its close is recorded on our decision issue once its workspace is free"), "and says so ("_message_")")
		Do $$$AssertEquals(..RowColumns(ws, id), want, "with the row as it was")
		Quit:'$$$AssertEquals($System.Event.Wait("", hold + 10), 1, "setup: the other process lets the lock go")

		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "done", "the second run finds the work done ("_message_")")
		Do $$$AssertEquals(..Calls(mark, cid), "GET "_path_" 200", "with one read and nothing sent")
		Do $$$AssertEquals(..Ended(mark, task), "", "and nothing ended")
		Do $$$AssertEquals(..RowColumns(ws, id), want, "and the row as the first run left it")
		Do $$$AssertEquals($Data(^Contrast.StepStarted(uid)), 0, "and the mark gone")
	} Catch ex {
		Do $$$AssertFailure("TestResolved raised "_ex.DisplayString())
	}
	Kill:$Get(uid)'="" ^Contrast.StepStarted(uid)
	Do ..CleanTest(ws)
}

/// A product issue with no row of ours, named by its uid: the first run closes it, the second reads it closed and
/// sends nothing. A uid the product does not hold has nothing to close: each run is done after one read, naming the
/// uid.
Method TestProductIssue()
{
	Set ws = "t-tc-pi-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set uid = ..NewIssue("product")
		Quit:'$$$AssertTrue(uid '= "", "setup: a product issue is made")
		Set cancel = ..QueueCancel(ws, "product_issue", uid, "Contrast: replaced by a new issue", .cid)
		Set path = ..IssuePath(uid)

		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "done", "the first run is done ("_message_")")
		Do $$$AssertEquals(productRef, uid, "and names the issue")
		Do $$$AssertEquals(..Calls(mark, cid), "GET "_path_" 200,POST "_..ClosePath(uid)_" 200,GET "_path_" 200", "it read the issue, closed it and read it again")
		Set after = ..ProductIssue(uid)
		Do $$$AssertEquals(after.status_" "_$Piece(after.resolutionNote, " (cid "), "closed Contrast: replaced by a new issue", "the issue reads closed with our note")
		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "done", "the second run finds the work done ("_message_")")
		Do $$$AssertEquals(..Calls(mark, cid), "GET "_path_" 200", "with one read and nothing sent")

		Set none = uid_"-NONE"
		Set cancel = ..QueueCancel(ws, "product_issue", none, "Contrast: replaced by a new issue", .cid)
		For run = 1, 2 {
			Set mark = ..LastLogId()
			Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message)_" "_productRef, "done "_none, "run "_run_": an issue the product does not hold has nothing to close")
			Do $$$AssertEquals(..Calls(mark, cid), "GET "_..IssuePath(none)_" 404", "after one read")
		}
	} Catch ex {
		Do $$$AssertFailure("TestProductIssue raised "_ex.DisplayString())
	}
	Do ..CleanTest(ws)
}

/// A decision issue with no product issue (one never raised in the product, or a simulated one), and a cancel whose
/// decision issue is not there: each run is done with no product call. An object of a type the hand-off does not act
/// on fails with a sentence.
Method TestNoUid()
{
	Set ws = "t-tc-nouid-"_$Job, id = "di-1-"_..#TESTPART_"-1-r1"
	Try {
		Do ..MakeIssueRow(ws, id, "shortage", "superseded", "", "")
		For object = id, "di-1-"_..#TESTPART_"-1-r9" {
			Set cancel = ..QueueCancel(ws, "decision_issue", object, "Contrast: superseded by r2", .cid)
			For run = 1, 2 {
				Set mark = ..LastLogId()
				Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message)_" "_productRef, "done ", "run "_run_" for "_object_" is done with no product issue")
				Do $$$AssertEquals(..Calls(mark, cid), "", "and makes no product call")
			}
		}
		Set cancel = ..QueueCancel(ws, "shortage", "se-1-"_..#TESTPART_"-1", "Contrast: resolved", .cid)
		Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "failed", "an object of another type fails")
		Do $$$AssertTrue(message [ "cannot act on an object of type shortage", "and says why ("_message_")")
	} Catch ex {
		Do $$$AssertFailure("TestNoUid raised "_ex.DisplayString())
	}
	Do ..CleanTest(ws)
}

/// While the product's analysis of an issue is starting, a close answers 400 "in progress": the run is not yet, with
/// a sentence that says so. Any other 400 fails the attempt with the product's message.
Method TestInProgressNotYet()
{
	Set class = "Contrast.Handoff.DecisionTaskCancel", what = "the close of issue CONTRAST-TEST-TCN-X"
	Set starting = "400 Issue Analysis for [CONTRAST-TEST-TCN-X] is in progress"
	Do $$$AssertEquals($ClassMethod(class, "Refusal", 400, starting, what, .message), "not_yet", "a 400 in progress is not yet")
	Do $$$AssertTrue((message [ "still starting") && (message [ starting), "and says the analysis is still starting ("_message_")")
	Do $$$AssertEquals($ClassMethod(class, "Refusal", 400, "400 Invalid issue", what, .message), "failed", "another 400 fails")
	Do $$$AssertTrue(message [ "400 Invalid issue", "with the product's message ("_message_")")
}

/// While the product's analysis of an issue runs, a read answers 500 with the error of its GetIssueById: the run is
/// not yet, twice. A bare 500 with no message names no running analysis and fails. Once the product records the analysis as ended,
/// the same row closes the issue.
Method TestRunningAnalysisNotYet()
{
	Set ws = "t-tc-run-"_$Job
	Try {
		Set class = "Contrast.Handoff.DecisionTaskCancel", what = "the read of issue CONTRAST-TEST-TCN-X"
		Do $$$AssertEquals($ClassMethod(class, "Refusal", 500, ..#RUNNING500, what, .message), "not_yet", "a 500 that names GetIssueById is not yet")
		Do $$$AssertTrue(message [ "still running", "and says the analysis is still running ("_message_")")
		Do $$$AssertEquals($ClassMethod(class, "Refusal", 500, "500", what, .message), "failed", "the bare 500 names no running analysis and fails")
		Do $$$AssertTrue(message '[ "still running", "and does not say the analysis is running ("_message_")")

		Quit:'..StartRunning(ws, "running", .uid, .cancel, .cid)
		For run = 1, 2 {
			Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "not_yet", "run "_run_" while it runs is not yet ("_message_")")
		}
		Set deadline = $ZHorolog + 90, answer = ""
		While $ZHorolog < deadline {
			Set answer = ..RunRow(ws, cancel, .productRef, .message)
			Quit:answer'="not_yet"
			Hang 2
		}
		Do $$$AssertEquals(answer, "done", "once the analysis is recorded the run closes the issue ("_message_")")
		Do $$$AssertEquals(..ProductIssue(uid).status, "closed", "and the issue reads closed")
	} Catch ex {
		Do $$$AssertFailure("TestRunningAnalysisNotYet raised "_ex.DisplayString())
	}
	Do ..CleanTest(ws)
}

/// Any 500 other than the product's running analysis, and any other failing status, fail the attempt from the first,
/// with the product's message.
Method TestOther500Counted()
{
	Set class = "Contrast.Handoff.DecisionTaskCancel", what = "the read of issue CONTRAST-TEST-TCN-X"
	Set other = "500 ERROR #5001: the issue was not saved"
	Do $$$AssertEquals($ClassMethod(class, "Refusal", 500, other, what, .message), "failed", "any other 500 fails from the first")
	Do $$$AssertTrue((message [ other) && (message [ "; see "), "with the product's message and where to look ("_message_")")
	Do $$$AssertEquals($ClassMethod(class, "Refusal", 503, "503", what, .message), "failed", "a 503 fails")
}

/// The run keeps no clock of its own: with the hand-off's first "not yet" 125 seconds old, the product's 500 of a
/// running analysis is still not yet. The worker bounds the wait by 120 seconds from the first "not yet", not by the
/// attempts: with the row at its first attempt and the first "not yet" 61 and then 115 seconds old, its pass keeps
/// the row queued with the attempt not counted; at 125 seconds its pass fails the row at once, with the run's
/// sentence as its last error.
Method TestNotYetBounded()
{
	Set ws = "t-tc-bound-"_$Job
	Try {
		Quit:'..StartRunning(ws, "bounded", .uid, .cancel, .cid)
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET firstNotYetAt = ? WHERE workspaceId = ? AND id = ?", ..Utc(-125), ws, cancel)
		Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "not_yet", "with the first not yet 125 seconds old the run is still not yet ("_message_")")
		For age = 61, 115, 125 {
			Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET attempts = 1, firstNotYetAt = ?, nextAttemptAt = ? WHERE workspaceId = ? AND id = ?", ..Utc(-age), ..Utc(-1), ws, cancel)
			Do ##class(Contrast.BS.HandoffWorker).TestRun()
			Set sc = ##class(Contrast.Product.Issues).Read(uid, ..NewCid(), .code, .text)
			If code '= 500 {
				Do $$$AssertFailure("setup: the product's analysis ended before the worker's pass at "_age_" seconds, so the pass did not meet the 500 (HTTP "_code_")")
				Quit
			}
			Set got = ##class(Contrast.Test.API).Column("state", ws, cancel)_" "_##class(Contrast.Test.API).Column("attempts", ws, cancel)
			If age < 120 {
				Do $$$AssertEquals(got, "queued 1", "with the first not yet "_age_" seconds old the worker keeps the row queued, its attempt not counted")
			} Else {
				Do $$$AssertEquals(got, "failed 2", "with the first not yet "_age_" seconds old the worker fails the row at once, at its second attempt")
				Do $$$AssertTrue(##class(Contrast.Test.API).Column("lastError", ws, cancel) [ "still running", "with the run's sentence as its last error")
			}
		}
		Do ..CloseWhenReady(uid)
	} Catch ex {
		Do $$$AssertFailure("TestNotYetBounded raised "_ex.DisplayString())
	}
	Do ..CleanTest(ws)
}

/// The product closed an issue of ours while its decision task stayed open (as when its own minute check closes an
/// issue that is no longer valid): the first run sends no close, finds the task by the issue's exact subject and ends
/// it; the second ends nothing. The same holds for an issue the product no longer holds (a 404 on the read), and for
/// an issue closed by someone else between the run's read and its close, whose close answers 400 "already closed".
/// With more decision tasks open on the subject than one run ends, the run's done test sees the one left and fails
/// the attempt; the next run ends it.
Method TestClosedTaskOpen()
{
	Set ws = "t-tc-open-"_$Job, id = "di-1-"_..#TESTPART_"-1-r1", subject = ws_"/"_id
	Set gone = "t-tc-gone-"_$Job, goneSubject = gone_"/"_id
	Set race = "t-tc-race-"_$Job, raceSubject = race_"/"_id
	Set many = "t-tc-many-"_$Job, manySubject = many_"/"_id
	Try {
		// The issue already closed, with our decision task open.
		Set uid = ..NewIssue("closed")
		Quit:'$$$AssertTrue(uid '= "", "setup: a product issue is made for the row")
		Do ..MakeIssueRow(ws, id, "shortage", "cancelled", uid, "")
		Set task = ..Send(subject, "ContrastDecisions", "A,B,C", 1)
		Quit:'$$$AssertTrue(task '= "", "setup: a decision task with its subject waits in the worklist")
		Set sc = ##class(Contrast.Product.Issues).Close(uid, "Closed for the test", ..NewCid(), .code, .text)
		Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 200), "setup: the issue is closed first (HTTP "_code_")")
		Set cancel = ..QueueCancel(ws, "decision_issue", id, "Contrast: resolved", .cid)

		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "done", "the first run is done ("_message_")")
		Do $$$AssertEquals(..Calls(mark, cid), "GET "_..IssuePath(uid)_" 200", "it read the closed issue and sent no close")
		Do $$$AssertEquals(..Ended(mark, task), "EndTask "_task_" ok", "it ended the task left open")
		Do $$$AssertEquals(##class(Contrast.Test.ProductCalls).Answer(subject), "Cancelled", "and its process resumed with Cancelled")
		Set after = ..ProductIssue(uid)
		Do $$$AssertEquals($Piece(after.resolutionNote, " (cid "), "Closed for the test", "the issue's own note is left as it was")
		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "done", "the second run finds the work done ("_message_")")
		Do $$$AssertEquals(..Ended(mark, task), "", "and ends nothing")

		// The issue deleted from the product (a 404), with our decision task open: read as closed.
		Set none = "CONTRAST-TEST-TCN-GONE-"_$Job_"-"_$Increment(^IRIS.Temp.ContrastTaskCancelTest("uid"))
		Do ..MakeIssueRow(gone, id, "shortage", "cancelled", none, "")
		Set task = ..Send(goneSubject, "ContrastDecisions", "A,B,C", 1)
		Quit:'$$$AssertTrue(task '= "", "setup: a decision task waits on the subject of an issue the product does not hold")
		Set cancel = ..QueueCancel(gone, "decision_issue", id, "Contrast: reset", .cid)
		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(gone, cancel, .productRef, .message)_" "_productRef, "done "_none, "an issue the product no longer holds is read as closed: done, naming its uid ("_message_")")
		Do $$$AssertEquals(..Calls(mark, cid), "GET "_..IssuePath(none)_" 404", "after one read and no close")
		Do $$$AssertEquals(..Ended(mark, task), "EndTask "_task_" ok", "and its decision task is ended")
		Do $$$AssertEquals(##class(Contrast.Test.ProductCalls).Answer(goneSubject), "Cancelled", "its process resumed with Cancelled")
		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(gone, cancel, .productRef, .message), "done", "the second run finds the work done ("_message_")")
		Do $$$AssertEquals(..Ended(mark, task), "", "and ends nothing")

		// The issue read open, then closed by someone else before the run's close: the close answers 400 "already
		// closed", and the run goes on to the task.
		Set uid = ..NewIssue("race")
		Quit:'$$$AssertTrue(uid '= "", "setup: a product issue is made for the row")
		Do ..MakeIssueRow(race, id, "shortage", "cancelled", uid, "")
		Set task = ..Send(raceSubject, "ContrastDecisions", "A,B,C", 1)
		Quit:'$$$AssertTrue(task '= "", "setup: a decision task with its subject waits in the worklist")
		Set cancel = ..QueueCancel(race, "decision_issue", id, "Contrast: resolved", .cid)
		Set stale = ..ProductIssue(uid)
		Quit:'$$$AssertTrue($IsObject(stale) && (stale.status '= "closed"), "setup: the run's read finds the issue open")
		Set sc = ##class(Contrast.Product.Issues).Close(uid, "Closed by someone else", ..NewCid(), .code, .text)
		Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 200), "setup: someone else closes it before the run's close (HTTP "_code_")")
		Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(race, cancel, 0)
		Set mark = ..LastLogId()
		Do $$$AssertEquals(##class(Contrast.Handoff.DecisionTaskCancel).Settle(handoff, uid, raceSubject, 0, stale, .message), "done", "the run that read it open is done ("_message_")")
		Do $$$AssertEquals(..Calls(mark, cid), "POST "_..ClosePath(uid)_" 400,GET "_..IssuePath(uid)_" 200", "its close answered 400 and it read the issue again")
		Do $$$AssertEquals(..Ended(mark, task), "EndTask "_task_" ok", "and it ended the task")
		Do $$$AssertEquals($Piece(..ProductIssue(uid).resolutionNote, " (cid "), "Closed by someone else", "the issue's note is the first close's")
		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(race, cancel, .productRef, .message), "done", "the second run finds the work done ("_message_")")
		Do $$$AssertEquals(..Ended(mark, task), "", "and ends nothing")

		// Four decision tasks open on the subject, one more than a run ends: the first run's done test fails the
		// attempt, naming the task left; the next run ends it and is done.
		Set uid = ..NewIssue("many")
		Quit:'$$$AssertTrue(uid '= "", "setup: a product issue is made for the row")
		Do ..MakeIssueRow(many, id, "shortage", "cancelled", uid, "")
		Set tasks = ""
		For i = 1:1:4 {
			Set task = ..Send(manySubject, "ContrastDecisions", "A,B,C", 1)
			Quit:'$$$AssertTrue(task '= "", "setup: decision task "_i_" with the subject waits in the worklist")
			Set tasks = tasks_$ListBuild(task)
		}
		Quit:$ListLength(tasks)'=4
		Set distinct = 1
		For i = 2:1:4 { Set:$ListFind($List(tasks, 1, i - 1), $List(tasks, i)) distinct = 0 }
		Quit:'$$$AssertTrue(distinct, "setup: the four tasks are four different tasks ("_$ListToString(tasks)_")")
		Set cancel = ..QueueCancel(many, "decision_issue", id, "Contrast: resolved", .cid)
		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(many, cancel, .productRef, .message), "failed", "the first run fails the attempt")
		Set left = $List(tasks, 1)
		Do $$$AssertTrue(message [ ("task "_left_" about it is still open"), "naming the oldest task, left open ("_message_")")
		Do $$$AssertEquals(..TaskOpen(left)_..TaskOpen($List(tasks, 2))_..TaskOpen($List(tasks, 3))_..TaskOpen($List(tasks, 4)), "1000", "after ending the three newest")
		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(many, cancel, .productRef, .message), "done", "the next run is done ("_message_")")
		Do $$$AssertEquals(..Ended(mark, left), "EndTask "_left_" ok", "and ends the task left")
		Do $$$AssertEquals(..OpenTasks(manySubject), "|", "no task with the subject is open")
	} Catch ex {
		Do $$$AssertFailure("TestClosedTaskOpen raised "_ex.DisplayString())
	}
	For w = ws, gone, race, many { Do ..CleanTest(w) }
}

/// Two decision issues whose keys share a beginning (r1 and r10), each with a decision task and an inspection task
/// open on its subject: the cancel of r1, decided with inspect, ends r1's decision task and withdraws r1's inspection
/// task, and leaves both tasks of r10 open and unanswered. The second run touches nothing.
Method TestExactSubject()
{
	Set ws = "t-tc-exact-"_$Job, id = "di-1-LOC-WARE-001-1-r1", subject = ws_"/"_id, other = subject_"0"
	Set keep = ""
	Try {
		Set uid = ..NewIssue("exact")
		Quit:'$$$AssertTrue(uid '= "", "setup: a product issue is made for the row")
		Do ..MakeIssueRow(ws, id, "humidity", "decided", uid, "inspect")
		Set sc = ##class(Contrast.Product.Issues).Close(uid, "Contrast: inspect", ..NewCid(), .code, .text)
		Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 200), "setup: the issue reads closed, as after the decision (HTTP "_code_")")
		Set inspection = ..Send(subject, "ContrastInspection", "Done,Withdrawn", 0)
		Set decision = ..Send(subject, "ContrastDecisions", "A,B,C,D", 1)
		Set otherInspection = ..Send(other, "ContrastInspection", "Done,Withdrawn", 0)
		Set otherDecision = ..Send(other, "ContrastDecisions", "A,B,C,D", 1)
		Set keep = $ListBuild(otherDecision, otherInspection)
		Quit:'$$$AssertTrue((inspection '= "") && (decision '= "") && (otherInspection '= "") && (otherDecision '= ""), "setup: both kinds of task are open on "_id_" and on "_id_"0")
		Set cancel = ..QueueCancel(ws, "decision_issue", id, "Contrast: reset", .cid)

		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "done", "the first run is done ("_message_")")
		Do $$$AssertEquals(..Ended(mark, decision), "EndTask "_decision_" ok", "it ends r1's decision task")
		Do $$$AssertEquals(..Ended(mark, inspection), "Cancel "_inspection_" ok", "and withdraws r1's inspection task")
		Do $$$AssertEquals(..Ended(mark, otherDecision)_..Ended(mark, otherInspection), "", "and touches neither task of r10")
		Do $$$AssertTrue(..TaskOpen(otherDecision) && ..TaskOpen(otherInspection), "both tasks of r10 are still open")
		Do $$$AssertEquals($Data(^IRIS.Temp.ContrastProductCallsTest("answer", other)), 0, "and r10's process has had no answer")

		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "done", "the second run finds the work done ("_message_")")
		Do $$$AssertEquals(..Ended(mark, decision)_..Ended(mark, inspection)_..Ended(mark, otherDecision)_..Ended(mark, otherInspection), "", "and touches no task")
	} Catch ex {
		Do $$$AssertFailure("TestExactSubject raised "_ex.DisplayString())
	}
	Do ..EndLeft(keep)
	Do ..CleanTest(ws)
}

/// A reset's humidity decision issue, decided with inspect, whose issue reads closed: its inspection task is open, and
/// so is a decision task on the same subject. The first run ends the decision task (its process resumes with
/// Cancelled) and withdraws the inspection task, each through the call meant for it. The second run touches neither.
/// A humidity decision issue decided with another option leaves an inspection task on its subject as it is.
Method TestInspectionTask()
{
	Set ws = "t-tc-insp-"_$Job, id = "di-1-LOC-WARE-001-1-r1", subject = ws_"/"_id
	Set other = "t-tc-dism-"_$Job, otherSubject = other_"/"_id, keep = ""
	Try {
		Set uid = ..NewIssue("humidity")
		Quit:'$$$AssertTrue(uid '= "", "setup: a product issue is made for the row")
		Do ..MakeIssueRow(ws, id, "humidity", "decided", uid, "inspect")
		Set sc = ##class(Contrast.Product.Issues).Close(uid, "Contrast: inspect", ..NewCid(), .code, .text)
		Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 200), "setup: the issue reads closed, as after the decision (HTTP "_code_")")
		Set inspection = ..Send(subject, "ContrastInspection", "Done,Withdrawn", 0)
		Quit:'$$$AssertTrue(inspection '= "", "setup: an inspection task with its subject is open")
		Set decision = ..Send(subject, "ContrastDecisions", "A,B,C,D", 1)
		Quit:'$$$AssertTrue(decision '= "", "setup: and a decision task with the same subject")
		Set cancel = ..QueueCancel(ws, "decision_issue", id, "Contrast: reset", .cid)

		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "done", "the first run is done ("_message_")")
		Do $$$AssertEquals(..Calls(mark, cid), "GET "_..IssuePath(uid)_" 200", "it read the closed issue and sent no close")
		Do $$$AssertEquals(..Ended(mark, decision), "EndTask "_decision_" ok", "the decision task is ended")
		Do $$$AssertEquals(##class(Contrast.Test.ProductCalls).Answer(subject), "Cancelled", "and its process resumed with Cancelled")
		Do $$$AssertEquals(..Ended(mark, inspection), "Cancel "_inspection_" ok", "the inspection task is withdrawn, not ended")
		Do $$$AssertTrue('..TaskOpen(inspection) && '..TaskOpen(decision), "neither task is open")

		Set mark = ..LastLogId()
		Do $$$AssertEquals(..RunRow(ws, cancel, .productRef, .message), "done", "the second run finds the work done ("_message_")")
		Do $$$AssertEquals(..Ended(mark, decision)_..Ended(mark, inspection), "", "and touches neither task")

		// Decided with dismiss: an inspection task on its subject is not this hand-off's to withdraw.
		Set uid = ..NewIssue("dismiss")
		Quit:'$$$AssertTrue(uid '= "", "setup: a product issue is made for the dismissed row")
		Do ..MakeIssueRow(other, id, "humidity", "decided", uid, "dismiss")
		Set sc = ##class(Contrast.Product.Issues).Close(uid, "Contrast: dismiss", ..NewCid(), .code, .text)
		Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 200), "setup: its issue reads closed (HTTP "_code_")")
		Set inspection = ..Send(otherSubject, "ContrastInspection", "Done,Withdrawn", 0)
		Set keep = $ListBuild(inspection)
		Quit:'$$$AssertTrue(inspection '= "", "setup: an inspection task with its subject is open")
		Set cancel = ..QueueCancel(other, "decision_issue", id, "Contrast: reset", .cid)
		For run = 1, 2 {
			Set mark = ..LastLogId()
			Do $$$AssertEquals(..RunRow(other, cancel, .productRef, .message), "done", "run "_run_" of a row decided with dismiss is done ("_message_")")
			Do $$$AssertEquals(..Ended(mark, inspection), "", "and leaves the inspection task alone")
			Do $$$AssertTrue(..TaskOpen(inspection), "which is still open")
		}
	} Catch ex {
		Do $$$AssertFailure("TestInspectionTask raised "_ex.DisplayString())
	}
	Do ..EndLeft(keep)
	Do ..CleanTest(ws)
	Do ..CleanTest(other)
}

// ---- A running analysis ----

/// Makes a test workspace <var>ws</var> with a product issue (its uid in <var>uid</var>) and a cancel of it (its id
/// in <var>cancel</var>, its correlation id in <var>cid</var>), starts the product's analysis of the issue early in a
/// minute, and waits until a read answers the 500 of a running analysis. Returns 0 after a failed assertion.
Method StartRunning(ws As %String, what As %String, Output uid As %String, Output cancel As %String, Output cid As %String) As %Boolean
{
	Set cancel = "", cid = ""
	Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
	Set uid = ..NewIssue(what)
	Quit:'$$$AssertTrue(uid '= "", "setup: a product issue is made") 0
	Set cancel = ..QueueCancel(ws, "product_issue", uid, "Contrast: replaced by a new issue", .cid)
	// The product answers 500 while the analysis runs, until its next full minute: start early in a minute.
	Hang:$Piece($Horolog, ",", 2)#60>30 60-($Piece($Horolog, ",", 2)#60)
	Set sc = ##class(Contrast.Product.Issues).RunAnalysis(uid, $Parameter("Contrast.Test.ProductCalls", "PROCESS"), ..NewCid(), .code, .text)
	Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 201), "setup: its analysis is started (HTTP "_code_")") 0
	Quit:'$$$AssertTrue(##class(Contrast.Test.ProductCalls).WaitFor("analysis", uid), "setup: the named process received the analysis request") 0
	Set deadline = $ZHorolog + 15, code = 0
	While (code '= 500) && ($ZHorolog < deadline) {
		Set sc = ##class(Contrast.Product.Issues).Read(uid, ..NewCid(), .code, .text)
		Hang:code'=500 0.5
	}
	Quit $$$AssertEquals(code, 500, "setup: while it runs the product answers a read with 500 ("_text_")")
}

/// Closes the test issue <var>uid</var> once the product's analysis of it has ended, at most 90 seconds, so no test
/// issue is left open.
ClassMethod CloseWhenReady(uid As %String)
{
	Set deadline = $ZHorolog + 90
	While $ZHorolog < deadline {
		Set sc = ##class(Contrast.Product.Issues).Close(uid, "Closed after the test", ..NewCid(), .code, .text)
		Quit:$$$ISOK(sc)&&((code=200)||((code=400)&&(text["already closed")))
		Hang 2
	}
}

/// Ends or withdraws the workflow tasks in the list <var>tasks</var> that a test left open on purpose.
ClassMethod EndLeft(tasks As %List)
{
	For i = 1:1:$ListLength(tasks) {
		Set task = $ListGet(tasks, i)
		Continue:'..TaskOpen(task)
		Set response = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task, 0)
		If $IsObject(response) && (response.%Actions = "Done,Withdrawn") {
			Do ##class(Contrast.Product.Workflow).Cancel(task)
		} Else {
			Do ##class(Contrast.Product.Workflow).EndTask(task)
		}
	}
}

/// The open decision task and the open inspection task with the exact subject <var>subject</var>, joined by a bar.
ClassMethod OpenTasks(subject As %String) As %String
{
	Quit ##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision")_"|"_##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection")
}

// ---- The base workspace's decision issue ----

/// The current decision issue of the part in the base workspace, read fresh, or "".
ClassMethod Current() As Contrast.Data.DecisionIssue
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 d.id FROM Contrast_Data.DecisionIssue d, Contrast_Data.ShortageEpisode e WHERE e.workspaceId = d.workspaceId AND e.id = d.episodeId AND d.workspaceId = 'base' AND d.subjectKind = 'shortage' AND e.partId = ? ORDER BY d.generation DESC, d.evidenceRevision DESC", ..#PART)
	If 'rs.%Next() Quit ""
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", rs.%GetData(1), 0)
	If $IsObject(row) Do row.%Reload()
	Quit row
}

/// Brings the part's decision issue to a decision awaited in the product's workflow, through the worker's passes and
/// the product's analysis: a row raising or analysing is driven on, a row being decided is let finish, and a row that
/// is final or failed is followed by the next day's review. Returns 0 after a failed assertion.
Method ReachAwaiting(Output row As Contrast.Data.DecisionIssue) As %Boolean
{
	Set row = ..Current()
	If '$$$AssertTrue($IsObject(row), "setup: the base workspace holds a decision issue for "_..#PART) Quit 0
	If row.state = "deciding" Do ..Passes(row.id, ",decided,failed,", 75) Do row.%Reload()
	If ",decided,superseded,cancelled,failed," [ (","_row.state_",") {
		Quit:'..NextDay(.row) 0
	}
	Do ..Passes(row.id, ",awaiting_decision,failed,superseded,cancelled,", ..#ANALYSISWAIT)
	Do row.%Reload()
	Quit:'$$$AssertEquals(row.state, "awaiting_decision", "setup: the decision issue "_row.id_" awaits a decision") 0
	// The product answers 500 on the issue until its next full minute, so the raise is delivered a little later.
	Set raise = ..HandoffOf("base", row.id, "decision_issue_raise"), deadline = $ZHorolog + ..#ANALYSISWAIT
	While (##class(Contrast.Test.API).Column("state", "base", raise) '= "delivered") && ($ZHorolog < deadline) {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Hang 1
	}
	Quit $$$AssertEquals(##class(Contrast.Test.API).Column("state", "base", raise), "delivered", "setup: its raise is delivered")
}

/// Runs the worker's passes until the base decision issue <var>id</var> reads one of <var>states</var> (a
/// comma-separated list with commas at both ends), at most <var>seconds</var> seconds.
ClassMethod Passes(id As %String, states As %String, seconds As %Integer)
{
	Set deadline = $ZHorolog + seconds
	While $ZHorolog < deadline {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Quit:states[(","_..IssueState("base", id)_",")
		Hang 1
	}
}

/// Moves the base workspace's planning date forward a day, the next day's review: the part's decision issue that
/// is not final is superseded, or a decided one is asked again, with a new decision issue raising.
Method NextDay(Output row As Contrast.Data.DecisionIssue) As %Boolean
{
	Set before = ..Current()
	Set ws = ##class(Contrast.Data.Workspace).KeyIdxOpen("base", 0)
	Do ws.%Reload()
	Set sc = ##class(Contrast.Workspace).TestSettings("base", {"planningDate": ($ZDate(ws.planningDate + 1, 3))})
	Quit:'$$$AssertStatusOK(sc, "setup: the planning date moves forward a day") 0
	Set row = ..Current()
	Quit $$$AssertTrue($IsObject(row) && (row.id '= before.id) && (row.state = "raising"), "setup: the next day's review raises a new decision issue ("_$Select($IsObject(row): row.id_" "_row.state, 1: "none")_")")
}

// ---- Rows, issues and tasks made for a test ----

/// Writes a decision issue <var>id</var> of kind <var>kind</var> in state <var>state</var> in the test workspace
/// <var>ws</var> (made here), with the product uid <var>uid</var> and the option <var>option</var> chosen ("" for
/// none).
ClassMethod MakeIssueRow(ws As %String, id As %String, kind As %String, state As %String, uid As %String, option As %String)
{
	Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
	Set row = ##class(Contrast.Data.DecisionIssue).%New()
	Set row.workspaceId = ws, row.generation = 1, row.id = id, row.subjectKind = kind
	Set row.episodeId = $Select(kind = "humidity": "xe-1-LOC-WARE-001-1", 1: "se-1-"_..#TESTPART_"-1"), row.evidenceRevision = 1
	Set row.route = "api", row.simulated = 0, row.state = state, row.decisionDigest = "test", row.legalOptions = "A,B,C"
	Set row.rulesPick = $Select(option '= "": option, 1: "ask_dock"), row.productIssueUid = uid
	Set row.raisedAt = ..Utc(0), row.correlationId = ..NewCid()
	If option '= "" Set row.selectedOption = option, row.choiceSource = "panel", row.decidedAt = ..Utc(0)
	$$$ThrowOnError(row.%Save())
}

/// Queues a cancel on the object <var>objectId</var> of type <var>objectType</var> in the test workspace <var>ws</var>
/// with the note <var>note</var>, under its lock and in a transaction of its own, and returns its id with its
/// correlation id in <var>cid</var>. No pass runs it unless the test runs one.
ClassMethod QueueCancel(ws As %String, objectType As %String, objectId As %String, note As %String, Output cid As %String) As %String
{
	Set id = "", cid = ..NewCid()
	If '##class(Contrast.Workspace).Lock(ws) Quit ""
	Try {
		TStart
		Set id = ##class(Contrast.Handoff).Enqueue(ws, 1, "decision_task_cancel", objectType, objectId, {"note": (note)}, cid)
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock(ws)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit id
}

/// Runs the handler of the hand-off <var>id</var> of workspace <var>ws</var> once, as the worker would.
ClassMethod RunRow(ws As %String, id As %String, Output productRef As %String, Output message As %String) As %String
{
	Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, id, 0)
	Do handoff.%Reload()
	Quit ##class(Contrast.Handoff.DecisionTaskCancel).Run(handoff, .productRef, .message)
}

/// Runs the hand-off <var>id</var> as <method>RunRow</method> does until it answers something other than not yet, at
/// most 90 seconds (the product's 500 window ends at its next full minute). <var>waits</var> counts the not yet
/// answers.
ClassMethod RunUntil(ws As %String, id As %String, Output productRef As %String, Output message As %String, Output waits As %Integer) As %String
{
	Set deadline = $ZHorolog + 90, waits = 0, answer = ""
	While $ZHorolog < deadline {
		Set answer = ..RunRow(ws, id, .productRef, .message)
		Quit:answer'="not_yet"
		Set waits = waits + 1
		Hang 2
	}
	Quit answer
}

/// Makes a product issue for a test, with no process named, so nothing analyses it unless the test asks; on the last
/// product of the product's data, away from the part F1's shortage uses. Returns its uid, or "".
ClassMethod NewIssue(what As %String) As %String
{
	Set uid = "CONTRAST-TEST-TCN-"_$ZConvert(what, "U")_"-"_$Job_"-"_$Increment(^IRIS.Temp.ContrastTaskCancelTest("uid"))
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 uid FROM SC_Data.Product ORDER BY uid DESC")
	Set product = $Select(rs.%Next(): rs.uid, 1: "")
	Set body = {"uid": (uid), "triggerType": "API", "impactedObjectType": "Product", "impactedObjectId": (product), "severity": 2, "description": "Contrast test issue"}
	Set sc = ##class(Contrast.Product.Issues).Create(body, ..NewCid(), .code, .text)
	Quit $Select($$$ISOK(sc) && (code = 201): uid, 1: "")
}

/// Sends a workflow task about <var>subject</var> to role <var>role</var> with the actions <var>actions</var>, through
/// the test process of <class>Contrast.Test.ProductCalls</class>, which waits for its answer when <var>reply</var> is
/// 1. Returns the task's id once it is in the worklist, or "" after 15 seconds. Only a task newer than every task
/// there before the send is taken, so a second task on the same subject is never answered with the first one's id.
ClassMethod Send(subject As %String, role As %String, actions As %String, reply As %Boolean) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) FROM EnsLib_Workflow.TaskResponse")
	Set before = $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
	Set spec = {"subject": (subject), "role": (role), "actions": (actions), "reply": (''reply), "notice": ""}
	Set request = ##class(Ens.StringRequest).%New(spec.%ToJSON())
	$$$ThrowOnError(##class(Ens.Director).CreateBusinessService($Parameter("Contrast.Test.ProductCalls", "SENDER"), .service))
	$$$ThrowOnError(service.SendRequestAsync($Parameter("Contrast.Test.ProductCalls", "PROCESS"), request))
	Kill service
	Set deadline = $ZHorolog + 15, task = ""
	While (task = "") && ($ZHorolog < deadline) {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 ID FROM EnsLib_Workflow.TaskResponse WHERE TaskStatus_IsComplete = 0 AND %Subject = ? AND %Actions = ? AND ID > ? ORDER BY ID DESC", subject, actions, before)
		Set task = $Select(rs.%Next(): rs.ID, 1: "")
		Hang:task="" 0.2
	}
	Quit task
}

/// Removes a test workspace and every row the tests wrote for it.
ClassMethod CleanTest(ws As %String)
{
	For table = "Handoff", "AuditEvent", "DecisionIssue", "Operation" { Do ##class(Contrast.Test.API).Delete(table, ws) }
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
	Kill ^Contrast.Seq(ws)
}

// ---- Reading what happened ----

/// 1 while the workflow task <var>task</var> exists and is not complete, read without the code under test.
ClassMethod TaskOpen(task As %String) As %Boolean
{
	If task = "" Quit 0
	Set response = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task, 0)
	Quit $IsObject(response) && 'response.%TaskStatus.IsComplete
}

/// The decision issue <var>id</var>'s columns that a result recorder would change, joined by bars.
ClassMethod RowColumns(ws As %String, id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state, productStatus, productResolutionType, closedAt, workflowTaskId FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, id)
	Quit:'rs.%Next() ""
	Quit rs.%GetData(1)_"|"_rs.%GetData(2)_"|"_rs.%GetData(3)_"|"_rs.%GetData(4)_"|"_rs.%GetData(5)
}

/// The state of the decision issue <var>id</var> in the test workspace <var>ws</var>, or "" when there is none.
ClassMethod IssueState(ws As %String, id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The id of the newest hand-off of <var>kind</var> on the decision issue <var>decisionIssueId</var> of <var>ws</var>.
ClassMethod HandoffOf(ws As %String, decisionIssueId As %String, kind As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 id FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = ? AND objectId = ? ORDER BY createdAt DESC, %ID DESC", ws, kind, decisionIssueId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

ClassMethod LastLogId() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) FROM Ens_Util.Log")
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

/// The details of the log lines of <var>event</var> written after <var>mark</var>, with the correlation id
/// <var>cid</var> when one is given, oldest first.
ClassMethod Lines(mark As %Integer, cid As %String, event As %String) As %List
{
	Set out = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? ORDER BY ID", mark)
	While rs.%Next() {
		Set line = ##class(Contrast.Test.API).Parse(rs.%GetData(1))
		Continue:'$IsObject(line)
		If ((cid = "") || (line.cid = cid)) && (line.event = event) Set out = out_$ListBuild(line.detail)
	}
	Quit out
}

/// The product calls with the correlation id <var>cid</var> after <var>mark</var>, each without its milliseconds,
/// joined by commas.
ClassMethod Calls(mark As %Integer, cid As %String) As %String
{
	Set lines = ..Lines(mark, cid, "product_call"), out = ""
	For i = 1:1:$ListLength(lines) {
		Set line = $List(lines, i)
		Set out = out_$Select(out = "": "", 1: ",")_$Piece(line, " ", 1, 3)
	}
	Quit out
}

/// The calls that ended or withdrew the task <var>task</var> after <var>mark</var> (<code>EndTask</code> or
/// <code>Cancel</code>, the task and the result), joined by commas.
ClassMethod Ended(mark As %Integer, task As %String) As %String
{
	Set lines = ..Lines(mark, "", "workflow_call"), out = ""
	For i = 1:1:$ListLength(lines) {
		Set line = $List(lines, i)
		Continue:'$ListFind($ListBuild("EndTask", "Cancel"), $Piece(line, " ", 1))
		Continue:$Piece(line, " ", 2)'=task
		Set out = out_$Select(out = "": "", 1: ",")_$Piece(line, " ", 1, 3)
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

ClassMethod ClosePath(uid As %String) As %String
{
	Quit ..BasePath()_"/scbi/v1/closeissue/"_uid
}

/// The product's issue <var>uid</var>, or "".
ClassMethod ProductIssue(uid As %String) As %DynamicObject
{
	Set sc = ##class(Contrast.Product.Issues).Read(uid, ..NewCid(), .code, .message, .issue)
	Quit $Select($$$ISOK(sc) && (code = 200): issue, 1: "")
}

ClassMethod NewCid() As %String
{
	Quit ..#CIDPREFIX_$ZConvert($Translate($System.Util.CreateGUID(), "-"), "L")
}

/// UTC now plus <var>seconds</var>, as the hand-off table stores it.
ClassMethod Utc(seconds As %Integer) As %String
{
	Set ts = $ZTimeStamp, total = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1) + seconds
	Quit $ZDateTime((total \ 86400)_","_(total # 86400), 3, 1, 0)
}

}
