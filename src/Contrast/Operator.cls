/// Commands for an administrator at the terminal, for developers and for recording a demonstration again. None of
/// the commands is reachable from a web path; the parts of <method>RetryDecisionIssue</method> are also the steps of
/// the page's "Try again" on a shortage's decision and on the humidity decision, whose routes call them one by one.
/// <p>Each answers a <code>%Status</code>; a refusal is made with <method>Contrast.Engine.Error</method>, so a caller
/// reads its code with <method>Contrast.Engine.ErrorCode</method>.</p>
Class Contrast.Operator [ Abstract ]
{

/// Sends the failed hand-off <var>handoffId</var> of workspace <var>workspaceId</var> again: under the workspace
/// lock the row goes back to <code>queued</code> with <code>attempts</code> 0 and <code>firstAttemptAt</code> and
/// <code>firstNotYetAt</code> cleared, so a deadline counted from the first attempt, and a window counted from the
/// first "not yet", runs again from the retry's. No other field changes:
/// <code>nextAttemptAt</code> keeps the time the row was last due, and the worker takes a queued row once that time
/// has passed.
/// <p>Refusals, with nothing written: <code>not_found</code> when the workspace or the hand-off does not exist;
/// <code>workspace_busy</code> when the lock is not granted in <code>CONTRAST_LOCK_WAIT_SECONDS</code>;
/// <code>invalid_state</code>, <code>details.state</code> the row's state, when the row is not <code>failed</code>.
/// A failed row of an earlier generation is refused with <code>generation_ended</code>,
/// <code>details.currentGeneration</code> the workspace's, and the audit row <code>late_work_refused</code> is
/// written in the current generation.</p>
/// <p>For example, in the <code>SC</code> namespace: <code>Set sc = ##class(Contrast.Operator).RetryHandoff("base",
/// "ho-1-4") Write $Select(sc: "queued again", 1: $System.Status.GetErrorText(sc)), !</code>.</p>
ClassMethod RetryHandoff(workspaceId As %String, handoffId As %String) As %Status
{
	If '##class(Contrast.Data.Workspace).KeyIdxExists(workspaceId) {
		Quit ##class(Contrast.Engine).Error("not_found", , "There is no such workspace.")
	}
	If '##class(Contrast.Workspace).Lock(workspaceId, .generation) {
		Quit ##class(Contrast.Engine).Error("workspace_busy", , "The workspace is busy; try again.")
	}
	Set sc = $$$OK, level = $TLevel
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %ID AS rid, generation, kind, state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", workspaceId, handoffId)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		If 'rs.%Next() {
			Set sc = ##class(Contrast.Engine).Error("not_found", , "There is no such hand-off in this workspace.")
			Quit
		}
		If rs.state '= "failed" {
			Set sc = ##class(Contrast.Engine).Error("invalid_state", {"state": (rs.state)}, "Only a failed hand-off can be sent again.")
			Quit
		}
		Set cid = ##class(Contrast.API.Errors).NewCid()
		TStart
		If rs.generation '= generation {
			$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "late_work_refused", "system", cid, "handoff", handoffId, {"kind": (rs.kind), "generation": (rs.generation)}))
			TCommit
			Set sc = ##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (generation)}, "This hand-off belongs to a generation the workspace has left.")
			Quit
		}
		Set up = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'queued', attempts = 0, firstAttemptAt = NULL, firstNotYetAt = NULL WHERE %ID = ? AND state = 'failed'", rs.rid)
		If up.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(up.%SQLCODE, up.%Message)
		TCommit
	} Catch ex {
		While $TLevel > level { TRollback 1 }
		Set sc = ex.AsStatus()
	}
	Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit sc
}

/// Tries a failed decision issue again, a shortage's or the humidity decision's, as the page's "Try again" does
/// through its route: an administrator's form at the terminal, for decision issue <var>decisionIssueId</var> of
/// workspace <var>workspaceId</var> at its own evidence revision. It reads the product's issue first, with no lock held
/// (<method>RetryRead</method>), then under the workspace lock and in one transaction checks the row and reopens it
/// (<method>RetryUnderLock</method>), then, when the retry is a new analysis of the same issue, asks the product for it
/// (<method>RetryAfter</method>). The refusals are those of the route, each with its sentence; nothing is written on
/// a refusal.
/// <p>For example, in the <code>SC</code> namespace: <code>Set sc = ##class(Contrast.Operator).RetryDecisionIssue("base",
/// "di-1-PART001-1-r1") Write $Select(sc: "tried again", 1: $System.Status.GetErrorText(sc)), !</code>.</p>
ClassMethod RetryDecisionIssue(workspaceId As %String, decisionIssueId As %String) As %Status
{
	If '##class(Contrast.Data.Workspace).KeyIdxExists(workspaceId) {
		Quit ##class(Contrast.Engine).Error("not_found", , "There is no such workspace.")
	}
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(workspaceId, decisionIssueId, 0)
	If '$IsObject(row) Quit ##class(Contrast.Engine).Error("not_found", , $Select(..IsHumidity(decisionIssueId): "There is no humidity decision by that name.", 1: "That decision is not open for this shortage."))
	Set episodeId = row.episodeId, evidenceRevision = row.evidenceRevision, cid = ##class(Contrast.API.Errors).NewCid()
	Set sc = ..RetryRead(workspaceId, decisionIssueId, cid, .read, episodeId)
	If $$$ISERR(sc) Quit sc
	If '##class(Contrast.Workspace).Lock(workspaceId, .generation) {
		Quit ##class(Contrast.Engine).Error("workspace_busy", , "The workspace is busy; try again.")
	}
	Set level = $TLevel, after = ""
	Try {
		TStart
		Set sc = ..RetryUnderLock(workspaceId, generation, episodeId, decisionIssueId, evidenceRevision, read, cid, .operation, .after)
		If $$$ISOK(sc) {
			TCommit
		} Else {
			TRollback 1
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > level { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(workspaceId)
	If $$$ISOK(sc) Do ..RetryAfter(workspaceId, decisionIssueId, after, cid, operation.operationId)
	Quit sc
}

/// What the retry of decision issue <var>decisionIssueId</var> needs to know of the product, read before any lock is
/// taken, in <var>read</var>: <code>checked</code> 1 when the row was <code>failed</code> at the read, <code>uid</code>
/// the product uid it had then, and for a row with a uid the product's answer: <code>code</code> (the HTTP status),
/// <code>status</code> and <code>analysis</code> (the issue's status and its latest analysis's), <code>running</code>
/// 1 while the product's analysis of the issue still runs, and <code>taskId</code>, the open decision task of the row
/// while the issue reads <code>workflow</code>. A row that is gone, not failed, or not of episode <var>episodeId</var>
/// (when given) is read no further, and its retry is refused under the lock. A read the product does not answer, or
/// answers with an error, refuses the retry with <code>product_call_failed</code>, since nothing can be chosen without
/// it. A shortage's row that holds a choice made on the page, whose issue the product has closed with that very choice
/// (resolution <code>bpl</code>), is recorded decided here (<method>Contrast.Shortage:RecordDecided</method>): the
/// product took the choice after the decision failed while it waited, and the retry is then refused because the
/// decision has been made.
/// <p>In test mode, <code>^Contrast.TestFailAt("retry_read", uid)</code> stands in for the product's answers about
/// issue <code>uid</code>, and nothing is asked of the product: <code>unreachable</code> for no answer, or a JSON
/// object with <code>code</code>, <code>text</code> and <code>issue</code> for the read, and <code>taskId</code> (or
/// <code>worklist</code> <code>unreadable</code>) for the worklist.</p>
ClassMethod RetryRead(workspaceId As %String, decisionIssueId As %String, correlationId As %String, Output read As %DynamicObject, episodeId As %String = "") As %Status
{
	Set read = {"checked": 0, "uid": "", "code": 0, "status": "", "analysis": "", "running": 0, "taskId": ""}
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(workspaceId, decisionIssueId, 0)
	If '$IsObject(row) || (row.state '= "failed") Quit $$$OK
	If (episodeId '= "") && (row.episodeId '= episodeId) Quit $$$OK
	Set read.checked = 1, read.uid = row.productIssueUid
	If row.productIssueUid = "" Quit $$$OK
	Set unread = "Supply Chain Orchestrator did not answer when its issue was read, so nothing was tried again. Try again in a moment."
	Set planted = ..Planted(row.productIssueUid, "retry_read")
	If planted = "unreachable" Quit ##class(Contrast.Engine).Error("product_call_failed", , unread)
	If $IsObject(planted) {
		Set sc = $$$OK, code = planted.code, text = planted.text, issue = planted.issue
	} Else {
		Set sc = ##class(Contrast.Product.Issues).Read(row.productIssueUid, correlationId, .code, .text, .issue)
	}
	If $$$ISERR(sc) Quit ##class(Contrast.Engine).Error("product_call_failed", , unread)
	Set read.code = +code
	If code = 404 Quit $$$OK
	If ##class(Contrast.Handoff.DecisionIssueRaise).AnalysisRunning(code, text) {
		Set read.running = 1
		Quit $$$OK
	}
	If (code '= 200) || '$IsObject($Get(issue)) Quit ##class(Contrast.Engine).Error("product_call_failed", , unread)
	Set read.status = issue.status
	If $IsObject(issue.latestAnalysis) Set read.analysis = issue.latestAnalysis.status
	// The product may have taken the choice after the decision failed while it waited: then it is recorded decided
	// now, and the retry answers that the decision has been made, as it is.
	If (row.selectedOption '= "") && (row.choiceSource '= "product_worklist") && (issue.status = "closed") {
		Set humidity = ..IsHumidity(decisionIssueId)
		Set letter = $Select(humidity: ##class(Contrast.Weather.Callbacks).Letter(row.selectedOption), 1: ##class(Contrast.Evidence).Letter(row.selectedOption))
		Set taken = issue.actionTaken
		If (taken = "") && $IsObject(issue.latestAnalysis) Set taken = issue.latestAnalysis.actionTaken
		If 'humidity && (letter '= "") && (issue.resolutionType = "bpl") && (taken = letter) {
			Set recorded = ##class(Contrast.Shortage).RecordDecided(workspaceId, decisionIssueId, "closed", "bpl", taken, correlationId, .outcome, row.productIssueUid)
			If $$$ISERR(recorded) Quit recorded
		}
	}
	If issue.status = "workflow" {
		Try {
			If '$IsObject(planted) {
				Set read.taskId = ##class(Contrast.Product.Workflow).FindOpenTask(workspaceId_"/"_decisionIssueId, "decision")
			} ElseIf planted.worklist = "unreadable" {
				$$$ThrowStatus($$$ERROR($$$GeneralError, "the planted worklist is unreadable"))
			} Else {
				Set read.taskId = planted.taskId
			}
		} Catch ex {
			Set sc = ##class(Contrast.Engine).Error("product_call_failed", , "Supply Chain Orchestrator's worklist could not be read, so nothing was tried again. Try again in a moment.")
		}
	}
	Quit sc
}

/// Which step the retry starts a failed row from, given <var>read</var> (<method>RetryRead</method>) and whether the
/// row holds a <var>chosen</var> option, and nothing else, so the table can be read and tested
/// on its own. <var>closeOld</var> is 1 when the issue left behind is to be closed in the product. Answers one of
/// <method>Contrast.Shortage:Reopen</method>'s steps, or "" when no retry can be made:
/// <ul>
/// <li>a row with no issue, or whose issue the product does not have: <code>raise</code>;</li>
/// <li>an issue in <code>workflow</code> with the row's decision task open: <code>task</code>, or
/// <code>deciding</code> for a row that holds a choice;</li>
/// <li>an <code>open</code> issue whose latest analysis <code>failed</code> or was <code>terminated</code>:
/// <code>analyse</code>, one new analysis of the same issue, the state machine's own retry;</li>
/// <li>any other issue (its analysis still running past its limit, or not started yet by the product, closed, or past
/// its task): <code>replace</code>, a new issue for a new attempt, the old one closed unless the product closed it
/// already. An <code>open</code> issue with no analysis is one the product is still starting the analysis of, so
/// asking for one more could start it twice;</li>
/// <li>a row that holds a choice and has no open task to send it to: "".</li>
/// </ul>
ClassMethod RetryPlan(read As %DynamicObject, chosen As %Boolean, Output closeOld As %Boolean) As %String
{
	Set closeOld = 0
	Set open = (read.status = "workflow") && (read.taskId '= "")
	If chosen Quit $Select(open: "deciding", 1: "")
	If (read.uid = "") || (read.code = 404) Quit "raise"
	If open Quit "task"
	If 'read.running && (read.status = "open") && ((read.analysis = "failed") || (read.analysis = "terminated")) Quit "analyse"
	Set closeOld = (read.status '= "closed")
	Quit "replace"
}

/// The retry's checks and writes, under the caller's lock and inside its transaction, for decision issue
/// <var>decisionIssueId</var> at <var>evidenceRevision</var>, after <method>RetryRead</method> gave <var>read</var>.
/// The row is a shortage's decision issue of episode <var>episodeId</var>, or the base workspace's humidity decision
/// (a <code>dh-</code> id; <var>episodeId</var> is then not read). In order, for a shortage: the episode and its
/// generation (<code>not_found</code>, <code>generation_ended</code>), the evidence revision
/// (<code>stale_evidence</code>), the decision issue (<code>not_found</code>, <code>generation_ended</code>,
/// <code>stale_evidence</code> for one of other evidence); for a humidity decision: the row (<code>not_found</code>),
/// its generation and its evidence revision. Then for both: the row's state (<code>invalid_state</code> with
/// <code>details.state</code>: only a <code>failed</code> row is tried again), for a shortage the episode's state
/// (<code>decision_required</code>, or for a row that holds a choice <code>action_outstanding</code> on this row), then
/// the read: a row that changed since it was read answers <code>workspace_busy</code>; then the demo's limits
/// (<method>Contrast.Workspace:Quota</method>: <code>quota_exceeded</code> with the limit's sentence, nothing
/// written): for a row that is not simulated, the limit on the visitors' open issues (<code>open_issues</code>); for a
/// retry that starts an analysis again (<code>analyse</code>, <code>raise</code>, <code>replace</code>), simulated or
/// not, the workspace's limit on analyses (<code>analyses</code>), as the analyse route takes; and for a retry that
/// makes a new issue in the product in place of one it held (<code>replace</code>, and <code>raise</code> when the
/// product answered that it no longer has the issue) also the workspace's limit on issues and the day's
/// (<code>issues</code>, <code>daily_issues</code>), as every new issue is counted. A retry that only sends a
/// decision task again takes <code>open_issues</code> alone, and nothing when simulated. Then the row is reopened, a
/// shortage's by <method>Contrast.Shortage:Reopen</method> and a humidity decision's by
/// <method>Contrast.Weather.Callbacks:Reopen</method>, with the same steps, and <var>operation</var> is the API's
/// <code>Operation</code> of the fresh operation. <var>after</var> is the uid to ask a new analysis for once the
/// transaction has committed, or "". Each refusal carries the sentence the person reads.
ClassMethod RetryUnderLock(workspaceId As %String, generation As %Integer, episodeId As %String, decisionIssueId As %String, evidenceRevision As %Integer, read As %DynamicObject, correlationId As %String, Output operation As %DynamicObject, Output after As %String) As %Status
{
	Set operation = "", after = ""
	Set humidity = ..IsHumidity(decisionIssueId), episode = ""
	If humidity {
		Set sc = ..HumidityRow(workspaceId, generation, decisionIssueId, evidenceRevision, .row)
	} Else {
		Set sc = ..ShortageRow(workspaceId, generation, episodeId, decisionIssueId, evidenceRevision, .row, .episode)
	}
	If $$$ISERR(sc) Quit sc
	If row.state '= "failed" Quit ##class(Contrast.Engine).Error("invalid_state", {"state": (row.state)}, ..NotFailed(row.state))
	Set chosen = (row.selectedOption '= "")
	If 'humidity {
		Set wanted = $Select(chosen: (episode.state = "action_outstanding") && (episode.lastDecisionIssueId = row.id), 1: (episode.state = "decision_required") && (episode.lastDecisionIssueId = row.id))
		If 'wanted {
			Quit ##class(Contrast.Engine).Error("invalid_state", {"state": (episode.state)}, "This shortage no longer waits on this decision, so it is not tried again.")
		}
	}
	If 'read.checked || (read.uid '= row.productIssueUid) {
		Quit ##class(Contrast.Engine).Error("workspace_busy", , "The decision changed while Supply Chain Orchestrator was asked about it; try again.")
	}
	Set how = ..RetryPlan(read, chosen, .closeOld)
	If how = "" {
		Quit ##class(Contrast.Engine).Error("invalid_state", {"state": (row.state)}, "Supply Chain Orchestrator no longer holds the decision task this choice was for, so it cannot be sent again.")
	}
	// The row goes back into an open state, so on the demo it counts again among the visitors' open issues; a
	// simulated row never counts. A retry that starts an analysis again (a new analysis of the same issue, a raise or a
	// new issue, simulated or not) takes one from the workspace's analyses, as the analyse route does. A retry that
	// makes a new issue in the product in place of one it held (a replace, or a raise after the product answered that
	// it no longer has the issue) takes the workspace's issues and the day's too, as every new issue does. A raise of
	// an issue the product never made was counted when it was first raised.
	Set analysing = (how = "analyse") || (how = "raise") || (how = "replace")
	Set newIssue = (how = "replace") || ((how = "raise") && (read.code = 404))
	If row.simulated {
		Set limits = $Select(analysing: "analyses", 1: "")
	} Else {
		Set limits = $Select(newIssue: "issues,open_issues,daily_issues,analyses", analysing: "open_issues,analyses", 1: "open_issues")
	}
	If limits '= "" {
		Set utcDate = $ZDate($ZTimeStamp, 3), w = {"workspaceId": (workspaceId)}
		For i = 1:1:$Length(limits, ",") {
			Set sc = ##class(Contrast.Workspace).Quota(w, $Piece(limits, ",", i), utcDate)
			Quit:$$$ISERR(sc)
		}
		If $$$ISERR(sc) Quit sc
	}
	If humidity {
		Set sc = ##class(Contrast.Weather.Callbacks).Reopen(workspaceId, row.id, how, read.taskId, closeOld, correlationId, .operationId)
	} Else {
		Set sc = ##class(Contrast.Shortage).Reopen(workspaceId, row.id, how, read.taskId, closeOld, correlationId, .operationId)
	}
	If $$$ISERR(sc) Quit sc
	// The row is open again: it counts among the open issues itself from here on.
	Do ##class(Contrast.Workspace).OpenIssueWritten()
	Set operation = ##class(Contrast.Shortage).OperationView(workspaceId, operationId)
	If how = "analyse" Set after = row.productIssueUid
	Quit $$$OK
}

/// The checks of a shortage's decision issue for <method>RetryUnderLock</method>: its episode, generation and
/// evidence. Returns the row in <var>row</var> and its episode in <var>episode</var>, or the refusal.
ClassMethod ShortageRow(workspaceId As %String, generation As %Integer, episodeId As %String, decisionIssueId As %String, evidenceRevision As %Integer, Output row As Contrast.Data.DecisionIssue, Output episode As Contrast.Data.ShortageEpisode) As %Status [ Private ]
{
	Set row = ""
	Set episode = ##class(Contrast.Data.ShortageEpisode).KeyIdxOpen(workspaceId, episodeId, 0)
	If $IsObject(episode) Do episode.%Reload()
	If '$IsObject(episode) Quit ##class(Contrast.Engine).Error("not_found", , "No shortage by that name in this workspace.")
	If episode.generation '= generation Quit ##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (+generation)})
	If +evidenceRevision '= episode.evidenceRevision {
		Quit ##class(Contrast.Engine).Error("stale_evidence", {"currentEvidenceRevision": (episode.evidenceRevision)}, "The evidence changed since this decision was raised, so it is not tried again.")
	}
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(workspaceId, decisionIssueId, 0)
	If $IsObject(row) Do row.%Reload()
	If '$IsObject(row) || (row.episodeId '= episode.id) || (row.subjectKind '= "shortage") {
		Quit ##class(Contrast.Engine).Error("not_found", , "That decision is not open for this shortage.")
	}
	If row.generation '= generation Quit ##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (+generation)})
	If (row.state = "superseded") || (row.evidenceRevision '= episode.evidenceRevision) {
		Quit ##class(Contrast.Engine).Error("stale_evidence", {"currentEvidenceRevision": (episode.evidenceRevision)}, "The evidence changed since this decision was raised, so it is not tried again.")
	}
	Quit $$$OK
}

/// The checks of the base workspace's humidity decision for <method>RetryUnderLock</method>: the row, its
/// generation and its evidence revision (a humidity decision keeps its first). Returns the row in <var>row</var>, or
/// the refusal.
ClassMethod HumidityRow(workspaceId As %String, generation As %Integer, decisionIssueId As %String, evidenceRevision As %Integer, Output row As Contrast.Data.DecisionIssue) As %Status [ Private ]
{
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(workspaceId, decisionIssueId, 0)
	If $IsObject(row) Do row.%Reload()
	If '$IsObject(row) || (row.subjectKind '= "humidity") || (workspaceId '= "base") {
		Set row = ""
		Quit ##class(Contrast.Engine).Error("not_found", , "There is no humidity decision by that name.")
	}
	If row.generation '= generation Quit ##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (+generation)})
	If (row.state = "superseded") || (+evidenceRevision '= row.evidenceRevision) {
		Quit ##class(Contrast.Engine).Error("stale_evidence", {"currentEvidenceRevision": (row.evidenceRevision)}, "The evidence changed since this decision was raised, so it is not tried again.")
	}
	Quit $$$OK
}

/// Whether <var>decisionIssueId</var> names a humidity decision rather than a shortage's.
ClassMethod IsHumidity(decisionIssueId As %String) As %Boolean
{
	Quit $Extract(decisionIssueId, 1, 3) = "dh-"
}

/// After the retry's commit, with no lock held: asks the product for one new analysis of issue <var>issueUid</var>
/// ("" asks nothing) for the retry whose operation is <var>operationId</var>. A call the product refuses, or does not
/// answer, fails the decision issue again, with its operation, so the retry ends in a failure the page shows rather
/// than waiting out the analysis deadline. A refusal that says an analysis is already running counts as started.
/// <p>The failure is written under the workspace lock, and only while the retry's operation is still the row's and
/// the row is still <code>raising</code> or <code>analysing</code>: a call that timed out after the product took it
/// may come back when the analysis has already reached the decision task, or after a later retry, and must not undo
/// either.</p>
/// <p>In test mode, <code>^Contrast.TestFailAt("retry_read", issueUid)</code> with a <code>run</code> field stands in
/// for the product's answer: <code>unreachable</code>, or the HTTP status, with <code>runText</code> its text. The
/// planted answer then keeps the process the analysis would have been asked of, at
/// <code>^Contrast.TestFailAt("retry_read", issueUid, "process")</code>, so a test can see which one it was.</p>
ClassMethod RetryAfter(workspaceId As %String, decisionIssueId As %String, issueUid As %String, correlationId As %String, operationId As %String)
{
	If issueUid = "" Quit
	// A humidity decision is analysed by the humidity process, a shortage's by the shortage's.
	Set process = $Select(..IsHumidity(decisionIssueId): ##class(Contrast.Handoff.HumidityIssueRaise).#PROCESS, 1: ##class(Contrast.Handoff.DecisionIssueRaise).#PROCESS)
	Set planted = ..Planted(issueUid, "retry_read")
	If $IsObject(planted) && (planted.run '= "") {
		Set ^Contrast.TestFailAt("retry_read", issueUid, "process") = process
		Set sc = $Select(planted.run = "unreachable": $$$ERROR($$$GeneralError, "the planted product does not answer"), 1: $$$OK)
		Set code = +planted.run, text = planted.runText
	} Else {
		Set sc = ##class(Contrast.Product.Issues).RunAnalysis(issueUid, process, correlationId, .code, .text)
	}
	If $$$ISOK(sc) && (((code >= 200) && (code <= 299)) || ((code = 400) && ($ZConvert(text, "L") [ "running"))) Quit
	Do ##class(Contrast.Log).Write("warn", "retry_analysis_refused", "the new analysis of "_decisionIssueId_" was not started: "_$Select($$$ISERR(sc): "the product did not answer", 1: "the product answered "_code), correlationId, workspaceId)
	Set cause = $Select($$$ISERR(sc): "analysis_unanswered", 1: "analysis_refused")
	Set sc = ..RetryFailed(workspaceId, decisionIssueId, operationId, cause, correlationId, .outcome)
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "retry_analysis_refused", "the decision issue "_decisionIssueId_" could not be failed again: "_$Extract($System.Status.GetErrorText(sc), 1, 200), correlationId, workspaceId)
	} ElseIf outcome = "moved" {
		Do ##class(Contrast.Log).Write("info", "retry_analysis_refused", "the decision issue "_decisionIssueId_" has moved on since the retry, so it is not failed", correlationId, workspaceId)
	} ElseIf outcome = "busy" {
		Do ##class(Contrast.Log).Write("warn", "retry_analysis_refused", "the decision issue "_decisionIssueId_" was not failed at once, since the workspace was busy; its analysis deadline fails it", correlationId, workspaceId)
	}
}

/// Fails decision issue <var>decisionIssueId</var> for <var>cause</var>, under the workspace lock and in one
/// transaction, only while the retry's operation <var>operationId</var> is still the row's analysis operation and the
/// row is still <code>raising</code> or <code>analysing</code>. <var>outcome</var>: the failure's own
/// (<code>recorded</code> and the others of <method>Contrast.Shortage:RecordFailed</method> and
/// <method>Contrast.Weather.Callbacks:RecordFailed</method>), <code>moved</code> when
/// the row has moved on and nothing was written, or <code>busy</code> when the lock was not granted.
ClassMethod RetryFailed(workspaceId As %String, decisionIssueId As %String, operationId As %String, cause As %String, correlationId As %String, Output outcome As %String) As %Status
{
	Set outcome = "busy", sc = $$$OK
	If '##class(Contrast.Workspace).Lock(workspaceId) Quit $$$OK
	Set level = $TLevel
	Try {
		TStart
		Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(workspaceId, decisionIssueId, 0)
		If $IsObject(row) Do row.%Reload()
		If '$IsObject(row) || (operationId = "") || (row.analysisOperationId '= operationId) || ((row.state '= "raising") && (row.state '= "analysing")) {
			Set outcome = "moved"
		} Else {
			If ..IsHumidity(decisionIssueId) {
				Set sc = ##class(Contrast.Weather.Callbacks).RecordFailed(workspaceId, decisionIssueId, "", correlationId, .outcome, cause)
			} Else {
				Set sc = ##class(Contrast.Shortage).RecordFailed(workspaceId, decisionIssueId, "", correlationId, .outcome, cause)
			}
		}
		If $$$ISOK(sc) {
			TCommit
		} Else {
			TRollback 1
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > level { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit sc
}

/// Deletes the closed issues our issue KPIs raised, so that each KPI raises the next issue of those records itself
/// again: a closed KPI issue keeps the KPI from raising another for the same record while it exists, and every later
/// decision of that record then goes through the issue API. It is for developers and for recording a demonstration
/// again; no other code of ours deletes a product issue.
/// <p>The records are those <code>^Contrast.KpiIssued</code> names, a part or the warehouse. For each, the record's
/// issues of our KPI are searched for (<method>Contrast.Product.Issues.FindKpiIssues</method>, which keeps only the
/// issues our KPI raised on that record), and each one that reads <code>closed</code> is deleted
/// (<method>Contrast.Product.Issues.Delete</method>); an open one is left. A record's entry is killed only when it
/// still holds the uid of an issue deleted here, so an entry whose issue is open, or was not deleted, stays. No row of
/// ours is written and no lock is taken.</p>
/// <p>It prints one line per deletion, one per search or delete the product did not answer with 200, and a last line
/// with the count. The status is an error, after everything else was done, when a search or a delete failed; running
/// it again then deletes what is left.</p>
/// <p>In test mode, <code>^Contrast.TestFailAt("forget_delete", uid)</code> stands in for the product's answer to the
/// delete of issue <var>uid</var>, a JSON object with <code>code</code> and <code>text</code>; nothing is sent for
/// that issue then.</p>
/// <p>For example, in the <code>SC</code> namespace: <code>Do ##class(Contrast.Operator).ForgetKpiIssues()</code>.</p>
ClassMethod ForgetKpiIssues() As %Status
{
	Set deleted = 0, failed = 0, cid = ##class(Contrast.API.Errors).NewCid()
	// The records are read once before anything is killed, so the walk is not changed under it.
	Merge entries = ^Contrast.KpiIssued
	Set type = ""
	For {
		Set type = $Order(entries(type))
		Quit:type=""
		Set id = ""
		For {
			Set id = $Order(entries(type, id))
			Quit:id=""
			Set sc = ##class(Contrast.Product.Issues).FindKpiIssues(type, id, cid, .code, .text, .issues)
			If $$$ISERR(sc) || (code '= 200) || '$IsObject(issues) {
				Set failed = failed + 1
				Write "not searched: the KPI issues of ", type, " ", id, " (", $Select(text '= "": text, 1: code), ")", !
				Continue
			}
			Set iter = issues.%GetIterator()
			While iter.%GetNext(, .issue) {
				Continue:issue.status'="closed"
				Set uid = issue.uid
				Set planted = ..Planted(uid, "forget_delete")
				If $IsObject(planted) {
					Set sc = $$$OK, code = planted.code, text = planted.text
				} Else {
					Set sc = ##class(Contrast.Product.Issues).Delete(uid, cid, .code, .text)
				}
				If $$$ISERR(sc) || (code '= 200) {
					Set failed = failed + 1
					Write "not deleted: ", uid, ", the closed KPI issue of ", type, " ", id, " (", $Select(text '= "": text, 1: code), ")", !
					Continue
				}
				Set deleted = deleted + 1, cleared = 0
				If $Get(^Contrast.KpiIssued(type, id)) = uid {
					Kill ^Contrast.KpiIssued(type, id)
					Set cleared = 1
				}
				Write "deleted ", uid, ", the closed KPI issue of ", type, " ", id, $Select(cleared: "; its entry in ^Contrast.KpiIssued removed", 1: ""), !
			}
		}
	}
	Set calls = failed_$Select(failed = 1: " search or delete", 1: " searches or deletes")
	Write deleted, " closed KPI issue", $Select(deleted = 1: "", 1: "s"), " deleted", $Select(failed: "; "_calls_" failed", 1: ""), !
	If failed Quit $$$ERROR($$$GeneralError, calls_" of closed KPI issues failed; run the command again to delete what is left")
	Quit $$$OK
}

/// How many days back <method>DemoCounter</method> prints: housekeeping keeps no counter of a day older than this.
Parameter COUNTERDAYS = 8;

/// Prints the demonstration's two counters, <code>visits</code> (new visitors) and <code>releases</code> (releases
/// approved in visitors' workspaces), one line per UTC day that has either, newest first:
/// <code>2026-12-10 visits 12 releases 3</code>. Only the days kept are printed, today and the
/// <parameter>COUNTERDAYS</parameter> days before it; with none, one line says so. It only reads
/// <code>^Contrast.Count</code>.
/// <p>For example, in the <code>SC</code> namespace: <code>Do ##class(Contrast.Operator).DemoCounter()</code>.</p>
ClassMethod DemoCounter() As %Status
{
	Set oldest = $ZDate($Piece($ZTimeStamp, ",") - ..#COUNTERDAYS, 3)
	For name = "visits", "releases" {
		Set day = ""
		For {
			Set day = $Order(^Contrast.Count(name, day))
			Quit:day=""
			Continue:oldest]]day
			Set days(day) = ""
			Set counts(day, name) = +$Get(^Contrast.Count(name, day))
		}
	}
	Set day = "", lines = 0
	For {
		Set day = $Order(days(day), -1)
		Quit:day=""
		Write day, " visits ", +$Get(counts(day, "visits")), " releases ", +$Get(counts(day, "releases")), !
		Set lines = lines + 1
	}
	If 'lines Write "no visits or releases counted since ", oldest, !
	Quit $$$OK
}

/// The product's answers a test planted for issue <var>uid</var> at <var>point</var>, in test mode only: the text
/// <code>unreachable</code>, a JSON object, or "" when none is planted.
ClassMethod Planted(uid As %String, point As %String) As %DynamicObject [ Private ]
{
	If (uid = "") || '##class(Contrast.BP.ShortageAnalysis).TestMode() Quit ""
	Set text = $Get(^Contrast.TestFailAt(point, uid))
	If (text = "") || (text = "unreachable") Quit text
	Quit {}.%FromJSON(text)
}

/// The sentence of a retry refused because the row has not failed, by the row's <var>state</var>.
ClassMethod NotFailed(state As %String) As %String [ Private ]
{
	If (state = "raising") || (state = "analysing") Quit "This decision is being raised and analysed already, so it is not tried again."
	If state = "awaiting_decision" Quit "Supply Chain Orchestrator's decision task is ready, so there is nothing to try again."
	If (state = "deciding") || (state = "decided") Quit "This decision has been made, so there is nothing to try again."
	Quit "Only a decision that failed can be tried again."
}

}
