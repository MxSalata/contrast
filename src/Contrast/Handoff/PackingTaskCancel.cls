/// The hand-off that withdraws a cancelled packing task's task from the product's worklist.
/// <p>A creation in flight is waited for, so a task that arrives late is withdrawn too. A task its process still waits
/// on is answered <code>Withdrawn</code>, so the process ends with nothing recorded; one nobody waits on is cancelled
/// in the worklist. No lock and no transaction is held during a product call.</p>
Class Contrast.Handoff.PackingTaskCancel [ Abstract ]
{

/// The workflow user the task is answered as.
Parameter PACKER = "contrast_packer";

/// Runs the hand-off <var>handoff</var>, whose object is a packing task. Answers <code>done</code> with
/// <var>productRef</var> the task's id once the task is withdrawn or was answered, or "" when no task has the subject
/// and none will come; <code>not_yet</code> while the creation is in flight or will still run; <code>cancelled</code>
/// when its workspace is gone or neither active nor expired (an ended generation alone does not stop a cancel, so a
/// task is still withdrawn after a reset or an expiry); <code>failed</code> with <var>message</var> when the product
/// refuses.
ClassMethod Run(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String
{
	Set productRef = "", message = ""
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set ws = handoff.workspaceId, generation = handoff.generation, id = handoff.objectId
	If ##class(Contrast.Handoff.PackingTaskCreate).InFlight(ws, generation, id) Quit "not_yet"
	Set task = ##class(Contrast.Data.PackingTask).KeyIdxOpen(ws, id, 0)
	If '$IsObject(task) {
		Set message = "no packing task "_id
		Quit "failed"
	}
	Set open = ##class(Contrast.Product.Workflow).FindOpenTask(task.subject)
	If open '= "" {
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		If ##class(Contrast.Product.Workflow).Awaited(open) {
			Set sc = ##class(Contrast.Product.Workflow).Complete(open, "Withdrawn", ..#PACKER)
		} Else {
			Set sc = ##class(Contrast.Product.Workflow).Cancel(open)
		}
		If $$$ISERR(sc) {
			Set message = $Extract("task "_open_" was not withdrawn: "_$System.Status.GetOneErrorText(sc), 1, 500)
			Quit "failed"
		}
		Set productRef = open
		Quit "done"
	}
	Set any = ##class(Contrast.Handoff.PackingTaskCreate).TaskOf(task)
	If any '= "" {
		Set productRef = any
		Quit "done"
	}
	Set row = ##class(Contrast.Handoff.PackingTaskCreate).CreateRow(ws, generation, id)
	If $IsObject(row) && ((row.state = "queued") || (row.state = "running")) Quit "not_yet"
	Quit "done"
}

}
