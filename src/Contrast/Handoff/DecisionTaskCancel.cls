/// The hand-off that closes a product issue Contrast no longer wants, and ends any task the product leaves open on it.
/// <p>Its object is a decision issue of ours (a decision issue superseded or cancelled, or a reset's humidity decision
/// issue decided with <code>inspect</code>), or a product issue with no row of ours, named by its uid. A decision issue
/// with no product issue has nothing to close, and the run is done with no call.</p>
/// <p>One run reads the issue first. An issue that does not read <code>closed</code> is closed with
/// <code>closeissue</code> and the note the hand-off carries, followed by its correlation id, so the product cancels
/// its decision task and the analysis process waiting on it ends. An issue that reads <code>closed</code>, or that the
/// product no longer holds, with its decision task still open has that task ended, which answers
/// <code>Cancelled</code> to the process: the task is the one the issue's latest analysis names, else, for a decision
/// issue, the open decision task with the issue's exact subject. This is the one place Contrast completes a decision
/// task, and only once the issue reads <code>closed</code> or is gone. For a humidity decision issue decided with
/// <code>inspect</code>, its open inspection task is withdrawn. The run is done once the issue reads
/// <code>closed</code> (or is gone) and no such task is left open, so a second run finds the work done and changes
/// nothing.</p>
/// <p>While the product's analysis of the issue is starting, a close answers 400 "in progress": "not yet". While the
/// analysis runs, a call on the issue answers 500 with the error of the product's <code>GetIssueById</code>: "not yet"
/// too. The run keeps no clock of its own: how long "not yet" may last is the worker's to judge, from the hand-off's
/// first "not yet". Any other 500 fails the attempt from the first, the bare 500 with no message among them (a
/// gateway's error page or an empty answer names no running analysis).</p>
/// <p>No lock and no transaction is held during a product call. The check that the work is still wanted runs before
/// each product call and before the record: a cancel is wanted whatever its generation while its workspace is active
/// or expired, so it goes on after a reset or an expiry ends its generation. Once the work is done, the issue's
/// status, resolution type and time of close, as the product
/// holds them (its last-updated time when it gives no time of close), are kept on our decision issue (<method>Contrast.Shortage.RecordCancelResult</method>), and nothing else
/// of the row changes; a product issue with no row of ours, or one the product no longer holds, records nothing. The
/// worker records the hand-off delivered.</p>
Class Contrast.Handoff.DecisionTaskCancel [ Abstract ]
{

/// The note the issue is closed with when the hand-off carries none.
Parameter DEFAULTNOTE = "Contrast: no longer needed";

/// The most decision tasks one run ends on one subject.
Parameter MAXTASKS = 3;

/// Runs the hand-off <var>handoff</var>. Answers <code>done</code>, <code>not_yet</code>, <code>failed</code> (with
/// <var>message</var> saying why in one sentence) or <code>cancelled</code> when its workspace is gone or neither
/// active nor expired (an ended generation alone does not stop a cancel).
/// <var>productRef</var> is the product issue's uid, also when the product no longer holds it, and <code>""</code>
/// when there is none. Once the issue is closed, or gone, the mark of the product's status step started for it
/// (<method>Contrast.Handoff.DecisionComplete.CheckAnalyses</method>) is removed too: no decision follows on that
/// issue to remove it.
ClassMethod Run(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String
{
	Set answer = ..Attempt(handoff, .productRef, .message)
	If (answer = "done") && (productRef '= "") Kill ^Contrast.StepStarted(productRef)
	Quit answer
}

/// One attempt of <method>Run</method>, with the same answers.
ClassMethod Attempt(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String [ Private ]
{
	Set productRef = "", message = ""
	Set ws = handoff.workspaceId, subject = "", inspect = 0

	// 1. The product issue: the decision issue's own, or the one the hand-off names.
	If handoff.objectType = "decision_issue" {
		Set row = ##class(Contrast.Handoff.DecisionIssueRaise).Fresh(##class(Contrast.Data.DecisionIssue).KeyIdxOpen(ws, handoff.objectId, 0))
		// A decision issue that is not there, or never had a product issue, leaves nothing to close.
		If '$IsObject(row) Quit "done"
		Set uid = row.productIssueUid, subject = ws_"/"_row.id
		Set inspect = (row.subjectKind = "humidity") && (row.state = "decided") && (row.selectedOption = "inspect")
	} ElseIf handoff.objectType = "product_issue" {
		Set uid = handoff.objectId
	} Else {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("A cancel of a decision task cannot act on an object of type "_handoff.objectType)
		Quit "failed"
	}
	If uid = "" Quit "done"
	Set productRef = uid

	// The issue as the product holds it now; an issue it no longer holds is read as closed.
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set answer = ..Read(handoff, uid, .issue, .message)
	If answer '= "" Quit answer
	Quit ..Settle(handoff, uid, subject, inspect, issue, .message)
}

/// Steps 2 to 5 of a run, after its read of issue <var>uid</var>: <var>issue</var> is the issue as read, or
/// <code>""</code> when the product no longer holds it. <var>subject</var> is the decision issue's task subject
/// (<code>""</code> for a product issue with no row of ours), and <var>inspect</var> is 1 when its inspection task is
/// to be withdrawn. Answers as <method>Run</method> does. An issue closed by someone else between the read and the
/// close answers the close with 400 "already closed", and the run goes on to its tasks.
ClassMethod Settle(handoff As Contrast.Data.Handoff, uid As %String, subject As %String, inspect As %Boolean, issue As %DynamicObject, Output message As %String) As %String
{
	Set message = ""

	// 2. An issue that does not read closed is closed with our note, then read again.
	If $IsObject(issue) && (issue.status '= "closed") {
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Set sc = ##class(Contrast.Product.Issues).Close(uid, ..Note(handoff), handoff.correlationId, .code, .text)
		If $$$ISERR(sc) {
			Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product did not answer the close of issue "_uid_" ("_text_")")
			Quit "failed"
		}
		// A 400 "already closed" means the issue was closed since the read: what is left is the task.
		If (code '= 200) && '((code = 400) && (text [ "already closed")) {
			Quit ..Refusal(code, text, "the close of issue "_uid, .message)
		}
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Set answer = ..Read(handoff, uid, .issue, .message)
		If answer '= "" Quit answer
		If $IsObject(issue) && (issue.status '= "closed") {
			Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product accepted the close of issue "_uid_", which still reads "_issue.status)
			Quit "failed"
		}
	}

	// 3. A decision task left open on the closed issue is ended: the one its latest analysis names, else, for a
	// decision issue, the open decision task with its exact subject.
	Set named = ""
	If $IsObject(issue) && $IsObject(issue.latestAnalysis) Set named = issue.latestAnalysis.workflowId
	For n = 1:1:..#MAXTASKS {
		Set task = $Select(..TaskOpen(named): named, subject '= "": ##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision"), 1: "")
		Quit:task=""
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Return "cancelled"
		Set sc = ##class(Contrast.Product.Workflow).EndTask(task)
		If $$$ISERR(sc) {
			Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Issue "_uid_" reads closed, and its open task "_task_" was not ended ("_##class(Contrast.Handoff.DecisionIssueRaise).ErrorText(sc)_")")
			Return "failed"
		}
	}

	// 4. A reset's humidity decision issue decided with inspect: its open inspection task is withdrawn.
	If inspect {
		Set task = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection")
		If task '= "" {
			If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
			Set sc = ##class(Contrast.Product.Workflow).Cancel(task)
			If $$$ISERR(sc) {
				Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The inspection task "_task_" of decision issue "_handoff.objectId_" was not withdrawn ("_##class(Contrast.Handoff.DecisionIssueRaise).ErrorText(sc)_")")
				Quit "failed"
			}
		}
	}

	// 5. Done: no task this run ends or withdraws is left open.
	Set left = $Select(..TaskOpen(named): named, 1: "")
	If (left = "") && (subject '= "") Set left = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision")
	If (left = "") && inspect Set left = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection")
	If left '= "" {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Issue "_uid_" reads closed, and task "_left_" about it is still open")
		Quit "failed"
	}

	// What the product holds now is kept on our row: its status, resolution type and time of close. The product gives
	// an issue it closed on a cancel no closing time of its own, so its last-updated time stands for it.
	If '$IsObject(issue) Quit "done"
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set closedAt = issue.%Get("closedAt")
	If closedAt = "" Set closedAt = issue.%Get("lastUpdatedTime")
	Set sc = ##class(Contrast.Shortage).RecordCancelResult(handoff, issue.status, issue.resolutionType, closedAt, .outcome)
	If $$$ISERR(sc) {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Issue "_uid_" reads closed, but its close was not recorded on our decision issue ("_##class(Contrast.Handoff.DecisionIssueRaise).ErrorText(sc)_")")
		Quit "failed"
	}
	If outcome = "busy" {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Issue "_uid_" reads closed, and its close is recorded on our decision issue once its workspace is free")
		Quit "not_yet"
	}
	If outcome = "ended" Quit "cancelled"
	Quit "done"
}

/// The run's answer to a product answer with HTTP status <var>code</var> and text <var>text</var> that is not a
/// success, with <var>message</var> naming <var>what</var> was asked: <code>not_yet</code> for a 400 "in progress"
/// while the product's analysis of the issue is starting, and for the product's 500 of a running analysis, which is
/// read only from the error that names <code>GetIssueById</code>; <code>failed</code> with the product's message for
/// any other answer, a bare 500 included.
ClassMethod Refusal(code As %Integer, text As %String, what As %String, Output message As %String) As %String
{
	Set message = ""
	If (code = 400) && (text [ "in progress") {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product's analysis is still starting, so it refused "_what_" for now ("_text_")")
		Quit "not_yet"
	}
	If (text [ "GetIssueById") && ##class(Contrast.Handoff.DecisionIssueRaise).AnalysisRunning(code, text) {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product's analysis is still running, so it could not answer "_what_" yet ("_text_")")
		Quit "not_yet"
	}
	Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product refused "_what_" ("_text_")")
	Quit "failed"
}

/// Reads issue <var>uid</var>. Answers "" with <var>issue</var> on a 200, and "" with <var>issue</var> empty when the
/// product holds no such issue (404: it was deleted, or never raised); otherwise the run's answer with
/// <var>message</var>.
ClassMethod Read(handoff As Contrast.Data.Handoff, uid As %String, Output issue As %DynamicObject, Output message As %String) As %String [ Private ]
{
	Set issue = "", message = ""
	Set sc = ##class(Contrast.Product.Issues).Read(uid, handoff.correlationId, .code, .text, .issue)
	If $$$ISERR(sc) {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product did not answer the read of issue "_uid_" ("_text_")")
		Quit "failed"
	}
	If code = 200 Quit ""
	If code = 404 Set issue = "" Quit ""
	Quit ..Refusal(code, text, "the read of issue "_uid, .message)
}

/// The note the hand-off carries in its payload (<code>{"note": ...}</code>), or <parameter>DEFAULTNOTE</parameter>.
ClassMethod Note(handoff As Contrast.Data.Handoff) As %String [ Private ]
{
	Set note = ""
	Try {
		Set note = {}.%FromJSON(handoff.payload).%Get("note")
	} Catch {
		Set note = ""
	}
	If $IsObject(note) || ($ZStrip(note, "<>W") = "") Set note = ..#DEFAULTNOTE
	Quit note
}

/// 1 while the workflow task <var>taskId</var> exists and is not complete.
ClassMethod TaskOpen(taskId As %String) As %Boolean [ Private ]
{
	If taskId = "" Quit 0
	Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(taskId, 0)
	Quit $IsObject(task) && 'task.%TaskStatus.IsComplete
}

}
