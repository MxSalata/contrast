/// The hand-off that raises a shortage decision issue in the product through the issue API, and links it once the
/// product's analysis of it has begun.
/// <p>One run: the issue is looked up by its stable uid first, so an issue an earlier attempt created, whose answer
/// was lost, is found and never created twice. An issue that does not exist yet is created naming our analysis
/// process. The product starts that analysis by itself, so <code>runissueanalysis</code> is sent at most once for
/// the hand-off, and only while the issue reads <code>open</code> with no analysis; a request the product refused
/// started nothing, so it is sent again by a later attempt (<method>Asking</method>). The run answers
/// <code>raised</code> once the issue exists, is not <code>closed</code> and has its latest analysis, after the
/// decision issue is recorded <code>analysing</code>; until then <code>not_yet</code>.</p>
/// <p>While the product's analysis of an issue runs, a read of it answers 500 with the error of the product's
/// <code>GetIssueById</code>: that answer is "not yet", and the worker bounds it at 120 seconds from the first one. Any
/// other 500 fails the attempt with the product's message.</p>
/// <p>The product moves an analysis whose decision task is open to <code>workflow</code> only in its once-a-minute
/// task, so a raise would wait for the next full minute, and the choice behind it in the queue with it. Once our row
/// knows the analysis's open decision task, a read refused that way starts the product's own status step and reads
/// the issue again (<method>StepRead</method>), on the same terms as the decision's completion
/// (<method>Contrast.Handoff.DecisionComplete.CheckAnalyses</method>): at most once for an issue, the mark
/// <code>^Contrast.StepStarted(uid)</code> being the one both hand-offs share; not in the seconds around the full
/// minute; never inside a transaction or under a lock of ours; and a step that is missing or fails leaves the raise
/// waiting as before. A raise that ends without its issue linked removes the mark it set; a raise that links its issue
/// leaves it to the decision's completion, which removes it when it ends, or to the cancel that closes the issue
/// when no decision follows (<class>Contrast.Handoff.DecisionTaskCancel</class>); one that neither will remove goes
/// at the end of a later raise's run (<method>Sweep</method>).</p>
/// <p>No lock and no transaction is held during a product call. The generation check runs before each product call
/// and before the record.</p>
/// <p>A simulated decision issue (a visitor's, where the profile simulates them) has no product issue: its hand-off
/// runs the analysis in our code instead (<method>Contrast.Shortage:Simulate</method>) and makes no product call.</p>
Class Contrast.Handoff.DecisionIssueRaise [ Abstract ]
{

/// The production item of the analysis process the issue names.
Parameter PROCESS = "Contrast.BP.ShortageAnalysis";

/// The decision issue states after which there is nothing left to raise.
Parameter FINALSTATES = ",decided,superseded,cancelled,";

/// Runs the hand-off <var>handoff</var>, whose object is a shortage decision issue. Answers <code>raised</code>,
/// <code>not_yet</code>, <code>failed</code> (with <var>message</var> saying why in one sentence),
/// <code>cancelled</code> when the hand-off's generation has ended, or <code>done</code> with no product call for a
/// decision issue that is final already. <var>productRef</var> is the product issue's uid.
ClassMethod Run(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String
{
	Set answer = ..Attempt(handoff, .productRef, .message)
	// Once the issue has its analysis, or the row needs none, the mark of the analysis asked for is not needed again.
	If (answer = "raised") || (answer = "done") || (answer = "cancelled") Kill ^Contrast.RaiseAsked(handoff.workspaceId, handoff.id)
	Do ..Ended(handoff, answer, productRef)
	Quit answer
}

/// After a run of a raise <var>handoff</var> of issue <var>uid</var> that answered <var>answer</var>: a raise that
/// ends without its issue linked removes the mark of the status step it started, since no completion follows it to
/// do so. Then the marks of earlier raises that nothing else will remove go (<method>Sweep</method>). Both raises
/// call it.
ClassMethod Ended(handoff As Contrast.Data.Handoff, answer As %String, uid As %String)
{
	Do ..Sweep()
	If (answer = "not_yet") || (answer = "raised") || (uid = "") Quit
	If $Get(^Contrast.StepStarted(uid)) = ##class(Contrast.Handoff.DecisionComplete).Mark(handoff) Kill ^Contrast.StepStarted(uid)
}

/// Removes each mark of the status step that a raise set and that no hand-off will remove any more: the raise has
/// ended, and its decision issue was superseded, cancelled or failed, or now names another issue, with no completion
/// of it queued or running and no cancel queued or running of the marked issue or of its decision issue (the cancel
/// that supersedes a decision issue names the decision issue, others name the product's issue). Such a mark is left when the issue is superseded and no
/// cancel runs, or when the worker fails the row by its deadline with no run; kept, it would make a later read of
/// that issue wait for the product's minute. A mark of any other hand-off, or of a raise still waiting, stays.
/// <p>A close writes the row's state and the cancel that follows it in one transaction under the workspace's lock, so
/// a mark found removable is read again under that lock before it goes: a close still in its transaction, or one
/// rolled back, never removes it. A workspace whose lock is held is not waited for; its marks are left to a later
/// sweep.</p>
ClassMethod Sweep()
{
	Set uid = ""
	For {
		Set uid = $Order(^Contrast.StepStarted(uid), 1, mark)
		Quit:uid=""
		If '..Left(uid, mark) Continue
		// The lock is asked with no wait: the sweep runs in the worker's pass and never holds it up.
		Set ws = $ListGet(mark, 1)
		Lock +^Contrast.Lock(ws):0
		If '$Test Continue
		If ($Get(^Contrast.StepStarted(uid)) = mark) && ..Left(uid, mark) Kill ^Contrast.StepStarted(uid)
		Lock -^Contrast.Lock(ws)
	}
}

/// 1 when the mark <var>mark</var> on issue <var>uid</var> was set by a raise and nothing will remove it any more,
/// as <method>Sweep</method> describes.
ClassMethod Left(uid As %String, mark As %List) As %Boolean [ Private ]
{
	Set by = ..Fresh(##class(Contrast.Data.Handoff).KeyIdxOpen($ListGet(mark, 1), $ListGet(mark, 2), 0))
	If '$IsObject(by) || (by.createdAt '= $ListGet(mark, 3)) Quit 0
	If (",decision_issue_raise,humidity_issue_raise," '[ (","_by.kind_",")) || (",queued,running," [ (","_by.state_",")) Quit 0
	Set row = ..Fresh(##class(Contrast.Data.DecisionIssue).KeyIdxOpen(by.workspaceId, by.objectId, 0))
	If $IsObject(row) && (row.productIssueUid = uid) && (",superseded,cancelled,failed," '[ (","_row.state_",")) Quit 0
	If ..Pending(by.workspaceId, "decision_complete", "decision_issue", by.objectId) Quit 0
	If ..Pending(by.workspaceId, "decision_task_cancel", "decision_issue", by.objectId) || ..Pending(by.workspaceId, "decision_task_cancel", "product_issue", uid) Quit 0
	Quit 1
}

/// 1 when workspace <var>workspaceId</var> holds a hand-off of <var>kind</var> on the object of type
/// <var>objectType</var> and id <var>objectId</var> still queued or running.
ClassMethod Pending(workspaceId As %String, kind As %String, objectType As %String, objectId As %String) As %Boolean [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = ? AND objectType = ? AND objectId = ? AND state IN ('queued', 'running')", workspaceId, kind, objectType, objectId)
	If rs.%SQLCODE < 0 Quit 1
	Quit $Select(rs.%Next(): rs.%GetData(1) > 0, 1: 1)
}

/// After a read of issue <var>uid</var> by the raise <var>handoff</var> answered <var>code</var> and <var>text</var>:
/// when that is the 500 of a running analysis and our decision issue already knows the analysis's open decision task
/// (it awaits its decision or is being decided, with the task's id), the product's own status step is started on the
/// terms of <method>Contrast.Handoff.DecisionComplete.CheckAnalyses</method> and the issue is read again, so
/// <var>code</var>, <var>text</var> and <var>issue</var> then hold the second read. Before the task is known the step
/// would move nothing of this issue, so it is not started. Answers "" when the run goes on with what the variables
/// hold, <code>cancelled</code> when the generation ended, or <code>failed</code> when the second read had no answer,
/// with <var>message</var>. In test mode only, <code>^Contrast.TestFailAt("raise_step")</code> leaves every raise to
/// the product's minute, as before, so a test can hold a decision behind its raise.
ClassMethod StepRead(handoff As Contrast.Data.Handoff, uid As %String, correlationId As %String, ByRef code As %Integer, ByRef text As %String, ByRef issue As %DynamicObject, Output message As %String) As %String
{
	Set message = ""
	If '..AnalysisRunning(code, text) Quit ""
	Set row = ..Fresh(##class(Contrast.Data.DecisionIssue).KeyIdxOpen(handoff.workspaceId, handoff.objectId, 0))
	If '$IsObject(row) || (row.workflowTaskId = "") || ((row.state '= "awaiting_decision") && (row.state '= "deciding")) Quit ""
	If $Data(^Contrast.TestFailAt("raise_step")) && ##class(Contrast.Handoff.DecisionComplete).TestMode() Quit ""
	If '##class(Contrast.Handoff.DecisionComplete).CheckAnalyses(handoff, uid, correlationId) Quit ""
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set sc = ##class(Contrast.Product.Issues).Read(uid, correlationId, .code, .text, .issue)
	If $$$ISERR(sc) Set message = ..Sentence("The product did not answer the read of issue "_uid_" ("_text_")") Quit "failed"
	Quit ""
}

/// One attempt of <method>Run</method>, with the same answers.
ClassMethod Attempt(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String [ Private ]
{
	Set productRef = "", message = ""
	Set ws = handoff.workspaceId, id = handoff.objectId, cid = handoff.correlationId
	Set row = ..Fresh(##class(Contrast.Data.DecisionIssue).KeyIdxOpen(ws, id, 0))
	If '$IsObject(row) {
		Set message = ..Sentence("There is no decision issue "_id_" in workspace "_ws_" to raise in the product")
		Quit "failed"
	}
	// A simulated issue has no product issue: its analysis runs here, in our code alone, and the product is never asked.
	If row.simulated Quit ##class(Contrast.Shortage).Simulate(ws, id, cid, .message)
	Set uid = row.productIssueUid, productRef = uid
	If (row.route '= "api") || (uid = "") {
		Set message = ..Sentence("Decision issue "_id_" is not raised through the issue API, so it has no product issue to create")
		Quit "failed"
	}
	// A row that is final already needs no issue; whatever an earlier attempt raised is closed by the row's own cancel.
	If ..#FINALSTATES [ (","_row.state_",") Quit "done"

	// 1. The stable identity first: an issue an earlier attempt created is found, never created again.
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set sc = ##class(Contrast.Product.Issues).Read(uid, cid, .code, .text, .issue)
	If $$$ISERR(sc) Set message = ..Sentence("The product did not answer the read of issue "_uid_" ("_text_")") Quit "failed"
	If code = 404 {
		Set body = {"uid": (uid), "triggerType": "API", "impactedObjectType": "Product", "impactedObjectId": (..PartId(row)), "processName": (..#PROCESS)}
		Do body.%Set("severity", ##class(Contrast.Shortage).Severity(ws, row.generation, row.episodeId), "number")
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Set sc = ##class(Contrast.Product.Issues).Create(body, cid, .code, .text)
		If $$$ISERR(sc) Set message = ..Sentence("The product did not answer the creation of issue "_uid_" ("_text_")") Quit "failed"
		// A 400 may be our own create of an earlier attempt: the read below tells.
		If (code '= 201) && (code '= 200) && (code '= 400) {
			Set message = ..Sentence("The product refused to create issue "_uid_" ("_text_")")
			Quit "failed"
		}
		Set refusal = $Select(code = 400: text, 1: "")
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Set sc = ##class(Contrast.Product.Issues).Read(uid, cid, .code, .text, .issue)
		If $$$ISERR(sc) Set message = ..Sentence("The product did not answer the read of issue "_uid_" ("_text_")") Quit "failed"
		If (code = 404) && (refusal '= "") {
			Set message = ..Sentence("The product refused to create issue "_uid_" ("_refusal_")")
			Quit "failed"
		}
	}
	// A running analysis whose task is open is moved by the product's own step, rather than at its next full minute.
	Set answer = ..StepRead(handoff, uid, cid, .code, .text, .issue, .message)
	If answer '= "" Quit answer
	Set answer = ..ReadAnswer(code, text, uid, .message)
	If answer '= "" Quit answer
	If issue.status = "closed" {
		Set message = ..Sentence("The product issue "_uid_" reads closed, so decision issue "_id_" cannot be raised with it again")
		Quit "failed"
	}

	// 2. The issue has its analysis: the decision issue is linked, only while the row still names this issue (a
	// retry that raised a new one is not moved by this raise).
	If $IsObject(issue.latestAnalysis) {
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Set sc = ##class(Contrast.Shortage).RecordAnalysing(ws, id, issue.status, cid, .outcome, uid)
		If $$$ISERR(sc) Set message = ..Sentence("Decision issue "_id_" was not recorded as analysing ("_..ErrorText(sc)_")") Quit "failed"
		Quit $Case(outcome, "recorded": "raised", "already": "raised", "final": "raised", "ended": "cancelled", : "not_yet")
	}

	// 3. Open with no analysis yet: the analysis is asked for once for this hand-off, never again.
	If (issue.status = "open") && '..Asked(handoff) {
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Do ..MarkAsked(handoff)
		Set sc = ##class(Contrast.Product.Issues).RunAnalysis(uid, ..#PROCESS, cid, .code, .text)
		Set answer = ..Asking(handoff, uid, sc, code, text, .message)
		If answer '= "" Quit answer
	}
	Set message = ..Sentence("The product has not begun the analysis of issue "_uid_" yet")
	Quit "not_yet"
}

/// What a run answers after it asked for the analysis of issue <var>uid</var> and the call ended with status
/// <var>sc</var>, HTTP status <var>code</var> and <var>text</var>: "" when the request counts as started (a 2xx, or
/// the 400 that says the analysis is still running), so the run goes on; otherwise <code>failed</code>, with
/// <var>message</var> saying why. The hand-off's mark stays whenever the request may have started an analysis (a call
/// with no answer, a 500, a 502 or a 504, which leave that open), so a later attempt reads the issue first and never
/// asks a second time. A request the product refused (any other 4xx), or one no server took (a 503), started nothing:
/// the mark is taken back, so the next attempt asks again while the issue reads <code>open</code> with no analysis.
ClassMethod Asking(handoff As Contrast.Data.Handoff, uid As %String, sc As %Status, code As %Integer, text As %String, Output message As %String) As %String
{
	Set message = ""
	If $$$ISERR(sc) {
		Set message = ..Sentence("The product did not answer the start of the analysis of issue "_uid_" ("_text_")")
		Quit "failed"
	}
	If (code >= 200) && (code <= 299) Quit ""
	If (code = 400) && ($ZConvert(text, "L") [ "running") Quit ""
	If ((code >= 400) && (code <= 499)) || (code = 503) Kill ^Contrast.RaiseAsked(handoff.workspaceId, handoff.id)
	Set message = ..Sentence("The product refused to start the analysis of issue "_uid_" ("_text_")")
	Quit "failed"
}

/// What a run answers after the product answered a read of issue <var>uid</var> with HTTP status <var>code</var>
/// and <var>text</var>, the message of <class>Contrast.Product.Issues</class>: "" on a 200, so the run goes on;
/// <code>not_yet</code> on the 500 of an issue whose analysis is running (<method>AnalysisRunning</method>); otherwise
/// <code>failed</code>, with <var>message</var> holding the product's answer. Both hand-offs that read an issue use it.
ClassMethod ReadAnswer(code As %Integer, text As %String, uid As %String, Output message As %String) As %String
{
	Set message = ""
	If code = 200 Quit ""
	If ..AnalysisRunning(code, text) {
		Set message = ..Sentence("The product's analysis of issue "_uid_" is still running ("_text_")")
		Quit "not_yet"
	}
	Set message = ..Sentence("The product answered the read of issue "_uid_" with "_text)
	Quit "failed"
}

/// 1 when the answer is the product's 500 while its analysis of the issue runs. The product's REST layer reports it
/// as an error of <code>GetIssueById</code>, which the message of <class>Contrast.Product.Issues</class> carries from
/// the answer's first error. Only that form is this answer: a bare <code>500</code>, or a 500 that carries any other
/// message, may come from anything between us and the product, such as a gateway's error page, and is not.
ClassMethod AnalysisRunning(code As %Integer, text As %String) As %Boolean
{
	If code '= 500 Quit 0
	Quit text [ "GetIssueById"
}

/// The part of the decision issue's episode.
ClassMethod PartId(row As Contrast.Data.DecisionIssue) As %String [ Private ]
{
	Set episode = ..Fresh(##class(Contrast.Data.ShortageEpisode).KeyIdxOpen(row.workspaceId, row.episodeId, 0))
	Quit $Select($IsObject(episode): episode.partId, 1: "")
}

/// Whether this hand-off has already asked the product for the issue's analysis. The mark names the hand-off by its
/// workspace and id and holds its <code>createdAt</code>, so a row of the same id written later is a new hand-off.
ClassMethod Asked(handoff As Contrast.Data.Handoff) As %Boolean [ Private ]
{
	Quit $Get(^Contrast.RaiseAsked(handoff.workspaceId, handoff.id)) = handoff.createdAt
}

/// Marks that this hand-off asks for the analysis, before the call is sent, so a call whose answer is lost is never
/// sent a second time.
ClassMethod MarkAsked(handoff As Contrast.Data.Handoff) [ Private ]
{
	Set ^Contrast.RaiseAsked(handoff.workspaceId, handoff.id) = handoff.createdAt
}

/// <var>row</var> read again from the database, so a copy this process already holds is never used stale; "" for
/// none.
ClassMethod Fresh(row As %Persistent) As %Persistent
{
	If '$IsObject(row) Quit ""
	If $$$ISERR(row.%Reload()) Quit ""
	Quit row
}

/// A failure sentence for a hand-off's last error: <var>text</var>, then where Contrast's log lines are.
ClassMethod Sentence(text As %String) As %String
{
	Set place = ..LogPlace()
	If $Extract(place, *) = "." Set place = $Extract(place, 1, *-1)
	Quit text_"; see "_place_"."
}

/// Where a reader finds Contrast's log lines: the log writer's own answer once it gives one, else the
/// Interoperability event log of namespace SC, in the log writer's own words, where every line Contrast writes is kept.
ClassMethod LogPlace() As %String
{
	If ##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.Log||WhereToLook") Quit $ClassMethod("Contrast.Log", "WhereToLook")
	Quit "the Interoperability event log of namespace SC (Interoperability > View > Event Log)"
}

/// The text of a status without its error number.
ClassMethod ErrorText(sc As %Status) As %String
{
	Set text = $System.Status.GetErrorText(sc)
	If text ?1"ERROR #"1.N1": ".E Set text = $Piece(text, ": ", 2, *)
	Quit $Extract(text, 1, 200)
}

}
