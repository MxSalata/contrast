/// <p><b>In short.</b> Proves how a decision issue of the KPI route meets the product's issue: the analysis that links
/// it, the issues it refuses and the record of the product closing one. <code>scripts/checks/run.sh</code> runs each
/// test method on the fixture its row of the id table names. It never runs what it queues (the worker's production item
/// is held for the whole class), and only <method>TestLinkThroughProcess</method> calls the product.</p>
/// Instance tests of how a decision issue of the KPI route meets the product's issue: the start of the analysis that
/// links an issue our decision KPI raised (also late, after the analysis deadline, and once when a second start of the
/// same issue waited for the lock), the issues it refuses, the
/// record of the product closing an issue (the row cancelled, or raised again when its part still wants a decision), the record of what a cancel left in the product, and the three loop
/// fields of the shortage read model.
/// <p>Needs a fresh instance with test mode on (<code>CONTRAST_TEST_MODE=1</code>), on either issue route. Each method
/// writes its own workspaces of kind <code>base</code>, with parts the product does not hold, and removes them
/// afterwards; only <method>TestLinkThroughProcess</method> calls the product, on a record of its data that no issue
/// names. The worker's production item is held for the whole class, so nothing queued here is run.</p>
Class Contrast.Test.KpiLinking Extends %UnitTest.TestCase
{

/// The first test workspace; a method that needs a second one uses <parameter>WS2</parameter>.
Parameter WS = "test-kpi-link-1";

Parameter WS2 = "test-kpi-link-2";

/// Parts the product does not hold, for the rows of the test workspaces.
Parameter PART = "PARTKL1";

Parameter PART2 = "PARTKL2";

Parameter PART3 = "PARTKL3";

/// Our decision KPI, as the product names it on the issues it raises.
Parameter KPI = "ContrastDecisionRequired";

/// Seconds <method>TestLinkThroughProcess</method> waits for the product to start the analysis.
Parameter ANALYSISWAIT = 150;

/// 1 when <method>OnBeforeAllTests</method> disabled the worker's production item, so it is enabled again afterwards.
Property WorkerHeld As %Boolean [ InitialExpression = 0 ];

Method OnBeforeAllTests() As %Status
{
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" Quit $$$ERROR($$$GeneralError, "these tests need CONTRAST_TEST_MODE=1")
	Set ..WorkerHeld = ##class(Contrast.Test.Worker).HoldWorker()
	Quit $$$OK
}

Method OnAfterAllTests() As %Status
{
	Do ##class(Contrast.Test.Worker).ReleaseWorker(..WorkerHeld)
	Set ..WorkerHeld = 0
	Quit $$$OK
}

Method OnBeforeOneTest(testname As %String) As %Status
{
	Do ..Clean()
	Quit $$$OK
}

Method OnAfterOneTest(testname As %String) As %Status
{
	Do ..Clean()
	Quit $$$OK
}

/// An open issue of our KPI on a part whose decision issue of the KPI route is still raising is linked to it, the
/// KPI's name and trigger type compared without regard to case: the row keeps its id, records the uid and
/// <code>linkedAt</code>, moves to <code>analysing</code> with its operation <code>running</code>, the global holds
/// the uid, <code>decision_issue_raised</code> is audited once, and no cancel is queued. A second start for the same
/// uid answers the same and writes nothing more.
Method TestLinkKpiIssue()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required")
	Set id = ..Row(..#WS, ..#PART, "raising", "kpi", "", .operationId)
	Set uid = ..Uid()
	Set answer = ##class(Contrast.Shortage).BeginAnalysis(uid, "Product", ..#PART, "kpi", $ZConvert(..#KPI, "L"), "open", .ws, .gen, .di, .ep, .rev)
	Do $$$AssertEquals(answer, "go", "the start of the analysis of our KPI's issue answers go")
	Do $$$AssertEquals(ws_" "_gen_" "_di_" "_ep_" "_rev, ..#WS_" 1 "_id_" se-1-"_..#PART_"-1 1", "it gives the row's workspace, generation, id, episode and evidence revision")
	Do $$$AssertEquals(..Col(..#WS, id, "state"), "analysing", "the row is analysing")
	Do $$$AssertEquals(..Col(..#WS, id, "productIssueUid"), uid, "the row records the product's uid")
	Do $$$AssertTrue(..Col(..#WS, id, "linkedAt") '= "", "the row records when it was linked")
	Do $$$AssertEquals(..Col(..#WS, id, "route"), "kpi", "the row stays on the KPI route")
	Do $$$AssertEquals(..OperationState(..#WS, operationId), "running", "its analysis operation is running")
	Do $$$AssertEquals($Get(^Contrast.KpiIssued("Product", ..#PART)), uid, "the global holds the issue's uid")
	Do $$$AssertEquals(..Audited(..#WS, "decision_issue_raised", id), 1, "decision_issue_raised is audited once")
	Do $$$AssertEquals(..Cancels(..#WS, uid), 0, "no cancel is queued for a linked issue")
	Set again = ##class(Contrast.Shortage).BeginAnalysis(uid, "Product", ..#PART, "KPI", ..#KPI, "open", .ws, .gen, .di, .ep, .rev)
	Do $$$AssertEquals(again_" "_di, "go "_id, "a second start for the same uid answers go for the same row")
	Do $$$AssertEquals(..Audited(..#WS, "decision_issue_raised", id), 1, "the second start audits nothing more")
	Do $$$AssertEquals(..Cancels(..#WS, uid), 0, "and queues no cancel")
}

/// A second start of the same issue that looked for the uid before the first one linked it, and then waited for the
/// workspace's lock while the first one linked, finds the link once the lock is granted: it answers as the first
/// did, for the same row, queues no cancel of the linked issue and audits nothing more. The test holds the lock
/// until the second start, run as a job, waits on it, and makes the first start itself under that lock.
Method TestLateDuplicate()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required")
	Set id = ..Row(..#WS, ..#PART, "raising", "kpi", "")
	Set uid = ..Uid(), held = 0
	Try {
		Set held = ##class(Contrast.Workspace).Lock(..#WS)
		Do $$$AssertTrue(held, "the test holds the workspace's lock")
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.KpiLinking).LateStart(uid, ..#PART, $Job)::10
		Set child = $Select($Test: $ZChild, 1: "")
		Do $$$AssertTrue(..LockWaiting(child, 10, .state), "the second start looked for the uid and waits on the lock ("_state_")")
		Set answer = ##class(Contrast.Shortage).BeginAnalysis(uid, "Product", ..#PART, "KPI", ..#KPI, "open", .ws, .gen, .di, .ep, .rev)
		Set first = answer_" "_ws_" "_gen_" "_di_" "_ep_" "_rev
		Do $$$AssertEquals(answer_" "_di, "go "_id, "the first start links the row")
		Do ##class(Contrast.Workspace).Unlock(..#WS)
		Set held = 0
		Do $$$AssertEquals($System.Event.Wait("", 30), 1, "the second start ended")
		Do $$$AssertEquals($Get(^IRIS.Temp.ContrastKpiLinking("late")), first, "it answers as the first did, for the same row")
		Do $$$AssertEquals(..Cancels(..#WS, uid), 0, "no cancel of the linked issue is queued")
		Do $$$AssertEquals(..Col(..#WS, id, "state")_" "_..Col(..#WS, id, "productIssueUid"), "analysing "_uid, "the row stays analysing with the issue's uid")
		Do $$$AssertEquals(..Audited(..#WS, "decision_issue_raised", id), 1, "decision_issue_raised is audited once")
	} Catch ex {
		Do $$$AssertFailure("TestLateDuplicate raised "_ex.DisplayString())
	}
	If held Do ##class(Contrast.Workspace).Unlock(..#WS)
}

/// A second delivery of an issue whose decision task is open answers <code>done</code> and writes nothing: found by
/// its uid while the row awaits a decision or is deciding, and found under the lock by a start that missed the uid
/// before the first start linked it and the decision task was made. The row keeps its state, nothing is audited, no
/// cancel is queued, and the five outputs stay empty, so the process neither writes the analysis again nor records
/// no action on the record that holds the open task.
Method TestSecondDeliveryDone()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required")
	Set id = ..Row(..#WS, ..#PART, "raising", "kpi", "")
	Set uid = ..Uid(), held = 0
	Try {
		Set answer = ##class(Contrast.Shortage).BeginAnalysis(uid, "Product", ..#PART, "KPI", ..#KPI, "open", .ws, .gen, .di, .ep, .rev)
		Do $$$AssertEquals(answer_" "_di, "go "_id, "the first delivery links the row")
		Set again = ##class(Contrast.Shortage).BeginAnalysis(uid, "Product", ..#PART, "KPI", ..#KPI, "open", .ws, .gen, .di, .ep, .rev)
		Do $$$AssertEquals(again_" "_di, "go "_id, "a second delivery while the analysis runs still answers go")
		For state = "awaiting_decision", "deciding" {
			Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = ? WHERE workspaceId = ? AND id = ?", state, ..#WS, id)
			Set audits = ..Audited(..#WS, "decision_issue_raised", id)
			Set again = ##class(Contrast.Shortage).BeginAnalysis(uid, "Product", ..#PART, "KPI", ..#KPI, "open", .ws, .gen, .di, .ep, .rev)
			Do $$$AssertEquals(again, "done", "a second delivery while the row is "_state_" answers done")
			Do $$$AssertEquals(ws_gen_di_ep_rev, "", "and gives no row to the process")
			Do $$$AssertEquals(..Col(..#WS, id, "state"), state, "the row stays "_state)
			Do $$$AssertEquals(..Audited(..#WS, "decision_issue_raised", id), audits, "nothing more is audited")
		}
		// The start that looked for the uid before the link, then waited on the lock while the task was made.
		Do ..Base(..#WS2), ..Episode(..#WS2, ..#PART2, "decision_required")
		Set id2 = ..Row(..#WS2, ..#PART2, "raising", "kpi", ""), uid2 = ..Uid()
		Set held = ##class(Contrast.Workspace).Lock(..#WS2)
		Do $$$AssertTrue(held, "the test holds the second workspace's lock")
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.KpiLinking).LateStart(uid2, ..#PART2, $Job)::10
		Set child = $Select($Test: $ZChild, 1: "")
		Do $$$AssertTrue(..LockWaiting(child, 10, .state), "the late start looked for the uid and waits on the lock ("_state_")")
		Set answer = ##class(Contrast.Shortage).BeginAnalysis(uid2, "Product", ..#PART2, "KPI", ..#KPI, "open", .ws, .gen, .di, .ep, .rev)
		Do $$$AssertEquals(answer_" "_di, "go "_id2, "the first start links the row")
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = 'awaiting_decision' WHERE workspaceId = ? AND id = ?", ..#WS2, id2)
		Do ##class(Contrast.Workspace).Unlock(..#WS2)
		Set held = 0
		Do $$$AssertEquals($System.Event.Wait("", 30), 1, "the late start ended")
		Do $$$AssertEquals($Piece($Get(^IRIS.Temp.ContrastKpiLinking("late")), " "), "done", "it answers done for the row whose task is open")
		Do $$$AssertEquals(..Cancels(..#WS2, uid2), 0, "no cancel of the linked issue is queued")
		Do $$$AssertEquals(..Col(..#WS2, id2, "state"), "awaiting_decision", "the row stays awaiting its decision")
	} Catch ex {
		Do $$$AssertFailure("TestSecondDeliveryDone raised "_ex.DisplayString())
	}
	If held Do ##class(Contrast.Workspace).Unlock(..#WS2)
}

/// A callback of an attempt that a retry replaced while the callback waited for the lock moves nothing. The callback
/// finds the row by its issue's uid, then waits on the lock; under the lock the row takes a new attempt's uid and
/// operation, as the retry's <code>replace</code> does. Then the failure reported by the old attempt's process and
/// the task it made each answer <code>stop</code>: the row stays <code>analysing</code> on the new attempt, its
/// operation runs, and each is audited once as late work.
Method TestReplacedAttemptCallback()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required")
	Set old = ..Uid(), id = ..Row(..#WS, ..#PART, "analysing", "api", old), held = 0
	Try {
		For callback = "AnalysisFailed", "TaskCreated" {
			Set new = ..Uid()
			Set held = ##class(Contrast.Workspace).Lock(..#WS)
			Do $$$AssertTrue(held, "the test holds the workspace's lock")
			Do $System.Event.Clear($Job)
			Job ##class(Contrast.Test.KpiLinking).LateCallback(callback, old, $Job)::10
			Set child = $Select($Test: $ZChild, 1: "")
			Do $$$AssertTrue(..LockWaiting(child, 10, .state), "the "_callback_" callback found the row by its uid and waits on the lock ("_state_")")
			// The retry's replace, under the lock: a new uid and a fresh operation for the new attempt.
			Set operationId = ""
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(..#WS, 1, .operationId, "analysis", "decision_issue", id, "running", ..Cid()))
			Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET productIssueUid = ?, analysisOperationId = ?, state = 'analysing' WHERE workspaceId = ? AND id = ?", new, operationId, ..#WS, id)
			Set late = ..Audited(..#WS, "late_work_refused", id)
			Do ##class(Contrast.Workspace).Unlock(..#WS)
			Set held = 0
			Do $$$AssertEquals($System.Event.Wait("", 30), 1, "the "_callback_" callback ended")
			Do $$$AssertEquals($Get(^IRIS.Temp.ContrastKpiLinking("callback")), "stop", "the "_callback_" callback of the replaced attempt answers stop")
			Do $$$AssertEquals(..Col(..#WS, id, "state")_" "_..Col(..#WS, id, "productIssueUid"), "analysing "_new, "the row stays analysing on the new attempt's issue")
			Do $$$AssertEquals(..OperationState(..#WS, operationId), "running", "and the new attempt's operation still runs")
			Do $$$AssertEquals(..Audited(..#WS, "late_work_refused", id), late + 1, "the callback is audited once as late work")
			Set old = new
		}
	} Catch ex {
		Do $$$AssertFailure("TestReplacedAttemptCallback raised "_ex.DisplayString())
	}
	If held Do ##class(Contrast.Workspace).Unlock(..#WS)
}

/// A raise the worker had claimed before a retry reopened its row, and that then fails for good, fails only its own
/// hand-off: the worker's call for a failed hand-off leaves the row of the fresh attempt as it is, with its operation
/// running and nothing audited. The fresh attempt's own raise, failing, still fails the row.
Method TestRaiseLeftBehind()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required")
	Set id = ..Row(..#WS, ..#PART, "raising", "api", ..Uid(), .operationId)
	Try {
		Set stale = ..Queue(..#WS, "decision_issue_raise", "decision_issue", id)
		// The attempt left behind wrote its raise a minute before the fresh attempt's operation was made.
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET createdAt = ?, state = 'failed', lastError = 'left behind' WHERE workspaceId = ? AND id = ?", ..Utc(-60), ..#WS, stale)
		Set handoff = ..Handoff(..#WS, stale)
		Do handoff.%Reload()
		Do $$$AssertStatusOK(##class(Contrast.Shortage).HandoffFailed(handoff), "the worker's call for the failed raise answers")
		Do $$$AssertEquals(..Col(..#WS, id, "state"), "raising", "a raise left behind does not fail the fresh attempt")
		Do $$$AssertEquals(..OperationState(..#WS, operationId), "pending", "whose operation is untouched")
		Do $$$AssertEquals(..Audited(..#WS, "handoff_failed", id), 0, "and nothing is audited")
		Set current = ..Queue(..#WS, "decision_issue_raise", "decision_issue", id)
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'failed', lastError = 'refused' WHERE workspaceId = ? AND id = ?", ..#WS, current)
		Set handoff = ..Handoff(..#WS, current)
		Do handoff.%Reload()
		Do $$$AssertStatusOK(##class(Contrast.Shortage).HandoffFailed(handoff), "the worker's call for the fresh attempt's failed raise answers")
		Do $$$AssertEquals(..Col(..#WS, id, "state"), "failed", "the fresh attempt's own raise failing fails the row")
		Do $$$AssertEquals(..Audited(..#WS, "handoff_failed", id), 1, "with handoff_failed audited once")
	} Catch ex {
		Do $$$AssertFailure("TestRaiseLeftBehind raised "_ex.DisplayString())
	}
}

/// A failure the process reports while the page's choice is being sent writes nothing and answers <code>stop</code>:
/// the hand-off that sends the choice reads the product's issue and settles it. The same report for a row awaiting its
/// decision with no choice, a task answered in the worklist, fails the row with the cause worklist.
Method TestPageChoiceNotFailed()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "action_outstanding")
	Set uid = ..Uid(), id = ..Row(..#WS, ..#PART, "awaiting_decision", "api", uid)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = 'deciding', selectedOption = 'ask_dock', choiceSource = 'panel' WHERE workspaceId = ? AND id = ?", ..#WS, id)
	Set answer = ##class(Contrast.Shortage).AnalysisFailed(uid, "ERROR #5001: Issue with uid ["_uid_"] is not in Workflow action triggered status.")
	Do $$$AssertEquals(answer, "stop", "a failure reported for a page choice being sent answers stop")
	Do $$$AssertEquals(..Col(..#WS, id, "state"), "deciding", "the row is still deciding")
	Do $$$AssertEquals(..Audited(..#WS, "handoff_failed", id)_" "_..Audited(..#WS, "late_work_refused", id), "0 0", "and nothing is audited")
	Do ..Base(..#WS2), ..Episode(..#WS2, ..#PART2, "decision_required")
	Set uid2 = ..Uid(), id2 = ..Row(..#WS2, ..#PART2, "awaiting_decision", "api", uid2)
	Set answer = ##class(Contrast.Shortage).AnalysisFailed(uid2, "The decision task was answered in the product's worklist with Approve, which is not a choice.")
	Do $$$AssertEquals(answer_" "_..Col(..#WS2, id2, "state"), "go failed", "a task answered in the worklist fails its row")
	Do $$$AssertTrue(..AuditDetail(..#WS2, "handoff_failed", id2) [ """cause"":""worklist""", "with the cause worklist")
}

/// The worker's pass that fails late analyses reads only rows of their workspace's current generation: a late row of
/// a generation a reset ended is neither failed nor waited for. With another process holding that workspace's lock,
/// the pass ends before one lock wait could have passed, and the row is unchanged.
Method TestLateScanSkipsEndedGeneration()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required")
	Set id = ..Row(..#WS, ..#PART, "raising", "kpi", "", .operationId)
	// Raised, and its operation made, ten minutes ago: long past its analysis's seconds.
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET raisedAt = ? WHERE workspaceId = ? AND id = ?", ..Utc(-600), ..#WS, id)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Operation SET createdAt = ? WHERE workspaceId = ? AND id = ?", ..Utc(-600), ..#WS, operationId)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET generation = 2 WHERE id = ?", ..#WS)
	Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
	Do $System.Event.Clear($Job)
	Job ##class(Contrast.Test.API).HoldLock(..#WS, wait * 3, $Job)
	Quit:'$$$AssertEquals($System.Event.Wait("", 20), 1, "another process holds the workspace's lock")
	Set start = $ZHorolog
	Set sc = ##class(Contrast.Shortage).FailLateAnalyses()
	Set took = $ZHorolog - start
	Do $$$AssertStatusOK(sc, "the pass ends without an error")
	Do $$$AssertTrue(took < wait, "it waited for no lock of a row of an ended generation ("_$Justify(took, 0, 1)_" s, the lock wait is "_wait_" s)")
	Do $$$AssertEquals(..Col(..#WS, id, "state"), "raising", "and left the row as it was")
	Do $$$AssertEquals($System.Event.Wait("", (wait * 3) + 10), 1, "the other process let the lock go")
}

/// The answer of a task that is not the row's own is refused: with the task's id given, a row that knows another task
/// answers <code>stop</code>, keeps its state and is audited once as late work. A row that does not know its task yet
/// takes the id of the task that was answered with the answer it records.
Method TestAnsweredTaskId()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required")
	Set uid = ..Uid(), id = ..Row(..#WS, ..#PART, "awaiting_decision", "api", uid)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET workflowTaskId = '5' WHERE workspaceId = ? AND id = ?", ..#WS, id)
	Set answer = ##class(Contrast.Shortage).DecisionCompleted(uid, "A", "999")
	Do $$$AssertEquals(answer, "stop", "the answer of a task that is not the row's own is refused")
	Do $$$AssertEquals(..Col(..#WS, id, "state")_" "_..Col(..#WS, id, "workflowTaskId"), "awaiting_decision 5", "the row keeps its state and its task")
	Do $$$AssertEquals(..Audited(..#WS, "late_work_refused", id), 1, "and is audited once as late work")
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET workflowTaskId = NULL WHERE workspaceId = ? AND id = ?", ..#WS, id)
	Set answer = ##class(Contrast.Shortage).DecisionCompleted(uid, "A", "999")
	Do $$$AssertEquals(answer, "go", "a row that did not know its task records the answer")
	Do $$$AssertEquals(..Col(..#WS, id, "state")_" "_..Col(..#WS, id, "workflowTaskId"), "deciding 999", "and takes the id of the task that was answered")
}

/// Runs the callback <var>callback</var> of the analysis process for issue <var>uid</var>, as a job, keeps its
/// answer and signals <var>parent</var>.
ClassMethod LateCallback(callback As %String, uid As %String, parent As %Integer)
{
	Set answer = $Case(callback, "AnalysisFailed": ##class(Contrast.Shortage).AnalysisFailed(uid, "the old attempt's fault"), : ##class(Contrast.Shortage).TaskCreated(uid))
	Set ^IRIS.Temp.ContrastKpiLinking("callback") = answer
	Do $System.Event.Signal(parent)
}

/// An issue of no row of ours that is not our KPI's on a part answers <code>stop</code> and writes nothing: another
/// trigger type, another KPI, another object type, and the five fields all empty, as when the process could not
/// read the issue. Each logs one warning line.
Method TestNotOursStop()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required")
	Set id = ..Row(..#WS, ..#PART, "raising", "kpi", "")
	Set mark = ..LastLogId(), uid = ..Uid()
	Set cases = $ListBuild($ListBuild("Product", ..#PART, "API", ..#KPI, "open", "another trigger type"),
		$ListBuild("Product", ..#PART, "KPI", "ContrastDampSpell", "open", "another KPI"),
		$ListBuild("Location", ..#PART, "KPI", ..#KPI, "open", "another object type"),
		$ListBuild("", "", "", "", "", "no field read"))
	For i = 1:1:$ListLength(cases) {
		Set c = $List(cases, i)
		Set answer = ##class(Contrast.Shortage).BeginAnalysis(uid, $List(c, 1), $List(c, 2), $List(c, 3), $List(c, 4), $List(c, 5), .ws, .gen, .di, .ep, .rev)
		Do $$$AssertEquals(answer, "stop", $List(c, 6)_": the start answers stop")
		Do $$$AssertEquals(ws_di, "", $List(c, 6)_": and gives no row")
	}
	Do $$$AssertEquals(..Col(..#WS, id, "state")_" "_..Col(..#WS, id, "productIssueUid"), "raising ", "the raising row is left as it was")
	Do $$$AssertEquals($Data(^Contrast.KpiIssued("Product", ..#PART)), 0, "the global is not set")
	Do $$$AssertEquals(..Cancels(..#WS, uid), 0, "no cancel is queued")
	Do $$$AssertEquals(..Audited(..#WS, "decision_issue_raised", id), 0, "nothing is audited")
	Do $$$AssertEquals(..LogLines(mark, "unknown_issue"), $ListLength(cases), "one warning line for each")
}

/// An issue of our KPI that no row of ours can take answers <code>stop</code>, sets the global all the same, and
/// queues one cancel of the product's issue with the note <code>Contrast: not needed</code>: an issue that reads
/// closed, a part whose decision issue is of the issue API's route, and one whose row already has another uid. A
/// second start for the same uid queues no second cancel.
Method TestNotLinkableStop()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required"), ..Episode(..#WS, ..#PART2, "decision_required")
	Set id = ..Row(..#WS, ..#PART, "raising", "kpi", "")
	Set closedUid = ..Uid()
	Set answer = ##class(Contrast.Shortage).BeginAnalysis(closedUid, "Product", ..#PART, "KPI", ..#KPI, "closed", .ws, .gen, .di, .ep, .rev)
	Do $$$AssertEquals(answer, "stop", "an issue that reads closed is not linked")
	Do $$$AssertEquals(..Col(..#WS, id, "state")_" "_..Col(..#WS, id, "productIssueUid"), "raising ", "the raising row is left as it was")
	Do $$$AssertEquals($Get(^Contrast.KpiIssued("Product", ..#PART)), closedUid, "the global holds the uid all the same")
	Do $$$AssertEquals(..Cancels(..#WS, closedUid), 1, "one cancel of the product's issue is queued")
	Do $$$AssertEquals(..CancelNote(..#WS, closedUid), "Contrast: not needed", "with the note Contrast: not needed")
	Set answer = ##class(Contrast.Shortage).BeginAnalysis(closedUid, "Product", ..#PART, "KPI", ..#KPI, "closed", .ws, .gen, .di, .ep, .rev)
	Do $$$AssertEquals(answer_" "_..Cancels(..#WS, closedUid), "stop 1", "a second start answers stop and queues no second cancel")

	Set apiRow = ..Row(..#WS, ..#PART2, "raising", "api", "CONTRAST-D-KL2")
	Set apiUid = ..Uid()
	Set answer = ##class(Contrast.Shortage).BeginAnalysis(apiUid, "Product", ..#PART2, "KPI", ..#KPI, "open", .ws, .gen, .di, .ep, .rev)
	Do $$$AssertEquals(answer, "stop", "a part whose decision issue is of the issue API's route is not linked")
	Do $$$AssertEquals(..Col(..#WS, apiRow, "productIssueUid"), "CONTRAST-D-KL2", "that row keeps its own uid")
	Do $$$AssertEquals(..Cancels(..#WS, apiUid), 1, "and the KPI's issue is cancelled")

	Do ..Clean(), ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required")
	Set linked = ..Row(..#WS, ..#PART, "analysing", "kpi", "KPI-ISSUE-FIRST")
	Set second = ..Uid()
	Set answer = ##class(Contrast.Shortage).BeginAnalysis(second, "Product", ..#PART, "KPI", ..#KPI, "open", .ws, .gen, .di, .ep, .rev)
	Do $$$AssertEquals(answer, "stop", "a second KPI issue for a row already linked is not linked")
	Do $$$AssertEquals(..Col(..#WS, linked, "productIssueUid"), "KPI-ISSUE-FIRST", "the row keeps its first uid")
	Do $$$AssertEquals(..Cancels(..#WS, second), 1, "and the second issue is cancelled")

	// With no active base workspace (as during a reset) the issue still blocks the KPI. The workspaces are expired
	// inside a transaction that is rolled back, so the installation's own base workspace is never left expired.
	Set orphan = ..Uid(), answer = "", held = ""
	TStart
	Try {
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET state = 'expired' WHERE kind = 'base' AND state = 'active'")
		Set answer = ##class(Contrast.Shortage).BeginAnalysis(orphan, "Product", ..#PART3, "KPI", ..#KPI, "open", .ws, .gen, .di, .ep, .rev)
		Set held = $Get(^Contrast.KpiIssued("Product", ..#PART3))
	} Catch ex {
		Set answer = "error "_ex.DisplayString()
	}
	TRollback 1
	Do $$$AssertEquals(answer, "stop", "with no active base workspace the issue is not linked")
	Do $$$AssertEquals(held, orphan, "and the global holds its uid all the same")
	Do $$$AssertEquals(..Cancels(..#WS, orphan), 0, "with no cancel, since there is no generation to queue it under")
}

/// A row of the KPI route failed by the analysis deadline before any choice is still linked when the issue's
/// analysis starts later: it moves to <code>analysing</code> under a new running operation. A row failed
/// for another reason is not linked, and the issue is cancelled.
Method TestLateLink()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required")
	Set id = ..Row(..#WS, ..#PART, "failed", "kpi", "", .operationId)
	Do ..FailedBy(..#WS, id, "deadline")
	Set uid = ..Uid()
	Set answer = ##class(Contrast.Shortage).BeginAnalysis(uid, "Product", ..#PART, "KPI", ..#KPI, "open", .ws, .gen, .di, .ep, .rev)
	Do $$$AssertEquals(answer_" "_di, "go "_id, "a row failed by the deadline is linked late")
	Do $$$AssertEquals(..Col(..#WS, id, "state")_" "_..Col(..#WS, id, "productIssueUid"), "analysing "_uid, "it is analysing with the issue's uid")
	Set newOperation = ..Col(..#WS, id, "analysisOperationId")
	Do $$$AssertTrue(newOperation '= operationId, "the late analysis has an operation of its own")
	Do $$$AssertEquals(..OperationState(..#WS, newOperation), "running", "which is running")

	Do ..Clean(), ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required")
	Set id = ..Row(..#WS, ..#PART, "failed", "kpi", "")
	Do ..FailedBy(..#WS, id, "")
	Set uid = ..Uid()
	Set answer = ##class(Contrast.Shortage).BeginAnalysis(uid, "Product", ..#PART, "KPI", ..#KPI, "open", .ws, .gen, .di, .ep, .rev)
	Do $$$AssertEquals(answer, "stop", "a row failed for another reason is not linked")
	Do $$$AssertEquals(..Col(..#WS, id, "state")_" "_..Col(..#WS, id, "productIssueUid"), "failed ", "it stays failed with no uid")
	Do $$$AssertEquals(..Cancels(..#WS, uid), 1, "and the issue is cancelled")
}

/// An issue of one of our rows of the issue API's route starts as it always did, whatever the five fields say: the
/// row is found by its uid and moves to <code>analysing</code>, and the KPI's global is left alone.
Method TestApiRouteUnchanged()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required")
	Set uid = "CONTRAST-D-KLAPI"_$Random(100000)
	Set id = ..Row(..#WS, ..#PART, "raising", "api", uid)
	Set answer = ##class(Contrast.Shortage).BeginAnalysis(uid, "Product", ..#PART2, "KPI", ..#KPI, "closed", .ws, .gen, .di, .ep, .rev)
	Do $$$AssertEquals(answer_" "_di, "go "_id, "our row is found by its uid")
	Do $$$AssertEquals(..Col(..#WS, id, "state")_" "_..Col(..#WS, id, "route"), "analysing api", "it moves to analysing on its own route")
	Do $$$AssertEquals($Data(^Contrast.KpiIssued("Product", ..#PART))+$Data(^Contrast.KpiIssued("Product", ..#PART2)), 0, "the KPI's global is not set")
	Do $$$AssertEquals(..Cancels(..#WS, uid), 0, "no cancel is queued")
	Set answer = ##class(Contrast.Shortage).BeginAnalysis(uid, "", "", "", "", "", .ws, .gen, .di, .ep, .rev)
	Do $$$AssertEquals(answer_" "_di, "go "_id, "with no field read it answers the same")
}

/// The product closed the issue of a row whose part no longer wants a decision (transition <code>I10</code>, cancelled): the row is
/// <code>cancelled</code> with the product's status, resolution and close time, its open operation fails, and one
/// cancel of its task is queued; a row awaiting a decision with a cancel already queued gets none. A second record finds the row final; another uid
/// is <code>already</code>; an ended generation, or a row that is gone, is <code>ended</code>. No flag sync is written.
Method TestProductClosedI10()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "action_outstanding"), ..Episode(..#WS, ..#PART2, "action_outstanding")
	Set uid = ..Uid()
	Set id = ..Row(..#WS, ..#PART, "analysing", "kpi", uid, .operationId)
	Set sc = ##class(Contrast.Shortage).RecordProductClosed(..#WS, id, uid, "noLongerValid", ..Cid(), .outcome, .transition)
	Do $$$AssertStatusOK(sc, "the close is recorded")
	Do $$$AssertEquals(outcome_" "_transition, "recorded I10", "as I10, for a row still analysing")
	Do $$$AssertEquals(..Col(..#WS, id, "state"), "cancelled", "the row is cancelled")
	Do $$$AssertEquals(..Col(..#WS, id, "productStatus")_" "_..Col(..#WS, id, "productResolutionType"), "closed noLongerValid", "with the product's status and resolution")
	Do $$$AssertTrue(..Col(..#WS, id, "closedAt") '= "", "and its close time")
	Do $$$AssertEquals(..OperationState(..#WS, operationId), "failed", "its open operation fails")
	Do $$$AssertEquals(..RowCancels(..#WS, id), 1, "one cancel of its task is queued")
	Do $$$AssertEquals(..CancelNote(..#WS, id), "Contrast: closed by the product", "with the note Contrast: closed by the product")
	Do $$$AssertEquals(..Kind(..#WS, "decision_flag_sync"), 0, "no flag sync is written")
	Set sc = ##class(Contrast.Shortage).RecordProductClosed(..#WS, id, uid, "noLongerValid", ..Cid(), .outcome, .transition)
	Do $$$AssertEquals(outcome_" "_transition_" "_..RowCancels(..#WS, id), "final  1", "a second record finds the row final and writes nothing")

	Set uid2 = ..Uid()
	Set id2 = ..Row(..#WS, ..#PART2, "awaiting_decision", "kpi", uid2)
	Do ..Queue(..#WS, "decision_task_cancel", "decision_issue", id2)
	Set sc = ##class(Contrast.Shortage).RecordProductClosed(..#WS, id2, "ANOTHER-UID", "noLongerValid", ..Cid(), .outcome, .transition)
	Do $$$AssertEquals(outcome_" "_transition_" "_..Col(..#WS, id2, "state"), "already  awaiting_decision", "the close of another uid is already recorded")
	Set sc = ##class(Contrast.Shortage).RecordProductClosed(..#WS, id2, uid2, "", ..Cid(), .outcome, .transition)
	Do $$$AssertEquals(outcome_" "_transition, "recorded I10", "a row awaiting a decision with a cancel queued is cancelled")
	Do $$$AssertEquals(..Col(..#WS, id2, "state"), "cancelled", "and reads cancelled")
	Do $$$AssertEquals(..RowCancels(..#WS, id2), 1, "and gets no second cancel")

	Do ..Base(..#WS2), ..Episode(..#WS2, ..#PART, "action_outstanding")
	Set uid3 = ..Uid()
	Set id3 = ..Row(..#WS2, ..#PART, "awaiting_decision", "kpi", uid3)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET generation = 2 WHERE id = ?", ..#WS2)
	Set sc = ##class(Contrast.Shortage).RecordProductClosed(..#WS2, id3, uid3, "noLongerValid", ..Cid(), .outcome, .transition)
	Do $$$AssertEquals(outcome_" "_transition_" "_..Col(..#WS2, id3, "state"), "ended  awaiting_decision", "a row of an ended generation is left alone")

	Set sc = ##class(Contrast.Shortage).RecordProductClosed(..#WS, "di-1-NOROW-1-r1", ..Uid(), "noLongerValid", ..Cid(), .outcome, .transition)
	Do $$$AssertStatusOK(sc, "the close of a row that is gone is no error")
	Do $$$AssertEquals(outcome_" "_transition, "ended ", "and is ended, with nothing written")
}

/// The product closed the issue of a row whose part still wants a decision (transition <code>I10a</code>, raised again): the row is raised again through
/// the issue API, keeping its id: <code>raising</code>, route <code>api</code>, its own <code>CONTRAST-D-</code> uid,
/// <code>noLongerValid</code> kept, its operation <code>pending</code>; a cancel of the old issue's task and the raise
/// hand-off are queued, <code>decision_issue_raised</code> names the old uid, and no flag sync is written. A second
/// record of the old uid is <code>already</code>. A raising row with no uid whose part has only that closed issue
/// (the flag sync's search) is raised again the same way, with no cancel; so is a row awaiting its decision.
Method TestProductClosedI10a()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required"), ..Episode(..#WS, ..#PART2, "decision_required")
	Set uid = ..Uid()
	Set id = ..Row(..#WS, ..#PART, "analysing", "kpi", uid, .operationId)
	Set sc = ##class(Contrast.Shortage).RecordProductClosed(..#WS, id, uid, "noLongerValid", ..Cid(), .outcome, .transition)
	Do $$$AssertStatusOK(sc, "the close is recorded")
	Do $$$AssertEquals(outcome_" "_transition, "recorded I10a", "as I10a")
	Do $$$AssertEquals(..Col(..#WS, id, "state")_" "_..Col(..#WS, id, "route"), "raising api", "the row is raising on the issue API's route")
	Do $$$AssertEquals(..Col(..#WS, id, "productIssueUid"), ##class(Contrast.Shortage).IssueUid(..#WS, id), "with its own uid")
	Do $$$AssertEquals(..Col(..#WS, id, "productResolutionType"), "noLongerValid", "noLongerValid is kept")
	Do $$$AssertEquals(..OperationState(..#WS, operationId), "pending", "its operation is pending again")
	Do $$$AssertEquals(..Cancels(..#WS, uid), 1, "a cancel of the old issue's task is queued")
	Do $$$AssertEquals(..CancelNote(..#WS, uid), "Contrast: closed by the product, raised again", "with its note")
	Do $$$AssertEquals(..Raises(..#WS, id), 1, "the raise hand-off is queued")
	Do $$$AssertEquals(..Kind(..#WS, "decision_flag_sync"), 0, "no flag sync is written")
	Do $$$AssertEquals(..Audited(..#WS, "decision_issue_raised", id), 1, "decision_issue_raised is audited")
	Do $$$AssertTrue(..AuditDetail(..#WS, "decision_issue_raised", id) [ ("""oldIssueUid"":"""_uid_""""), "with the old uid")
	Set sc = ##class(Contrast.Shortage).RecordProductClosed(..#WS, id, uid, "noLongerValid", ..Cid(), .outcome, .transition)
	Do $$$AssertEquals(outcome_" "_transition_" "_..Raises(..#WS, id), "already  1", "a second record of the old uid is already recorded")

	Set id2 = ..Row(..#WS, ..#PART2, "raising", "kpi", "")
	Set closed = ..Uid()
	Set sc = ##class(Contrast.Shortage).RecordProductClosed(..#WS, id2, closed, "noLongerValid", ..Cid(), .outcome, .transition)
	Do $$$AssertEquals(outcome_" "_transition, "recorded I10a", "a raising row with only a closed issue is raised again")
	Do $$$AssertEquals(..Col(..#WS, id2, "route")_" "_..Raises(..#WS, id2), "api 1", "through the issue API")
	Do $$$AssertEquals(..Cancels(..#WS, closed), 0, "with no cancel, since it never had the uid")

	Do ..Episode(..#WS, ..#PART3, "decision_required")
	Set uid3 = ..Uid()
	Set id3 = ..Row(..#WS, ..#PART3, "awaiting_decision", "kpi", uid3)
	Set sc = ##class(Contrast.Shortage).RecordProductClosed(..#WS, id3, uid3, "noLongerValid", ..Cid(), .outcome, .transition)
	Do $$$AssertEquals(outcome_" "_transition, "recorded I10a", "a row awaiting its decision whose part still wants one is raised again")
	Do $$$AssertEquals(..Col(..#WS, id3, "state")_" "_..Col(..#WS, id3, "route"), "raising api", "through the issue API")
	Do $$$AssertEquals(..Col(..#WS, id3, "productIssueUid"), ##class(Contrast.Shortage).IssueUid(..#WS, id3), "with its own uid")
	Do $$$AssertEquals(..Cancels(..#WS, uid3), 1, "a cancel of the old issue's task is queued")
	Do $$$AssertEquals(..Raises(..#WS, id3), 1, "and the raise hand-off")
}

/// What a cancel left in the product is written on the row its hand-off names, which stays in its final state, once:
/// a second record of the same values is <code>already</code>. A cancel of a product issue that is no row's writes
/// nothing; one that is a row's writes on that row.
Method TestCancelResult()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required"), ..Episode(..#WS, ..#PART2, "decision_required")
	Set uid = ..Uid()
	Set id = ..Row(..#WS, ..#PART, "superseded", "kpi", uid)
	Set handoff = ..Handoff(..#WS, ..Queue(..#WS, "decision_task_cancel", "decision_issue", id))
	Set sc = ##class(Contrast.Shortage).RecordCancelResult(handoff, "closed", "manual", "2026-12-11T09:12:00Z", .outcome)
	Do $$$AssertStatusOK(sc, "the result is recorded")
	Do $$$AssertEquals(outcome, "recorded", "the first time")
	Do $$$AssertEquals(..Col(..#WS, id, "productStatus")_" "_..Col(..#WS, id, "productResolutionType")_" "_..Col(..#WS, id, "closedAt"), "closed manual 2026-12-11 09:12:00", "the product's status, resolution and close time")
	Do $$$AssertEquals(..Col(..#WS, id, "state"), "superseded", "the row stays final")
	Set sc = ##class(Contrast.Shortage).RecordCancelResult(handoff, "closed", "manual", "2026-12-11T09:12:00Z", .outcome)
	Do $$$AssertEquals(outcome, "already", "the same values again are already recorded")

	Set handoff = ..Handoff(..#WS, ..Queue(..#WS, "decision_task_cancel", "product_issue", "NO-ROW-OF-OURS"))
	Set sc = ##class(Contrast.Shortage).RecordCancelResult(handoff, "closed", "manual", "", .outcome)
	Do $$$AssertEquals(outcome, "already", "a product issue that is no row's writes nothing")

	Set uid2 = ..Uid()
	Set id2 = ..Row(..#WS, ..#PART2, "cancelled", "kpi", uid2)
	Set handoff = ..Handoff(..#WS, ..Queue(..#WS, "decision_task_cancel", "product_issue", uid2))
	Set sc = ##class(Contrast.Shortage).RecordCancelResult(handoff, "closed", "noLongerValid", "", .outcome)
	Do $$$AssertEquals(outcome_" "_..Col(..#WS, id2, "productResolutionType"), "recorded noLongerValid", "a product issue that is a row's is written on that row")
}

/// The three loop fields are on every shortage the read model gives, each present: all null on an episode that asks
/// for its first decision; <code>resolvedPlanId</code> alone on a resolved one; <code>lastTrigger</code> and
/// <code>previousAction</code>, the earlier choice with its time and sentence, on one that asks again after a
/// re-review, and null again once it holds a choice.
Method TestReadModelFields()
{
	Do ..Base(..#WS), ..Episode(..#WS, ..#PART, "decision_required"), ..Episode(..#WS, ..#PART2, "resolved")
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.ShortageEpisode SET resolvedPlanId = 'pl-1-7', resolvedAt = openedAt, openSlot = id WHERE workspaceId = ? AND partId = ?", ..#WS, ..#PART2)
	Set view = ..View(..#WS, ..#PART)
	For key = "lastTrigger", "resolvedPlanId", "previousAction" {
		Do $$$AssertEquals(view.%GetTypeOf(key), "null", key_" is present and null on a first decision")
	}
	Set view = ..View(..#WS, ..#PART2)
	Do $$$AssertEquals(view.resolvedPlanId, "pl-1-7", "a resolved episode names its plan")
	Do $$$AssertEquals(view.%GetTypeOf("lastTrigger")_" "_view.%GetTypeOf("previousAction"), "null null", "with no trigger and no earlier choice")

	// Two choices made, each followed by a re-review, then a receipt reopened the episode with a decision issue for
	// its third evidence revision: the choice in force is the later one.
	Set earlier = ..Row(..#WS, ..#PART, "decided", "kpi", ..Uid())
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET selectedOption = 'hold_review', choiceSource = 'panel', decidedAt = '2026-12-11 15:30:00' WHERE workspaceId = ? AND id = ?", ..#WS, earlier)
	Set decided = ..Row(..#WS, ..#PART, "decided", "api", "CONTRAST-D-KLMID", , 2)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET selectedOption = 'ask_dock', choiceSource = 'panel', decidedAt = '2026-12-11 14:12:00' WHERE workspaceId = ? AND id = ?", ..#WS, decided)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.ShortageEpisode SET lastTrigger = 'receipt', evidenceRevision = 3, lastOption = 'ask_dock', decidedAt = '2026-12-11 14:12:00' WHERE workspaceId = ? AND partId = ?", ..#WS, ..#PART)
	Set next = ..Row(..#WS, ..#PART, "raising", "api", "CONTRAST-D-KLNEXT", , 3)
	Set view = ..View(..#WS, ..#PART)
	Do $$$AssertEquals(view.lastTrigger, "receipt", "the episode says why it asks again")
	Do $$$AssertEquals(view.%GetTypeOf("previousAction"), "object", "and gives the earlier choice")
	Do $$$AssertEquals(view.previousAction.optionId_" "_view.previousAction.decidedAt, "ask_dock 2026-12-11T14:12:00Z", "the later choice's option and time, by evidence revision before time")
	Do $$$AssertEquals(view.previousAction.sentence, ##class(Contrast.Shortage).ActionSentence(..#WS, decided), "and the sentence the outstanding action carried")
	Do $$$AssertEquals(view.previousAction.sentence, "Decided 09:12: ask the dock.", "in the workspace's time zone")
	Do $$$AssertEquals(view.%GetTypeOf("resolvedPlanId"), "null", "an open episode names no plan")

	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.ShortageEpisode SET state = 'action_outstanding' WHERE workspaceId = ? AND partId = ?", ..#WS, ..#PART)
	Set view = ..View(..#WS, ..#PART)
	Do $$$AssertEquals(view.%GetTypeOf("lastTrigger")_" "_view.%GetTypeOf("previousAction"), "null null", "once a choice holds again, both are null")
}

/// On the normal installation, an issue made as our decision KPI raises it, on a record of the product's data, and
/// handed to our analysis process: the process gives the start its five fields, and the start links the issue to the
/// part's raising row of the KPI route. Its evidence cannot be built in a test workspace, so the row ends failed
/// after the link; the issue is removed afterwards. A posted KPI is taken off for the test and posted again.
Method TestLinkThroughProcess()
{
	Set part = ..ProductRecord()
	Quit:'$$$AssertTrue(part '= "", "the product holds a record that no issue names")
	Do ..Base(..#WS), ..Episode(..#WS, part, "decision_required")
	Set id = ..Row(..#WS, part, "raising", "kpi", "")
	// While the KPI is posted the product closes, at its next minute, a KPI issue on a record the KPI does not count,
	// before the analysis begins. The KPI is taken off for the test and posted again afterwards.
	If ##class(Contrast.Product.Kpi).IsPosted(..#KPI) {
		Set ^IRIS.Temp.ContrastKpiLinking("repost") = 1
		Do ##class(Contrast.Product.Kpi).DeleteDefinition(..#KPI, ..Cid(), .code, .message)
		Quit:'$$$AssertTrue('##class(Contrast.Product.Kpi).IsPosted(..#KPI), "the KPI is taken off for the test ("_code_" "_message_")")
	}
	Do ..AfterMinute()
	Set uid = ..Uid(), cid = ..Cid()
	Set ^IRIS.Temp.ContrastKpiLinking("uid") = uid, ^IRIS.Temp.ContrastKpiLinking("part") = part
	Set body = {"uid": (uid), "triggerType": "KPI", "triggerObjectId": (..#KPI), "impactedObjectType": "Product", "impactedObjectId": (part), "severity": 2, "description": "Contrast test issue", "processName": "Contrast.BP.ShortageAnalysis"}
	Set sc = ##class(Contrast.Product.Issues).Create(body, cid, .code, .message)
	Quit:'$$$AssertEquals(code, 201, "the product makes the issue ("_message_")")
	Set sc = ##class(Contrast.Product.Issues).RunAnalysis(uid, "Contrast.BP.ShortageAnalysis", cid, .code, .message)
	Quit:'$$$AssertTrue((code >= 200) && (code < 300), "the product queues its analysis ("_code_" "_message_")")
	Set linked = ""
	For i = 1:1:..#ANALYSISWAIT {
		Set linked = ..Col(..#WS, id, "productIssueUid")
		Quit:linked'=""
		Hang 1
	}
	Do $$$AssertEquals(linked, uid, "the analysis process's start links the issue to the part's row")
	Do $$$AssertTrue(..Col(..#WS, id, "linkedAt") '= "", "and records when")
	Do $$$AssertEquals(..Audited(..#WS, "decision_issue_raised", id), 1, "decision_issue_raised is audited")
	Do $$$AssertEquals($Get(^Contrast.KpiIssued("Product", part)), uid, "the global holds the uid")
	Do $$$AssertEquals(..Cancels(..#WS, uid), 0, "no cancel is queued for it")
}

// ---- Writing the rows ----

/// Makes test workspace <var>ws</var> of kind <code>base</code>, generation 1.
ClassMethod Base(ws As %String)
{
	Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET kind = 'base' WHERE id = ?", ws)
}

/// Writes the open episode of <var>part</var> in <var>ws</var>, in state <var>state</var>, evidence revision 1.
ClassMethod Episode(ws As %String, part As %String, state As %String)
{
	Set row = ##class(Contrast.Data.ShortageEpisode).%New()
	Set row.workspaceId = ws, row.generation = 1, row.id = "se-1-"_part_"-1", row.partId = part, row.state = state
	Set row.openSlot = part, row.evidenceRevision = 1, row.decisionDigest = "test", row.openedPlanId = "pl-1-1"
	Set row.openedPlanningDate = $ZDateH("2026-12-11", 3), row.openedAt = ..Utc(0)
	$$$ThrowOnError(row.%Save())
}

/// Writes the decision issue of <var>part</var>'s episode in <var>ws</var> for evidence revision <var>revision</var>,
/// in <var>state</var> on <var>route</var> with product uid <var>uid</var> ("" for none), with its analysis
/// operation, makes it the episode's current one, and returns its id.
ClassMethod Row(ws As %String, part As %String, state As %String, route As %String, uid As %String, Output operationId As %String, revision As %Integer = 1) As %String
{
	Set cid = ..Cid(), operationId = "", id = "di-1-"_part_"-1-r"_revision
	Quit:'##class(Contrast.Workspace).Lock(ws) ""
	Try {
		TStart
		Set opState = $Case(state, "raising": "pending", "analysing": "running", "awaiting_decision": "succeeded", "decided": "succeeded", : "failed")
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(ws, 1, .operationId, "analysis", "decision_issue", id, "running", cid))
		If opState '= "running" $$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(ws, 1, .operationId, "", "", "", opState, cid))
		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = ws, row.generation = 1, row.id = id, row.subjectKind = "shortage"
		Set row.episodeId = "se-1-"_part_"-1", row.evidenceRevision = revision, row.route = route, row.simulated = 0
		Set row.state = state, row.decisionDigest = "test", row.legalOptions = "A,B,C", row.rulesPick = "ask_dock"
		Set row.productIssueUid = uid, row.analysisOperationId = operationId, row.raisedAt = ..Utc(-10), row.correlationId = cid
		$$$ThrowOnError(row.%Save())
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.ShortageEpisode SET lastDecisionIssueId = ? WHERE workspaceId = ? AND id = ?", id, ws, row.episodeId)
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock(ws)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit id
}

/// Audits the analysis failure of row <var>id</var>, by the deadline when <var>cause</var> is <code>deadline</code>.
ClassMethod FailedBy(ws As %String, id As %String, cause As %String)
{
	Quit:'##class(Contrast.Workspace).Lock(ws)
	Try {
		TStart
		Set detail = {"kind": "analysis", "state": "raising"}
		If cause '= "" Set detail.cause = cause
		$$$ThrowOnError(##class(Contrast.Engine).Audit(ws, 1, "handoff_failed", "system", ..Cid(), "decision_issue", id, detail))
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock(ws)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
}

/// Queues a hand-off in <var>ws</var> under its lock and returns its id.
ClassMethod Queue(ws As %String, kind As %String, objectType As %String, objectId As %String) As %String
{
	Set id = ""
	Quit:'##class(Contrast.Workspace).Lock(ws) ""
	Try {
		TStart
		Set id = ##class(Contrast.Handoff).Enqueue(ws, 1, kind, objectType, objectId, {"note": "Contrast: test"}, ..Cid())
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock(ws)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit id
}

/// Removes both test workspaces, every row written for them, the KPI's global of their parts and the issue
/// <method>TestLinkThroughProcess</method> made, and posts the KPI again when that method took it off.
ClassMethod Clean()
{
	For ws = ..#WS, ..#WS2 {
		For table = "Handoff", "AuditEvent", "DecisionIssue", "Operation", "ShortageEpisode", "ShortageState" { Do ##class(Contrast.Test.API).Delete(table, ws) }
		Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
		Kill ^Contrast.Seq(ws)
	}
	Kill ^Contrast.KpiIssued("Product", ..#PART), ^Contrast.KpiIssued("Product", ..#PART2), ^Contrast.KpiIssued("Product", ..#PART3)
	Set uid = $Get(^IRIS.Temp.ContrastKpiLinking("uid")), part = $Get(^IRIS.Temp.ContrastKpiLinking("part"))
	If uid '= "" Do ..RemoveIssue(uid)
	If part '= "" Kill ^Contrast.KpiIssued("Product", part)
	If $Get(^IRIS.Temp.ContrastKpiLinking("repost")) Do ##class(Contrast.Product.Kpi).PostFile(..#KPI, ..Cid(), .outcome, .detail)
	Kill ^IRIS.Temp.ContrastKpiLinking
}

// ---- Reading what happened ----

/// A column of decision issue <var>id</var> in <var>ws</var>, read by SQL.
ClassMethod Col(ws As %String, id As %String, column As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT "_column_" FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

ClassMethod OperationState(ws As %String, operationId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ws, operationId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The cancels of the product issue <var>uid</var> queued in <var>ws</var>.
ClassMethod Cancels(ws As %String, uid As %String) As %Integer
{
	Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_task_cancel' AND objectType = 'product_issue' AND objectId = ?", ws, uid)
}

/// The cancels of the decision issue <var>id</var> in <var>ws</var>.
ClassMethod RowCancels(ws As %String, id As %String) As %Integer
{
	Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_task_cancel' AND objectType = 'decision_issue' AND objectId = ?", ws, id)
}

/// The raise hand-offs of the decision issue <var>id</var> in <var>ws</var>.
ClassMethod Raises(ws As %String, id As %String) As %Integer
{
	Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_issue_raise' AND objectId = ?", ws, id)
}

/// The hand-offs of <var>kind</var> in <var>ws</var>.
ClassMethod Kind(ws As %String, kind As %String) As %Integer
{
	Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = ?", ws, kind)
}

/// The note of the newest cancel of <var>objectId</var> in <var>ws</var>.
ClassMethod CancelNote(ws As %String, objectId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT payload FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_task_cancel' AND objectId = ? ORDER BY %ID DESC", ws, objectId)
	Quit:'rs.%Next() ""
	Quit {}.%FromJSON(rs.%GetData(1)).note
}

ClassMethod Audited(ws As %String, type As %String, id As %String) As %Integer
{
	Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ? AND objectId = ?", ws, type, id)
}

ClassMethod AuditDetail(ws As %String, type As %String, id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ? AND objectId = ? ORDER BY seq DESC", ws, type, id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

ClassMethod Count(sql As %String, args...) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: -1)
}

/// The open hand-off <var>id</var> of <var>ws</var>.
ClassMethod Handoff(ws As %String, id As %String) As Contrast.Data.Handoff
{
	Quit ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, id, 0)
}

/// The read model's shortage of <var>part</var>'s first episode in <var>ws</var>.
ClassMethod View(ws As %String, part As %String) As %DynamicObject
{
	Set sc = ##class(Contrast.Shortage).Read(ws, 1, "se-1-"_part_"-1", 0, .shortage, .evidence)
	$$$ThrowOnError(sc)
	Quit shortage
}

/// The id of the newest line of our event log.
ClassMethod LastLogId() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) FROM Ens_Util.Log")
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

/// Our event log lines after <var>mark</var> that carry <var>event</var>.
ClassMethod LogLines(mark As %Integer, event As %String) As %Integer
{
	Quit ..Count("SELECT COUNT(*) FROM Ens_Util.Log WHERE ID > ? AND Text [ ?", mark, """event"":"""_event_"""")
}

// ---- A second process ----

/// Run as a job by <method>TestLateDuplicate</method>: starts the analysis of our KPI's open issue <var>uid</var> on
/// part <var>part</var>, notes its answer and the row it gives, and signals <var>parent</var>.
ClassMethod LateStart(uid As %String, part As %String, parent As %Integer)
{
	Set answer = ##class(Contrast.Shortage).BeginAnalysis(uid, "Product", part, "KPI", ..#KPI, "open", .ws, .gen, .di, .ep, .rev)
	Set ^IRIS.Temp.ContrastKpiLinking("late") = answer_" "_ws_" "_gen_" "_di_" "_ep_" "_rev
	Do $System.Event.Signal(parent)
}

/// 1 once process <var>pid</var> waits on a lock, 0 if that has not happened within <var>seconds</var>.
/// <var>state</var> holds its last state. The state is read with <code>$System.Process.State</code>: opening the
/// process's <class>%SYS.ProcessQuery</class> again and again held a running job back.
ClassMethod LockWaiting(pid As %Integer, seconds As %Integer, Output state As %String) As %Boolean
{
	Set state = "not started"
	If pid = "" Quit 0
	For i = 1:1:(seconds * 20) {
		Set state = $Select($Data(^$JOB(pid)): $System.Process.State(pid), 1: "ended")
		If state = "LOCKW" Quit
		Hang 0.05
	}
	Quit (state = "LOCKW")
}

// ---- The product ----

/// A product record of the product's data that no issue names, leaving out the parts the installation's own loop
/// uses and any part with an open episode in the base workspace; "" when there is none.
ClassMethod ProductRecord() As %String
{
	Set sql = "SELECT TOP 1 r.uid FROM SC_Data.Product r WHERE r.uid <> 'PART001' AND NOT EXISTS (SELECT 1 FROM SC_Data.Issue i WHERE i.impactedObjectType = 'Product' AND i.impactedObjectId = r.uid)"
	Set sql = sql_" AND NOT EXISTS (SELECT 1 FROM Contrast_Data.ShortageEpisode e WHERE e.openSlot = r.uid) ORDER BY r.uid DESC"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// Removes issue <var>uid</var> from the product, closing it first, so no issue of our KPI is left on a record,
/// where it would keep the KPI from raising another. The classes under test never delete an issue.
ClassMethod RemoveIssue(uid As %String)
{
	Do ##class(Contrast.Product.Issues).Close(uid, "Contrast: test", ..Cid(), .code, .message)
	Set base = ##class(Contrast.Setup).Setting("CONTRAST_PRODUCT_API_BASE"), rest = $Piece(base, "://", 2, *)
	Set credential = ##class(Ens.Config.Credentials).%OpenId("ContrastProductAPI")
	Quit:'$IsObject(credential)
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece($Piece(rest, "/"), ":"), request.Port = $Piece($Piece(rest, "/"), ":", 2)
	Set request.Username = credential.Username, request.Password = credential.Password, request.Timeout = 15
	Do request.Send("DELETE", "/"_$Piece(rest, "/", 2, *)_"/scdata/v1/issues/"_$ZConvert(uid, "O", "URL"))
}

/// Waits, when the minute is late, until just after the next one begins, so an issue made now meets the product's
/// minute check of its analyses before its check of the KPI's issues.
ClassMethod AfterMinute()
{
	Set second = $Piece($Horolog, ",", 2) # 60
	Hang:second>45 62 - second
}

/// A fresh uid for an issue the test names.
ClassMethod Uid() As %String
{
	Quit "CONTRAST-TEST-KL-"_$ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(6)), "U")
}

ClassMethod Cid() As %String
{
	Quit "c-kpi-link-test-"_$ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(8)), "L")
}

/// UTC now moved on by <var>seconds</var>, as a timestamp.
ClassMethod Utc(seconds As %Integer) As %String
{
	Set h = $ZTimeStamp, total = $Piece(h, ",", 2) \ 1 + seconds
	Quit $ZDateTime(($Piece(h, ",") + (total \ 86400))_","_(total # 86400), 3, 1, 0)
}

}
