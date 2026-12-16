/// The hand-off that writes a part's <code>contrastDecisionRequired</code> on its product record as the base
/// workspace's rows want it, then rebuilds the cube <code>ContrastDecisionProduct</code> that the product's issue KPI
/// reads.
/// <p>A sync carries no value: each run writes what the rows want when it runs, true while the part's open episode
/// wants a decision, false otherwise. A sync that clears the flag waits (<code>not_yet</code>) while a decision issue
/// of the part is not final, or while a cancel of one is still queued or running. The record is written only when it
/// reads another value, so a second run writes nothing.</p>
/// <p>On the KPI's route (<code>CONTRAST_ISSUE_ROUTE</code> <code>kpi</code>), once the cube is rebuilt, the sync
/// forces the product's issue check of KPI <code>ContrastDecisionRequired</code>, so the product raises a part's issue
/// at once instead of at its next minute, and the sync is done only when the check answers 2xx. While the product
/// answers that it holds no such KPI, no check is forced, and the row's <code>lastError</code> says so. On the issue
/// API's route the KPI is not posted and no check is forced.</p>
/// <p>After the check, what the product closed is recorded (<method>AfterCheck</method>): a part whose decision
/// issue still waits for its KPI issue while the product holds only closed ones gets none, so that decision issue is
/// raised again through the issue API; and each decision issue whose KPI issue reads closed is told of the close.</p>
/// <p>When the rebuild fails while the readiness check <code>bi</code> is not passing, the sync is done all the same:
/// it says so in its row's <code>lastError</code> and leaves a durable mark, and <method>QueueRebuild</method> queues
/// one sync for each marked part once check <code>bi</code> passes. A rebuild that fails while check <code>bi</code>
/// passes fails the attempt.</p>
Class Contrast.Handoff.DecisionFlagSync [ Abstract ]
{

/// The attribute on the product record.
Parameter ATTRIBUTE = "contrastDecisionRequired";

/// The cube the product's issue KPI reads the attribute from.
Parameter CUBE = "ContrastDecisionProduct";

/// The issue KPI that reads the cube.
Parameter KPI = "ContrastDecisionRequired";

/// The decision issue states that are final.
Parameter FINALSTATES = ",decided,superseded,cancelled,";

/// Runs the hand-off <var>handoff</var>, whose object is a part. Answers <code>done</code>, <code>not_yet</code>,
/// <code>failed</code> (with <var>message</var> saying why in one sentence) or <code>cancelled</code> when the
/// hand-off's generation has ended. <var>productRef</var> is the part id.
ClassMethod Run(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String
{
	Set productRef = "", message = ""
	Set ws = handoff.workspaceId, partId = handoff.objectId, cid = handoff.correlationId
	Set workspace = ##class(Contrast.Handoff.DecisionIssueRaise).Fresh(##class(Contrast.Data.Workspace).KeyIdxOpen(ws, 0))
	If '$IsObject(workspace) || (workspace.kind '= "base") {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("Workspace "_ws_" is not the base workspace, so it writes no flag on the product's records")
		Quit "failed"
	}
	Set productRef = partId
	Set wanted = ..Wanted(ws, workspace.generation, partId)
	If 'wanted && ..Waits(ws, workspace.generation, partId) {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The flag of "_partId_" is cleared once its decision issue is final and no cancel of it is pending")
		Quit "not_yet"
	}

	// 1. The record, written only when it reads another value.
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set sc = ##class(Contrast.Product.Attributes).SetFlag("products", partId, ..#ATTRIBUTE, wanted, cid, .code, .text)
	If $$$ISERR(sc) Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product did not answer the write of "_..#ATTRIBUTE_" on "_partId_" ("_text_")") Quit "failed"
	If text '= "" {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The flag "_..#ATTRIBUTE_" of "_partId_" was not set to "_$Select(wanted: "true", 1: "false")_" ("_text_")")
		Quit "failed"
	}

	// 2 and 3. The cube, rebuilt after every sync (safe to repeat, and a run after a lost record repeats it), then on
	// the KPI's route the product's issue check.
	Set answer = ..AfterWrite(handoff, partId, ..#CUBE, ..#KPI, "", .message, .counts)
	If (answer '= "done") || '$IsObject(counts) Quit answer

	// 4 and 5. What the product closed: a raising row whose part has only closed KPI issues, and our rows whose issue
	// the check closed.
	Quit ..AfterCheck(handoff, partId, wanted, counts, .message)
}

/// What a run does after the product's issue check answered 2xx with <var>counts</var>, its four counts, for the
/// hand-off <var>handoff</var> of part <var>partId</var>, whose flag was written <var>wanted</var>:
/// <ul><li>When the flag is set and the part's current decision issue is still <code>raising</code> on the KPI's
/// route with no product issue, the part's KPI issues are searched for. A product that holds only closed ones raises
/// no new issue for the part, so the newest closed one is kept in <code>^Contrast.KpiIssued</code> and its close is
/// recorded (<method>Contrast.Shortage.RecordProductClosed</method>), which raises the decision issue again through
/// the issue API. An open one is left for the analysis to link.</li>
/// <li>After every check, whatever it counted as closed, each of our current decision issues of the KPI's route that
/// is not final and whose product issue now reads <code>closed</code> has that close recorded the same way; the
/// recorder decides what the close means for the row. A close an earlier run could not record (its workspace busy,
/// or a read that failed) is therefore recorded by the next run, although that run's check closes nothing. A read
/// that fails for a decision issue of another part is logged (<code>kpi_issue_not_read</code>) and skipped, so it
/// never fails this part's sync; the next flag sync of any part reads it again.</li></ul>
/// <p>Answers <code>done</code>; <code>not_yet</code> while the product's analysis of an issue runs, or while the
/// workspace is busy; <code>cancelled</code> once the generation has ended; <code>failed</code> with
/// <var>message</var> on any other answer from the product or an error from the recorder.</p>
ClassMethod AfterCheck(handoff As Contrast.Data.Handoff, partId As %String, wanted As %Boolean, counts As %DynamicObject, Output message As %String) As %String
{
	Set message = "", raise = "Contrast.Handoff.DecisionIssueRaise"
	Set ws = handoff.workspaceId, generation = handoff.generation, cid = handoff.correlationId

	// A raising row of the KPI's route whose part has only closed KPI issues: the product raises none for it again.
	Set waiting = $Select(wanted: ..Waiting(ws, generation, partId), 1: "")
	If waiting '= "" {
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Set sc = ##class(Contrast.Product.Issues).FindKpiIssues("Product", partId, cid, .code, .text, .issues)
		If $$$ISERR(sc) Set message = $ClassMethod(raise, "Sentence", "The product did not answer the search of "_partId_"'s KPI issues ("_text_")") Quit "failed"
		If code '= 200 Quit ..Refused(code, text, "the search of "_partId_"'s KPI issues", .message)
		Set answer = ..NewestClosed(handoff, issues, .closed, .issue, .message)
		If answer '= "" Quit answer
		If closed '= "" {
			Set ^Contrast.KpiIssued("Product", partId) = closed
			Set answer = ..Closed(handoff, waiting, closed, issue.resolutionType, .message)
			If answer '= "" Quit answer
		}
	}

	// Our rows whose issue reads closed, after every check: a close that an earlier run met with the workspace busy is
	// recorded here, although this run's check closed nothing.
	If $IsObject(counts) {
		Set final = "'"_$Replace($Extract(..#FINALSTATES, 2, *-1), ",", "', '")_"'"
		Set sql = "SELECT d.id, d.productIssueUid, e.partId FROM Contrast_Data.DecisionIssue d LEFT JOIN Contrast_Data.ShortageEpisode e ON e.workspaceId = d.workspaceId AND e.id = d.episodeId"
		Set sql = sql_" WHERE d.workspaceId = ? AND d.generation = ? AND d.subjectKind = 'shortage' AND d.route = 'kpi' AND d.productIssueUid IS NOT NULL AND d.productIssueUid <> '' AND d.state NOT IN ("_final_")"
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, ws, generation)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		While rs.%Next() { Set linked(rs.%GetData(1)) = $ListBuild(rs.%GetData(2), rs.%GetData(3)) }
		Set id = ""
		For {
			Set id = $Order(linked(id), 1, one)
			Quit:id=""
			Set uid = $ListGet(one, 1), part = $ListGet(one, 2)
			If '##class(Contrast.BS.HandoffWorker).Live(handoff) Return "cancelled"
			Set sc = ##class(Contrast.Product.Issues).Read(uid, cid, .code, .text, .issue)
			// An issue the product no longer holds was removed on purpose, not closed: nothing to record.
			If $$$ISOK(sc) && (code = 404) Continue
			If $$$ISERR(sc) || (code '= 200) {
				// Another part's issue that cannot be read now is that part's to record: this part's sync goes on. One
				// whose analysis still runs is not closed, and needs no line.
				If part '= partId {
					If $$$ISOK(sc) && $ClassMethod(raise, "AnalysisRunning", code, text) Continue
					Do ##class(Contrast.Log).Write("warn", "kpi_issue_not_read", "the issue "_uid_" of decision issue "_id_" (part "_part_") was not read after the flag sync of "_partId_" ("_text_"); a later flag sync reads it again", cid, ws, generation)
					Continue
				}
				If $$$ISERR(sc) Set message = $ClassMethod(raise, "Sentence", "The product did not answer the read of issue "_uid_" ("_text_")") Return "failed"
				Return ..Refused(code, text, "the read of issue "_uid, .message)
			}
			Continue:issue.status'="closed"
			Set answer = ..Closed(handoff, id, uid, issue.resolutionType, .message)
			If answer '= "" Return answer
		}
	}
	Quit "done"
}

/// The current decision issue of part <var>partId</var> in workspace <var>workspaceId</var>, generation
/// <var>generation</var>, when it is <code>raising</code> on the KPI's route with no product issue yet; "" otherwise.
ClassMethod Waiting(workspaceId As %String, generation As %Integer, partId As %String) As %String [ Private ]
{
	Set sql = "SELECT d.id FROM Contrast_Data.DecisionIssue d, Contrast_Data.ShortageEpisode e WHERE e.workspaceId = d.workspaceId AND e.id = d.episodeId AND d.id = e.lastDecisionIssueId"
	Set sql = sql_" AND d.workspaceId = ? AND d.generation = ? AND d.subjectKind = 'shortage' AND e.partId = ? AND e.openSlot = ? AND d.state = 'raising' AND d.route = 'kpi' AND (d.productIssueUid IS NULL OR d.productIssueUid = '')"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, workspaceId, generation, partId, partId)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The newest closed issue of <var>issues</var> (<code>[{uid, status}]</code>, as the search gives them) when every
/// one of them reads <code>closed</code>: its uid in <var>uid</var> and the issue as read in <var>issue</var>. Each is
/// read for the time it was closed, its <code>closedAt</code>, or, as the product gives none, its
/// <code>lastUpdatedTime</code>, which a close sets; the one closed last wins, and of two with the same time the later
/// in the list. <var>uid</var> is "" when the list is empty or holds an issue that is not closed. Answers "" to go on, or the
/// run's answer when a read failed, with <var>message</var>.
ClassMethod NewestClosed(handoff As Contrast.Data.Handoff, issues As %DynamicArray, Output uid As %String, Output issue As %DynamicObject, Output message As %String) As %String [ Private ]
{
	Set uid = "", issue = "", message = "", newest = ""
	If '$IsObject(issues) || (issues.%Size() = 0) Quit ""
	Set iter = issues.%GetIterator()
	While iter.%GetNext(, .found) {
		If found.status '= "closed" Set uid = "", issue = "" Return ""
	}
	Set iter = issues.%GetIterator()
	While iter.%GetNext(, .found) {
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Return "cancelled"
		Set sc = ##class(Contrast.Product.Issues).Read(found.uid, handoff.correlationId, .code, .text, .read)
		If $$$ISERR(sc) Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The product did not answer the read of issue "_found.uid_" ("_text_")") Return "failed"
		Continue:code=404
		If code '= 200 Return ..Refused(code, text, "the read of issue "_found.uid, .message)
		Continue:read.status'="closed"
		Set at = read.%Get("closedAt")
		If at = "" Set at = read.%Get("lastUpdatedTime")
		If (uid = "") || '(newest ]] at) Set uid = found.uid, issue = read, newest = at
	}
	Quit ""
}

/// Records that the product closed issue <var>uid</var> of our decision issue <var>decisionIssueId</var>, with the
/// issue's <var>resolutionType</var>, for the hand-off <var>handoff</var>. Answers "" to go on, or the run's answer:
/// <code>not_yet</code> while the workspace is busy, <code>cancelled</code> once the generation has ended,
/// <code>failed</code> with <var>message</var> on an error.
ClassMethod Closed(handoff As Contrast.Data.Handoff, decisionIssueId As %String, uid As %String, resolutionType As %String, Output message As %String) As %String [ Private ]
{
	Set message = "", raise = "Contrast.Handoff.DecisionIssueRaise"
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set sc = ##class(Contrast.Shortage).RecordProductClosed(handoff.workspaceId, decisionIssueId, uid, resolutionType, handoff.correlationId, .outcome, .transition)
	If $$$ISERR(sc) {
		Set message = $ClassMethod(raise, "Sentence", "The close of issue "_uid_" was not recorded on decision issue "_decisionIssueId_" ("_$ClassMethod(raise, "ErrorText", sc)_")")
		Quit "failed"
	}
	If outcome = "busy" {
		Set message = $ClassMethod(raise, "Sentence", "The close of issue "_uid_" is recorded on decision issue "_decisionIssueId_" once its workspace is free")
		Quit "not_yet"
	}
	If outcome = "ended" Quit "cancelled"
	Quit ""
}

/// What a run answers when the product answered <var>what</var> with HTTP status <var>code</var> other than 200 and
/// <var>text</var>: <code>not_yet</code> on the product's 500 while an issue's analysis runs
/// (<method>Contrast.Handoff.DecisionIssueRaise.AnalysisRunning</method>), otherwise <code>failed</code>; either way
/// <var>message</var> holds the product's answer.
ClassMethod Refused(code As %Integer, text As %String, what As %String, Output message As %String) As %String [ Private ]
{
	Set raise = "Contrast.Handoff.DecisionIssueRaise"
	If $ClassMethod(raise, "AnalysisRunning", code, text) {
		Set message = $ClassMethod(raise, "Sentence", "The product's analysis of an issue was still running at "_what_" ("_text_")")
		Quit "not_yet"
	}
	Set message = $ClassMethod(raise, "Sentence", "The product answered "_what_" with "_text)
	Quit "failed"
}

/// What a run does once part <var>partId</var>'s record is written, for the hand-off <var>handoff</var>: cube
/// <var>cube</var> is rebuilt as <method>Finish</method> says (<var>bi</var> as there), and only once it was rebuilt is
/// the issue check of KPI <var>kpiName</var> forced (<method>ForceCheck</method>). A skipped rebuild forces nothing:
/// the check would read the old cube, and the sync <method>QueueRebuild</method> queues once check <code>bi</code>
/// passes forces it after its own rebuild. <var>counts</var> is <method>ForceCheck</method>'s.
ClassMethod AfterWrite(handoff As Contrast.Data.Handoff, partId As %String, cube As %String, kpiName As %String, bi As %String, Output message As %String, Output counts As %DynamicObject) As %String
{
	Set counts = ""
	Set answer = ..Finish(handoff, partId, cube, bi, .message, .rebuilt)
	If (answer '= "done") || 'rebuilt Quit answer
	Quit ..ForceCheck(handoff, partId, kpiName, .message, .counts)
}

/// The forced issue check of KPI <var>kpiName</var> after part <var>partId</var>'s flag is written and the cube
/// rebuilt, for the hand-off <var>handoff</var>. Off the KPI's route it answers <code>done</code> with no call. On it,
/// the KPI's definition is read first: when the product answers that it holds no such KPI (404), the row's
/// <code>lastError</code> and an <code>info</code> line say no check was forced, and the run is done; when the read gets
/// no answer or any other, the attempt fails, since whether the KPI is posted is not known. A posted KPI is checked,
/// and the run answers as <method>CheckAnswer</method> reads the product's answer, with one <code>info</code> line of
/// the four counts on a 2xx. Before each product call a hand-off whose generation has ended answers
/// <code>cancelled</code>. <var>counts</var> holds the product's four counts after a 2xx, else <code>""</code>.
ClassMethod ForceCheck(handoff As Contrast.Data.Handoff, partId As %String, kpiName As %String, Output message As %String, Output counts As %DynamicObject) As %String
{
	Set message = "", counts = "", raise = "Contrast.Handoff.DecisionIssueRaise"
	If ##class(Contrast.Setup).Setting("CONTRAST_ISSUE_ROUTE") '= "kpi" Quit "done"
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Do ##class(Contrast.Product.Kpi).ReadDefinition(kpiName, handoff.correlationId, .code, .text, .definition)
	If code = 404 {
		Set note = "The KPI "_kpiName_" is not posted, so no check was forced after "_partId_"'s flag was written"
		Do ##class(Contrast.Log).Write("info", "kpi_check_not_forced", note, handoff.correlationId, handoff.workspaceId, handoff.generation)
		Do ..Note(handoff, $ClassMethod(raise, "Sentence", note))
		Quit "done"
	}
	If (code '= 200) || '$IsObject(definition) || (definition.%Get("name") '= kpiName) {
		Set why = $Select(code = 200: "200 with a definition of another name", 1: text)
		Set message = $ClassMethod(raise, "Sentence", "Whether the KPI "_kpiName_" is posted could not be read, so no check was forced after "_partId_"'s flag was written ("_why_")")
		Quit "failed"
	}
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set sc = ##class(Contrast.Product.Kpi).ForceIssueCheck(kpiName, handoff.correlationId, .code, .text, .counts)
	Set answer = ..CheckAnswer(code, text, kpiName, .message)
	Set:answer'="done" counts = ""
	If $IsObject(counts) {
		Set detail = kpiName_" checked after "_partId_"'s flag was written: "_counts.totalImpactedRecords_" records counted, "_counts.newIssue_" issues raised, "_counts.existIssue_" found open, "_counts.closedIssue_" closed"
		Do ##class(Contrast.Log).Write("info", "kpi_check_forced", detail, handoff.correlationId, handoff.workspaceId, handoff.generation)
	}
	Quit answer
}

/// What a run answers after the forced check of KPI <var>kpiName</var> answered HTTP status <var>code</var> with
/// <var>text</var>, the message of <class>Contrast.Product.Kpi</class>: <code>done</code> on a 2xx (the product
/// answers 201); <code>not_yet</code> on the product's 500 while an issue's analysis runs, which names
/// <code>GetIssueById</code> (<method>Contrast.Handoff.DecisionIssueRaise.AnalysisRunning</method>), so the worker
/// tries again within its window without counting the attempt; otherwise <code>failed</code>, with <var>message</var>
/// holding the product's answer, or saying that it did not answer. The product leaves that 500's <code>Message</code>
/// empty and names <code>GetIssueById</code> only in its first error, so it is read as not yet when <var>text</var>
/// carries that error, as <method>Contrast.Product.Issues.Message</method> does; a bare <code>500</code> fails.
ClassMethod CheckAnswer(code As %Integer, text As %String, kpiName As %String, Output message As %String) As %String
{
	Set message = "", raise = "Contrast.Handoff.DecisionIssueRaise"
	If (code >= 200) && (code <= 299) Quit "done"
	If $ClassMethod(raise, "AnalysisRunning", code, text) {
		Set message = $ClassMethod(raise, "Sentence", "The product's check of KPI "_kpiName_" met an issue whose analysis is still running ("_text_")")
		Quit "not_yet"
	}
	If code = 0 {
		Set message = $ClassMethod(raise, "Sentence", "The product did not answer the check of KPI "_kpiName_" ("_text_")")
		Quit "failed"
	}
	Set message = $ClassMethod(raise, "Sentence", "The product answered the check of KPI "_kpiName_" with "_text)
	Quit "failed"
}

/// The rebuild after the record of <var>partId</var> is written, for the hand-off <var>handoff</var>: cube
/// <var>cube</var> is rebuilt, and the run answers <code>done</code>. When the rebuild fails, <var>bi</var> says whether
/// readiness check <code>bi</code> passes ("" asks the check now): while it passes the run fails with
/// <var>message</var>; while it does not, the run is done all the same, the row's <code>lastError</code> says why, and
/// the part is marked for <method>QueueRebuild</method>. <var>rebuilt</var> is 1 only when the cube was rebuilt.
ClassMethod Finish(handoff As Contrast.Data.Handoff, partId As %String, cube As %String, bi As %String, Output message As %String, Output rebuilt As %Boolean) As %String
{
	Set message = "", rebuilt = 0
	If ..Rebuild(cube, .why) {
		Set rebuilt = 1
		Kill ^Contrast.CubeRebuild(cube, partId)
		Quit "done"
	}
	If bi = "" Set bi = ..BiPasses()
	If bi {
		Set message = ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The cube "_cube_" was not rebuilt after "_partId_"'s flag was written ("_why_")")
		Quit "failed"
	}
	Set ^Contrast.CubeRebuild(cube, partId) = $ZDateTime($ZTimeStamp, 3, 1, 0)
	Do ..Note(handoff, ##class(Contrast.Handoff.DecisionIssueRaise).Sentence("The flag of "_partId_" is written, but the cube "_cube_" was not rebuilt ("_why_"), and readiness check bi is not passing, so one rebuild is queued for when it passes"))
	Do ##class(Contrast.Log).Write("warn", "cube_rebuild_skipped", partId_" "_cube_" not rebuilt while check bi is not passing ("_why_")", handoff.correlationId, handoff.workspaceId, handoff.generation)
	Quit "done"
}

/// Queues one flag sync for each part whose rebuild was skipped, once readiness check <code>bi</code> passes, and
/// removes the marks; the sync rebuilds the cube. Each part's sync is written under the base workspace's lock, in a
/// transaction of its own. Answers OK when nothing is marked or check <code>bi</code> does not pass yet.
/// <var>bi</var> says whether check <code>bi</code> passes; "" asks the check now.
ClassMethod QueueRebuild(bi As %String = "") As %Status
{
	If $Data(^Contrast.CubeRebuild(..#CUBE)) < 10 Quit $$$OK
	If bi = "" Set bi = ..BiPasses()
	If 'bi Quit $$$OK
	Set sc = $$$OK, partId = ""
	For {
		Set partId = $Order(^Contrast.CubeRebuild(..#CUBE, partId))
		Quit:partId=""
		If '##class(Contrast.Workspace).Lock("base", .generation) Set sc = ##class(Contrast.Engine).Error("workspace_busy") Quit
		Try {
			TStart
			Do ##class(Contrast.Handoff).Enqueue("base", generation, "decision_flag_sync", "product_part", partId, {}, ##class(Contrast.API.Errors).NewCid())
			Kill ^Contrast.CubeRebuild(..#CUBE, partId)
			TCommit
		} Catch ex {
			While $TLevel > 0 { TRollback 1 }
			Set sc = ex.AsStatus()
		}
		Do ##class(Contrast.Workspace).Unlock("base")
		Quit:$$$ISERR(sc)
	}
	Quit sc
}

/// 1 when the base workspace's open episode of <var>partId</var> wants a decision.
ClassMethod Wanted(workspaceId As %String, generation As %Integer, partId As %String) As %Boolean [ Private ]
{
	Set episode = ##class(Contrast.Handoff.DecisionIssueRaise).Fresh(##class(Contrast.Data.ShortageEpisode).WsGenOpenSlotIdxOpen(workspaceId, generation, partId, 0))
	Quit $IsObject(episode) && (episode.state = "decision_required")
}

/// 1 while a flag of <var>partId</var> may not be cleared: a decision issue of the part is not final, or a cancel
/// of one of them is queued or running.
ClassMethod Waits(workspaceId As %String, generation As %Integer, partId As %String) As %Boolean [ Private ]
{
	Set sql = "SELECT d.id, d.state FROM Contrast_Data.DecisionIssue d, Contrast_Data.ShortageEpisode e WHERE e.workspaceId = d.workspaceId AND e.id = d.episodeId"
	Set sql = sql_" AND d.workspaceId = ? AND d.generation = ? AND d.subjectKind = 'shortage' AND e.partId = ?"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, workspaceId, generation, partId)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Set waits = 0
	While 'waits && rs.%Next() {
		If ..#FINALSTATES '[ (","_rs.%GetData(2)_",") Set waits = 1 Quit
		Set cancel = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_task_cancel' AND objectType = 'decision_issue' AND objectId = ? AND state IN ('queued', 'running')", workspaceId, rs.%GetData(1))
		If cancel.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(cancel.%SQLCODE, cancel.%Message)
		If cancel.%Next() && (cancel.%GetData(1) > 0) Set waits = 1
	}
	Quit waits
}

/// Rebuilds cube <var>cube</var>, outside any transaction. Returns 1 when it was built, else 0 with <var>why</var>
/// naming the error by its code.
ClassMethod Rebuild(cube As %String, Output why As %String) As %Boolean [ Private ]
{
	Set why = ""
	Try {
		Set sc = ##class(%DeepSee.Utils).%BuildCube(cube, 0, 0)
		If $$$ISERR(sc) Set why = "error "_$Extract($System.Status.GetErrorCodes(sc), 1, 40)
	} Catch ex {
		Set why = ##class(Contrast.BS.HandoffWorker).Cause(ex)
	}
	Quit why = ""
}

/// 1 when readiness check <code>bi</code> passes now.
ClassMethod BiPasses() As %Boolean
{
	Set passes = 0
	Try {
		Do ##class(Contrast.Health).StageStates(.states)
		Set result = ##class(Contrast.Health).Check("bi", .states)
		Set passes = $IsObject(result) && (result.state = "pass")
	} Catch {
		Set passes = 0
	}
	Quit passes
}

/// Keeps <var>text</var> in the hand-off row's <code>lastError</code>, where a reader of a delivered row finds why
/// part of its work waits.
ClassMethod Note(handoff As Contrast.Data.Handoff, text As %String) [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET lastError = ? WHERE workspaceId = ? AND id = ?", $Extract(text, 1, 500), handoff.workspaceId, handoff.id)
	If rs.%SQLCODE < 0 Do ##class(Contrast.Log).Write("warn", "handoff_note_unwritten", handoff.id_": its note was not written (SQLCODE "_rs.%SQLCODE_")", handoff.correlationId, handoff.workspaceId, handoff.generation)
}

}
