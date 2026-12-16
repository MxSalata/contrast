/// <p><b>In short.</b> Proves the retry of a failed decision issue, a shortage's and the humidity decision's: where the
/// retry starts from, each way the row is reopened, the refusals and a second press. <code>scripts/checks/run.sh</code>
/// runs each test method on the fixture its row of the id table names. It never asks the product about an issue the
/// product holds (only about uids the test made), never runs what it queues and never leaves a row it wrote.</p>
/// Instance tests of the retry of a failed decision issue, a shortage's and the humidity decision's: the table that
/// chooses where the retry starts from, each way the row is reopened (raised again, a new attempt on an issue of its
/// own, one new analysis of the same issue, the decision task found again, a choice sent again), the refusals with
/// their sentences, a second press, and that only the current attempt moves the row: the callbacks of an attempt left
/// behind are refused. Also the read of the product's issue, the new analysis asked after the commit, and the sentence
/// each failure is read with.
/// <p>Needs a fresh instance with test mode on (<code>CONTRAST_TEST_MODE=1</code>), on either issue route. Each method
/// writes its own workspaces of kind <code>base</code>, with parts the product does not hold, and removes them
/// afterwards. The product is asked only about issues it never had (a uid made by the test, which it answers 404);
/// every other answer of the product is planted with the retry's test point
/// (<code>^Contrast.TestFailAt("retry_read", uid)</code>) or handed to the checks under the lock by the test. The
/// worker's production item is held for the whole class, so nothing queued here is run.
/// <method>TestRoute</method> and <method>TestHumidityRoute</method> send the routes' refusals to the running web
/// gateway and write nothing; <method>TestRouteAccepted</method> retries a shortage it plants in the base workspace,
/// under a part the product does not hold, and the humidity methods retry a humidity decision they plant there for a
/// damp spell that never happened (a humidity decision is the base workspace's only); each removes every row it
/// wrote.</p>
Class Contrast.Test.Retry Extends %UnitTest.TestCase
{

/// The test workspace.
Parameter WS = "test-retry-1";

/// A part the product does not hold, for the rows of the test workspace.
Parameter PART = "PARTRT1";

/// A part the product does not hold, for the shortage planted in the base workspace (the route reads ids of this form).
Parameter BASEPART = "PART987";

/// The hour of a damp spell that never happened, for the humidity decision planted in the base workspace.
Parameter SPELL = "2099010100";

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

/// The table of where a retry starts from, read on its own.
Method TestPlanTable()
{
	Set cases = [
		["no issue yet", {"checked": 1, "uid": ""}, 0, "raise", 0],
		["the product does not have the issue", {"checked": 1, "uid": "U", "code": 404}, 0, "raise", 0],
		["the decision task is open", {"checked": 1, "uid": "U", "code": 200, "status": "workflow", "taskId": "12"}, 0, "task", 0],
		["the task is open and a choice is held", {"checked": 1, "uid": "U", "code": 200, "status": "workflow", "taskId": "12"}, 1, "deciding", 0],
		["a choice is held and no task is open", {"checked": 1, "uid": "U", "code": 200, "status": "closed"}, 1, "", 0],
		["the last analysis failed", {"checked": 1, "uid": "U", "code": 200, "status": "open", "analysis": "failed"}, 0, "analyse", 0],
		["the last analysis was terminated", {"checked": 1, "uid": "U", "code": 200, "status": "open", "analysis": "terminated"}, 0, "analyse", 0],
		["the issue is open with no analysis yet", {"checked": 1, "uid": "U", "code": 200, "status": "open", "analysis": ""}, 0, "replace", 1],
		["the analysis still runs past its limit", {"checked": 1, "uid": "U", "code": 500, "running": 1}, 0, "replace", 1],
		["the issue is closed", {"checked": 1, "uid": "U", "code": 200, "status": "closed"}, 0, "replace", 0],
		["the issue is past its task", {"checked": 1, "uid": "U", "code": 200, "status": "workflow", "taskId": ""}, 0, "replace", 1],
		["the last analysis completed with no task", {"checked": 1, "uid": "U", "code": 200, "status": "open", "analysis": "completed"}, 0, "replace", 1]
	]
	Set iter = cases.%GetIterator()
	While iter.%GetNext(, .case) {
		Set read = ..Read(case.%Get(1)), want = case.%Get(3), close = case.%Get(4)
		Set how = ##class(Contrast.Operator).RetryPlan(read, case.%Get(2), .closeOld)
		Do $$$AssertEquals(how_" "_closeOld, want_" "_close, case.%Get(0)_": "_$Select(want = "": "no retry", 1: want)_$Select(close: ", the old issue closed", 1: ""))
	}
}

/// The default start's case: a row of the KPI route that failed with no issue. The operator's command raises it
/// through the issue API with the stable uid, a fresh operation and one raise hand-off; the failed operation stays
/// failed, and a raise hand-off an earlier attempt left queued is cancelled. A second retry while it is raising is
/// refused with its state, and writes nothing.
Method TestRaiseKpiRow()
{
	Do ..Base(), ..Episode("decision_required")
	Set id = ..Row("failed", "kpi", "", , .oldOp)
	Set left = ..Enqueue("decision_issue_raise", id)
	Do $$$AssertEquals(..HandoffState(left), "queued", "an earlier attempt's raise hand-off is still queued")
	Set sc = ##class(Contrast.Operator).RetryDecisionIssue(..#WS, id)
	If '$$$AssertStatusOK(sc, "the retry of a failed row with no issue is accepted") Quit
	Do $$$AssertEquals(..Col(id, "state")_" "_..Col(id, "route"), "raising api", "the row is raising through the issue API")
	Do $$$AssertEquals(..Col(id, "productIssueUid"), ##class(Contrast.Shortage).IssueUid(..#WS, id), "with the stable uid")
	Set op = ..Col(id, "analysisOperationId")
	Do $$$AssertTrue((op '= "") && (op '= oldOp), "the row has a fresh analysis operation")
	Do $$$AssertEquals(..OperationState(op)_" "_..OperationState(oldOp), "pending failed", "the fresh one is pending and the failed one stays failed")
	Do $$$AssertEquals(..Handoffs("decision_issue_raise", id, "queued"), 1, "one raise hand-off is queued")
	Do $$$AssertEquals(..HandoffState(left)_" "_..Handoffs("decision_issue_raise", id, "cancelled"), "cancelled 1", "and the earlier attempt's is cancelled, the only one cancelled")
	Do $$$AssertEquals(..Audited("decision_issue_raised", id), 1, "decision_issue_raised is audited once")
	Do $$$AssertTrue(..AuditDetail("decision_issue_raised", id) [ """retry"":""raise""", "the audit names the retry's step")

	Set writes = ..Writes()
	Set sc = ##class(Contrast.Operator).RetryDecisionIssue(..#WS, id)
	Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
	Do $$$AssertEquals(code_" "_$Select($IsObject(details): details.state, 1: ""), "invalid_state raising", "a second retry while it is raising is refused with its state")
	Do $$$AssertEquals(message, "This decision is being raised and analysed already, so it is not tried again.", "in the person's words")
	Do $$$AssertEquals(..Writes(), writes, "and writes nothing")
}

/// An analysis still running past its limit: the retry gives the row an issue of its own for the new attempt and
/// closes the old one. Every callback that names the old issue afterwards is refused and moves nothing, while the
/// new issue's start moves the row on: only the current attempt advances it.
Method TestReplaceRefusesLateAttempt()
{
	Do ..Base(), ..Episode("decision_required")
	Set old = ..Uid(), id = ..Row("failed", "api", old)
	Set sc = ..UnderLock(id, 1, {"checked": 1, "uid": (old), "code": 500, "running": 1}, .operation, .after)
	If '$$$AssertStatusOK(sc, "the retry of a row whose analysis still runs is accepted") Quit
	Set new = ..Col(id, "productIssueUid")
	Do $$$AssertEquals(new, ##class(Contrast.Shortage).IssueUid(..#WS, id, operation.operationId), "the row has the new attempt's own uid")
	Do $$$AssertTrue(new '= old, "which is not the old issue's")
	Do $$$AssertEquals(..Col(id, "state")_" "_operation.state_" "_operation.kind, "raising pending analysis", "the row is raising, with a pending analysis operation")
	Do $$$AssertEquals(after, "", "no new analysis of the old issue is asked for")
	Do $$$AssertEquals(..Cancels(old), 1, "the old issue is closed by one hand-off")
	Do $$$AssertEquals(..Handoffs("decision_issue_raise", id), 1, "and the new one raised by one")

	// The attempt left behind goes on and calls back with the old issue's uid.
	Do $$$AssertEquals(##class(Contrast.Shortage).BeginAnalysis(old, "Product", ..#PART, "API", "", "open", .w, .g, .d, .e, .r), "stop", "a late start of the old issue is refused")
	Do $$$AssertEquals(##class(Contrast.Shortage).ReadyForTask(old, .subject, .actions, .text), "stop", "so is its task")
	Do $$$AssertEquals(##class(Contrast.Shortage).TaskCreated(old), "stop", "and its task's record")
	Do $$$AssertEquals(##class(Contrast.Shortage).AnalysisFailed(old, "late"), "stop", "and its failure")
	Do $$$AssertEquals(..Col(id, "state")_" "_..Col(id, "productIssueUid"), "raising "_new, "the row has not moved")
	Do $$$AssertEquals(..OperationState(operation.operationId), "pending", "nor has its operation")

	Do $$$AssertEquals(##class(Contrast.Shortage).BeginAnalysis(new, "Product", ..#PART, "API", "", "open", .w, .g, .d, .e, .r), "go", "the new attempt's start goes on")
	Do $$$AssertEquals(d_" "_..Col(id, "state")_" "_..OperationState(operation.operationId), id_" analysing running", "and moves the row and its operation")
}

/// A row whose decision task is still open in the product's worklist reconnects to it: the row awaits the decision with
/// that task, its fresh operation has succeeded with the row's state, and the analysis is audited as completed.
Method TestTaskReconnects()
{
	Do ..Base(), ..Episode("decision_required")
	Set uid = ..Uid(), id = ..Row("failed", "api", uid, , .oldOp)
	Set sc = ..UnderLock(id, 1, {"checked": 1, "uid": (uid), "code": 200, "status": "workflow", "taskId": "77"}, .operation, .after)
	If '$$$AssertStatusOK(sc, "the retry of a row whose task is open is accepted") Quit
	Do $$$AssertEquals(..Col(id, "state")_" "_..Col(id, "workflowTaskId")_" "_..Col(id, "productIssueUid"), "awaiting_decision 77 "_uid, "the row awaits the decision with that task and the same issue")
	Do $$$AssertEquals(operation.state_" "_operation.result.state_" "_operation.result.proposalSource, "succeeded awaiting_decision rules", "the fresh operation has succeeded with the row's state")
	Do $$$AssertTrue(operation.operationId '= oldOp, "it is a fresh operation")
	Do $$$AssertEquals(..Handoffs("decision_issue_raise", id) + ..Cancels(uid), 0, "nothing is raised or closed")
	Do $$$AssertTrue(..AuditDetail("analysis_completed", id) [ """retry"":""task""", "analysis_completed is audited with the retry")
	Set view = ##class(Contrast.Shortage).OperationView(..#WS, operation.operationId)
	Do $$$AssertEquals(operation.%GetTypeOf("deadlineAt")_" "_view.%GetTypeOf("deadlineAt"), "null null", "an operation that ended at once has no deadline, in the answer or read later")
	Do $$$AssertEquals(view.step, "awaiting_decision", "and its step is the row's state")
}

/// A row that failed while deciding, its task still open, sends the choice it holds again: the row is deciding, one
/// decision_complete is queued, and the fresh operation is a pending decision.
Method TestChoiceSentAgain()
{
	Do ..Base(), ..Episode("action_outstanding")
	Set uid = ..Uid(), id = ..Row("failed", "api", uid, "ask_dock")
	Set sc = ..UnderLock(id, 1, {"checked": 1, "uid": (uid), "code": 200, "status": "workflow", "taskId": "78"}, .operation, .after)
	If '$$$AssertStatusOK(sc, "the retry of a choice whose task is open is accepted") Quit
	Do $$$AssertEquals(..Col(id, "state")_" "_..Col(id, "selectedOption"), "deciding ask_dock", "the row is deciding with its choice")
	Do $$$AssertEquals(operation.kind_" "_operation.state, "decision pending", "the fresh operation is a pending decision")
	Do $$$AssertEquals(..Handoffs("decision_complete", id), 1, "one decision_complete is queued")

	Do ..Clean(), ..Base(), ..Episode("action_outstanding")
	Set uid = ..Uid(), id = ..Row("failed", "api", uid, "ask_dock")
	Set writes = ..Writes()
	Set sc = ..UnderLock(id, 1, {"checked": 1, "uid": (uid), "code": 200, "status": "closed"}, .operation, .after)
	Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
	Do $$$AssertEquals(code, "invalid_state", "a choice with no open task to send it to is refused")
	Do $$$AssertEquals(message, "Supply Chain Orchestrator no longer holds the decision task this choice was for, so it cannot be sent again.", "in the person's words")
	Do $$$AssertEquals(..Writes(), writes, "and nothing is written")
}

/// A row that failed while deciding, whose issue the product has since closed with the very choice it holds, is
/// recorded decided when "Try again" reads the issue, and the retry then answers that the decision has been made. The
/// same issue closed with another letter leaves the row failed, and the retry is refused as before.
Method TestChoiceRecordedAfterAll()
{
	Do ..Base(), ..Episode("action_outstanding")
	Set uid = ..Uid(), id = ..Row("failed", "api", uid, "ask_dock"), episodeId = "se-1-"_..#PART_"-1"
	Do ..Plant(uid, {"code": 200, "issue": {"status": "closed", "resolutionType": "bpl", "latestAnalysis": {"status": "completed", "actionTaken": "A"}}})
	Set sc = ##class(Contrast.Operator).RetryRead(..#WS, id, ..Cid(), .read, episodeId)
	Do $$$AssertStatusOK(sc, "the issue closed with the choice is read")
	Do $$$AssertEquals(..Col(id, "state")_" "_..Col(id, "selectedOption"), "decided ask_dock", "the row is recorded decided with its choice")
	Set sc = ..UnderLock(id, 1, read, .operation, .after)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, , .message)_" "_message, "invalid_state This decision has been made, so there is nothing to try again.", "and the retry says the decision has been made")

	Do ..Clean(), ..Base(), ..Episode("action_outstanding")
	Set uid = ..Uid(), id = ..Row("failed", "api", uid, "ask_dock")
	Do ..Plant(uid, {"code": 200, "issue": {"status": "closed", "resolutionType": "bpl", "latestAnalysis": {"status": "completed", "actionTaken": "B"}}})
	Set sc = ##class(Contrast.Operator).RetryRead(..#WS, id, ..Cid(), .read, episodeId)
	Do $$$AssertEquals($System.Status.IsOK(sc)_" "_..Col(id, "state"), "1 failed", "an issue closed with another letter leaves the row failed")
	Set sc = ..UnderLock(id, 1, read, .operation, .after)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, , .message)_" "_message, "invalid_state Supply Chain Orchestrator no longer holds the decision task this choice was for, so it cannot be sent again.", "and the retry is refused as before")
}

/// A row whose last analysis failed is analysed once more on the same issue: it is raising with a fresh operation,
/// nothing is raised or closed, and the issue to analyse is handed back for the call after the commit. Then the call
/// after the commit: an answer that the analysis already runs leaves the row raising; a refusal, or no answer, fails
/// the row again with its operation, which is read with a sentence saying what failed.
Method TestAnalysedAgain()
{
	Do ..Base(), ..Episode("decision_required")
	Set uid = ..Uid(), id = ..Row("failed", "api", uid)
	Set sc = ..UnderLock(id, 1, {"checked": 1, "uid": (uid), "code": 200, "status": "open", "analysis": "failed"}, .operation, .after)
	If '$$$AssertStatusOK(sc, "the retry of a failed analysis is accepted") Quit
	Do $$$AssertEquals(..Col(id, "state")_" "_..Col(id, "productIssueUid"), "raising "_uid, "the row is raising on the same issue")
	Do $$$AssertEquals(after, uid, "the same issue is to be analysed again")
	Do $$$AssertEquals(..Handoffs("decision_issue_raise", id) + ..Cancels(uid), 0, "nothing is raised or closed")
	Do $$$AssertTrue(..AuditDetail("decision_issue_raised", id) [ """retry"":""analyse""", "the audit names the retry's step")

	Do ..Plant(uid, {"run": 400, "runText": "An analysis is already running for this issue"})
	Do ##class(Contrast.Operator).RetryAfter(..#WS, id, uid, ..Cid(), operation.operationId)
	Do $$$AssertEquals(..Col(id, "state")_" "_..OperationState(operation.operationId), "raising pending", "an analysis already running counts as started")
	Do $$$AssertEquals($Get(^Contrast.TestFailAt("retry_read", uid, "process")), ##class(Contrast.Handoff.DecisionIssueRaise).#PROCESS, "the new analysis is asked of the shortage's process")

	Do ..Plant(uid, {"run": 409, "runText": "refused"})
	Do ##class(Contrast.Operator).RetryAfter(..#WS, id, uid, ..Cid(), operation.operationId)
	Do $$$AssertEquals(..Col(id, "state")_" "_..OperationState(operation.operationId), "failed failed", "a refused analysis fails the row again, with its operation")
	Do $$$AssertEquals(..Message(operation.operationId), "Supply Chain Orchestrator refused a new analysis of this issue; try again.", "which says what failed")

	Do ..Clean(), ..Base(), ..Episode("decision_required")
	Set uid = ..Uid(), id = ..Row("failed", "api", uid)
	Set sc = ..UnderLock(id, 1, {"checked": 1, "uid": (uid), "code": 200, "status": "open", "analysis": "terminated"}, .operation, .after)
	If '$$$AssertStatusOK(sc, "the retry of a terminated analysis is accepted") Quit
	Do ..Plant(uid, {"run": "unreachable"})
	Do ##class(Contrast.Operator).RetryAfter(..#WS, id, uid, ..Cid(), operation.operationId)
	Do $$$AssertEquals(..Col(id, "state")_" "_..OperationState(operation.operationId), "failed failed", "no answer fails the row again, with its operation")
	Do $$$AssertEquals(..Message(operation.operationId), "Supply Chain Orchestrator did not answer when a new analysis was asked for; try again.", "which says what failed")
}

/// A new analysis whose call comes back refused, or with no answer, after the row has moved on fails nothing: not a row
/// whose analysis reached the decision task while the call was out, and not a row a later retry has taken over with an
/// operation of its own. Only the retry's own operation, on a row still raising or analysing, is failed.
Method TestLateRefusalLeavesMovedRow()
{
	Do ..Base(), ..Episode("decision_required")
	Set uid = ..Uid(), id = ..Row("failed", "api", uid)
	Set sc = ..UnderLock(id, 1, {"checked": 1, "uid": (uid), "code": 200, "status": "open", "analysis": "failed"}, .operation, .after)
	If '$$$AssertStatusOK(sc, "the retry of a failed analysis is accepted") Quit
	// The product took the call and its analysis reached the decision task before the call's answer came back.
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = 'awaiting_decision', workflowTaskId = '91' WHERE workspaceId = ? AND id = ?", ..#WS, id)
	Do ..SetOperation(operation.operationId, "succeeded")
	Set writes = ..Writes()
	Do ..Plant(uid, {"run": "unreachable"})
	Do ##class(Contrast.Operator).RetryAfter(..#WS, id, uid, ..Cid(), operation.operationId)
	Do $$$AssertEquals(..Col(id, "state")_" "_..OperationState(operation.operationId), "awaiting_decision succeeded", "a call with no answer does not fail a row that reached its decision task")
	Do $$$AssertEquals(..Writes(), writes, "and writes nothing")

	// A later retry took the row over with an operation of its own while the first call was out.
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = 'raising', workflowTaskId = NULL WHERE workspaceId = ? AND id = ?", ..#WS, id)
	Set later = ..DecisionOperation(id)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET analysisOperationId = ? WHERE workspaceId = ? AND id = ?", later, ..#WS, id)
	Set writes = ..Writes()
	Do ..Plant(uid, {"run": 409, "runText": "refused"})
	Do ##class(Contrast.Operator).RetryAfter(..#WS, id, uid, ..Cid(), operation.operationId)
	Do $$$AssertEquals(..Col(id, "state")_" "_..OperationState(later), "raising pending", "a refusal of the first retry's call does not fail the later retry")
	Do $$$AssertEquals(..Writes(), writes, "and writes nothing")

	// The later retry's own call refused: that one is failed.
	Do ##class(Contrast.Operator).RetryAfter(..#WS, id, uid, ..Cid(), later)
	Do $$$AssertEquals(..Col(id, "state")_" "_..OperationState(later), "failed failed", "the later retry's own refused call fails the row and its operation")
}

/// The read of the product before the lock: an issue the product does not have, an analysis still running, the open
/// task found in the worklist, and the refusals when the product or its worklist does not answer, each with its
/// sentence. A row that has not failed, has no issue, or is not of the shortage named is read no further.
Method TestRead()
{
	Do ..Base(), ..Episode("decision_required")
	Set uid = ..Uid(), id = ..Row("failed", "api", uid), episodeId = "se-1-"_..#PART_"-1"
	Set unread = "Supply Chain Orchestrator did not answer when its issue was read, so nothing was tried again. Try again in a moment."

	Set sc = ##class(Contrast.Operator).RetryRead(..#WS, id, ..Cid(), .read, episodeId)
	If $$$AssertStatusOK(sc, "the product is read for an issue it never had") {
		Do $$$AssertEquals(read.checked_" "_read.uid_" "_read.code, "1 "_uid_" 404", "and answers 404")
		Do $$$AssertEquals(##class(Contrast.Operator).RetryPlan(read, 0, .closeOld), "raise", "so the issue is raised again")
	}

	Do ..Plant(uid, "unreachable")
	Set sc = ##class(Contrast.Operator).RetryRead(..#WS, id, ..Cid(), .read, episodeId)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, , .message), "product_call_failed", "a product that does not answer refuses the retry")
	Do $$$AssertEquals(message, unread, "in the person's words")

	Do ..Plant(uid, {"code": 500, "text": "ERROR #5001: GetIssueById failed while the analysis runs"})
	Set sc = ##class(Contrast.Operator).RetryRead(..#WS, id, ..Cid(), .read, episodeId)
	Do $$$AssertEquals($System.Status.IsOK(sc)_" "_read.code_" "_read.running, "1 500 1", "the 500 of an analysis that still runs is read as running")

	Do ..Plant(uid, {"code": 503, "text": "Service Unavailable"})
	Set sc = ##class(Contrast.Operator).RetryRead(..#WS, id, ..Cid(), .read, episodeId)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, , .message)_" "_message, "product_call_failed "_unread, "any other error refuses the retry, in the same words")

	Do ..Plant(uid, {"code": 200, "issue": {"status": "workflow", "latestAnalysis": {"status": "completed"}}, "taskId": "41"})
	Set sc = ##class(Contrast.Operator).RetryRead(..#WS, id, ..Cid(), .read, episodeId)
	Do $$$AssertEquals($System.Status.IsOK(sc)_" "_read.status_" "_read.analysis_" "_read.taskId, "1 workflow completed 41", "an issue in workflow is read with its open task")

	Do ..Plant(uid, {"code": 200, "issue": {"status": "workflow"}, "worklist": "unreadable"})
	Set sc = ##class(Contrast.Operator).RetryRead(..#WS, id, ..Cid(), .read, episodeId)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, , .message), "product_call_failed", "a worklist that cannot be read refuses the retry")
	Do $$$AssertEquals(message, "Supply Chain Orchestrator's worklist could not be read, so nothing was tried again. Try again in a moment.", "in the person's words")

	// The product is planted as not answering: each of these would be refused if it were asked.
	Do ..Plant(uid, "unreachable")
	Set sc = ##class(Contrast.Operator).RetryRead(..#WS, id, ..Cid(), .read, "se-1-PART001-1")
	Do $$$AssertEquals($System.Status.IsOK(sc)_" "_read.checked, "1 0", "a row of another shortage is not read")
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = 'awaiting_decision' WHERE workspaceId = ? AND id = ?", ..#WS, id)
	Set sc = ##class(Contrast.Operator).RetryRead(..#WS, id, ..Cid(), .read, episodeId)
	Do $$$AssertEquals($System.Status.IsOK(sc)_" "_read.checked, "1 0", "nor is a row that has not failed")
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = 'failed', productIssueUid = NULL WHERE workspaceId = ? AND id = ?", ..#WS, id)
	Set sc = ##class(Contrast.Operator).RetryRead(..#WS, id, ..Cid(), .read, episodeId)
	Do $$$AssertEquals($System.Status.IsOK(sc)_" "_read.checked_" "_read.code, "1 1 0", "and a row with no issue is read as raised by nobody")
}

/// The sentence a failed operation is read with names what failed: the analysis's time ran out, the issue could not be
/// raised, the choice could not be sent, the analysis reported a fault; a failure that names no cause keeps the code's
/// own sentence.
Method TestFailureSentences()
{
	Set cases = $ListBuild(
		$ListBuild("deadline", "", "Supply Chain Orchestrator's analysis did not finish in time; try again."),
		$ListBuild("raise", "decision_issue_raise", "The issue could not be raised in Supply Chain Orchestrator; try again."),
		$ListBuild("reported", "", "Supply Chain Orchestrator's analysis of the issue stopped with a fault; try again."),
		$ListBuild("decision", "decision_complete", "The choice could not be sent to Supply Chain Orchestrator's decision task; try again."),
		$ListBuild("none", "", ##class(Contrast.API.Errors).Sentence("product_call_failed")))
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i), cause = $List(case, 1), kind = $List(case, 2)
		Do ..Clean(), ..Base(), ..Episode($Select(cause = "decision": "action_outstanding", 1: "decision_required"))
		Set uid = ..Uid(), id = ..Row($Select(cause = "decision": "deciding", 1: "analysing"), "api", uid, $Select(cause = "decision": "ask_dock", 1: ""), .operationId)
		If cause = "decision" Set operationId = ..DecisionOperation(id)
		If kind '= "" {
			Set handoff = ##class(Contrast.Data.Handoff).%New()
			Set handoff.workspaceId = ..#WS, handoff.objectType = "decision_issue", handoff.objectId = id, handoff.kind = kind
			Set handoff.lastError = "500 Internal Server Error", handoff.correlationId = ..Cid()
			Set sc = ##class(Contrast.Shortage).HandoffFailed(handoff)
		} ElseIf cause = "reported" {
			Set sc = $Select(##class(Contrast.Shortage).AnalysisFailed(uid, "the step failed") = "go": $$$OK, 1: $$$ERROR($$$GeneralError, "the failure was not recorded"))
		} Else {
			Set sc = ##class(Contrast.Shortage).RecordFailed(..#WS, id, "", ..Cid(), .outcome, $Select(cause = "none": "", 1: cause))
		}
		Do $$$AssertStatusOK(sc, cause_": the failure is recorded")
		Do $$$AssertEquals(..Col(id, "state")_" "_..OperationState(operationId), "failed failed", cause_": the row and its operation have failed")
		Do $$$AssertEquals(..Message(operationId), $List(case, 3), cause_": the operation says what failed")
	}
}

/// The refusals, each with its code, its details and its sentence, and none of them writes anything: another
/// workspace or decision, other evidence, a row that has not failed, a shortage that no longer waits on it, an
/// earlier generation, and a row that changed since the product was read.
Method TestRefusals()
{
	Do ..Base(), ..Episode("decision_required")
	Set uid = ..Uid(), id = ..Row("failed", "api", uid)
	Set read = {"checked": 1, "uid": (uid), "code": 200, "status": "open", "analysis": "failed"}
	Set writes = ..Writes()

	Set sc = ##class(Contrast.Operator).RetryDecisionIssue("test-retry-none", id)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "not_found", "a workspace that does not exist is not found")
	Set sc = ##class(Contrast.Operator).RetryDecisionIssue(..#WS, "di-1-"_..#PART_"-1-r9")
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "not_found", "a decision that does not exist is not found")

	Set sc = ..UnderLock(id, 2, read, .operation, .after)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details, .message)_" "_details.currentEvidenceRevision, "stale_evidence 1", "another evidence revision is stale, with the current one")
	Do $$$AssertEquals(message, "The evidence changed since this decision was raised, so it is not tried again.", "in the person's words")

	Set sc = ..UnderLock(id, 1, {"checked": 1, "uid": "CONTRAST-TEST-RT-OTHER"}, .operation, .after)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "workspace_busy", "a row whose issue changed since the read is busy")
	Set sc = ..UnderLock(id, 1, {"checked": 0, "uid": (uid)}, .operation, .after)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "workspace_busy", "and so is a row that had not failed when it was read")

	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.ShortageEpisode SET state = 'resolved' WHERE workspaceId = ?", ..#WS)
	Set sc = ..UnderLock(id, 1, read, .operation, .after)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details, .message)_" "_details.state, "invalid_state resolved", "a shortage that no longer waits on the decision refuses it")
	Do $$$AssertEquals(message, "This shortage no longer waits on this decision, so it is not tried again.", "in the person's words")
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.ShortageEpisode SET state = 'decision_required' WHERE workspaceId = ?", ..#WS)

	For state = "awaiting_decision", "decided" {
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = ? WHERE workspaceId = ? AND id = ?", state, ..#WS, id)
		Set sc = ..UnderLock(id, 1, read, .operation, .after)
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details)_" "_details.state, "invalid_state "_state, "a row "_state_" is refused with its state")
	}
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = 'failed' WHERE workspaceId = ? AND id = ?", ..#WS, id)

	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET generation = 2 WHERE id = ?", ..#WS)
	Set sc = ..UnderLock(id, 1, read, .operation, .after)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details)_" "_details.currentGeneration, "generation_ended 2", "a row of an earlier generation is refused with the current one")
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET generation = 1 WHERE id = ?", ..#WS)

	Do $$$AssertEquals(..Writes(), writes, "no refusal wrote anything")
	Do $$$AssertEquals(..Col(id, "state"), "failed", "the row is still failed")
}

/// The route's refusals of a request that names nothing it can retry, through the web gateway: a bad body names its
/// field (a field with an empty name too, on this route and on the decide route), a humidity decision's id says where
/// it belongs, and an episode this workspace does not have is not found. A refusal is never stored for its key: the
/// same request sent again is checked again.
Method TestRoute()
{
	Set cases = $ListBuild(
		$ListBuild("an unknown field", "{""decisionIssueId"":""di-1-PART001-1-r1"",""evidenceRevision"":1,""optionId"":""ask_dock""}", 400, "bad_request", "optionId", "unknown"),
		$ListBuild("a field with an empty name, before one the route does not take", "{"""":1,""x"":2,""decisionIssueId"":""di-1-PART001-1-r1"",""evidenceRevision"":1}", 400, "bad_request", "", "unknown"),
		$ListBuild("no decision", "{""evidenceRevision"":1}", 400, "bad_request", "decisionIssueId", "missing"),
		$ListBuild("a humidity decision", "{""decisionIssueId"":""dh-1-LOC-WARE-001-1"",""evidenceRevision"":1}", 400, "bad_request", "decisionIssueId", "malformed", "Only a shortage decision can be tried again here."),
		$ListBuild("no evidence revision", "{""decisionIssueId"":""di-1-PART001-1-r1""}", 400, "bad_request", "evidenceRevision", "missing"),
		$ListBuild("an evidence revision of 0", "{""decisionIssueId"":""di-1-PART001-1-r1"",""evidenceRevision"":0}", 400, "bad_request", "evidenceRevision", "out_of_range"))
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i), name = $List(case, 1)
		Set status = ..Post("/shortages/se-1-PART001-1/retry", $List(case, 2), ##class(Contrast.Test.API).Key(900 + i), .body)
		Do $$$AssertEquals(status_" "_$Select($IsObject(body): body.code, 1: ""), $List(case, 3)_" "_$List(case, 4), name_" answers "_$List(case, 3)_" "_$List(case, 4))
		Do $$$AssertEquals($Select($IsObject(body) && $IsObject(body.details): body.details.field_" "_body.details.reason, 1: ""), $List(case, 5)_" "_$List(case, 6), name_" names "_$List(case, 5)_", "_$List(case, 6))
		If $ListLength(case) > 6 Do $$$AssertEquals(body.message, $List(case, 7), name_": the sentence says where it belongs")
	}
	Set text = "{""decisionIssueId"":""di-1-PART999-1-r1"",""evidenceRevision"":1}", key = ##class(Contrast.Test.API).Key(950)
	For try = 1, 2 {
		Set status = ..Post("/shortages/se-1-PART999-1/retry", text, key, .body, .headers)
		Do $$$AssertEquals(status_" "_$Select($IsObject(body): body.code, 1: ""), "404 not_found", "an episode the workspace does not have is not found (send "_try_")")
		Do $$$AssertEquals($Get(headers("IDEMPOTENCY-REPLAYED")), "", "and it is not a stored answer (send "_try_")")
	}
	Do $$$AssertEquals(body.message, "No shortage by that name in this workspace.", "in the person's words")
	Set status = ..Post("/shortages/se-1-PART001-1/retry", "{""decisionIssueId"":""di-1-PART001-1-r1"",""evidenceRevision"":1}", "", .body)
	Do $$$AssertEquals(status_" "_$Select($IsObject(body): body.code, 1: ""), "400 idempotency_key_required", "a retry without a key is refused")

	// The decide route checks its body's field names the same way.
	Set text = "{"""":1,""x"":2,""decisionIssueId"":""di-1-PART001-1-r1"",""evidenceRevision"":1,""optionId"":""ask_dock""}"
	Set status = ..Post("/shortages/se-1-PART001-1/decide", text, ##class(Contrast.Test.API).Key(951), .body)
	Do $$$AssertEquals(status_" "_$Select($IsObject(body): body.code_" "_body.details.field_" "_body.details.reason, 1: ""), "400 bad_request  unknown", "a decision with a field of an empty name is refused, naming it")
}

/// The route's accepted retries, through the web gateway, on a shortage planted in the base workspace: a failed
/// analysis analysed again answers 202 with a fresh operation and its Location, the new analysis the product refuses
/// fails the row and the operation with a sentence saying so, and the same key sent again gets the same answer,
/// replayed. Then a retry that raises the issue again, and a second press with a new key while it is raising, refused
/// with the row's state and its sentence.
Method TestRouteAccepted()
{
	Set base = ##class(Contrast.Data.Workspace).KeyIdxOpen("base", 0)
	If '$$$AssertTrue($IsObject(base), "the base workspace exists") Quit
	Set g = base.generation, episodeId = "se-"_g_"-"_..#BASEPART_"-1", id = "di-"_g_"-"_..#BASEPART_"-1-r1"
	Set uid = ..Uid(), keys = $ListBuild(##class(Contrast.Test.API).Key(961), ##class(Contrast.Test.API).Key(962), ##class(Contrast.Test.API).Key(963))
	If '$$$AssertEquals(..CleanBase(g, uid, keys), 0, "nothing of the planted shortage is in the base workspace before the test") Quit
	Try {
		Do ..Episode("decision_required", "base", g, ..#BASEPART)
		Set id = ..Row("failed", "api", uid, , .oldOp, "base", g, ..#BASEPART)
		Set text = "{""decisionIssueId"":"""_id_""",""evidenceRevision"":1}", path = "/shortages/"_episodeId_"/retry"

		Do ..Plant(uid, {"code": 200, "issue": {"status": "open", "latestAnalysis": {"status": "failed"}}, "run": 409, "runText": "refused"})
		Set status = ..Post(path, text, $List(keys, 1), .body, .headers)
		Set op = $Select($IsObject(body) && $IsObject(body.operation): body.operation.operationId, 1: "")
		Do $$$AssertEquals(status_" "_body.operation.kind_" "_body.operation.step, "202 analysis raising", "a failed analysis is accepted, raising, with an analysis operation")
		Do $$$AssertTrue((op '= "") && (op '= oldOp), "the operation is a fresh one")
		Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/operations/"_op, "and Location names it")
		Do $$$AssertEquals(..Col(id, "state", "base")_" "_..OperationState(op, "base"), "failed failed", "the new analysis the product refused fails the row and the operation")
		Set status = ..Send("GET", "/operations/"_op, "", "", .read)
		Do $$$AssertEquals(status_" "_read.operation.state_" "_read.operation.error.code, "200 failed product_call_failed", "the operation is read as failed")
		Do $$$AssertEquals(read.operation.error.message, "Supply Chain Orchestrator refused a new analysis of this issue; try again.", "with a sentence saying what failed")
		Set first = body.%ToJSON()
		Set status = ..Post(path, text, $List(keys, 1), .body, .headers)
		Do $$$AssertEquals(status_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "202 true", "the same key again is replayed")
		Do $$$AssertEquals($Select($IsObject(body): body.%ToJSON(), 1: ""), first, "with the first answer")
		Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/operations/"_op, "and the first Location")

		Do ..Plant(uid, {"code": 404})
		Set status = ..Post(path, text, $List(keys, 2), .body, .headers)
		Set op2 = $Select($IsObject(body) && $IsObject(body.operation): body.operation.operationId, 1: "")
		Do $$$AssertEquals(status_" "_..Col(id, "state", "base")_" "_..Col(id, "productIssueUid", "base"), "202 raising "_uid, "an issue the product does not have is raised again on its uid")
		Do $$$AssertTrue((op2 '= "") && (op2 '= op) && ($Get(headers("LOCATION")) = ("/contrast/api/v1/operations/"_op2)), "with another fresh operation, named by Location")
		Set status = ..Post(path, text, $List(keys, 3), .body, .headers)
		Do $$$AssertEquals(status_" "_$Select($IsObject(body): body.code_" "_body.details.state, 1: ""), "409 invalid_state raising", "a second press while it is raising is refused with the row's state")
		Do $$$AssertEquals(body.message, "This decision is being raised and analysed already, so it is not tried again.", "in the person's words")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..CleanBase(g, uid, keys)
}

// ---- The humidity decision ----

/// The humidity decision's retry under the lock, on a failed humidity decision planted in the base workspace for a
/// damp spell that never happened: each refusal with its code, its details and its sentence, none of which writes
/// anything. A decision the base workspace does not have, other evidence, a decision that has not failed, a superseded
/// decision (stale, as other evidence is), one of an earlier generation, a decision that changed since the product was
/// read, and a choice with no open task to send it to.
Method TestHumidityRefusals()
{
	Set g = ..BaseGeneration(), uid = ..Uid(), id = ..HumidityId(g)
	If '$$$AssertEquals(..CleanHumidity(g, uid), 0, "nothing of the planted humidity decision is in the base workspace before the test") Quit
	Try {
		Do ..HumidityRow(g, "failed", "api", uid)
		Set read = {"checked": 1, "uid": (uid), "code": 200, "status": "open", "analysis": "failed"}
		Set writes = ..HumidityWrites(g, uid)

		Set sc = ##class(Contrast.Operator).RetryDecisionIssue("base", "dh-"_g_"-ex-fixture-2099010199")
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, , .message)_" "_message, "not_found There is no humidity decision by that name.", "a humidity decision the base workspace does not have is not found")
		Set sc = ..HumidityUnderLock(id, 2, read, .operation, .after)
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details, .message)_" "_details.currentEvidenceRevision, "stale_evidence 1", "another evidence revision is stale, with the decision's own")
		Do $$$AssertEquals(message, "The evidence changed since this decision was raised, so it is not tried again.", "in the person's words")
		Set sc = ..HumidityUnderLock(id, 1, {"checked": 1, "uid": "CONTRAST-TEST-RT-OTHER"}, .operation, .after)
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "workspace_busy", "a decision whose issue changed since the read is busy")
		Set sc = ..HumidityUnderLock(id, 1, {"checked": 0, "uid": (uid)}, .operation, .after)
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "workspace_busy", "and so is one that had not failed when it was read")

		For state = "raising", "awaiting_decision", "deciding", "decided" {
			Do ..SetHumidity(id, "state", state)
			Set sc = ..HumidityUnderLock(id, 1, read, .operation, .after)
			Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details, .message)_" "_details.state, "invalid_state "_state, "a decision "_state_" is refused with its state")
			Do $$$AssertEquals(message, ..NotFailedSentence(state), "a decision "_state_": in the person's words")
		}
		Do ..SetHumidity(id, "state", "superseded")
		Set sc = ..HumidityUnderLock(id, 1, read, .operation, .after)
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details, .message)_" "_details.currentEvidenceRevision, "stale_evidence 1", "a superseded decision is stale, with the decision's own evidence revision")
		Do $$$AssertEquals(message, "The evidence changed since this decision was raised, so it is not tried again.", "a superseded decision: in the person's words")
		Do ..SetHumidity(id, "state", "failed")

		Do ..SetHumidity(id, "generation", g - 1)
		Set sc = ..HumidityUnderLock(id, 1, read, .operation, .after)
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details)_" "_details.currentGeneration, "generation_ended "_g, "a decision of an earlier generation is refused with the current one")
		Do ..SetHumidity(id, "generation", g)

		Do ..SetHumidity(id, "selectedOption", "inspect")
		Set sc = ..HumidityUnderLock(id, 1, {"checked": 1, "uid": (uid), "code": 200, "status": "closed"}, .operation, .after)
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, , .message)_" "_message, "invalid_state Supply Chain Orchestrator no longer holds the decision task this choice was for, so it cannot be sent again.", "a choice with no open task to send it to is refused")
		Do ..SetHumidity(id, "selectedOption", "")

		Do $$$AssertEquals(..HumidityWrites(g, uid), writes, "no refusal wrote anything")
		Do $$$AssertEquals(..Col(id, "state", "base"), "failed", "the decision is still failed")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..CleanHumidity(g, uid)
}

/// The humidity retry route's refusals of a request that names nothing it can retry, through the web gateway: a
/// shortage decision's id says where it belongs, an id that is no humidity decision's, a bad body names its field
/// (a field with an empty name, an id that is not the one in the address, the evidence revision), a decision the base
/// workspace does not have is not found, and a retry without a key is refused. A refusal is never stored for its key.
Method TestHumidityRoute()
{
	Set g = ..BaseGeneration(), id = "dh-"_g_"-ex-fixture-2099010199", path = "/weather/decisions/"_id_"/retry"
	Set body = "{""decisionIssueId"":"""_id_""",""evidenceRevision"":1}"
	Set cases = $ListBuild(
		$ListBuild("a shortage decision", "/weather/decisions/di-1-PART001-1-r1/retry", "{""decisionIssueId"":""di-1-PART001-1-r1"",""evidenceRevision"":1}", 400, "bad_request", "decisionIssueId", "malformed", "Only a humidity decision can be tried again here."),
		$ListBuild("an id that is no humidity decision's", "/weather/decisions/dh-1-ex-foo-2026121103/retry", "{""decisionIssueId"":""dh-1-ex-foo-2026121103"",""evidenceRevision"":1}", 400, "bad_request", "decisionIssueId", "malformed", "That is not the name of a humidity decision."),
		$ListBuild("an unknown field", path, "{""decisionIssueId"":"""_id_""",""evidenceRevision"":1,""optionId"":""inspect""}", 400, "bad_request", "optionId", "unknown"),
		$ListBuild("a field with an empty name", path, "{"""":1,""x"":2,""decisionIssueId"":"""_id_""",""evidenceRevision"":1}", 400, "bad_request", "", "unknown"),
		$ListBuild("no decision in the body", path, "{""evidenceRevision"":1}", 400, "bad_request", "decisionIssueId", "missing"),
		$ListBuild("another decision in the body", path, "{""decisionIssueId"":""dh-"_g_"-ex-fixture-2099010198"",""evidenceRevision"":1}", 400, "bad_request", "decisionIssueId", "malformed", "The decision named in the body is not the one in the address."),
		$ListBuild("no evidence revision", path, "{""decisionIssueId"":"""_id_"""}", 400, "bad_request", "evidenceRevision", "missing"),
		$ListBuild("an evidence revision of 0", path, "{""decisionIssueId"":"""_id_""",""evidenceRevision"":0}", 400, "bad_request", "evidenceRevision", "out_of_range"))
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i), name = $List(case, 1)
		Set status = ..Post($List(case, 2), $List(case, 3), ##class(Contrast.Test.API).Key(970 + i), .answer)
		Do $$$AssertEquals(status_" "_$Select($IsObject(answer): answer.code, 1: ""), $List(case, 4)_" "_$List(case, 5), name_" answers "_$List(case, 4)_" "_$List(case, 5))
		Do $$$AssertEquals($Select($IsObject(answer) && $IsObject(answer.details): answer.details.field_" "_answer.details.reason, 1: ""), $List(case, 6)_" "_$List(case, 7), name_" names "_$List(case, 6)_", "_$List(case, 7))
		If $ListLength(case) > 7 Do $$$AssertEquals(answer.message, $List(case, 8), name_": in the person's words")
	}
	Set key = ##class(Contrast.Test.API).Key(990)
	For try = 1, 2 {
		Set status = ..Post(path, body, key, .answer, .headers)
		Do $$$AssertEquals(status_" "_$Select($IsObject(answer): answer.code, 1: ""), "404 not_found", "a humidity decision the base workspace does not have is not found (send "_try_")")
		Do $$$AssertEquals($Get(headers("IDEMPOTENCY-REPLAYED")), "", "and it is not a stored answer (send "_try_")")
	}
	Do $$$AssertEquals(answer.message, "There is no humidity decision by that name.", "in the person's words")
	Set status = ..Post(path, body, "", .answer)
	Do $$$AssertEquals(status_" "_$Select($IsObject(answer): answer.code, 1: ""), "400 idempotency_key_required", "a retry without a key is refused")
}

/// A failed humidity decision whose issue the KPI never raised, the default start's case, is raised again through the
/// issue API by the operator's command: raising, on the issue API's route, with an issue uid, a fresh pending analysis
/// operation and one raise hand-off; the failed operation stays failed. A second retry while it is raising is refused
/// with its state and writes nothing.
Method TestHumidityRaiseAgain()
{
	Set g = ..BaseGeneration(), id = ..HumidityId(g)
	If '$$$AssertEquals(..CleanHumidity(g, ""), 0, "nothing of the planted humidity decision is in the base workspace before the test") Quit
	Try {
		Do ..HumidityRow(g, "failed", "kpi", "", , .oldOp)
		Set sc = ##class(Contrast.Operator).RetryDecisionIssue("base", id)
		If $$$AssertStatusOK(sc, "the retry of a failed humidity decision with no issue is accepted") {
			Set uid = ..Col(id, "productIssueUid", "base"), op = ..Col(id, "analysisOperationId", "base")
			Do $$$AssertEquals(..Col(id, "state", "base")_" "_..Col(id, "route", "base"), "raising api", "the decision is raising through the issue API")
			Do $$$AssertTrue(uid '= "", "with an issue uid")
			Do $$$AssertTrue((op '= "") && (op '= oldOp), "and a fresh analysis operation")
			Do $$$AssertEquals(..OperationState(op, "base")_" "_..OperationState(oldOp, "base"), "pending failed", "the fresh one is pending and the failed one stays failed")
			Do $$$AssertEquals(..BaseHandoffs("humidity_issue_raise", id, "queued"), 1, "one raise hand-off is queued")
			Set writes = ..HumidityWrites(g, uid)
			Set sc = ##class(Contrast.Operator).RetryDecisionIssue("base", id)
			Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details, .message)_" "_details.state, "invalid_state raising", "a second retry while it is raising is refused with its state")
			Do $$$AssertEquals(message, ..NotFailedSentence("raising"), "in the person's words")
			Do $$$AssertEquals(..HumidityWrites(g, uid), writes, "and writes nothing")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..CleanHumidity(g, ..Col(id, "productIssueUid", "base"))
}

/// A failed humidity decision whose decision task is still open in the product's worklist reconnects to it: it awaits
/// the decision with that task and the same issue, its fresh operation has succeeded at once with no deadline, and
/// nothing is raised.
Method TestHumidityTaskReconnects()
{
	Set g = ..BaseGeneration(), uid = ..Uid(), id = ..HumidityId(g)
	If '$$$AssertEquals(..CleanHumidity(g, uid), 0, "nothing of the planted humidity decision is in the base workspace before the test") Quit
	Try {
		Do ..HumidityRow(g, "failed", "api", uid, , .oldOp)
		Set sc = ..HumidityUnderLock(id, 1, {"checked": 1, "uid": (uid), "code": 200, "status": "workflow", "taskId": "79"}, .operation, .after)
		If $$$AssertStatusOK(sc, "the retry of a humidity decision whose task is open is accepted") {
			Do $$$AssertEquals(..Col(id, "state", "base")_" "_..Col(id, "workflowTaskId", "base")_" "_..Col(id, "productIssueUid", "base"), "awaiting_decision 79 "_uid, "the decision awaits the choice with that task and the same issue")
			Do $$$AssertEquals(operation.kind_" "_operation.state_" "_operation.step, "analysis succeeded awaiting_decision", "its fresh operation has succeeded, at the decision's state")
			Do $$$AssertTrue(operation.operationId '= oldOp, "it is a fresh operation")
			Do $$$AssertEquals(after, "", "no new analysis is asked for")
			Do $$$AssertEquals(operation.%GetTypeOf("deadlineAt"), "null", "an operation that ended at once has no deadline")
			Do $$$AssertEquals(..BaseHandoffs("humidity_issue_raise", id), 0, "nothing is raised")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..CleanHumidity(g, uid)
}

/// A humidity decision whose analysis still runs past its limit gets an issue of its own for the new attempt and the
/// old issue is closed; a late start of the old issue is refused and moves nothing.
Method TestHumidityReplace()
{
	Set g = ..BaseGeneration(), old = ..Uid(), id = ..HumidityId(g)
	If '$$$AssertEquals(..CleanHumidity(g, old), 0, "nothing of the planted humidity decision is in the base workspace before the test") Quit
	Set new = ""
	Try {
		Do ..HumidityRow(g, "failed", "api", old)
		Set sc = ..HumidityUnderLock(id, 1, {"checked": 1, "uid": (old), "code": 500, "running": 1}, .operation, .after)
		If $$$AssertStatusOK(sc, "the retry of a humidity decision whose analysis still runs is accepted") {
			Set new = ..Col(id, "productIssueUid", "base")
			Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", id, 0)
			Do $$$AssertEquals(new, ##class(Contrast.Weather.Callbacks).AttemptUid(row, operation.operationId), "the decision has the new attempt's own uid")
			Do $$$AssertTrue(new '= old, "which is not the old issue's")
			Do $$$AssertEquals(..Col(id, "state", "base")_" "_operation.state_" "_operation.kind, "raising pending analysis", "the decision is raising, with a pending analysis operation")
			Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'decision_task_cancel' AND objectId = ?", old), 1, "the old issue is closed by one hand-off")
			Do $$$AssertEquals(..BaseHandoffs("humidity_issue_raise", id), 1, "and the new one raised by one")
			Do $$$AssertEquals(##class(Contrast.Weather.Callbacks).BeginAnalysis(old, "Location", "LOC-WARE-001", "API", "", "open", .w, .gg, .d, .e, .r), "stop", "a late start of the old issue is refused")
			Do $$$AssertEquals(..Col(id, "state", "base")_" "_..Col(id, "productIssueUid", "base"), "raising "_new, "and the decision has not moved")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..CleanHumidity(g, old), ..CleanHumidity(g, new)
}

/// A humidity decision that failed while its choice was being sent, its task still open, sends the choice again: the
/// decision is deciding with its choice, one decision_complete is queued, and the fresh operation is a pending
/// decision.
Method TestHumidityChoiceSentAgain()
{
	Set g = ..BaseGeneration(), uid = ..Uid(), id = ..HumidityId(g)
	If '$$$AssertEquals(..CleanHumidity(g, uid), 0, "nothing of the planted humidity decision is in the base workspace before the test") Quit
	Try {
		Do ..HumidityRow(g, "failed", "api", uid, "dismiss")
		Set sc = ..HumidityUnderLock(id, 1, {"checked": 1, "uid": (uid), "code": 200, "status": "workflow", "taskId": "80"}, .operation, .after)
		If $$$AssertStatusOK(sc, "the retry of a humidity choice whose task is open is accepted") {
			Do $$$AssertEquals(..Col(id, "state", "base")_" "_..Col(id, "selectedOption", "base")_" "_..Col(id, "workflowTaskId", "base"), "deciding dismiss 80", "the decision is deciding with its choice and the open task")
			Do $$$AssertEquals(operation.kind_" "_operation.state, "decision pending", "the fresh operation is a pending decision")
			Do $$$AssertEquals(..BaseHandoffs("decision_complete", id), 1, "one decision_complete is queued")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..CleanHumidity(g, uid)
}

/// The humidity retry route's accepted retries, through the web gateway, on a failed humidity decision planted in the
/// base workspace: a failed analysis analysed again answers 202 with a fresh operation and its Location, the new
/// analysis the product refuses fails the decision and the operation, and the same key sent again gets the same answer,
/// replayed. Then a retry that raises the issue again, and a second press with a new key while it is raising, refused
/// with the decision's state and its sentence.
Method TestHumidityAccepted()
{
	Set g = ..BaseGeneration(), uid = ..Uid(), id = ..HumidityId(g)
	Set keys = $ListBuild(##class(Contrast.Test.API).Key(981), ##class(Contrast.Test.API).Key(982), ##class(Contrast.Test.API).Key(983))
	If '$$$AssertEquals(..CleanHumidity(g, uid, keys), 0, "nothing of the planted humidity decision is in the base workspace before the test") Quit
	Try {
		Do ..HumidityRow(g, "failed", "api", uid, , .oldOp)
		Set text = "{""decisionIssueId"":"""_id_""",""evidenceRevision"":1}", path = "/weather/decisions/"_id_"/retry"

		Do ..Plant(uid, {"code": 200, "issue": {"status": "open", "latestAnalysis": {"status": "failed"}}, "run": 409, "runText": "refused"})
		Set status = ..Post(path, text, $List(keys, 1), .body, .headers)
		Set op = $Select($IsObject(body) && $IsObject(body.operation): body.operation.operationId, 1: "")
		Do $$$AssertEquals(status_" "_body.operation.kind_" "_body.operation.step, "202 analysis raising", "a failed analysis is accepted, raising, with an analysis operation")
		Do $$$AssertTrue((op '= "") && (op '= oldOp), "the operation is a fresh one")
		Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/operations/"_op, "and Location names it")
		Do $$$AssertEquals(..Col(id, "state", "base")_" "_..OperationState(op, "base"), "failed failed", "the new analysis the product refused fails the decision and the operation")
		Do $$$AssertNotEquals(##class(Contrast.Handoff.HumidityIssueRaise).#PROCESS, ##class(Contrast.Handoff.DecisionIssueRaise).#PROCESS, "the humidity process is not the shortage's")
		Do $$$AssertEquals($Get(^Contrast.TestFailAt("retry_read", uid, "process")), ##class(Contrast.Handoff.HumidityIssueRaise).#PROCESS, "the new analysis was asked of the humidity process")
		Set status = ..Send("GET", "/operations/"_op, "", "", .read)
		Do $$$AssertEquals(status_" "_read.operation.state_" "_read.operation.error.code, "200 failed product_call_failed", "the operation is read as failed")
		Do $$$AssertEquals(read.operation.error.message, "Supply Chain Orchestrator refused a new analysis of this issue; try again.", "with a sentence saying what failed")
		Set first = body.%ToJSON()
		Set status = ..Post(path, text, $List(keys, 1), .body, .headers)
		Do $$$AssertEquals(status_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "202 true", "the same key again is replayed")
		Do $$$AssertEquals($Select($IsObject(body): body.%ToJSON(), 1: ""), first, "with the first answer")
		Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/operations/"_op, "and the first Location")

		Do ..Plant(uid, {"code": 404})
		Set status = ..Post(path, text, $List(keys, 2), .body, .headers)
		Set op2 = $Select($IsObject(body) && $IsObject(body.operation): body.operation.operationId, 1: "")
		Do $$$AssertEquals(status_" "_..Col(id, "state", "base")_" "_..Col(id, "productIssueUid", "base"), "202 raising "_uid, "an issue the product does not have is raised again on its uid")
		Do $$$AssertEquals(..BaseHandoffs("humidity_issue_raise", id, "queued"), 1, "by one raise hand-off")
		Do $$$AssertTrue((op2 '= "") && (op2 '= op) && ($Get(headers("LOCATION")) = ("/contrast/api/v1/operations/"_op2)), "with another fresh operation, named by Location")
		Set status = ..Post(path, text, $List(keys, 3), .body, .headers)
		Do $$$AssertEquals(status_" "_$Select($IsObject(body): body.code_" "_body.details.state, 1: ""), "409 invalid_state raising", "a second press while it is raising is refused with the decision's state")
		Do $$$AssertEquals(body.message, ..NotFailedSentence("raising"), "in the person's words")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..CleanHumidity(g, ..Col(id, "productIssueUid", "base"), keys)
	Do ..CleanHumidity(g, uid, keys)
}

// ---- The rows of the test workspace ----

/// Runs the retry's checks and writes for decision issue <var>id</var> under the workspace's lock and in one
/// transaction, as the route does, with the product's answer <var>read</var>; commits when they pass.
ClassMethod UnderLock(id As %String, evidenceRevision As %Integer, read As %DynamicObject, Output operation As %DynamicObject, Output after As %String) As %Status
{
	Set operation = "", after = ""
	Set read = ..Read(read)
	Quit:'##class(Contrast.Workspace).Lock(..#WS, .generation) $$$ERROR($$$GeneralError, "the test workspace's lock was not granted")
	Try {
		TStart
		Set sc = ##class(Contrast.Operator).RetryUnderLock(..#WS, generation, "se-1-"_..#PART_"-1", id, evidenceRevision, read, ..Cid(), .operation, .after)
		If $$$ISOK(sc) {
			TCommit
		} Else {
			TRollback 1
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(..#WS)
	Quit sc
}

/// A product's answer as <method>Contrast.Operator:RetryRead</method> gives it, from the fields <var>given</var>.
ClassMethod Read(given As %DynamicObject) As %DynamicObject
{
	Set read = {"checked": 0, "uid": "", "code": 0, "status": "", "analysis": "", "running": 0, "taskId": ""}
	Set iter = given.%GetIterator()
	While iter.%GetNext(.name, .value) { Do read.%Set(name, value) }
	Quit read
}

/// The test workspace, of kind <code>base</code>.
ClassMethod Base()
{
	Do ##class(Contrast.Test.API).MakeWorkspace(..#WS, 1, 1)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET kind = 'base' WHERE id = ?", ..#WS)
}

/// The part's open episode in <var>state</var>, evidence revision 1, in workspace <var>ws</var> at generation
/// <var>g</var>.
ClassMethod Episode(state As %String, ws As %String = {..#WS}, g As %Integer = 1, part As %String = {..#PART})
{
	Set row = ##class(Contrast.Data.ShortageEpisode).%New()
	Set row.workspaceId = ws, row.generation = g, row.id = "se-"_g_"-"_part_"-1", row.partId = part, row.state = state
	Set row.openSlot = part, row.evidenceRevision = 1, row.decisionDigest = "test", row.openedPlanId = "pl-"_g_"-1"
	Set row.openedPlanningDate = $ZDateH("2026-12-11", 3), row.openedAt = ..Utc(0)
	$$$ThrowOnError(row.%Save())
}

/// The episode's decision issue for evidence revision 1 in <var>state</var> on <var>route</var> with product uid
/// <var>uid</var> ("" for none) and the choice <var>option</var> ("" for none), with its analysis operation (failed
/// for a failed row), made the episode's current one, in workspace <var>ws</var> at generation <var>g</var>; returns
/// its id.
ClassMethod Row(state As %String, route As %String, uid As %String, option As %String = "", Output operationId As %String, ws As %String = {..#WS}, g As %Integer = 1, part As %String = {..#PART}) As %String
{
	Set cid = ..Cid(), operationId = "", id = "di-"_g_"-"_part_"-1-r1"
	Quit:'##class(Contrast.Workspace).Lock(ws) ""
	Try {
		TStart
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(ws, g, .operationId, "analysis", "decision_issue", id, "running", cid))
		If state = "failed" $$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(ws, g, .operationId, "", "", "", "failed", cid, "", "product_call_failed"))
		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = ws, row.generation = g, row.id = id, row.subjectKind = "shortage"
		Set row.episodeId = "se-"_g_"-"_part_"-1", row.evidenceRevision = 1, row.route = route, row.simulated = 0
		Set row.state = state, row.decisionDigest = "test", row.legalOptions = "A,B,C", row.rulesPick = "ask_dock"
		Set row.productIssueUid = uid, row.analysisOperationId = operationId, row.raisedAt = ..Utc(-200), row.correlationId = cid
		If option '= "" Set row.selectedOption = option, row.decidedAt = ..Utc(-100), row.decidedBy = "local", row.choiceSource = "panel"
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

/// A pending decision operation for decision issue <var>id</var> of the test workspace; returns its id.
ClassMethod DecisionOperation(id As %String) As %String
{
	Set operationId = ""
	Quit:'##class(Contrast.Workspace).Lock(..#WS) ""
	TStart
	Set sc = ##class(Contrast.Workspace).RecordOperation(..#WS, 1, .operationId, "decision", "decision_issue", id, "pending", ..Cid())
	If $$$ISOK(sc) { TCommit } Else { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(..#WS)
	Quit operationId
}

/// Sets operation <var>operationId</var> of the test workspace to <var>state</var>, as the analysis's callbacks would.
ClassMethod SetOperation(operationId As %String, state As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Operation SET state = ? WHERE workspaceId = ? AND id = ?", state, ..#WS, operationId)
}

/// Queues a hand-off of <var>kind</var> for decision issue <var>id</var> of the test workspace, as an earlier attempt
/// would have; returns its id.
ClassMethod Enqueue(kind As %String, id As %String) As %String
{
	Quit:'##class(Contrast.Workspace).Lock(..#WS) ""
	Try {
		TStart
		Set handoffId = ##class(Contrast.Handoff).Enqueue(..#WS, 1, kind, "decision_issue", id, {}, ..Cid())
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Set handoffId = ""
	}
	Do ##class(Contrast.Workspace).Unlock(..#WS)
	Quit handoffId
}

/// Plants the product's answers about issue <var>uid</var> for the retry's test point: the text
/// <code>unreachable</code> or an object (<method>Contrast.Operator:RetryRead</method>).
ClassMethod Plant(uid As %String, answer)
{
	Set ^Contrast.TestFailAt("retry_read", uid) = $Select($IsObject(answer): answer.%ToJSON(), 1: answer)
}

/// Removes what <method>TestRouteAccepted</method> writes in the base workspace at generation <var>g</var> for the
/// planted shortage, issue <var>uid</var> and the request <var>keys</var>; returns how many rows it found.
ClassMethod CleanBase(g As %Integer, uid As %String, keys As %List) As %Integer
{
	Set id = "di-"_g_"-"_..#BASEPART_"-1-r1", episodeId = "se-"_g_"-"_..#BASEPART_"-1", found = 0
	Set deletes = $ListBuild(
		$ListBuild("DELETE FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = ?", id),
		$ListBuild("DELETE FROM Contrast_Data.ShortageEpisode WHERE workspaceId = 'base' AND id = ?", episodeId),
		$ListBuild("DELETE FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND objectId = ?", id),
		$ListBuild("DELETE FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND objectId IN (?, ?)", id, uid),
		$ListBuild("DELETE FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND objectId IN (?, ?, ?)", id, episodeId, uid))
	For i = 1:1:$ListLength(keys) {
		Set deletes = deletes_$ListBuild($ListBuild("DELETE FROM Contrast_Data.RequestKey WHERE workspaceId = 'base' AND ""key"" = ?", $List(keys, i)))
	}
	For i = 1:1:$ListLength(deletes) {
		Set one = $List(deletes, i), sql = $List(one, 1), args = $ListLength(one) - 1
		For n = 1:1:args { Set args(n) = $List(one, n + 1) }
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
		If rs.%SQLCODE = 0 Set found = found + rs.%ROWCOUNT
	}
	Kill ^Contrast.TestFailAt("retry_read", uid)
	Quit found
}

/// The base workspace's generation, which the humidity decisions planted there take.
ClassMethod BaseGeneration() As %Integer
{
	Set base = ##class(Contrast.Data.Workspace).KeyIdxOpen("base", 0)
	Quit $Select($IsObject(base): base.generation, 1: 0)
}

/// The id of the humidity decision the tests plant in the base workspace at generation <var>g</var>, for a damp spell
/// that never happened.
ClassMethod HumidityId(g As %Integer) As %String
{
	Quit "dh-"_g_"-ex-fixture-"_..#SPELL
}

/// Plants the humidity decision of the base workspace at generation <var>g</var> in <var>state</var> on
/// <var>route</var> with product uid <var>uid</var> ("" for none) and the choice <var>option</var> ("" for none), with
/// its analysis operation (failed for a failed decision).
ClassMethod HumidityRow(g As %Integer, state As %String, route As %String, uid As %String, option As %String = "", Output operationId As %String)
{
	Set cid = ..Cid(), operationId = "", id = ..HumidityId(g)
	Quit:'##class(Contrast.Workspace).Lock("base")
	Try {
		TStart
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation("base", g, .operationId, "analysis", "decision_issue", id, "running", cid))
		If state = "failed" $$$ThrowOnError(##class(Contrast.Workspace).RecordOperation("base", g, .operationId, "", "", "", "failed", cid, "", "product_call_failed"))
		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = "base", row.generation = g, row.id = id, row.subjectKind = "humidity"
		Set row.episodeId = "ex-fixture-"_..#SPELL, row.evidenceRevision = 1, row.route = route, row.simulated = 0
		Set row.state = state, row.decisionDigest = "test", row.legalOptions = "A,B", row.rulesPick = "inspect"
		Set row.productIssueUid = uid, row.analysisOperationId = operationId, row.raisedAt = ..Utc(-200), row.correlationId = cid
		If option '= "" Set row.selectedOption = option, row.decidedAt = ..Utc(-100), row.decidedBy = "local", row.choiceSource = "panel"
		$$$ThrowOnError(row.%Save())
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock("base")
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock("base")
}

/// Sets <var>column</var> of the planted humidity decision <var>id</var> to <var>value</var> ("" for none).
ClassMethod SetHumidity(id As %String, column As %String, value As %String)
{
	If value = "" {
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET "_column_" = NULL WHERE workspaceId = 'base' AND id = ?", id)
	} Else {
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET "_column_" = ? WHERE workspaceId = 'base' AND id = ?", value, id)
	}
}

/// Runs the retry's checks and writes for the humidity decision <var>id</var> under the base workspace's lock and in
/// one transaction, as the humidity route does, with the product's answer <var>read</var>; commits when they pass.
ClassMethod HumidityUnderLock(id As %String, evidenceRevision As %Integer, read As %DynamicObject, Output operation As %DynamicObject, Output after As %String) As %Status
{
	Set operation = "", after = ""
	Set read = ..Read(read)
	Quit:'##class(Contrast.Workspace).Lock("base", .generation) $$$ERROR($$$GeneralError, "the base workspace's lock was not granted")
	Try {
		TStart
		Set sc = ##class(Contrast.Operator).RetryUnderLock("base", generation, "", id, evidenceRevision, read, ..Cid(), .operation, .after)
		If $$$ISOK(sc) {
			TCommit
		} Else {
			TRollback 1
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock("base")
	Quit sc
}

/// The rows of the base workspace about the planted humidity decision and issue <var>uid</var>, as one figure per
/// table, with the decision's state and uid, to compare before and after.
ClassMethod HumidityWrites(g As %Integer, uid As %String) As %String
{
	Set id = ..HumidityId(g), out = ""
	For table = "Handoff", "AuditEvent", "Operation" {
		Set out = out_..Count("SELECT COUNT(*) FROM Contrast_Data."_table_" WHERE workspaceId = 'base' AND objectId IN (?, ?)", id, uid)_" "
	}
	Quit out_..Col(id, "state", "base")_" "_..Col(id, "productIssueUid", "base")
}

/// How many hand-offs of <var>kind</var> of the base workspace name decision issue <var>id</var>, in <var>state</var>
/// when given.
ClassMethod BaseHandoffs(kind As %String, id As %String, state As %String = "") As %Integer
{
	If state '= "" Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = ? AND objectType = 'decision_issue' AND objectId = ? AND state = ?", kind, id, state)
	Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = ? AND objectType = 'decision_issue' AND objectId = ?", kind, id)
}

/// Removes what the humidity tests write in the base workspace at generation <var>g</var> for the planted decision,
/// issue <var>uid</var> and the request <var>keys</var>; returns how many rows it found.
ClassMethod CleanHumidity(g As %Integer, uid As %String, keys As %List = "") As %Integer
{
	Set id = ..HumidityId(g), found = 0
	Set deletes = $ListBuild(
		$ListBuild("DELETE FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = ?", id),
		$ListBuild("DELETE FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND objectId = ?", id),
		$ListBuild("DELETE FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND objectId IN (?, ?)", id, uid),
		$ListBuild("DELETE FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND objectId IN (?, ?)", id, uid))
	For i = 1:1:$ListLength(keys) {
		Set deletes = deletes_$ListBuild($ListBuild("DELETE FROM Contrast_Data.RequestKey WHERE workspaceId = 'base' AND ""key"" = ?", $List(keys, i)))
	}
	For i = 1:1:$ListLength(deletes) {
		Set one = $List(deletes, i), sql = $List(one, 1), args = $ListLength(one) - 1
		For n = 1:1:args { Set args(n) = $List(one, n + 1) }
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
		If rs.%SQLCODE = 0 Set found = found + rs.%ROWCOUNT
	}
	If uid '= "" Kill ^Contrast.TestFailAt("retry_read", uid)
	Quit found
}

/// The sentence a retry is refused with for a decision in <var>state</var>, which has not failed.
ClassMethod NotFailedSentence(state As %String) As %String
{
	If (state = "raising") || (state = "analysing") Quit "This decision is being raised and analysed already, so it is not tried again."
	If state = "awaiting_decision" Quit "Supply Chain Orchestrator's decision task is ready, so there is nothing to try again."
	If (state = "deciding") || (state = "decided") Quit "This decision has been made, so there is nothing to try again."
	Quit "Only a decision that failed can be tried again."
}

/// Removes the test workspace and every row written for it.
ClassMethod Clean()
{
	For table = "Handoff", "AuditEvent", "DecisionIssue", "Operation", "ShortageEpisode", "ShortageState" { Do ##class(Contrast.Test.API).Delete(table, ..#WS) }
	Do ##class(Contrast.Test.API).RemoveWorkspace(..#WS)
	Kill ^Contrast.Seq(..#WS)
	Set uid = "" For { Set uid = $Order(^Contrast.TestFailAt("retry_read", uid)) Quit:uid=""  If $Extract(uid, 1, 17) = "CONTRAST-TEST-RT-" Kill ^Contrast.TestFailAt("retry_read", uid) }
}

// ---- Reading what happened ----

/// A column of decision issue <var>id</var>, read by SQL.
ClassMethod Col(id As %String, column As %String, ws As %String = {..#WS}) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT "_column_" FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

ClassMethod OperationState(operationId As %String, ws As %String = {..#WS}) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ws, operationId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The sentence operation <var>operationId</var> of the test workspace is read with, as the operation's route sends it.
ClassMethod Message(operationId As %String) As %String
{
	Set view = ##class(Contrast.Shortage).OperationView(..#WS, operationId)
	Quit $Select($IsObject(view) && $IsObject(view.error): view.error.message, 1: "")
}

/// How many hand-offs of <var>kind</var> name decision issue <var>id</var>, in <var>state</var> when given.
ClassMethod Handoffs(kind As %String, id As %String, state As %String = "") As %Integer
{
	If state '= "" Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = ? AND objectType = 'decision_issue' AND objectId = ? AND state = ?", ..#WS, kind, id, state)
	Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = ? AND objectType = 'decision_issue' AND objectId = ?", ..#WS, kind, id)
}

/// The state of hand-off <var>handoffId</var> of the test workspace.
ClassMethod HandoffState(handoffId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ..#WS, handoffId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// How many hand-offs close the product's issue <var>uid</var>.
ClassMethod Cancels(uid As %String) As %Integer
{
	Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_task_cancel' AND objectType = 'product_issue' AND objectId = ?", ..#WS, uid)
}

ClassMethod Audited(type As %String, id As %String) As %Integer
{
	Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ? AND objectId = ?", ..#WS, type, id)
}

/// The detail of the newest audit row of <var>type</var> about <var>id</var>.
ClassMethod AuditDetail(type As %String, id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ? AND objectId = ? ORDER BY seq DESC", ..#WS, type, id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The test workspace's rows of the tables a retry writes, as one figure per table, to compare before and after.
ClassMethod Writes() As %String
{
	Set out = ""
	For table = "Handoff", "AuditEvent", "Operation" { Set out = out_##class(Contrast.Test.API).Count(table, ..#WS)_" " }
	Quit out_..Col("di-1-"_..#PART_"-1-r1", "state")_" "_..Col("di-1-"_..#PART_"-1-r1", "productIssueUid")
}

ClassMethod Count(sql As %String, args...) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

/// Sends a retry through the web gateway with body <var>text</var> and key <var>key</var> ("" for none); returns the
/// HTTP status, the parsed body and the headers, upper case.
ClassMethod Post(path As %String, text As %String, key As %String, Output body As %DynamicObject, Output headers) As %Integer
{
	Quit ..Send("POST", path, text, key, .body, .headers)
}

/// Sends a request of <var>method</var> through the web gateway, as <method>Post</method>.
ClassMethod Send(method As %String, path As %String, text As %String, key As %String, Output body As %DynamicObject, Output headers) As %Integer
{
	Kill headers
	Set body = ""
	Set base = ##class(Contrast.Test.Health).Base()
	Set request = ##class(%Net.HttpRequest).%New()
	Set hostport = $Piece(base, "/", 3)
	Set request.Server = $Piece(hostport, ":", 1)
	If $Piece(hostport, ":", 2) '= "" Set request.Port = $Piece(hostport, ":", 2)
	Set request.Timeout = 30, request.ContentType = "application/json"
	Do request.SetHeader("X-Contrast-Request", "1")
	If key '= "" Do request.SetHeader("Idempotency-Key", key)
	If text '= "" Do request.EntityBody.Write(text)
	Set sc = request.Send(method, "/"_$Piece(base, "/", 4, *)_path)
	If $$$ISERR(sc) Quit 0
	Set response = request.HttpResponse
	Set name = "" For { Set name = response.GetNextHeader(name) Quit:name=""  Set headers($ZConvert(name, "U")) = response.GetHeader(name) }
	Set out = ""
	If $IsObject(response.Data) {
		While 'response.Data.AtEnd { Set out = out_response.Data.Read(32000) }
	} Else {
		Set out = response.Data
	}
	Set body = ##class(Contrast.Test.API).Parse($ZConvert(out, "I", "UTF8"))
	Quit response.StatusCode
}

/// A fresh uid for an issue the test names.
ClassMethod Uid() As %String
{
	Quit "CONTRAST-TEST-RT-"_$ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(6)), "U")
}

ClassMethod Cid() As %String
{
	Quit "c-retry-test-"_$ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(8)), "L")
}

/// UTC now moved on by <var>seconds</var>, as a timestamp.
ClassMethod Utc(seconds As %Integer) As %String
{
	Set h = $ZTimeStamp, total = $Piece(h, ",", 2) \ 1 + seconds
	Quit $ZDateTime(($Piece(h, ",") + (total \ 86400))_","_(total # 86400), 3, 1, 0)
}

}
