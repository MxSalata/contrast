/// The workflow task routes of <code>/contrast/api/v1</code>: <code>GET /tasks</code>, the workflow tasks Supply Chain
/// Orchestrator holds for the workspace, and <code>GET /tasks/{taskId}</code>, one of them.
/// <p>A task is the product's own record, an <class>EnsLib.Workflow.TaskResponse</class>, and its number is that
/// record's id. Contrast sends four kinds, each with a subject that says what is asked and ends with a key in square
/// brackets that names the workspace: a decision on a shortage and a decision on a damp spell
/// (<code>&lt;workspaceId&gt;/&lt;decisionIssueId&gt;</code>), the inspection task that follows the choice to inspect
/// (the same key, with the actions <code>Done,Withdrawn</code>), and the packing task of a release
/// (<code>Contrast packing &lt;workspaceId&gt;/&lt;packingTaskId&gt;</code>). One statement narrows the product's
/// tasks to the subjects whose key starts with one of the workspace's two prefixes; each key is then compared exactly
/// here, since the column's collation ignores case, and each task is kept only when Contrast's own row of that
/// workspace in its current generation names it: the decision issue or the packing task, whose stored task number is
/// this task's when it has one. Any other task is left out, so a task of another workspace answers as one that does
/// not exist. Every task is opened with no lock, so a task the product or the hand-off worker holds is read at once as
/// it stands.</p>
/// <p>A task's state is the product's own <code>%Status</code>. A task is open until the product marks it complete or
/// its status reads <code>Completed</code> or <code>Discarded</code>. The inspection task is sent to a role of its
/// own, <code>ContrastInspectors</code>, by a process that waits for its answer, so it is answered on its task page
/// (<code>POST /tasks/{taskId}/inspected</code>) or in the product's own Workflow inbox; it is read only on the demo
/// and outside the base workspace, as a humidity decision is. An inspection task an earlier version sent to
/// <code>ContrastInspection</code> was sent with no reply wanted, which the product's engine cannot complete, so it
/// stays read only.</p>
/// <p>Both reads take no lock and write nothing. They are workspace data, so they answer <code>private, no-cache</code>
/// with the entity tag of their answer (the workspace's plan and revision and a digest of the rest), and
/// <code>304</code> with no body when <code>If-None-Match</code> holds it: a task the product answers changes the
/// digest although it moves neither the plan nor the revision.</p>
Class Contrast.API.Tasks [ Abstract ]
{

/// How long a task the product has completed stays in <code>recent</code>, in hours.
Parameter RECENTHOURS = 24;

/// The most tasks <code>recent</code> holds.
Parameter RECENTMAX = 20;

/// What a packing task's key starts with, before the workspace's id.
Parameter PACKINGPREFIX = "Contrast packing ";

/// The order of the kinds in the list of open tasks: a decision on a shortage blocks orders due now, packing is the next
/// step on the floor, and nobody waits on an inspection.
Parameter KINDS = "shortage_decision,humidity_decision,packing,inspection";

/// <code>GET /tasks</code>: <code>{items, recent, context}</code>, <code>items</code> every open task of the workspace,
/// decisions on shortages first, then decisions on damp spells, packing and inspections, each kind the longest waiting
/// first; <code>recent</code> the tasks the product completed in the last <parameter>RECENTHOURS</parameter> hours,
/// the newest first, at most <parameter>RECENTMAX</parameter>. Its only query parameter is <code>scenario</code>.
ClassMethod listTasks() As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	Set sc = ..Collect(context, .items, .recent)
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "server_error", "the workflow tasks could not be read: "_$System.Status.GetErrorCodes(sc))
		Quit ##class(Contrast.API.Errors).Send("server_error")
	}
	Set answer = {}
	Do answer.%Set("items", items), answer.%Set("recent", recent), answer.%Set("context", context)
	Quit ..Data(answer)
}

/// <code>GET /tasks/{taskId}</code>: <code>{task, context}</code>, one task of the workspace, open or not.
/// <code>404 not_found</code> for a number that names no task, a task that is not this workspace's, and a number that
/// is not one, all with the same sentence.
ClassMethod getTask(taskId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	Set task = "", failed = 0
	If $Match(taskId, "[1-9][0-9]{0,17}") {
		Try {
			Set task = ..Task(context, taskId)
		} Catch ex {
			Do ##class(Contrast.Log).Write("error", "server_error", "workflow task "_taskId_" could not be read: "_ex.Name_" at "_ex.Location)
			Set failed = 1
		}
	}
	If failed Quit ##class(Contrast.API.Errors).Send("server_error")
	If '$IsObject(task) Quit ##class(Contrast.API.Errors).Send("not_found", , "There is no workflow task by that number in this workspace.")
	Set answer = {}
	Do answer.%Set("task", task), answer.%Set("context", context)
	Quit ..Data(answer)
}

/// The tasks of the workspace of <var>context</var>: <var>items</var> the open ones and <var>recent</var> those
/// completed in the last <parameter>RECENTHOURS</parameter> hours, each in the order <method>listTasks</method> gives.
ClassMethod Collect(context As %DynamicObject, Output items As %DynamicArray, Output recent As %DynamicArray) As %Status
{
	Set items = [], recent = [], sc = $$$OK
	Try {
		Set workspaceId = context.workspaceId
		// The key ends the subject in square brackets, and a subject with none is its own key. %STARTSWITH and the
		// contains operator take their text as it is, so a workspace id is never read as a pattern.
		Set sql = "SELECT ID FROM EnsLib_Workflow.TaskResponse WHERE %Subject [ ? OR %Subject [ ? OR %Subject %STARTSWITH ? OR %Subject %STARTSWITH ? ORDER BY ID"
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, "["_workspaceId_"/", "["_..#PACKINGPREFIX_workspaceId_"/", workspaceId_"/", ..#PACKINGPREFIX_workspaceId_"/")
		If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message))
		// The cutoff in seconds, so any number of hours works, not only whole days.
		Set now = $ZTimeStamp, seconds = ($Piece(now, ",") * 86400) + ($Piece(now, ",", 2) \ 1) - (..#RECENTHOURS * 3600)
		Set cutoff = $ZDateTime((seconds \ 86400)_","_(seconds # 86400), 3, 1, 0)
		While rs.%Next(.sc) {
			Set task = ..Task(context, rs.%GetData(1))
			If '$IsObject(task) Continue
			If task.open {
				Set rank = $ListFind($ListFromString(..#KINDS), task.kind)
				Set open(rank, task.createdAt, +task.taskId) = task
			} ElseIf (task.completedAt '= "") && ($Translate(task.completedAt, "TZ", " ") ] cutoff) {
				Set done(task.completedAt, +task.taskId) = task
			}
		}
		$$$ThrowOnError(sc)
		Set rank = ""
		For {
			Set rank = $Order(open(rank))
			Quit:rank=""
			Set at = ""
			For {
				Set at = $Order(open(rank, at))
				Quit:at=""
				Set id = ""
				For {
					Set id = $Order(open(rank, at, id), 1, task)
					Quit:id=""
					Do items.%Push(task)
				}
			}
		}
		Set at = ""
		For {
			Set at = $Order(done(at), -1)
			Quit:(at="")||(recent.%Size()>=..#RECENTMAX)
			Set id = ""
			For {
				Set id = $Order(done(at, id), -1, task)
				Quit:(id="")||(recent.%Size()>=..#RECENTMAX)
				Do recent.%Push(task)
			}
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Task <var>taskId</var> as the routes answer it, or "" when it is not a task of the workspace of <var>context</var>
/// in its current generation: no such task, a key that is not exactly one of the workspace's, no row of ours that
/// names it, or a role or kind that does not match that row.
ClassMethod Task(context As %DynamicObject, taskId As %String) As %DynamicObject
{
	Set record = ##class(EnsLib.Workflow.TaskResponse).%OpenId(taskId, 0)
	If '$IsObject(record) Quit ""
	Set workspaceId = context.workspaceId, generation = context.generation
	Set subject = record.%Subject, key = ##class(Contrast.Product.Workflow).KeyOf(subject)
	Set packing = ..#PACKINGPREFIX_workspaceId_"/", decision = workspaceId_"/"
	If $Extract(key, 1, $Length(packing)) = packing {
		Set kind = "packing", ownId = $Extract(key, $Length(packing) + 1, *)
	} ElseIf $Extract(key, 1, $Length(decision)) = decision {
		Set kind = "decision", ownId = $Extract(key, $Length(decision) + 1, *)
	} Else {
		Quit ""
	}
	If (ownId = "") || (ownId [ "/") Quit ""
	Set role = ##class(Contrast.Product.Workflow).RoleOf(record), actions = record.%Actions
	Set task = {"taskId": (taskId _ "")}

	If kind = "packing" {
		Set row = ##class(Contrast.Data.PackingTask).KeyIdxOpen(workspaceId, ownId, 0)
		If '$IsObject(row) || (row.generation '= generation) || (role '= "ContrastPacking") Quit ""
		If (row.workflowTaskId '= "") && (row.workflowTaskId '= taskId) Quit ""
		Set release = ##class(Contrast.Data.Release).KeyIdxOpen(workspaceId, row.releaseId, 0)
		Do task.%Set("kind", "packing")
		Do task.%Set("title", ..PackingTitle(row.releaseId, release))
		Set belongsTo = {"type": "release", "releaseId": (row.releaseId), "packingTaskId": (row.id)}
		Set choices = "", readOnly = context.readOnly
	} Else {
		Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(workspaceId, ownId, 0)
		If '$IsObject(row) || (row.generation '= generation) Quit ""
		If ##class(Contrast.Product.Workflow).IsInspection(actions) {
			If (row.subjectKind '= "humidity") || ((role '= "ContrastInspectors") && (role '= "ContrastInspection")) Quit ""
			Set kind = "inspection"
		} Else {
			If (row.workflowTaskId '= "") && (row.workflowTaskId '= taskId) Quit ""
			Set kind = $Case(row.subjectKind_" "_role, "shortage ContrastDecisions": "shortage_decision", "humidity ContrastInspection": "humidity_decision", : "")
			If kind = "" Quit ""
		}
		Do task.%Set("kind", kind)
		If kind = "shortage_decision" {
			Do task.%Set("title", ..ShortageTitle(workspaceId, row.episodeId))
			Set belongsTo = {"type": "decision_issue", "decisionIssueId": (row.id), "episodeId": (row.episodeId)}
			Do belongsTo.%Set("evidenceRevision", row.evidenceRevision, "number")
			Set choices = ..Choices(row.legalOptions, "shortage"), readOnly = context.readOnly
		} Else {
			Do task.%Set("title", ..HumidityTitle(row.episodeId, kind))
			Set belongsTo = {"type": "humidity_decision", "decisionIssueId": (row.id), "episodeId": (row.episodeId)}
			// The humidity decision belongs to the installation: read only on the demo and outside the base workspace, as
			// its own route refuses there, and so does its inspection; an inspection task nobody waits for is read only.
			Set choices = $Select(kind = "humidity_decision": ..Choices(row.legalOptions, "humidity"), 1: "")
			Set readOnly = ((kind = "inspection") && (role '= "ContrastInspectors")) || (workspaceId '= "base") || (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
		}
	}

	Do task.%Set("subject", subject)
	Do task.%Set("message", record.%Message)
	Do task.%Set("role", role)
	Do task.%Set("roleLabel", $Case(role, "ContrastPacking": "Packer", : "Warehouse manager"))
	Set state = record.%Status, complete = record.%TaskStatus.IsComplete
	Set open = 'complete && (state '= "Completed") && (state '= "Discarded")
	Do task.%Set("state", state)
	Do task.%Set("open", open, "boolean")
	Set list = [], items = $ListFromString(actions)
	For i = 1:1:$ListLength(items) {
		If $List(items, i) '= "" Do list.%Push($List(items, i))
	}
	Do task.%Set("actions", list)
	Set answer = $Select(open: "", 1: record.%Action)
	Do task.%Set("answer", answer, $Select(answer = "": "null", 1: "string"))
	Set userName = record.%UserName
	Do task.%Set("userName", userName, $Select(userName = "": "null", 1: "string"))
	Do task.%Set("createdAt", ..Instant(record.%TaskStatus.TimeCreated))
	Set completedAt = $Select(open: "", 1: ..Instant(record.%TaskStatus.TimeCompleted))
	Do task.%Set("completedAt", completedAt, $Select(completedAt = "": "null", 1: "string"))
	Do task.%Set("belongsTo", belongsTo)
	If $IsObject(choices) {
		Do task.%Set("choices", choices)
	} Else {
		Do task.%Set("choices", "", "null")
	}
	Do task.%Set("readOnly", readOnly, "boolean")
	Quit task
}

/// The choices of a decision whose legal letters are <var>legalOptions</var>, in letter order, each
/// <code>{letter, optionId, name}</code>: the options the decision's own route takes, with the names Contrast wrote as
/// the scenarios of the product's analysis, which the product's issue offers by letter. <var>what</var> is
/// <code>shortage</code> or <code>humidity</code>.
ClassMethod Choices(legalOptions As %String, what As %String) As %DynamicArray [ Private ]
{
	Set choices = []
	For letter = "A", "B", "C" {
		If '((","_legalOptions_",") [ (","_letter_",")) Continue
		If what = "shortage" {
			Set optionId = ##class(Contrast.Evidence).OptionOfLetter(letter), name = ##class(Contrast.AI.Proposal).Label(optionId)
		} Else {
			Set optionId = $Case(letter, "A": "inspect", "B": "dismiss", : ""), name = $Case(letter, "A": "Inspect", "B": "Dismiss", : "")
		}
		If optionId = "" Continue
		Do choices.%Push({"letter": (letter), "optionId": (optionId), "name": (name)})
	}
	Quit choices
}

/// "Candy canes short: 3 due now blocked", from the shortage's state in the current plan; "Shortage of PART001" when
/// that state is not there.
ClassMethod ShortageTitle(workspaceId As %String, episodeId As %String) As %String [ Private ]
{
	Set state = ##class(Contrast.Data.ShortageState).KeyIdxOpen(workspaceId, episodeId, 0)
	If '$IsObject(state) Quit "Shortage of "_$Piece(episodeId, "-", 3)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Product WHERE uid = ?", state.partId)
	Set name = $Select(rs.%Next(): rs.%GetData(1), 1: "")
	Set name = $Select(name '= "": ##class(Contrast.Evidence).ShortName(name), 1: state.partId)
	Set dueNow = state.ordersOverdue + state.ordersToday
	Quit $ZConvert($Extract(name), "U")_$Extract(name, 2, *)_" short: "_$Select(dueNow > 0: dueNow_" due now blocked", 1: state.ordersBlocked_" orders blocked")
}

/// "Pack release rel-1-1: 94 orders, 116 baskets", from the release's row.
ClassMethod PackingTitle(releaseId As %String, release) As %String [ Private ]
{
	If '$IsObject(release) Quit "Pack release "_releaseId
	Quit "Pack release "_releaseId_": "_release.orderCount_" "_$Select(release.orderCount = 1: "order", 1: "orders")_", "_release.basketCount_" "_$Select(release.basketCount = 1: "basket", 1: "baskets")
}

/// "Damp spell of 6 hours, peak 91%: inspect or dismiss" for the decision, "Inspect the stock after the damp spell of
/// 6 hours, peak 91%" for the inspection, from the spell's row.
ClassMethod HumidityTitle(episodeId As %String, kind As %String) As %String [ Private ]
{
	Set spell = ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(episodeId, 0)
	Set words = "damp spell"
	If $IsObject(spell) Set words = "damp spell of "_spell.hours_" "_$Select(spell.hours = 1: "hour", 1: "hours")_", peak "_spell.peakPct_"%"
	If kind = "inspection" Quit "Inspect the stock after the "_words
	Quit $ZConvert($Extract(words), "U")_$Extract(words, 2, *)_": inspect or dismiss"
}

/// The instant of a time the product keeps in UTC, <code>YYYY-MM-DD hh:mm:ss[.fff]</code>, as
/// <code>YYYY-MM-DDThh:mm:ssZ</code>; "" for none.
ClassMethod Instant(utc As %String) As %String [ Private ]
{
	If utc = "" Quit ""
	Quit $Translate($Piece(utc, "."), " ", "T")_"Z"
}

/// Writes a read of workspace data: <code>private, no-cache</code> and the entity tag of the answer, then
/// <code>304</code> with no body when the request's <code>If-None-Match</code> holds that tag, else <code>200</code>
/// and the answer.
ClassMethod Data(answer As %DynamicObject) As %Status [ Private ]
{
	Set tag = ##class(Contrast.API.Releases).Tag(answer)
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "private, no-cache")
	Do ##class(Contrast.API.Errors).Put("ETag", tag)
	If ##class(Contrast.API.Health).Matches($Get(%request.CgiEnvs("HTTP_IF_NONE_MATCH")), tag) {
		Set %response.Status = "304 Not Modified"
		Quit $$$OK
	}
	Set %response.Status = "200 OK"
	Write answer.%ToJSON()
	Quit $$$OK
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
