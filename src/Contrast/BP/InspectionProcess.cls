/// The production item that owns one inspection task: it sends the task that asks a person to inspect the stock after a
/// damp spell to the product's worklist, in the role of its own <parameter>TARGET</parameter>, waits for its answer and
/// records it. One instance runs per inspection task.
/// <p>The task offers the actions <code>Done</code> and <code>Withdrawn</code>. It is answered on Contrast's task page
/// (<b>Mark inspected</b>, which completes it <code>Done</code> as <code>contrast_sam</code>), or by any member of the
/// role in the product's own Workflow inbox, who accepts it and presses <b>Done</b> or <b>Withdrawn</b>; a reset of the
/// workspace with the task open answers it <code>Withdrawn</code>. Because the process waits for the answer, the
/// product keeps the task completed with the action and the user, and the process ends with it.</p>
/// <p>Every write is made by <code>InspectionAnswered</code> of <class>Contrast.Weather.Callbacks</class>, which takes the
/// workspace's lock itself: the process holds no lock and no transaction of ours. A call that answers <code>retry</code>
/// is made again after a second, ten times at most, and then given up with one <code>error</code> line.</p>
Class Contrast.BP.InspectionProcess Extends Ens.BusinessProcess
{

/// The workflow operation, and role, of inspection tasks.
Parameter TARGET = "ContrastInspectors";

/// The actions a person, or Contrast, answers the task with.
Parameter ACTIONS = "Done,Withdrawn";

/// The completion key of the task's answer.
Parameter KEY = "inspection";

/// The most calls of the callback that answers <code>retry</code>.
Parameter TRIES = 10;

/// Sends the inspection task of one decision to <parameter>TARGET</parameter> with a reply wanted. A send the product
/// refuses ends the process with an error status and one <code>error</code> line.
Method OnRequest(request As Contrast.BP.InspectionRequest, Output response As %Library.Persistent) As %Status
{
	Set response = ""
	Quit:'$IsObject(request) $$$OK
	Quit:'request.%IsA("Contrast.BP.InspectionRequest") $$$OK
	Set task = ##class(EnsLib.Workflow.TaskRequest).%New()
	Set task.%Subject = request.subject, task.%Message = request.message, task.%Actions = ..#ACTIONS
	Set sc = ..SendRequestAsync(..#TARGET, task, 1, ..#KEY)
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "inspection_task_unsent", "The inspection task of "_request.decisionIssueId_" was not sent to "_..#TARGET_" (error "_$System.Status.GetErrorCodes(sc)_").", "", request.workspaceId, request.generation)
		Quit sc
	}
	Do ##class(Contrast.Log).Write("info", "inspection_task_sent", "The inspection task of "_request.decisionIssueId_" was sent to "_..#TARGET_".", "", request.workspaceId, request.generation)
	Quit $$$OK
}

/// The task's answer, <code>Done</code> or <code>Withdrawn</code>, with the workflow user the product recorded, is
/// recorded by <code>InspectionAnswered</code>; a task ended with no action records nothing.
Method OnResponse(request As Contrast.BP.InspectionRequest, ByRef response As %Library.Persistent, callrequest As %Library.Persistent, callresponse As %Library.Persistent, pCompletionKey As %String) As %Status
{
	Quit:pCompletionKey'=..#KEY $$$OK
	Set (action, userName, taskId) = ""
	If $IsObject(callresponse) && callresponse.%IsA("EnsLib.Workflow.TaskResponse") {
		Set action = callresponse.%Action, userName = callresponse.%UserName, taskId = callresponse.%Id()
	}
	Do ##class(Contrast.Log).Write("info", "inspection_task_answered", "The inspection task of "_request.decisionIssueId_" was answered "_$Select(action '= "": action_$Select(userName '= "": " by "_userName, 1: ""), 1: "with no action")_".", "", request.workspaceId, request.generation)
	If '$ListFind($ListFromString(..#ACTIONS), action) Quit $$$OK
	Do ..Ask(request, action, userName, taskId)
	Quit $$$OK
}

/// Calls <code>Contrast.Weather.Callbacks.InspectionAnswered</code> for the request's decision and returns its answer:
/// <code>go</code> or <code>stop</code>. A <code>retry</code> is called again after a second, ten calls at most; after
/// the last, one <code>error</code> line (event <code>callback_gave_up</code>) and <code>retry</code>.
ClassMethod Ask(request As Contrast.BP.InspectionRequest, action As %String, userName As %String, taskId As %String) As %String
{
	Set answer = "retry"
	For try = 1:1:..#TRIES {
		Try {
			Set answer = ##class(Contrast.Weather.Callbacks).InspectionAnswered(request.issueUid, action, userName, taskId)
		} Catch ex {
			Set answer = "retry"
		}
		Quit:answer'="retry"
		Hang:try<..#TRIES 1
	}
	If answer = "retry" {
		Do ##class(Contrast.Log).Write("error", "callback_gave_up", "InspectionAnswered for the inspection task of "_request.decisionIssueId_" answered retry "_..#TRIES_" times", "", request.workspaceId, request.generation)
	}
	Quit answer
}

}
