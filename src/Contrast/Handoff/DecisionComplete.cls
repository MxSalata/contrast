/// The hand-off that sends the choice on a decision issue (of a shortage, or of a damp spell) to the product, and
/// records the decision once the product confirms it.
/// <p>One run reads the issue first, so a choice already sent is never sent again. Only an issue that reads exactly
/// <code>workflow</code> gets <code>completeissueworkflow</code> with the option's letter; while the product records
/// a choice (<code>workflow action triggered</code> or <code>workflow action success</code>) nothing is sent and the
/// run answers <code>not_yet</code>. A choice made in the product's own worklist is not sent: the issue is closed with
/// <code>closeissue</code> instead, a second time after the product's first refusal. Just before the choice is sent,
/// the issue's decision task is assigned to the workflow user <parameter>DECIDER</parameter>, so the product records
/// on the task who answered it; a task that cannot be assigned is logged and the choice is sent all the same. The run answers
/// <code>done</code> once the issue reads <code>closed</code> with our choice and the decision issue is recorded
/// <code>decided</code>. An issue the product closed some other way keeps the choice in our tables only: a
/// <code>decision_task_cancel</code> is written for any task left open, and the run fails.</p>
/// <p>A read of the issue takes the raise's rule for the product's 500 (<method>Contrast.Handoff.DecisionIssueRaise.ReadAnswer</method>):
/// only the 500 of a running analysis is "not yet". The product moves an analysis whose task is open from
/// <code>running custom bp</code> to <code>workflow</code> only in its once-a-minute task, so on that 500 the run
/// starts the product's own status step of that task (<method>CheckAnalyses</method>) and reads the issue again,
/// rather than wait for the next full minute. It does so at most once for an issue: the mark
/// <code>^Contrast.StepStarted(uid)</code> is set just before the step is started and kept while the hand-off lives,
/// and any later refused read of the same issue waits as the run did before. The mark is removed when this hand-off's
/// run ends with any answer but <code>not_yet</code>, and with every other <code>^Contrast</code> global at uninstall;
/// a row that the worker fails by its deadline without a run keeps it, which only makes a later hand-off for the same
/// issue wait as before, until the cancel that closes the issue removes it. The step is never started inside a transaction or while this process holds a lock of ours,
/// and one that is missing or fails changes nothing else: the run waits as before. The raise of a decision issue
/// starts the same step on the same terms when its own read is refused once the task is open
/// (<method>Contrast.Handoff.DecisionIssueRaise.StepRead</method>), under the same mark: a step the raise started is
/// not started again here, and its mark goes when this hand-off ends.</p>
/// <p>The product's minute task starts at each full minute and runs that same step a little under a second later
/// (it was seen done 0.7 to 1.0 seconds past the minute, the step itself taking about 0.2 seconds). So that our run
/// and the product's never run the step at the same moment, the run does not start it from
/// <parameter>WINDOWBEFORE</parameter> seconds before a full minute until <parameter>WINDOWAFTER</parameter> seconds
/// after it, by the instance's clock: a read in that window does what it did before, nothing is sent, and the next
/// run reads again, by when the product's own run has moved the analysis. A build of the product without the step
/// (its class or its <code>OnTask</code> method missing) is met the same way, always, and said once in the log of
/// the process that meets it.</p>
/// <p>The decision's deadline is the worker's: a row not delivered within 60 seconds of its first attempt fails, and
/// the decision issue with it, unless the product has already confirmed the choice
/// (<method>Contrast.BS.HandoffWorker:DecisionSpared</method>). No lock
/// and no transaction is held during a product call.</p>
Class Contrast.Handoff.DecisionComplete [ Abstract ]
{

/// The workflow user Contrast answers decision tasks for, whom the product records on the task it completes.
Parameter DECIDER = "contrast_sam";

/// The note of a choice made in the product's worklist, when Contrast closes its issue.
Parameter WORKLISTNOTE = "Contrast: decided in the worklist";

/// The note of the cancel written for an issue the product closed without our choice.
Parameter CANCELNOTE = "Contrast: closed by the product";

/// The product's status step for issue analyses, the one its once-a-minute task runs.
Parameter STEPCLASS = "SC.Core.Tasks.CheckIssueAnalysisStatus";

/// Seconds before each full minute from which the run does not start the product's step itself.
Parameter WINDOWBEFORE = 3;

/// Seconds after each full minute until which the run does not start the product's step itself.
Parameter WINDOWAFTER = 5;

/// Runs the hand-off <var>handoff</var>, whose object is a shortage decision issue in <code>deciding</code>.
/// Answers <code>done</code>, <code>not_yet</code>, <code>failed</code> (with <var>message</var> saying why in one
/// sentence) or <code>cancelled</code> when the hand-off's generation has ended. <var>productRef</var> is the
/// product issue's uid.
ClassMethod Run(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String
{
	Set answer = ..Attempt(handoff, .productRef, .message)
	// Once the hand-off ends, the mark of the status step started for its issue goes with it, and so does the mark
	// that the product has confirmed the choice.
	If (answer '= "not_yet") && (productRef '= "") Do ..Unmark(handoff, productRef)
	If answer '= "not_yet" Kill ^Contrast.DecisionConfirmed(handoff.workspaceId, handoff.id), ^Contrast.HandoffWorker("spared", handoff.%Id())
	Quit answer
}

/// Removes the mark of the status step started for issue <var>uid</var> when this hand-off set it, or when the raise of
/// the same decision issue set it and has ended: the raise that links its issue leaves its mark to the decision's
/// completion. A mark of any other hand-off stays.
ClassMethod Unmark(handoff As Contrast.Data.Handoff, uid As %String) [ Private ]
{
	Set mark = $Get(^Contrast.StepStarted(uid))
	If mark = "" Quit
	If mark '= ..Mark(handoff) {
		Set by = ##class(Contrast.Data.Handoff).KeyIdxOpen($ListGet(mark, 1), $ListGet(mark, 2), 0)
		If '$IsObject(by) || ($ListGet(mark, 3) '= by.createdAt) || (by.objectId '= handoff.objectId) Quit
		If (",decision_issue_raise,humidity_issue_raise," '[ (","_by.kind_",")) || (",queued,running," [ (","_by.state_",")) Quit
	}
	Kill ^Contrast.StepStarted(uid)
}

/// One attempt of <method>Run</method>, with the same answers.
ClassMethod Attempt(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String [ Private ]
{
	Set productRef = "", message = ""
	Set ws = handoff.workspaceId, id = handoff.objectId, cid = handoff.correlationId
	Set row = ##class(Contrast.Handoff.DecisionIssueRaise).Fresh(##class(Contrast.Data.DecisionIssue).KeyIdxOpen(ws, id, 0))
	If '$IsObject(row) {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("There is no decision issue "_id_" in workspace "_ws_" whose choice could be sent")
		Quit "failed"
	}
	Set uid = row.productIssueUid, productRef = uid
	// A second run finds the work done; a row superseded or cancelled since has nothing left to send.
	If (row.state = "decided") || (row.state = "superseded") || (row.state = "cancelled") Quit "done"
	If row.state '= "deciding" {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Decision issue "_id_" reads "_row.state_", not deciding, so no choice was sent")
		Quit "failed"
	}
	If uid = "" {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Decision issue "_id_" has no product issue to send the choice to")
		Quit "failed"
	}
	Set worklist = (row.choiceSource = "product_worklist")
	Set humidity = (row.subjectKind = "humidity")
	Set letter = $Select(humidity: ##class(Contrast.Weather.Callbacks).Letter(row.selectedOption), 1: ##class(Contrast.Evidence).Letter(row.selectedOption))
	If 'worklist && (letter = "") {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Decision issue "_id_" holds no option to send")
		Quit "failed"
	}

	// 1. The issue as the product holds it now.
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set answer = ..Read(handoff, uid, cid, .issue, .message)
	If answer '= "" Quit answer

	// 2. Only an issue in workflow gets the choice; a worklist choice closes the issue instead.
	If issue.status = "workflow" {
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		If worklist {
			Set sc = ##class(Contrast.Product.Issues).Close(uid, ..#WORKLISTNOTE, cid, .code, .text)
			// The product refuses the first close of an issue whose task was answered in its worklist; the second closes it.
			If $$$ISOK(sc) && (code = 400) {
				If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
				Set sc = ##class(Contrast.Product.Issues).Close(uid, ..#WORKLISTNOTE, cid, .code, .text)
			}
			Set what = "the close of issue "_uid
		} Else {
			Set comment = $Select(row.comment '= "": row.comment, 1: ..Note(row.selectedOption))
			Do ..AssignTask(row, cid)
			Set sc = ##class(Contrast.Product.Issues).CompleteWorkflow(uid, letter, comment, cid, .code, .text)
			Set what = "the choice "_letter_" on issue "_uid
		}
		If $$$ISERR(sc) Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product did not answer "_what_" ("_text_")") Quit "failed"
		// A 400 after a choice already made sends nothing more: the read below tells what the issue holds.
		If ((code < 200) || (code > 299)) && (code '= 400) {
			Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product refused "_what_" ("_text_")")
			Quit "failed"
		}
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Set answer = ..Read(handoff, uid, cid, .issue, .message)
		If answer '= "" Quit answer
	}

	// 3. Closed with our choice: the decision is recorded.
	Set status = issue.status, resolution = issue.resolutionType, taken = ..ActionTaken(issue)
	If status = "closed" {
		Set confirmed = $Select(worklist: (resolution = "bpl") || (resolution = "manual"), 1: (resolution = "bpl") && (taken = letter))
		If confirmed {
			If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
			// A humidity decision issue records its decision through the humidity callbacks.
			Set sc = $ClassMethod($Select(humidity: "Contrast.Weather.Callbacks", 1: "Contrast.Shortage"), "RecordDecided", ws, id, status, resolution, taken, cid, .outcome)
			If $$$ISERR(sc) Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Decision issue "_id_" was not recorded as decided ("_##class(Contrast.Handoff.DecisionIssueRaise).ErrorText(sc)_")") Quit "failed"
			Set answer = $Case(outcome, "recorded": "done", "already": "done", "final": "done", "ended": "cancelled", : "not_yet")
			// The product holds the choice but the workspace was busy: the deadline spares this row until it is recorded.
			If answer = "not_yet" {
				Set ^Contrast.DecisionConfirmed(handoff.workspaceId, handoff.id) = handoff.createdAt
				Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Issue "_uid_" is closed with the choice "_letter_", and the workspace was busy when it was to be recorded")
			}
			Quit answer
		}
		// 4. Closed some other way: the choice stays in our tables, and a task left open is ended.
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Set answer = ..CancelTask(row, cid)
		If answer = "failed" Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product closed issue "_uid_" without our choice, and the cancel of its open task was not written")
		If answer '= "" Quit answer
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product closed issue "_uid_" as "_$Select(resolution '= "": resolution, 1: "closed")_" without the choice "_$Select(worklist: "made in its worklist", 1: letter)_", which stays in Contrast only")
		Quit "failed"
	}

	// The product is still recording the choice, or its task is not built yet: nothing is sent, the next run reads again.
	Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Issue "_uid_" reads "_status_", not yet closed with the choice")
	Quit "not_yet"
}

/// Reads issue <var>uid</var>. Answers "" with <var>issue</var> on a 200; otherwise the run's answer, with
/// <var>message</var>: <code>not_yet</code> on the 500 of a running analysis, <code>failed</code> when no answer came
/// or the product answered anything else.
ClassMethod Read(handoff As Contrast.Data.Handoff, uid As %String, correlationId As %String, Output issue As %DynamicObject, Output message As %String) As %String [ Private ]
{
	Set issue = "", message = ""
	Set sc = ##class(Contrast.Product.Issues).Read(uid, correlationId, .code, .text, .issue)
	If $$$ISERR(sc) {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product did not answer the read of issue "_uid_" ("_text_")")
		Quit "failed"
	}
	// While the product's analysis of the issue runs, a read answers 500 until the product's once-a-minute task moves
	// it to workflow. Its status step runs now instead, at most once for the issue, and the issue is read again; not
	// in the seconds around the full minute, inside a transaction or under a lock of ours, nor when the product lacks
	// the step. Still running, nothing is sent, and the next run reads again within the decision's deadline. Any other
	// 500 fails the attempt.
	If ##class(Contrast.Handoff.DecisionIssueRaise).AnalysisRunning(code, text) && ..CheckAnalyses(handoff, uid, correlationId) {
		Set sc = ##class(Contrast.Product.Issues).Read(uid, correlationId, .code, .text, .issue)
		If $$$ISERR(sc) {
			Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product did not answer the read of issue "_uid_" ("_text_")")
			Quit "failed"
		}
	}
	Quit ##class(Contrast.Handoff.DecisionIssueRaise).ReadAnswer(code, text, uid, .message)
}

/// Runs the product's own status step for issue analyses, the one its once-a-minute task runs
/// (<parameter>STEPCLASS</parameter>), which records an analysis whose decision task is open as
/// <code>workflow</code>, for the refused read of issue <var>uid</var> by <var>handoff</var> (this one, or a raise).
/// Returns 1 when the step answered OK, and 0
/// without starting it when the step is missing from the product's build, when it was started once already for this
/// issue, when the clock is in the window around the full minute (<method>NearMinute</method>), or when this process
/// is inside a transaction or holds a lock of ours. A step that fails or throws changes nothing of ours: it is logged
/// as a warning and the product's own minute does the same work later.
ClassMethod CheckAnalyses(handoff As Contrast.Data.Handoff, uid As %String, correlationId As %String) As %Boolean
{
	Set class = ..StepClass()
	If '##class(%Dictionary.CompiledMethod).%ExistsId(class_"||OnTask") {
		If '$Data(^||Contrast.ProductStepMissing(class)) {
			Set ^||Contrast.ProductStepMissing(class) = ""
			Do ##class(Contrast.Log).Write("warn", "product_step", "the product has no "_class_".OnTask, so a decision waits for the product's own minute task", correlationId)
		}
		Quit 0
	}
	// At most once for an issue: a later refused read of it waits for the product's minute, as before. The step's lines
	// name the issue, since the raises of one day's review share a correlation id.
	If $Data(^Contrast.StepStarted(uid)) Quit 0
	If ..NearMinute() {
		Do ##class(Contrast.Log).Write("info", "product_step", "not started: within "_..#WINDOWBEFORE_" seconds before or "_..#WINDOWAFTER_" seconds after the full minute, when the product's own task runs it (issue "_uid_")", correlationId)
		Quit 0
	}
	If $TLevel > 0 {
		Do ##class(Contrast.Log).Write("warn", "product_step", "not started: inside a transaction ($TLEVEL "_$TLevel_")", correlationId)
		Quit 0
	}
	If ..HoldsLock(.lock) {
		Do ##class(Contrast.Log).Write("warn", "product_step", "not started: holding a lock of ours ("_lock_")", correlationId)
		Quit 0
	}
	Set ^Contrast.StepStarted(uid) = ..Mark(handoff)
	Set ok = 0, started = $ZHorolog
	Try {
		Set sc = $ClassMethod(class, "%New").OnTask()
		Set ok = $$$ISOK(sc)
		If 'ok Do ##class(Contrast.Log).Write("warn", "product_step", "the product's analysis status step answered "_$Extract($System.Status.GetErrorText(sc), 1, 300), correlationId)
	} Catch ex {
		Do ##class(Contrast.Log).Write("warn", "product_step", "the product's analysis status step failed: "_##class(Contrast.BS.HandoffWorker).Cause(ex), correlationId)
	}
	Do ##class(Contrast.Log).Write("info", "product_step", $Piece(class, ".", *)_" "_$Select(ok: "ok", 1: "failed")_" "_(($ZHorolog - started) * 1000 \ 1)_"ms tlevel="_$TLevel_" issue "_uid, correlationId)
	Quit ok
}

/// The value of the mark of the step started for a hand-off's issue: the hand-off's workspace, id and
/// <code>createdAt</code>, so a row of the same id written later is another hand-off. The raises set it too.
ClassMethod Mark(handoff As Contrast.Data.Handoff) As %List
{
	Quit $ListBuild(handoff.workspaceId, handoff.id, handoff.createdAt)
}

/// 1 when this process holds a lock on a global of ours (a name that starts with <code>^Contrast.</code>), with
/// <var>lock</var> its name; also 1 when the lock table cannot be read, so the step is not started blind.
ClassMethod HoldsLock(Output lock As %String) As %Boolean
{
	Set lock = "", held = 0
	Try {
		Set name = ""
		For {
			Set name = $Order(^$LOCK(name))
			Quit:name=""
			If ($Extract(name, 1, 10) = "^Contrast.") && ((","_$Get(^$LOCK(name, "OWNER"))_",") [ (","_$Job_",")) Set held = 1, lock = name Quit
		}
	} Catch ex {
		Set held = 1, lock = "the lock table was not read: "_ex.DisplayString()
	}
	Quit held
}

/// 1 when the time <var>at</var> (<code>$ZTIMESTAMP</code> form; now by default) falls from
/// <parameter>WINDOWBEFORE</parameter> seconds before a full minute until <parameter>WINDOWAFTER</parameter> seconds
/// after it, the seconds around the product's own run of its status step.
ClassMethod NearMinute(at As %String = {$ZTimeStamp}) As %Boolean
{
	Set second = $Piece(at, ",", 2) # 60
	Quit (second >= (60 - ..#WINDOWBEFORE)) || (second < ..#WINDOWAFTER)
}

/// The class of the product's status step. In test mode only, <code>^Contrast.TestFailAt("product_step")</code>
/// names another class in its place, so a test can meet a build of the product that lacks it.
ClassMethod StepClass() As %String [ Private ]
{
	Set class = ..#STEPCLASS
	If ..TestMode() && ($Get(^Contrast.TestFailAt("product_step")) '= "") Set class = ^Contrast.TestFailAt("product_step")
	Quit class
}

/// Whether <code>CONTRAST_TEST_MODE</code> is 1. A setting that cannot be read is test mode off.
ClassMethod TestMode() As %Boolean
{
	Set on = 0
	Try {
		Set on = (##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") = "1")
	} Catch {
		Set on = 0
	}
	Quit on
}

/// The letter the product recorded as the issue's action: <code>actionTaken</code> of the issue, or of its latest
/// analysis when the issue does not carry it.
ClassMethod ActionTaken(issue As %DynamicObject) As %String [ Private ]
{
	Set taken = issue.actionTaken
	If (taken = "") && $IsObject(issue.latestAnalysis) Set taken = issue.latestAnalysis.actionTaken
	Quit taken
}

/// Writes one <code>decision_task_cancel</code> for the decision issue <var>row</var>, under the workspace lock and in
/// a transaction of its own, unless one is already queued or running. Answers "" when it is written or already there,
/// <code>not_yet</code> when the lock was not granted, and <code>failed</code> on an error.
ClassMethod CancelTask(row As Contrast.Data.DecisionIssue, correlationId As %String) As %String [ Private ]
{
	Set ws = row.workspaceId
	If '##class(Contrast.Workspace).Lock(ws) Quit "not_yet"
	Set answer = ""
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_task_cancel' AND objectType = 'decision_issue' AND objectId = ? AND state IN ('queued', 'running')", ws, row.id)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		If 'rs.%Next() || (rs.%GetData(1) = 0) {
			TStart
			Do ##class(Contrast.Handoff).Enqueue(ws, row.generation, "decision_task_cancel", "decision_issue", row.id, {"note": (..#CANCELNOTE)}, correlationId)
			TCommit
		}
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Log).Write("error", "decision_cancel_unwritten", row.id_": the cancel of its open task was not written ("_##class(Contrast.BS.HandoffWorker).Cause(ex)_")", correlationId, ws, row.generation)
		Set answer = "failed"
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit answer
}

/// Assigns the open decision task of <var>row</var> (its stored task number, else the open decision task found by its
/// key) to <parameter>DECIDER</parameter>, so the product's call that completes it records that user. A task that is
/// not found or not assigned writes one warning line and changes nothing: the choice is sent either way.
ClassMethod AssignTask(row As Contrast.Data.DecisionIssue, correlationId As %String) [ Private ]
{
	Set taskId = row.workflowTaskId, why = ""
	Try {
		If taskId = "" Set taskId = ##class(Contrast.Product.Workflow).FindOpenTask(row.workspaceId_"/"_row.id, "decision")
		If taskId = "" {
			Set why = "no open decision task was found"
		} Else {
			Set sc = ##class(Contrast.Product.Workflow).Assign(taskId, ..#DECIDER)
			If $$$ISERR(sc) Set why = $Extract($System.Status.GetOneErrorText(sc), 1, 200)
		}
	} Catch ex {
		Set why = ##class(Contrast.BS.HandoffWorker).Cause(ex)
	}
	If why '= "" Do ##class(Contrast.Log).Write("warn", "decision_task_unassigned", "the decision task of "_row.id_" was not assigned to "_..#DECIDER_" before the choice was sent ("_why_"); the product records no user on it", correlationId, row.workspaceId, row.generation)
}

/// The note the product keeps for a choice made with no comment: the option in the words its button shows, such as
/// <code>Contrast: Ask the dock</code>; the id alone for an option with no such words. The product's note then
/// carries the correlation id after it.
ClassMethod Note(optionId As %String) As %String
{
	Set label = ##class(Contrast.AI.Proposal).Label(optionId)
	Set:label="" label = $Case(optionId, "inspect": "Inspect", "dismiss": "Dismiss", : "")
	Quit "Contrast: "_$Select(label '= "": label, 1: optionId)
}

}
