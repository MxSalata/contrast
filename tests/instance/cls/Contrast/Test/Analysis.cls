/// Tests of the analysis process <class>Contrast.BP.ShortageAnalysis</class> at the planner's choice: a decision is
/// recorded as made only when the product's issue reads so. When the product's status call for the choice's action
/// fails, the process does not hand the choice to Contrast and asks Contrast to record the failure with the product's
/// message, so the decision issue is failed, whether the choice was made on our page or in the product's worklist.
/// <p>The status call is made to fail through the process's own fail point, which only <code>CONTRAST_TEST_MODE=1</code>
/// honours. <method>TestStatusCallFails</method> compiles the process under another name whose callbacks are this
/// class's, adds it to the product's production and removes both afterwards, as
/// <class>Contrast.Test.ProductCalls</class> does; with test mode off it shows the fail point refused.
/// <method>TestDecisionSettledByRead</method> runs the whole decision on the base workspace's candy cane shortage, so
/// it needs a fresh instance with the issue API's route (<code>CONTRAST_ISSUE_ROUTE=api</code>) and test mode on,
/// whose base decision issue has not been decided, and the hand-off that completes a decision.
/// <method>TestWorklistChoiceFails</method> needs the same, on a fresh instance of its own. The product keeps every
/// issue the tests create, so the instance serves no other evidence.</p>
Class Contrast.Test.Analysis Extends %UnitTest.TestCase
{

/// The analysis process whose callbacks are this class's.
Parameter ANALYSIS = "Contrast.Test.AnalysisProcess";

Parameter CID = "c-analysis-test-00000000000000001";

/// The part whose shortage the supplied snapshot holds.
Parameter PART = "PART001";

/// Seconds a test waits for an analysis to reach the product's workflow, which it does at the product's next full
/// minute.
Parameter ANALYSISWAIT = 150;

/// Seconds a test waits for the decision's hand-off to end: past the decision's 60-second deadline.
Parameter DECISIONWAIT = 90;

Method OnBeforeAllTests() As %Status
{
	Kill ^IRIS.Temp.ContrastAnalysisTest
	Set sc = ..CompileProcess()
	Set:$$$ISOK(sc) sc = ..AddProcess()
	Quit sc
}

Method OnAfterAllTests() As %Status
{
	Do ..RemoveProcess()
	If ##class(%Dictionary.ClassDefinition).%ExistsId(..#ANALYSIS) Do $System.OBJ.Delete(..#ANALYSIS, "-d")
	Kill ^IRIS.Temp.ContrastAnalysisTest
	Quit $$$OK
}

/// Three analyses reach the product's workflow and the planner's choice A is made on each through the product. On the
/// first, the status call is set to fail. With test mode on, that process reports the failure in one error line, does
/// not hand the choice over and asks Contrast once to record the failure with the product's message, and the product's
/// issue does not read closed; the second hands the choice over once,
/// and its issue reads closed by the process with A. On the third the status call closes the issue and then fails, as
/// it does when the product's once-a-minute task closed the issue while the call waited: the process finds the issue
/// closed by it with A, writes no error line, records no failure and hands the choice over once. With test mode off
/// neither fail point is honoured: all three hand the choice over.
Method TestStatusCallFails()
{
	Try {
		Set testMode = (##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") = "1")
		Set mark = ..LastLogId()
		For k = 1, 2, 3 {
			Set uid(k) = ..NewUid($Case(k, 1: "fail", 2: "ok", : "taken"))
			Set:k=1 ^Contrast.TestFailAt("workflow_action_status", uid(k)) = 1
			Set:k=3 ^Contrast.TestFailAt("workflow_action_status", uid(k)) = "taken"
			Set started(k) = ..StartAnalysis(uid(k))
		}
		For k = 1, 2, 3 {
			Continue:'started(k)
			Set issue = ..WaitStatus(uid(k), "workflow", ..#ANALYSISWAIT)
			Continue:'$$$AssertTrue($IsObject(issue) && $IsObject(issue.latestAnalysis) && (issue.latestAnalysis.workflowId '= ""), "the issue " _ uid(k) _ " reads workflow with its task")
			Set session(k) = issue.latestAnalysis.tSessionId
			Set sc = ##class(Contrast.Product.Issues).CompleteWorkflow(uid(k), "A", "Contrast: choice A", ..#CID, .code, .message)
			Do $$$AssertStatusOK(sc, "the choice A on " _ uid(k) _ " was sent through the product (HTTP " _ code _ ")")
		}
		For k = 1, 2, 3 {
			Continue:'$Data(session(k))
			Set u = uid(k)
			Do $$$AssertTrue(..ProcessEnded(session(k)), "the analysis process of " _ u _ " ended")
			Set issue = ..Settled(u)
			Set status = $Select($IsObject(issue): issue.status, 1: "")
			Set lines = ..LogLines(mark, "workflow_action_failed", ..CallbackWorkspace(u))
			If (k = 1) && testMode {
				Do $$$AssertEquals(..Calls(u, "decided"), 0, "with the status call failed, the choice is not handed to Contrast")
				Do $$$AssertEquals(lines, 1, "the failed status call is reported in one error line")
				Do $$$AssertEquals(..Calls(u, "failed"), 1, "Contrast is asked once to record the failure")
				Do $$$AssertTrue($Get(^IRIS.Temp.ContrastAnalysisTest("seen", u, "failed")) [ "workflow_action_status", "the failure is recorded with the status call's message (" _ $Get(^IRIS.Temp.ContrastAnalysisTest("seen", u, "failed")) _ ")")
				Do $$$AssertTrue(status '= "closed", "the product's issue does not read closed (" _ status _ ")")
				Do $$$AssertTrue('$Data(^Contrast.TestFailAt("workflow_action_status", u)), "the fail point was reached and removed")
			} Else {
				Do $$$AssertEquals(..Calls(u, "decided") _ " " _ $Get(^IRIS.Temp.ContrastAnalysisTest("seen", u, "decided")), "1 A", $Select(k = 1: "with test mode off the fail point is not honoured: ", 1: "") _ "the choice A is handed to Contrast once")
				Do $$$AssertEquals(lines, 0, "no error line for " _ u)
				Do $$$AssertEquals(..Calls(u, "failed"), 0, "no failure is recorded for " _ u)
				Do $$$AssertTrue($IsObject(issue) && (status = "closed") && (issue.resolutionType = "bpl") && (issue.latestAnalysis.actionTaken = "A"), "the issue reads closed by the process with A (" _ status _ ")")
				If (k = 3) && testMode {
					Do $$$AssertTrue('$Data(^Contrast.TestFailAt("workflow_action_status", u)), "the fail point was reached and removed")
					Do $$$AssertEquals(..LogLines(mark, "workflow_action_taken", "for the shortage analysis while its status call waited"), 1, "one line says the product closed the issue with the choice while the call waited")
				}
			}
		}
	} Catch ex {
		Do $$$AssertFailure("TestStatusCallFails raised " _ ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("workflow_action_status")
}

/// The planner decides the base workspace's candy cane shortage on our page while the analysis process's status call
/// is set to fail. The hand-off that completes the decision sends the choice; the process does not hand it over and
/// asks Contrast to record the failure; the product's issue never reads closed, the hand-off fails, and the decision
/// issue is failed, never recorded decided.
Method TestDecisionSettledByRead()
{
	Set held = 0
	Try {
		Quit:'$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test needs CONTRAST_TEST_MODE=1")
		Quit:'$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_ISSUE_ROUTE"), "api", "the test needs CONTRAST_ISSUE_ROUTE=api")
		Quit:'$$$AssertTrue(##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Handoff.DecisionComplete"), "the hand-off that completes a decision is compiled")
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Set row = ..Current()
		Quit:'$$$AssertTrue($IsObject(row), "the base workspace holds a decision issue for " _ ..#PART)
		Quit:'$$$AssertTrue(",raising,analysing,awaiting_decision," [ ("," _ row.state _ ","), "the decision issue " _ row.id _ " is not decided yet (" _ row.state _ ")")
		Set deadline = $ZHorolog + ..#ANALYSISWAIT
		While ($ZHorolog < deadline) && (..State(row.id) '= "awaiting_decision") {
			Do ##class(Contrast.BS.HandoffWorker).TestRun()
			Quit:(",failed,superseded,cancelled," [ ("," _ ..State(row.id) _ ","))
			Hang 1
		}
		Quit:'$$$AssertEquals(..State(row.id), "awaiting_decision", "the decision issue " _ row.id _ " awaits a decision")
		Quit:'..Deliver(row.id, "decision_issue_raise", ..#ANALYSISWAIT, "delivered")
		Do row.%Reload()
		Set uid = row.productIssueUid
		Quit:'$$$AssertTrue(uid '= "", "the decision issue has its product issue")

		Set ^Contrast.TestFailAt("workflow_action_status", uid) = 1
		Set mark = ..LastLogId()
		Set code = ..Decide(row, .body)
		Quit:'$$$AssertEquals(code, 202, "the decision on " _ row.id _ " is accepted (" _ $Select($IsObject(body): body.%ToJSON(), 1: "") _ ")")
		Do ..Deliver(row.id, "decision_complete", ..#DECISIONWAIT, "failed")
		Do $$$AssertEquals(..State(row.id), "failed", "the decision issue is failed, not decided")
		Do $$$AssertTrue('$Data(^Contrast.TestFailAt("workflow_action_status", uid)), "the process reached its status call, which failed")
		Do $$$AssertEquals(..LogLines(mark, "workflow_action_failed", "not handed"), 1, "the process reported it and did not hand the choice over")
		Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .issue)
		Set status = $Select($IsObject(issue): issue.status, 1: "")
		Do $$$AssertTrue($$$ISOK(sc) && (status '= "") && (status '= "closed"), "the product's issue does not read closed (" _ status _ ")")
	} Catch ex {
		Do $$$AssertFailure("TestDecisionSettledByRead raised " _ ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("workflow_action_status")
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The planner answers the base workspace's candy cane decision task in the product's worklist, with choice A, while
/// the analysis process's status call is set to fail. No hand-off follows a choice made there, so the process itself
/// asks Contrast to record the failure: the decision issue leaves awaiting decision for failed, the state the page
/// offers a retry from, and is never recorded decided.
Method TestWorklistChoiceFails()
{
	Set held = 0
	Try {
		Quit:'$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test needs CONTRAST_TEST_MODE=1")
		Quit:'$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_ISSUE_ROUTE"), "api", "the test needs CONTRAST_ISSUE_ROUTE=api")
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Set row = ..Current()
		Quit:'$$$AssertTrue($IsObject(row), "the base workspace holds a decision issue for " _ ..#PART)
		Quit:'$$$AssertTrue(",raising,analysing,awaiting_decision," [ ("," _ row.state _ ","), "the decision issue " _ row.id _ " is not decided yet (" _ row.state _ ")")
		Set deadline = $ZHorolog + ..#ANALYSISWAIT
		While ($ZHorolog < deadline) && (..State(row.id) '= "awaiting_decision") {
			Do ##class(Contrast.BS.HandoffWorker).TestRun()
			Quit:(",failed,superseded,cancelled," [ ("," _ ..State(row.id) _ ","))
			Hang 1
		}
		Quit:'$$$AssertEquals(..State(row.id), "awaiting_decision", "the decision issue " _ row.id _ " awaits a decision")
		Do row.%Reload()
		Set uid = row.productIssueUid
		Quit:'$$$AssertTrue((uid '= "") && (row.workflowTaskId '= ""), "the decision issue has its product issue and its task")

		Set ^Contrast.TestFailAt("workflow_action_status", uid) = 1
		Set mark = ..LastLogId()
		Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(row.workflowTaskId)
		Quit:'$$$AssertTrue($IsObject(task) && 'task.%TaskStatus.IsComplete, "the decision task " _ row.workflowTaskId _ " is open in the worklist")
		Quit:'$$$AssertStatusOK(##class(EnsLib.Workflow.Engine).CompleteTask(task, "A"), "the task is answered A in the worklist")
		Set deadline = $ZHorolog + ..#DECISIONWAIT
		While ($ZHorolog < deadline) && (..State(row.id) = "awaiting_decision") {
			Hang 1
		}
		Do $$$AssertEquals(..State(row.id), "failed", "the decision issue leaves awaiting decision for failed, never decided")
		Do $$$AssertTrue('$Data(^Contrast.TestFailAt("workflow_action_status", uid)), "the process reached its status call, which failed")
		Do $$$AssertEquals(..LogLines(mark, "workflow_action_failed", "the choice is not handed to Contrast"), 1, "the process reported it and asked Contrast to record the failure")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE objectId = ? AND kind = 'decision_complete'", row.id)
		Do $$$AssertTrue(rs.%Next() && (rs.%GetData(1) = 0), "no hand-off follows a choice made in the worklist")
	} Catch ex {
		Do $$$AssertFailure("TestWorklistChoiceFails raised " _ ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("workflow_action_status")
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

// ---- The base workspace's decision ----

/// The newest decision issue of the base workspace's shortage of <parameter>PART</parameter>.
ClassMethod Current() As Contrast.Data.DecisionIssue
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 d.id FROM Contrast_Data.DecisionIssue d, Contrast_Data.ShortageEpisode e WHERE e.workspaceId = d.workspaceId AND e.id = d.episodeId AND d.workspaceId = 'base' AND d.subjectKind = 'shortage' AND e.partId = ? ORDER BY d.generation DESC, d.evidenceRevision DESC", ..#PART)
	If 'rs.%Next() Quit ""
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", rs.%GetData(1), 0)
	If $IsObject(row) Do row.%Reload()
	Quit row
}

/// The state of the base workspace's decision issue <var>decisionIssueId</var>, read by SQL.
ClassMethod State(decisionIssueId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = ?", decisionIssueId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// Runs the worker's passes until the newest hand-off of <var>kind</var> for <var>decisionIssueId</var> has ended,
/// at most <var>seconds</var> seconds; true when it ended in <var>want</var>.
Method Deliver(decisionIssueId As %String, kind As %String, seconds As %Integer, want As %String) As %Boolean
{
	Set deadline = $ZHorolog + seconds, state = "", error = ""
	While $ZHorolog < deadline {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 state, lastError FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = ? AND objectType = 'decision_issue' AND objectId = ? ORDER BY createdAt DESC, %ID DESC", kind, decisionIssueId)
		Set (state, error) = ""
		If rs.%Next() Set state = rs.state, error = rs.lastError
		Quit:(",delivered,failed,cancelled," [ ("," _ state _ ","))
		Hang 1
	}
	Quit $$$AssertEquals(state, want, "the " _ kind _ " of " _ decisionIssueId _ " ended " _ want _ " (" _ error _ ")")
}

/// Sends the rules' pick as the decision on <var>row</var> through the gateway, as the page does; the HTTP status,
/// and the parsed answer in <var>body</var>.
ClassMethod Decide(row As Contrast.Data.DecisionIssue, Output body As %DynamicObject) As %Integer
{
	Set body = ""
	Set payload = {"decisionIssueId": (row.id), "optionId": (row.rulesPick)}
	Do payload.%Set("evidenceRevision", row.evidenceRevision, "number")
	Set base = ##class(Contrast.Test.Health).Base(), hostport = $Piece(base, "/", 3)
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece(hostport, ":", 1)
	If $Piece(hostport, ":", 2) '= "" Set request.Port = $Piece(hostport, ":", 2)
	Set request.Timeout = 30, request.ContentType = "application/json"
	Do request.SetHeader("X-Correlation-Id", ..#CID)
	Do request.SetHeader("X-Contrast-Request", "1")
	Do request.SetHeader("Idempotency-Key", ..Key())
	Do request.EntityBody.Write(payload.%ToJSON())
	Set sc = request.Post("/" _ $Piece(base, "/", 4, *) _ "/shortages/" _ row.episodeId _ "/decide")
	If $$$ISERR(sc) Quit 0
	Set text = "", data = request.HttpResponse.Data
	If $IsObject(data) {
		While 'data.AtEnd {
			Set text = text _ data.Read(32000)
		}
	} Else {
		Set text = data
	}
	Set body = ##class(Contrast.Test.API).Parse($ZConvert(text, "I", "UTF8"))
	Quit request.HttpResponse.StatusCode
}

/// A new lower-case version 4 UUID, for an idempotency key.
ClassMethod Key() As %String
{
	Set hex = $ZConvert($Translate($System.Util.CreateGUID(), "-"), "L")
	Quit $Extract(hex, 1, 8) _ "-" _ $Extract(hex, 9, 12) _ "-4" _ $Extract(hex, 14, 16) _ "-" _ $Extract("89ab", $Random(4) + 1) _ $Extract(hex, 18, 20) _ "-" _ $Extract(hex, 21, 32)
}

// ---- The test's own analyses ----

/// Creates the test issue <var>uid</var> naming the test's analysis process and starts its analysis, as the raise
/// hand-off does; 1 when both calls answered 201.
Method StartAnalysis(uid As %String) As %Boolean
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 uid FROM SC_Data.Product ORDER BY uid")
	Set product = $Select(rs.%Next(): rs.uid, 1: "")
	Set body = {"uid": (uid), "triggerType": "API", "impactedObjectType": "Product", "impactedObjectId": (product), "severity": 2, "description": "Contrast test issue", "processName": (..#ANALYSIS)}
	Set sc = ##class(Contrast.Product.Issues).Create(body, ..#CID, .code, .message)
	Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 201), "the issue " _ uid _ " was created (HTTP " _ code _ ", " _ message _ ")") 0
	Set sc = ##class(Contrast.Product.Issues).RunAnalysis(uid, ..#ANALYSIS, ..#CID, .code, .message)
	Quit $$$AssertTrue($$$ISOK(sc) && (code = 201), "its analysis was started (HTTP " _ code _ ", " _ message _ ")")
}

/// Issue <var>uid</var> once it reads <var>status</var> and its latest analysis is no longer running, waiting up to
/// <var>seconds</var>; the last issue read otherwise. While the analysis runs the product answers a read with a 500.
ClassMethod WaitStatus(uid As %String, status As %String, seconds As %Integer) As %DynamicObject
{
	Set deadline = $ZHorolog + seconds, issue = ""
	While $ZHorolog < deadline {
		Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .read)
		Set:$IsObject(read) issue = read
		Quit:$IsObject(read)&&(read.status = status)&&$IsObject(read.latestAnalysis)&&'..Running(read.latestAnalysis.status)
		Hang 1
	}
	Quit issue
}

/// Issue <var>uid</var> once it reads <code>closed</code> and its analysis is no longer running, or after 70 seconds
/// (past the product's next full minute, when it records the end of an analysis), whatever it reads then.
ClassMethod Settled(uid As %String) As %DynamicObject
{
	Set deadline = $ZHorolog + 70, issue = ""
	While $ZHorolog < deadline {
		Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .read)
		Set:$IsObject(read) issue = read
		Quit:$IsObject(read)&&(read.status = "closed")&&$IsObject(read.latestAnalysis)&&'..Running(read.latestAnalysis.status)
		Hang 1
	}
	Quit issue
}

/// Whether an analysis of status <var>status</var> is still running in the product.
ClassMethod Running(status As %String) As %Boolean
{
	Quit ''$ListFind($ListBuild("created", "in progress", "running custom bp", "awaiting sam run", "running sam"), status)
}

/// Whether no business process of session <var>session</var> is running any more, waiting up to 15 seconds. The
/// production removes a process once it has ended.
ClassMethod ProcessEnded(session As %String) As %Boolean
{
	Quit:session="" 0
	Set deadline = $ZHorolog + 15, running = -1
	While $ZHorolog < deadline {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Ens.BusinessProcess WHERE %SessionId = ? AND %IsCompleted = 0 AND %IsTerminated = 0", session)
		Set running = $Select(rs.%Next(): +rs.n, 1: -1)
		Quit:running=0
		Hang 0.5
	}
	Quit running = 0
}

/// A uid for a test issue, unique to this run.
ClassMethod NewUid(what As %String) As %String
{
	Quit "CONTRAST-TEST-AN-" _ $ZConvert(what, "U") _ "-" _ $Job _ "-" _ $Increment(^IRIS.Temp.ContrastAnalysisTest("uid"))
}

/// The workspace id the callbacks give test issue <var>uid</var>, so its log lines are told apart.
ClassMethod CallbackWorkspace(uid As %String) As %String
{
	Quit "t-an-" _ $ZConvert($Piece(uid, "-", 4, *), "L")
}

/// How many times the analysis process called the callback of <var>step</var> for test issue <var>uid</var>.
ClassMethod Calls(uid As %String, step As %String) As %Integer
{
	Quit +$Get(^IRIS.Temp.ContrastAnalysisTest("calls", uid, step))
}

/// The id of the newest line of the event log, so a test counts only the lines written after it.
ClassMethod LastLogId() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) AS id FROM Ens_Util.Log")
	Quit $Select(rs.%Next(): +rs.id, 1: 0)
}

/// How many of our event log lines after <var>mark</var> carry <var>event</var> and hold <var>text</var>.
ClassMethod LogLines(mark As %Integer, event As %String, text As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Ens_Util.Log WHERE ID > ? AND Text [ ? AND Text [ ?", mark, """event"":""" _ event _ """", text)
	Quit $Select(rs.%Next(): +rs.n, 1: -1)
}

// ---- The test process's callbacks: each step answers go and is counted ----

ClassMethod BeginAnalysis(issueUid As %String, impactedObjectType As %String, impactedObjectId As %String, triggerType As %String, triggerObjectId As %String, status As %String, Output workspaceId As %String, Output generation As %Integer, Output decisionIssueId As %String, Output episodeId As %String, Output evidenceRevision As %Integer) As %String
{
	Set workspaceId = ..CallbackWorkspace(issueUid), generation = 1, decisionIssueId = "di-1", episodeId = "se-1", evidenceRevision = 1
	Quit ..Count(issueUid, "begin")
}

ClassMethod PrepareEvidence(issueUid As %String, evidenceRevision As %Integer, Output bundleHash As %String) As %String
{
	Set bundleHash = "test"
	Quit ..Count(issueUid, "evidence")
}

ClassMethod Propose(issueUid As %String, Output proposal As %DynamicObject) As %String
{
	Set proposal = {"source": "rules", "ranking": ["ask_dock", "chase_supplier", "hold_review"]}
	Quit ..Count(issueUid, "propose")
}

ClassMethod AnalysisText(issueUid As %String, Output analysis As %DynamicObject) As %String
{
	Set analysis = {"severity": 3, "urgency": 3, "rootCause": "A test shipment is late.", "impact": "Two test orders cannot be packed."}
	Set analysis.scenarios = [
		{"letter": "A", "optionId": "ask_dock", "title": "Ask the dock", "description": "Ask the dock about the shipment.", "recommended": true},
		{"letter": "B", "optionId": "chase_supplier", "title": "Chase the supplier", "description": "Chase the supplier.", "recommended": false},
		{"letter": "C", "optionId": "hold_review", "title": "Hold and review tomorrow", "description": "Wait for the shipment.", "recommended": false}]
	Quit ..Count(issueUid, "analysis")
}

ClassMethod ReadyForTask(issueUid As %String, Output subject As %String, Output actions As %String, Output message As %String) As %String
{
	Set subject = ..CallbackWorkspace(issueUid) _ "/di-1", actions = "A,B,C", message = "cid " _ ..#CID _ $Char(10) _ "A test decision."
	Quit ..Count(issueUid, "ready")
}

ClassMethod TaskCreated(issueUid As %String) As %String
{
	Quit ..Count(issueUid, "created")
}

/// Notes the choice handed over.
ClassMethod DecisionCompleted(issueUid As %String, action As %String) As %String
{
	Set ^IRIS.Temp.ContrastAnalysisTest("seen", issueUid, "decided") = action
	Quit ..Count(issueUid, "decided")
}

ClassMethod AnalysisFailed(issueUid As %String, message As %String) As %String
{
	Set ^IRIS.Temp.ContrastAnalysisTest("seen", issueUid, "failed") = message
	Quit ..Count(issueUid, "failed")
}

/// Counts a callback of <var>step</var> for <var>uid</var> and answers <code>go</code>.
ClassMethod Count(uid As %String, step As %String) As %String
{
	Do $Increment(^IRIS.Temp.ContrastAnalysisTest("calls", uid, step))
	Quit "go"
}

// ---- The test process in the product's production ----

/// Compiles the analysis process under the name <parameter>ANALYSIS</parameter>, its callbacks this class's.
ClassMethod CompileProcess() As %Status
{
	If ##class(%Dictionary.ClassDefinition).%ExistsId(..#ANALYSIS) Do $System.OBJ.Delete(..#ANALYSIS, "-d")
	Set def = ##class(%Dictionary.ClassDefinition).%New(..#ANALYSIS)
	Set def.Super = "Contrast.BP.ShortageAnalysis", def.ProcedureBlock = 1
	Set def.Description = "The analysis process, compiled by Contrast.Test.Analysis with that class's callbacks."
	Set parameter = ##class(%Dictionary.ParameterDefinition).%New()
	Set parameter.Name = "CALLBACKS", parameter.Default = $ClassName()
	Do def.Parameters.Insert(parameter)
	Set sc = def.%Save()
	Quit:$$$ISERR(sc) sc
	Quit $System.OBJ.Compile(..#ANALYSIS, "ck-d")
}

/// Adds the test process to the product's production and updates it.
ClassMethod AddProcess() As %Status
{
	Set production = ..Production()
	Quit:'$IsObject(production) $$$ERROR($$$GeneralError, "the product's production does not open")
	Do ..Without(production)
	Set item = ##class(Ens.Config.Item).%New()
	Set item.Name = ..#ANALYSIS, item.ClassName = ..#ANALYSIS, item.Enabled = 1, item.PoolSize = 1
	Set item.Comment = "Test item of Contrast.Test.Analysis, removed after its tests"
	Do production.Items.Insert(item)
	Quit ..Save(production)
}

/// Removes the test process from the production, if it is there.
ClassMethod RemoveProcess() As %Status
{
	Set production = ..Production()
	Quit:'$IsObject(production) $$$OK
	Quit:'..Without(production) $$$OK
	Quit ..Save(production)
}

/// Takes the test process out of <var>production</var> in memory; returns 1 when it was there.
ClassMethod Without(production As Ens.Config.Production) As %Boolean
{
	Set removed = 0
	For i = production.Items.Count():-1:1 {
		If production.Items.GetAt(i).Name = ..#ANALYSIS {
			Do production.Items.RemoveAt(i)
			Set removed = 1
		}
	}
	Quit removed
}

ClassMethod Production() As Ens.Config.Production
{
	Quit ##class(Ens.Config.Production).%OpenId($Parameter("Contrast.Stage.ProductLoop", "PRODUCTION"))
}

ClassMethod Save(production As Ens.Config.Production) As %Status
{
	Set sc = production.%Save()
	Set:$$$ISOK(sc) sc = production.SaveToClass()
	Set:$$$ISOK(sc) sc = ##class(Ens.Director).UpdateProduction()
	Quit sc
}

}
