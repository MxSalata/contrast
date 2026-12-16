/// The route that answers an inspection task on its task page: <code>POST /tasks/{taskId}/inspected</code>, the button
/// <b>Mark inspected</b>.
/// <p>An inspection task follows a damp spell decided with <code>inspect</code>. Its process,
/// <class>Contrast.BP.InspectionProcess</class>, sent it to the workflow role <code>ContrastInspectors</code> and
/// waits for its answer, so the route completes it in the product with <code>Done</code>, assigned first to the
/// workflow user <code>contrast_sam</code>, as a person who accepts it in the product's Workflow inbox and presses
/// <b>Done</b> does. The process then records the answer: an <code>inspection_answered</code> audit row and the time on
/// the humidity decision. The task belongs to the installation, as the humidity decision does: refused on the demo and
/// outside the base workspace.</p>
/// <p>The route needs an idempotency key and takes no body, or <code>{}</code>. It answers <code>200</code> with
/// <code>{task, context}</code>, the task read again once the product holds the answer; the same request sent again
/// with the same key gets that answer back. <code>404 not_found</code> for a number that names no inspection task of
/// the workspace; <code>409 invalid_state</code> for one that is already answered or that nobody waits for (one an
/// earlier version sent); <code>502 product_call_failed</code> when the product does not record the answer.</p>
Class Contrast.API.Inspection [ Abstract ]
{

/// The workflow user the page answers the task as.
Parameter ANSWERER = "contrast_sam";

/// The action the page answers the task with.
Parameter ACTION = "Done";

/// <code>POST /tasks/{taskId}/inspected</code>: marks the inspection task <var>taskId</var> done in the product.
ClassMethod markInspected(taskId As %String) As %Status
{
	// On the demo the inspection belongs to the installation: refused before anything is read, and never stored.
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1" {
		Quit ##class(Contrast.API.Errors).Send("read_only", , "Read only on the demo: this task belongs to the installation, not to your demo session.")
	}
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body, 0) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	If ws.workspaceId '= "base" Quit ##class(Contrast.API.Errors).Send("not_found", , ..#NOTFOUND)
	Set iter = body.%GetIterator()
	If iter.%GetNext(.name) Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": (name), "reason": "unknown"}, "This route takes no body.")
	If '##class(Contrast.Workspace).Replay() Quit $$$OK
	If '##class(Contrast.Workspace).Guard("production", ws, 1) Quit $$$OK
	Set workspaceId = ws.workspaceId
	If '##class(Contrast.Workspace).Lock(workspaceId, .generation) Quit ##class(Contrast.API.Errors).Send("workspace_busy")
	Set level = $TLevel, answer = "", refusal = ""
	Try {
		Set answer = ..UnderLock(ws, generation, taskId, .refusal)
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "server_error", "the inspected route raised "_ex.Name_" at "_ex.Location)
		Set answer = "", refusal = {"code": "server_error"}
	}
	While $TLevel > level { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(workspaceId)
	If $IsObject(refusal) Quit ##class(Contrast.API.Errors).Send(refusal.code, refusal.details, refusal.message)
	If '$IsObject(answer) Quit $$$OK
	Set %response.Status = "200 OK"
	Write answer.%ToJSON()
	Quit $$$OK
}

/// The sentence of a number that names no inspection task of the workspace.
Parameter NOTFOUND = "There is no inspection task by that number in this workspace.";

/// The work of the route under the workspace's lock: the stored answer of the key again, the task, its answer in the
/// product, the task read again and stored for the key. Returns <code>{task, context}</code>, or "" with
/// <var>refusal</var> <code>{code, details, message}</code> (or "" when <method>Contrast.Workspace.Replay</method> answered).
ClassMethod UnderLock(ws As %DynamicObject, generation As %Integer, taskId As %String, Output refusal As %DynamicObject) As %DynamicObject [ Private ]
{
	Set refusal = ""
	// A double click: the first request has finished while this one waited for the lock.
	If '##class(Contrast.Workspace).Replay() Quit ""
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Set refusal = {"code": "not_ready", "details": {"failedChecks": ["plan"]}} Quit ""
	If generation '= ws.generation Set refusal = {"code": "generation_ended", "details": {"currentGeneration": (generation)}} Quit ""
	Set task = $Select($Match(taskId, "[1-9][0-9]{0,17}"): ##class(Contrast.API.Tasks).Task(context, taskId), 1: "")
	If '$IsObject(task) || (task.kind '= "inspection") Set refusal = {"code": "not_found", "message": (..#NOTFOUND)} Quit ""
	If 'task.open Set refusal = {"code": "invalid_state", "message": ("Task "_taskId_" is already answered"_$Select(task.answer '= "": " "_task.answer, 1: "")_" in Supply Chain Orchestrator.")} Quit ""
	If task.readOnly || '##class(Contrast.Product.Workflow).Awaited(taskId) {
		Set refusal = {"code": "invalid_state", "message": ("Task "_taskId_" cannot be answered from Contrast: nothing waits for its answer.")}
		Quit ""
	}
	Set sc = ##class(Contrast.Product.Workflow).Complete(taskId, ..#ACTION, ..#ANSWERER)
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("warn", "inspection_not_marked", "inspection task "_taskId_" was not marked "_..#ACTION_": "_$Extract($System.Status.GetOneErrorText(sc), 1, 200))
		Set refusal = {"code": "product_call_failed", "message": "Supply Chain Orchestrator did not record the inspection; try again."}
		Quit ""
	}
	Set answer = {}
	Do answer.%Set("task", ##class(Contrast.API.Tasks).Task(context, taskId)), answer.%Set("context", context)
	$$$ThrowOnError(##class(Contrast.Workspace).Remember(200, answer))
	Quit answer
}

/// Whether every query parameter of the request is one of <var>names</var> (comma separated) and none is given
/// twice. Otherwise it has answered <code>400 bad_request</code> naming the first parameter that is not.
ClassMethod OnlyParameters(names As %String) As %Boolean [ Private ]
{
	Set name = ""
	For {
		Set name = $Order(%request.Data(name))
		If name = "" Quit
		If '$ListFind($ListFromString(names), name) Quit
		If $Order(%request.Data(name, 1)) '= "" Quit
	}
	If name = "" Quit 1
	Do ##class(Contrast.API.Errors).Send("bad_request", {"field": (name), "reason": ($Select($ListFind($ListFromString(names), name): "malformed", 1: "unknown"))})
	Quit 0
}

}
