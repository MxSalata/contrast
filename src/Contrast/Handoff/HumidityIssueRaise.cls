/// The hand-off that raises the humidity decision issue in the product through the issue API, and links it once the
/// product's analysis of it has begun.
/// <p>One run: the issue is looked up by its stable uid first, so an issue an earlier attempt created, whose answer
/// was lost, is found and never created twice. An issue that does not exist yet is created for the warehouse location,
/// naming the humidity analysis process. The product starts that analysis by itself, so <code>runissueanalysis</code>
/// is sent at most once for the hand-off, and only while the issue reads <code>open</code> with no analysis; a request
/// the product refused started nothing, so it is sent again by a later attempt (<method>Asking</method>). The run
/// answers <code>raised</code> once the issue exists, is not <code>closed</code> and has its latest analysis, after
/// the decision issue is recorded <code>analysing</code>; until then <code>not_yet</code>.</p>
/// <p>While the product's analysis of an issue runs, a read of it answers 500 with the error of the product's
/// <code>GetIssueById</code>: that answer is "not yet", and the worker bounds it at 120 seconds from the first one. Any
/// other 500 fails the attempt with the product's message. Once our row knows the analysis's open decision task, such
/// a read starts the product's own status step and reads the issue again, on the terms the shortage's raise gives
/// (<method>Contrast.Handoff.DecisionIssueRaise.StepRead</method>), rather than wait for the product's next full
/// minute.</p>
/// <p>No lock and no transaction is held during a product call. The generation check runs before each product call
/// and before the record.</p>
Class Contrast.Handoff.HumidityIssueRaise [ Abstract ]
{

/// The production item of the analysis process the issue names.
Parameter PROCESS = "Contrast.BP.HumidityAnalysis";

/// The issue's severity in the product: a damp spell asks for an inspection, never for a stop.
Parameter SEVERITY = 3;

/// The decision issue states after which there is nothing left to raise.
Parameter FINALSTATES = ",decided,superseded,cancelled,";

/// Runs the hand-off <var>handoff</var>, whose object is a humidity decision issue. Answers <code>raised</code>,
/// <code>not_yet</code>, <code>failed</code> (with <var>message</var> saying why in one sentence),
/// <code>cancelled</code> when the hand-off's generation has ended, or <code>done</code> with no product call for a
/// decision issue that is final already. <var>productRef</var> is the product issue's uid.
ClassMethod Run(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String
{
	Set answer = ..Attempt(handoff, .productRef, .message)
	// Once the issue has its analysis, or the row needs none, the mark of the analysis asked for is not needed again.
	If (answer = "raised") || (answer = "done") || (answer = "cancelled") Kill ^Contrast.RaiseAsked(handoff.workspaceId, handoff.id)
	Do ##class(Contrast.Handoff.DecisionIssueRaise).Ended(handoff, answer, productRef)
	Quit answer
}

/// The body that creates the humidity issue <var>uid</var> in the product: an external event at the warehouse
/// location, analysed by our humidity process.
ClassMethod Body(uid As %String) As %DynamicObject
{
	Set body = {"uid": (uid), "triggerType": "externalEvent", "impactedObjectType": "Location", "impactedObjectId": (##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")), "processName": (..#PROCESS)}
	Do body.%Set("severity", ..#SEVERITY, "number")
	Quit body
}

/// One attempt of <method>Run</method>, with the same answers.
ClassMethod Attempt(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String [ Private ]
{
	Set productRef = "", message = ""
	Set ws = handoff.workspaceId, id = handoff.objectId, cid = handoff.correlationId
	Set row = ##class(Contrast.Handoff.DecisionIssueRaise).Fresh(##class(Contrast.Data.DecisionIssue).KeyIdxOpen(ws, id, 0))
	If '$IsObject(row) || (row.subjectKind '= "humidity") {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("There is no humidity decision issue "_id_" in workspace "_ws_" to raise in the product")
		Quit "failed"
	}
	Set uid = row.productIssueUid, productRef = uid
	If (row.route '= "api") || (uid = "") {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Humidity decision issue "_id_" is not raised through the issue API, so it has no product issue to create")
		Quit "failed"
	}
	// A row that is final already needs no issue; whatever an earlier attempt raised is closed by the row's own cancel.
	If ..#FINALSTATES [ (","_row.state_",") Quit "done"

	// 1. The stable identity first: an issue an earlier attempt created is found, never created again.
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set sc = ##class(Contrast.Product.Issues).Read(uid, cid, .code, .text, .issue)
	If $$$ISERR(sc) Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product did not answer the read of issue "_uid_" ("_text_")") Quit "failed"
	If code = 404 {
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Set sc = ##class(Contrast.Product.Issues).Create(..Body(uid), cid, .code, .text)
		If $$$ISERR(sc) Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product did not answer the creation of issue "_uid_" ("_text_")") Quit "failed"
		// A 400 may be our own create of an earlier attempt: the read below tells.
		If (code '= 201) && (code '= 200) && (code '= 400) {
			Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product refused to create issue "_uid_" ("_text_")")
			Quit "failed"
		}
		Set refusal = $Select(code = 400: text, 1: "")
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Set sc = ##class(Contrast.Product.Issues).Read(uid, cid, .code, .text, .issue)
		If $$$ISERR(sc) Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product did not answer the read of issue "_uid_" ("_text_")") Quit "failed"
		If (code = 404) && (refusal '= "") {
			Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product refused to create issue "_uid_" ("_refusal_")")
			Quit "failed"
		}
	}
	// A running analysis whose task is open is moved by the product's own step, rather than at its next full minute.
	Set answer = ##class(Contrast.Handoff.DecisionIssueRaise).StepRead(handoff, uid, cid, .code, .text, .issue, .message)
	If answer '= "" Quit answer
	Set answer = ##class(Contrast.Handoff.DecisionIssueRaise).ReadAnswer(code, text, uid, .message)
	If answer '= "" Quit answer
	If issue.status = "closed" {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product issue "_uid_" reads closed, so humidity decision issue "_id_" cannot be raised with it again")
		Quit "failed"
	}

	// 2. The issue has its analysis: the decision issue is linked, only while the row still names this issue (a
	// retry that raised a new one is not moved by this raise).
	If $IsObject(issue.latestAnalysis) {
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Set sc = ##class(Contrast.Weather.Callbacks).RecordAnalysing(ws, id, issue.status, cid, .outcome, uid)
		If $$$ISERR(sc) Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Humidity decision issue "_id_" was not recorded as analysing ("_##class(Contrast.Handoff.DecisionIssueRaise).ErrorText(sc)_")") Quit "failed"
		Quit $Case(outcome, "recorded": "raised", "already": "raised", "final": "raised", "ended": "cancelled", : "not_yet")
	}

	// 3. Open with no analysis yet: the analysis is asked for once for this hand-off; a request the product refused
	// started nothing and does not count.
	If (issue.status = "open") && '..Asked(handoff) {
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Do ..MarkAsked(handoff)
		Set sc = ##class(Contrast.Product.Issues).RunAnalysis(uid, ..#PROCESS, cid, .code, .text)
		Set answer = ..Asking(handoff, uid, sc, code, text, .message)
		If answer '= "" Quit answer
	}
	Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product has not begun the analysis of issue "_uid_" yet")
	Quit "not_yet"
}

/// What an attempt answers once it has asked for the analysis of issue <var>uid</var> and the call returned
/// <var>sc</var>, with HTTP status <var>code</var> and the product's message <var>text</var>: "" when the analysis counts
/// as started (a 2xx, or the 400 that says an analysis is still running), otherwise <code>failed</code> with
/// <var>message</var> saying why.
/// <p>The hand-off's mark stays while an analysis may have started: a call with no answer, and a 5xx that leaves open
/// whether the product took the request, so the next attempt reads the issue and never asks a second time. A refusal
/// (any other 4xx, or a 503: no server took the request) started no analysis, so the mark goes, and the next attempt
/// asks again while the issue reads open with no analysis.</p>
ClassMethod Asking(handoff As Contrast.Data.Handoff, uid As %String, sc As %Status, code As %Integer, text As %String, Output message As %String) As %String
{
	Set message = ""
	If $$$ISERR(sc) {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product did not answer the start of the analysis of issue "_uid_" ("_text_")")
		Quit "failed"
	}
	If (code >= 200) && (code <= 299) Quit ""
	If (code = 400) && ($ZConvert(text, "L") [ "running") Quit ""
	If ((code >= 400) && (code <= 499)) || (code = 503) Kill ^Contrast.RaiseAsked(handoff.workspaceId, handoff.id)
	Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product refused to start the analysis of issue "_uid_" ("_text_")")
	Quit "failed"
}

/// Whether this hand-off has already asked the product for the issue's analysis. The mark names the hand-off by its
/// workspace and id, which no other hand-off shares, and holds its <code>createdAt</code>, so a row of the same id
/// written later is a new hand-off.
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

}
