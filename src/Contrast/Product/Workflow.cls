/// The workflow tasks Contrast sends through the product's production: finding a task by its subject, reading its
/// state and its answer, assigning a task to the workflow user who answers it, completing a packing or an inspection
/// task, telling whether a task's process still waits on it, withdrawing a task and ending a decision task.
/// <p>A task id is the id of the task's <class>EnsLib.Workflow.TaskResponse</class>, the id the product's issue names
/// as its <code>workflowId</code>. A task's subject is what the product's worklist shows a person: a sentence that says
/// what the task asks, then the task's key in square brackets (<method>Subject</method>), such as
/// <code>Candy canes short: decide what to do [base/di-1-PART001-1-r1]</code>. A packing task's key is
/// <code>Contrast packing &lt;workspaceId&gt;/&lt;packingTaskId&gt;</code> and a decision or inspection task's key is
/// <code>&lt;workspaceId&gt;/&lt;decisionIssueId&gt;</code>, so a task is always found by its exact key
/// (<method>KeyOf</method>), and by its kind, before anything creates, completes or withdraws one. A subject with no
/// brackets is its own key.</p>
/// <p>A planner's choice reaches the product only through the product's own call that records it, never by completing
/// the decision task here: completing it directly leaves the product's issue in workflow. So <method>Complete</method>
/// completes packing and inspection tasks only, and <method>EndTask</method> is the one place that completes a decision
/// task, to end one whose issue the product has already closed. <method>Assign</method> gives a decision task to the
/// workflow user Contrast answers for just before the product's own call completes it, so the product records who
/// answered.</p>
/// <p>Each method writes one <code>info</code> line, event <code>workflow_call</code>: the method, the task id,
/// <code>ok</code> or <code>error</code>, and the caller's transaction level. <method>TaskState</method>, which every
/// read of a release makes, and <method>ActionRead</method>, which the product's record makes, write theirs at
/// <code>debug</code>.</p>
Class Contrast.Product.Workflow [ Abstract ]
{

/// The workflow role of packing tasks, which <method>Complete</method> completes.
Parameter PACKINGROLE = "ContrastPacking";

/// The workflow role of inspection tasks, the role of their own that a person can answer in the product's Workflow
/// inbox. <method>Complete</method> completes them too.
Parameter INSPECTORSROLE = "ContrastInspectors";

/// The workflow role of the damp spell's decision tasks, which held the inspection tasks too before they had a role of
/// their own: an inspection task found there is still an inspection task.
Parameter DAMPROLE = "ContrastInspection";

/// The longest subject the product keeps.
Parameter MAXSUBJECT = 255;

/// A task's subject as the product's worklist shows it: <var>sentence</var>, which says in plain words what the task
/// asks, then <var>key</var> in square brackets, by which the task is found. The sentence is cut, never the key, to
/// keep the subject within <parameter>MAXSUBJECT</parameter> characters; with no sentence the subject is the key.
ClassMethod Subject(sentence As %String, key As %String) As %String
{
	If sentence = "" Quit key
	Set room = ..#MAXSUBJECT - $Length(key) - 3
	If room < 1 Quit key
	Quit $Extract(sentence, 1, room) _ " [" _ key _ "]"
}

/// The key of a task whose subject is <var>subject</var>: what stands in the square brackets that end the subject,
/// or the whole subject when it does not end with them.
ClassMethod KeyOf(subject As %String) As %String
{
	If $Extract(subject, *) '= "]" Quit subject
	Set open = 0
	For {
		Set next = $Find(subject, " [", open)
		Quit:'next
		Set open = next
	}
	If 'open Quit subject
	Quit $Extract(subject, open, * - 1)
}

/// Returns the id of the task whose key is exactly <var>subject</var>, or <code>""</code> when there is none. Only
/// open tasks are found unless <var>anyState</var> is 1, when a task is found whatever its state: open, answered or
/// withdrawn. A decision task and an inspection task share one key, so the call names the kind it wants in
/// <var>kind</var>:
/// <ul><li><code>""</code>: any task with the subject but an inspection task, as the packing calls ask;</li>
/// <li><code>"decision"</code>: a decision task, in role <code>ContrastDecisions</code> (a shortage) or
/// <code>ContrastInspection</code> (a damp spell), never the inspection task;</li>
/// <li><code>"inspection"</code>: the inspection task only, in role <code>ContrastInspectors</code> (or
/// <code>ContrastInspection</code>, where an earlier version sent it).</li></ul>
/// An inspection task is told by its actions, exactly <code>Done</code> and <code>Withdrawn</code>, which no packing
/// or decision task offers. With two tasks that match, the newer one is returned. A key that only holds
/// <var>subject</var>, with more before or after it, never matches. Any other <var>kind</var>, and an SQL error, is
/// thrown as a <class>%Exception.StatusException</class>.
ClassMethod FindOpenTask(subject As %String, kind As %String = "", anyState As %Boolean = 0) As %String
{
	Set found = "", result = "error"
	Try {
		If '$ListFind($ListBuild("", "decision", "inspection"), kind) {
			$$$ThrowStatus($$$ERROR($$$GeneralError, "unknown task kind: " _ kind))
		}
		If subject = "" {
			Set result = "ok"
			Quit
		}
		// The query narrows the rows to the subjects that are the key or hold it in brackets, and each subject's key is
		// compared exactly here, since the column's collation ignores case.
		Set sql = "SELECT ID, %Subject AS Subject, %Actions AS Actions FROM EnsLib_Workflow.TaskResponse WHERE (%Subject = ? OR %Subject [ ?)"
		Set:'anyState sql = sql _ " AND TaskStatus_IsComplete = 0"
		Set statement = ##class(%SQL.Statement).%New()
		$$$ThrowOnError(statement.%Prepare(sql _ " ORDER BY ID DESC"))
		Set rs = statement.%Execute(subject, "[" _ subject _ "]")
		If rs.%SQLCODE < 0 {
			Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		}
		While rs.%Next(.sc) {
			If (..KeyOf(rs.Subject) = subject) && ..IsKind(rs.ID, rs.Actions, kind) {
				Set found = rs.ID
				Quit
			}
		}
		$$$ThrowOnError(sc)
		Set result = "ok"
	} Catch ex {
		Do ..Note("FindOpenTask", subject, "error")
		Throw ##class(%Exception.StatusException).CreateFromStatus(ex.AsStatus())
	}
	Do ..Note("FindOpenTask", $Select(found '= "": found, 1: "none"), result)
	Quit found
}

/// The action task <var>taskId</var> was answered with, such as <code>Started</code> or a decision's letter; ""
/// while the task is open, for a task ended or withdrawn with no action, and for a task that does not exist.
ClassMethod Action(taskId As %String) As %String
{
	Set action = "", result = "error"
	Try {
		Set task = ..OpenTask(taskId, .sc)
		Quit:$$$ISERR(sc)
		Set:task.%TaskStatus.IsComplete action = task.%Action
		Set result = "ok"
	} Catch ex {
		Set action = ""
	}
	Do ..Note("Action", taskId, result)
	Quit action
}

/// The action task <var>taskId</var> was answered with, as <method>Action</method> gives it, for a reader that only
/// shows it: the task is opened with no lock, so a task another process holds is read at once as it stands and never
/// held up. <method>Action</method>, which opens it for change, stays the worker's.
ClassMethod ActionRead(taskId As %String) As %String
{
	Set action = "", result = "error"
	Try {
		Set task = $Select(taskId '= "": ##class(EnsLib.Workflow.TaskResponse).%OpenId(taskId, 0), 1: "")
		Quit:'$IsObject(task)
		Set:task.%TaskStatus.IsComplete action = task.%Action
		Set result = "ok"
	} Catch ex {
		Set action = ""
	}
	Do ..Note("ActionRead", taskId, result, "debug")
	Quit action
}

/// The state of task <var>taskId</var> as the product's worklist shows it: its own status, such as
/// <code>Unassigned</code>, <code>Assigned</code> or <code>Completed</code>; <var>role</var> is the workflow role that
/// holds it and <var>subject</var> the key of its subject. All three are "" for a task that does not exist or cannot be read. It
/// only reads the task, and opens it with no lock, so a task another process holds (the worker answering it, the
/// product's own engine, a user acting on it in the worklist) is read at once as it stands and never held up.
ClassMethod TaskState(taskId As %String, Output role As %String, Output subject As %String) As %String
{
	Set state = "", role = "", subject = "", result = "error"
	Try {
		Set task = $Select(taskId '= "": ##class(EnsLib.Workflow.TaskResponse).%OpenId(taskId, 0), 1: "")
		Quit:'$IsObject(task)
		Set state = task.%Status, role = ..RoleOf(task), subject = ..KeyOf(task.%Subject)
		Set result = "ok"
	} Catch ex {
		Set state = "", role = "", subject = ""
	}
	Do ..Note("TaskState", taskId, result, "debug")
	Quit state
}

/// Completes the open packing or inspection task <var>taskId</var> with <var>action</var> (one of the task's own
/// actions, such as <code>Started</code> or <code>Done</code>), assigned first to the workflow user <var>userName</var>
/// when one is given, so the task records who acted. The process that sent the task resumes with the action at once.
/// Refused with an error status, and nothing changed, for a task that is missing, already complete, neither a packing
/// task nor an inspection task in role <parameter>INSPECTORSROLE</parameter>, or for an action the task does not offer.
ClassMethod Complete(taskId As %String, action As %String, userName As %String) As %Status
{
	Set sc = $$$OK
	Try {
		Set task = ..OpenTask(taskId, .sc)
		Quit:$$$ISERR(sc)
		If task.%TaskStatus.IsComplete {
			Set sc = $$$ERROR($$$GeneralError, "Workflow task " _ taskId _ " is already complete.")
			Quit
		}
		Set role = ..RoleOf(task)
		If (role '= ..#PACKINGROLE) && '((role = ..#INSPECTORSROLE) && ..IsInspection(task.%Actions)) {
			Set sc = $$$ERROR($$$GeneralError, "Workflow task " _ taskId _ " is neither a packing task nor an inspection task, so it is not completed here.")
			Quit
		}
		If (action = "") || '$ListFind($ListFromString(task.%Actions), action) {
			Set sc = $$$ERROR($$$GeneralError, "Workflow task " _ taskId _ " does not offer the action " _ action _ ".")
			Quit
		}
		If userName '= "" {
			Set sc = task.AssignTask(userName)
			Quit:$$$ISERR(sc)
			Set task = ..OpenTask(taskId, .sc)
			Quit:$$$ISERR(sc)
		}
		Set sc = ##class(EnsLib.Workflow.Engine).CompleteTask(task, action)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Note("Complete", taskId, $Select($$$ISOK(sc): "ok", 1: "error"))
	Quit sc
}

/// Assigns the open task <var>taskId</var> to the workflow user <var>userName</var>, as a person who takes the task in
/// the product's worklist does, and changes nothing else: the product's own call that completes the task then records
/// that user on it. The task is opened with no lock, so none is left behind when this process already holds the task
/// open: a lock kept here would hold up the product's own call, which locks the task to complete it. Refused with an
/// error status for a task that is missing or already complete, or a user the product does not take.
ClassMethod Assign(taskId As %String, userName As %String) As %Status
{
	Set sc = $$$OK
	Try {
		Set task = $Select(taskId '= "": ##class(EnsLib.Workflow.TaskResponse).%OpenId(taskId, 0), 1: "")
		If '$IsObject(task) {
			Set sc = $$$ERROR($$$GeneralError, "Workflow task " _ taskId _ " does not exist.")
			Quit
		}
		If task.%TaskStatus.IsComplete {
			Set sc = $$$ERROR($$$GeneralError, "Workflow task " _ taskId _ " is already complete.")
			Quit
		}
		Set sc = task.AssignTask(userName)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Note("Assign", taskId, $Select($$$ISOK(sc): "ok", 1: "error"))
	Quit sc
}

/// Returns 1 while task <var>taskId</var> is open and the process that sent it still waits for its answer: the task
/// was sent expecting a reply, and that process has not ended. A task nobody waits on, a complete one or a missing
/// one returns 0. A packing task whose process waits is withdrawn by answering it; one nobody waits on is withdrawn
/// with <method>Cancel</method>.
ClassMethod Awaited(taskId As %String) As %Boolean
{
	Set awaited = 0, result = "ok"
	Try {
		Set task = ..OpenTask(taskId, .sc)
		Quit:$$$ISERR(sc)
		Set status = task.%TaskStatus
		Quit:status.IsComplete
		// The response token names the header of the request that made the task; a request sent with no reply
		// wanted has no return queue.
		Set header = ##class(Ens.MessageHeader).%OpenId($Piece(status.ResponseToken, "|"))
		Quit:'$IsObject(header)
		Quit:header.ReturnQueueName=""
		Set processId = header.BusinessProcessId
		Quit:processId=""
		Set process = ##class(Ens.BusinessProcess).%OpenId(processId)
		Quit:'$IsObject(process)
		Set awaited = ('process.%IsCompleted) && ('process.%IsTerminated)
	} Catch ex {
		Set awaited = 0, result = "error"
	}
	Do ..Note("Awaited", taskId, result)
	Quit awaited
}

/// Withdraws the open task <var>taskId</var> from the worklist and marks it discarded. It sends no answer, so it is for
/// a task no process waits on (see <method>Awaited</method>). An inspection task whose process still waits is answered
/// <code>Withdrawn</code> instead, as the workflow user <var>userName</var>, so that process ends with it. A task
/// already complete is left as it is, and OK is returned; a missing task is an error status.
ClassMethod Cancel(taskId As %String, userName As %String = "contrast_sam") As %Status
{
	Set sc = $$$OK
	Try {
		Set task = ..OpenTask(taskId, .sc)
		Quit:$$$ISERR(sc)
		Quit:task.%TaskStatus.IsComplete
		If (..RoleOf(task) = ..#INSPECTORSROLE) && ..IsInspection(task.%Actions) && ..Awaited(taskId) {
			Set sc = ..Complete(taskId, "Withdrawn", userName)
			Quit
		}
		Set sc = ##class(EnsLib.Workflow.Engine).%CancelRequest(task.%TaskStatus.Request)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Note("Cancel", taskId, $Select($$$ISOK(sc): "ok", 1: "error"))
	Quit sc
}

/// Ends the open task <var>taskId</var> with no action: the process waiting on it resumes with the answer
/// <code>Cancelled</code> and ends without recording a choice. This is the one place Contrast completes a decision
/// task, for a task left open after the product closed its issue. A task already complete is left as it is, and OK is
/// returned; a missing task is an error status.
ClassMethod EndTask(taskId As %String) As %Status
{
	Set sc = $$$OK
	Try {
		Set task = ..OpenTask(taskId, .sc)
		Quit:$$$ISERR(sc)
		Quit:task.%TaskStatus.IsComplete
		Set sc = ##class(EnsLib.Workflow.Engine).CompleteTask(task, "")
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Note("EndTask", taskId, $Select($$$ISOK(sc): "ok", 1: "error"))
	Quit sc
}

/// The task <var>taskId</var>, or "" with <var>sc</var> an error status when it does not exist.
ClassMethod OpenTask(taskId As %String, Output sc As %Status) As EnsLib.Workflow.TaskResponse [ Private ]
{
	Set sc = $$$OK, task = ""
	Set:taskId'="" task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(taskId, 4)
	If '$IsObject(task) {
		Set sc = $$$ERROR($$$GeneralError, "Workflow task " _ taskId _ " does not exist.")
		Quit ""
	}
	Quit task
}

/// The workflow role a task was sent to.
ClassMethod RoleOf(task As EnsLib.Workflow.TaskResponse) As %String
{
	Set role = task.%TaskStatus.Role
	Quit $Select($IsObject(role): role.Name, 1: task.%RoleName)
}

/// Whether task <var>taskId</var>, offering <var>actions</var>, is of <var>kind</var> as <method>FindOpenTask</method>
/// names it. The role is read only for a kind that names one.
ClassMethod IsKind(taskId As %String, actions As %String, kind As %String) As %Boolean [ Private ]
{
	Set inspection = ..IsInspection(actions)
	If kind = "" {
		Quit 'inspection
	}
	If inspection '= (kind = "inspection") {
		Quit 0
	}
	Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(taskId, 0)
	If '$IsObject(task) {
		Quit 0
	}
	Set role = ..RoleOf(task)
	If kind = "decision" {
		Quit (role = "ContrastDecisions") || (role = ..#DAMPROLE)
	}
	Quit (role = ..#INSPECTORSROLE) || (role = ..#DAMPROLE)
}

/// Whether a task offering <var>actions</var> (its <code>%Actions</code>, a comma-separated list) is an inspection
/// task: it offers exactly <code>Done</code> and <code>Withdrawn</code>, in either order.
ClassMethod IsInspection(actions As %String) As %Boolean
{
	Set list = $ListFromString(actions)
	Quit ($ListLength(list) = 2) && ($ListFind(list, "Done") > 0) && ($ListFind(list, "Withdrawn") > 0)
}

/// Writes the one line of a call at <var>level</var>, with the caller's transaction level (<code>tlevel=0</code>
/// outside any transaction).
ClassMethod Note(method As %String, taskId As %String, result As %String, level As %String = "info") [ Private ]
{
	Do ##class(Contrast.Log).Write(level, "workflow_call", method _ " " _ taskId _ " " _ result _ " tlevel=" _ $TLevel)
}

}
