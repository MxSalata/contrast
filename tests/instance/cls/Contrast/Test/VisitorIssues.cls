/// Tests of a visitor's decision issues: the analyse route raising a shortage's issue in a visitor's workspace through
/// the issue API, the visitors' limits it takes first, the flow on to the decision task and the decision, and the
/// simulated issue a profile may give visitors instead.
/// <p>Each test makes its own visitor's workspace with <method>Contrast.Workspace:Create</method>, as the demo makes one,
/// and removes it after. The routes are run in this process from where their workspace is resolved
/// (<method>Contrast.API.Shortages:Analysis</method>, <method>Contrast.API.Shortages:Decision</method>), with the
/// request's state set as <method>Contrast.Workspace:Resolve</method> leaves it, so a visitor's workspace can be named
/// on a start that does not serve visitors through the gateway yet. The hand-off worker's production item is held for
/// the whole class, so every hand-off runs in the test's own passes
/// (<method>Contrast.BS.HandoffWorker:TestRun</method>); the product and the analysis process run as installed.</p>
/// <p>Needs <code>CONTRAST_TEST_MODE=1</code>, on a demo start (<code>CONTRAST_DEMO=1</code>), where the limits apply to
/// a visitor's workspace, or on a local start, where nothing is limited and the tests say so. Each limit's setting,
/// the day's count of issues and the profile's <code>CONTRAST_VISITOR_ISSUES</code> are changed only for a test's time
/// and put back.</p>
Class Contrast.Test.VisitorIssues Extends %UnitTest.TestCase
{

/// The settings the tests change for their time and put back.
Parameter SETTINGS = "CONTRAST_MAX_ISSUES_PER_WORKSPACE,CONTRAST_MAX_OPEN_VISITOR_ISSUES,CONTRAST_MAX_VISITOR_ISSUES_PER_DAY,CONTRAST_MAX_ANALYSES_PER_WORKSPACE,CONTRAST_VISITOR_ISSUES,CONTRAST_ISSUE_ROUTE";

/// The correlation id of the tests' requests.
Parameter CID = "c-visitor-test-00000000001";

/// Seconds a test waits for the product's analysis to reach its decision task: the product begins an analysis at its
/// next full minute.
Parameter ANALYSISWAIT = 150;

/// Seconds a test waits for a choice to be confirmed by the product, past the decision's 60-second deadline.
Parameter DECISIONWAIT = 75;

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

/// A visitor opens a shortage (the analyse route) in a workspace made by Create, on the product's route: the route
/// answers <code>202</code> with the analysis operation; the decision issue is <code>raising</code> on the issue API's
/// route with the stable uid <code>CONTRAST-D-...</code>, not simulated, also at a moment the base workspace would raise
/// that part's next issue through the product's KPI (<code>CONTRAST_ISSUE_ROUTE=kpi</code> and no KPI issue yet on it), its raise hand-off queued and
/// <code>decision_issue_raised</code> audited; on a demo start the issue and the analysis are counted once
/// (<code>issuesRaised</code>, <code>analysesRun</code> and the day's issues), on a local start nothing is. The same
/// call again joins the one operation and counts nothing. Our worker raises the issue in the product with trigger type
/// <code>API</code> on the part, and counts nothing at its delivery; the product's analysis brings the row to its
/// decision task, which the shortage's read shows as the three steps with the product's ids. The visitor's decision
/// through the decide route is then confirmed by the product: the row <code>decided</code>, and the sentence of the
/// decision is given.
Method TestVisitorFlow()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#SETTINGS), ws = ""
	Try {
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_VISITOR_ISSUES", "product")
		Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1"), today = $ZDate($ZTimeStamp, 3)
		Set ws = ..Visitor("fl")
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made by Create") Quit
		Set part = ..ShortPart(ws, .episodeId)
		If '$$$AssertTrue(part '= "", "it has a shortage that wants a decision and has no issue yet") Quit
		Set before = ..Counts(ws, today)

		// For the one call, the base workspace's next issue on this part would go through the product's KPI.
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_ISSUE_ROUTE", "kpi")
		Set kpi = $Get(^Contrast.KpiIssued("Product", part)), restored = 0
		Kill ^Contrast.KpiIssued("Product", part)
		Do ..Route("analyse", ws, episodeId, {}, ..NewKey(), .status, .headers, .answer)
		If kpi '= "" Set ^Contrast.KpiIssued("Product", part) = kpi
		Set restored = 1
		If '$$$AssertEquals(status, 202, "the analyse route answers 202") Do $$$LogMessage($Select($IsObject(answer): answer.%ToJSON(), 1: "")) Quit
		Set operation = answer.operation, id = ..Current(ws, episodeId)
		Do $$$AssertEquals(operation.kind_" "_operation.subject.type_" "_operation.subject.id, "analysis decision_issue "_id, "with the analysis operation of the decision issue")
		Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/operations/"_operation.operationId, "and its Location")
		Set uid = ..Col(ws, id, "productIssueUid")
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "route")_" "_..Col(ws, id, "simulated"), "raising api 0", "the decision issue raising on the issue API's route, not simulated")
		Do $$$AssertEquals(uid, ##class(Contrast.Shortage).IssueUid(ws, id), "with the stable uid")
		Do $$$AssertTrue($Match(uid, "CONTRAST-D-[0-9A-F]{24}"), "of the form CONTRAST-D-<hash>")
		Do $$$AssertEquals(..Handoffs(ws, "decision_issue_raise", "queued"), 1, "its raise hand-off queued")
		Set detail = ..Audit(ws, "decision_issue_raised", id)
		Do $$$AssertEquals(detail, {"decisionIssueId": (id), "issueUid": (uid), "route": "api", "simulated": false}.%ToJSON(), "decision_issue_raised audited with the route and the uid")
		Do $$$AssertEquals(..Counts(ws, today), ..Plus(before, $Select(demo: "1 1 1", 1: "0 0 0")), $Select(demo: "the issue, the analysis and the day's issue counted once", 1: "nothing counted on a local install"))

		Do ..Route("analyse", ws, episodeId, {}, ..NewKey(), .status, .headers, .again)
		Do $$$AssertEquals(status, 202, "a second analyse answers 202")
		Do $$$AssertEquals($Select($IsObject(again): again.operation.operationId, 1: ""), operation.operationId, "and joins the one operation")
		Do $$$AssertEquals(..Counts(ws, today), ..Plus(before, $Select(demo: "1 1 1", 1: "0 0 0")), "counting nothing again")
		Do $$$AssertEquals(..Handoffs(ws, "decision_issue_raise", ""), 1, "with one raise hand-off still")

		// Our worker raises the issue in the product; the product's analysis brings it to the decision task.
		Set state = ..Await(ws, id, "awaiting_decision", ..#ANALYSISWAIT)
		If '$$$AssertEquals(state, "awaiting_decision", "the product's analysis brings the visitor's issue to its decision task") Do $$$LogMessage(..RaiseState(ws, id)) Quit
		Do $$$AssertEquals(..AwaitRaise(ws, 30), "delivered", "the raise delivered")
		Do $$$AssertEquals(..Issue(uid), "API Product "_part, "the product's issue raised by our worker: trigger type API, on the part")
		Do $$$AssertEquals(..Counts(ws, today), ..Plus(before, $Select(demo: "1 1 1", 1: "0 0 0")), "the delivery counts nothing")
		Set task = ..Col(ws, id, "workflowTaskId")
		Do $$$AssertTrue(task '= "", "the row knows its decision task")
		Set issue = ..Read(ws, episodeId)
		If $$$AssertTrue($IsObject(issue), "the shortage's read carries its decision issue") {
			Do $$$AssertEquals(issue.simulated_" "_issue.productIssueUid_" "_issue.workflowTaskId, "0 "_uid_" "_task, "not simulated, with the product's ids")
			Set steps = issue.productSteps
			Do $$$AssertEquals(steps.raise.state_" "_steps.raise.issueUid, "done "_uid, "the raise done, naming the issue")
			Do $$$AssertEquals(steps.analyse.state_" "_steps.analyse.processName, "done Contrast.BP.ShortageAnalysis", "the analysis done, naming the process")
			Do $$$AssertEquals(steps.task.state_" "_steps.task.workflowTaskId, "in_progress "_task, "the task waiting for the visitor's choice")
		}

		// The visitor decides through the decide route; the product confirms the choice.
		Set body = {"decisionIssueId": (id), "optionId": (..Col(ws, id, "rulesPick"))}
		Do body.%Set("evidenceRevision", +..Col(ws, id, "evidenceRevision"), "number")
		Do ..Route("decide", ws, episodeId, body, ..NewKey(), .status, .headers, .answer)
		If '$$$AssertEquals(status, 202, "the visitor's decision is accepted") Do $$$LogMessage($Select($IsObject(answer): answer.%ToJSON(), 1: "")) Quit
		Set state = ..Await(ws, id, "decided", ..#DECISIONWAIT)
		Do $$$AssertEquals(state, "decided", "the product confirms the visitor's choice")
		Do $$$AssertEquals(..Col(ws, id, "decidedBy")_" "_..Col(ws, id, "choiceSource"), "visitor panel", "the choice is the visitor's, made on the page")
		Set sentence = ##class(Contrast.Shortage).ActionSentence(ws, id)
		Do $$$AssertTrue($Extract(sentence, 1, 8) = "Decided ", "the decision's sentence: "_sentence)
	} Catch ex {
		Do $$$AssertFailure("TestVisitorFlow raised "_ex.DisplayString())
	}
	If '$Get(restored, 1) && ($Get(kpi) '= "") Set ^Contrast.KpiIssued("Product", part) = kpi
	Kill ^||Contrast.Request
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	If ws '= "" Do ..Forget(ws)
}

/// The analyse route takes the visitors' four limits before it writes anything. On a demo start each of
/// <code>issues</code>, <code>open_issues</code>, <code>daily_issues</code> and <code>analyses</code>, set at the count
/// it holds, refuses the raise: <code>429 quota_exceeded</code> with the limit and its value, the limit's own sentence
/// and <code>Retry-After</code>, and nothing written (no decision issue, hand-off, audit, operation or stored answer;
/// every count as it was). With room for exactly one more under each of the four limits (each set at its count plus
/// one) the same shortage is raised and each limit takes one: the request's own new row is not counted before the
/// limits are taken. On a local start the four limits at 0 refuse nothing and count nothing.
Method TestVisitorLimits()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#SETTINGS), ws = "", today = $ZDate($ZTimeStamp, 3), day = ##class(Contrast.Test.Workspace).DayIssues(today)
	Try {
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_VISITOR_ISSUES", "product")
		Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
		Set ws = ..Visitor("lm")
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made by Create") Quit
		Set part = ..ShortPart(ws, .episodeId)
		If '$$$AssertTrue(part '= "", "it has a shortage that wants a decision") Quit
		Set before = ..Counts(ws, today), footprint = ..Footprint(ws)
		If 'demo {
			For limit = "issues", "open_issues", "daily_issues", "analyses" { Do ..Limit(limit, 0) }
			Do ..Route("analyse", ws, episodeId, {}, ..NewKey(), .status, .headers, .answer)
			Do $$$AssertEquals(status, 202, "on a local install the four limits at 0 refuse nothing")
			Do $$$AssertEquals(..Counts(ws, today), before, "and count nothing")
			Do $$$AssertEquals(..Col(ws, ..Current(ws, episodeId), "state"), "raising", "the issue is raised")
			Quit
		}
		Set open = ..OpenIssues()
		For limit = "issues", "open_issues", "daily_issues", "analyses" {
			Set value = $Case(limit, "issues": $Piece(before, " ", 1), "analyses": $Piece(before, " ", 2), "daily_issues": $Piece(before, " ", 3), : open)
			Do ..Limit(limit, value)
			Do ..Route("analyse", ws, episodeId, {}, ..NewKey(), .status, .headers, .answer)
			Do $$$AssertEquals(status, 429, limit_" at its limit refuses the raise with 429")
			If $$$AssertTrue($IsObject(answer) && $IsObject(answer.details), limit_": an error body with details") {
				Do $$$AssertEquals(answer.code_" "_answer.details.%ToJSON(), "quota_exceeded "_{"limit": (limit), "value": (+value)}.%ToJSON(), limit_": quota_exceeded with the limit and its value")
				Do $$$AssertEquals(answer.message, ##class(Contrast.API.Errors).QuotaSentence({"limit": (limit)}), limit_": the limit's own sentence")
			}
			Set retry = $Get(headers("RETRY-AFTER"))
			If limit = "daily_issues" {
				Do $$$AssertTrue((retry > 0) && (retry <= 86400), limit_": Retry-After the seconds to the next UTC midnight ("_retry_")")
			} Else {
				Do $$$AssertEquals(retry, 300, limit_": Retry-After 300")
			}
			Do $$$AssertEquals(..Footprint(ws), footprint, limit_": nothing written")
			Do $$$AssertEquals(..Counts(ws, today), before, limit_": every count as it was")
			Do ..Limit(limit, 1000)
		}
		// Room for exactly one more under every limit: the limits are taken before the new row is written, so the
		// request's own row is never counted against the open issues it is checked by.
		For limit = "issues", "open_issues", "daily_issues", "analyses" {
			Do ..Limit(limit, 1 + $Case(limit, "issues": $Piece(before, " ", 1), "analyses": $Piece(before, " ", 2), "daily_issues": $Piece(before, " ", 3), : open))
		}
		Do ..Route("analyse", ws, episodeId, {}, ..NewKey(), .status, .headers, .answer)
		If '$$$AssertEquals(status, 202, "with room for exactly one under each limit the shortage's issue is raised") Do $$$LogMessage($Select($IsObject(answer): answer.%ToJSON(), 1: ""))
		Do $$$AssertEquals(..Counts(ws, today), ..Plus(before, "1 1 1"), "each limit took one")
		Do $$$AssertEquals(..OpenIssues(), open + 1, "and the new row is one more open issue")
	} Catch ex {
		Do $$$AssertFailure("TestVisitorLimits raised "_ex.DisplayString())
	}
	Kill ^||Contrast.Request
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ##class(Contrast.Test.Workspace).PutCount("issues", today, day)
	If ws '= "" Do ..Forget(ws)
}

/// With <code>CONTRAST_VISITOR_ISSUES=simulated</code> a visitor's analyse raises no product issue. Only the limit on
/// analyses applies: at it the raise is refused, while the three issue limits at 0 refuse nothing. The row is
/// <code>raising</code>, simulated, with no product uid, its raise hand-off queued and
/// <code>decision_issue_raised</code> audited with no uid; on a demo start only the analysis is counted. The worker runs
/// the analysis in our code and asks the product nothing (no issue of the product's is made): the row awaits its
/// decision with no task, holding the hash of the shortage's evidence as the evidence step stores it. The read shows it
/// simulated, with null ids and the three steps by the simulation's states and no id or name of the product's. The
/// decision through the decide route skips <code>deciding</code>: the row is <code>decided</code> at once and closed at
/// the decision's time, the operation has succeeded, nothing is queued for the product, and the read shows the task
/// step done.
Method TestSimulatedIssue()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#SETTINGS), ws = "", today = $ZDate($ZTimeStamp, 3), day = ##class(Contrast.Test.Workspace).DayIssues(today)
	Try {
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_VISITOR_ISSUES", "simulated")
		Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
		Set ws = ..Visitor("sm")
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made by Create") Quit
		Set part = ..ShortPart(ws, .episodeId)
		If '$$$AssertTrue(part '= "", "it has a shortage that wants a decision") Quit
		Set before = ..Counts(ws, today), open = ..OpenIssues(), issues = ..ProductIssues()
		If demo {
			Do ..Limit("analyses", $Piece(before, " ", 2))
			Do ..Route("analyse", ws, episodeId, {}, ..NewKey(), .status, .headers, .answer)
			Do $$$AssertEquals(status_" "_$Select($IsObject(answer) && $IsObject(answer.details): answer.details.limit, 1: ""), "429 analyses", "the limit on analyses applies to a simulated issue")
			Do ..Limit("analyses", 1000)
		}
		For limit = "issues", "open_issues", "daily_issues" { Do ..Limit(limit, 0) }
		Do ..Route("analyse", ws, episodeId, {}, ..NewKey(), .status, .headers, .answer)
		If '$$$AssertEquals(status, 202, "the analyse route answers 202, the three issue limits at 0 refusing nothing") Do $$$LogMessage($Select($IsObject(answer): answer.%ToJSON(), 1: "")) Quit
		Set id = ..Current(ws, episodeId)
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "simulated")_" "_..Col(ws, id, "route")_" ["_..Col(ws, id, "productIssueUid")_"]", "raising 1 api []", "the row raising, simulated, with no product uid")
		Do $$$AssertEquals(..Handoffs(ws, "decision_issue_raise", "queued"), 1, "its raise hand-off queued")
		Do $$$AssertEquals(..Audit(ws, "decision_issue_raised", id), {"decisionIssueId": (id), "issueUid": null, "route": "api", "simulated": true}.%ToJSON(), "decision_issue_raised audited, simulated, with no uid")
		Do $$$AssertEquals(..Counts(ws, today), ..Plus(before, $Select(demo: "0 1 0", 1: "0 0 0")), $Select(demo: "only the analysis counted", 1: "nothing counted on a local install"))
		Do $$$AssertEquals(..OpenIssues(), open, "a simulated row is never an open visitor issue")
		Set issue = ..Read(ws, episodeId)
		If $$$AssertTrue($IsObject(issue), "the read carries the decision issue") {
			Do $$$AssertEquals(issue.%GetTypeOf("simulated")_" "_issue.simulated_" "_issue.%GetTypeOf("productIssueUid")_" "_issue.%GetTypeOf("workflowTaskId"), "boolean 1 null null", "simulated, with no id the product did not issue")
			Do $$$AssertEquals(..StepStates(issue), "in_progress waiting waiting", "the three steps by the simulation's state: raising")
		}

		Set state = ..Await(ws, id, "awaiting_decision", 30)
		If '$$$AssertEquals(state, "awaiting_decision", "the worker's simulated analysis brings the row to its decision") Do $$$LogMessage(..RaiseState(ws, id)) Quit
		Do $$$AssertEquals(..Handoffs(ws, "decision_issue_raise", "delivered"), 1, "the raise hand-off delivered")
		Do $$$AssertEquals(..ProductIssues(), issues, "no issue was made in the product")
		Do $$$AssertEquals(..Col(ws, id, "workflowTaskId")_"|"_..Col(ws, id, "productIssueUid"), "|", "no task and no uid of the product's")
		Do $$$AssertEquals(##class(Contrast.Test.Loop).Value("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ws, ..Col(ws, id, "analysisOperationId")), "succeeded", "the analysis operation succeeded")
		Set generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ws)
		If $$$AssertStatusOK(##class(Contrast.Evidence).ShortageBundle(ws, generation, episodeId, .bundle), "the shortage's evidence bundle is built") {
			Do $$$AssertTrue(bundle.bundleHash '= "", "the bundle has a hash")
			Do $$$AssertEquals(..Col(ws, id, "bundleHash"), bundle.bundleHash, "the evidence step ran: the row holds the hash of the shortage's evidence")
		}
		Set issue = ..Read(ws, episodeId)
		If $$$AssertTrue($IsObject(issue), "the read carries the decision issue") {
			Set steps = issue.productSteps
			Do $$$AssertEquals(..StepStates(issue), "done done in_progress", "raised and analysed, the task waiting for the choice")
			Do $$$AssertEquals(steps.raise.%GetTypeOf("at")_" "_steps.analyse.%GetTypeOf("at"), "string string", "with the times of the simulation")
			Set ids = steps.raise.%GetTypeOf("issueUid")_" "_steps.raise.%GetTypeOf("kpiName")_" "_steps.analyse.%GetTypeOf("processName")_" "_steps.task.%GetTypeOf("workflowTaskId")
			Do $$$AssertEquals(ids, "null null null null", "and no id or name of the product's")
		}

		Set revision = ..Revision(ws)
		Set body = {"decisionIssueId": (id), "optionId": (..Col(ws, id, "rulesPick"))}
		Do body.%Set("evidenceRevision", +..Col(ws, id, "evidenceRevision"), "number")
		Do ..Route("decide", ws, episodeId, body, ..NewKey(), .status, .headers, .answer)
		If '$$$AssertEquals(status, 202, "the visitor's decision is accepted") Do $$$LogMessage($Select($IsObject(answer): answer.%ToJSON(), 1: "")) Quit
		Do $$$AssertEquals($Select($IsObject(answer): answer.operation.state, 1: ""), "succeeded", "its operation has succeeded at once")
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Revision(ws), "decided "_(revision + 1), "the row decided at once, skipping deciding; the revision one more")
		Set decidedAt = ..Col(ws, id, "decidedAt")
		Do $$$AssertTrue(decidedAt '= "", "the row holds the time of the decision")
		Do $$$AssertEquals(..Col(ws, id, "closedAt"), decidedAt, "and is closed at that time, as every decided row is")
		Do $$$AssertEquals(..Handoffs(ws, "decision_complete", ""), 0, "nothing is queued for the product")
		Set issue = ..Read(ws, episodeId)
		If $$$AssertTrue($IsObject(issue), "the read carries the decision issue") {
			Do $$$AssertEquals(..StepStates(issue), "done done done", "the three steps done")
			Do $$$AssertEquals(issue.productSteps.task.%GetTypeOf("at")_" "_issue.productSteps.task.%GetTypeOf("workflowTaskId"), "string null", "the task step at the time of the choice, with no task id")
		}
		Do $$$AssertTrue($Extract(##class(Contrast.Shortage).ActionSentence(ws, id), 1, 8) = "Decided ", "the decision's sentence is given")
	} Catch ex {
		Do $$$AssertFailure("TestSimulatedIssue raised "_ex.DisplayString())
	}
	Kill ^||Contrast.Request
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ##class(Contrast.Test.Workspace).PutCount("issues", today, day)
	If ws '= "" Do ..Forget(ws)
}

/// Runs the analyse (<var>action</var> <code>analyse</code>) or decide route on workspace <var>ws</var> in this process,
/// from where its workspace is resolved, with idempotency key <var>key</var> and body <var>body</var>; returns the HTTP
/// status, the headers <code>Retry-After</code> and <code>Location</code> by upper-case name, and the parsed answer.
ClassMethod Route(action As %String, ws As %String, episodeId As %String, body As %DynamicObject, key As %String, Output status As %Integer, Output headers, Output answer As %DynamicObject)
{
	Kill headers
	Set status = "", answer = ""
	Set path = "/contrast/api/v1/shortages/"_episodeId_"/"_action, text = body.%ToJSON()
	Do ##class(Contrast.Test.API).Prepare("POST", path, "", $ListBuild("X-Contrast-Request", "1", "Idempotency-Key", key, "Content-Type", "application/json"), text)
	Set w = ##class(Contrast.Test.DecisionGuards).Ws(ws)
	Kill ^||Contrast.Request
	Set ^||Contrast.Request("cid") = ..#CID, ^||Contrast.Request("workspaceId") = ws
	Set ^||Contrast.Request("generation") = w.generation, ^||Contrast.Request("carried") = w.generation
	Set ^||Contrast.Request("key") = key, ^||Contrast.Request("requestHash") = $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHAHash(256, "POST "_path_" "_text)), "L")
	Do ##class(Contrast.Test.API).Begin(.io, .file)
	Try {
		Set parsed = ##class(%DynamicObject).%FromJSON(text)
		If action = "analyse" {
			Set sc = ##class(Contrast.API.Shortages).Analysis(w, episodeId, parsed)
		} Else {
			Set sc = ##class(Contrast.API.Shortages).Decision(w, episodeId, parsed)
		}
	} Catch ex {
		Set failure = ex.DisplayString()
	}
	Set out = ##class(Contrast.Test.API).End(io, file)
	If $Data(failure) Throw ##class(%Exception.General).%New("the "_action_" route raised "_failure)
	Set status = +%response.Status, answer = ##class(Contrast.Test.API).Parse(out)
	For name = "Retry-After", "Location" { Set headers($ZConvert(name, "U")) = %response.GetHeader(name) }
	Kill ^||Contrast.Request
}

/// The state of decision issue <var>id</var> of <var>ws</var> once it is <var>want</var> or has failed, running one
/// pass of the hand-off worker every second for at most <var>seconds</var> seconds.
ClassMethod Await(ws As %String, id As %String, want As %String, seconds As %Integer) As %String
{
	Set until = $ZHorolog + seconds
	For {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Set state = ..Col(ws, id, "state")
		Quit:(state=want)||(state="failed")||(state="cancelled")
		Quit:$ZHorolog>=until
		Hang 1
	}
	Quit state
}

/// The state of the one raise hand-off of <var>ws</var> once it is neither queued nor running, running one pass of
/// the hand-off worker every second for at most <var>seconds</var> seconds: the raise may end after the analysis
/// process has already brought the row to its decision task.
ClassMethod AwaitRaise(ws As %String, seconds As %Integer) As %String
{
	Set until = $ZHorolog + seconds
	For {
		Set state = ..Value("SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_issue_raise'", ws)
		Quit:(state'="queued")&&(state'="running")
		Quit:$ZHorolog>=until
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Hang 1
	}
	Quit state
}

/// The decision issue of a shortage as the shortage's read gives it, with its steps; "" when it has none.
ClassMethod Read(ws As %String, episodeId As %String) As %DynamicObject
{
	Set generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Set sc = ##class(Contrast.Shortage).Read(ws, generation, episodeId, 0, .shortage, .evidence)
	If $$$ISERR(sc) || '$IsObject(shortage) Quit ""
	If $$$ISERR(##class(Contrast.API.Shortages).WithSteps(ws, shortage)) Quit ""
	Quit $Select(shortage.%GetTypeOf("decisionIssue") = "object": shortage.decisionIssue, 1: "")
}

/// The states of the three steps of a decision issue's read, raise first.
ClassMethod StepStates(issue As %DynamicObject) As %String
{
	Set steps = issue.productSteps
	Quit steps.raise.state_" "_steps.analyse.state_" "_steps.task.state
}

/// The id of the decision issue of episode <var>episodeId</var> of <var>ws</var> at its current evidence revision; ""
/// when it has none.
ClassMethod Current(ws As %String, episodeId As %String) As %String
{
	Quit ..Value("SELECT d.id FROM Contrast_Data.DecisionIssue d, Contrast_Data.ShortageEpisode e WHERE e.workspaceId = ? AND e.id = ? AND d.workspaceId = e.workspaceId AND d.episodeId = e.id AND d.evidenceRevision = e.evidenceRevision AND d.subjectKind = 'shortage'", ws, episodeId)
}

/// The product's issue of uid <var>uid</var>: its trigger type, impacted object type and impacted object id.
ClassMethod Issue(uid As %String) As %String
{
	Quit ..Value("SELECT triggerType||' '||impactedObjectType||' '||impactedObjectId FROM SC_Data.Issue WHERE uid = ?", uid)
}

/// How many issues the product holds.
ClassMethod ProductIssues() As %Integer
{
	Quit +..Value("SELECT COUNT(*) FROM SC_Data.Issue")
}

/// The detail of the newest audit of <var>type</var> on decision issue <var>id</var> of <var>ws</var>, as the JSON text
/// the audit stores, its keys in order.
ClassMethod Audit(ws As %String, type As %String, id As %String) As %String
{
	Quit ..Value("SELECT TOP 1 detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ? AND objectId = ? ORDER BY seq DESC", ws, type, id)
}

/// How many hand-offs of <var>kind</var> <var>ws</var> holds in <var>state</var> ("" for any).
ClassMethod Handoffs(ws As %String, kind As %String, state As %String) As %Integer
{
	If state = "" Quit +..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = ?", ws, kind)
	Quit +..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = ? AND state = ?", ws, kind, state)
}

/// What a refused raise must leave as it was in <var>ws</var>: the counts of its decision issues, hand-offs, audits,
/// operations and stored answers.
ClassMethod Footprint(ws As %String) As %String
{
	Set out = ""
	For table = "DecisionIssue", "Handoff", "AuditEvent", "Operation", "RequestKey" {
		Set out = out_table_":"_..Value("SELECT COUNT(*) FROM Contrast_Data."_table_" WHERE workspaceId = ?", ws)_" "
	}
	Quit out
}

/// The workspace's issues raised and analyses run, and the day's count of issues on <var>date</var>.
ClassMethod Counts(ws As %String, date As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT issuesRaised, analysesRun FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Do rs.%Next()
	Quit (+rs.%GetData(1))_" "_(+rs.%GetData(2))_" "_##class(Contrast.Workspace).DailyIssues(date)
}

/// <var>counts</var> (three numbers) plus <var>more</var> (three numbers), place by place.
ClassMethod Plus(counts As %String, more As %String) As %String
{
	Quit ($Piece(counts, " ", 1) + $Piece(more, " ", 1))_" "_($Piece(counts, " ", 2) + $Piece(more, " ", 2))_" "_($Piece(counts, " ", 3) + $Piece(more, " ", 3))
}

/// The visitors' decision issues in an open state and not simulated, in their workspaces' current generations.
ClassMethod OpenIssues() As %Integer
{
	Quit +..Value("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue d, Contrast_Data.Workspace w WHERE w.kind = 'visitor' AND d.workspaceId = w.id AND d.generation = w.generation AND d.simulated = 0 AND d.state IN ('raising', 'analysing', 'awaiting_decision', 'deciding')")
}

/// Sets the value of <var>limit</var> for the test.
ClassMethod Limit(limit As %String, value As %Integer)
{
	Set setting = $Case(limit, "issues": "CONTRAST_MAX_ISSUES_PER_WORKSPACE", "open_issues": "CONTRAST_MAX_OPEN_VISITOR_ISSUES",
		"daily_issues": "CONTRAST_MAX_VISITOR_ISSUES_PER_DAY", "analyses": "CONTRAST_MAX_ANALYSES_PER_WORKSPACE")
	Do ##class(Contrast.Test.API).PutSetting(setting, value)
}

/// The raise hand-off of decision issue <var>id</var> in words, for a failure message.
ClassMethod RaiseState(ws As %String, id As %String) As %String
{
	Quit ..Col(ws, id, "state")_"; "_##class(Contrast.Test.Loop).RaiseSummary(ws, id)
}

/// A visitor's workspace made by Create for a visitor of this process named by <var>tag</var>.
ClassMethod Visitor(tag As %String) As %String
{
	Quit ##class(Contrast.Test.DecisionGuards).Visitor(tag)
}

/// The part and the episode of the first shortage of <var>ws</var> that wants a decision and has no issue yet.
ClassMethod ShortPart(ws As %String, Output episodeId As %String) As %String
{
	Quit ##class(Contrast.Test.DecisionGuards).ShortPart(ws, .episodeId)
}

/// The revision of workspace <var>ws</var>.
ClassMethod Revision(ws As %String) As %Integer
{
	Quit ##class(Contrast.Test.DecisionGuards).Revision(ws)
}

/// Column <var>column</var> of decision issue <var>id</var> of <var>ws</var>.
ClassMethod Col(ws As %String, id As %String, column As %String) As %String
{
	Quit ##class(Contrast.Test.DecisionGuards).Col(ws, id, column)
}

/// The first column of the first row <var>sql</var> answers with <var>args</var>, "" when none.
ClassMethod Value(sql As %String, args...) As %String
{
	Quit ##class(Contrast.Test.DecisionGuards).Value(sql, args...)
}

/// A new idempotency key.
ClassMethod NewKey() As %String
{
	Quit ##class(Contrast.Test.DecisionGuards).NewKey()
}

/// Removes a test's workspace and every row written for it.
ClassMethod Forget(ws As %String)
{
	Do ##class(Contrast.Test.DecisionGuards).Forget(ws)
}

}
