/// The hand-off that starts packing on the product's side: it answers the packing task's open task
/// <code>Started</code>, as the packer <code>contrast_packer</code>, and records the start with the packing process's
/// own call, so a start is never left unrecorded when the process gives up.
/// <p>A task that no longer exists is never taken for a start: when no task has the subject and the creation has ended,
/// the row fails, so the operator's list shows it. No lock and no transaction is held during a product call.</p>
/// <p>No call to answer the task is begun once the start is past its deadline (<method>StartLate</method> of
/// <class>Contrast.Release</class>): the attempt fails with that deadline's error and the task is left open, so the
/// packing task can be started again. A call begun before the deadline ends as the product answers it.</p>
Class Contrast.Handoff.PackingTaskStart [ Abstract ]
{

/// The workflow user the task is answered as.
Parameter PACKER = "contrast_packer";

/// Runs the hand-off <var>handoff</var>, whose object is a packing task. Answers <code>done</code> with
/// <var>productRef</var> the task's id once the packing task is started: already, or once its task, open or already
/// answered <code>Started</code>, has its start recorded (<method>Recorded</method>);
/// <code>not_yet</code> while no task has the subject and its creation is in flight or will still run, or while that
/// record waits for the workspace lock;
/// <code>cancelled</code> for a generation that has ended or a packing task cancelled meanwhile; otherwise
/// <code>failed</code> with <var>message</var>, also when the task is open but the start is past its deadline.
ClassMethod Run(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String
{
	Set productRef = "", message = ""
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set ws = handoff.workspaceId, generation = handoff.generation, id = handoff.objectId
	Set task = ##class(Contrast.Data.PackingTask).KeyIdxOpen(ws, id, 0)
	If '$IsObject(task) {
		Set message = "no packing task "_id
		Quit "failed"
	}
	If task.state = "started" {
		Set productRef = task.workflowTaskId
		Quit "done"
	}
	If task.state = "cancelled" {
		Set message = "packing task cancelled"
		Quit "cancelled"
	}
	Set open = ##class(Contrast.Product.Workflow).FindOpenTask(task.subject)
	If open '= "" {
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		If ##class(Contrast.Release).StartLate(handoff) {
			Set message = ##class(Contrast.Release).StartLateError()
			Quit "failed"
		}
		Set sc = ##class(Contrast.Product.Workflow).Complete(open, "Started", ..#PACKER)
		If $$$ISERR(sc) {
			Set message = $Extract("task "_open_" was not started: "_$System.Status.GetOneErrorText(sc), 1, 500)
			Quit "failed"
		}
		Quit ..Recorded(handoff, open, .productRef, .message)
	}
	Set any = ##class(Contrast.Handoff.PackingTaskCreate).TaskOf(task)
	If any '= "" {
		Set action = ##class(Contrast.Product.Workflow).Action(any)
		If action = "Started" Quit ..Recorded(handoff, any, .productRef, .message)
		Set message = "task "_any_" was "_$Select(action '= "": "answered "_action, 1: "ended with no action")
		Quit "failed"
	}
	If ##class(Contrast.Handoff.PackingTaskCreate).InFlight(ws, generation, id) Quit "not_yet"
	Set row = ##class(Contrast.Handoff.PackingTaskCreate).CreateRow(ws, generation, id)
	If $IsObject(row) && ((row.state = "queued") || (row.state = "running")) Quit "not_yet"
	Set message = "no task has the subject "_ws_"/"_id
	Quit "failed"
}

/// Once the product's task <var>taskId</var> reads Started: the start recorded with the packing process's own call,
/// <method>PackingStarted</method> of <class>Contrast.Release</class>, which writes nothing when the process recorded it
/// first. So the row is delivered only once the packing task is started and the start's operation has ended, also
/// when the process gave up its call. Answers <code>done</code> with <var>productRef</var> the task's id;
/// <code>not_yet</code> while the call asks to be made again; <code>cancelled</code> when it refuses the start.
ClassMethod Recorded(handoff As Contrast.Data.Handoff, taskId As %String, Output productRef As %String, Output message As %String) As %String [ Private ]
{
	Set productRef = "", message = ""
	Set answer = ##class(Contrast.Release).PackingStarted(handoff.workspaceId, handoff.generation, handoff.objectId, taskId)
	If answer = "go" {
		Set productRef = taskId
		Quit "done"
	}
	If answer = "retry" Quit "not_yet"
	Set message = "task "_taskId_" reads Started but the start was refused: the packing task was cancelled or its generation ended"
	Quit "cancelled"
}

}
