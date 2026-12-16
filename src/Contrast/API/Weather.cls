/// The humidity routes of <code>/contrast/api/v1</code>: the weather status, which the header's chip and the humidity
/// panel read, Sam's choice on the humidity decision, and another attempt at a humidity decision whose analysis
/// failed.
/// <p>The status shows the weather source in use and nothing else: its readings, its newest damp spell, where the
/// readings come from and the humidity decision of the base workspace for that spell. It is never cached, so a page
/// that reads it again sees a decision move at once.</p>
/// <p>The choice takes the idempotency key and follows the shortage decision's order. In demo mode it is refused before
/// anything is read: the decision belongs to the installation. Otherwise: its own path and body, the stored answer of
/// the key (given back whatever the production's state, so a success lost on the way never turns into a refusal), the
/// readiness guard (a stopped production refuses the choice) and the request's generation, the workspace lock, the
/// stored answer again, then under the lock the decision's checks and one transaction that records the choice and
/// stores the <code>202</code> for the key. The lock is released on every path. A refusal is never stored for the key:
/// it is sent once the lock is released, so a retry with the same key runs the checks again. The choice calls nothing
/// of the product: the product is told after the commit, by the hand-off worker. The retry follows the same order, and
/// reads the product's issue before it takes the lock; when it asks for a new analysis of that issue it does so after
/// the commit, with the lock released.</p>
Class Contrast.API.Weather [ Abstract ]
{

/// The longest comment a choice may carry, in characters.
Parameter MAXCOMMENT = 500;

/// The two options of the humidity decision.
Parameter OPTIONS = "inspect,dismiss";

/// The form of a humidity decision's id: the base generation and the damp spell's episode id.
Parameter IDPATTERN = "dh-[0-9]{1,18}-ex-(live|fixture)-[0-9]{10}";

/// <code>GET /weather/status</code>: the humidity status of the workspace the scenario names, with its
/// <code>context</code>, answered <code>no-store</code>. Its only query parameter is <code>scenario</code>.
ClassMethod getWeatherStatus() As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	Set sc = ##class(Contrast.Weather.Status).Read(ws.workspaceId, .status)
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "server_error", "the weather status could not be read: "_$System.Status.GetErrorCodes(sc))
		Quit ##class(Contrast.API.Errors).Send("server_error")
	}
	Set answer = {}
	Do answer.%Set("context", context)
	Set iter = status.%GetIterator()
	While iter.%GetNext(.name, .value) {
		Do answer.%Set(name, value, ..JsonType(status, name))
	}
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "no-store")
	Write answer.%ToJSON()
	Quit $$$OK
}

/// <code>POST /weather/decisions/{decisionIssueId}/decide</code>: records Sam's choice on the humidity decision of the
/// base workspace and answers <code>202</code> with the decision operation; the product is told after the commit. The
/// body is <code>{"optionId", "comment"}</code>, the option <code>inspect</code> or <code>dismiss</code> and the
/// comment optional and at most <parameter>MAXCOMMENT</parameter> characters. A choice already made answers
/// <code>409 already_decided</code>, and the same request sent again with the same key gets its first answer back
/// without choosing twice.
ClassMethod decideHumidity(decisionIssueId As %String) As %Status
{
	// On the demo the decision belongs to the installation: refused before anything is read, and never stored.
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1" {
		Quit ##class(Contrast.API.Errors).Send("read_only", , "Read only on the demo: this decision belongs to the installation, not to your demo session.")
	}
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body, 0) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	If ws.workspaceId '= "base" Quit ..NoDecision()
	If '$Match(decisionIssueId, ..#IDPATTERN) {
		Set message = $Select($Extract(decisionIssueId, 1, 3) = "di-": "Only a humidity decision can be made here.", 1: "That is not the name of a humidity decision.")
		Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "decisionIssueId", "reason": "malformed"}, message)
	}
	If '..DecideBody(body) Quit $$$OK

	If '##class(Contrast.Workspace).Replay() Quit $$$OK
	// The production's state comes from the stored readiness answer only, read before the lock so that no lock is held
	// while a fresh answer is made; a stopped production changes nothing.
	If '##class(Contrast.Workspace).Guard("production", ws, 1) Quit $$$OK
	Set workspaceId = ws.workspaceId
	If '##class(Contrast.Workspace).Lock(workspaceId, .generation, .revision) {
		Quit ##class(Contrast.API.Errors).Send("workspace_busy")
	}
	Set level = $TLevel, answer = "", refusal = ""
	Try {
		Set answer = ..UnderLock(ws, generation, "decide", decisionIssueId, body, .refusal)
	} Catch ex {
		While $TLevel > level { TRollback 1 }
		Do ##class(Contrast.Log).Write("error", "server_error", "the humidity decide route raised "_ex.Name_" at "_ex.Location)
		Set answer = "", refusal = ..Refusal("server_error")
	}
	While $TLevel > level { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(workspaceId)
	If $IsObject(refusal) Quit ##class(Contrast.API.Errors).Send(refusal.code, refusal.details, refusal.message)
	If '$IsObject(answer) Quit $$$OK

	Set %response.Status = "202 "_##class(Contrast.API.Errors).Reason(202)
	Do ##class(Contrast.API.Errors).Put("Location", "/contrast/api/v1/operations/"_answer.operation.operationId)
	Write answer.%ToJSON()
	Quit $$$OK
}

/// <code>POST /weather/decisions/{decisionIssueId}/retry</code>: tries again the humidity decision whose analysis
/// failed, the humidity dialog's "Try again", and answers <code>202</code> with a fresh operation that the page
/// follows to a decision task that is ready, or to a failure. The body is a shortage retry's,
/// <code>{"decisionIssueId", "evidenceRevision"}</code>: the id is the one in the path and the evidence revision the
/// decision's own, 1. The cases are a shortage's (<method>Contrast.Operator:RetryPlan</method> has the whole table):
/// the issue is read in the product first; then the decision reconnects to its decision task when the product still
/// has it open, asks for one new analysis of the same issue when its last one failed or was terminated, or raises the
/// issue again through the issue API. A decision that has not failed answers <code>409 invalid_state</code>; the same
/// request sent again with the same key gets its first answer back without trying twice.
ClassMethod retryHumidity(decisionIssueId As %String) As %Status
{
	// On the demo the decision belongs to the installation: refused before anything is read, and never stored.
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1" {
		Quit ##class(Contrast.API.Errors).Send("read_only", , "Read only on the demo: this decision belongs to the installation, not to your demo session.")
	}
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body, 0) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	If ws.workspaceId '= "base" Quit ..NoDecision()
	If '$Match(decisionIssueId, ..#IDPATTERN) {
		Set message = $Select($Extract(decisionIssueId, 1, 3) = "di-": "Only a humidity decision can be tried again here.", 1: "That is not the name of a humidity decision.")
		Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "decisionIssueId", "reason": "malformed"}, message)
	}
	If '..RetryBody(body, decisionIssueId) Quit $$$OK

	If '##class(Contrast.Workspace).Replay() Quit $$$OK
	If '##class(Contrast.Workspace).Guard("production", ws, 1) Quit $$$OK
	Set workspaceId = ws.workspaceId, cid = $Get(^||Contrast.Request("cid"))
	// The product is asked before the lock is taken, so no lock is held while it answers.
	Set sc = ##class(Contrast.Operator).RetryRead(workspaceId, decisionIssueId, cid, .read)
	If $$$ISERR(sc) {
		Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
		Quit ##class(Contrast.API.Errors).Send(code, details, message)
	}
	If '##class(Contrast.Workspace).Lock(workspaceId, .generation, .revision) {
		Quit ##class(Contrast.API.Errors).Send("workspace_busy")
	}
	Set level = $TLevel, answer = "", refusal = "", after = ""
	Try {
		Set answer = ..UnderLock(ws, generation, "retry", decisionIssueId, body, .refusal, read, .after)
	} Catch ex {
		While $TLevel > level { TRollback 1 }
		Do ##class(Contrast.Log).Write("error", "server_error", "the humidity retry route raised "_ex.Name_" at "_ex.Location)
		Set answer = "", refusal = ..Refusal("server_error"), after = ""
	}
	While $TLevel > level { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(workspaceId)
	If $IsObject(refusal) Quit ##class(Contrast.API.Errors).Send(refusal.code, refusal.details, refusal.message)
	If '$IsObject(answer) Quit $$$OK
	If after '= "" Do ##class(Contrast.Operator).RetryAfter(workspaceId, decisionIssueId, after, cid, answer.operation.operationId)

	Set %response.Status = "202 "_##class(Contrast.API.Errors).Reason(202)
	Do ##class(Contrast.API.Errors).Put("Location", "/contrast/api/v1/operations/"_answer.operation.operationId)
	Write answer.%ToJSON()
	Quit $$$OK
}

/// The choice (<var>action</var> <code>decide</code>) or the retry (<code>retry</code>) under the workspace lock.
/// Returns the <code>202</code> body once it is committed and stored for the key. Returns "" otherwise: with
/// <var>refusal</var> (<code>code</code>, <code>details</code>, <code>message</code>) for the caller to send once the
/// lock is released, or with no refusal when the stored answer of the key has been given back. For the retry,
/// <var>read</var> is what the product answered before the lock, and <var>after</var> the issue to ask a new analysis
/// for once the lock is released ("" for none).
ClassMethod UnderLock(ws As %DynamicObject, generation As %Integer, action As %String, decisionIssueId As %String, body As %DynamicObject, Output refusal As %DynamicObject, read As %DynamicObject = "", Output after As %String) As %DynamicObject [ Private ]
{
	Set refusal = "", after = ""
	// A double click: the first request has finished while this one waited for the lock.
	If '##class(Contrast.Workspace).Replay() Quit ""
	Set workspaceId = ws.workspaceId
	Set context = ##class(Contrast.Workspace).Context(workspaceId)
	If '$IsObject(context) {
		Set refusal = ..Refusal("not_ready", {"failedChecks": ["plan"]})
		Quit ""
	}
	If generation '= ws.generation {
		Set refusal = ..Refusal("generation_ended", {"currentGeneration": (generation)})
		Quit ""
	}

	Set cid = $Get(^||Contrast.Request("cid")), code = ""
	TStart
	If action = "retry" {
		Set sc = ##class(Contrast.Operator).RetryUnderLock(workspaceId, generation, "", decisionIssueId, body.evidenceRevision, read, cid, .operation, .after)
	} Else {
		Set comment = $Select(body.%GetTypeOf("comment") = "string": body.comment, 1: "")
		Set sc = ##class(Contrast.Weather.Decide).Choose(workspaceId, generation, decisionIssueId, body.optionId, comment, cid, .operation, .code, .details)
	}
	If $$$ISERR(sc) {
		TRollback 1
		Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message), after = ""
		If code = "server_error" Do ##class(Contrast.Log).Write("error", "server_error", "the humidity "_$Select(action = "retry": "retry", 1: "choice")_" was not recorded: "_$System.Status.GetErrorCodes(sc))
		// The retry's refusals carry the sentence the person reads.
		Set refusal = ..Refusal(code, $Get(details), $Select(action = "retry": $Get(message), 1: ""))
		Quit ""
	}
	If code '= "" {
		TRollback 1
		Set refusal = ..Refusal(code, details, ..Sentence(code))
		Quit ""
	}
	Set answer = {}
	Do answer.%Set("operation", operation)
	Do answer.%Set("context", ##class(Contrast.Workspace).Context(workspaceId))
	Set sc = ##class(Contrast.Workspace).Remember(202, answer)
	If $$$ISERR(sc) {
		TRollback 1
		Do ##class(Contrast.Log).Write("error", "server_error", "the answer of the humidity "_action_" route could not be stored for its key")
		Set refusal = ..Refusal("server_error"), after = ""
		Quit ""
	}
	TCommit
	Quit answer
}

/// The checks of the decide body: no field but <code>optionId</code> and <code>comment</code>, then each of them.
/// Returns 1 when the body is good; otherwise it has answered <code>400 bad_request</code> naming the first bad field.
ClassMethod DecideBody(body As %DynamicObject) As %Boolean [ Private ]
{
	// A flag, not the name, says an unknown one was met: an empty name is a name the route does not take too.
	Set known = $ListBuild("optionId", "comment"), name = "", unknown = 0
	Set iter = body.%GetIterator()
	While iter.%GetNext(.name) {
		If '$ListFind(known, name) Set unknown = 1 Quit
	}
	If unknown Quit ..Refused(name, "unknown")

	Set type = body.%GetTypeOf("optionId")
	If type = "unassigned" Quit ..Refused("optionId", "missing", "Choose inspect or dismiss.")
	If type '= "string" Quit ..Refused("optionId", "malformed", "Choose inspect or dismiss.")
	If '$ListFind($ListFromString(..#OPTIONS), body.optionId) Quit ..Refused("optionId", "out_of_range", "Choose inspect or dismiss.")

	Set type = body.%GetTypeOf("comment")
	If type = "unassigned" Quit 1
	If type '= "string" Quit ..Refused("comment", "malformed")
	If $Length(body.comment) > ..#MAXCOMMENT {
		Quit ..Refused("comment", "out_of_range", "A comment can be at most 500 characters.")
	}
	Quit 1
}

/// The checks of the retry's body: no field but <code>decisionIssueId</code> and <code>evidenceRevision</code>, then
/// the id, which must be the one in the path (<var>decisionIssueId</var>), then the evidence revision, a whole number
/// from 1. Returns 1 when the body is good; otherwise it has answered <code>400 bad_request</code> naming the first
/// bad field.
ClassMethod RetryBody(body As %DynamicObject, decisionIssueId As %String) As %Boolean [ Private ]
{
	// A flag, not the name, says an unknown one was met: an empty name is a name the route does not take too.
	Set known = $ListBuild("decisionIssueId", "evidenceRevision"), name = "", unknown = 0
	Set iter = body.%GetIterator()
	While iter.%GetNext(.name) {
		If '$ListFind(known, name) Set unknown = 1 Quit
	}
	If unknown Quit ..Refused(name, "unknown")

	Set type = body.%GetTypeOf("decisionIssueId")
	If type = "unassigned" Quit ..Refused("decisionIssueId", "missing")
	If (type '= "string") || (body.decisionIssueId '= decisionIssueId) {
		Quit ..Refused("decisionIssueId", "malformed", "The decision named in the body is not the one in the address.")
	}

	Set type = body.%GetTypeOf("evidenceRevision")
	If type = "unassigned" Quit ..Refused("evidenceRevision", "missing")
	If (type '= "number") || '$Match(body.evidenceRevision, "-?[0-9]{1,18}") Quit ..Refused("evidenceRevision", "malformed")
	If body.evidenceRevision < 1 Quit ..Refused("evidenceRevision", "out_of_range")
	Quit 1
}

/// The sentence a refusal of the decision's checks carries, in the person's words.
ClassMethod Sentence(code As %String) As %String [ Private ]
{
	Quit $Case(code,
		"not_found": "There is no humidity decision by that name.",
		"already_decided": "This humidity decision was already made.",
		"invalid_state": "This humidity decision is not waiting for a choice.",
		: "")
}

/// The JSON type to set a member with, so a null, a Boolean or a number keeps its type when it is copied ("" for a
/// string, an object or an array).
ClassMethod JsonType(object As %DynamicObject, name As %String) As %String [ Private ]
{
	Set type = object.%GetTypeOf(name)
	Quit $Case(type, "null": "null", "boolean": "boolean", "number": "number", : "")
}

/// A refusal to send later: its error code, its details ("" for none) and its sentence ("" for the code's own).
ClassMethod Refusal(code As %String, details As %DynamicObject = "", message As %String = "") As %DynamicObject [ Private ]
{
	Set refusal = {"code": (code), "message": (message)}
	Do refusal.%Set("details", details)
	Quit refusal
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
	Quit ..Refused(name, $Select($ListFind($ListFromString(names), name): "malformed", 1: "unknown"))
}

/// Answers <code>404 not_found</code> for a humidity decision the base workspace does not have, in the person's words.
ClassMethod NoDecision() As %Status [ Private ]
{
	Quit ##class(Contrast.API.Errors).Send("not_found", , ..Sentence("not_found"))
}

/// Answers <code>400 bad_request</code> naming <var>field</var> and <var>reason</var>, with <var>message</var> when
/// given, and returns 0, for the checks that answer whether to go on.
ClassMethod Refused(field As %String, reason As %String, message As %String = "") As %Boolean [ Private ]
{
	Do ##class(Contrast.API.Errors).Send("bad_request", {"field": (field), "reason": (reason)}, message)
	Quit 0
}

}
