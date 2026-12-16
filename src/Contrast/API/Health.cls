/// The health routes and the import report of <code>/contrast/api/v1</code>: <code>GET /health/live</code>,
/// <code>GET /health/ready</code> and <code>GET /import/report</code>.
/// <p>Health answers are never cached (<code>Cache-Control: no-store</code>). Every error goes through
/// <class>Contrast.API.Errors</class>; <code>/health/ready</code> answers a 503 with its own body, the same shape as
/// its 200, so a monitor reads <code>state</code> either way.</p>
Class Contrast.API.Health [ Abstract ]
{

/// <code>GET /health/live</code>: the gateway reached this process and the request was dispatched. It reads no
/// table and calls no product API: <code>200 {"state": "ok", "version": ..., "build": ...}</code>, the version being
/// the module version install stores in <code>^Contrast.Config("version")</code> and the build what the image was
/// built from (<method>Contrast.Health.Build</method>).
ClassMethod getLive() As %Status
{
	Set body = {}
	Do body.%Set("state", "ok", "string")
	Do body.%Set("version", $Get(^Contrast.Config("version")), "string")
	Do body.%Set("build", ##class(Contrast.Health).Build())
	Quit ..Answer(200, body)
}

/// <code>GET /health/ready</code>: 200 with <code>state</code> <code>ok</code> when every stage is done and every
/// readiness check passes; otherwise 503 with <code>state</code> <code>not_ready</code>, the same body, and
/// <code>Retry-After</code> set to the interval at which the answer is computed anew.
ClassMethod getReady() As %Status
{
	Set answer = ##class(Contrast.Health).Answer()
	If answer.state = "ok" Quit ..Answer(200, answer)
	Do %response.SetHeader("Retry-After", ##class(Contrast.Health).#INTERVAL)
	Quit ..Answer(503, answer)
}

/// <code>GET /import/report</code>. The workspace is resolved first: while the base workspace has no row this
/// answers <code>503 not_ready</code>, naming the readiness check that fails then (<code>data</code> before stage
/// <code>data</code> is done, <code>plan</code> after).
/// <p>Once it exists, the answer is <code>200 {"context", "report"}</code>: the workspace's context and the import
/// check report exactly as stage <code>data</code> stored it, also when a later start ran stage <code>data</code> again
/// and it failed, so the person can see why. The answer is workspace data: <code>private, no-cache</code> with the
/// workspace's entity tag, and a request whose <code>If-None-Match</code> holds that tag is answered <code>304</code>
/// with no body. If stage <code>data</code> holds no report at all (it stopped before its checks ran), check
/// <code>data</code> is the one that fails and the answer is <code>503 not_ready</code> naming it.</p>
ClassMethod getImportReport() As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	Set sc = ##class(Contrast.Stage.Data).Report(.report)
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "import_report_unread", "the import report could not be read from stage data's record")
		Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["data"]})
	}
	Set tag = ..Tag(context)
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "private, no-cache")
	Do ##class(Contrast.API.Errors).Put("ETag", tag)
	If ..Matches($Get(%request.CgiEnvs("HTTP_IF_NONE_MATCH")), tag) {
		Set %response.Status = "304 Not Modified"
		Quit $$$OK
	}
	Set answer = {}
	Do answer.%Set("context", context)
	Do answer.%Set("report", report)
	Write answer.%ToJSON()
	Quit $$$OK
}

/// The entity tag of a workspace's data: its current plan id and its revision, quoted, as
/// <code>"pl-1-1.0"</code>.
ClassMethod Tag(context As %DynamicObject) As %String
{
	Quit """"_context.planId_"."_context.revision_""""
}

/// Whether the <code>If-None-Match</code> value <var>header</var> names <var>tag</var>: one of its comma-separated
/// tags is <var>tag</var>, weak or strong, or it is <code>*</code>.
ClassMethod Matches(header As %String, tag As %String) As %Boolean
{
	If $ZStrip(header, "<>W") = "*" Quit 1
	Set found = 0
	For i = 1:1:$Length(header, ",") {
		Set one = $ZStrip($Piece(header, ",", i), "<>W")
		If $Extract(one, 1, 2) = "W/" Set one = $Extract(one, 3, *)
		If one = tag Set found = 1 Quit
	}
	Quit found
}

/// Writes a successful health answer: the status, the JSON headers, <code>no-store</code>, and the body.
ClassMethod Answer(status As %Integer, body As %DynamicObject) As %Status [ Private ]
{
	Set %response.Status = status_" "_$Case(status, 200: "OK", : ##class(Contrast.API.Errors).Reason(status))
	Set %response.ContentType = "application/json"
	Set %response.CharSet = "utf-8"
	// SetHeader adds to a header already set, so the value is cleared first to stay exactly no-store.
	Do %response.DeleteHeader("Cache-Control")
	Do %response.SetHeader("Cache-Control", "no-store")
	Write body.%ToJSON()
	Quit $$$OK
}

}
