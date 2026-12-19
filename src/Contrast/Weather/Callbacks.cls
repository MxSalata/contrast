/// <p><b>In short.</b> Answers the callbacks of the humidity analysis process and records the transitions of a humidity
/// decision issue. The process enters by <method>BeginAnalysis</method>, <method>PrepareEvidence</method>,
/// <method>AnalysisText</method>, <method>ReadyForTask</method>, <method>TaskCreated</method>,
/// <method>DecisionCompleted</method> and <method>AnalysisFailed</method>; the hand-off handlers and the decide route
/// by <method>RecordAnalysing</method>, <method>RecordDecided</method>, <method>RecordFailed</method> and
/// <method>RecordChoice</method>. No humidity state it records changes stock, a plan or an order, and a callback
/// delivered twice never writes a second time.</p>
/// The humidity decision's answers to its analysis process, <class>Contrast.BP.HumidityAnalysis</class>, and the
/// transitions of a humidity decision issue that the hand-off handlers, the process and the decide route record.
/// <p>A humidity decision issue is a <class>Contrast.Data.DecisionIssue</class> row of the base workspace with
/// <code>subjectKind</code> <code>humidity</code>, id <code>dh-&lt;base generation&gt;-&lt;exposure episode id&gt;</code>
/// and evidence revision 1. It offers two options: <code>inspect</code> (letter A) and <code>dismiss</code> (letter
/// B), both always legal. No humidity state changes stock, a plan or an order.</p>
/// <p>Each callback finds its row by the product issue's uid, takes the base workspace's lock itself and answers
/// <code>go</code> (carry on), <code>stop</code> (the row no longer wants the work, or the issue is not ours) or
/// <code>retry</code> (the lock was not granted). A callback delivered twice finds its work done and writes nothing
/// the second time; late work is audited once per row and callback. The begin callback answers <code>done</code> to a
/// second delivery of an analysis whose decision task was already made, so that delivery ends with nothing written; the
/// failure callback answers <code>done</code> to a report it leaves to a choice's own hand-off.</p>
/// <p>Each transition returns a status, an error only for a fault of ours, and an outcome: <code>recorded</code>,
/// <code>already</code>, <code>final</code> (the row is decided or cancelled), <code>ended</code> (its generation
/// ended) or <code>busy</code> (the lock was not granted).</p>
Class Contrast.Weather.Callbacks [ Abstract ]
{

/// The states after which a humidity decision issue changes no more.
Parameter FINALSTATES = ",decided,superseded,cancelled,";

/// The product's Business KPI that raises the humidity issue for the warehouse.
Parameter KPI = "ContrastDampSpell";

/// Seconds the product has for an analysis after it was asked, before the row fails.
Parameter ANALYSISSECONDS = 120;

/// Severity and urgency of every humidity issue, as its raise gives the product.
Parameter SEVERITY = 3;

/// The longest <method>TaskCreated</method> looks for the task the process's call made, in seconds.
Parameter TASKWAIT = 5;

/// What a person reads when a decision task was answered in the product's worklist and the product refused it: the
/// sentence of the failure's cause <code>worklist</code>.
Parameter WORKLIST = "The task was answered in Supply Chain Orchestrator's worklist. Decisions are made here: try again to open a new one.";

/// The note of the cancel that closes a damp-spell issue the product raised when no alert of ours wants it.
Parameter NOTNEEDED = "Contrast: not needed";

/// What the decision task says of itself, after where the decision is made.
Parameter TASKWORDS = "This task shows that a decision waits: Contrast completes it with the choice made on its page. An answer given here ends the task and records no decision.";

// ---- The callbacks of the analysis process ----

/// The analysis of a product issue begins. <var>issueUid</var> is the product issue's uid, and the five fields after
/// it are the issue's own as the process read them ("" when it could not). The uid of a humidity row of ours starts
/// its analysis. An issue of no row of ours is ours when the product's damp-spell KPI raised it for the warehouse: it
/// is linked to the base workspace's alert that waits for it, if there is one, and otherwise closed as not needed.
/// Answers <code>go</code> with the row's workspace, generation, id, exposure episode and evidence revision;
/// <code>done</code>, with nothing written, for a row past its analysis (awaiting its decision or later), since its
/// decision task was already made and this is a second delivery; <code>stop</code> for an issue that is not ours, or a
/// row that is final or whose generation ended; <code>retry</code> when the lock was not granted.
ClassMethod BeginAnalysis(issueUid As %String, impactedObjectType As %String, impactedObjectId As %String, triggerType As %String, triggerObjectId As %String, status As %String, Output workspaceId As %String, Output generation As %Integer, Output decisionIssueId As %String, Output episodeId As %String, Output evidenceRevision As %Integer) As %String
{
	Set (workspaceId, generation, decisionIssueId, episodeId, evidenceRevision) = ""
	Set row = ..Find(issueUid)
	If $IsObject(row) {
		Set answer = ..Begin(row)
	} ElseIf ..Ours(impactedObjectType, impactedObjectId, triggerType, triggerObjectId) {
		Set answer = ..Link(issueUid, status, .row)
		// Another start of the same issue linked it while this one waited for the lock: the row is answered as found.
		If answer = "linked" Set answer = ..Begin(row)
	} Else {
		Do ##class(Contrast.Log).Write("warn", "unknown_issue", "a begin callback of the humidity analysis named an issue of no humidity alert of ours")
		Quit "stop"
	}
	If (answer = "go") && $IsObject(row) {
		Do row.%Reload()
		Set workspaceId = row.workspaceId, generation = row.generation, decisionIssueId = row.id
		Set episodeId = row.episodeId, evidenceRevision = row.evidenceRevision
	}
	Quit answer
}

/// The begin callback's answer for row <var>row</var>, the humidity row of the issue: its analysis starts (or goes on),
/// <code>go</code>; <code>done</code>, with nothing written, once the row is past its analysis; otherwise the answer of
/// the transition.
ClassMethod Begin(row As Contrast.Data.DecisionIssue) As %String [ Private ]
{
	Set sc = ..RecordAnalysing(row.workspaceId, row.id, "", row.correlationId, .outcome)
	Set answer = ..Answer(sc, outcome, "begin", row)
	// Building the analysis again would write its scenarios over the analysis that holds the open decision task, and
	// then save no action on it.
	If (answer = "go") && (outcome = "already") {
		Do row.%Reload()
		If row.state '= "analysing" Quit "done"
	}
	Quit answer
}

/// The evidence step: reads the damp spell's bundle with no lock held (its hours and peak, and the unexpired lots
/// stored at the warehouse), then under the lock answers <code>stop</code> when the row's evidence revision is not
/// <var>evidenceRevision</var>, else stores the bundle's hash on the row. Nothing else is written.
ClassMethod PrepareEvidence(issueUid As %String, evidenceRevision As %Integer, Output bundleHash As %String) As %String
{
	Set bundleHash = ""
	Set row = ..ByUid(issueUid, "evidence")
	If '$IsObject(row) Quit "stop"
	Set sc = ..Bundle(row, .bundle)
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "evidence_not_built", "the damp spell's evidence of "_row.id_" was not read", row.correlationId, row.workspaceId, row.generation)
		Set one = ..RecordFailed(row.workspaceId, row.id, "", row.correlationId, .outcome, "evidence")
		Quit "stop"
	}
	Set answer = "", workspaceId = row.workspaceId
	If '..Enter(workspaceId, .own, .entry) Quit "retry"
	Try {
		Set row = ..Row(workspaceId, row.id, "evidence", row.correlationId, .outcome, evidenceRevision)
		If outcome '= "" Set answer = "stop" Quit
		Set row.bundleHash = ..Hash(bundle)
		$$$ThrowOnError(row.%Save())
		Set bundleHash = row.bundleHash, answer = "go"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit ..Answer(sc, $Select(answer = "go": "recorded", 1: "final"), "evidence", row)
}

/// The analysis text the process saves on the product's issue. Writes nothing: <code>{severity, urgency, rootCause,
/// impact, scenarios: [{letter, optionId, title, description, recommended}]}</code>, with scenario A
/// <code>inspect</code> and B <code>dismiss</code>. Neither is recommended: the choice is the person's.
ClassMethod AnalysisText(issueUid As %String, Output analysis As %DynamicObject) As %String
{
	Set analysis = ""
	Set row = ..ByUid(issueUid, "analysis")
	If '$IsObject(row) || ..IsFinal(row.state) Quit "stop"
	If $$$ISERR(..Bundle(row, .bundle)) Quit "stop"
	Set analysis = {}
	Do analysis.%Set("severity", ..#SEVERITY, "number"), analysis.%Set("urgency", ..#SEVERITY, "number")
	Do analysis.%Set("rootCause", "Outdoor humidity at or above "_bundle.thresholdPct_"% for "_bundle.hours_" hours (peak "_bundle.peakPct_"%) near "_..Place(bundle)_".")
	Do analysis.%Set("impact", bundle.lots_" unexpired lots stored at "_bundle.locationId_" may have been exposed. Stock records are not changed.")
	Set scenarios = []
	For letter = "A", "B" {
		Set optionId = ..OptionOfLetter(letter)
		Set scenario = {"letter": (letter), "optionId": (optionId), "title": (..Label(optionId)), "description": (..Description(optionId))}
		Do scenario.%Set("recommended", 0, "boolean")
		Do scenarios.%Push(scenario)
	}
	Do analysis.%Set("scenarios", scenarios)
	Quit "go"
}

/// Before the decision task is made: <code>go</code> only while the row is <code>analysing</code>, with the task's
/// <var>subject</var>, <code>Damp spell: inspect the stock or dismiss</code> then the key
/// <code>&lt;workspaceId&gt;/&lt;decisionIssueId&gt;</code> in square brackets, <var>actions</var> <code>A,B</code>
/// (the letters a choice comes back with; the process sends the task with no actions of its own) and
/// <var>message</var> in four lines: the damp spell in words; where the decision is made, Contrast's page at its
/// address (<method>TaskAddress</method>); what the task shows; and last <code>cid &lt;correlationId&gt;</code>.
ClassMethod ReadyForTask(issueUid As %String, Output subject As %String, Output actions As %String, Output message As %String) As %String
{
	Set (subject, actions, message) = ""
	Set row = ..ByUid(issueUid, "task")
	If '$IsObject(row) Quit "stop"
	If $$$ISERR(..Bundle(row, .bundle)) Quit ..Unread(row, "task")
	Set answer = "", workspaceId = row.workspaceId, sc = $$$OK
	If '..Enter(workspaceId, .own, .entry) Quit "retry"
	Try {
		Set row = ..Row(workspaceId, row.id, "task", row.correlationId, .outcome, row.evidenceRevision, "analysing")
		If outcome '= "" Set answer = "stop" Quit
		Set subject = ##class(Contrast.Product.Workflow).Subject("Damp spell: inspect the stock or dismiss", workspaceId_"/"_row.id), actions = "A,B"
		Set message = "Damp spell near "_..Place(bundle)_" since "_..Since(bundle)_", "_bundle.hours_" hours, peak "_bundle.peakPct_"%."
		Set message = message_$Char(10)_"Decide on Contrast's page whether the stock that may have been exposed is inspected: "_..TaskAddress()_" (the humidity alert on the board)."
		Set message = message_$Char(10)_..#TASKWORDS
		// The person reads the task first; the correlation id, for a search of the logs, is its last line.
		Set message = message_$Char(10)_"cid "_row.correlationId
		Set answer = "go"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit ..Answer(sc, $Select(answer = "go": "recorded", 1: "final"), "task", row)
}

/// Right after the process's call that created the decision task: <code>awaiting_decision</code>; the decision
/// task's id when the open decision task with the row's exact subject is found, empty otherwise (it is read later from
/// the issue); the analysis operation <code>succeeded</code>; <code>analysis_completed</code> audited. The process's
/// call hands the task to the workflow's own item, which makes it a moment later, so the task is looked for before the
/// lock is taken, again and again for at most <parameter>TASKWAIT</parameter> seconds.
ClassMethod TaskCreated(issueUid As %String) As %String
{
	Set row = ..ByUid(issueUid, "task_created")
	If '$IsObject(row) Quit "stop"
	Set workspaceId = row.workspaceId, sc = $$$OK, outcome = ""
	Set subject = workspaceId_"/"_row.id, until = $ZHorolog + ..#TASKWAIT
	For {
		Set taskId = ..TaskId(subject)
		Quit:(taskId'="")||($ZHorolog>=until)
		Hang 0.25
	}
	If '..Enter(workspaceId, .own, .entry) Quit "retry"
	Try {
		Set row = ..Row(workspaceId, row.id, "task_created", row.correlationId, .outcome)
		If outcome '= "" Quit
		If row.state = "awaiting_decision" Set outcome = "already" Quit
		If row.state '= "analysing" {
			Do ..Refused(row, "task_created", row.correlationId)
			Set outcome = "final"
			Quit
		}
		Set row.state = "awaiting_decision", row.workflowTaskId = taskId
		$$$ThrowOnError(row.%Save())
		Set operationId = row.analysisOperationId
		If (operationId '= "") && '..Ended(workspaceId, operationId) {
			Set result = {"decisionIssueId": (row.id), "state": "awaiting_decision"}
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, row.generation, .operationId, "", "", "", "succeeded", row.correlationId, result))
		}
		Set detail = {"decisionIssueId": (row.id)}
		Do detail.%Set("workflowTaskId", row.workflowTaskId, $Select(row.workflowTaskId = "": "null", 1: "string"))
		$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, row.generation, "analysis_completed", "system", row.correlationId, "decision_issue", row.id, detail))
		Set outcome = "recorded"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit ..Answer(sc, outcome, "task_created", row)
}

/// The process has the decision task's answer <var>action</var>, after the product took its action. A choice made on
/// our page is confirmed (through <method>RecordDecided</method>, the issue closed by the process with the choice's
/// letter). A choice made in the product's worklist, with none recorded, is recorded as that choice when the row still
/// awaits it (through <method>RecordChoice</method>, decided by <code>product</code> from
/// <code>product_worklist</code>); otherwise nothing is recorded and the callback answers <code>stop</code>.
ClassMethod DecisionCompleted(issueUid As %String, action As %String) As %String
{
	Set row = ..ByUid(issueUid, "decision")
	If '$IsObject(row) Quit "stop"
	If row.selectedOption '= "" {
		Set sc = ..RecordDecided(row.workspaceId, row.id, "closed", "bpl", action, row.correlationId, .outcome)
		Quit ..Answer(sc, outcome, "decision", row)
	}
	Quit ..Worklist(row, action)
}

/// Records the answer <var>action</var> of the decision task as the choice made in the product's worklist, when row
/// <var>row</var> still awaits it; otherwise nothing is recorded, the refusal is audited and the answer is
/// <code>stop</code>.
ClassMethod Worklist(row As Contrast.Data.DecisionIssue, action As %String) As %String [ Private ]
{
	Set workspaceId = row.workspaceId, sc = $$$OK, outcome = ""
	If '..Enter(workspaceId, .own, .entry) Quit "retry"
	Try {
		Set row = ..Row(workspaceId, row.id, "decision", row.correlationId, .outcome)
		If outcome '= "" Quit
		Set optionId = ..OptionOfLetter(action), decided = 0
		If (row.state = "awaiting_decision") && (optionId '= "") {
			Set one = ..RecordChoice(workspaceId, row.generation, row.id, optionId, "", "product", "product_worklist", row.correlationId, .operation)
			// A refusal writes nothing; a fault of ours rolls the whole callback back.
			If $$$ISERR(one) && (##class(Contrast.Engine).ErrorCode(one) = "server_error") $$$ThrowStatus(one)
			Set decided = $$$ISOK(one)
		}
		If 'decided {
			Do ..Refused(row, "decision", row.correlationId)
			Set outcome = "final"
			Quit
		}
		Set outcome = "recorded"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit ..Answer(sc, outcome, "decision", row)
}

/// After the choice A (<code>inspect</code>), before the process reports the action: <code>go</code> with the
/// inspection task's <var>subject</var> (<code>Inspect stock at &lt;warehouse&gt;</code>, then the decision task's
/// key in square brackets; both subjects are short enough for the product's worklist to show them whole on a screen
/// 1280 wide), <var>actions</var> <code>Done,Withdrawn</code> and
/// <var>message</var> (what to inspect, then <code>cid &lt;correlationId&gt;</code> as its last line), when the row's
/// choice is <code>inspect</code>, or when the row still awaits its choice (the
/// choice A was made in the product's worklist and is recorded next). <code>stop</code>, so no task is sent, for a
/// row whose choice is <code>dismiss</code>, a row cancelled or of an ended generation, and a subject that already
/// has an inspection task, open or marked done. Writes nothing but a refusal's audit.
ClassMethod InspectionTask(issueUid As %String, Output subject As %String, Output actions As %String, Output message As %String) As %String
{
	Set (subject, actions, message) = ""
	Set row = ..ByUid(issueUid, "inspection")
	If '$IsObject(row) Quit "stop"
	If $$$ISERR(..Bundle(row, .bundle)) Quit "stop"
	Set workspaceId = row.workspaceId, sc = $$$OK, answer = "stop"
	If '..Enter(workspaceId, .own, .entry) Quit "retry"
	Try {
		Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, row.id)
		Set workspace = ..Load("Contrast.Data.Workspace", workspaceId)
		If '$IsObject(workspace) || (workspace.generation '= row.generation) || (workspace.state '= "active") {
			Do ..Late(row, "inspection", row.correlationId, $Select($IsObject(workspace): workspace.generation, 1: row.generation))
			Quit
		}
		Set wanted = (row.selectedOption = "inspect") && ((row.state = "deciding") || (row.state = "decided"))
		Set wanted = wanted || ((row.selectedOption = "") && (row.state = "awaiting_decision"))
		If 'wanted Quit
		// A second inspection task is never sent for one decision, whether the first is still open or already worked.
		If ..Inspection(workspaceId_"/"_row.id) '= "" Quit
		Set subject = ##class(Contrast.Product.Workflow).Subject("Inspect stock at "_..Place(bundle), workspaceId_"/"_row.id)
		Set actions = "Done,Withdrawn"
		Set message = "Inspect the stock at "_..Place(bundle)_" that may have been exposed: damp spell since "_..Since(bundle)_", "_bundle.hours_" hours, peak "_bundle.peakPct_"%. Mark Done when inspected."_$Char(10)_"cid "_row.correlationId
		Set answer = "go"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	If $$$ISERR(sc) Quit ..Answer(sc, "", "inspection", row)
	Quit answer
}

/// The process reports that the analysis failed, or that the product's status call after a choice failed, with
/// <var>message</var>. Under the lock, by the row's state:
/// <ul><li><code>awaiting_decision</code>: the task was answered in the product's worklist, which offers no choice of
/// ours, and the product refused the completion: the row fails with cause <code>worklist</code>, whose sentence says
/// that decisions are made on Contrast's page and that a retry opens a new task;</li>
/// <li><code>deciding</code> with a choice made on Contrast's page: nothing is written and the answer is
/// <code>done</code>, the report handled, since that choice's own hand-off reads the product's issue and settles it (so
/// the hand-off worker's pass, recording a report kept while the workspace was busy, drops it as recorded);</li>
/// <li>any other state that is not final: the row fails, with cause <code>reported</code> (or <code>decision</code>
/// for a worklist choice being completed).</li></ul>
/// Only words of ours reach the log: a failure by a worklist answer says that the task was answered in the product's
/// worklist and that the alert is decided on Contrast's page after Try again.
ClassMethod AnalysisFailed(issueUid As %String, message As %String) As %String
{
	Set row = ..ByUid(issueUid, "failed")
	If '$IsObject(row) Quit "stop"
	Set workspaceId = row.workspaceId, sc = $$$OK, outcome = "", cause = ""
	If '..Enter(workspaceId, .own, .entry) Quit "retry"
	Try {
		Set row = ..Row(workspaceId, row.id, "failed", row.correlationId, .outcome)
		If outcome '= "" Quit
		If row.state = "failed" Set outcome = "already" Quit
		If (row.state = "deciding") && (row.choiceSource = "panel") Set outcome = "page" Quit
		Set cause = $Case(row.state, "awaiting_decision": "worklist", "deciding": "decision", : "reported")
		Do ..Fail(row, message, row.correlationId, cause)
		Set outcome = "recorded"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	If outcome = "page" Quit "done"
	// One line once the report is handled; it says the alert is failed only when that was recorded.
	Set failed = $$$ISOK(sc) && (outcome = "recorded")
	If failed && (cause = "worklist") {
		// A person answered the task: the analysis itself reported nothing.
		Set text = "the decision task of "_row.id_" was answered in the product's worklist, so the alert is failed; it is decided on Contrast's page after Try again"
	} Else {
		Set text = "the humidity analysis of "_row.id_" reported a failure"_$Select(failed: ", and the alert is now failed", 1: "")
	}
	Do ##class(Contrast.Log).Write("error", "analysis_failed", text, row.correlationId, row.workspaceId, row.generation)
	Quit ..Answer(sc, outcome, "failed", row)
}

// ---- The transitions a hand-off handler, the process and the decide route record ----

/// The analysis starts: <code>raising</code> (or <code>failed</code> by the analysis deadline, before any choice) to
/// <code>analysing</code>, its operation <code>running</code>, <code>linkedAt</code> set the first time, and
/// <var>productStatus</var> kept when given. With <var>issueUid</var>, a row that no longer holds that product issue
/// (a retry raised a new one since) is <code>final</code> and is not moved (<method>Row</method>).
ClassMethod RecordAnalysing(workspaceId As %String, decisionIssueId As %String, productStatus As %String, correlationId As %String, Output outcome As %String, issueUid As %String = "") As %Status
{
	Set outcome = "", sc = $$$OK
	If '..Enter(workspaceId, .own, .entry) Set outcome = "busy" Quit $$$OK
	Try {
		Set row = ..Row(workspaceId, decisionIssueId, "analysing", correlationId, .outcome, , , issueUid)
		If outcome '= "" Quit
		If (row.state '= "raising") && (row.state '= "failed") Set outcome = "already" Quit
		// Only a row failed by the analysis deadline, before any choice, moves on; any other failure waits for the
		// operator's retry.
		If (row.state = "failed") && ((row.selectedOption '= "") || '..FailedByDeadline(row)) {
			Do ..Refused(row, "analysing", correlationId)
			Set outcome = "final"
			Quit
		}
		Set operationId = row.analysisOperationId
		If (row.state = "failed") || (operationId = "") || ..Ended(workspaceId, operationId) {
			// A late start after the deadline: the failed operation has ended, so the analysis gets a new one.
			Set operationId = ""
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, row.generation, .operationId, "analysis", "decision_issue", row.id, "running", correlationId))
			Set row.analysisOperationId = operationId
		} Else {
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, row.generation, .operationId, "", "", "", "running", correlationId))
		}
		Set row.state = "analysing"
		If row.linkedAt = "" Set row.linkedAt = ..Now()
		If productStatus '= "" Set row.productStatus = productStatus
		$$$ThrowOnError(row.%Save())
		Set outcome = "recorded"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit sc
}

/// The decision is confirmed: <code>deciding</code> to <code>decided</code> once the product's issue reads
/// <code>closed</code> with <code>resolutionType</code> <code>bpl</code> and <var>actionTaken</var> the letter of the
/// choice; for a choice made in the product's worklist, <code>closed</code> with <code>bpl</code> or
/// <code>manual</code>. Then <code>closedAt</code>, the product's resolution type, the decision operation
/// <code>succeeded</code> with the option, and, while the humidity route in force is <code>kpi</code>, a flag sync for
/// the warehouse. A guard that fails writes nothing, logs one warning and answers <code>final</code>.
ClassMethod RecordDecided(workspaceId As %String, decisionIssueId As %String, productStatus As %String, resolutionType As %String, actionTaken As %String, correlationId As %String, Output outcome As %String) As %Status
{
	Set outcome = "", sc = $$$OK
	If '..Enter(workspaceId, .own, .entry) Set outcome = "busy" Quit $$$OK
	Try {
		Set row = ..Row(workspaceId, decisionIssueId, "decided", correlationId, .outcome)
		If (outcome = "final") && (row.state = "decided") Set outcome = "already"
		If outcome '= "" Quit
		Set worklist = (row.choiceSource = "product_worklist")
		Set letter = ..Letter(row.selectedOption)
		If worklist {
			Set confirmed = (productStatus = "closed") && ((resolutionType = "bpl") || (resolutionType = "manual"))
		} Else {
			Set confirmed = (productStatus = "closed") && (resolutionType = "bpl") && (actionTaken = letter) && (letter '= "")
		}
		If (row.state '= "deciding") || 'confirmed {
			Do ##class(Contrast.Log).Write("warn", "decision_not_confirmed", decisionIssueId_" in state "_row.state_" was not marked decided: the product's answer does not confirm the choice", correlationId, workspaceId, row.generation)
			Set outcome = "final"
			Quit
		}
		Set row.state = "decided", row.closedAt = ..Now(), row.productStatus = productStatus, row.productResolutionType = resolutionType
		$$$ThrowOnError(row.%Save())
		Set operationId = ..DecisionOperationId(workspaceId, row.id)
		If (operationId '= "") && '..Ended(workspaceId, operationId) {
			Set result = {"decisionIssueId": (row.id), "state": "decided", "optionId": (row.selectedOption)}
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, row.generation, .operationId, "", "", "", "succeeded", correlationId, result))
		}
		If ##class(Contrast.Weather.Alert).RouteInForce() = "kpi" {
			Do ##class(Contrast.Handoff).Enqueue(workspaceId, row.generation, "humidity_flag_sync", "product_location", ..LocationId(), {}, correlationId)
		}
		Set outcome = "recorded"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit sc
}

/// A failure: any state that is not final to <code>failed</code>; the open operation fails with
/// <code>product_call_failed</code>; <code>productStatus</code> is set when <var>message</var> starts with one of the
/// product's issue statuses; <code>handoff_failed</code> is audited. The message itself is not stored here.
/// <var>cause</var> names what failed, as a shortage's failure names it, so the failed operation is read with a
/// sentence saying what failed and the retry offered.
ClassMethod RecordFailed(workspaceId As %String, decisionIssueId As %String, message As %String, correlationId As %String, Output outcome As %String, cause As %String = "") As %Status
{
	Set outcome = "", sc = $$$OK
	If '..Enter(workspaceId, .own, .entry) Set outcome = "busy" Quit $$$OK
	Try {
		Set row = ..Row(workspaceId, decisionIssueId, "failed", correlationId, .outcome)
		If outcome '= "" Quit
		If row.state = "failed" Set outcome = "already" Quit
		Do ..Fail(row, message, correlationId, cause)
		Set outcome = "recorded"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit sc
}

/// The choice <var>optionId</var> on humidity decision issue <var>decisionIssueId</var>, under the caller's lock and
/// inside its transaction. Refused, with nothing written and an error status carrying the API's code: an id that is not
/// a <code>dh-</code> id (<code>bad_request</code>), a row that is not a humidity decision issue of the base workspace
/// (<code>not_found</code>), one of another generation
/// (<code>generation_ended</code>), one <code>deciding</code> or <code>decided</code>
/// (<code>already_decided</code>), one in any other state but <code>awaiting_decision</code>
/// (<code>invalid_state</code> with its <code>state</code>), an option other than <code>inspect</code> and
/// <code>dismiss</code> (<code>option_not_legal</code>). Then, once: the choice, <var>comment</var>, who decided
/// (<var>actor</var>: <code>local</code> or <code>product</code>), where (<var>choiceSource</var>:
/// <code>panel</code> or <code>product_worklist</code>), when, and state <code>deciding</code>; the base workspace's
/// revision plus 1; <code>decision_recorded</code> audited; <code>decision_complete</code> queued; and an operation of
/// kind <code>decision</code>, returned in <var>operation</var> as the API's <code>Operation</code>.
ClassMethod RecordChoice(workspaceId As %String, generation As %Integer, decisionIssueId As %String, optionId As %String, comment As %String, actor As %String, choiceSource As %String, correlationId As %String, Output operation As %DynamicObject) As %Status
{
	Set operation = "", sc = $$$OK
	If ($Get(^||Contrast.Request("locked")) '= workspaceId) || ($TLevel = 0) {
		Quit ##class(Contrast.Engine).Error("server_error", , "a choice is recorded only under the workspace lock and inside the caller's transaction")
	}
	Try {
		Set workspace = ..Load("Contrast.Data.Workspace", workspaceId)
		If $Extract(decisionIssueId, 1, 3) '= "dh-" $$$ThrowStatus(##class(Contrast.Engine).Error("bad_request", , decisionIssueId_" is not the id of a humidity decision issue"))
		Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
		If '$IsObject(workspace) || (workspace.kind '= "base") || '$IsObject(row) || (row.subjectKind '= "humidity") {
			$$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no humidity decision issue "_decisionIssueId_" in workspace "_workspaceId))
		}
		If (workspace.generation '= generation) || (row.generation '= generation) {
			$$$ThrowStatus(##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (+workspace.generation)}, decisionIssueId_" is not of the workspace's current generation"))
		}
		If (row.state = "deciding") || (row.state = "decided") $$$ThrowStatus(##class(Contrast.Engine).Error("already_decided", , decisionIssueId_" is "_row.state))
		If row.state '= "awaiting_decision" $$$ThrowStatus(##class(Contrast.Engine).Error("invalid_state", {"state": (row.state)}, decisionIssueId_" is "_row.state))
		If ..Letter(optionId) = "" $$$ThrowStatus(##class(Contrast.Engine).Error("option_not_legal", , optionId_" is not an option of a humidity decision"))

		Set row.selectedOption = optionId, row.comment = $Extract(comment, 1, 500), row.decidedBy = actor
		Set row.choiceSource = choiceSource, row.decidedAt = ..Now(), row.state = "deciding"
		$$$ThrowOnError(row.%Save())
		&sql(UPDATE Contrast_Data.Workspace SET revision = revision + 1, decisionsTotal = decisionsTotal + 1 WHERE id = :workspaceId)
		If (SQLCODE '= 0) || (%ROWCOUNT '= 1) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the workspace revision was not moved: SQLCODE "_SQLCODE))
		Set detail = {"decisionIssueId": (row.id), "optionId": (optionId), "evidenceRevision": (row.evidenceRevision), "choiceSource": (choiceSource)}
		$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "decision_recorded", actor, correlationId, "decision_issue", row.id, detail))
		Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "decision_complete", "decision_issue", row.id, {}, correlationId)
		Set operationId = ""
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "decision", "decision_issue", row.id, "pending", correlationId))
		Set operation = ##class(Contrast.Shortage).OperationView(workspaceId, operationId)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The retry of a failed humidity decision issue, under the caller's lock and inside its transaction, with the same
/// steps as a shortage's (<method>Contrast.Shortage:Reopen</method>). The row goes back to the step <var>how</var>
/// names, with a fresh operation whose id is returned in <var>operationId</var>:
/// <ul>
/// <li><code>raise</code>: <code>raising</code> through the issue API, on the uid it already has on that route or else
/// the stable one (<method>Contrast.Weather.Alert:IssueUid</method>), with one raise hand-off, which finds an issue an
/// earlier attempt created and creates it otherwise. An alert of the KPI route with no issue, or whose issue the product
/// does not have, is raised this way, since the KPI raises no second issue for the warehouse;</li>
/// <li><code>replace</code>: the same, but a row of the issue API's route gets a uid of its own for this attempt
/// (<method>AttemptUid</method> with the new operation's id), so whatever still runs for the old issue names an issue no
/// row holds and moves nothing; the old issue is closed by a hand-off when <var>closeOld</var> is 1;</li>
/// <li><code>analyse</code>: <code>raising</code> with the same issue and route; the caller then asks the product for
/// one new analysis, and the analysis deadline runs from the new operation;</li>
/// <li><code>task</code>: <code>awaiting_decision</code> with the product's open decision task <var>taskId</var>, the
/// operation <code>succeeded</code> at once, and <code>analysis_completed</code> audited;</li>
/// <li><code>deciding</code>: the choice the row holds is sent again to the open task <var>taskId</var>: the row
/// <code>deciding</code>, a decision operation and one <code>decision_complete</code>.</li>
/// </ul>
/// In the first three a raise hand-off of the row that still waits is cancelled, so the attempt left behind cannot fail
/// this one. Every case but <code>task</code> and <code>deciding</code> audits <code>decision_issue_raised</code> with
/// <code>retry</code> naming the case. Only a <code>failed</code> humidity row is reopened; anything else is a
/// <code>server_error</code>, since the caller checks the state first. Until it is reopened a failed alert stays open, so
/// a newer damp spell waits behind it (<method>Contrast.Weather.Alert:Raise</method>).
ClassMethod Reopen(workspaceId As %String, decisionIssueId As %String, how As %String, taskId As %String, closeOld As %Boolean, correlationId As %String, Output operationId As %String) As %Status
{
	Set operationId = "", sc = $$$OK
	If ($Get(^||Contrast.Request("locked")) '= workspaceId) || ($TLevel = 0) {
		Quit ##class(Contrast.Engine).Error("server_error", , "a humidity alert is reopened only under the workspace lock and inside the caller's transaction")
	}
	Try {
		Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
		If '$IsObject(row) || (row.subjectKind '= "humidity") || (row.state '= "failed") || '$ListFind($ListBuild("raise", "replace", "analyse", "task", "deciding"), how) {
			$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "humidity decision issue "_decisionIssueId_" is not reopened by "_how))
		}
		Set generation = row.generation, oldUid = row.productIssueUid
		If how = "deciding" {
			If row.selectedOption = "" $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , decisionIssueId_" holds no choice to send again"))
			Set row.state = "deciding", row.workflowTaskId = taskId
			$$$ThrowOnError(row.%Save())
			Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "decision_complete", "decision_issue", row.id, {}, correlationId)
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "decision", "decision_issue", row.id, "pending", correlationId))
			Quit
		}
		If how = "task" {
			Set result = {"decisionIssueId": (row.id), "state": "awaiting_decision"}
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "analysis", "decision_issue", row.id, "succeeded", correlationId, result))
			Set row.state = "awaiting_decision", row.workflowTaskId = taskId, row.analysisOperationId = operationId
			$$$ThrowOnError(row.%Save())
			Set detail = {"decisionIssueId": (row.id), "retry": "task", "operationId": (operationId)}
			Do detail.%Set("workflowTaskId", taskId, $Select(taskId = "": "null", 1: "string"))
			$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "analysis_completed", "system", correlationId, "decision_issue", row.id, detail))
			Quit
		}
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "analysis", "decision_issue", row.id, "pending", correlationId))
		Set row.state = "raising", row.analysisOperationId = operationId
		// A raise hand-off of the attempt left behind that still waits would fail this attempt when its own window ends.
		Set up = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'cancelled' WHERE workspaceId = ? AND kind = 'humidity_issue_raise' AND objectType = 'decision_issue' AND objectId = ? AND state = 'queued'", workspaceId, row.id)
		If up.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(up.%SQLCODE, up.%Message)
		If how '= "analyse" {
			If (how = "replace") && (row.route = "api") {
				Set uid = ..AttemptUid(row, operationId)
			} Else {
				Set uid = $Select((row.route = "api") && (oldUid '= ""): oldUid, 1: ##class(Contrast.Weather.Alert).IssueUid(generation, row.episodeId))
			}
			Set row.route = "api", row.productIssueUid = uid, row.productStatus = "", row.workflowTaskId = "", row.linkedAt = ""
		}
		$$$ThrowOnError(row.%Save())
		If closeOld && (oldUid '= "") && (oldUid '= row.productIssueUid) {
			Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "decision_task_cancel", "product_issue", oldUid, {"note": "Contrast: replaced by a new attempt"}, correlationId)
		}
		If how '= "analyse" {
			Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "humidity_issue_raise", "decision_issue", row.id, {}, correlationId)
		}
		Set detail = {"decisionIssueId": (row.id), "issueUid": (row.productIssueUid), "route": (row.route), "retry": (how)}
		If oldUid '= row.productIssueUid Do detail.%Set("oldIssueUid", oldUid, $Select(oldUid = "": "null", 1: "string"))
		$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "decision_issue_raised", "system", correlationId, "decision_issue", row.id, detail))
	} Catch ex {
		Set sc = ex.AsStatus(), operationId = ""
	}
	Quit sc
}

/// The product uid of one retry's own issue for humidity decision issue <var>row</var>, the attempt named by
/// operation <var>operationId</var>: <code>CONTRAST-H-</code>, the installation id, a hyphen and the first 24
/// hexadecimal characters, upper case, of SHA-256 over the installation id, the workspace, the decision issue and the
/// operation, joined by bars. It never equals the stable uid, and it fits the issue's uid column.
ClassMethod AttemptUid(row As Contrast.Data.DecisionIssue, operationId As %String) As %String
{
	Set installation = $Get(^Contrast.Config("installationId"))
	Set text = installation_"|"_row.workspaceId_"|"_row.id_"|"_operationId
	Set hex = ##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHAHash(256, $ZConvert(text, "O", "UTF8")))
	Quit "CONTRAST-H-"_installation_"-"_$ZConvert($Extract(hex, 1, 24), "U")
}

// ---- The worker's failure points ----

/// The worker's call point after it has recorded a hand-off as failed, inside its transaction and under its lock: a
/// hand-off of a humidity decision issue fails that issue with the hand-off's last error, and a failed flag sync fails
/// the alert of the KPI route it was written for while that alert is still <code>raising</code>, since its KPI issue
/// will not come. Any other row is left alone.
ClassMethod HandoffFailed(handoff As Contrast.Data.Handoff) As %Status
{
	If handoff.kind = "humidity_flag_sync" Quit ..FlagSyncFailed(handoff)
	If (handoff.objectType '= "decision_issue") || ($Extract(handoff.objectId, 1, 3) '= "dh-") Quit $$$OK
	Set cause = $Case(handoff.kind, "humidity_issue_raise": "raise", "decision_complete": "decision", : "")
	Quit ..RecordFailed(handoff.workspaceId, handoff.objectId, handoff.lastError, handoff.correlationId, .outcome, cause)
}

/// Fails each alert of the KPI route still <code>raising</code> whose own flag sync is the failed hand-off
/// <var>handoff</var>.
ClassMethod FlagSyncFailed(handoff As Contrast.Data.Handoff) As %Status [ Private ]
{
	Set sc = $$$OK
	Try {
		Set sql = "SELECT id FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND generation = ? AND subjectKind = 'humidity' AND route = 'kpi' AND state = 'raising' AND correlationId = ?"
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, handoff.workspaceId, handoff.generation, handoff.correlationId)
		If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the alerts of a failed flag sync were not read: SQLCODE "_rs.%SQLCODE))
		While rs.%Next() {
			Set row = ..Load("Contrast.Data.DecisionIssue", handoff.workspaceId, rs.%GetData(1))
			If '$IsObject(row) Continue
			Set sync = ..OwnSync(row)
			If '$IsObject(sync) || (sync.id '= handoff.id) Continue
			// Its KPI issue will not come: the issue could not be raised in the product.
			$$$ThrowOnError(..RecordFailed(row.workspaceId, row.id, handoff.lastError, handoff.correlationId, .outcome, "raise"))
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The worker's call point at the start of every pass, outside any transaction: every humidity decision issue of its
/// workspace's current generation in <code>raising</code> or <code>analysing</code> whose analysis has had its 120 seconds since the product was asked
/// goes <code>failed</code>, and so does an alert of the KPI route still <code>raising</code> whose own flag sync
/// ended failed or cancelled with nothing to replace it; one row per lock and transaction. A lock not granted leaves
/// the row for the next pass. Never throws.
ClassMethod FailLateAnalyses() As %Status
{
	Set sc = $$$OK
	Try {
		// Rows a reset left in an ended generation are never late work of the current one.
		Set sql = "SELECT d.workspaceId, d.id FROM Contrast_Data.DecisionIssue d, Contrast_Data.Workspace w WHERE w.id = d.workspaceId AND w.generation = d.generation AND d.subjectKind = 'humidity' AND d.state IN ('raising', 'analysing')"
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql)
		If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the humidity analyses in flight were not read: SQLCODE "_rs.%SQLCODE))
		While rs.%Next() {
			Set workspaceId = rs.%GetData(1), decisionIssueId = rs.%GetData(2)
			Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
			If '$IsObject(row) || ('..IsLate(row) && '$IsObject(..LostSync(row))) Continue
			Set one = ..FailLate(workspaceId, decisionIssueId)
			If $$$ISERR(one) Set sc = $System.Status.AppendStatus(sc, one)
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Do ##class(Contrast.Log).Write("error", "late_analyses", "the late humidity analyses were not all failed: "_$Extract($System.Status.GetErrorText(sc), 1, 200))
	Quit sc
}

// ---- Helpers ----

/// Fails one late analysis under its own lock, when it is still late once the lock is held: by the deadline, or with
/// the last error of its lost flag sync.
ClassMethod FailLate(workspaceId As %String, decisionIssueId As %String) As %Status [ Private ]
{
	Set sc = $$$OK
	If '..Enter(workspaceId, .own, .entry) Quit $$$OK
	Try {
		Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
		Set workspace = ..Load("Contrast.Data.Workspace", workspaceId)
		If '$IsObject(row) || '$IsObject(workspace) || (workspace.generation '= row.generation) Quit
		If (row.state '= "raising") && (row.state '= "analysing") Quit
		Set lost = ..LostSync(row)
		If $IsObject(lost) Do ..Fail(row, lost.lastError, row.correlationId, "raise") Quit
		If '..IsLate(row) Quit
		Do ..Fail(row, "", row.correlationId, "deadline")
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit sc
}

/// Whether a row's analysis has had its seconds since the product was asked.
ClassMethod IsLate(row As Contrast.Data.DecisionIssue) As %Boolean [ Private ]
{
	Set start = ..AnalysisStart(row)
	If start = "" Quit 0
	Set operation = ..Load("Contrast.Data.Operation", row.workspaceId, row.analysisOperationId)
	// An analysis that started again after its deadline runs from its own operation.
	If $IsObject(operation) && (operation.createdAt ] start) Set start = operation.createdAt
	Quit ..Seconds(start, ..Now()) >= ..#ANALYSISSECONDS
}

/// When the product was asked for a row's analysis, "" while it has not been: for the issue API's route the first
/// attempt of its raise hand-off; for the KPI route the delivery of the row's own flag sync, or the row's
/// <code>raisedAt</code> when it has none.
ClassMethod AnalysisStart(row As Contrast.Data.DecisionIssue) As %String [ Private ]
{
	If row.route = "api" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT firstAttemptAt FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'humidity_issue_raise' AND objectId = ? ORDER BY createdAt DESC", row.workspaceId, row.id)
		Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
	}
	Set sync = ..OwnSync(row)
	If '$IsObject(sync) Quit row.raisedAt
	Quit sync.deliveredAt
}

/// The flag sync written with an alert of the KPI route: of its generation and correlation id, written at or after
/// its raise, and followed to the later row that replaced it while it was queued. "" when there is none. Another
/// alert's or a decision's flag sync never stands in for it.
ClassMethod OwnSync(row As Contrast.Data.DecisionIssue) As Contrast.Data.Handoff [ Private ]
{
	If row.route '= "kpi" Quit ""
	Set sql = "SELECT TOP 1 id FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation = ? AND kind = 'humidity_flag_sync' AND objectType = 'product_location' AND objectId = ? AND correlationId = ? AND createdAt >= ? ORDER BY createdAt, ID"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, row.workspaceId, row.generation, ..LocationId(), row.correlationId, row.raisedAt)
	If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the flag sync of "_row.id_" was not read: SQLCODE "_rs.%SQLCODE))
	If 'rs.%Next() Quit ""
	Set sync = ..Load("Contrast.Data.Handoff", row.workspaceId, rs.%GetData(1))
	// A queued sync is replaced by a later one of the same location; the chain is short, and bounded here.
	For hop = 1:1:20 {
		If '$IsObject(sync) || (sync.state '= "cancelled") || (sync.replacedById = "") Quit
		Set sync = ..Load("Contrast.Data.Handoff", row.workspaceId, sync.replacedById)
	}
	Quit sync
}

/// The own flag sync of an alert of the KPI route still <code>raising</code> with no issue when it ended failed, or
/// cancelled with nothing to replace it, so its KPI issue will not come; otherwise "". An alert that has its issue,
/// one the retry sent back to <code>raising</code> for a new analysis, waits on no KPI.
ClassMethod LostSync(row As Contrast.Data.DecisionIssue) As Contrast.Data.Handoff [ Private ]
{
	If (row.route '= "kpi") || (row.state '= "raising") || (row.productIssueUid '= "") Quit ""
	Set sync = ..OwnSync(row)
	If '$IsObject(sync) Quit ""
	If (sync.state = "failed") || ((sync.state = "cancelled") && (sync.replacedById = "")) Quit sync
	Quit ""
}

/// Links a damp-spell KPI issue <var>issueUid</var> of the product, under the base workspace's lock. A row that holds
/// the issue's uid once the lock is granted was linked by another start of the same issue that held the lock first:
/// nothing is written and the answer is <code>linked</code>, with <var>row</var> that row. When the issue is
/// not closed and the base workspace's current generation has a humidity alert of the KPI route with no issue, still
/// <code>raising</code> or failed by the analysis deadline before any choice (on a slow machine the product's analysis
/// can start just after its 120 seconds), that row takes the issue's uid and its analysis starts (answer
/// <code>go</code>, <var>row</var> the row). An alert failed for any other reason waits for the operator's retry. Otherwise nothing of ours wants the issue: a cancel closes it as not
/// needed, once for each uid (answer <code>stop</code>). Either way the warehouse is recorded as having had a KPI
/// issue, since that issue blocks the KPI for it.
ClassMethod Link(issueUid As %String, status As %String, Output row As Contrast.Data.DecisionIssue) As %String [ Private ]
{
	Set row = "", sc = $$$OK, answer = "stop", locationId = ..LocationId()
	If '..Enter("base", .own, .entry) Quit "retry"
	Try {
		Set linked = ..Find(issueUid)
		If $IsObject(linked) Set row = linked, answer = "linked" Quit
		Set workspace = ..Load("Contrast.Data.Workspace", "base")
		If '$IsObject(workspace) Quit
		Set generation = workspace.generation, found = ""
		If $ZConvert(status, "L") '= "closed" {
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND generation = ? AND subjectKind = 'humidity' AND route = 'kpi' AND state IN ('raising', 'failed') AND productIssueUid IS NULL ORDER BY raisedAt DESC, ID DESC", generation)
			If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the humidity alerts were not read: SQLCODE "_rs.%SQLCODE))
			While (found = "") && rs.%Next() {
				Set candidate = ..Load("Contrast.Data.DecisionIssue", "base", rs.%GetData(1))
				If '$IsObject(candidate) Continue
				If (candidate.state = "raising") || ((candidate.selectedOption = "") && ..FailedByDeadline(candidate)) Set found = candidate.id
			}
		}
		If found '= "" {
			Set row = ..Load("Contrast.Data.DecisionIssue", "base", found)
			Set row.productIssueUid = issueUid
			$$$ThrowOnError(row.%Save())
			$$$ThrowOnError(..RecordAnalysing("base", found, "", row.correlationId, .outcome))
			If outcome '= "recorded" $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , found_" did not start its analysis: "_outcome))
			Set ^Contrast.KpiIssued("Location", locationId) = issueUid
			Set detail = {"decisionIssueId": (found), "issueUid": (issueUid), "route": "kpi"}
			$$$ThrowOnError(##class(Contrast.Engine).Audit("base", generation, "decision_issue_raised", "system", row.correlationId, "decision_issue", found, detail))
			Set answer = "go"
			Quit
		}
		If $Get(^Contrast.KpiIssued("Location", locationId)) = issueUid Quit
		Set ^Contrast.KpiIssued("Location", locationId) = issueUid
		Set cid = ##class(Contrast.API.Errors).NewCid()
		Do ##class(Contrast.Handoff).Enqueue("base", generation, "decision_task_cancel", "product_issue", issueUid, {"note": (..#NOTNEEDED)}, cid)
		Do ##class(Contrast.Log).Write("info", "kpi_issue_not_linked", "the damp-spell issue "_issueUid_" of "_locationId_" has no humidity alert waiting for it, so it is closed as not needed", cid, "base", generation)
	} Catch ex {
		Set sc = ex.AsStatus(), answer = "stop", row = ""
		Do ##class(Contrast.Log).Write("error", "callback_failed", "the begin callback of the humidity analysis failed to link issue "_issueUid_": "_$Extract($System.Status.GetErrorText(sc), 1, 200))
	}
	Do ..Leave("base", own, entry, sc)
	Quit answer
}

/// Whether the product issue the five fields describe is one the damp-spell KPI raised for the warehouse.
ClassMethod Ours(impactedObjectType As %String, impactedObjectId As %String, triggerType As %String, triggerObjectId As %String) As %Boolean [ Private ]
{
	Quit ($ZConvert(triggerType, "L") = "kpi") && ($ZConvert(triggerObjectId, "L") = $ZConvert(..#KPI, "L")) && (impactedObjectType = "Location") && (impactedObjectId = ..LocationId())
}

/// The humidity row of a product issue uid, or "".
ClassMethod Find(issueUid As %String) As Contrast.Data.DecisionIssue [ Private ]
{
	Set row = $Select(issueUid = "": "", 1: ##class(Contrast.Data.DecisionIssue).ProductIssueUidIdxOpen(issueUid, 0))
	If $IsObject(row) Do row.%Reload()
	If $IsObject(row) && (row.subjectKind '= "humidity") Set row = ""
	Quit row
}

/// The humidity row of a product issue uid; for none, one warning and "".
ClassMethod ByUid(issueUid As %String, kind As %String) As Contrast.Data.DecisionIssue [ Private ]
{
	Set row = ..Find(issueUid)
	If '$IsObject(row) Do ##class(Contrast.Log).Write("warn", "unknown_issue", "a "_kind_" callback of the humidity analysis named an issue of no humidity alert of ours")
	Quit row
}

/// The damp spell's evidence for row <var>row</var>, read only: <code>{episodeId, source, firstHourAt, lastHourAt,
/// hours, peakPct, thresholdPct, minHours, locationId, locationName, timeZone, planningDate, lots, units}</code>, where
/// <code>lots</code> and <code>units</code> count the lots stored at the warehouse that have an expiry date and are not
/// expired on the base workspace's planning date.
ClassMethod Bundle(row As Contrast.Data.DecisionIssue, Output bundle As %DynamicObject) As %Status [ Private ]
{
	Set bundle = "", sc = $$$OK
	Try {
		Set episode = ..Load("Contrast.Data.ExposureEpisode", row.episodeId)
		If '$IsObject(episode) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no exposure episode "_row.episodeId))
		Set workspace = ..Load("Contrast.Data.Workspace", row.workspaceId)
		If '$IsObject(workspace) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no workspace "_row.workspaceId))
		Set locationId = ..LocationId(), name = ""
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Location WHERE uid = ?", locationId)
		If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the location was not read: SQLCODE "_rs.%SQLCODE))
		If rs.%Next() Set name = rs.%GetData(1)
		Set day = $ZDate(workspace.planningDate, 3)
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*), SUM(quantity) FROM SC_Data.ProductInventory WHERE siteLocationId = ? AND expirationDate IS NOT NULL AND expirationDate >= ? AND "_##class(Contrast.Handoff.ReceiptMirror).NotOurs(), locationId, day_" 00:00:00")
		If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the lots were not read: SQLCODE "_rs.%SQLCODE))
		Set (lots, units) = 0
		If rs.%Next() Set lots = +rs.%GetData(1), units = +rs.%GetData(2)
		Set bundle = {"episodeId": (episode.id), "source": (episode.source), "firstHourAt": (episode.firstHourAt), "lastHourAt": (episode.lastHourAt)}
		Do bundle.%Set("hours", episode.hours, "number"), bundle.%Set("peakPct", episode.peakPct, "number")
		Do bundle.%Set("thresholdPct", episode.thresholdPct, "number"), bundle.%Set("minHours", episode.minHours, "number")
		Do bundle.%Set("locationId", locationId), bundle.%Set("locationName", name), bundle.%Set("timeZone", workspace.timeZone)
		Do bundle.%Set("planningDate", day), bundle.%Set("lots", lots, "number"), bundle.%Set("units", units, "number")
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The SHA-256 of a bundle's JSON, as 64 lower-case hexadecimal characters.
ClassMethod Hash(bundle As %DynamicObject) As %String [ Private ]
{
	Set hex = ##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHAHash(256, $ZConvert(bundle.%ToJSON(), "O", "UTF8")))
	Quit $ZConvert(hex, "L")
}

/// The warehouse's name in a sentence, or its id when the product holds no name.
ClassMethod Place(bundle As %DynamicObject) As %String [ Private ]
{
	Quit $Select(bundle.locationName '= "": bundle.locationName, 1: bundle.locationId)
}

/// When the damp spell began, in the warehouse's time zone, as <code>HH:MM ddd d Mon</code>.
ClassMethod Since(bundle As %DynamicObject) As %String [ Private ]
{
	Quit ..LocalMoment(bundle.firstHourAt, bundle.timeZone)
}

/// The answer of a callback whose evidence could not be read: the analysis is failed and the callback answers
/// <code>stop</code>.
ClassMethod Unread(row As Contrast.Data.DecisionIssue, kind As %String) As %String [ Private ]
{
	Do ##class(Contrast.Log).Write("error", "evidence_not_built", "the damp spell's evidence of "_row.id_" was not read for the "_kind_" callback", row.correlationId, row.workspaceId, row.generation)
	Set one = ..RecordFailed(row.workspaceId, row.id, "", row.correlationId, .outcome, "evidence")
	Quit "stop"
}

/// The id of the open decision task whose subject is exactly <var>subject</var>, never the inspection task that may
/// share it; "" when none is found, or when the lookup fails, which is logged.
ClassMethod TaskId(subject As %String) As %String [ Private ]
{
	Try {
		Set id = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision")
	} Catch ex {
		Set id = ""
		Do ##class(Contrast.Log).Write("warn", "task_lookup", "the humidity decision task was not looked up: "_$System.Status.GetOneErrorText(ex.AsStatus()))
	}
	Quit id
}

/// The id of the inspection task whose subject is exactly <var>subject</var>, open or completed; "" when none. A lookup
/// that fails throws, so no second task is sent on a guess.
ClassMethod Inspection(subject As %String) As %String [ Private ]
{
	Quit ##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection", 1)
}

/// A callback's answer from a status and an outcome: <code>go</code>, <code>stop</code> or <code>retry</code>. A fault
/// of ours is logged and answers <code>stop</code>.
ClassMethod Answer(sc As %Status, outcome As %String, kind As %String, row As Contrast.Data.DecisionIssue) As %String [ Private ]
{
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "callback_failed", "the "_kind_" callback of "_row.id_" failed: "_$Extract($System.Status.GetErrorText(sc), 1, 200), row.correlationId, row.workspaceId, row.generation)
		Quit "stop"
	}
	Quit $Case(outcome, "recorded": "go", "already": "go", "busy": "retry", : "stop")
}

/// Opens a transition's writes: under the lock and transaction the caller already holds, or under its own lock and in
/// its own transaction. Returns 0 when the lock was not granted.
ClassMethod Enter(workspaceId As %String, Output own As %Boolean, Output entry As %Integer) As %Boolean [ Private ]
{
	Set own = 0, entry = $TLevel
	If ($Get(^||Contrast.Request("locked")) = workspaceId) && ($TLevel > 0) Quit 1
	If '##class(Contrast.Workspace).Lock(workspaceId) Quit 0
	Set own = 1
	TStart
	Quit 1
}

/// Closes what <method>Enter</method> opened: commits, or rolls back to the entry level on an error, and unlocks.
/// Under the caller's lock it leaves both to the caller.
ClassMethod Leave(workspaceId As %String, own As %Boolean, entry As %Integer, sc As %Status) [ Private ]
{
	If 'own Quit
	If $$$ISOK(sc) {
		TCommit:$TLevel>entry
	}
	While $TLevel > entry {
		TRollback 1
	}
	Do ##class(Contrast.Workspace).Unlock(workspaceId)
}

/// Opens a humidity decision issue under the lock for a transition. <var>outcome</var> stays "" when the work may go
/// on; <code>ended</code> when the row's generation ended or the workspace expired (<code>late_work_refused</code>
/// audited once in the current generation); <code>final</code> when the row is decided or cancelled, when its
/// evidence revision is not <var>evidenceRevision</var> (when given), when its state is not <var>wantState</var>
/// (when given), or when it no longer holds the product issue <var>issueUid</var> (when given). A refusal other than a
/// final row is audited as late work, once.
ClassMethod Row(workspaceId As %String, decisionIssueId As %String, kind As %String, correlationId As %String, Output outcome As %String, evidenceRevision As %Integer = "", wantState As %String = "", issueUid As %String = "") As Contrast.Data.DecisionIssue [ Private ]
{
	Set outcome = ""
	Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
	If '$IsObject(row) || (row.subjectKind '= "humidity") $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no humidity decision issue "_decisionIssueId))
	Set workspace = ..Load("Contrast.Data.Workspace", workspaceId)
	If '$IsObject(workspace) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no workspace "_workspaceId))
	If (workspace.generation '= row.generation) || (workspace.state '= "active") {
		Do ..Late(row, kind, correlationId, workspace.generation)
		Set outcome = "ended"
		Quit row
	}
	If ..IsFinal(row.state) Set outcome = "final" Quit row
	Set stale = (evidenceRevision '= "") && (row.evidenceRevision '= evidenceRevision)
	If (issueUid '= "") && (row.productIssueUid '= issueUid) Set stale = 1
	If stale || ((wantState '= "") && (row.state '= wantState)) {
		Do ..Refused(row, kind, correlationId)
		Set outcome = "final"
	}
	Quit row
}

/// Audits late work refused on a row of an ended generation, in the workspace's current generation, unless the same
/// callback was already refused for that row. The detail names the row's decision task (null when it is not known).
ClassMethod Late(row As Contrast.Data.DecisionIssue, kind As %String, correlationId As %String, generation As %Integer) [ Private ]
{
	If ..AlreadyRefused(row, kind) Quit
	Set detail = {"kind": (kind), "generation": (row.generation)}
	Do detail.%Set("workflowTaskId", row.workflowTaskId, $Select(row.workflowTaskId = "": "null", 1: "string"))
	$$$ThrowOnError(##class(Contrast.Engine).Audit(row.workspaceId, generation, "late_work_refused", "system", correlationId, "decision_issue", row.id, detail))
}

/// Audits late work refused on a row of the current generation, unless the same callback was already refused for it,
/// naming its decision task as the ended generation's audit does.
ClassMethod Refused(row As Contrast.Data.DecisionIssue, kind As %String, correlationId As %String) [ Private ]
{
	If ..AlreadyRefused(row, kind) Quit
	Set detail = {"kind": (kind), "generation": (row.generation), "state": (row.state)}
	Do detail.%Set("workflowTaskId", row.workflowTaskId, $Select(row.workflowTaskId = "": "null", 1: "string"))
	$$$ThrowOnError(##class(Contrast.Engine).Audit(row.workspaceId, row.generation, "late_work_refused", "system", correlationId, "decision_issue", row.id, detail))
}

/// Whether late work of callback <var>kind</var> was already audited for row <var>row</var>, so a callback delivered
/// twice writes one audit.
ClassMethod AlreadyRefused(row As Contrast.Data.DecisionIssue, kind As %String) As %Boolean [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'late_work_refused' AND objectType = 'decision_issue' AND objectId = ?", row.workspaceId, row.id)
	If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the refusals were not read: SQLCODE "_rs.%SQLCODE))
	Set found = 0
	While 'found && rs.%Next() {
		Set detail = {}.%FromJSON(rs.%GetData(1))
		Set found = (detail.kind = kind) && (detail.generation = row.generation)
	}
	Quit found
}

/// Writes a failure on a row that is not final, under the lock and inside the transaction.
/// <var>cause</var> names what failed in the audit's detail (<code>deadline</code> marks a failure by the analysis
/// deadline), with the operation this failure ended, so that the operation is read with a sentence saying what failed.
ClassMethod Fail(row As Contrast.Data.DecisionIssue, message As %String, correlationId As %String, cause As %String = "") [ Private ]
{
	Set from = row.state, ended = ""
	Set operationId = $Select(from = "deciding": ..DecisionOperationId(row.workspaceId, row.id), 1: row.analysisOperationId)
	If (operationId '= "") && '..Ended(row.workspaceId, operationId) {
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(row.workspaceId, row.generation, .operationId, "", "", "", "failed", correlationId, "", "product_call_failed"))
		Set ended = operationId
	}
	Set status = ..ProductStatus(message)
	If status '= "" Set row.productStatus = status
	Set row.state = "failed"
	$$$ThrowOnError(row.%Save())
	Set detail = {"kind": ($Select(from = "deciding": "decision", 1: "analysis")), "state": (from)}
	If cause '= "" Set detail.cause = cause
	If ended '= "" Set detail.operationId = ended
	$$$ThrowOnError(##class(Contrast.Engine).Audit(row.workspaceId, row.generation, "handoff_failed", "system", correlationId, "decision_issue", row.id, detail))
}

/// Whether the newest failure audited for a row was the analysis deadline's.
ClassMethod FailedByDeadline(row As Contrast.Data.DecisionIssue) As %Boolean [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND generation = ? AND type = 'handoff_failed' AND objectType = 'decision_issue' AND objectId = ? ORDER BY seq DESC", row.workspaceId, row.generation, row.id)
	If (rs.%SQLCODE < 0) || 'rs.%Next() Quit 0
	Set detail = {}.%FromJSON(rs.%GetData(1))
	Quit (detail.cause = "deadline") && (detail.kind = "analysis")
}

/// The product issue status a message starts with, or "".
ClassMethod ProductStatus(message As %String) As %String [ Private ]
{
	Set text = $ZConvert($ZStrip(message, "<W"), "L")
	// A message of the product calls starts with the HTTP status; the status text may follow it.
	If $Piece(text, " ") ? 3N Set text = $Piece(text, " ", 2, *)
	Set statuses = $Parameter("Contrast.Shortage", "PRODUCTSTATUSES")
	For i = 1:1:$Length(statuses, ",") {
		Set status = $Piece(statuses, ",", i)
		If $Extract(text, 1, $Length(status)) = status Return status
	}
	Quit ""
}

/// The address of Contrast's page, where a humidity decision is made, as the start's ready line gives it. On the
/// Docker route the page is published by the web gateway at <code>CONTRAST_BIND_ADDRESS</code> and
/// <code>CONTRAST_WEB_PORT</code>: <code>http://localhost:&lt;port&gt;/contrast/</code> while the bind address is a
/// loopback or every address, else that address in place of <code>localhost</code> (an IPv6 address in brackets,
/// given with or without them), and port 8080 when the setting is not a port number. On the package manager's route
/// the page is served by the instance's own web server, whose host only the reader knows:
/// <code>/contrast/index.html at this instance's Management Portal address</code>.
ClassMethod PageAddress() As %String
{
	If $Get(^Contrast.Config("route")) '= "docker" Quit "/contrast/index.html at this instance's Management Portal address"
	Set port = "", bind = ""
	Try {
		Set port = ##class(Contrast.Setup).Setting("CONTRAST_WEB_PORT")
		Set bind = ##class(Contrast.Setup).Setting("CONTRAST_BIND_ADDRESS")
	} Catch ex {
	}
	If port '? 1.5N Set port = 8080
	Set host = $ZStrip(bind, "<>W")
	// An IPv6 address may be given in brackets, as in an address; the rule reads it without them.
	If ($Extract(host) = "[") && ($Extract(host, *) = "]") Set host = $Extract(host, 2, *-1)
	If (host = "") || (host = "0.0.0.0") || (host = "::") || (host = "::1") || (host = "localhost") || ($Piece(host, ".") = "127") {
		Set host = "localhost"
	} ElseIf host [ ":" {
		Set host = "["_host_"]"
	}
	Quit "http://"_host_":"_port_"/contrast/"
}

/// The address of Contrast's page as a humidity task's message gives it. On the public demo (<code>CONTRAST_DEMO</code>
/// 1) the instance is published at an address inside the demo's host, which no visitor can reach and none should read,
/// so the message gives the page's path, <code>/contrast/</code>, which is the page under the demo's own address.
/// Otherwise the page's address (<method>PageAddress</method>), as the start's ready line gives it.
ClassMethod TaskAddress() As %String
{
	Set demo = 0
	Try {
		Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
	} Catch ex {
	}
	If demo Quit "/contrast/"
	Quit ..PageAddress()
}

/// The warehouse's location id.
ClassMethod LocationId() As %String [ Private ]
{
	Quit ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
}

/// The letter of a humidity option: <code>inspect</code> A, <code>dismiss</code> B; "" for any other.
ClassMethod Letter(optionId As %String) As %String
{
	Quit $Case(optionId, "inspect": "A", "dismiss": "B", : "")
}

/// The humidity option of a letter: A <code>inspect</code>, B <code>dismiss</code>; "" for any other.
ClassMethod OptionOfLetter(letter As %String) As %String
{
	Quit $Case(letter, "A": "inspect", "B": "dismiss", : "")
}

/// The label of a humidity option.
ClassMethod Label(optionId As %String) As %String [ Private ]
{
	Quit $Case(optionId, "inspect": "Inspect", "dismiss": "Dismiss", : "")
}

/// The sentence beside a humidity option's label.
ClassMethod Description(optionId As %String) As %String [ Private ]
{
	Quit $Case(optionId, "inspect": "Inspect the stock that may have been exposed", "dismiss": "Choose not to inspect", : "")
}

ClassMethod IsFinal(state As %String) As %Boolean [ Private ]
{
	Quit ..#FINALSTATES [ (","_state_",")
}

/// Whether an operation has ended (or does not exist).
ClassMethod Ended(workspaceId As %String, operationId As %String) As %Boolean [ Private ]
{
	Set row = ..Load("Contrast.Data.Operation", workspaceId, operationId)
	If '$IsObject(row) Quit 1
	Quit (row.state = "succeeded") || (row.state = "failed")
}

/// The id of the newest decision operation of a decision issue, "" when there is none.
ClassMethod DecisionOperationId(workspaceId As %String, decisionIssueId As %String) As %String [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.Operation WHERE workspaceId = ? AND kind = 'decision' AND objectType = 'decision_issue' AND objectId = ? ORDER BY createdAt DESC, ID DESC", workspaceId, decisionIssueId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// Opens a row of <var>class</var> by its key index and reads it again from the database, so a copy this process
/// already holds is never used stale. "" for none.
ClassMethod Load(class As %String, keys...) As %Persistent [ Private ]
{
	Set row = $ClassMethod(class, "KeyIdxOpen", keys...)
	If $IsObject(row) $$$ThrowOnError(row.%Reload())
	Quit row
}

/// UTC now, as a timestamp.
ClassMethod Now() As %String [ Private ]
{
	Quit $ZDateTime($ZTimeStamp, 3, 1, 0)
}

/// The whole seconds from one timestamp to another.
ClassMethod Seconds(from As %String, to As %String) As %Integer [ Private ]
{
	Set a = $ZDateTimeH($Extract(from, 1, 19), 3), b = $ZDateTimeH($Extract(to, 1, 19), 3)
	Quit (($Piece(b, ",") - $Piece(a, ",")) * 86400) + ($Piece(b, ",", 2) - $Piece(a, ",", 2))
}

/// A UTC timestamp in a time zone, as <code>HH:MM ddd d Mon</code> (for example <code>22:00 Thu 10 Dec</code>).
ClassMethod LocalMoment(timestamp As %String, zone As %String) As %String [ Language = python ]
{
    import datetime
    import zoneinfo
    moment = datetime.datetime.strptime(str(timestamp)[:19], "%Y-%m-%d %H:%M:%S").replace(tzinfo=datetime.timezone.utc)
    local = moment.astimezone(zoneinfo.ZoneInfo(str(zone)))
    return local.strftime("%H:%M %a ") + str(local.day) + local.strftime(" %b")
}


/// The inspection process reports the answer of inspection task <var>taskId</var> of the humidity decision of product
/// issue <var>issueUid</var>: <var>action</var> <code>Done</code> or <code>Withdrawn</code>, given by the workflow user
/// <var>userName</var>. Under the lock, once per task: one <code>inspection_answered</code> audit row naming the task,
/// the answer and the user (actor <code>local</code> for <code>contrast_sam</code>, the user Contrast answers for, and
/// <code>product</code> for a member of the role who answered in the product's own inbox), and for <code>Done</code>
/// the time on the decision, <code>inspectedAt</code>. A decision of an ended generation or an expired workspace, as
/// after a reset that withdrew the task, records only the late work's audit; an answer already recorded for the task
/// writes nothing. Answers <code>go</code>, <code>stop</code> (no humidity decision of ours, a decision not decided
/// with <code>inspect</code>, or any other action) or <code>retry</code> (the lock was not granted).
ClassMethod InspectionAnswered(issueUid As %String, action As %String, userName As %String, taskId As %String) As %String
{
	Set row = ..ByUid(issueUid, "inspection answer")
	If '$IsObject(row) Quit "stop"
	If (action '= "Done") && (action '= "Withdrawn") Quit "stop"
	Set workspaceId = row.workspaceId, sc = $$$OK, outcome = ""
	If '..Enter(workspaceId, .own, .entry) Quit "retry"
	Try {
		Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, row.id)
		Set workspace = ..Load("Contrast.Data.Workspace", workspaceId)
		If '$IsObject(workspace) || (workspace.generation '= row.generation) || (workspace.state '= "active") {
			Do ..Late(row, "inspection_answered", row.correlationId, $Select($IsObject(workspace): workspace.generation, 1: row.generation))
			Set outcome = "ended"
			Quit
		}
		If row.selectedOption '= "inspect" Set outcome = "final" Quit
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND generation = ? AND type = 'inspection_answered' AND objectType = 'decision_issue' AND objectId = ?", workspaceId, row.generation, row.id)
		If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the inspection answers were not read: SQLCODE "_rs.%SQLCODE))
		While rs.%Next() {
			If ({}.%FromJSON(rs.%GetData(1)).taskId = taskId) Set outcome = "already" Quit
		}
		Quit:outcome'=""
		If action = "Done" {
			Set row.inspectedAt = ..Now()
			$$$ThrowOnError(row.%Save())
		}
		Set detail = {"taskId": (taskId _ ""), "answer": (action)}
		Do detail.%Set("userName", userName, $Select(userName = "": "null", 1: "string"))
		$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, row.generation, "inspection_answered", $Select(userName = "contrast_sam": "local", 1: "product"), row.correlationId, "decision_issue", row.id, detail))
		Set outcome = "recorded"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit ..Answer(sc, outcome, "inspection answer", row)
}

}
