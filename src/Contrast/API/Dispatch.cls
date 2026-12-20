/// The REST application <code>/contrast/api/v1</code>: the whole route table and the checks every request meets
/// before its handler runs.
/// <p>Each route forwards to the class method of its group class named as the route's <code>operationId</code>, with
/// one argument per path parameter in the order of the path. A handler that is not compiled yet answers
/// <code>404 not_found</code>, like an unknown path. The comment before each route is that call's summary in the API's
/// description, word for word, so the description the instance itself makes of this route map carries the same words;
/// the routes of the two API pages have none, nor has the API's own address, <code>GET /</code>, which answers where
/// the description and its page are.</p>
/// <p>Before the handler: the correlation id, the route and the method (<code>404</code>, <code>405</code>), the body
/// size (<code>413</code>) and the query string size (<code>400</code>). A <code>405</code> names the methods the path
/// does take in its <code>Allow</code> header. <code>HEAD</code> is answered as <code>GET</code> on every path that
/// takes <code>GET</code>: the same status and headers, and the web server in front sends no body. Every later check
/// belongs to <class>Contrast.Workspace</class> or to the handler. Any error a handler lets through is answered as
/// <code>500 server_error</code>. One <code>request</code> log line is written per request, with its correlation id: at
/// level <code>info</code> for an answer of 400 or more and for a method that changes something, at <code>debug</code>
/// for a read (GET, HEAD, OPTIONS) answered without an error.</p>
/// <p>A handler writes its body as its last step, after every check that can fail: an error raised once part of a
/// body is written would follow that part in the same answer.</p>
Class Contrast.API.Dispatch Extends %CSP.REST
{

Parameter CHARSET = "utf-8";

Parameter CONTENTTYPE = "application/json";

Parameter HandleCorsRequest = 0;

Parameter UseSession = 0;

/// The longest query string a request may carry, in bytes.
Parameter MAXQUERY = 2048;

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
<!-- Whether the API answers. -->
<Route Url="/health/live" Method="GET" Call="Contrast.API.Health:getLive"/>
<!-- Whether Contrast is ready, check by check. -->
<Route Url="/health/ready" Method="GET" Call="Contrast.API.Health:getReady"/>
<!-- Get the caller's workspace, making it first on the demo. -->
<Route Url="/workspace" Method="POST" Call="Contrast.API.Workspace:createWorkspace"/>
<!-- The workspace: its mode, rules, AI mode, humidity and links. -->
<Route Url="/workspace" Method="GET" Call="Contrast.API.Workspace:getWorkspace"/>
<!-- Reset the workspace to the first start. -->
<Route Url="/workspace/reset" Method="POST" Call="Contrast.API.Workspace:resetWorkspace"/>
<!-- The board: counts, orders in queue order and the four figures. -->
<Route Url="/board" Method="GET" Call="Contrast.API.Board:getBoard"/>
<!-- Why one order can or cannot be packed. -->
<Route Url="/orders/:orderId/evidence" Method="GET" Call="Contrast.API.Board:getOrderEvidence"/>
<!-- One ingredient: its stock, what the orders need of it and the orders it stops. -->
<Route Url="/parts/:partId" Method="GET" Call="Contrast.API.Board:getPart"/>
<!-- Task 2: the in-stock lot that expires next. It needs ?part=, so on the discovered API page use GET /parts/{partId}/next-lot instead. -->
<Route Url="/lots/next" Method="GET" Call="Contrast.API.Board:getNextLot"/>
<!-- The lot of one ingredient to ship next, the part named in the path. -->
<Route Url="/parts/:partId/next-lot" Method="GET" Call="Contrast.API.Board:getPartNextLot"/>
<!-- Make the plan again, and publish it if it changed. -->
<Route Url="/plan/refresh" Method="POST" Call="Contrast.API.Workspace:refreshPlan"/>
<!-- See what a release would hold, reserving nothing. -->
<Route Url="/releases/preview" Method="POST" Call="Contrast.API.Releases:previewRelease"/>
<!-- Release the orders of a preview. -->
<Route Url="/releases" Method="POST" Call="Contrast.API.Releases:approveRelease"/>
<!-- The releases, newest first. -->
<Route Url="/releases" Method="GET" Call="Contrast.API.Releases:listReleases"/>
<!-- One release with its orders, picks and packing task. -->
<Route Url="/releases/:releaseId" Method="GET" Call="Contrast.API.Releases:getRelease"/>
<!-- Cancel a release before packing starts. -->
<Route Url="/releases/:releaseId/cancel" Method="POST" Call="Contrast.API.Releases:cancelRelease"/>
<!-- Mark packing started. -->
<Route Url="/releases/:releaseId/packing/start" Method="POST" Call="Contrast.API.Releases:startPacking"/>
<!-- Send again a packing task that could not be sent. -->
<Route Url="/releases/:releaseId/packing/send" Method="POST" Call="Contrast.API.Releases:sendPacking"/>
<!-- Record one scan of a packing list: a pick, or the reason it is refused. -->
<Route Url="/releases/:releaseId/picks" Method="POST" Call="Contrast.API.Releases:recordPick"/>
<!-- The picks of one release, with what is left to pick. -->
<Route Url="/releases/:releaseId/picks" Method="GET" Call="Contrast.API.Releases:listPicks"/>
<!-- Undo one pick. -->
<Route Url="/releases/:releaseId/picks/:pickId/undo" Method="POST" Call="Contrast.API.Releases:undoPick"/>
<!-- The shortages. -->
<Route Url="/shortages" Method="GET" Call="Contrast.API.Shortages:listShortages"/>
<!-- One shortage with its figures, choices, proposal and decision. -->
<Route Url="/shortages/:episodeId" Method="GET" Call="Contrast.API.Shortages:getShortage"/>
<!-- Make sure a shortage has a decision ready for its current evidence. -->
<Route Url="/shortages/:episodeId/analyse" Method="POST" Call="Contrast.API.Shortages:analyseShortage"/>
<!-- How many packs of a shipment are enough: what each quantity would free and cost. -->
<Route Url="/shortages/:episodeId/packs" Method="GET" Call="Contrast.API.Shortages:getShortagePacks"/>
<!-- Record the choice on a shortage. -->
<Route Url="/shortages/:episodeId/decide" Method="POST" Call="Contrast.API.Shortages:decideShortage"/>
<!-- Try a failed decision again. -->
<Route Url="/shortages/:episodeId/retry" Method="POST" Call="Contrast.API.Shortages:retryShortage"/>
<!-- The decision issue as Supply Chain Orchestrator holds it, read only. -->
<Route Url="/shortages/:episodeId/product-record" Method="GET" Call="Contrast.API.ProductRecord:getProductRecord"/>
<!-- Try the shown deliveries in Supply Chain Orchestrator's Scenario Analysis. -->
<Route Url="/shortages/:episodeId/sco-runs" Method="POST" Call="Contrast.API.ScoRuns:startScoRun"/>
<!-- The latest run of this shortage's deliveries in Supply Chain Orchestrator, read back. -->
<Route Url="/shortages/:episodeId/sco-runs/latest" Method="GET" Call="Contrast.API.ScoRuns:getLatestScoRun"/>
<!-- How far slow work has come. -->
<Route Url="/operations/:operationId" Method="GET" Call="Contrast.API.Workspace:getOperation"/>
<!-- The workspace's record of what was done, newest first. -->
<Route Url="/audit" Method="GET" Call="Contrast.API.Workspace:listAudit"/>
<!-- Task 3: the warehouse's humidity, the damp spell under way and the decision it raised. -->
<Route Url="/weather/status" Method="GET" Call="Contrast.API.Weather:getWeatherStatus"/>
<!-- How the supplied data was loaded and checked. -->
<Route Url="/import/report" Method="GET" Call="Contrast.API.Health:getImportReport"/>
<!-- Answer the humidity decision, inspect or dismiss. -->
<Route Url="/weather/decisions/:decisionIssueId/decide" Method="POST" Call="Contrast.API.Weather:decideHumidity"/>
<!-- Try a failed humidity decision again. -->
<Route Url="/weather/decisions/:decisionIssueId/retry" Method="POST" Call="Contrast.API.Weather:retryHumidity"/>
<!-- What recording this receipt would change, without recording it. -->
<Route Url="/receipts/preview" Method="POST" Call="Contrast.API.Receipts:previewReceipt"/>
<!-- Record a dock receipt and make the plan again. -->
<Route Url="/receipts" Method="POST" Call="Contrast.API.Receipts:recordReceipt"/>
<!-- One shipment on its way, with what a receipt of it needs. -->
<Route Url="/shipments/:shipmentId" Method="GET" Call="Contrast.API.Shipments:getShipment"/>
<Route Url="/" Method="GET" Call="Contrast.API.Description:getIndex"/>
<Route Url="/openapi.json" Method="GET" Call="Contrast.API.Description:getOpenApi"/>
<Route Url="/docs" Method="GET" Call="Contrast.API.Description:getPageAddress"/>
<Route Url="/docs/" Method="GET" Call="Contrast.API.Description:getPage"/>
<Route Url="/docs/:file" Method="GET" Call="Contrast.API.Description:getPageFile"/>
<Route Url="/docs/:folder/:file" Method="GET" Call="Contrast.API.Description:getPageAsset"/>
<Route Url="/discovered/openapi.json" Method="GET" Call="Contrast.API.Discovered:getOpenApi"/>
<Route Url="/discovered/docs" Method="GET" Call="Contrast.API.Discovered:getPageAddress"/>
<Route Url="/discovered/docs/" Method="GET" Call="Contrast.API.Discovered:getPage"/>
<Route Url="/discovered/docs/:file" Method="GET" Call="Contrast.API.Discovered:getPageFile"/>
<Route Url="/discovered/docs/:folder/:file" Method="GET" Call="Contrast.API.Discovered:getPageAsset"/>
<!-- The workflow tasks Supply Chain Orchestrator holds for this workspace. -->
<Route Url="/tasks" Method="GET" Call="Contrast.API.Tasks:listTasks"/>
<!-- One workflow task of this workspace, open or completed. -->
<Route Url="/tasks/:taskId" Method="GET" Call="Contrast.API.Tasks:getTask"/>
<!-- The open orders by ship date, by store, and the shipments on their way by expected day. -->
<Route Url="/calendar" Method="GET" Call="Contrast.API.Calendar:getCalendar"/>
<!-- The shelf life's last day read both ways. -->
<Route Url="/rules/last-day" Method="GET" Call="Contrast.API.Board:getLastDayReadings"/>
<!-- The next working day previewed, recording nothing. -->
<Route Url="/days/next" Method="GET" Call="Contrast.API.DayAhead:getDayAhead"/>
<!-- What if this order went first: who would be ready and who would pay, recording nothing. -->
<Route Url="/orders/:orderId/first" Method="GET" Call="Contrast.API.OrderFirst:getOrderFirst"/>
<!-- What Supply Chain Orchestrator holds now of this workspace's work, one group at a time, read only. -->
<Route Url="/product-held/:group" Method="GET" Call="Contrast.API.ProductHeld:getProductHeld"/>
<!-- Mark an inspection task done in Supply Chain Orchestrator, as its own Workflow inbox does. -->
<Route Url="/tasks/:taskId/inspected" Method="POST" Call="Contrast.API.Inspection:markInspected"/>
<!-- One supplier's shipments behind its row of late deliveries: each delivery against its two dates, and the overdue ones still on the way. -->
<Route Url="/suppliers/:supplierId/deliveries" Method="GET" Call="Contrast.API.Board:getSupplierDeliveries"/>
</Routes>
}

/// Answers one request: the checks above, then the handler, then the request's log line. It runs first for every
/// request and answers every outcome itself, so it sets <var>continue</var> to 0 and always returns $$$OK.
ClassMethod OnPreDispatch(url As %String, method As %String, ByRef continue As %Boolean) As %Status
{
	Set continue = 0
	Set started = $ZHorolog
	Set method = $ZConvert(method, "U")
	Kill ^||Contrast.Request
	Set ^||Contrast.Request("cid") = ..CorrelationId()
	Try {
		Do ..Headers()
		Do ..Answer(url, method)
	} Catch ex {
		Do ..Failed("an error escaped the dispatcher: "_ex.Name_" at "_ex.Location)
	}
	Try {
		Set ms = ($ZHorolog - started) * 1000 \ 1
		Set path = $Piece(%request.URL, "?", 1), status = +%response.Status
		// A change, and any request answered with an error status, is logged at info, so the correlation id of a
		// refused call can be found in the log at the default level; a read that was answered at debug. The line holds
		// the method, the path without its query, the status and the time: never a body or a query value.
		Set level = $Select((status >= 400) || '(",GET,HEAD,OPTIONS,"[(","_method_",")): "info", 1: "debug")
		Do ##class(Contrast.Log).Write(level, "request", method_" "_path_" "_status_" "_ms_"ms")
	} Catch {
	}
	Quit $$$OK
}

/// Finds the route, runs the size checks and calls the handler.
ClassMethod Answer(url As %String, method As %String) [ Private ]
{
	Set route = $Select(method = "OPTIONS": "", 1: ..DispatchMap(url, $Select(method = "HEAD": "GET", 1: method), .matched, .params))
	If route = "" {
		Set verbs = ..Verbs(url)
		If verbs '= "" Do ##class(Contrast.API.Errors).Put("Allow", verbs)
		Do ##class(Contrast.API.Errors).Send($Select(verbs = "": "not_found", 1: "method_not_allowed"))
		Quit
	}
	If $List(route, 1) '= "R" {
		Do ##class(Contrast.API.Errors).Send("not_found")
		Quit
	}
	Set call = $List(route, 2), class = $Piece(call, ":", 1), target = $Piece(call, ":", 2)
	If '##class(%Dictionary.CompiledMethod).%ExistsId(class_"||"_target) {
		Do ##class(Contrast.API.Errors).Send("not_found")
		Quit
	}
	If ..BodyBytes() > ..MaxBody() {
		Do ##class(Contrast.API.Errors).Send("too_large")
		Quit
	}
	If $Length($ZConvert($Get(%request.CgiEnvs("QUERY_STRING")), "O", "UTF8")) > ..#MAXQUERY {
		Do ##class(Contrast.API.Errors).Send("bad_request", {"field": "query", "reason": "out_of_range"})
		Quit
	}
	// A handler of a read never sees HEAD: it reads the request as the GET it answers.
	If method = "HEAD" Set %request.Method = "GET"
	Try {
		Set sc = $ClassMethod(class, target, params...)
		If $$$ISERR(sc) Do ..Failed(call_" returned an error status "_$System.Status.GetErrorCodes(sc))
	} Catch ex {
		Do ..Failed(call_" raised "_ex.Name_" at "_ex.Location)
	}
	If method = "HEAD" Set %request.Method = "HEAD"
}

/// The methods the route table takes on <var>url</var>, as an <code>Allow</code> header lists them
/// (<code>GET, HEAD</code>, <code>POST</code> or <code>GET, HEAD, POST</code>), or "" when no route has that path.
/// A path that takes GET takes HEAD too. OPTIONS is answered here too, so it is never a route of its own.
ClassMethod Verbs(url As %String) As %String [ Private ]
{
	Set verbs = ""
	For candidate = "GET", "POST" {
		Kill matched, params
		Set route = ..DispatchMap(url, candidate, .matched, .params)
		If route '= "" Set verbs = verbs_$ListBuild(candidate)_$Select(candidate = "GET": $ListBuild("HEAD"), 1: "")
	}
	Quit $ListToString(verbs, ", ")
}

/// The headers every answer starts with. A handler that answers with its own <code>Cache-Control</code> (and
/// <code>ETag</code>) sets them with <code>##class(Contrast.API.Errors).Put(name, value)</code>, which replaces the
/// value set here.
ClassMethod Headers() [ Private ]
{
	Set %response.ContentType = ..#CONTENTTYPE
	Set %response.CharSet = ..#CHARSET
	Do ##class(Contrast.API.Errors).Put("X-Correlation-Id", ^||Contrast.Request("cid"))
	Do ##class(Contrast.API.Errors).Put("X-Content-Type-Options", "nosniff")
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "no-store")
}

/// The request's correlation id: the one the caller sent when it is well formed, otherwise a new one.
ClassMethod CorrelationId() As %String
{
	Set sent = $Get(%request.CgiEnvs("HTTP_X_CORRELATION_ID"))
	If $Match(sent, "[A-Za-z0-9._-]{8,64}") Quit sent
	Quit ##class(Contrast.API.Errors).NewCid()
}

/// The size of the request body in bytes: the larger of the length the caller declared and the body received.
ClassMethod BodyBytes() As %Integer
{
	Set bytes = +$Get(%request.CgiEnvs("CONTENT_LENGTH"))
	If $IsObject(%request.Content) && (%request.Content.Size > bytes) Set bytes = %request.Content.Size
	Quit bytes
}

/// The largest body a request may carry, from the setting <code>CONTRAST_MAX_BODY_BYTES</code>.
ClassMethod MaxBody() As %Integer [ Private ]
{
	Quit +##class(Contrast.Setup).Setting("CONTRAST_MAX_BODY_BYTES")
}

/// Answers <code>500 server_error</code> for a failure a handler let through, with one error log line.
/// <var>why</var> names the handler and the error's name only, never its text.
ClassMethod Failed(why As %String) [ Private ]
{
	Do ##class(Contrast.Log).Write("error", "server_error", why)
	Do ##class(Contrast.API.Errors).Send("server_error")
}

}
