/// <p><b>In short.</b> Proves the humidity decision's loop through the product: the analysis process, its callbacks and
/// the hand-off that completes a humidity decision. <code>scripts/checks/run.sh</code> runs each test method on the
/// fixture its row of the id table names. It never leaves an alert it made open: each ends in a final state and its
/// episode is removed, while the product keeps the issues.</p>
/// Tests of the humidity decision's loop through the product: the analysis process
/// <class>Contrast.BP.HumidityAnalysis</class>, its callbacks in <class>Contrast.Weather.Callbacks</class> and the
/// hand-off that completes a humidity decision.
/// <p>Each test makes its own damp-spell alerts in the base workspace, as the weather pass raises one: an exposure
/// episode of its own, ended and weeks before the replayed spell (so the humidity status still shows the replay), and its
/// humidity decision issue <code>raising</code> with its analysis operation. An alert of the issue API's route gets its
/// product issue as the raise hand-off creates it, naming the analysis process, and its analysis started once. The
/// tests that reach the product need <code>CONTRAST_TEST_MODE=1</code> and an installed instance whose production runs;
/// the hand-off worker's item is held while they drive the worker themselves. The product keeps every issue the tests
/// create. At the end every alert the tests made is left in a final state and their episodes are removed.</p>
Class Contrast.Test.HumidityLoop Extends %UnitTest.TestCase
{

Parameter CID = "c-humidity-test-0000000000000001";

/// Seconds a test waits for an analysis to reach the product's workflow, which it does at the product's next full
/// minute at the latest.
Parameter ANALYSISWAIT = 150;

/// Seconds a test waits for a choice to be recorded and confirmed: past the decision's 60-second deadline.
Parameter DECISIONWAIT = 90;

/// The temporary global the tests keep their state in.
Parameter TEMP = "^IRIS.Temp.ContrastHumidityTest";

Method OnBeforeAllTests() As %Status
{
	Kill @..#TEMP
	Set location = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
	Merge @..#TEMP@("kpiIssued") = ^Contrast.KpiIssued("Location", location)
	Quit ..RemoveOwn()
}

Method OnAfterAllTests() As %Status
{
	Set location = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
	Kill ^Contrast.KpiIssued("Location", location)
	Merge ^Contrast.KpiIssued("Location", location) = @..#TEMP@("kpiIssued")
	Do ..UnpinAddress()
	Do ..Settle()
	Set sc = ..RemoveOwn()
	Kill @..#TEMP, ^Contrast.TestFailAt("workflow_action_status")
	Quit sc
}

/// An alert of the issue API's route reaches the product's worklist: the analysis writes the two scenarios, the one
/// decision task goes to role <code>ContrastInspection</code> with the alert's exact subject and no actions of its own,
/// its text saying that the decision is made on Contrast's page and giving the page's address (the address settings set
/// to known values while the process writes it), and the alert awaits its decision. The choice <code>inspect</code>,
/// made as the decide route
/// makes it, is sent by the hand-off that completes a decision: one inspection task with the same subject and the
/// actions <code>Done,Withdrawn</code> is sent to its own role, <code>ContrastInspectors</code>, the product's issue
/// reads closed by the process with A, and the alert is decided. A person who marks the inspection task Done in the
/// worklist answers the inspection process, which records the time on the decision; nothing else of the decision
/// changes and the product keeps the task complete. The inspection callback asked again after that sends no second
/// inspection task.
Method TestInspect()
{
	Set held = 0
	Try {
		Quit:'..Needs()
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Do ..PinAddress()
		Quit:'..Raise("api", .row)
		Quit:'..AwaitDecision(row)
		Do ..UnpinAddress()
		Set subject = row.workspaceId _ "/" _ row.id
		Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision"))
		Quit:'$$$AssertTrue($IsObject(task), "one open decision task has the subject " _ subject)
		Do $$$AssertEquals(task.%RoleName _ " [" _ task.%Actions _ "]", "ContrastInspection []", "the decision task is for role ContrastInspection, with no actions of its own")
		Do $$$AssertTrue(task.%Message [ ("cid " _ row.correlationId) && (task.%Message [ "Damp spell near "), "the task's message carries the correlation id and the damp spell in words")
		Do $$$AssertEquals($Extract(task.%Message, 1, 16) _ "|" _ $Piece(task.%Message, $Char(10), *), "Damp spell near |cid " _ row.correlationId, "as the product holds it, the text opens with the damp spell and ends with the correlation id")
		Do $$$AssertTrue(task.%Message [ ("Decide on Contrast's page whether the stock that may have been exposed is inspected: " _ ..PinnedAddress() _ " "), "and says that the decision is made on Contrast's page, at its address (" _ task.%Message _ ")")
		Do $$$AssertEquals(..Tasks(subject), 1, "the decision task is the only task on the subject")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection"), "", "no inspection task before the choice")
		Do $$$AssertTrue((row.workflowTaskId = "") || (row.workflowTaskId = task.%Id()), "the decision task's id is recorded, or left for later (" _ row.workflowTaskId _ ")")
		Do $$$AssertTrue($Length(row.bundleHash) = 64, "the damp spell's evidence hash is stored")

		Set syncs = ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'humidity_flag_sync'")
		Quit:'$$$AssertStatusOK(..Choose(row, "inspect", "panel"), "the choice inspect is recorded as the decide route records it")
		Quit:'..Deliver(row.id, "decision_complete", ..#DECISIONWAIT, "delivered")
		Do $$$AssertEquals(..Field(row.id, "state"), "decided", "the alert is decided")
		Set syncs = ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'humidity_flag_sync'") - syncs
		Do $$$AssertEquals(syncs, ..KpiInForce(), "the decision writes a flag sync for the warehouse only while the humidity route in force is kpi")
		Set inspection = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection")
		Set open = ##class(EnsLib.Workflow.TaskResponse).%OpenId(inspection)
		Quit:'$$$AssertTrue($IsObject(open), "one inspection task is open on the subject " _ subject)
		Do $$$AssertEquals(open.%RoleName _ " " _ open.%Actions, "ContrastInspectors Done,Withdrawn", "the inspection task is for its own role, ContrastInspectors, with the actions Done,Withdrawn")
		Do $$$AssertTrue(open.%Message [ "Mark Done when inspected.", "the inspection task's message says what to do")
		Do $$$AssertEquals($Extract(open.%Message, 1, 21) _ "|" _ $Piece(open.%Message, $Char(10), *), "Inspect the stock at |cid " _ row.correlationId, "it opens with what to inspect and ends with the correlation id, its last line")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision"), "", "the decision task is no longer open")
		Do $$$AssertEquals(..Tasks(subject), 2, "two tasks on the subject: the decision task and one inspection task")
		Set answer = ##class(Contrast.Weather.Callbacks).InspectionTask(row.productIssueUid, .again, .actions, .message)
		Do $$$AssertEquals(answer _ "|" _ again _ "|" _ actions _ "|" _ message, "stop|||", "a second inspection task is never sent while one is open on the subject")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection") _ " " _ ..Tasks(subject), inspection _ " 2", "the one inspection task stays open, and the subject still has two tasks")
		Set issue = ..Settled(row.productIssueUid)
		Do $$$AssertTrue($IsObject(issue) && (issue.status = "closed") && (issue.resolutionType = "bpl") && (issue.latestAnalysis.actionTaken = "A"), "the product's issue reads closed by the process with A")
		Set scenarios = $Select($IsObject(issue) && $IsObject(issue.latestAnalysis): issue.latestAnalysis.scenarios, 1: "")
		Do $$$AssertTrue($IsObject(scenarios) && (scenarios.%Size() = 2) && (scenarios.%Get(0).optionNumber = "A") && (scenarios.%Get(1).supportingData = "dismiss"), "the product's analysis holds the two scenarios, A inspect and B dismiss")

		Set revision = ..Field(row.id, "state") _ " " _ ..Field(row.id, "closedAt")
		Do $$$AssertEquals(..Field(row.id, "inspectedAt"), "", "no inspection time on the decision before the answer")
		Do $$$AssertStatusOK(##class(EnsLib.Workflow.Engine).CompleteTask(open, "Done"), "a person marks the inspection task Done in the worklist")
		For try = 1:1:30 {
			Quit:..Field(row.id, "inspectedAt")'=""
			Hang 1
		}
		Do $$$AssertTrue(..Field(row.id, "inspectedAt") '= "", "the inspection process receives the answer and records the time on the decision")
		Do $$$AssertEquals(..Field(row.id, "state") _ " " _ ..Field(row.id, "closedAt"), revision, "marking it Done changes nothing else of the decision")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM EnsLib_Workflow.TaskResponse WHERE ID = ? AND TaskStatus_IsComplete = 1 AND %Action = 'Done'", inspection), 1, "the product keeps the task complete with Done")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection"), "", "the inspection task marked Done is no longer open")
		Set answer = ##class(Contrast.Weather.Callbacks).InspectionTask(row.productIssueUid, .again, .actions, .message)
		Do $$$AssertEquals(answer _ "|" _ again _ "|" _ actions _ "|" _ message, "stop|||", "asked again once the inspection is marked Done, the callback sends no second inspection task")
		Do $$$AssertEquals(..Tasks(subject), 2, "and the subject still has two tasks")
	} Catch ex {
		Do $$$AssertFailure("TestInspect raised " _ ex.DisplayString())
	}
	Do ..UnpinAddress()
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The choice <code>dismiss</code>, made as the decide route makes it, is sent by the hand-off that completes a
/// decision: the process sends no inspection task, the product's issue reads closed by the process with B, and the
/// alert is decided with no task left open on its subject.
Method TestDismiss()
{
	Set held = 0
	Try {
		Quit:'..Needs()
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Quit:'..Raise("api", .row)
		Quit:'..AwaitDecision(row)
		Set subject = row.workspaceId _ "/" _ row.id
		Quit:'$$$AssertStatusOK(..Choose(row, "dismiss", "panel"), "the choice dismiss is recorded as the decide route records it")
		Quit:'..Deliver(row.id, "decision_complete", ..#DECISIONWAIT, "delivered")
		Do $$$AssertEquals(..Field(row.id, "state") _ " " _ ..Field(row.id, "selectedOption"), "decided dismiss", "the alert is decided dismiss")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection"), "", "no inspection task after dismiss")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision"), "", "no decision task left open")
		Do $$$AssertEquals(..Tasks(subject), 1, "the decision task was the only task on the subject")
		Set issue = ..Settled(row.productIssueUid)
		Do $$$AssertTrue($IsObject(issue) && (issue.status = "closed") && (issue.resolutionType = "bpl") && (issue.latestAnalysis.actionTaken = "B"), "the product's issue reads closed by the process with B")
	} Catch ex {
		Do $$$AssertFailure("TestDismiss raised " _ ex.DisplayString())
	}
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The decision task is answered A through the workflow engine, as the Interoperability worklist answers it. The
/// process sends the inspection task first, as it does for every A, and then the product refuses its status call: an
/// answer made outside the product's own issue workflow is never in <code>workflow action triggered</code>. So the
/// process asks Contrast to record the failure: the alert leaves awaiting decision for failed, the state the page
/// offers a retry from, no choice is stored, and the failure's cause is the worklist, whose sentence says that decisions
/// are made on Contrast's page.
Method TestWorklistRefused()
{
	Set held = 0
	Try {
		Quit:'..Needs()
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Quit:'..Raise("api", .row)
		Quit:'..AwaitDecision(row)
		Set subject = row.workspaceId _ "/" _ row.id
		Set mark = ##class(Contrast.Test.Analysis).LastLogId()
		Quit:'..AnswerTask(subject, "A")
		Quit:'..AwaitState(row.id, "failed,deciding,decided", ..#DECISIONWAIT)
		Do $$$AssertEquals(..Field(row.id, "state") _ "|" _ ..Field(row.id, "selectedOption"), "failed|", "the alert leaves awaiting decision for failed, with no choice stored")
		Do $$$AssertTrue(..Cause(row.id) [ """cause"":""worklist""", "the failure names the worklist (" _ ..Cause(row.id) _ ")")
		Do $$$AssertEquals(..AwaitLine(mark, "analysis_failed", "decision task of " _ row.id _ " was answered in the product's worklist, so the alert is failed; it is decided on Contrast's page after Try again", 10), 1, "and its line says that a person answered the task in the worklist, and where the alert is decided")
		Do $$$AssertEquals(##class(Contrast.Test.Analysis).LogLines(mark, "workflow_action_failed", "humidity analysis; the choice is not handed"), 1, "the refused status call is reported in one error line")
		Do $$$AssertTrue(##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection") '= "", "the inspection task, sent before the status call, is open")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE objectId = ? AND kind = 'decision_complete'", row.id), 0, "no hand-off follows")
	} Catch ex {
		Do $$$AssertFailure("TestWorklistRefused raised " _ ex.DisplayString())
	}
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The decision task is answered <code>Approve</code>, the one answer the product's worklist offers for a task with no
/// actions of its own. It is not a choice: no inspection task is sent and nothing is reported to the product, and the
/// process asks Contrast to record the failure, so the alert is failed with the worklist named as its cause, never left
/// awaiting a decision whose task is gone. A retry opens a new task.
Method TestWorklistApprove()
{
	Set held = 0
	Try {
		Quit:'..Needs()
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Quit:'..Raise("api", .row)
		Quit:'..AwaitDecision(row)
		Set subject = row.workspaceId _ "/" _ row.id
		Set mark = ##class(Contrast.Test.Analysis).LastLogId()
		Quit:'..AnswerTask(subject, "Approve")
		Quit:'..AwaitState(row.id, "failed,deciding,decided", ..#DECISIONWAIT)
		Do $$$AssertEquals(..Field(row.id, "state") _ "|" _ ..Field(row.id, "selectedOption"), "failed|", "the alert is failed, with no choice stored")
		Do $$$AssertTrue(..Cause(row.id) [ """cause"":""worklist""", "the failure names the worklist (" _ ..Cause(row.id) _ ")")
		Do $$$AssertEquals(##class(Contrast.Test.Analysis).LogLines(mark, "worklist_answer", "was answered Approve in the product's worklist, which is not a choice"), 1, "one line says the worklist's answer is not a choice")
		Do $$$AssertEquals(..AwaitLine(mark, "analysis_failed", "decision task of " _ row.id _ " was answered in the product's worklist, so the alert is failed; it is decided on Contrast's page after Try again", 10), 1, "and the failure's line says that the task was answered in the worklist, and where the alert is decided")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection"), "", "no inspection task is sent")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE objectId = ? AND kind = 'decision_complete'", row.id), 0, "and no hand-off follows")
	} Catch ex {
		Do $$$AssertFailure("TestWorklistApprove raised " _ ex.DisplayString())
	}
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The decision task's text, as the process sends it: the damp spell in words, then that the decision is made on
/// Contrast's page, with the page's address as the start's ready line gives it for the address settings set to known
/// values, and that an answer given in the worklist is not recorded and leaves the alert failed, then the correlation
/// id as its last line, <code>cid &lt;id&gt;</code>; on the public demo the address is the page's path, with no host,
/// and the other lines are the same; the letters a choice
/// comes back with stay A and B. A failure the process reports for a choice made on Contrast's page, once its hand-off
/// is completing it, writes nothing and answers done, the report handled: that hand-off reads the product's issue and
/// settles it.
Method TestTaskText()
{
	Set held = 0
	Try {
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Quit:'..Raise("api", .row, , 0)
		Quit:'$$$AssertStatusOK(..Force(row.id, "analysing"), "an alert's analysis runs")
		Do ..PinAddress()
		Set answer = ##class(Contrast.Weather.Callbacks).ReadyForTask(row.productIssueUid, .subject, .actions, .message)
		Do ..UnpinAddress()
		Do $$$AssertEquals(answer _ " " _ ##class(Contrast.Product.Workflow).KeyOf(subject) _ " " _ actions, "go base/" _ row.id _ " A,B", "the task is ready, with the alert's key and the letters A and B")
		Do $$$AssertEquals(subject, "Damp spell: inspect the stock or dismiss [base/" _ row.id _ "]", "its subject says what is asked, then the key in brackets")
		Do $$$AssertEquals($Extract($Piece(message, $Char(10), 1), 1, 16), "Damp spell near ", "the text opens with the damp spell in words")
		Do $$$AssertEquals($Piece(message, $Char(10), 4), "cid " _ row.correlationId, "and ends with the correlation id, its last line")
		Do $$$AssertEquals($Length(message, $Char(10)), 4, "which nothing follows")
		Do $$$AssertEquals($Piece(message, $Char(10), 2), "Decide on Contrast's page whether the stock that may have been exposed is inspected: " _ ..PinnedAddress() _ " (the humidity alert on the board).", "the text says where the decision is made, at the address the settings give")
		Do $$$AssertEquals($Piece(message, $Char(10), 3), "This task shows that a decision waits: Contrast completes it with the choice made on its page. An answer given here ends the task and records no decision.", "and what an answer in the worklist does")
		// On the public demo the text gives the page's path, never an address inside the demo's host; the rest is the same.
		Set demoSaved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_DEMO")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DEMO", "1")
		Set answer = ##class(Contrast.Weather.Callbacks).ReadyForTask(row.productIssueUid, .subject, .actions, .demoMessage)
		Do ##class(Contrast.Test.API).RestoreSettings(demoSaved)
		Set demoSaved = ""
		Do $$$AssertEquals(answer, "go", "on the demo too the task is ready")
		Do $$$AssertEquals($Piece(demoMessage, $Char(10), 2), "Decide on Contrast's page whether the stock that may have been exposed is inspected: /contrast/ (the humidity alert on the board).", "on the demo the text gives the page's path")
		Do $$$AssertTrue(demoMessage '[ "://", "and no address with a host")
		Do $$$AssertEquals($Piece(demoMessage, $Char(10), 1) _ $Piece(demoMessage, $Char(10), 3, *), $Piece(message, $Char(10), 1) _ $Piece(message, $Char(10), 3, *), "the other lines are as on an installation")

		Quit:'$$$AssertStatusOK(..Force(row.id, "awaiting_decision"), "the alert awaits its decision")
		Quit:'$$$AssertStatusOK(..Choose(row, "inspect", "panel"), "the choice inspect is made on Contrast's page")
		Set audits = ..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE objectId = ?", row.id)
		Set answer = ##class(Contrast.Weather.Callbacks).AnalysisFailed(row.productIssueUid, "500 ERROR #5001: Issue is not in Workflow action triggered status.")
		Do $$$AssertEquals(answer, "done", "a failure reported for a choice made on the page answers done, the report handled")
		Do $$$AssertEquals(..Field(row.id, "state") _ " " _ ..OperationState(row.id, "decision"), "deciding pending", "and writes nothing: the alert is deciding, its decision operation pending")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE objectId = ?", row.id), audits, "with nothing audited")
	} Catch ex {
		Do $$$AssertFailure("TestTaskText raised " _ ex.DisplayString())
	}
	If $Get(demoSaved) '= "" Do ##class(Contrast.Test.API).RestoreSettings(demoSaved)
	Do ..UnpinAddress()
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The page's address in the decision task's text, for each form of the address settings on the Docker route: a
/// loopback or every address gives <code>localhost</code>, another IPv4 address is used as it is, an IPv6 address is
/// bracketed once, whether it is given with brackets or without, and a port setting that is not a number gives 8080. On the package manager's route the address is the
/// Management Portal's, which only the reader knows. A task's message gives the same address, except on the public
/// demo, where it gives the page's path and the page's address is left as it is. The stored settings are put back
/// afterwards.
Method TestPageAddress()
{
	Try {
		Do ..PinAddress()
		Set ^Contrast.Config("route") = "docker"
		Set cases = $ListBuild("127.0.0.1|26987|http://localhost:26987/contrast/", "0.0.0.0|26988|http://localhost:26988/contrast/", "::1|26989|http://localhost:26989/contrast/", "::|26990|http://localhost:26990/contrast/", "192.168.0.20|26991|http://192.168.0.20:26991/contrast/", "fd00::5|26992|http://[fd00::5]:26992/contrast/", "127.0.0.1|web|http://localhost:8080/contrast/", "[::1]|26993|http://localhost:26993/contrast/", "[::]|26994|http://localhost:26994/contrast/", "[fd00::5]|26995|http://[fd00::5]:26995/contrast/")
		For i = 1:1:$ListLength(cases) {
			Set case = $ListGet(cases, i), bind = $Piece(case, "|", 1), port = $Piece(case, "|", 2)
			Set ^Contrast.Config("setting", "CONTRAST_BIND_ADDRESS") = bind, ^Contrast.Config("setting", "CONTRAST_WEB_PORT") = port
			Do $$$AssertEquals(##class(Contrast.Weather.Callbacks).PageAddress(), $Piece(case, "|", 3), "bind address " _ bind _ " and port " _ port)
		}
		Kill ^Contrast.Config("route")
		Do $$$AssertEquals(##class(Contrast.Weather.Callbacks).PageAddress(), "/contrast/index.html at this instance's Management Portal address", "on the package manager's route the page is at the Management Portal's address")
		// A task's message gives the same address on an installation. On the public demo the instance is published at an
		// address inside the demo's host: the message gives the page's path, and the page's address stays as it is.
		Set demoSaved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_DEMO")
		Set ^Contrast.Config("route") = "docker"
		Set ^Contrast.Config("setting", "CONTRAST_BIND_ADDRESS") = "10.88.0.2", ^Contrast.Config("setting", "CONTRAST_WEB_PORT") = 8080
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DEMO", "0")
		Do $$$AssertEquals(##class(Contrast.Weather.Callbacks).TaskAddress(), "http://10.88.0.2:8080/contrast/", "on an installation the task's address is the page's")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DEMO", "1")
		Do $$$AssertEquals(##class(Contrast.Weather.Callbacks).TaskAddress(), "/contrast/", "on the demo the task's address is the page's path")
		Do $$$AssertEquals(##class(Contrast.Weather.Callbacks).PageAddress(), "http://10.88.0.2:8080/contrast/", "and the page's address is unchanged")
		Kill ^Contrast.Config("route")
		Do $$$AssertEquals(##class(Contrast.Weather.Callbacks).TaskAddress(), "/contrast/", "on the demo the path, whatever the route")
	} Catch ex {
		Do $$$AssertFailure("TestPageAddress raised " _ ex.DisplayString())
	}
	If $Get(demoSaved) '= "" Do ##class(Contrast.Test.API).RestoreSettings(demoSaved)
	Do ..UnpinAddress()
}

/// The decision task is answered B in the product's worklist while the process's status call is set to fail. No
/// hand-off follows a choice made there, so the process asks Contrast to record the failure with the product's
/// message: the alert leaves awaiting decision for failed, is never recorded decided, and no choice is stored.
Method TestStatusCallFails()
{
	Set held = 0
	Try {
		Quit:'..Needs()
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Quit:'..Raise("api", .row)
		Quit:'..AwaitDecision(row)
		Set ^Contrast.TestFailAt("workflow_action_status", row.productIssueUid) = 1
		Set mark = ##class(Contrast.Test.Analysis).LastLogId()
		Quit:'..AnswerTask(row.workspaceId _ "/" _ row.id, "B")
		Quit:'..AwaitState(row.id, "failed,deciding,decided", ..#DECISIONWAIT)
		Do $$$AssertEquals(..Field(row.id, "state"), "failed", "the alert leaves awaiting decision for failed, never decided")
		Do $$$AssertEquals(..Field(row.id, "selectedOption"), "", "no choice is stored")
		Do $$$AssertTrue('$Data(^Contrast.TestFailAt("workflow_action_status", row.productIssueUid)), "the process reached its status call, which failed")
		Do $$$AssertEquals(##class(Contrast.Test.Analysis).LogLines(mark, "workflow_action_failed", "humidity analysis; the choice is not handed"), 1, "the process reported it and asked Contrast to record the failure")
		Do $$$AssertEquals(##class(Contrast.Test.Analysis).LogLines(mark, "workflow_action_failed", "records the decision failed"), 0, "that line says only what has happened, not that the failure is recorded")
		Do $$$AssertEquals(..AwaitLine(mark, "analysis_failed", "decision task of " _ row.id _ " was answered in the product's worklist, so the alert is failed", 10), 1, "one line says the alert is failed by the worklist's answer, once that is recorded")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE objectId = ? AND kind = 'decision_complete'", row.id), 0, "no hand-off follows a choice made in the worklist")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE objectId = ? AND type = 'handoff_failed'", row.id), 1, "the failure is audited once")
		Do $$$AssertEquals(..OperationState(row.id, "analysis") _ " " _ ..OperationState(row.id, "decision"), "succeeded ", "the analysis operation stays succeeded and no decision operation was made")
	} Catch ex {
		Do $$$AssertFailure("TestStatusCallFails raised " _ ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("workflow_action_status")
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The decision task is answered B in the product's worklist while the status call is set to fail and another process
/// holds the base workspace's lock through every attempt the process makes to record the failure. The process keeps
/// what it had to record, <code>^Contrast.KeptChoice(issueUid) = $ListBuild(callbacks, step, letter, failure,
/// keptAt)</code>, and says so in one line that names the alert and the choice; no line says the alert is failed, and
/// the alert keeps its state until the kept answer is recorded. Recorded then by the very callback the hand-off
/// worker's pass calls for it, the alert is failed as the process would have left it.
Method TestChoiceKept()
{
	Set held = 0
	Try {
		Quit:'..Needs()
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Quit:'..Raise("api", .row)
		Quit:'..AwaitDecision(row)
		Set ^Contrast.TestFailAt("workflow_action_status", row.productIssueUid) = 1
		Quit:'..HoldBase(130)
		Set mark = ##class(Contrast.Test.Analysis).LastLogId()
		Quit:'..AnswerTask(row.workspaceId _ "/" _ row.id, "B")
		Set kept = ..AwaitLine(mark, "choice_kept", "The failed action of the choice B of " _ row.id _ " is kept: the workspace stayed busy, so it is recorded at the hand-off worker's next pass.", 110)
		Do ..FreeBase()
		Do $$$AssertEquals(kept, 1, "one line says the failed action of the choice B of " _ row.id _ " is kept and will be recorded")
		Set node = $Get(^Contrast.KeptChoice(row.productIssueUid))
		Do $$$AssertEquals($ListGet(node, 1) _ "|" _ $ListGet(node, 2) _ "|" _ $ListGet(node, 3) _ "|" _ $ListLength(node), "Contrast.Weather.Callbacks|failed|B|5", "the answer is kept as callbacks, step, letter, failure and time")
		Do $$$AssertTrue(($ListGet(node, 4) '= "") && ($ListGet(node, 5) ? 4N1"-"2N1"-"2N1" "2N1":"2N1":"2N), "with the product's message and the time it was kept (" _ $ListGet(node, 5) _ ")")
		Do $$$AssertEquals(##class(Contrast.Test.Analysis).LogLines(mark, "analysis_busy", "gave up while reporting a failure after asking 11 times"), 1, "after the process asked eleven times")
		Do $$$AssertEquals(##class(Contrast.Test.Analysis).LogLines(mark, "workflow_action_failed", "humidity analysis; the choice is not handed to Contrast."), 1, "the refused status call's line says only that the choice is not handed over")
		Do $$$AssertEquals(##class(Contrast.Test.Analysis).LogLines(mark, "analysis_failed", row.id), 0, "no line says the alert is failed")
		Do $$$AssertEquals(..Field(row.id, "state") _ "|" _ ..Field(row.id, "selectedOption"), "awaiting_decision|", "the alert keeps its state until the kept answer is recorded")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE objectId = ? AND type = 'handoff_failed'", row.id), 0, "and no failure is audited yet")
		Set answer = $ClassMethod($ListGet(node, 1), "AnalysisFailed", row.productIssueUid, $ListGet(node, 4))
		Do $$$AssertEquals(answer _ " " _ ..Field(row.id, "state"), "go failed", "recorded by the callback the worker's pass calls for it, the alert is failed")
		Do $$$AssertTrue(..Cause(row.id) [ """cause"":""worklist""", "as the process would have left it")
	} Catch ex {
		Do $$$AssertFailure("TestChoiceKept raised " _ ex.DisplayString())
	}
	If $IsObject($Get(row)) Kill ^Contrast.KeptChoice(row.productIssueUid)
	Do ..FreeBase()
	Kill ^Contrast.TestFailAt("workflow_action_status")
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// A second delivery of the analysis, while its decision task is open and again while the choice is being completed,
/// ends at once: the begin callback answers done, no scenario is written again, no action is not saved over the
/// analysis that holds the task, nothing of ours is written, and the alert and its task are as they were. The decision
/// then completes as usual.
Method TestDuplicateAnalysis()
{
	Set held = 0
	Try {
		Quit:'..Needs()
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Quit:'..Raise("api", .row)
		Quit:'..AwaitDecision(row)
		Set subject = row.workspaceId _ "/" _ row.id, uid = row.productIssueUid
		Set task = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision")
		Set record = ..AnalysisRecord(uid)
		Quit:'$$$AssertTrue((task '= "") && (record '= ""), "the decision task is open and the product's request named the analysis record")
		Set scenarios = ..Scenarios(record)
		Do $$$AssertTrue(scenarios >= 0, "the analysis record's scenarios are read (" _ scenarios _ ")")
		Set answer = ##class(Contrast.Weather.Callbacks).BeginAnalysis(uid, "Location", ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID"), "externalEvent", "", "workflow", .ws, .generation, .id, .episode, .revision)
		Do $$$AssertEquals(answer _ "|" _ ws _ "|" _ id, "done||", "the begin callback answers done for an alert awaiting its decision")
		For state = "awaiting_decision", "deciding" {
			If state = "deciding" Quit:'$$$AssertStatusOK(..Choose(row, "dismiss", "panel"), "the choice dismiss is recorded as the decide route records it")
			Set audits = ..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE objectId = ?", row.id)
			Quit:'..Duplicate(uid, record)
			Do $$$AssertEquals(..Field(row.id, "state"), state, "after a second delivery the alert is still " _ state)
			Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision") _ " " _ ..Tasks(subject), task _ " 1", "its decision task is still the one task on the subject, open")
			Do $$$AssertTrue(..Resolution(record) '= "noAction", "no action is not saved over the analysis that holds the task (" _ ..Resolution(record) _ ")")
			Set now = ..Scenarios(record)
			Do $$$AssertEquals(now, scenarios, "no scenario is written again (the record holds " _ now _ "; it held " _ scenarios _ " before)")
			Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE objectId = ?", row.id), audits, "and nothing is audited")
		}
		Quit:'..Deliver(row.id, "decision_complete", ..#DECISIONWAIT, "delivered")
		Do $$$AssertEquals(..Field(row.id, "state") _ " " _ ..Field(row.id, "selectedOption"), "decided dismiss", "the decision then completes as usual")
	} Catch ex {
		Do $$$AssertFailure("TestDuplicateAnalysis raised " _ ex.DisplayString())
	}
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The begin callback with the five fields of the product's issue. A damp-spell KPI issue for the warehouse links the
/// alert of the KPI route that waits for it, records the warehouse as having had a KPI issue and starts the analysis;
/// a second call answers the same and writes nothing more. With no alert waiting, such an issue is stopped and closed
/// as not needed, once, by a cancel the worker delivers. An issue of another KPI or object is not ours: stopped, nothing
/// written. No product call is made by the callback. The start's own alerts that wait for a KPI issue are set aside
/// while the test runs, so only the test's alert waits.
Method TestBeginKpi()
{
	Set held = 0, location = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
	Try {
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Kill ^Contrast.KpiIssued("Location", location)
		Do ..Settle()
		Quit:'..Park()
		Quit:'..Raise("kpi", .row)
		Set uid = ..NewUid("kpi")
		Set answer = ##class(Contrast.Weather.Callbacks).BeginAnalysis(uid, "Location", location, "KPI", "ContrastDampSpell", "open", .ws, .generation, .id, .episode, .revision)
		Do $$$AssertEquals(answer _ " " _ ws _ " " _ id _ " " _ episode _ " " _ revision, "go base " _ row.id _ " " _ row.episodeId _ " 1", "the KPI issue is linked to the waiting alert, and the analysis goes on")
		Do $$$AssertEquals(generation, row.generation, "with the alert's generation")
		Do $$$AssertEquals(..Field(row.id, "state") _ " " _ ..Field(row.id, "productIssueUid"), "analysing " _ uid, "the alert takes the issue's uid and is analysing")
		Do $$$AssertTrue(..Field(row.id, "linkedAt") '= "", "the link's time is kept")
		Do $$$AssertEquals($Get(^Contrast.KpiIssued("Location", location)), uid, "the warehouse is recorded as having had a KPI issue")
		Do $$$AssertEquals(..OperationState(row.id, "analysis"), "running", "the analysis operation runs")
		Set raised = "SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE objectId = ? AND type = 'decision_issue_raised' AND detail [ ?"
		Do $$$AssertEquals(..Count(raised, row.id, """issueUid"":""" _ uid _ """"), 1, "the link is audited once, with the issue's uid")
		Set again = ##class(Contrast.Weather.Callbacks).BeginAnalysis(uid, "Location", location, "KPI", "ContrastDampSpell", "open", .ws, .generation, .id, .episode, .revision)
		Do $$$AssertEquals(again _ " " _ id, "go " _ row.id, "a second call answers the same")
		Do $$$AssertEquals(..Count(raised, row.id, """issueUid"":""" _ uid _ """"), 1, "and writes nothing more")

		Set other = ..NewUid("other")
		Set cancels = "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE kind = 'decision_task_cancel' AND objectType = 'product_issue' AND objectId = ?"
		Set answer = ##class(Contrast.Weather.Callbacks).BeginAnalysis(other, "Product", "PART001", "KPI", "ContrastDecisionRequired", "open", .ws, .generation, .id, .episode, .revision)
		Do $$$AssertEquals(answer _ "|" _ ws _ "|" _ id, "stop||", "an issue of another KPI is not ours")
		Do $$$AssertEquals(..Count(cancels, other) _ " " _ $Get(^Contrast.KpiIssued("Location", location)), "0 " _ uid, "and nothing is written for it")

		Set spare = ..NewUid("spare")
		For call = 1, 2 {
			Set answer(call) = ##class(Contrast.Weather.Callbacks).BeginAnalysis(spare, "Location", location, "kpi", "contrastdampspell", "open", .ws, .generation, .id, .episode, .revision)
		}
		Do $$$AssertEquals(answer(1) _ " " _ answer(2), "stop stop", "a damp-spell KPI issue with no alert waiting is stopped, also when it comes again")
		Do $$$AssertEquals($Get(^Contrast.KpiIssued("Location", location)), spare, "the warehouse is recorded as having had that issue")
		Do $$$AssertEquals(..Count(cancels, spare), 1, "one cancel closes it as not needed")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT payload FROM Contrast_Data.Handoff WHERE kind = 'decision_task_cancel' AND objectId = ?", spare)
		Do $$$AssertTrue(rs.%Next() && (rs.%GetData(1) [ "Contrast: not needed"), "with the note Contrast: not needed")
		Do $$$AssertTrue(..DeliverIssue(spare, 60), "the worker delivers the cancel")
	} Catch ex {
		Do $$$AssertFailure("TestBeginKpi raised " _ ex.DisplayString())
	}
	Do ..Unpark()
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The decision task's id is recorded when the workflow's own item makes the task a moment after the process's call:
/// the callback looks for it for a few seconds before it records the alert awaiting its decision, so the alert never
/// awaits with no task id while its task is on its way.
Method TestTaskCreatedWaitsForTask()
{
	Set held = 0, task = "", request = ""
	Try {
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Quit:'..Raise("api", .row, , 0)
		Quit:'$$$AssertStatusOK(..Force(row.id, "analysing"), "an alert's analysis runs")
		Set subject = row.workspaceId _ "/" _ row.id
		Kill ^IRIS.Temp.ContrastHumidityTest("late", subject)
		Job ##class(Contrast.Test.HumidityLoop).LateTask(subject, 1.5)
		Set t0 = $ZHorolog
		Set answer = ##class(Contrast.Weather.Callbacks).TaskCreated(row.productIssueUid)
		Set took = $ZHorolog - t0, made = $Get(^IRIS.Temp.ContrastHumidityTest("late", subject))
		Set task = $Piece(made, "|", 1), request = $Piece(made, "|", 2)
		Quit:'$$$AssertTrue(task '= "", "the task was made 1.5 seconds after the call")
		Do $$$AssertEquals(answer, "go", "the callback answers go")
		Do $$$AssertEquals(..Field(row.id, "state") _ " " _ ..Field(row.id, "workflowTaskId"), "awaiting_decision " _ task, "the alert awaits its decision with the task that came a moment later")
		Do $$$AssertTrue((took >= 1) && (took < ($Parameter("Contrast.Weather.Callbacks", "TASKWAIT") + 2)), "the callback waited for it, within its limit (" _ $FNumber(took, "", 2) _ " s)")
	} Catch ex {
		Do $$$AssertFailure("TestTaskCreatedWaitsForTask raised " _ ex.DisplayString())
	}
	If $Get(task) '= "" Do ##class(EnsLib.Workflow.TaskResponse).%DeleteId(task)
	If $Get(request) '= "" Do ##class(EnsLib.Workflow.TaskRequest).%DeleteId(request)
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The raise of a damp-spell alert of the issue API's route starts the product's status step itself, as the
/// shortage's raise does, once the alert awaits its decision and the product's analysis still runs: with the stand-in
/// for the step of <class>Contrast.Test.DecisionWait</class> (it moves nothing), the raise's run starts it once, its
/// line naming the issue, and the issue's mark names the raise; a second run starts none. A raise that then ends with
/// its issue not linked (here the alert is made final, so it answers done) removes its mark, so a later raise of the
/// same issue may start the step again; a raise that links the issue once the product's own minute has moved the
/// analysis leaves its mark to the decision's completion.
Method TestRaiseStep()
{
	Set held = 0, ids = "", uid = ""
	Try {
		Quit:'..Needs()
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		// Raised early in a minute, the alert awaits its decision well before the product's next full minute.
		Do ##class(Contrast.Test.DecisionWait).WaitSecond(6, 15)
		Quit:'..Raise("api", .row)
		Quit:'..AwaitDecision(row)
		Set uid = row.productIssueUid
		Quit:'$$$AssertTrue(row.workflowTaskId '= "", "the alert knows its decision task (" _ row.workflowTaskId _ ")")
		Quit:'$$$AssertTrue(##class(Contrast.Test.DecisionWait).At(uid, ##class(Contrast.Test.DecisionWait).After(), 45, .second), "the product's analysis still runs outside the seconds around the full minute (" _ ##class(Contrast.Test.DecisionWait).AnalysisStatus(uid) _ ")")
		Do ##class(Contrast.Test.DecisionWait).StandIn(0)
		Set first = ..OpenRaise(..QueueRaise(row)), ids = ids _ $ListBuild(first.id)
		Set mark = ##class(Contrast.Test.Analysis).LastLogId()
		Do $$$AssertEquals(##class(Contrast.Handoff.HumidityIssueRaise).Run(first, .ref, .message), "not_yet", "the raise reads the running analysis and waits, the stand-in having moved nothing (" _ message _ ")")
		Set lines = ..StepLines(mark, row.correlationId, uid)
		Do $$$AssertEquals(##class(Contrast.Test.DecisionWait).Count(lines, "DecisionWait ok"), 1, "it started the step once, its line naming the issue (" _ $ListToString(lines, "; ") _ ")")
		Do $$$AssertEquals(+$Get(^Contrast.Test.StepRuns), 1, "the stand-in ran once")
		Do $$$AssertEquals($Get(^Contrast.StepStarted(uid)), ##class(Contrast.Handoff.DecisionComplete).Mark(first), "the issue's mark names the raise")
		Do $$$AssertEquals(##class(Contrast.Handoff.HumidityIssueRaise).Run(first, .ref, .message), "not_yet", "a second run of the raise waits too")
		Do $$$AssertEquals(+$Get(^Contrast.Test.StepRuns) _ " " _ $ListLength(..StepLines(mark, row.correlationId, uid)), "1 1", "and starts no second step")

		// A raise that ends with its issue not linked removes its mark.
		Quit:'$$$AssertStatusOK(..Force(row.id, "cancelled"), "the alert is made final")
		Do $$$AssertEquals(##class(Contrast.Handoff.HumidityIssueRaise).Run(first, .ref, .message), "done", "the raise of a final alert is done")
		Do $$$AssertEquals($Data(^Contrast.StepStarted(uid)), 0, "and its mark is gone")

		// A later raise of the same issue may start the step again; once it links the issue its mark stays.
		Quit:'$$$AssertStatusOK(..Force(row.id, "awaiting_decision"), "the alert awaits its decision again")
		Quit:'$$$AssertTrue(##class(Contrast.Test.DecisionWait).OutsideWindow(uid), "the product's analysis still runs, outside the seconds around the full minute")
		Set later = ..OpenRaise(..QueueRaise(row)), ids = ids _ $ListBuild(later.id)
		Do $$$AssertEquals(##class(Contrast.Handoff.HumidityIssueRaise).Run(later, .ref, .message), "not_yet", "a later raise of the issue waits")
		Do $$$AssertEquals(+$Get(^Contrast.Test.StepRuns), 2, "after starting the step again")
		Do $$$AssertEquals($Get(^Contrast.StepStarted(uid)), ##class(Contrast.Handoff.DecisionComplete).Mark(later), "the issue's mark names the later raise")
		Do ##class(Contrast.Test.DecisionWait).StandIn("")
		Set deadline = $ZHorolog + 75
		While ($ZHorolog < deadline) && (##class(Contrast.Test.DecisionWait).AnalysisStatus(uid) = $Parameter("Contrast.Test.DecisionWait", "RUNNING")) { Hang 0.5 }
		Do $$$AssertEquals(##class(Contrast.Handoff.HumidityIssueRaise).Run(later, .ref, .message), "raised", "once the product's minute has moved the analysis, the raise links the issue (" _ message _ ")")
		Do $$$AssertEquals($Get(^Contrast.StepStarted(uid)), ##class(Contrast.Handoff.DecisionComplete).Mark(later), "and leaves its mark to the decision's completion")
	} Catch ex {
		Do $$$AssertFailure("TestRaiseStep raised " _ ex.DisplayString())
	}
	Do ##class(Contrast.Test.DecisionWait).StandIn("")
	// The test's raises are never run by the worker, and the alert is left final.
	For i = 1:1:$ListLength(ids) {
		Set id = $List(ids, i)
		&sql(UPDATE Contrast_Data.Handoff SET state = 'cancelled' WHERE workspaceId = 'base' AND id = :id AND state IN ('queued', 'running'))
	}
	If $IsObject($Get(row)) Do ..Force(row.id, "cancelled")
	Kill:uid'="" ^Contrast.StepStarted(uid)
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// A raise of a damp-spell alert links only the issue the alert still names: with another uid, as a raise of the
/// issue a retry replaced since would give it, the record answers final, audits the late work once and leaves the
/// alert raising; with the alert's own uid it is recorded analysing.
Method TestRaiseRecordsOwnIssue()
{
	Try {
		Quit:'..Raise("api", .row, , 0)
		Set uid = row.productIssueUid
		Quit:'$$$AssertStatusOK(##class(Contrast.Weather.Callbacks).RecordAnalysing("base", row.id, "workflow", row.correlationId, .outcome, uid _ "-OLD"), "the record of an issue the alert no longer names runs")
		Do $$$AssertEquals(outcome, "final", "it answers final")
		Do $$$AssertEquals(..Field(row.id, "state"), "raising", "and the alert is still raising")
		Set late = ..LateDetail(row.id)
		Do $$$AssertTrue($IsObject(late) && (late.kind = "analysing"), "the late work is audited (" _ $Select($IsObject(late): late.%ToJSON(), 1: "none") _ ")")
		Quit:'$$$AssertStatusOK(##class(Contrast.Weather.Callbacks).RecordAnalysing("base", row.id, "workflow", row.correlationId, .outcome, uid), "the record of the alert's own issue runs")
		Do $$$AssertEquals(outcome _ " " _ ..Field(row.id, "state"), "recorded analysing", "and records the alert analysing")
	} Catch ex {
		Do $$$AssertFailure("TestRaiseRecordsOwnIssue raised " _ ex.DisplayString())
	}
}

/// The base workspace's hand-off <var>id</var>, opened.
ClassMethod OpenRaise(id As %String) As Contrast.Data.Handoff
{
	Quit ##class(Contrast.Data.Handoff).KeyIdxOpen("base", id, 0)
}

/// The details of the product step's log lines after <var>mark</var> with correlation id <var>cid</var> that name
/// issue <var>uid</var>.
ClassMethod StepLines(mark As %Integer, cid As %String, uid As %String) As %List
{
	Quit ##class(Contrast.Test.DecisionWait).Naming(##class(Contrast.Test.DecisionHandoffs).Lines(mark, cid, "product_step"), uid)
}

/// Run in a job: after <var>wait</var> seconds, an open decision task with subject <var>subject</var> appears in the
/// worklist, as the workflow's own item makes one; its id is kept for the test.
ClassMethod LateTask(subject As %String, wait As %Numeric)
{
	Hang wait
	Set request = ##class(EnsLib.Workflow.TaskRequest).%New()
	Set request.%Subject = subject, request.%Actions = "", request.%Message = "a test task"
	Set task = ##class(EnsLib.Workflow.TaskResponse).%New()
	Set task.%Subject = subject, task.%RoleName = "ContrastInspection", task.%Actions = "", task.%Message = "a test task"
	Set task.%TaskStatus.Request = request, task.%TaskStatus.Role = ##class(EnsLib.Workflow.RoleDefinition).%OpenId("ContrastInspection")
	Set sc = task.%Save()
	Set ^IRIS.Temp.ContrastHumidityTest("late", subject) = $Select($$$ISOK(sc): task.%Id()_"|"_request.%Id(), 1: "|")
}

/// The detail of the one late-work audit of alert <var>id</var>, or "".
ClassMethod LateDetail(id As %String) As %DynamicObject
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 detail FROM Contrast_Data.AuditEvent WHERE objectId = ? AND type = 'late_work_refused' ORDER BY ID DESC", id)
	Quit $Select(rs.%Next(): {}.%FromJSON(rs.%GetData(1)), 1: "")
}

/// A callback delivered twice writes one late-work audit: for an alert of an earlier generation, and for an alert of the
/// current one that is not awaiting a choice. A callback that meets the lock held by another process answers
/// <code>retry</code> and writes nothing. The inspection callback answers <code>stop</code> for an alert decided
/// <code>dismiss</code>, so no inspection task is sent.
Method TestLateCallbackOnce()
{
	Set held = 0
	Try {
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Set generation = ..Generation()
		Quit:'..Raise("api", .old, generation - 1, 0)
		Quit:'..Raise("api", .now, , 0)
		Set late = "SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE objectId = ? AND type = 'late_work_refused'"
		For call = 1, 2 {
			Set answer(call) = ##class(Contrast.Weather.Callbacks).DecisionCompleted(old.productIssueUid, "A")
		}
		Do $$$AssertEquals(answer(1) _ " " _ answer(2), "stop stop", "the choice of an alert of an earlier generation is refused both times")
		Do $$$AssertEquals(..Count(late, old.id), 1, "one late-work audit for the two deliveries")
		Set detail = ..LateDetail(old.id)
		Do $$$AssertTrue($IsObject(detail) && (detail.%GetTypeOf("workflowTaskId") = "null"), "its detail names the alert's decision task, null when it is not known ("_$Select($IsObject(detail): detail.%ToJSON(), 1: "none")_")")
		For call = 1, 2 {
			Set answer(call) = ##class(Contrast.Weather.Callbacks).DecisionCompleted(now.productIssueUid, "B")
		}
		Do $$$AssertEquals(answer(1) _ " " _ answer(2), "stop stop", "a choice for an alert still raising is refused both times")
		Do $$$AssertEquals(..Count(late, now.id), 1, "one late-work audit for the two deliveries")
		Do $$$AssertEquals(..Field(now.id, "state") _ "|" _ ..Field(now.id, "selectedOption"), "raising|", "and nothing is recorded")
		Set detail = ..LateDetail(now.id)
		Do $$$AssertTrue($IsObject(detail) && (detail.%GetTypeOf("workflowTaskId") = "null"), "that detail names the decision task too ("_$Select($IsObject(detail): detail.%ToJSON(), 1: "none")_")")
		// An alert of an earlier generation whose task is known names it in the refusal.
		Quit:'..Raise("api", .known, generation - 1, 0)
		Set knownId = known.id
		&sql(UPDATE Contrast_Data.DecisionIssue SET workflowTaskId = '424242' WHERE workspaceId = 'base' AND id = :knownId)
		Do $$$AssertEquals(##class(Contrast.Weather.Callbacks).DecisionCompleted(known.productIssueUid, "A"), "stop", "the choice of another alert of an earlier generation is refused")
		Set detail = ..LateDetail(known.id)
		Do $$$AssertEquals($Select($IsObject(detail): detail.%Get("workflowTaskId"), 1: ""), "424242", "and its late-work audit names the alert's decision task")

		Set ^IRIS.Temp.ContrastHumidityTest("hold") = 1
		Job ##class(Contrast.Test.HumidityLoop).HoldLock("base")
		Set deadline = $ZHorolog + 10
		While ($ZHorolog < deadline) && '$Data(^IRIS.Temp.ContrastHumidityTest("holding")) { Hang 0.2 }
		Do $$$AssertTrue($Data(^IRIS.Temp.ContrastHumidityTest("holding")), "another process holds the base workspace's lock")
		Set answer = ##class(Contrast.Weather.Callbacks).TaskCreated(now.productIssueUid)
		Set ^IRIS.Temp.ContrastHumidityTest("hold") = 0
		Do $$$AssertEquals(answer, "retry", "a callback that meets the lock held answers retry")
		Do $$$AssertEquals(..Count(late, now.id) _ " " _ ..Field(now.id, "state"), "1 raising", "and writes nothing")
		Set deadline = $ZHorolog + 10
		While ($ZHorolog < deadline) && $Data(^IRIS.Temp.ContrastHumidityTest("holding")) { Hang 0.2 }

		Quit:'..Raise("api", .dismissed, , 0)
		Quit:'$$$AssertStatusOK(..Force(dismissed.id, "awaiting_decision"), "an alert awaits its decision")
		Quit:'$$$AssertStatusOK(..Choose(dismissed, "dismiss", "panel"), "the choice dismiss is recorded")
		Set answer = ##class(Contrast.Weather.Callbacks).InspectionTask(dismissed.productIssueUid, .subject, .actions, .message)
		Do $$$AssertEquals(answer _ "|" _ subject _ "|" _ actions, "stop||", "no inspection task for an alert decided dismiss")
		Set answer = ##class(Contrast.Weather.Callbacks).InspectionTask(now.productIssueUid, .subject, .actions, .message)
		Do $$$AssertEquals(answer, "stop", "nor for an alert still raising")
	} Catch ex {
		Do $$$AssertFailure("TestLateCallbackOnce raised " _ ex.DisplayString())
	}
	Set ^IRIS.Temp.ContrastHumidityTest("hold") = 0
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The choice is refused, with the API's code and nothing written, for an id that is not a humidity alert's id
/// (<code>bad_request</code>), one that is no humidity alert of the base workspace (<code>not_found</code>), an option that is neither <code>inspect</code> nor <code>dismiss</code>, an alert already deciding, one
/// that is not awaiting a decision, and a generation that is not the current one. Outside the lock it is refused too.
Method TestChoiceRefused()
{
	Set held = 0
	Try {
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Quit:'..Raise("api", .row, , 0)
		Set generation = ..Generation()
		Do $$$AssertEquals(..RefusedCode(row, "dismiss", generation), "invalid_state", "an alert still raising is invalid_state")
		Quit:'$$$AssertStatusOK(..Force(row.id, "awaiting_decision"), "the alert awaits its decision")
		Set probe = ##class(Contrast.Data.DecisionIssue).%New()
		Set probe.workspaceId = "base", probe.id = "dh-" _ generation _ "-ex-none"
		Do $$$AssertEquals(..RefusedCode(probe, "inspect", generation), "not_found", "an unknown dh- id is not_found")
		Set probe.id = "di-" _ generation _ "-PART001-1-r1"
		Do $$$AssertEquals(..RefusedCode(probe, "inspect", generation), "bad_request", "a shortage's id is bad_request")
		Do $$$AssertEquals(..RefusedCode(row, "ask_dock", generation), "option_not_legal", "a shortage's option is not legal")
		Do $$$AssertEquals(..RefusedCode(row, "inspect", generation + 1), "generation_ended", "another generation is generation_ended")
		Do $$$AssertEquals(..Field(row.id, "state") _ "|" _ ..Field(row.id, "selectedOption"), "awaiting_decision|", "nothing was written")
		Set sc = ##class(Contrast.Weather.Callbacks).RecordChoice("base", generation, row.id, "inspect", "", "local", "panel", ..#CID, .operation)
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "server_error", "outside the lock and transaction the choice is refused")
		Quit:'$$$AssertStatusOK(..Choose(row, "inspect", "panel", .operation), "the choice inspect is recorded")
		Do $$$AssertEquals(operation.kind _ " " _ operation.state _ " " _ operation.subject.id, "decision pending " _ row.id, "the answer is the decision's operation, pending")
		Do $$$AssertEquals(..Field(row.id, "state") _ " " _ ..Field(row.id, "decidedBy") _ " " _ ..Field(row.id, "choiceSource"), "deciding local panel", "the alert is deciding, decided locally from the panel")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE objectId = ? AND kind = 'decision_complete' AND state = 'queued'", row.id), 1, "one hand-off completes the decision")
		Do $$$AssertEquals(..RefusedCode(row, "dismiss", generation), "already_decided", "a second choice is already_decided")
	} Catch ex {
		Do $$$AssertFailure("TestChoiceRefused raised " _ ex.DisplayString())
	}
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The worker's two failure points for humidity alerts. A failed hand-off of a humidity alert fails the alert with its
/// operation; a hand-off of anything else is left alone; a failed flag sync fails the alert of the KPI route it was
/// written for. An alert of the KPI route fails by the deadline 120 seconds after its own flag sync was delivered, and
/// at once when that sync was cancelled with nothing to replace it; a sync that replaced it counts from its own
/// delivery. An alert of the issue API's route fails by the deadline 120 seconds after its raise hand-off was first
/// tried, and is not late while it has not been. A late row of a generation that ended is not scanned: a pass run while
/// another process holds the base workspace's lock does not wait for that lock on its account.
Method TestFailurePoints()
{
	Set held = 0
	Try {
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Quit:'..Raise("api", .row, , 0)
		Set handoff = ##class(Contrast.Data.Handoff).%New()
		Set handoff.workspaceId = "base", handoff.objectType = "decision_issue", handoff.objectId = row.id
		Set handoff.lastError = "500 the product did not answer", handoff.correlationId = ..#CID
		Do $$$AssertStatusOK(##class(Contrast.Weather.Callbacks).HandoffFailed(handoff), "the failure point answers OK")
		Do $$$AssertEquals(..Field(row.id, "state"), "failed", "the alert of the failed hand-off is failed")
		Do $$$AssertEquals(..OperationState(row.id, "analysis"), "failed", "with its analysis operation")
		Set other = ##class(Contrast.Data.Handoff).%New()
		Set other.workspaceId = "base", other.objectType = "decision_issue", other.objectId = "di-1-PART001-1-r1", other.correlationId = ..#CID
		Do $$$AssertStatusOK(##class(Contrast.Weather.Callbacks).HandoffFailed(other), "a shortage's hand-off is left alone")

		Quit:'..Raise("kpi", .failedSync, , 0)
		Set id = ..Sync(failedSync, "failed")
		Quit:'$$$AssertTrue(id '= "", "the KPI route's alert has its own flag sync, failed")
		Set sync = ##class(Contrast.Data.Handoff).KeyIdxOpen("base", id)
		Do $$$AssertStatusOK(##class(Contrast.Weather.Callbacks).HandoffFailed(sync), "the failure point answers OK for the failed flag sync")
		Do $$$AssertEquals(..Field(failedSync.id, "state") _ " " _ ..OperationState(failedSync.id, "analysis"), "failed failed", "the alert whose flag sync failed is failed, with its analysis operation")

		Quit:'..Raise("kpi", .late, , 0)
		Quit:'..Raise("kpi", .replaced, , 0)
		Quit:'..Raise("kpi", .cancelled, , 0)
		Quit:'..Raise("api", .tried, , 0)
		Quit:'..Raise("api", .untried, , 0)
		Do $$$AssertTrue(..Sync(late, "delivered", 200) '= "", "one alert's flag sync was delivered 200 seconds ago")
		Do $$$AssertTrue(..Sync(replaced, "delivered", 0, 1) '= "", "another's was replaced while queued, and the later sync delivered just now")
		Do $$$AssertTrue(..Sync(cancelled, "cancelled") '= "", "another's was cancelled, with nothing to replace it")
		Do $$$AssertTrue(..Raised(tried, 200) '= "", "an alert of the issue API's route was first tried 200 seconds ago")
		Quit:'$$$AssertStatusOK(..Force(tried.id, "analysing"), "and its analysis has started")
		For one = late, replaced, cancelled, tried, untried {
			Do $$$AssertStatusOK(..Older(one.id, 200), "the alert " _ one.id _ " and its analysis operation date from 200 seconds ago")
		}
		Do $$$AssertStatusOK(##class(Contrast.Weather.Callbacks).FailLateAnalyses(), "the late analyses are failed")
		Set states = ..Field(late.id, "state") _ " " _ ..Field(replaced.id, "state") _ " " _ ..Field(cancelled.id, "state") _ " " _ ..Field(tried.id, "state") _ " " _ ..Field(untried.id, "state")
		Do $$$AssertEquals(states, "failed raising failed failed raising", "late: the delivered sync's alert, the cancelled sync's and the tried raise's; not late: the replaced sync's and the untried raise's")
		Do $$$AssertTrue(..Cause(late.id) [ """cause"":""deadline""", "the KPI route's late alert names the deadline")
		Do $$$AssertTrue(..Cause(tried.id) [ """cause"":""deadline""", "so does the issue API route's")
		Do $$$AssertTrue(..Cause(cancelled.id) [ """cause"":""raise""", "the alert whose flag sync was cancelled failed because its issue could not be raised, no deadline named")
		Do $$$AssertEquals(..Field(failedSync.id, "state"), "failed", "and the failed flag sync's alert stays failed")
		// Only the row of the ended generation is late from here: the test's other alerts are closed, and the pass
		// fails whatever else of the current generation is late before the base lock is held.
		Do ..Settle()
		Quit:'..Raise("api", .ended, ..Generation() - 1, 0)
		Do $$$AssertTrue(..Raised(ended, 200) '= "", "an alert of an ended generation was first tried 200 seconds ago")
		Do $$$AssertStatusOK(..Older(ended.id, 200), "and dates from then")
		Set late = "SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE objectId = ? AND type = 'late_work_refused'"
		Do $$$AssertStatusOK(##class(Contrast.Weather.Callbacks).FailLateAnalyses(), "the late analyses are failed")
		Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
		Quit:'$$$AssertTrue(wait > 0, "a pass that asks for a lock held elsewhere waits " _ wait _ " seconds for it")
		Quit:'..HoldBase(wait + 20)
		Set started = $ZHorolog
		Do $$$AssertStatusOK(##class(Contrast.Weather.Callbacks).FailLateAnalyses(), "a pass runs while another process holds the base workspace's lock")
		Set took = $ZHorolog - started
		Do ..FreeBase()
		Do $$$AssertTrue(took < wait, "a row of an ended generation is not scanned: the pass asks for no lock for it, so it does not wait for the lock held elsewhere (" _ $FNumber(took, "", 1) _ " s; the wait is " _ wait _ " s)")
		Do $$$AssertEquals(..Field(ended.id, "state") _ " " _ ..Count(late, ended.id), "raising 0", "and the row is left as the reset left it, with nothing audited")
	} Catch ex {
		Do $$$AssertFailure("TestFailurePoints raised " _ ex.DisplayString())
	}
	Do ..FreeBase()
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The begin callback for a damp-spell KPI issue whose analysis starts just after the alert waiting for it failed by
/// the 120 seconds, as it can on a slow machine: the issue is linked to that alert, which is analysing again with an
/// analysis operation of its own, and the issue is not closed. An alert that failed for another reason, its flag sync
/// lost, is not linked: the issue is stopped and closed as not needed. The start's own alerts that wait for a KPI
/// issue are set aside while the test runs, so only the test's alerts wait.
Method TestLateKpiLink()
{
	Set held = 0, location = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
	Try {
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		// Only this test's alerts wait for a KPI issue.
		Do ..Settle()
		Quit:'..Park()
		Set cancels = "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE kind = 'decision_task_cancel' AND objectType = 'product_issue' AND objectId = ?"
		Quit:'..Raise("kpi", .late, , 0)
		Quit:'$$$AssertStatusOK(..Older(late.id, 130), "the alert waiting for its KPI issue was raised 130 seconds ago")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Callbacks).FailLateAnalyses(), "the late analyses are failed")
		Do $$$AssertEquals(..Field(late.id, "state"), "failed", "the alert failed by the deadline")
		Do $$$AssertTrue(..Cause(late.id) [ """cause"":""deadline""", "its failure names the deadline")
		Set uid = ..NewUid("late")
		Set answer = ##class(Contrast.Weather.Callbacks).BeginAnalysis(uid, "Location", location, "KPI", "ContrastDampSpell", "open", .ws, .generation, .id, .episode, .revision)
		Do $$$AssertEquals(answer _ " " _ ws _ " " _ id, "go base " _ late.id, "the KPI issue arriving after the deadline is linked to that alert, and the analysis goes on")
		Do $$$AssertEquals(..Field(late.id, "state") _ " " _ ..Field(late.id, "productIssueUid"), "analysing " _ uid, "the alert takes the issue's uid and is analysing again")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND kind = 'analysis' AND objectId = ?", late.id) _ " " _ ..OperationState(late.id, "analysis"), "2 running", "with an analysis operation of its own, running")
		Do $$$AssertEquals($Get(^Contrast.KpiIssued("Location", location)), uid, "the warehouse is recorded as having had the KPI issue")
		Do $$$AssertEquals(..Count(cancels, uid), 0, "and the issue is not closed as not needed")

		Quit:'..Raise("kpi", .lost, , 0)
		Quit:'$$$AssertTrue(..Sync(lost, "cancelled") '= "", "another alert's flag sync was cancelled, with nothing to replace it")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Callbacks).FailLateAnalyses(), "the late analyses are failed")
		Do $$$AssertEquals(..Field(lost.id, "state") _ " " _ ..Field(late.id, "state"), "failed analysing", "that alert failed, and the linked one is not late")
		Set spare = ..NewUid("lost")
		Set answer = ##class(Contrast.Weather.Callbacks).BeginAnalysis(spare, "Location", location, "KPI", "ContrastDampSpell", "open", .ws, .generation, .id, .episode, .revision)
		Do $$$AssertEquals(answer _ "|" _ id, "stop|", "a KPI issue is not linked to an alert that failed for another reason")
		Do $$$AssertEquals(..Field(lost.id, "state") _ "|" _ ..Field(lost.id, "productIssueUid"), "failed|", "that alert stays failed, with no issue")
		Do $$$AssertEquals(..Count(cancels, spare), 1, "the issue is closed as not needed, once")
		Do $$$AssertTrue(..DeliverIssue(spare, 60), "the worker delivers the cancel")
	} Catch ex {
		Do $$$AssertFailure("TestLateKpiLink raised " _ ex.DisplayString())
	}
	Do ..Unpark()
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The retry's reopening of a failed alert (<method>Contrast.Weather.Callbacks:Reopen</method>), under the base
/// workspace's lock and in a transaction as the retry route calls it, on alerts failed by hand through the worker's
/// failure point, one per step: an alert of the KPI route that never had its issue is raised again through the issue
/// API with the stable uid; one of the issue API's route keeps its uid, and the raise its earlier attempt left queued is
/// cancelled; a replacement gets a uid of its own and the old issue a cancel, also for an alert of the KPI route that
/// had its issue; a new analysis keeps the issue and its deadline runs from the new operation; a reconnection to an
/// open task awaits the decision at once; a choice is sent again. Each step has a fresh operation, and each but the last
/// two is audited as raised, naming the step. A row that is not failed, an unknown step, a choice to send again that the
/// row does not hold, a shortage's id and a call outside the lock are refused, with nothing written.
Method TestReopen()
{
	Set held = 0
	Try {
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Set callbacks = "Contrast.Weather.Callbacks"

		Quit:'..Raise("kpi", .kpi, , 0)
		Quit:'..FailedBy(kpi, "humidity_issue_raise")
		Set failedOp = ..Field(kpi.id, "analysisOperationId")
		Do $$$AssertTrue((..Cause(kpi.id) [ """cause"":""raise""") && (..Cause(kpi.id) [ ("""operationId"":""" _ failedOp _ """")), "its failure names the raise and the operation it ended (" _ ..Cause(kpi.id) _ ")")
		Quit:'$$$AssertStatusOK(..Reopen(kpi, "raise", "", 0, .op), "a failed alert of the KPI route with no issue is raised again")
		Do $$$AssertEquals(..Field(kpi.id, "state") _ " " _ ..Field(kpi.id, "route") _ " " _ ..Field(kpi.id, "productIssueUid"), "raising api " _ ##class(Contrast.Weather.Alert).IssueUid(kpi.generation, kpi.episodeId), "raising through the issue API, with the stable uid")
		Do $$$AssertTrue((op '= "") && (op '= failedOp), "with a fresh operation (" _ op _ ")")
		Do $$$AssertEquals(..Field(kpi.id, "analysisOperationId") _ " " _ ..OperationState(kpi.id, "analysis"), op _ " pending", "which is the alert's analysis operation, pending")
		Do $$$AssertEquals(..Queued("humidity_issue_raise", kpi.id), 1, "one raise is queued")
		Do $$$AssertTrue(..Retried(kpi.id) [ """retry"":""raise""", "and the raise is audited, naming the retry (" _ ..Retried(kpi.id) _ ")")

		Quit:'..Raise("api", .api, , 0)
		Set uid = api.productIssueUid
		Quit:'$$$AssertTrue(..QueueRaise(api) '= "", "an earlier attempt's raise still waits")
		Quit:'..FailedBy(api, "humidity_issue_raise")
		Quit:'$$$AssertTrue(..QueueRaise(api) '= "", "and waits again after the failure")
		Quit:'$$$AssertStatusOK(..Reopen(api, "raise", "", 0, .op), "a failed alert of the issue API's route is raised again")
		Do $$$AssertEquals(..Field(api.id, "state") _ " " _ ..Field(api.id, "productIssueUid"), "raising " _ uid, "on the uid it has")
		Do $$$AssertEquals(..Queued("humidity_issue_raise", api.id) _ " " _ ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE objectId = ? AND kind = 'humidity_issue_raise' AND state = 'cancelled'", api.id), "1 1", "the raise left behind is cancelled, and one new raise is queued")

		Quit:'..Raise("api", .replaced, , 0)
		Set old = replaced.productIssueUid
		Quit:'..FailedBy(replaced, "humidity_issue_raise")
		Quit:'$$$AssertStatusOK(..Reopen(replaced, "replace", "", 1, .op), "a failed alert is replaced by a new attempt")
		Set own = ##class(Contrast.Weather.Callbacks).AttemptUid(replaced, op)
		Do $$$AssertEquals(..Field(replaced.id, "state") _ " " _ ..Field(replaced.id, "productIssueUid"), "raising " _ own, "with a uid of its own for the attempt")
		Do $$$AssertTrue((own '= old) && ($Length(own) <= 64) && ($Extract(own, 1, 11) = "CONTRAST-H-"), "which is not the old uid and fits the uid column (" _ own _ ")")
		Do $$$AssertEquals(..Cancels(old), 1, "the old issue gets one cancel")
		Do $$$AssertTrue(..Retried(replaced.id) [ ("""oldIssueUid"":""" _ old _ """"), "and the audit names the old issue")

		Quit:'..Raise("kpi", .linked, , 0)
		Set kpiUid = ..NewUid("linked"), linkedId = linked.id
		&sql(UPDATE Contrast_Data.DecisionIssue SET productIssueUid = :kpiUid WHERE workspaceId = 'base' AND id = :linkedId)
		Quit:'..FailedBy(linked, "")
		Quit:'$$$AssertStatusOK(..Reopen(linked, "replace", "", 1, .op), "a failed alert of the KPI route that had its issue is replaced")
		Do $$$AssertEquals(..Field(linked.id, "route") _ " " _ ..Field(linked.id, "productIssueUid"), "api " _ ##class(Contrast.Weather.Alert).IssueUid(linked.generation, linked.episodeId), "through the issue API, with the stable uid")
		Do $$$AssertEquals(..Cancels(kpiUid), 1, "and its KPI issue gets one cancel")

		Quit:'..Raise("api", .again, , 0)
		Quit:'$$$AssertTrue(..Raised(again, 200) '= "", "an alert's raise was first tried 200 seconds ago")
		Quit:'$$$AssertStatusOK(..Older(again.id, 200), "and the alert dates from then")
		Quit:'..FailedBy(again, "")
		Set raises = ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE objectId = ? AND kind = 'humidity_issue_raise'", again.id)
		Quit:'$$$AssertStatusOK(..Reopen(again, "analyse", "", 0, .op), "a failed alert is analysed again")
		Do $$$AssertEquals(..Field(again.id, "state") _ " " _ ..Field(again.id, "productIssueUid") _ " " _ ..Field(again.id, "route"), "raising " _ again.productIssueUid _ " api", "with the same issue and route")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE objectId = ? AND kind = 'humidity_issue_raise'", again.id), raises, "and no new raise")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Callbacks).FailLateAnalyses(), "the late analyses are failed")
		Do $$$AssertEquals(..Field(again.id, "state"), "raising", "its deadline runs from the new operation, so it is not late")

		Quit:'..Raise("api", .task, , 0)
		Quit:'..FailedBy(task, "")
		Quit:'$$$AssertStatusOK(..Reopen(task, "task", "991", 0, .op), "a failed alert whose decision task is open is reconnected")
		Do $$$AssertEquals(..Field(task.id, "state") _ " " _ ..Field(task.id, "workflowTaskId") _ " " _ ..OperationState(task.id, "analysis"), "awaiting_decision 991 succeeded", "it awaits the decision on that task, its operation succeeded")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 detail FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND objectId = ? AND type = 'analysis_completed' ORDER BY seq DESC", task.id)
		Do $$$AssertTrue(rs.%Next() && (rs.%GetData(1) [ """retry"":""task""") && (rs.%GetData(1) [ """workflowTaskId"":""991"""), "analysis_completed is audited, naming the retry and the task")

		Quit:'..Raise("api", .chosen, , 0)
		Quit:'$$$AssertStatusOK(..Force(chosen.id, "awaiting_decision"), "an alert awaits its decision")
		Quit:'$$$AssertStatusOK(..Choose(chosen, "dismiss", "panel"), "the choice dismiss is recorded")
		Quit:'..FailedBy(chosen, "decision_complete")
		Do $$$AssertEquals(..OperationState(chosen.id, "decision"), "failed", "the choice's hand-off failed, with its decision operation")
		Do $$$AssertTrue(..Cause(chosen.id) [ """cause"":""decision""", "and its failure names the decision")
		Quit:'$$$AssertStatusOK(..Reopen(chosen, "deciding", "992", 0, .op), "the choice is sent again")
		Do $$$AssertEquals(..Field(chosen.id, "state") _ " " _ ..Field(chosen.id, "selectedOption") _ " " _ ..Field(chosen.id, "workflowTaskId"), "deciding dismiss 992", "deciding, with its choice, to the open task")
		Do $$$AssertEquals(..OperationState(chosen.id, "decision") _ " " _ ..Queued("decision_complete", chosen.id), "pending 1", "with a new decision operation and one hand-off")

		Quit:'..Raise("api", .open, , 0)
		Set before = ..Writes(open.id)
		For how = "raise", "again" {
			Set sc = ..Reopen(open, how, "", 0, .op)
			Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "server_error", "an alert that has not failed is not reopened by " _ how)
		}
		Quit:'..FailedBy(open, "")
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(..Reopen(open, "again", "", 0, .op)), "server_error", "an unknown step is refused")
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(..Reopen(open, "deciding", "993", 0, .op)), "server_error", "a choice the alert does not hold is not sent")
		Set sc = $ClassMethod(callbacks, "Reopen", "base", open.id, "raise", "", 0, ..#CID, .op)
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "server_error", "outside the lock and transaction nothing is reopened")
		Set shortage = ##class(Contrast.Data.DecisionIssue).%New(), shortage.id = "di-" _ open.generation _ "-PART001-1-r1"
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(..Reopen(shortage, "raise", "", 0, .op)), "server_error", "a shortage's decision issue is not reopened here")
		Do $$$AssertEquals(..Field(open.id, "state") _ " " _ ..Field(open.id, "productIssueUid"), "failed " _ open.productIssueUid, "and the failed alert is as it was")
		Do $$$AssertEquals(..Writes(open.id), before + 1, "with only its failure written")
	} Catch ex {
		Do $$$AssertFailure("TestReopen raised " _ ex.DisplayString())
	}
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// A failed alert of the KPI route that holds its KPI issue, and whose own flag sync failed, is analysed again: it goes
/// back to <code>raising</code> with that issue, and the worker's pass does not fail it for the old flag sync, since an
/// alert that has its issue waits on no KPI. Nothing is audited as failed for it after the reopening.
Method TestAnalyseAgainKpi()
{
	Set held = 0
	Try {
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Quit:'..Raise("kpi", .row, , 0)
		Set uid = ..NewUid("held"), id = row.id
		&sql(UPDATE Contrast_Data.DecisionIssue SET productIssueUid = :uid WHERE workspaceId = 'base' AND id = :id)
		Quit:'$$$AssertEquals(SQLCODE, 0, "the alert holds its KPI issue " _ uid)
		Quit:'$$$AssertTrue(..Sync(row, "failed") '= "", "and its own flag sync failed")
		Quit:'..FailedBy(row, "")
		Quit:'$$$AssertStatusOK(..Reopen(row, "analyse", "", 0, .op), "the failed alert is analysed again")
		Do $$$AssertEquals(..Field(id, "state") _ " " _ ..Field(id, "route") _ " " _ ..Field(id, "productIssueUid"), "raising kpi " _ uid, "raising on the KPI route, with the issue it holds")
		Set failures = ..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND objectId = ? AND type = 'handoff_failed'", id)
		Do $$$AssertStatusOK(##class(Contrast.Weather.Callbacks).FailLateAnalyses(), "the late analyses are failed")
		Do $$$AssertEquals(..Field(id, "state"), "raising", "the alert is not failed for its old flag sync")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND objectId = ? AND type = 'handoff_failed'", id), failures, "and no failure is audited for it")
	} Catch ex {
		Do $$$AssertFailure("TestAnalyseAgainKpi raised " _ ex.DisplayString())
	}
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// Two starts of the same damp-spell KPI issue that both find no alert holding it and then wait for the base
/// workspace's lock, as two deliveries of the product's analysis can: the first links the alert waiting for the issue;
/// the second, granted the lock after it, finds the alert linked and answers as a delivery of a linked issue does, so
/// it goes on while the alert is analysing. Neither stops, so no action is saved on the product's analysis; nothing
/// closes the issue as not needed, and the link is audited once. The start's own alerts that wait for a KPI issue are
/// set aside while the test runs, so only the test's alert waits.
Method TestSecondStart()
{
	Set held = 0
	Try {
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Do ..Settle()
		Quit:'..Park()
		Quit:'..Raise("kpi", .row, , 0)
		Set uid = ..NewUid("twice")
		Kill @..#TEMP@("start")
		Quit:'..HoldBase(30)
		For n = 1, 2 { Job ##class(Contrast.Test.HumidityLoop).Start(uid, n) }
		// Both starts look for the issue's alert before they ask for the lock, and then wait for it.
		Hang 1.5
		Do ..FreeBase()
		Set deadline = $ZHorolog + 30
		While ($ZHorolog < deadline) && (($Get(@..#TEMP@("start", 1)) = "") || ($Get(@..#TEMP@("start", 2)) = "")) { Hang 0.2 }
		Set one = $Get(@..#TEMP@("start", 1)), two = $Get(@..#TEMP@("start", 2))
		Do $$$AssertEquals(one _ " | " _ two, "go " _ row.id _ " | go " _ row.id, "both starts go on with the alert's analysis")
		Do $$$AssertEquals(..Field(row.id, "state") _ " " _ ..Field(row.id, "productIssueUid"), "analysing " _ uid, "the alert holds the issue and is analysing")
		Do $$$AssertEquals(..Cancels(uid), 0, "nothing closes the issue as not needed")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE objectId = ? AND type = 'decision_issue_raised' AND detail [ ?", row.id, """issueUid"":""" _ uid _ """"), 1, "and the link is audited once")
	} Catch ex {
		Do $$$AssertFailure("TestSecondStart raised " _ ex.DisplayString())
	}
	Do ..FreeBase()
	Do ..Unpark()
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// A start of a damp-spell KPI issue that found no alert holding it and then waits for the base workspace's lock, while
/// another start links the alert and that alert's analysis makes its decision task: granted the lock once the alert
/// awaits its decision, the start answers done with nothing written, so the analysis is not built again over the open
/// decision task and nothing closes the issue. The other start's work is written here while the lock is held elsewhere.
Method TestSecondStartPast()
{
	Set held = 0
	Try {
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Do ..Settle()
		Quit:'..Park()
		Quit:'..Raise("kpi", .row, , 0)
		Set uid = ..NewUid("past"), id = row.id
		Kill @..#TEMP@("start")
		Quit:'..HoldBase(30)
		Job ##class(Contrast.Test.HumidityLoop).Start(uid, 2)
		// The start looks for the issue's alert before it asks for the lock, and then waits for it.
		Hang 1.5
		Set linked = ..Now()
		&sql(UPDATE Contrast_Data.DecisionIssue SET productIssueUid = :uid, state = 'awaiting_decision', workflowTaskId = '994', linkedAt = :linked WHERE workspaceId = 'base' AND id = :id)
		Quit:'$$$AssertEquals(SQLCODE, 0, "meanwhile the alert was linked to the issue and awaits its decision on task 994")
		Set before = ..Writes(id)
		Do ..FreeBase()
		Set deadline = $ZHorolog + 30
		While ($ZHorolog < deadline) && ($Get(@..#TEMP@("start", 2)) = "") { Hang 0.2 }
		Do $$$AssertEquals($Get(@..#TEMP@("start", 2)), "done ", "the start granted the lock afterwards answers done")
		Do $$$AssertEquals(..Field(id, "state") _ " " _ ..Field(id, "workflowTaskId") _ " " _ ..Field(id, "productIssueUid"), "awaiting_decision 994 " _ uid, "the alert still awaits its decision on its task, with its issue")
		Do $$$AssertEquals(..Writes(id), before, "nothing is written about the alert")
		Do $$$AssertEquals(..Cancels(uid), 0, "and nothing closes the issue as not needed")
	} Catch ex {
		Do $$$AssertFailure("TestSecondStartPast raised " _ ex.DisplayString())
	}
	Do ..FreeBase()
	Do ..Unpark()
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// One start of damp-spell KPI issue <var>uid</var> for the warehouse, in a job of its own: its answer and the alert it
/// names are kept for the test as start <var>n</var>.
ClassMethod Start(uid As %String, n As %Integer)
{
	Set location = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
	Set answer = ##class(Contrast.Weather.Callbacks).BeginAnalysis(uid, "Location", location, "KPI", "ContrastDampSpell", "open", .ws, .generation, .id, .episode, .revision)
	Set ^IRIS.Temp.ContrastHumidityTest("start", n) = answer _ " " _ id
}

/// A failed alert is tried again on the product itself: an alert of the issue API's route whose raise failed before any
/// issue existed is reopened to raise, the worker creates its issue, the product's analysis reaches the worklist and the
/// alert awaits its decision. Failed once more by hand, it is reconnected to the decision task still open, and a choice
/// then made on Contrast's page completes as usual.
Method TestReopenOnProduct()
{
	Set held = 0
	Try {
		Quit:'..Needs()
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Quit:'..Raise("api", .row, , 0)
		Quit:'..FailedBy(row, "humidity_issue_raise")
		Quit:'$$$AssertStatusOK(..Reopen(row, "raise", "", 0, .op), "the failed alert is raised again")
		Quit:'..Deliver(row.id, "humidity_issue_raise", ..#ANALYSISWAIT, "delivered")
		Quit:'..AwaitDecision(row)
		Do $$$AssertEquals(..OperationState(row.id, "analysis"), "succeeded", "the retry's operation succeeded")
		Set subject = row.workspaceId _ "/" _ row.id, task = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision")
		Quit:'$$$AssertTrue(task '= "", "its decision task is open")
		Quit:'..FailedBy(row, "")
		Quit:'$$$AssertStatusOK(..Reopen(row, "task", task, 0, .op), "failed again, it is reconnected to that task")
		Do $$$AssertEquals(..Field(row.id, "state") _ " " _ ..Field(row.id, "workflowTaskId"), "awaiting_decision " _ task, "and awaits the decision on it")
		Do row.%Reload()
		Quit:'$$$AssertStatusOK(..Choose(row, "dismiss", "panel"), "the choice dismiss is recorded")
		Quit:'..Deliver(row.id, "decision_complete", ..#DECISIONWAIT, "delivered")
		Do $$$AssertEquals(..Field(row.id, "state") _ " " _ ..Field(row.id, "selectedOption"), "decided dismiss", "the alert is decided dismiss")
	} Catch ex {
		Do $$$AssertFailure("TestReopenOnProduct raised " _ ex.DisplayString())
	}
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The clean-up the class runs after its tests leaves nothing of theirs in our tables. An alert raised for an episode
/// of the test's own, with its operation, its audit line and a hand-off of its own, is settled and removed as after
/// every test: no alert, operation, hand-off, audit line or episode of the tests is left, and no damp-spell
/// alert names an episode that is not there, which is what the integrity test asks of every instance after its tests.
Method TestCleanUp()
{
	Quit:'..Needs()
	Quit:'..Raise("api", .row, , 0)
	// The hand-off is cancelled in the transaction that queues it, so the worker never takes it.
	Set handoffId = ""
	Quit:'$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the base workspace's lock is granted")
	Try {
		TStart
		Set handoffId = ##class(Contrast.Handoff).Enqueue("base", row.generation, "humidity_issue_raise", "decision_issue", row.id, {}, row.correlationId)
		&sql(UPDATE Contrast_Data.Handoff SET state = 'cancelled' WHERE workspaceId = 'base' AND id = :handoffId)
		TCommit
	} Catch ex {
		Set handoffId = ""
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock("base")
	Quit:'$$$AssertTrue(handoffId '= "", "a hand-off of the alert is written")
	Set made = ..Own()
	Do $$$AssertTrue((+$Piece(made, " ", 1) >= 1) && (+$Piece(made, " ", 2) >= 1) && (+$Piece(made, " ", 3) >= 1) && (+$Piece(made, " ", 4) >= 1) && (+$Piece(made, " ", 5) >= 1), "the test made an alert, an operation, a hand-off, an audit line and an episode (" _ made _ ")")
	Do ..Settle()
	Do $$$AssertStatusOK(..RemoveOwn(), "the clean-up runs")
	Do $$$AssertEquals(..Own(), "0 0 0 0 0", "no alert, operation, hand-off, audit line or episode of the tests is left")
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue d WHERE d.subjectKind = 'humidity' AND NOT EXISTS (SELECT 1 FROM Contrast_Data.ExposureEpisode x WHERE x.id = d.episodeId)"), 0, "no damp-spell alert names an episode that is not there")
}

// ---- The alerts the tests make ----

/// Whether the instance can run a test that reaches the product.
Method Needs() As %Boolean
{
	Quit:'$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test needs CONTRAST_TEST_MODE=1") 0
	Quit $$$AssertTrue(##class(%Dictionary.CompiledClass).%ExistsId("Contrast.BP.HumidityAnalysis"), "the humidity analysis process is compiled")
}

/// Raises one damp-spell alert of route <var>route</var> in the base workspace, as the weather pass does, for an episode
/// of the test's own, in generation <var>generation</var> (the current one by default), with a correlation id of its
/// own, as each raise has. With <var>product</var> 1 an
/// alert of the issue API's route gets its product issue, as the raise hand-off creates it, and its analysis is
/// started; otherwise it gets a uid only, so the callbacks find it. True when it was raised.
Method Raise(route As %String, Output row As Contrast.Data.DecisionIssue, generation As %Integer = "", product As %Boolean = 1) As %Boolean
{
	Set row = "", sc = $$$OK, cid = ##class(Contrast.API.Errors).NewCid()
	Set:generation="" generation = ..Generation()
	Set n = $Increment(@..#TEMP@("episode")), episodeId = "ex-test-" _ $Job _ "-" _ n
	Set day = $Piece($ZDateTimeH("2026-11-01 00:00:00", 3), ",") + (n \ 8), seconds = 10800 + ((n # 8) * 3600)
	Quit:'$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the base workspace's lock is granted") 0
	Try {
		TStart
		Set episode = ##class(Contrast.Data.ExposureEpisode).%New()
		Set episode.id = episodeId, episode.source = "fixture", episode.state = "ended", episode.isNewest = 0
		Set episode.firstHourAt = $ZDateTime(day _ "," _ seconds, 3, 1, 0), episode.lastHourAt = $ZDateTime(day _ "," _ (seconds + 36000), 3, 1, 0)
		Set episode.hours = 11, episode.peakPct = 86, episode.thresholdPct = 80, episode.minHours = 3
		Set episode.openedAt = ..Now(), episode.endedAt = ..Now()
		$$$ThrowOnError(episode.%Save())
		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = "base", row.generation = generation, row.id = "dh-" _ generation _ "-" _ episodeId
		Set row.subjectKind = "humidity", row.episodeId = episodeId, row.evidenceRevision = 1, row.route = route, row.simulated = 0
		Set row.state = "raising", row.decisionDigest = $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHAHash(256, row.id)), "L")
		Set row.legalOptions = "A,B", row.rulesPick = "inspect", row.raisedAt = ..Now(), row.correlationId = cid
		If route = "api" Set row.productIssueUid = "CONTRAST-H-" _ $Get(^Contrast.Config("installationId")) _ "-" _ generation _ "-" _ episodeId
		Set operationId = ""
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation("base", generation, .operationId, "analysis", "decision_issue", row.id, "pending", cid))
		Set row.analysisOperationId = operationId
		$$$ThrowOnError(row.%Save())
		$$$ThrowOnError(##class(Contrast.Engine).Audit("base", generation, "decision_issue_raised", "system", cid, "decision_issue", row.id, {"decisionIssueId": (row.id), "route": (route)}))
		TCommit
	} Catch ex {
		Set sc = ex.AsStatus()
		While $TLevel > 0 { TRollback 1 }
	}
	Do ##class(Contrast.Workspace).Unlock("base")
	Quit:'$$$AssertStatusOK(sc, "the alert " _ $Select($IsObject(row): row.id, 1: "") _ " is raised") 0
	Quit:'product||(route'="api") 1
	Set body = {"uid": (row.productIssueUid), "triggerType": "externalEvent", "impactedObjectType": "Location", "impactedObjectId": (##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")), "severity": 3, "processName": "Contrast.BP.HumidityAnalysis"}
	Set sc = ##class(Contrast.Product.Issues).Create(body, cid, .code, .message)
	Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 201), "the product's issue " _ row.productIssueUid _ " was created (HTTP " _ code _ ", " _ message _ ")") 0
	Set sc = ##class(Contrast.Product.Issues).RunAnalysis(row.productIssueUid, "Contrast.BP.HumidityAnalysis", cid, .code, .message)
	Quit $$$AssertTrue($$$ISOK(sc) && (code = 201), "its analysis was started (HTTP " _ code _ ", " _ message _ ")")
}

/// Waits until alert <var>row</var> awaits its decision, then reads it again.
Method AwaitDecision(row As Contrast.Data.DecisionIssue) As %Boolean
{
	Quit:'..AwaitState(row.id, "awaiting_decision", ..#ANALYSISWAIT) 0
	Do row.%Reload()
	Quit 1
}

/// Waits up to <var>seconds</var> for alert <var>decisionIssueId</var> to reach one of <var>states</var>, a comma
/// list; a final or failed state ends the wait early.
Method AwaitState(decisionIssueId As %String, states As %String, seconds As %Integer) As %Boolean
{
	Set deadline = $ZHorolog + seconds, state = ""
	While $ZHorolog < deadline {
		Set state = ..Field(decisionIssueId, "state")
		Quit:(","_states_",")[(","_state_",")
		Quit:",failed,decided,cancelled,"[(","_state_",")
		Hang 1
	}
	Quit $$$AssertTrue((","_states_",")[(","_state_","), "the alert " _ decisionIssueId _ " reached " _ states _ " (" _ state _ ")")
}

/// Answers the open decision task on <var>subject</var> with <var>letter</var>, as a person does in the worklist.
Method AnswerTask(subject As %String, letter As %String) As %Boolean
{
	Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision"))
	Quit:'$$$AssertTrue($IsObject(task), "the decision task on " _ subject _ " is open in the worklist") 0
	Quit $$$AssertStatusOK(##class(EnsLib.Workflow.Engine).CompleteTask(task, letter), "the task is answered " _ letter _ " in the worklist")
}

/// Records the choice <var>optionId</var> on alert <var>row</var> under the base lock and in a transaction, as the
/// decide route does with actor <code>local</code> (or <code>product</code> for <var>source</var>
/// <code>product_worklist</code>).
ClassMethod Choose(row As Contrast.Data.DecisionIssue, optionId As %String, source As %String, Output operation As %DynamicObject) As %Status
{
	Set operation = ""
	If '##class(Contrast.Workspace).Lock("base", .generation) Quit $$$ERROR($$$GeneralError, "the base workspace's lock was not granted")
	TStart
	Set sc = ##class(Contrast.Weather.Callbacks).RecordChoice("base", generation, row.id, optionId, "", $Select(source = "panel": "local", 1: "product"), source, ..#CID, .operation)
	If $$$ISOK(sc) {
		TCommit
	} Else {
		TRollback 1
	}
	Do ##class(Contrast.Workspace).Unlock("base")
	Quit sc
}

/// The API's code a choice is refused with, nothing kept: the transaction is always rolled back.
ClassMethod RefusedCode(row As Contrast.Data.DecisionIssue, optionId As %String, generation As %Integer) As %String
{
	If '##class(Contrast.Workspace).Lock("base") Quit "lock not granted"
	TStart
	Set sc = ##class(Contrast.Weather.Callbacks).RecordChoice("base", generation, row.id, optionId, "", "local", "panel", ..#CID, .operation)
	TRollback 1
	Do ##class(Contrast.Workspace).Unlock("base")
	Quit $Select($$$ISOK(sc): "accepted", 1: ##class(Contrast.Engine).ErrorCode(sc))
}

/// Sets alert <var>decisionIssueId</var>'s state by SQL, for a test that starts from that state.
ClassMethod Force(decisionIssueId As %String, state As %String) As %Status
{
	&sql(UPDATE Contrast_Data.DecisionIssue SET state = :state WHERE workspaceId = 'base' AND id = :decisionIssueId)
	Quit $Select(SQLCODE = 0: $$$OK, 1: $$$ERROR($$$GeneralError, "SQLCODE " _ SQLCODE))
}

/// Writes alert <var>row</var>'s own flag sync, as the weather pass writes it with the alert, and leaves it
/// <var>state</var> in the same transaction, so the worker never runs it: dated <var>ago</var> seconds ago and, when
/// <code>delivered</code>, delivered then. With <var>replace</var> 1 a first sync is written and then replaced, while
/// queued, by the one left <var>state</var>. Returns the id of the sync left <var>state</var>, or "".
ClassMethod Sync(row As Contrast.Data.DecisionIssue, state As %String, ago As %Integer = 0, replace As %Boolean = 0) As %String
{
	Set id = "", location = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID"), shift = -ago
	If '##class(Contrast.Workspace).Lock("base") Quit ""
	Try {
		TStart
		If replace Do ##class(Contrast.Handoff).Enqueue("base", row.generation, "humidity_flag_sync", "product_location", location, {}, row.correlationId)
		Set id = ##class(Contrast.Handoff).Enqueue("base", row.generation, "humidity_flag_sync", "product_location", location, {}, row.correlationId)
		Set error = $Select(state = "failed": "500 the product did not answer", 1: "")
		&sql(UPDATE Contrast_Data.Handoff SET state = :state, lastError = :error, createdAt = DATEADD('ss', :shift, createdAt), firstAttemptAt = DATEADD('ss', :shift, createdAt), deliveredAt = CASE WHEN :state = 'delivered' THEN DATEADD('ss', :shift, createdAt) ELSE NULL END WHERE workspaceId = 'base' AND id = :id)
		If SQLCODE '= 0 Set id = ""
		TCommit
	} Catch ex {
		Set id = ""
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock("base")
	Quit id
}

/// Writes alert <var>row</var>'s raise hand-off, as the weather pass writes it for the issue API's route, delivered
/// and first tried <var>ago</var> seconds ago, in one transaction so the worker never runs it. Returns its id, or "".
ClassMethod Raised(row As Contrast.Data.DecisionIssue, ago As %Integer) As %String
{
	Set id = "", shift = -ago
	If '##class(Contrast.Workspace).Lock("base") Quit ""
	Try {
		TStart
		Set id = ##class(Contrast.Handoff).Enqueue("base", row.generation, "humidity_issue_raise", "decision_issue", row.id, {}, row.correlationId)
		&sql(UPDATE Contrast_Data.Handoff SET state = 'delivered', createdAt = DATEADD('ss', :shift, createdAt), firstAttemptAt = DATEADD('ss', :shift, createdAt), deliveredAt = DATEADD('ss', :shift, createdAt) WHERE workspaceId = 'base' AND id = :id)
		If SQLCODE '= 0 Set id = ""
		TCommit
	} Catch ex {
		Set id = ""
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock("base")
	Quit id
}

/// Moves alert <var>decisionIssueId</var>'s raise and its analysis operation <var>seconds</var> seconds back.
ClassMethod Older(decisionIssueId As %String, seconds As %Integer) As %Status
{
	Set shift = -seconds
	&sql(UPDATE Contrast_Data.DecisionIssue SET raisedAt = DATEADD('ss', :shift, raisedAt) WHERE workspaceId = 'base' AND id = :decisionIssueId)
	If SQLCODE '= 0 Quit $$$ERROR($$$GeneralError, "the alert was not moved: SQLCODE " _ SQLCODE)
	&sql(UPDATE Contrast_Data.Operation SET createdAt = DATEADD('ss', :shift, createdAt) WHERE workspaceId = 'base' AND kind = 'analysis' AND objectId = :decisionIssueId)
	Quit $Select(SQLCODE = 0: $$$OK, 1: $$$ERROR($$$GeneralError, "the operation was not moved: SQLCODE " _ SQLCODE))
}

/// Fails alert <var>row</var> through the worker's failure point, as the worker does once a hand-off of the alert
/// failed for good: with a hand-off of <var>kind</var> (or none named, the product's message only), its queued
/// hand-offs ended failed first, as the worker leaves them. True when the alert is failed.
Method FailedBy(row As Contrast.Data.DecisionIssue, kind As %String) As %Boolean
{
	Set id = row.id
	&sql(UPDATE Contrast_Data.Handoff SET state = 'failed', lastError = '500 the product did not answer' WHERE workspaceId = 'base' AND objectId = :id AND state = 'queued')
	Set handoff = ##class(Contrast.Data.Handoff).%New()
	Set handoff.workspaceId = "base", handoff.kind = kind, handoff.objectType = "decision_issue", handoff.objectId = id
	Set handoff.lastError = "500 the product did not answer", handoff.correlationId = row.correlationId
	Do $$$AssertStatusOK(##class(Contrast.Weather.Callbacks).HandoffFailed(handoff), "the failure point answers OK")
	Quit $$$AssertEquals(..Field(id, "state"), "failed", "the alert " _ id _ " is failed")
}

/// Reopens alert <var>row</var> by step <var>how</var> under the base lock and in a transaction, as the retry route
/// does, and commits it; a refusal is rolled back.
ClassMethod Reopen(row As Contrast.Data.DecisionIssue, how As %String, taskId As %String, closeOld As %Boolean, Output operationId As %String) As %Status
{
	Set operationId = ""
	If '##class(Contrast.Workspace).Lock("base") Quit $$$ERROR($$$GeneralError, "the base workspace's lock was not granted")
	TStart
	Set sc = ##class(Contrast.Weather.Callbacks).Reopen("base", row.id, how, taskId, closeOld, ..#CID, .operationId)
	If $$$ISOK(sc) {
		TCommit
	} Else {
		TRollback 1
	}
	Do ##class(Contrast.Workspace).Unlock("base")
	Quit sc
}

/// Writes a raise hand-off of alert <var>row</var>, queued, in a transaction of its own, as an earlier attempt left
/// it. Returns its id, or "".
ClassMethod QueueRaise(row As Contrast.Data.DecisionIssue) As %String
{
	Set id = ""
	If '##class(Contrast.Workspace).Lock("base") Quit ""
	Try {
		TStart
		Set id = ##class(Contrast.Handoff).Enqueue("base", row.generation, "humidity_issue_raise", "decision_issue", row.id, {}, row.correlationId)
		TCommit
	} Catch ex {
		Set id = ""
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock("base")
	Quit id
}

/// Sets aside the alerts of the base workspace's current generation that wait for a KPI issue and are not the tests'
/// own (the start's own alert, when its issue has not come): each gets a stand-in uid, so no KPI issue a test hands to
/// the begin callback links it. <method>Unpark</method> puts them back. True when that was done.
Method Park() As %Boolean
{
	Set sc = $$$OK
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT d.id FROM Contrast_Data.DecisionIssue d, Contrast_Data.Workspace w WHERE w.id = 'base' AND d.workspaceId = 'base' AND d.generation = w.generation AND d.subjectKind = 'humidity' AND d.route = 'kpi' AND d.state IN ('raising', 'failed') AND d.productIssueUid IS NULL AND NOT (d.episodeId %STARTSWITH 'ex-test-')")
		While rs.%Next() {
			Set id = rs.%GetData(1), stand = "CONTRAST-TEST-PARKED-" _ $Job _ "-" _ $Increment(@..#TEMP@("uid"))
			&sql(UPDATE Contrast_Data.DecisionIssue SET productIssueUid = :stand WHERE workspaceId = 'base' AND id = :id AND productIssueUid IS NULL)
			If SQLCODE = 0 Set @..#TEMP@("parked", id) = stand
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit $$$AssertStatusOK(sc, "the start's own alerts waiting for a KPI issue are set aside")
}

/// Puts back the alerts <method>Park</method> set aside, unless something else gave them an issue meanwhile.
ClassMethod Unpark()
{
	Set id = ""
	For {
		Set id = $Order(@..#TEMP@("parked", id), 1, stand)
		Quit:id=""
		&sql(UPDATE Contrast_Data.DecisionIssue SET productIssueUid = NULL WHERE workspaceId = 'base' AND id = :id AND productIssueUid = :stand)
	}
	Kill @..#TEMP@("parked")
}

/// Holds the workspace lock of <var>workspaceId</var> in a job of its own while the test asks it to, at most
/// <var>seconds</var> seconds.
ClassMethod HoldLock(workspaceId As %String, seconds As %Integer = 20)
{
	Lock +^Contrast.Lock(workspaceId):10
	If '$Test Quit
	Set ^IRIS.Temp.ContrastHumidityTest("holding") = 1
	Set deadline = $ZHorolog + seconds
	While ($ZHorolog < deadline) && $Get(^IRIS.Temp.ContrastHumidityTest("hold")) { Hang 0.2 }
	Lock -^Contrast.Lock(workspaceId)
	Kill ^IRIS.Temp.ContrastHumidityTest("holding")
}

/// Holds the base workspace's lock in a job of its own until <method>FreeBase</method>, at most <var>seconds</var>
/// seconds; true once it is held.
Method HoldBase(seconds As %Integer) As %Boolean
{
	Set ^IRIS.Temp.ContrastHumidityTest("hold") = 1
	Job ##class(Contrast.Test.HumidityLoop).HoldLock("base", seconds)
	Set deadline = $ZHorolog + 10
	While ($ZHorolog < deadline) && '$Data(^IRIS.Temp.ContrastHumidityTest("holding")) { Hang 0.2 }
	Quit $$$AssertTrue($Data(^IRIS.Temp.ContrastHumidityTest("holding")), "another process holds the base workspace's lock")
}

/// Lets the job of <method>HoldBase</method> release the lock, and waits up to 10 seconds for it to end.
ClassMethod FreeBase()
{
	Set ^IRIS.Temp.ContrastHumidityTest("hold") = 0
	Set deadline = $ZHorolog + 10
	While ($ZHorolog < deadline) && $Data(^IRIS.Temp.ContrastHumidityTest("holding")) { Hang 0.2 }
}

/// Delivers the product's request for issue <var>uid</var>, with its analysis record <var>record</var>, to the analysis
/// process a second time from a production item, and waits for that delivery to end.
Method Duplicate(uid As %String, record As %String) As %Boolean
{
	Set sc = ##class(Ens.Director).CreateBusinessService("Contrast.BS.WeatherService", .service)
	Quit:'$$$AssertStatusOK(sc, "a production item can send to the analysis process") 0
	Set request = ##class(SC.Core.BP.Message.IssueAnalysisRequest).%New()
	Set request.issueId = uid, request.issueAnalysisId = record
	Set sc = service.SendRequestSync("Contrast.BP.HumidityAnalysis", request, .response, 60)
	Kill service
	Quit $$$AssertStatusOK(sc, "the analysis of " _ uid _ " is delivered a second time, and that delivery ends")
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

/// Runs the worker's passes until the cancel of product issue <var>uid</var> is delivered, at most
/// <var>seconds</var> seconds.
ClassMethod DeliverIssue(uid As %String, seconds As %Integer) As %Boolean
{
	Set deadline = $ZHorolog + seconds, state = ""
	While $ZHorolog < deadline {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 state FROM Contrast_Data.Handoff WHERE kind = 'decision_task_cancel' AND objectType = 'product_issue' AND objectId = ?", uid)
		Set state = $Select(rs.%Next(): rs.state, 1: "")
		Quit:(",delivered,failed,cancelled," [ ("," _ state _ ","))
		Hang 1
	}
	Quit state = "delivered"
}

// ---- The page's address ----

/// Sets the address settings to known values while a test reads the page's address, keeping the stored ones: port
/// 26987 and every address as the bind address. <method>UnpinAddress</method> puts the stored ones back.
ClassMethod PinAddress()
{
	Do ..UnpinAddress()
	Merge @..#TEMP@("address", "route") = ^Contrast.Config("route")
	For name = "CONTRAST_WEB_PORT", "CONTRAST_BIND_ADDRESS" {
		Merge @..#TEMP@("address", "setting", name) = ^Contrast.Config("setting", name)
	}
	Set @..#TEMP@("address") = 1
	Set ^Contrast.Config("setting", "CONTRAST_WEB_PORT") = 26987, ^Contrast.Config("setting", "CONTRAST_BIND_ADDRESS") = "0.0.0.0"
}

/// Puts back the route and the address settings <method>PinAddress</method> kept, as they were stored, when it kept them.
ClassMethod UnpinAddress()
{
	Quit:'$Get(@..#TEMP@("address"))
	Kill ^Contrast.Config("route")
	Merge ^Contrast.Config("route") = @..#TEMP@("address", "route")
	For name = "CONTRAST_WEB_PORT", "CONTRAST_BIND_ADDRESS" {
		Kill ^Contrast.Config("setting", name)
		Merge ^Contrast.Config("setting", name) = @..#TEMP@("address", "setting", name)
	}
	Kill @..#TEMP@("address")
}

/// The page's address for the settings <method>PinAddress</method> sets, written out: on the Docker route
/// <code>http://localhost:26987/contrast/</code>, else the Management Portal's.
ClassMethod PinnedAddress() As %String
{
	If $Get(^Contrast.Config("route")) = "docker" Quit "http://localhost:26987/contrast/"
	Quit "/contrast/index.html at this instance's Management Portal address"
}

// ---- Reading ----

/// A column of alert <var>decisionIssueId</var> of the base workspace, read by SQL.
ClassMethod Field(decisionIssueId As %String, column As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT " _ column _ " FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = ?", decisionIssueId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The state of the newest operation of <var>kind</var> of alert <var>decisionIssueId</var>.
ClassMethod OperationState(decisionIssueId As %String, kind As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 state FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND kind = ? AND objectType = 'decision_issue' AND objectId = ? ORDER BY createdAt DESC, ID DESC", kind, decisionIssueId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The base workspace's hand-offs of <var>kind</var> about alert <var>decisionIssueId</var> still queued.
ClassMethod Queued(kind As %String, decisionIssueId As %String) As %Integer
{
	Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = ? AND objectType = 'decision_issue' AND objectId = ? AND state = 'queued'", kind, decisionIssueId)
}

/// The cancels queued for product issue <var>uid</var>.
ClassMethod Cancels(uid As %String) As %Integer
{
	Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE kind = 'decision_task_cancel' AND objectType = 'product_issue' AND objectId = ? AND state = 'queued'", uid)
}

/// The detail of the newest <code>decision_issue_raised</code> audited for alert <var>decisionIssueId</var>, or "".
ClassMethod Retried(decisionIssueId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 detail FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND objectId = ? AND type = 'decision_issue_raised' ORDER BY seq DESC", decisionIssueId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The rows written about alert <var>decisionIssueId</var>: its operations, hand-offs and audits.
ClassMethod Writes(decisionIssueId As %String) As %Integer
{
	Set n = 0
	For table = "Operation", "Handoff", "AuditEvent" {
		Set n = n + ..Count("SELECT COUNT(*) FROM Contrast_Data." _ table _ " WHERE workspaceId = 'base' AND objectId = ?", decisionIssueId)
	}
	Quit n
}

/// The detail of the newest failure audited for alert <var>decisionIssueId</var>, or "".
ClassMethod Cause(decisionIssueId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 detail FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND objectId = ? AND type = 'handoff_failed' ORDER BY seq DESC", decisionIssueId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The id of the analysis record that the product's newest request for issue <var>uid</var> asked the process to open,
/// or "".
ClassMethod AnalysisRecord(uid As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 issueAnalysisId FROM SC_Core_BP_Message.IssueAnalysisRequest WHERE issueId = ? ORDER BY ID DESC", uid)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The resolution the product's analysis record <var>record</var> holds, read from the database.
ClassMethod Resolution(record As %String) As %String
{
	Set analysis = ##class(SC.Core.Data.Internal.IssueAnalysis).%OpenId(record)
	Quit $Select($IsObject(analysis): analysis.resolution, 1: "(no record)")
}

/// How many scenarios the product's analysis record <var>record</var> holds, read from the database; -1 when there is
/// no such record.
ClassMethod Scenarios(record As %String) As %Integer
{
	Set analysis = ##class(SC.Core.Data.Internal.IssueAnalysis).%OpenId(record)
	Quit $Select($IsObject(analysis): analysis.scenarios.Count(), 1: -1)
}

/// How many of our event log lines after <var>mark</var> carry <var>event</var> and hold <var>text</var>, waiting up
/// to <var>seconds</var> seconds for the first.
ClassMethod AwaitLine(mark As %Integer, event As %String, text As %String, seconds As %Integer) As %Integer
{
	Set deadline = $ZHorolog + seconds, n = 0
	While $ZHorolog < deadline {
		Set n = ##class(Contrast.Test.Analysis).LogLines(mark, event, text)
		Quit:n>0
		Hang 0.5
	}
	Quit n
}

/// 1 while the humidity route in force is the KPI's: neither route setting says <code>api</code>.
ClassMethod KpiInForce() As %Boolean
{
	If ##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_ROUTE") = "api" Quit 0
	Quit ##class(Contrast.Setup).Setting("CONTRAST_ISSUE_ROUTE") '= "api"
}

/// The first column of the first row of <var>sql</var>, as a number.
ClassMethod Count(sql As %String, args...) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: -1)
}

/// The number of workflow tasks, open or not, whose key is exactly <var>subject</var>, as their whole subject or in
/// the brackets that end it.
ClassMethod Tasks(subject As %String) As %Integer
{
	Quit ..Count("SELECT COUNT(*) FROM EnsLib_Workflow.TaskResponse WHERE %Subject = ? OR %Subject [ ?", subject, " ["_subject_"]")
}

/// The base workspace's current generation.
ClassMethod Generation() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation FROM Contrast_Data.Workspace WHERE id = 'base'")
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// Product issue <var>uid</var> once it reads closed and its analysis is no longer running, or after 70 seconds.
ClassMethod Settled(uid As %String) As %DynamicObject
{
	Quit ##class(Contrast.Test.Analysis).Settled(uid)
}

/// Whether the event log notes "No Return Queue" after line <var>mark</var>, waiting up to 15 seconds.
ClassMethod NoReturnQueue(mark As %Integer) As %Boolean
{
	Set deadline = $ZHorolog + 15, n = 0
	While $ZHorolog < deadline {
		Set n = ..Count("SELECT COUNT(*) FROM Ens_Util.Log WHERE ID > ? AND Text [ 'No Return Queue'", mark)
		Quit:n>0
		Hang 0.5
	}
	Quit n > 0
}

/// A uid for a product issue the callbacks are told about, unique to this run.
ClassMethod NewUid(what As %String) As %String
{
	Quit "CONTRAST-TEST-HUM-" _ $ZConvert(what, "U") _ "-" _ $Job _ "-" _ $Increment(@..#TEMP@("uid"))
}

ClassMethod Now() As %String
{
	Quit $ZDateTime($ZTimeStamp, 3, 1, 0)
}

// ---- Cleaning up ----

/// Leaves every alert the tests made in a final state: one not final is cancelled, so no alert of a test stays open.
/// Their operations still pending or running end failed, and their hand-offs still queued are cancelled, so a later
/// class on the instance counts no work of these tests as in flight.
ClassMethod Settle()
{
	Set now = ..Now()
	&sql(UPDATE Contrast_Data.Operation SET state = 'failed', errorCode = 'product_call_failed', endedAt = :now WHERE workspaceId = 'base' AND objectType = 'decision_issue' AND objectId [ '-ex-test-' AND state IN ('pending', 'running'))
	&sql(UPDATE Contrast_Data.Handoff SET state = 'cancelled' WHERE workspaceId = 'base' AND objectType = 'decision_issue' AND objectId [ '-ex-test-' AND state = 'queued')
	&sql(UPDATE Contrast_Data.DecisionIssue SET state = 'cancelled' WHERE workspaceId = 'base' AND subjectKind = 'humidity' AND episodeId %STARTSWITH 'ex-test-' AND state NOT IN ('decided', 'cancelled', 'superseded'))
}

/// Removes what the tests made in our tables: each alert of an episode of the tests' own with its operations, its
/// hand-offs and its audit lines, then those episodes. An alert goes before its episode, so no alert is left that
/// names an episode which is gone.
ClassMethod RemoveOwn() As %Status
{
	Set sc = $$$OK
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND subjectKind = 'humidity' AND episodeId %STARTSWITH 'ex-test-'")
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		Set ids = ""
		While rs.%Next() { Set ids = ids _ $ListBuild(rs.%GetData(1)) }
		For i = 1:1:$ListLength(ids) {
			For sql = "DELETE FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND objectType = 'decision_issue' AND objectId = ?",
				"DELETE FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND objectType = 'decision_issue' AND objectId = ?",
				"DELETE FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND objectType = 'decision_issue' AND objectId = ?",
				"DELETE FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = ?" {
				Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, $List(ids, i))
				If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
			}
		}
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.ExposureEpisode WHERE id %STARTSWITH 'ex-test-'")
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// How many rows of the tests' own our tables hold, as "alerts operations hand-offs audits episodes".
ClassMethod Own() As %String
{
	Set own = ..Count("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND subjectKind = 'humidity' AND episodeId %STARTSWITH 'ex-test-'")
	For table = "Operation", "Handoff", "AuditEvent" {
		Set own = own _ " " _ ..Count("SELECT COUNT(*) FROM Contrast_Data." _ table _ " WHERE workspaceId = 'base' AND objectType = 'decision_issue' AND objectId [ '-ex-test-'")
	}
	Quit own _ " " _ ..Count("SELECT COUNT(*) FROM Contrast_Data.ExposureEpisode WHERE id %STARTSWITH 'ex-test-'")
}

}
