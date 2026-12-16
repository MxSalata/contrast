/// <code>GET /shortages/{episodeId}/product-record</code> of <code>/contrast/api/v1</code>: a shortage's decision issue as
/// Supply Chain Orchestrator holds it, read only. The page shows it beside the three steps the issue takes in the
/// product, so a reader who cannot open the product's own pages (the hosted demo) still sees its issue, its analysis
/// and its decision task change as the planner decides.
/// <p>The issue read comes only from the uid on the decision issue's own row, never from the request, and only the
/// fields this class names are copied from the product's answer (<method>IssueView</method>,
/// <method>AnalysisView</method>); the product's texts are given as stored. The read waits
/// <parameter>READSECONDS</parameter> at most, with no lock of ours held and no transaction open, and the decision task
/// is read with no lock (<method>Contrast.Product.Workflow.TaskState</method>,
/// <method>Contrast.Product.Workflow.ActionRead</method>).</p>
/// <p>The last good read of each decision issue is kept at
/// <code>^Contrast.ProductRecord(workspaceId, generation, decisionIssueId)</code>, and a read within
/// <parameter>REUSESECONDS</parameter> of it is answered from it, so a page that asks again and again sends the product
/// one read in that time. When the product does not answer in time the answer is still a 200, with
/// <code>answered</code> false and the last good read, if there is one. A simulated issue, and an issue the product does
/// not hold yet, make no call.</p>
Class Contrast.API.ProductRecord [ Abstract ]
{

/// The longest the issue read waits for the product's answer, in seconds.
Parameter READSECONDS = 5;

/// For how long, in seconds, the last good read answers a new read without a call to the product.
Parameter REUSESECONDS = 5;

/// The issue's fields copied from the product's answer, under the same names; every other field is left out.
Parameter ISSUEFIELDS = "uid,status,resolutionType,resolutionNote,triggerType,triggerObjectId,impactedObjectType,impactedObjectId,processName,severity,urgency";

/// <code>GET /shortages/{episodeId}/product-record</code> (<code>getProductRecord</code>): the episode's decision issue
/// in the workspace's current generation, the current one unless the query parameter <code>decisionIssueId</code> names
/// another of the same episode and generation, and the product's record of it (<method>Record</method>). A malformed
/// <code>decisionIssueId</code> answers <code>400 bad_request</code>; an unknown episode, a decision issue that is not
/// this episode's in this generation, or an episode with no decision issue, <code>404 not_found</code>.
ClassMethod getProductRecord(episodeId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	If '..OnlyParameters("scenario,decisionIssueId") Quit $$$OK
	Set wanted = $Get(%request.Data("decisionIssueId", 1))
	If $Data(%request.Data("decisionIssueId", 1)) && '$Match(wanted, "di-[0-9]+-PART[0-9]{3}-[0-9]+-r[0-9]+") {
		Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "decisionIssueId", "reason": "malformed"})
	}
	If '$Match(episodeId, "se-[0-9]+-PART[0-9]{3}-[0-9]+") Quit ..NoEpisode()

	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	Set sc = ..Row(ws.workspaceId, ws.generation, episodeId, wanted, .row)
	If $$$ISERR(sc) {
		If ##class(Contrast.Engine).ErrorCode(sc) = "not_found" Quit ..NoEpisode()
		Quit ##class(Contrast.Engine).SendError(sc)
	}
	If '$IsObject(row) Quit ##class(Contrast.API.Errors).Send("not_found", , "This shortage has no decision issue by that name in this workspace.")

	Set record = ..Record(row, $Get(^||Contrast.Request("cid")))
	Set answer = {}
	Do answer.%Set("context", context)
	Set iter = record.%GetIterator()
	While iter.%GetNext(.name, .value, .type) {
		If (type = "null") || (type = "boolean") || (type = "number") {
			Do answer.%Set(name, value, type)
		} Else {
			Do answer.%Set(name, value)
		}
	}
	// Each answer is read now or within the last few seconds: none may be kept by a browser or a cache on the way.
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "no-store")
	Write answer.%ToJSON()
	Quit $$$OK
}

/// Finds the decision issue row the record is of, <var>row</var>: <var>decisionIssueId</var> when it is given, else
/// the episode's current decision issue. The status is the episode read's error (<code>not_found</code> for an
/// episode that is not one of workspace <var>workspaceId</var>'s in <var>generation</var>); with an OK status
/// <var>row</var> is "" when the episode has no decision issue, or the one named is not a shortage's of this episode
/// and generation.
ClassMethod Row(workspaceId As %String, generation As %Integer, episodeId As %String, decisionIssueId As %String, Output row As Contrast.Data.DecisionIssue) As %Status
{
	Set row = ""
	Set sc = ##class(Contrast.Shortage).Read(workspaceId, generation, episodeId, 0, .shortage, .evidence)
	If $$$ISERR(sc) Quit sc
	If decisionIssueId = "" {
		If shortage.%GetTypeOf("decisionIssue") '= "object" Quit $$$OK
		Set decisionIssueId = shortage.decisionIssue.decisionIssueId
	}
	Set found = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(workspaceId, decisionIssueId, 0)
	If '$IsObject(found) Quit $$$OK
	If (found.generation '= generation) || (found.episodeId '= episodeId) || (found.subjectKind '= "shortage") Quit $$$OK
	Set row = found
	Quit $$$OK
}

/// The product's record of decision issue <var>row</var>, as the API's <code>ProductRecord</code> without its
/// <code>context</code>: our state, whether it is simulated, the product's uid from the row, whether the product
/// answered, when the record shown was read, when the product last answered, and the issue, its latest analysis and
/// the decision task.
/// <ul><li>A simulated issue makes no call: <code>simulated</code> true and every product field null.</li>
/// <li>An issue the product does not hold yet (no uid on the row) makes no call: <code>productIssueUid</code> null.</li>
/// <li>Within <parameter>REUSESECONDS</parameter> of the last good read, that read is the answer, with no call.</li>
/// <li>Otherwise one read of the issue (<method>Contrast.Product.Issues.Read</method>, <parameter>READSECONDS</parameter>
/// at most). A 200 is the record, kept as the last good read. Another answer means the product holds no record it can
/// give now: <code>answered</code> true, <code>lastAnsweredAt</code> now, and the last good read with its own
/// <code>readAt</code>, or <code>issue</code> and <code>analysis</code> null when there is none. No answer in time:
/// <code>answered</code> false, and the last good read with its own <code>readAt</code>, or nulls when there is none.
/// A read the product's client refuses to send reads the same as no answer, and writes a <code>warn</code> line
/// saying why.</li></ul>
/// The task is read from the instance's own worklist each time, with no lock, and only when its subject is this
/// decision issue's. Nothing here takes a lock or opens a transaction; a call inside one is refused by the product's
/// client, and answered as no answer. <var>httpStatus</var> and <var>message</var> are the read's own answer, as
/// <method>Contrast.Product.Issues.Read</method> gives them (0 for no answer), or "" when no read was made.
ClassMethod Record(row As Contrast.Data.DecisionIssue, correlationId As %String = "", Output httpStatus As %Integer, Output message As %String) As %DynamicObject
{
	Set httpStatus = "", message = ""
	Set record = {"decisionIssueId": (row.id), "state": (row.state)}
	Do record.%Set("simulated", ''row.simulated, "boolean")
	Set uid = $Select(row.simulated: "", 1: row.productIssueUid)
	Do record.%Set("productIssueUid", uid, $Select(uid = "": "null", 1: "string"))
	Do record.%Set("answered", 0, "boolean")
	Do record.%Set("readAt", "", "null"), record.%Set("lastAnsweredAt", "", "null")
	Do record.%Set("issue", "", "null"), record.%Set("analysis", "", "null"), record.%Set("task", "", "null")
	If uid = "" Quit record

	Set last = ..LastRead(row.workspaceId, row.generation, row.id), now = ..Now()
	If $IsObject(last) && ((now - last.goodAt) < ..#REUSESECONDS) && ((now - last.goodAt) >= 0) {
		Do record.%Set("answered", 1, "boolean")
		Do ..Shown(record, last, last.readAt)
	} Else {
		Set sc = ##class(Contrast.Product.Issues).Read(uid, correlationId, .httpStatus, .message, .issue, ..#READSECONDS)
		If httpStatus = 0 {
			// No answer within the bound: the last good read, if any, said to be as old as it is.
			If $IsObject(last) Do ..Shown(record, last, last.answeredAt)
			// A read refused before it was sent (an https address whose configuration cannot verify, no address or
			// credential) is told apart from a slow product in the log, since the answer reads the same.
			If $Extract(message, 1, 15) = "0 no call made:" {
				Do ##class(Contrast.Log).Write("warn", "product_record_no_call", row.id _ ": " _ $Extract(message, 3, *), correlationId, row.workspaceId, row.generation)
			}
		} Else {
			Set readAt = ..Instant(now)
			Do record.%Set("answered", 1, "boolean"), record.%Set("readAt", readAt), record.%Set("lastAnsweredAt", readAt)
			If (httpStatus = 200) && $IsObject(issue) {
				Set kept = {"goodAt": (now), "readAt": (readAt), "answeredAt": (readAt)}
				// The uid shown is the one read, from our own row, whatever the answer holds.
				Set view = ..IssueView(issue)
				Do view.%Set("uid", uid), kept.%Set("issue", view)
				Do ..SetObject(kept, "analysis", ..AnalysisView(issue.%Get("latestAnalysis")))
				Do record.%Set("issue", kept.issue), ..SetObject(record, "analysis", kept.analysis)
				Set ^Contrast.ProductRecord(row.workspaceId, row.generation, row.id) = kept.%ToJSON()
			} ElseIf $IsObject(last) {
				// The product answered without a record (its 500 while an analysis runs, or before its next full
				// minute on the issue API's route): the last good read is shown with its own time, and kept, with
				// this answer's time as the last answer.
				Set last.answeredAt = readAt
				Set ^Contrast.ProductRecord(row.workspaceId, row.generation, row.id) = last.%ToJSON()
				Do ..Shown(record, last, readAt)
			}
		}
	}

	Set analysis = record.%Get("analysis")
	Set taskId = row.workflowTaskId
	If (taskId = "") && $IsObject(analysis) Set taskId = analysis.workflowTaskId
	Do ..SetObject(record, "task", ..TaskView(taskId, row.workspaceId _ "/" _ row.id))
	Quit record
}

/// Sets <var>key</var> of <var>object</var> to <var>value</var> when it is an object, otherwise to null.
ClassMethod SetObject(object As %DynamicObject, key As %String, value) [ Private ]
{
	If $IsObject(value) Do object.%Set(key, value) Quit
	Do object.%Set(key, "", "null")
}

/// Puts the kept read <var>last</var> into <var>record</var>: its issue and analysis, read at <code>last.readAt</code>,
/// and <var>answeredAt</var> as the last time the product answered.
ClassMethod Shown(record As %DynamicObject, last As %DynamicObject, answeredAt As %String) [ Private ]
{
	Do record.%Set("readAt", last.readAt), record.%Set("lastAnsweredAt", answeredAt)
	Do record.%Set("issue", last.issue), ..SetObject(record, "analysis", last.%Get("analysis"))
}

/// The kept last good read of decision issue <var>decisionIssueId</var>, or "" when there is none or it cannot be read:
/// <code>goodAt</code> (seconds, <method>Now</method>), <code>readAt</code>, <code>answeredAt</code>, <code>issue</code>
/// and <code>analysis</code>.
ClassMethod LastRead(workspaceId As %String, generation As %Integer, decisionIssueId As %String) As %DynamicObject
{
	Set text = $Get(^Contrast.ProductRecord(workspaceId, generation, decisionIssueId))
	If text = "" Quit ""
	Try {
		Set last = {}.%FromJSON(text)
		If (last.%GetTypeOf("goodAt") '= "number") || (last.%GetTypeOf("issue") '= "object") Set last = ""
	} Catch {
		Set last = ""
	}
	Quit last
}

/// The issue's own fields from the product's answer <var>issue</var>, only those <parameter>ISSUEFIELDS</parameter>
/// names; a field the product does not give reads null.
ClassMethod IssueView(issue As %DynamicObject) As %DynamicObject
{
	Set view = {}, fields = $ListFromString(..#ISSUEFIELDS)
	For i = 1:1:$ListLength(fields) {
		Set name = $List(fields, i)
		If (name = "severity") || (name = "urgency") {
			Do ..SetNumber(view, name, issue, name)
		} Else {
			Do ..SetText(view, name, issue, name)
		}
	}
	Quit view
}

/// The latest analysis <var>analysis</var> of the product's answer, with the API's names: <code>rootCause</code>,
/// <code>impact</code> and <code>options</code> are the product's <code>rootCauseAnalysis</code>,
/// <code>impactAnalysis</code> and <code>scenarios</code>, and <code>workflowTaskId</code> its <code>workflowId</code>. An
/// option's <code>letter</code> is the product's <code>optionNumber</code>, which holds the letter itself, and
/// <code>recommended</code> is true for the product's 1 (or true). "" when <var>analysis</var> is not an object.
ClassMethod AnalysisView(analysis) As %DynamicObject
{
	If '$IsObject(analysis) || 'analysis.%IsA("%DynamicObject") Quit ""
	Set view = {}
	Do ..SetText(view, "status", analysis, "status")
	Do ..SetNumber(view, "severity", analysis, "severity"), ..SetNumber(view, "urgency", analysis, "urgency")
	Do ..SetText(view, "rootCause", analysis, "rootCauseAnalysis"), ..SetText(view, "impact", analysis, "impactAnalysis")
	Do ..SetText(view, "recommendation", analysis, "recommendation")
	Set options = [], scenarios = analysis.%Get("scenarios")
	If $IsObject(scenarios) && scenarios.%IsA("%DynamicArray") {
		Set iter = scenarios.%GetIterator()
		While iter.%GetNext(, .scenario) {
			If '$IsObject(scenario) || 'scenario.%IsA("%DynamicObject") Continue
			Set letter = scenario.%Get("optionNumber")
			If $IsObject(letter) || (letter = "") Continue
			Set option = {"letter": (letter _ "")}
			Do ..SetText(option, "name", scenario, "optionName"), ..SetText(option, "description", scenario, "description")
			Set recommended = scenario.%Get("recommended")
			Do option.%Set("recommended", ('$IsObject(recommended) && (recommended = 1)), "boolean")
			Do options.%Push(option)
		}
	}
	Do view.%Set("options", options)
	Do ..SetText(view, "actionTaken", analysis, "actionTaken"), ..SetText(view, "resolution", analysis, "resolution")
	Do ..SetText(view, "workflowTaskId", analysis, "workflowId")
	Quit view
}

/// The decision task <var>taskId</var> as the product's worklist holds it, read with no lock: its id, status, role, the
/// action it was answered with (null while it is open) and when it was read. "" when there is no id, no such task,
/// or a task whose subject is not <var>subject</var>, so a task id the product gives can name no task of another
/// decision issue.
ClassMethod TaskView(taskId As %String, subject As %String) As %DynamicObject
{
	If taskId = "" Quit ""
	Set status = ##class(Contrast.Product.Workflow).TaskState(taskId, .role, .taskSubject)
	If (status = "") || (taskSubject '= subject) Quit ""
	Set task = {"workflowTaskId": (taskId _ "")}
	Do task.%Set("status", status), task.%Set("role", role, $Select(role = "": "null", 1: "string"))
	Set action = ##class(Contrast.Product.Workflow).ActionRead(taskId)
	Do task.%Set("action", action, $Select(action = "": "null", 1: "string"))
	Do task.%Set("readAt", ..Instant(..Now()))
	Quit task
}

/// Sets <var>key</var> of <var>view</var> to <var>from</var>'s field <var>name</var> as text, or null when it is
/// missing, empty or not a single value.
ClassMethod SetText(view As %DynamicObject, key As %String, from As %DynamicObject, name As %String) [ Private ]
{
	Set type = from.%GetTypeOf(name)
	If (type '= "string") && (type '= "number") Do view.%Set(key, "", "null") Quit
	Set value = from.%Get(name)
	Do view.%Set(key, value _ "", $Select(value = "": "null", 1: "string"))
}

/// Sets <var>key</var> of <var>view</var> to <var>from</var>'s field <var>name</var> as a whole number, or null when it
/// is missing or not one.
ClassMethod SetNumber(view As %DynamicObject, key As %String, from As %DynamicObject, name As %String) [ Private ]
{
	Set value = from.%Get(name), type = from.%GetTypeOf(name)
	If ((type = "number") || (type = "string")) && $Match(value _ "", "-?[0-9]{1,9}") {
		Do view.%Set(key, +value, "number")
	} Else {
		Do view.%Set(key, "", "null")
	}
}

/// The time now in whole seconds since 1 Jan 1841, UTC.
ClassMethod Now() As %Integer [ Private ]
{
	Set now = $ZTimestamp
	Quit ($Piece(now, ",") * 86400) + ($Piece(now, ",", 2) \ 1)
}

/// The instant of <var>seconds</var> (as <method>Now</method> counts them), <code>YYYY-MM-DDThh:mm:ssZ</code>.
ClassMethod Instant(seconds As %Integer) As %String [ Private ]
{
	Quit $Translate($ZDateTime((seconds \ 86400) _ "," _ (seconds # 86400), 3, 1, 0), " ", "T") _ "Z"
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

/// Answers <code>404 not_found</code> for an episode this workspace does not have, in the person's words.
ClassMethod NoEpisode() As %Status [ Private ]
{
	Quit ##class(Contrast.API.Errors).Send("not_found", , "No shortage by that name in this workspace.")
}

}
