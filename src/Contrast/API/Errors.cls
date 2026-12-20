/// The one way a route answers an error. Every error answer is JSON:
/// <code>{"code", "message", "correlationId"}</code>, plus <code>currentRevision</code> on every 409 and
/// <code>details</code> for the codes that carry them, and nothing else. A program reads <code>code</code>, never
/// <code>message</code>; status and code always travel together.
Class Contrast.API.Errors [ Abstract ]
{

/// Writes the status, the headers and the body of the error answer for <var>code</var>, and returns $$$OK, so a
/// handler ends with <code>Quit ##class(Contrast.API.Errors).Send("not_found")</code>.
/// <var>message</var> replaces the code's default sentence; <var>details</var> is kept only for a code that carries
/// details. A code that is not an error code is answered as <code>500 server_error</code>.
/// An error answer is never stored for the request's idempotency key, so the same request sent again with the same
/// key is checked again.
ClassMethod Send(code As %String, details As %DynamicObject = "", message As %String = "") As %Status
{
	Set status = ..Status(code)
	If status = "" {
		Do ##class(Contrast.Log).Write("error", "unknown_error_code", "an error answer was asked for with a code that is not an error code: "_$Extract(code, 1, 64))
		Set code = "server_error", status = 500, message = "", details = ""
	}
	Set cid = $Get(^||Contrast.Request("cid"))
	If cid = "" Set cid = ..NewCid()
	Set revision = $Select(status = 409: ..CurrentRevision(), 1: "")
	Set body = ..Body(code, details, message, cid, revision)

	Set %response.Status = status_" "_..Reason(status)
	Set %response.ContentType = "application/json"
	Set %response.CharSet = "utf-8"
	Do ..Put("X-Content-Type-Options", "nosniff")
	Do ..Put("X-Correlation-Id", cid)
	Do ..Put("Cache-Control", "no-store")
	Do %response.DeleteHeader("ETag")
	Set retry = ..RetryAfter(code, details)
	If retry '= "" Do ..Put("Retry-After", retry)
	Write body.%ToJSON()
	Quit $$$OK
}

/// Sets a response header, replacing any value it had (setting a header twice would otherwise join the values).
ClassMethod Put(name As %String, value As %String)
{
	Do %response.DeleteHeader(name)
	Do %response.SetHeader(name, value)
}

/// The envelope <method>Send</method> writes, built and returned without writing anything.
/// <var>currentRevision</var> is written on a 409 only (0 when it is empty).
ClassMethod Body(code As %String, details As %DynamicObject = "", message As %String = "", cid As %String = "", currentRevision As %Integer = "") As %DynamicObject
{
	Set body = {}
	Do body.%Set("code", code, "string")
	Do body.%Set("message", $Select(message '= "": message, code = "quota_exceeded": ..QuotaSentence(details), 1: ..Sentence(code)), "string")
	Do body.%Set("correlationId", cid, "string")
	If ..Status(code) = 409 Do body.%Set("currentRevision", +currentRevision, "number")
	If ..CarriesDetails(code) && $IsObject(details) Do body.%Set("details", details)
	Quit body
}

/// The HTTP status of an error code, or "" for a text that is not an error code.
ClassMethod Status(code As %String) As %String
{
	Quit $Case(code,
		"bad_request": 400, "idempotency_key_required": 400,
		"visitor_required": 401,
		"csrf": 403, "read_only": 403,
		"not_found": 404,
		"method_not_allowed": 405,
		"idempotency_conflict": 409, "stale_preview": 409, "preview_expired": 409, "already_released": 409,
		"stale_evidence": 409, "already_decided": 409, "option_not_legal": 409, "cancel_refused": 409,
		"invalid_state": 409, "generation_ended": 409, "plan_changed": 409, "run_active": 409,
		"workspace_expired": 410,
		"too_large": 413,
		"data_error": 422,
		"rate_limited": 429, "quota_exceeded": 429,
		"server_error": 500,
		"product_call_failed": 502,
		"workspace_busy": 503, "not_ready": 503, "production_stopped": 503, "product_busy": 503,
		: "")
}

/// The reason phrase of a status our routes answer with, a stored answer replayed included.
ClassMethod Reason(status As %Integer) As %String
{
	Quit $Case(status, 200: "OK", 201: "Created", 202: "Accepted", 204: "No Content", 304: "Not Modified",
		400: "Bad Request", 401: "Unauthorized", 403: "Forbidden", 404: "Not Found",
		405: "Method Not Allowed", 409: "Conflict", 410: "Gone", 413: "Content Too Large",
		422: "Unprocessable Content", 429: "Too Many Requests", 500: "Internal Server Error",
		502: "Bad Gateway", 503: "Service Unavailable", : "Internal Server Error")
}

/// The default sentence of a code, written when the route passes no message of its own.
ClassMethod Sentence(code As %String) As %String
{
	Quit $Case(code,
		"bad_request": "The request is not valid.",
		"idempotency_key_required": "This change needs an Idempotency-Key header.",
		"visitor_required": "Open the demo page first to get a workspace.",
		"csrf": "Changes need the X-Contrast-Request header.",
		"read_only": "The base workspace is shared and read only on the demo; make your changes in your own workspace.",
		"not_found": "Nothing by that name in this workspace.",
		"method_not_allowed": "This route does not take that method.",
		"idempotency_conflict": "This Idempotency-Key was used for a different request.",
		"stale_preview": "The release differs from its preview.",
		"preview_expired": "This preview has expired; preview the release again.",
		"already_released": "An order is already released.",
		"stale_evidence": "The evidence changed since this proposal.",
		"already_decided": "This decision was already made.",
		"option_not_legal": "That option is not open for this decision.",
		"cancel_refused": "Packing has started; record a correction instead.",
		"invalid_state": "That action is not allowed in the current state.",
		"generation_ended": "This workspace was reset.",
		"plan_changed": "The board changed; reload it.",
		"run_active": "A run for this workspace is still going; its result will show here.",
		"workspace_expired": "This demo workspace has expired; reload to start a new one.",
		"too_large": "The request is too large.",
		"data_error": "The data breaks a rule the plan needs.",
		"rate_limited": "Too many requests; wait a moment.",
		"quota_exceeded": "A limit of this demo has been reached.",
		"server_error": "Something went wrong on the server.",
		"product_call_failed": "Supply Chain Orchestrator did not answer; try again.",
		"workspace_busy": "The workspace is busy; try again.",
		"not_ready": "The application is not ready.",
		"production_stopped": "The production is stopped; try again once it runs.",
		"product_busy": "Supply Chain Orchestrator is busy; try again in a moment.",
		: "Something went wrong on the server.")
}

/// The default sentence of <code>quota_exceeded</code>, by the limit its <var>details</var> name: what the visitor can
/// do about it. A limit not named here gets the code's own sentence. The sentence of <code>new_visitors</code> is the
/// one for a single address; the demo-wide hourly limit gives a message of its own, and a given message always comes
/// before this one. A limit every visitor shares, refused at one address's share of it (<code>details.scope</code>
/// <code>address</code>), gets a sentence that names the address, since the demo as a whole is not full.
ClassMethod QuotaSentence(details As %DynamicObject = "") As %String
{
	Set limit = $Select($IsObject(details): details.%Get("limit"), 1: "")
	If $IsObject(details) && (details.%Get("scope") = "address") {
		Set said = $Case(limit,
			"open_issues": "Too many issues are open from your address right now; wait a few minutes and try again.",
			"daily_issues": "Visitors from your address have raised all the issues they may today; come back after 00:00 UTC.",
			"daily_tasks": "Visitors from your address have created all the packing tasks they may today; come back after 00:00 UTC.",
			: "")
		If said '= "" Quit said
	}
	Quit $Case(limit,
		"visitors": "The demo is full right now; come back in a few minutes.",
		"new_visitors": "Too many new visits came from your address in the last hour; wait an hour and try again.",
		"storage": "The demo has no room for another workspace for now; please try again later.",
		"issues": "This workspace has raised all the issues it may; reset the workspace to start again.",
		"open_issues": "Too many issues are open across the demo right now; wait a few minutes and try again.",
		"daily_issues": "The demo has raised all the issues it may today; come back after 00:00 UTC.",
		"analyses": "This workspace has run all the analyses it may; reset the workspace to start again.",
		"events": "This workspace has recorded all the changes it may; reset the workspace to start again.",
		"releases": "This workspace has made all the releases it may; reset the workspace to start again.",
		"daily_tasks": "The demo has created all the packing tasks it may today; come back after 00:00 UTC.",
		"resets": "This workspace has been reset as often as it may in an hour; wait an hour and try again.",
		"runs": "This workspace has started all the runs it may; reset the workspace to start again.",
		: ..Sentence("quota_exceeded"))
}

/// Whether an error of this code carries <code>details</code>.
ClassMethod CarriesDetails(code As %String) As %Boolean
{
	Quit ",bad_request,stale_preview,already_released,stale_evidence,option_not_legal,invalid_state,generation_ended,data_error,rate_limited,quota_exceeded,not_ready,plan_changed,run_active,product_busy,"[(","_code_",")
}

/// The <code>Retry-After</code> value of an answer, in whole seconds, or "" when the answer carries none.
/// A busy workspace: 1. Readiness and a stopped production: 5, the readiness answer's own interval. Supply Chain
/// Orchestrator holding all the runs the instance allows: 15. The rate limit:
/// the seconds to the end of the current UTC minute. A quota: the seconds to the next UTC midnight for the daily limits,
/// an hour for the hourly ones, and 300 for the others.
ClassMethod RetryAfter(code As %String, details As %DynamicObject = "") As %String
{
	Set seconds = $Piece($ZTimeStamp, ",", 2) \ 1
	If code = "workspace_busy" Quit 1
	If (code = "not_ready") || (code = "production_stopped") Quit 5
	If code = "product_busy" Quit 15
	If code = "rate_limited" Quit 60 - (seconds # 60)
	If code '= "quota_exceeded" Quit ""
	Set limit = $Select($IsObject(details): details.%Get("limit"), 1: "")
	If (limit = "daily_issues") || (limit = "daily_tasks") Quit 86400 - seconds
	If (limit = "new_visitors") || (limit = "resets") Quit 3600
	Quit 300
}

/// A new correlation id: "c-" and 24 random lower-case hex characters.
ClassMethod NewCid() As %String
{
	Quit "c-"_$ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(12)), "L")
}

/// The revision of the request's workspace row as it is now, or 0 when the request names no workspace or the row
/// cannot be read.
ClassMethod CurrentRevision() As %Integer
{
	Set workspaceId = $Get(^||Contrast.Request("workspaceId")), revision = 0
	If workspaceId = "" Quit 0
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
		If (rs.%SQLCODE = 0) && rs.%Next() Set revision = +rs.%Get("revision")
	} Catch {
	}
	Quit revision
}

}
