/// Tests of the workflow tasks answered, with who answered them: a decision Contrast completes in the product records
/// the workflow user <code>contrast_sam</code> on its task, and the inspection task that follows the choice to inspect
/// is in a role of its own, <code>ContrastInspectors</code>, waited for by its own process, and answered on its task page
/// (<code>POST /tasks/{taskId}/inspected</code>) or in the product's own Workflow inbox, its answer recorded in Contrast.
/// <p>Every method but <method>TestInspectorsRole</method> changes the base workspace and needs an F1 of its own, on
/// which the shortage's and the damp spell's decisions await their choices; the production runs and the hand-off worker
/// works as installed. The product keeps every task and issue the tests make.</p>
Class Contrast.Test.TaskAnswers Extends %UnitTest.TestCase
{

Parameter WS = "base";

/// Seconds a test waits for a decision to be recorded, or a task to be answered, before it fails.
Parameter WAIT = 180;

/// The shortage's decision chosen A and the damp spell's dismissed, each through its own route: once the product has
/// recorded each choice, each decision task reads Completed with its letter and the workflow user
/// <code>contrast_sam</code>, assigned to it just before the product's own call completed it.
Method TestDecisionsRecordUser()
{
	Set id = ##class(Contrast.Test.TaskRoutes).AwaitDecision(.taskId)
	If '$$$AssertTrue(taskId '= "", "the shortage's decision "_id_" has a decision task open") Quit
	Set humidity = ##class(Contrast.Test.TaskRoutes).AwaitHumidity(.humidityTask)
	If '$$$AssertTrue(humidityTask '= "", "the damp spell's decision "_humidity_" has a decision task open") Quit
	Do $$$AssertEquals(..Task(taskId)_" | "_..Task(humidityTask), "Unassigned, no action, no user, open | Unassigned, no action, no user, open", "both decision tasks are open, with nobody recorded on them")
	Set row = ##class(Contrast.Test.TaskRoutes).Issue(id)
	Set status = ..Http("POST", "/shortages/"_$List(row, 1)_"/decide", {"decisionIssueId": (id), "evidenceRevision": (+$List(row, 2)), "optionId": "ask_dock"}, ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the choice A on the shortage: "_..Text(answer)) Quit
	Set status = ..Http("POST", "/weather/decisions/"_humidity_"/decide", {"optionId": "dismiss"}, ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the choice dismiss on the damp spell: "_..Text(answer)) Quit
	Do $$$AssertEquals(..Await("SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", "decided", ..#WS, id), "decided", "the shortage's decision is decided")
	Do $$$AssertEquals(..Await("SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", "decided", ..#WS, humidity), "decided", "the damp spell's decision is decided")
	Do $$$AssertEquals(..Task(taskId), "Completed, A, contrast_sam, complete", "the shortage's task reads Completed, A, with the workflow user contrast_sam")
	Do $$$AssertEquals(..Task(humidityTask), "Completed, B, contrast_sam, complete", "the damp spell's task reads Completed, B, with the workflow user contrast_sam")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'inspection_answered'", ..#WS), 0, "the choice to dismiss sends no inspection task, so no inspection is recorded")
}

/// The damp spell's decision chosen inspect: the inspection task is sent to its own role with the actions Done and
/// Withdrawn, its process waits for it, and its read is not read only. The route answers only an inspection task of the
/// workspace (404 for the decision's own task and for numbers that name no task), takes no body (400) and needs a key;
/// with one it answers 200 with the task Completed, Done, by <code>contrast_sam</code>, the same request again is
/// replayed with that answer, and another key is refused 409 <code>invalid_state</code>. The process then records the
/// answer once: one <code>inspection_answered</code> audit row (actor <code>local</code>) and the time on the decision;
/// it ends, and the product keeps the task complete. The callback delivered again records nothing more.
Method TestInspectedOnPage()
{
	If '..Inspection(.humidity, .decisionTask, .inspection) Quit
	Set status = ..Http("GET", "/tasks/"_inspection, , , , .one)
	If $$$AssertEquals(status, 200, "GET /tasks/"_inspection) {
		Do $$$AssertEquals(one.task.kind_" "_one.task.role_" "_one.task.open_" "_one.task.readOnly, "inspection ContrastInspectors 1 0", "an open inspection task in its own role, answerable from the page")
	}
	Set path = "/tasks/"_inspection_"/inspected"
	Set status = ..Http("POST", "/tasks/"_decisionTask_"/inspected", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_##class(Contrast.Test.TaskRoutes).Message(answer), "404 not_found There is no inspection task by that number in this workspace.", "the decision's own task is not an inspection task")
	For n = "999999999", "abc", "0" {
		Set status = ..Http("POST", "/tasks/"_n_"/inspected", "", ..NewKey(), , .answer)
		Do $$$AssertEquals(status_" "_..Code(answer), "404 not_found", "the number "_n_" names no inspection task")
	}
	Set status = ..Http("POST", path, {"note": "checked"}, ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "400 bad_request", "the route takes no body")
	Set status = ..Http("POST", path, "", "", , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "400 idempotency_key_required", "the route needs a key")
	Do $$$AssertEquals(..Task(inspection), "Unassigned, no action, no user, open", "none of the refusals changed the task")

	Set key = ..NewKey()
	Set status = ..Http("POST", path, "", key, , .answer, .headers, .text)
	If '$$$AssertEquals(status, 200, "Mark inspected: "_..Text(answer)) Quit
	Set task = answer.task
	Do $$$AssertEquals(task.taskId_" "_task.kind_" "_task.open_" "_task.state_" "_task.answer_" "_task.userName, inspection_" inspection 0 Completed Done contrast_sam", "the answer is the task as the product now holds it: Completed, Done, by contrast_sam")
	Do $$$AssertEquals(answer.context.workspaceId, ..#WS, "with the workspace's context")
	Set status = ..Http("POST", path, "", key, , .again, .headers, .replayed)
	Do $$$AssertEquals(status_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "200 true", "the same request again is replayed")
	Do $$$AssertEquals(replayed, text, "with the first answer")
	Set status = ..Http("POST", path, "", ..NewKey(), , .refused)
	Do $$$AssertEquals(status_" "_..Code(refused)_" "_##class(Contrast.Test.TaskRoutes).Message(refused), "409 invalid_state Task "_inspection_" is already answered Done in Supply Chain Orchestrator.", "another key: the task is already answered")

	Do $$$AssertEquals(..AwaitAnswers(humidity, 1), 1, "the process records the answer: one inspection_answered row")
	Set audit = ..Value("SELECT actor||' '||detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'inspection_answered' AND objectId = ?", ..#WS, humidity)
	Do $$$AssertEquals(audit, "local {""answer"":""Done"",""taskId"":"""_inspection_""",""userName"":""contrast_sam""}", "naming the task, the answer and the user, by the local actor")
	Do $$$AssertTrue(..Value("SELECT inspectedAt FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, humidity) '= "", "the time is on the humidity decision")
	Do $$$AssertTrue(..ProcessEnded(inspection), "the inspection process has ended")
	Do $$$AssertEquals(..Task(inspection), "Completed, Done, contrast_sam, complete", "the product keeps the task Completed, Done, by contrast_sam")
	Set uid = ..Value("SELECT productIssueUid FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, humidity)
	Do $$$AssertEquals(##class(Contrast.Weather.Callbacks).InspectionAnswered(uid, "Done", "contrast_sam", inspection), "go", "the callback delivered again answers go")
	Do $$$AssertEquals(..Answers(humidity), 1, "and records nothing more")
	Do $$$AssertEquals(##class(Contrast.Weather.Callbacks).InspectionAnswered(uid, "Started", "contrast_sam", inspection), "stop", "an action the task does not offer is not recorded")
}

/// The inspection task answered as the product's own Workflow inbox answers it, by a member of its role who is not the
/// user Contrast answers for: the task assigned to <code>SuperUser</code> (Accept) and completed Done. The process records
/// the answer with that user, by the actor <code>product</code>, the task's read shows it answered by
/// <code>SuperUser</code>, and the page's route then refuses it as answered.
Method TestInspectedInInbox()
{
	If '..Inspection(.humidity, .decisionTask, .inspection) Quit
	Set record = ##class(EnsLib.Workflow.TaskResponse).%OpenId(inspection)
	If '$$$AssertStatusOK(record.AssignTask("SuperUser"), "SuperUser accepts the task, as Accept in the inbox does") Quit
	Set record = ##class(EnsLib.Workflow.TaskResponse).%OpenId(inspection)
	If '$$$AssertStatusOK(##class(EnsLib.Workflow.Engine).CompleteTask(record, "Done"), "and presses Done") Quit
	Kill record
	Do $$$AssertEquals(..AwaitAnswers(humidity, 1), 1, "the process records the answer")
	Set audit = ..Value("SELECT actor||' '||detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'inspection_answered' AND objectId = ?", ..#WS, humidity)
	Do $$$AssertEquals(audit, "product {""answer"":""Done"",""taskId"":"""_inspection_""",""userName"":""SuperUser""}", "with the user who answered it in the inbox, by the actor product")
	Do $$$AssertTrue(..Value("SELECT inspectedAt FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, humidity) '= "", "the time is on the humidity decision")
	Do $$$AssertTrue(..ProcessEnded(inspection), "the inspection process has ended")
	Do $$$AssertEquals(..Task(inspection), "Completed, Done, SuperUser, complete", "the product keeps the task Completed, Done, by SuperUser")
	Set status = ..Http("GET", "/tasks/"_inspection, , , , .one)
	If $$$AssertEquals(status, 200, "GET /tasks/"_inspection) {
		Do $$$AssertEquals(one.task.open_" "_one.task.answer_" "_one.task.userName, "0 Done SuperUser", "the task's read shows it answered Done by SuperUser")
	}
	Set status = ..Http("POST", "/tasks/"_inspection_"/inspected", "", ..NewKey(), , .refused)
	Do $$$AssertEquals(status_" "_..Code(refused), "409 invalid_state", "the page's route refuses a task already answered")
}

/// A reset of the workspace while the inspection task is open: the reset's withdrawal answers the task Withdrawn, so the
/// process that waits for it ends, and the product keeps it complete. The answer belongs to the ended generation, so
/// nothing is recorded but the late work, once, in the new generation.
Method TestResetWithdraws()
{
	If '..Inspection(.humidity, .decisionTask, .inspection) Quit
	Set generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ..#WS)
	Set extra("X-Contrast-Generation") = generation
	Set status = ..Http("POST", "/workspace/reset", "", ..NewKey(), .extra, .reset)
	If '$$$AssertEquals(status, 200, "the workspace is reset: "_..Text(reset)) Quit
	Set state = ..Await("SELECT %Status||' '||%Action||' '||%UserName FROM EnsLib_Workflow.TaskResponse WHERE ID = ?", "Completed Withdrawn contrast_sam", inspection)
	Do $$$AssertEquals(state, "Completed Withdrawn contrast_sam", "the reset answers the open inspection task Withdrawn")
	Do $$$AssertTrue(..ProcessEnded(inspection), "so the process that waited for it ends")
	Set late = ..Await("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND generation = ? AND type = 'late_work_refused' AND objectId = ? AND detail [ '""inspection_answered""'", 1, ..#WS, generation + 1, humidity)
	Do $$$AssertEquals(late, 1, "the answer is refused as late work, once, in the new generation")
	Do $$$AssertEquals(..Answers(humidity), 0, "no answer is recorded for the ended generation")
	Do $$$AssertEquals(..Value("SELECT inspectedAt FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, humidity), "", "nor a time on its decision")
}

/// The roles: the inspection tasks have a role of their own whose members are <code>contrast_sam</code> and
/// <code>SuperUser</code>, the instance's administrator; <code>SuperUser</code> is in no other role of ours, so the
/// product's inbox never shows it a decision task. On the instance the memberships are as the table gives them, and the
/// two items that serve the role, its process and its workflow operation, run, with the readiness check counting fourteen.
Method TestInspectorsRole()
{
	Do ##class(Contrast.Stage.Code).WorkflowTable(.members)
	Do $$$AssertEquals($ListToString(members("ContrastInspectors")), "contrast_sam,SuperUser", "the inspection tasks' role holds contrast_sam and SuperUser")
	Set role = "", others = ""
	For {
		Set role = $Order(members(role), 1, list)
		Quit:role=""
		If (role '= "ContrastInspectors") && $ListFind(list, "SuperUser") Set others = others_$ListBuild(role)
	}
	Do $$$AssertEquals($ListToString(others), "", "SuperUser is in no other role of ours")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT RoleName FROM EnsLib_Workflow.RoleMembership WHERE UserName = 'SuperUser' AND RoleName %STARTSWITH 'Contrast' ORDER BY RoleName")
	Set held = ""
	While rs.%Next() { Set held = held_$ListBuild(rs.%GetData(1)) }
	Do $$$AssertEquals($ListToString(held), "ContrastInspectors", "on the instance SuperUser is a member of ContrastInspectors only")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT UserName FROM EnsLib_Workflow.RoleMembership WHERE RoleName = 'ContrastInspection' ORDER BY UserName")
	Set held = ""
	While rs.%Next() { Set held = held_$ListBuild(rs.%GetData(1)) }
	Do $$$AssertEquals($ListToString(held), "contrast_sam", "the damp spell's decisions keep their role, with contrast_sam alone")
	Do $$$AssertEquals(##class(Contrast.Stage.ProductLoop).ItemState("Contrast.BP.InspectionProcess")_" "_##class(Contrast.Stage.ProductLoop).ItemState("ContrastInspectors"), "running running", "the inspection process and the role's workflow operation run")
	Do $$$AssertTrue(##class(Contrast.Stage.ProductLoop).Ready(.detail, .figures), "the readiness check production passes ("_$Get(detail)_")")
	Do $$$AssertEquals($Get(detail)_" "_figures.itemsRunning, "Production and our fourteen items running. 14", "counting fourteen items")
	Do $$$AssertTrue($ListFind($ListFromString(##class(Contrast.Uninstall).#WORKFLOWROLES), "ContrastInspectors"), "the uninstall removes the role")
}

/// Waits for the damp spell's decision to await its choice, chooses inspect through its route, and waits for the
/// inspection task: open, in role <code>ContrastInspectors</code>, with the actions Done and Withdrawn, its process
/// waiting for it. Returns 1 with <var>humidity</var> the decision's id, <var>decisionTask</var> its task and
/// <var>inspection</var> the inspection task's number; 0, with the failure asserted, otherwise.
Method Inspection(Output humidity As %String, Output decisionTask As %String, Output inspection As %String) As %Boolean
{
	Set inspection = ""
	Set humidity = ##class(Contrast.Test.TaskRoutes).AwaitHumidity(.decisionTask)
	If '$$$AssertTrue(decisionTask '= "", "the damp spell's decision "_humidity_" has a decision task open") Quit 0
	Set status = ..Http("POST", "/weather/decisions/"_humidity_"/decide", {"optionId": "inspect"}, ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the choice inspect: "_..Text(answer)) Quit 0
	If '$$$AssertEquals(..Await("SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", "decided", ..#WS, humidity), "decided", "the damp spell's decision is decided") Quit 0
	Set deadline = $ZHorolog + 60
	For {
		Set inspection = ##class(Contrast.Product.Workflow).FindOpenTask(..#WS_"/"_humidity, "inspection")
		Quit:(inspection '= "")||($ZHorolog > deadline)
		Hang 1
	}
	If '$$$AssertTrue(inspection '= "", "the inspection task is sent") Quit 0
	Set record = ##class(EnsLib.Workflow.TaskResponse).%OpenId(inspection, 0)
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).RoleOf(record)_" "_record.%Actions, "ContrastInspectors Done,Withdrawn", "in its own role, ContrastInspectors, with the actions Done and Withdrawn")
	Do $$$AssertEquals(..Task(inspection), "Unassigned, no action, no user, open", "open, with nobody recorded on it")
	Do $$$AssertTrue(##class(Contrast.Product.Workflow).Awaited(inspection), "its process waits for its answer")
	Do $$$AssertEquals(..Answers(humidity), 0, "nothing of the inspection is recorded yet")
	Quit 1
}

/// The product's record of task <var>n</var>: its status, its action, its user and whether it is complete, in words.
ClassMethod Task(n As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %Status, %Action, %UserName, TaskStatus_IsComplete FROM EnsLib_Workflow.TaskResponse WHERE ID = ?", n)
	If 'rs.%Next() Quit "no task"
	Quit rs.%GetData(1)_", "_$Select(rs.%GetData(2) '= "": rs.%GetData(2), 1: "no action")_", "_$Select(rs.%GetData(3) '= "": rs.%GetData(3), 1: "no user")_", "_$Select(rs.%GetData(4): "complete", 1: "open")
}

/// The <code>inspection_answered</code> audit rows of humidity decision <var>id</var>, in any generation.
ClassMethod Answers(id As %String) As %Integer
{
	Quit +..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'inspection_answered' AND objectId = ?", ..#WS, id)
}

/// Waits until humidity decision <var>id</var> has <var>want</var> answers recorded, at most a minute; the count read last.
ClassMethod AwaitAnswers(id As %String, want As %Integer) As %Integer
{
	Set deadline = $ZHorolog + 60
	For {
		Set count = ..Answers(id)
		Quit:(count = want)||($ZHorolog > deadline)
		Hang 1
	}
	Quit count
}

/// Whether the process that sent task <var>n</var> with a reply wanted has ended, read from the task's request header.
ClassMethod ProcessEnded(n As %String) As %Boolean
{
	Set deadline = $ZHorolog + 30
	For {
		Set ended = 0
		Set record = ##class(EnsLib.Workflow.TaskResponse).%OpenId(n, 0)
		Set header = $Select($IsObject(record): ##class(Ens.MessageHeader).%OpenId($Piece(record.%TaskStatus.ResponseToken, "|")), 1: "")
		If $IsObject(header) && (header.BusinessProcessId '= "") {
			Set process = ##class(Ens.BusinessProcess).%OpenId(header.BusinessProcessId, 0)
			Set ended = '$IsObject(process) || process.%IsCompleted || process.%IsTerminated
		}
		Quit:ended||($ZHorolog > deadline)
		Hang 1
	}
	Quit ended
}

ClassMethod Await(sql As %String, want As %String, args...) As %String
{
	Quit ##class(Contrast.Test.TaskRoutes).Await(sql, want, args...)
}

ClassMethod Http(method As %String, path As %String, body = "", key As %String = "", ByRef extra, Output answer As %DynamicObject, Output headers, Output text As %String) As %Integer
{
	Quit ##class(Contrast.Test.Release).Http(method, path, body, key, .extra, .answer, .headers, .text)
}

ClassMethod NewKey() As %String
{
	Quit ##class(Contrast.Test.Release).NewKey()
}

ClassMethod Text(answer) As %String
{
	Quit ##class(Contrast.Test.Release).Text(answer)
}

ClassMethod Code(answer) As %String
{
	Quit ##class(Contrast.Test.Release).Code(answer)
}

ClassMethod Value(sql As %String, args...) As %String
{
	Quit ##class(Contrast.Test.Release).Value(sql, args...)
}

}
