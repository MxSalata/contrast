/// <p><b>In short.</b> Proves the API's shared pieces: the error answer, the log line, the route table, the workspace
/// calls, the hand-off writer and the error shape of every route through the gateway.
/// <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the id table names. It never
/// leaves a row behind: each test writes and removes its own.</p>
/// Tests of the API's shared parts: the error answer, the log line, the route table, the workspace calls, the
/// hand-off writer, and the error shape of every route as it answers through the gateway.
/// <p>Every test but <method>TestErrorShape</method>, <method>TestErrorShapeAll</method> and
/// <method>TestErrorShapeNoWorkspace</method>, which also call routes through the gateway, runs in this process, with a
/// request set up by the test, and writes and removes its own rows.</p>
Class Contrast.Test.API Extends %UnitTest.TestCase
{

/// Every error code with its status, as the error answer must give them.
Parameter CODES = "bad_request:400,idempotency_key_required:400,visitor_required:401,csrf:403,read_only:403,not_found:404,method_not_allowed:405,idempotency_conflict:409,stale_preview:409,preview_expired:409,already_released:409,stale_evidence:409,already_decided:409,option_not_legal:409,cancel_refused:409,invalid_state:409,generation_ended:409,plan_changed:409,run_active:409,workspace_expired:410,too_large:413,data_error:422,rate_limited:429,quota_exceeded:429,server_error:500,product_call_failed:502,workspace_busy:503,not_ready:503,production_stopped:503,product_busy:503";

/// The codes whose answer carries details.
Parameter DETAILCODES = ",bad_request,stale_preview,already_released,stale_evidence,option_not_legal,invalid_state,generation_ended,data_error,rate_limited,quota_exceeded,not_ready,plan_changed,run_active,product_busy,";

/// What the log line holds: its fields in order, every value a string, the time, and detail cut at 500 characters;
/// the empty fields taken from the request being answered; the level filter; and that writing never fails.
Method TestLogLine()
{
	Kill ^||Contrast.Request
	Set text = ##class(Contrast.Log).Line("info", "request", "GET /contrast/api/v1/health/live 200 3ms", "c-0123456789abcdef01234567", "base", 1)
	Set line = {}.%FromJSON(text)
	Set keys = "", it = line.%GetIterator()
	While it.%GetNext(.k, .v) { Set keys = keys_$ListBuild(k) Do $$$AssertEquals(line.%GetTypeOf(k), "string", "field "_k_" is a string") }
	Do $$$AssertEquals($ListToString(keys), "at,level,cid,ws,gen,event,detail", "the fields, in order")
	Do $$$AssertEquals(line.level_"|"_line.cid_"|"_line.ws_"|"_line.gen_"|"_line.event, "info|c-0123456789abcdef01234567|base|1|request", "the field values")
	Do $$$AssertTrue(line.at?4N1"-"2N1"-"2N1"T"2N1":"2N1":"2N1"Z", "at is a UTC instant: "_line.at)
	Set now = $ZDateTimeH($Translate($Extract(line.at, 1, 19), "T", " "), 3, 1)
	Set diff = ($Piece($ZTimeStamp, ",", 1) - $Piece(now, ",", 1)) * 86400 + ($Piece($ZTimeStamp, ",", 2) \ 1) - $Piece(now, ",", 2)
	Do $$$AssertTrue((diff >= 0) && (diff < 5), "at is now, in UTC")

	Set long = "", short = "a short detail"
	For i = 1:1:600 { Set long = long_$Char(97 + (i # 26)) }
	Set line = {}.%FromJSON(##class(Contrast.Log).Line("warn", "e", long, "", "", ""))
	Do $$$AssertEquals($Length(line.detail), 500, "a detail of 600 characters is cut to 500")
	Do $$$AssertEquals(line.detail, $Extract(long, 1, 500), "the first 500 characters are kept")
	Set line = {}.%FromJSON(##class(Contrast.Log).Line("warn", "e", $Extract(long, 1, 500), "", "", ""))
	Do $$$AssertEquals(line.detail, $Extract(long, 1, 500), "a detail of 500 characters is kept whole")
	Set line = {}.%FromJSON(##class(Contrast.Log).Line("warn", "e", short, "", "", ""))
	Do $$$AssertEquals(line.detail_"|"_line.cid_"|"_line.ws_"|"_line.gen, short_"|||", "empty fields are written empty")
	Set line = {}.%FromJSON(##class(Contrast.Log).Line("warn", "e", "quote "" and back\slash", "", "", ""))
	Do $$$AssertEquals(line.detail, "quote "" and back\slash", "a detail with JSON's special characters survives")

	// The empty fields come from the request being answered.
	Set line = {}.%FromJSON(##class(Contrast.Log).Compose("info", "e"))
	Do $$$AssertEquals(line.cid_"|"_line.ws_"|"_line.gen, "||", "outside a request the fields stay empty")
	Set ^||Contrast.Request("cid") = "c-aaaaaaaaaaaaaaaaaaaaaaaa", ^||Contrast.Request("workspaceId") = "base", ^||Contrast.Request("generation") = 2
	Set line = {}.%FromJSON(##class(Contrast.Log).Compose("info", "e", "d"))
	Do $$$AssertEquals(line.cid_"|"_line.ws_"|"_line.gen, "c-aaaaaaaaaaaaaaaaaaaaaaaa|base|2", "inside a request the empty fields are the request's")
	Set line = {}.%FromJSON(##class(Contrast.Log).Compose("info", "e", "d", "c-bbbbbbbbbbbbbbbbbbbbbbbb", "v-1-friday", 7))
	Do $$$AssertEquals(line.cid_"|"_line.ws_"|"_line.gen, "c-bbbbbbbbbbbbbbbbbbbbbbbb|v-1-friday|7", "fields given win over the request's")
	Kill ^||Contrast.Request

	// The level filter: a line is written at or above the lowest level in force.
	Set levels = $ListBuild("debug", "info", "warn", "error")
	For i = 1:1:4 {
		For j = 1:1:4 {
			Do $$$AssertEquals(##class(Contrast.Log).Admits($List(levels, i), $List(levels, j)), (i >= j), $List(levels, i)_" with lowest "_$List(levels, j))
		}
	}
	Do $$$AssertTrue(##class(Contrast.Log).Admits("loud", "error"), "a level that is none of the four is always written")
	Do $$$AssertTrue('##class(Contrast.Log).Admits("warn", "nonsense") && ##class(Contrast.Log).Admits("error", "nonsense"), "an unknown lowest level writes errors only")
	If ##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.Setup||Setting") {
		Do $$$AssertEquals(##class(Contrast.Log).Lowest(), ##class(Contrast.Setup).Setting("CONTRAST_LOG_LEVEL"), "the lowest level is the setting in force")
	} Else {
		Do $$$AssertEquals(##class(Contrast.Log).Lowest(), "warn", "with no settings reader only warnings and errors are written")
	}

	// Writing never fails its caller.
	Try {
		Do ##class(Contrast.Log).Write("error", "test_line", long)
		Do ##class(Contrast.Log).Write("debug", "test_line")
		Do ##class(Contrast.Log).Write("", "", "", "", "", "")
		Set ok = 1
	} Catch {
		Set ok = 0
	}
	Do $$$AssertTrue(ok, "Write never throws")
}

/// The error answer for every code: status, headers and the envelope, with nothing more; details only where the code
/// carries them; the default and a given sentence; a minted correlation id outside a request; Retry-After by code.
Method TestSend()
{
	Kill ^||Contrast.Request
	Set ^||Contrast.Request("cid") = "test-correlation-01"
	For i = 1:1:$Length(..#CODES, ",") {
		Set pair = $Piece(..#CODES, ",", i), code = $Piece(pair, ":", 1), status = $Piece(pair, ":", 2)
		Do ..Answer(code, {"field": "body", "reason": "malformed"}, "", .resp, .body)
		Do $$$AssertEquals(+resp.Status, status, code_" answers "_status)
		Do $$$AssertEquals(body.code, code, code_": body code")
		Do $$$AssertEquals(body.message, ##class(Contrast.API.Errors).Sentence(code), code_": the default sentence")
		Do $$$AssertTrue(body.message '= "", code_": the sentence is not empty")
		Do $$$AssertEquals(body.correlationId, "test-correlation-01", code_": the request's correlation id")
		Do $$$AssertEquals(resp.GetHeader("X-Correlation-Id"), body.correlationId, code_": the header equals the body")
		Do ..AssertHeaders(resp, code)
		Set want = "code,message,correlationId"
		If status = 409 Set want = want_",currentRevision"
		If ..#DETAILCODES[(","_code_",") Set want = want_",details"
		Do $$$AssertEquals(..Keys(body), want, code_": exactly the fields of the envelope")
		If status = 409 Do $$$AssertEquals(body.%GetTypeOf("currentRevision")_" "_body.currentRevision, "number 0", code_": currentRevision with no workspace row")
		Set retry = resp.GetHeader("Retry-After")
		If (status = 429) || (status = 503) {
			Do $$$AssertTrue(retry ? 1.5N, code_": Retry-After is whole seconds ("_retry_")")
		} Else {
			Do $$$AssertEquals(retry, "", code_": no Retry-After")
		}
	}

	Do ..Answer("bad_request", {"field": "scenario", "reason": "out_of_range"}, "", .resp, .body)
	Do $$$AssertEquals(body.details.%ToJSON(), "{""field"":""scenario"",""reason"":""out_of_range""}", "details are written as given")
	Do ..Answer("bad_request", "", "", .resp, .body)
	Do $$$AssertEquals(..Keys(body), "code,message,correlationId", "no details when none are given")
	Do ..Answer("not_found", "", "Read only on the demo: this decision belongs to the installation, not to your demo session.", .resp, .body)
	Do $$$AssertEquals(body.message, "Read only on the demo: this decision belongs to the installation, not to your demo session.", "a given sentence replaces the default")
	Set last = ..LastLogId()
	Do ..Answer("no_such_code", {"x": 1}, "a message", .resp, .body)
	Do $$$AssertEquals(+resp.Status_" "_body.code_" "_..Keys(body), "500 server_error code,message,correlationId", "a code that is not an error code answers server_error")
	Do $$$AssertEquals(body.message, ##class(Contrast.API.Errors).Sentence("server_error"), "with the server_error sentence")
	Set lines = ..LogLines(last, "unknown_error_code"), line = ..Parse($ListGet(lines, 1))
	Do $$$AssertTrue(($ListLength(lines) = 1) && $IsObject(line) && (line.level = "error") && (line.detail [ "no_such_code"), "one error line names the code that is not an error code: "_$ListGet(lines, 1))

	// A refusal sent with a key and a lock held is answered; Send stores nothing, so no line says a store failed.
	Set ^||Contrast.Request("key") = ..Key(1), ^||Contrast.Request("workspaceId") = "v-1-friday", ^||Contrast.Request("locked") = "v-2-friday"
	Set last = ..LastLogId()
	Do ..Answer("invalid_state", "", "", .resp, .body)
	Do $$$AssertEquals(+resp.Status_" "_body.code, "409 invalid_state", "the refusal is sent")
	Do $$$AssertEquals($ListLength(..LogLines(last, "remember_failed")), 0, "nothing is stored for it, so no line says it was not")
	Kill ^||Contrast.Request("key"), ^||Contrast.Request("workspaceId"), ^||Contrast.Request("locked")

	// Retry-After by code and details.
	Do ..Answer("workspace_busy", "", "", .resp, .body)
	Do $$$AssertEquals(resp.GetHeader("Retry-After"), 1, "workspace_busy: 1")
	Do ..Answer("not_ready", {"failedChecks": ["plan"]}, "", .resp, .body)
	Do $$$AssertEquals(resp.GetHeader("Retry-After"), 5, "not_ready: 5")
	Do $$$AssertEquals(body.details.failedChecks.%ToJSON(), "[""plan""]", "not_ready keeps failedChecks")
	Do ..Answer("production_stopped", "", "", .resp, .body)
	Do $$$AssertEquals(resp.GetHeader("Retry-After"), 5, "production_stopped: 5")
	Set before = 60 - ($Piece($ZTimeStamp, ",", 2) \ 1 # 60)
	Do ..Answer("rate_limited", {"limit": 120, "windowSeconds": 60}, "", .resp, .body)
	Set after = 60 - ($Piece($ZTimeStamp, ",", 2) \ 1 # 60), retry = resp.GetHeader("Retry-After")
	Do $$$AssertTrue((retry >= 1) && (retry <= 60) && ((retry = before) || (retry = after)), "rate_limited: the seconds to the minute's end ("_retry_")")
	Set before = 86400 - ($Piece($ZTimeStamp, ",", 2) \ 1)
	Do ..Answer("quota_exceeded", {"limit": "daily_issues", "value": 300}, "", .resp, .body)
	Set retry = resp.GetHeader("Retry-After")
	Do $$$AssertTrue((retry >= 1) && (retry <= 86400) && (before - retry <= 1) && (before - retry >= 0), "daily_issues: the seconds to UTC midnight ("_retry_")")
	Do ..Answer("quota_exceeded", {"limit": "daily_tasks", "value": 500}, "", .resp, .body)
	Do $$$AssertTrue((resp.GetHeader("Retry-After") >= 1) && (resp.GetHeader("Retry-After") <= 86400), "daily_tasks: the seconds to UTC midnight")
	For limit = "new_visitors", "resets" {
		Do ..Answer("quota_exceeded", {"limit": (limit), "value": 10}, "", .resp, .body)
		Do $$$AssertEquals(resp.GetHeader("Retry-After"), 3600, limit_": 3600")
	}
	For limit = "visitors", "issues", "open_issues", "analyses", "events", "releases", "storage" {
		Do ..Answer("quota_exceeded", {"limit": (limit), "value": 10}, "", .resp, .body)
		Do $$$AssertEquals(resp.GetHeader("Retry-After"), 300, limit_": 300")
	}

	// Outside a request a correlation id is minted for the answer.
	Kill ^||Contrast.Request
	Do ..Answer("not_found", "", "", .resp, .body)
	Do $$$AssertTrue(body.correlationId ? 1"c-"24(1N,1"a",1"b",1"c",1"d",1"e",1"f"), "a minted id is c- and 24 hex characters ("_body.correlationId_")")
	Do $$$AssertEquals(resp.GetHeader("X-Correlation-Id"), body.correlationId, "the minted id is in the header too")
	Do $$$AssertEquals(..Keys(##class(Contrast.API.Errors).Body("stale_preview", {"changes": []}, "", "c-1")), "code,message,correlationId,currentRevision,details", "Body builds the same envelope")
	Kill ^||Contrast.Request
}

/// The routes of the route table, one per line: method, path, and the handler it forwards to.
Parameter ROUTES = "GET /health/live Contrast.API.Health:getLive,GET /health/ready Contrast.API.Health:getReady,POST /workspace Contrast.API.Workspace:createWorkspace,GET /workspace Contrast.API.Workspace:getWorkspace,POST /workspace/reset Contrast.API.Workspace:resetWorkspace,GET /board Contrast.API.Board:getBoard,GET /orders/:orderId/evidence Contrast.API.Board:getOrderEvidence,GET /parts/:partId Contrast.API.Board:getPart,GET /lots/next Contrast.API.Board:getNextLot,GET /parts/:partId/next-lot Contrast.API.Board:getPartNextLot,POST /plan/refresh Contrast.API.Workspace:refreshPlan,POST /releases/preview Contrast.API.Releases:previewRelease,POST /releases Contrast.API.Releases:approveRelease,GET /releases Contrast.API.Releases:listReleases,GET /releases/:releaseId Contrast.API.Releases:getRelease,POST /releases/:releaseId/cancel Contrast.API.Releases:cancelRelease,POST /releases/:releaseId/packing/start Contrast.API.Releases:startPacking,POST /releases/:releaseId/packing/send Contrast.API.Releases:sendPacking,POST /releases/:releaseId/picks Contrast.API.Releases:recordPick,GET /releases/:releaseId/picks Contrast.API.Releases:listPicks,POST /releases/:releaseId/picks/:pickId/undo Contrast.API.Releases:undoPick,GET /shortages Contrast.API.Shortages:listShortages,GET /shortages/:episodeId Contrast.API.Shortages:getShortage,POST /shortages/:episodeId/analyse Contrast.API.Shortages:analyseShortage,GET /shortages/:episodeId/packs Contrast.API.Shortages:getShortagePacks,POST /shortages/:episodeId/decide Contrast.API.Shortages:decideShortage,POST /shortages/:episodeId/retry Contrast.API.Shortages:retryShortage,GET /shortages/:episodeId/product-record Contrast.API.ProductRecord:getProductRecord,POST /shortages/:episodeId/sco-runs Contrast.API.ScoRuns:startScoRun,GET /shortages/:episodeId/sco-runs/latest Contrast.API.ScoRuns:getLatestScoRun,GET /operations/:operationId Contrast.API.Workspace:getOperation,GET /audit Contrast.API.Workspace:listAudit,GET /weather/status Contrast.API.Weather:getWeatherStatus,GET /import/report Contrast.API.Health:getImportReport,POST /weather/decisions/:decisionIssueId/decide Contrast.API.Weather:decideHumidity,POST /weather/decisions/:decisionIssueId/retry Contrast.API.Weather:retryHumidity,POST /receipts/preview Contrast.API.Receipts:previewReceipt,POST /receipts Contrast.API.Receipts:recordReceipt,GET /shipments/:shipmentId Contrast.API.Shipments:getShipment,GET / Contrast.API.Description:getIndex,GET /openapi.json Contrast.API.Description:getOpenApi,GET /docs Contrast.API.Description:getPageAddress,GET /docs/ Contrast.API.Description:getPage,GET /docs/:file Contrast.API.Description:getPageFile,GET /docs/:folder/:file Contrast.API.Description:getPageAsset,GET /discovered/openapi.json Contrast.API.Discovered:getOpenApi,GET /discovered/docs Contrast.API.Discovered:getPageAddress,GET /discovered/docs/ Contrast.API.Discovered:getPage,GET /discovered/docs/:file Contrast.API.Discovered:getPageFile,GET /discovered/docs/:folder/:file Contrast.API.Discovered:getPageAsset,GET /tasks Contrast.API.Tasks:listTasks,GET /tasks/:taskId Contrast.API.Tasks:getTask,GET /calendar Contrast.API.Calendar:getCalendar,GET /rules/last-day Contrast.API.Board:getLastDayReadings,GET /days/next Contrast.API.DayAhead:getDayAhead,GET /orders/:orderId/first Contrast.API.OrderFirst:getOrderFirst,GET /product-held/:group Contrast.API.ProductHeld:getProductHeld,POST /tasks/:taskId/inspected Contrast.API.Inspection:markInspected,GET /suppliers/:supplierId/deliveries Contrast.API.Board:getSupplierDeliveries";

/// The fields an error body may hold.
Parameter ERRORFIELDS = ",code,message,correlationId,currentRevision,details,";

/// The dispatcher the test compiles, for the time of the test, to see the checks of the route table run before a
/// handler. It extends the real dispatcher, so it runs the same code with its own short route table.
Parameter SAMPLEDISPATCH = "Contrast.Test.SampleDispatch";

/// The handler class of <parameter>SAMPLEDISPATCH</parameter>, compiled with it.
Parameter SAMPLEHANDLER = "Contrast.Test.SampleHandler";

/// The route table holds every route once and nothing else, and its checks answer before any handler: an unknown
/// path, the route of a later build and a handler not compiled yet answer 404, a wrong method 405, a body over
/// the limit 413 and a query string over 2,048 bytes 400. A handler's answer, its own Cache-Control, a path parameter
/// and an error it lets through (500) are seen through a dispatcher and a handler class the test compiles under its
/// own names, so no class of the product can turn these cases off. The request line is written at debug for a read
/// and at info for a change.
Method TestRouteTable()
{
	New %request, %response
	Set want = "" For i = 1:1:$Length(..#ROUTES, ",") { Set want($Piece(..#ROUTES, ",", i)) = "" }
	Set xdata = ##class(%Dictionary.CompiledXData).%OpenId("Contrast.API.Dispatch||UrlMap")
	If '$$$AssertTrue($IsObject(xdata), "the route table is compiled") Quit
	Set sc = ##class(%XML.TextReader).ParseStream(xdata.Data, .reader)
	If '$$$AssertStatusOK(sc, "the route table is XML") Quit
	Set count = 0
	While reader.Read() {
		Continue:(reader.NodeType '= "element")||(reader.LocalName '= "Route")
		Do reader.MoveToAttributeName("Url") Set url = reader.Value
		Do reader.MoveToAttributeName("Method") Set method = reader.Value
		Do reader.MoveToAttributeName("Call") Set call = reader.Value
		Set line = method_" "_url_" "_call, count = count + 1
		Do $$$AssertTrue($Data(want(line)), "the route "_line_" is a route of the table, once")
		Kill want(line)
		Do $$$AssertTrue(call '[ "Test", "no test hook is a route: "_call)
	}
	Do $$$AssertEquals(count, $Length(..#ROUTES, ","), "the table holds "_$Length(..#ROUTES, ",")_" routes")
	Set line = "" For { Set line = $Order(want(line)) Quit:line=""  Do $$$AssertFailure("the route table lacks "_line) }

	// Unknown paths, /ask among them (an address the API does not have), and a wrong method.
	For path = "/nothing", "/ask", "/health", "/health/live/" {
		For method = "GET", "POST" {
			Do ..Dispatch(method, path, , , , .resp, .body)
			Do ..AssertError(resp, body, 404, "not_found", method_" "_path)
		}
	}
	Do ..Dispatch("POST", "/health/live", , , , .resp, .body)
	Do ..AssertError(resp, body, 405, "method_not_allowed", "POST /health/live")
	Do $$$AssertEquals(resp.GetHeader("Allow"), "GET, HEAD", "and its Allow header names the methods the path takes")
	For path = "/receipts", "/receipts/preview" {
		Do ..Dispatch("GET", path, , , , .resp, .body)
		Do ..AssertError(resp, body, 405, "method_not_allowed", "GET "_path)
		Do $$$AssertEquals(resp.GetHeader("Allow"), "POST", "and its Allow header names POST")
		Do ..Dispatch("HEAD", path, , , , .resp, .body)
		Do ..AssertError(resp, body, 405, "method_not_allowed", "HEAD "_path)
	}
	Do ..Dispatch("DELETE", "/releases", , , , .resp, .body)
	Do ..AssertError(resp, body, 405, "method_not_allowed", "DELETE /releases")
	Do $$$AssertEquals(resp.GetHeader("Allow"), "GET, HEAD, POST", "and its Allow header names every method the path takes")
	Do ..Dispatch("OPTIONS", "/releases", , , , .resp, .body)
	Do ..AssertError(resp, body, 405, "method_not_allowed", "OPTIONS /releases")
	Do ..Dispatch("GET", "/nothing", , , , .resp, .body)
	Do $$$AssertEquals(resp.GetHeader("Allow"), "", "an unknown path names no method")

	// HEAD is answered as GET on a path that takes GET: the same status and headers.
	Do ..Dispatch("HEAD", "/health/live", , , , .resp, .body)
	Do $$$AssertEquals(+resp.Status_" "_resp.GetHeader("Allow"), "200 ", "HEAD on a path that takes GET answers as GET does")
	Do $$$AssertTrue(resp.GetHeader("X-Correlation-Id") '= "", "with the headers of every answer")
	Do ..Dispatch("HEAD", "/nothing", , , , .resp, .body)
	Do ..AssertError(resp, body, 404, "not_found", "HEAD on an unknown path")
	// A read that resolves a workspace takes HEAD as it takes GET: no change marker is asked of it.
	Do ..Dispatch("HEAD", "/workspace", , , , .resp, .body)
	Do $$$AssertEquals(+resp.Status_" "_%request.Method, "200 HEAD", "HEAD on a workspace's read answers 200, and the request reads HEAD again afterwards")

	// The API's own address says where its page and its description are, and the version installed.
	Do ..Dispatch("GET", "/", , , , .resp, .body)
	If $$$AssertTrue((+resp.Status = 200) && $IsObject(body), "the API's own address answers JSON") {
		Do $$$AssertEquals(body.%ToJSON(), {"docs": "/contrast/api/v1/docs/", "openapi": "/contrast/api/v1/openapi.json", "version": ($Get(^Contrast.Config("version")))}.%ToJSON(), "the page's address, the description's and the version")
	}
	Do ..Dispatch("POST", "/", , , , .resp, .body)
	Do ..AssertError(resp, body, 405, "method_not_allowed", "POST on the API's own address")

	// The correlation id: a well-formed one comes back unchanged, any other is replaced by a new one.
	Do ..Dispatch("GET", "/nothing", , $ListBuild("X-Correlation-Id", "Abc.def_123-xyz"), , .resp, .body)
	Do $$$AssertEquals(resp.GetHeader("X-Correlation-Id")_" "_body.correlationId, "Abc.def_123-xyz Abc.def_123-xyz", "a sent correlation id comes back unchanged")
	For sent = "short", "has space in it", $Translate($Justify("", 65), " ", "a") {
		Do ..Dispatch("GET", "/nothing", , $ListBuild("X-Correlation-Id", sent), , .resp, .body)
		Do $$$AssertTrue(resp.GetHeader("X-Correlation-Id") ? 1"c-"24(1N,1"a",1"b",1"c",1"d",1"e",1"f"), "a malformed correlation id ("_$Length(sent)_" characters) is replaced by a new one")
	}

	// Through the dispatcher and handler class compiled for the test.
	Set via = ..#SAMPLEDISPATCH
	Set saved = ..SaveSettings("CONTRAST_LOG_LEVEL")
	Try {
		Do ..SampleClasses()
		Do $$$AssertTrue(##class(%Dictionary.CompiledMethod).%ExistsId(via_"||DispatchMap"), "the test's dispatcher is compiled with its own route table")
		Do ..Dispatch("GET", "/sample/status", , , , .resp, .body, via)
		Do $$$AssertEquals(+resp.Status, 200, "a compiled handler answers")
		Do $$$AssertEquals(body.answered, "status", "the route forwards to its handler")
		Do $$$AssertEquals(resp.GetHeader("Cache-Control"), "private, no-cache", "a handler's own Cache-Control replaces the default")
		Do $$$AssertEquals(resp.GetHeader("X-Content-Type-Options")_" "_resp.ContentType_"; charset="_resp.CharSet, "nosniff application/json; charset=utf-8", "every answer carries the content headers")
		Do $$$AssertTrue(resp.GetHeader("X-Correlation-Id") '= "", "every answer carries a correlation id")
		Do ..Dispatch("POST", "/sample/dh-1-ex-fixture-2026121103/decide", , , , .resp, .body, via)
		Do $$$AssertEquals(+resp.Status_" "_body.answered_" "_body.id, "200 decide dh-1-ex-fixture-2026121103", "a path parameter reaches the handler")
		Do $$$AssertEquals(resp.GetHeader("Cache-Control"), "no-store", "with no Cache-Control of its own an answer is no-store")
		Do ..Dispatch("POST", "/sample/raise/decide", , , , .resp, .body, via)
		Do ..AssertError(resp, body, 500, "server_error", "an exception in a handler")
		Do ..Dispatch("POST", "/sample/status/decide", , , , .resp, .body, via)
		Do ..AssertError(resp, body, 500, "server_error", "an error status from a handler")
		Do ..Dispatch("POST", "/sample/status", , , , .resp, .body, via)
		Do ..AssertError(resp, body, 405, "method_not_allowed", "a wrong method on the test's route")

		// Sizes, checked before the handler: the body at and over the limit, the query string at and over 2,048 bytes.
		Set limit = +##class(Contrast.Setup).Setting("CONTRAST_MAX_BODY_BYTES")
		Do $$$AssertTrue(limit > 0, "the body limit is set ("_limit_")")
		Set atLimit = $Translate($Justify("", limit), " ", "a"), overLimit = atLimit_"a"
		Set longQuery = "a="_$Translate($Justify("", 2047), " ", "b")
		Do ..Dispatch("POST", "/sample/x/decide", , , atLimit, .resp, .body, via)
		Do $$$AssertEquals(+resp.Status, 200, "a body of exactly "_limit_" bytes is let through")
		Do ..Dispatch("POST", "/sample/x/decide", , , overLimit, .resp, .body, via)
		Do ..AssertError(resp, body, 413, "too_large", "a body of "_(limit + 1)_" bytes")
		Do ..Dispatch("GET", "/sample/status", "a="_$Translate($Justify("", 2046), " ", "b"), , , .resp, .body, via)
		Do $$$AssertEquals(+resp.Status, 200, "a query string of 2,048 bytes is let through")
		Do ..Dispatch("GET", "/sample/status", longQuery, , , .resp, .body, via)
		Do ..AssertError(resp, body, 400, "bad_request", "a query string of 2,049 bytes")
		Do $$$AssertEquals(body.details.%ToJSON(), "{""field"":""query"",""reason"":""out_of_range""}", "a long query string names the query")
		Do ..Dispatch("GET", "/sample/status", "a="_$Translate($Justify("", 1100), " ", $Char(233)), , , .resp, .body, via)
		Do ..AssertError(resp, body, 400, "bad_request", "a query string of 1,102 characters and 2,202 bytes")

		// A handler that is not compiled answers not_found, whatever the size of the request.
		Do ..Dispatch("POST", "/sample/absent", , , , .resp, .body, via)
		Do ..AssertError(resp, body, 404, "not_found", "a route whose handler is not compiled")
		Do ..Dispatch("POST", "/sample/absent", longQuery, , overLimit, .resp, .body, via)
		Do ..AssertError(resp, body, 404, "not_found", "a route whose handler is not compiled, with a body and a query over their limits")

		// One request line per request: debug for a read answered without an error, info for a change and for any
		// answer of 400 or more.
		Do ..PutSetting("CONTRAST_LOG_LEVEL", "info")
		For case = "GET /sample/status 200", "HEAD /sample/status 200", "OPTIONS /sample/status 405", "POST /sample/x/decide 200", "POST /sample/status 405" {
			Set method = $Piece(case, " ", 1), path = $Piece(case, " ", 2), last = ..LastLogId()
			Do ..Dispatch(method, path, , $ListBuild("X-Correlation-Id", "c-request-line-01"), , .resp, .body, via)
			Set lines = ..LogLines(last, "request")
			If (method = "POST") || (+resp.Status >= 400) {
				Do $$$AssertEquals($ListLength(lines), 1, method_" "_path_" writes one request line at info")
				Set line = ..Parse($ListGet(lines, 1))
				Do $$$AssertTrue($IsObject(line) && ($Piece(line.detail, " ", 1, 3) = (method_" /contrast/api/v1"_path_" "_$Piece(case, " ", 3))) && (line.level = "info") && (line.cid = "c-request-line-01"), "the request line names the method, the path and the status: "_$ListGet(lines, 1))
			} Else {
				Do $$$AssertEquals($ListLength(lines), 0, method_" "_path_", answered "_(+resp.Status)_", writes no request line at info")
			}
		}
	} Catch ex {
		Do $$$AssertFailure("the handler cases raised "_ex.DisplayString())
	}
	Do ..RestoreSettings(saved)
	Do $System.OBJ.Delete(..#SAMPLEDISPATCH, "-d"), $System.OBJ.Delete(..#SAMPLEHANDLER, "-d")
	Do $$$AssertTrue('##class(%Dictionary.ClassDefinition).%ExistsId(..#SAMPLEDISPATCH) && '##class(%Dictionary.ClassDefinition).%ExistsId(..#SAMPLEHANDLER), "the test's classes are removed")
}

/// Compiles the dispatcher and the handler class of <method>TestRouteTable</method>. The dispatcher extends the real
/// one with three routes: a read that sets its own Cache-Control, a change with a path parameter, and a change whose
/// handler method does not exist. The change raises for the id "raise" and returns an error status for "status".
ClassMethod SampleClasses()
{
	Set handler = ..#SAMPLEHANDLER, dispatcher = ..#SAMPLEDISPATCH
	Do $System.OBJ.Delete(dispatcher, "-d"), $System.OBJ.Delete(handler, "-d")
	Set def = ##class(%Dictionary.ClassDefinition).%New(handler)
	Set def.Abstract = 1
	Set m = ##class(%Dictionary.MethodDefinition).%New(handler_":status")
	Set m.ClassMethod = 1, m.ReturnType = "%Status"
	Do m.Implementation.WriteLine(" Do ##class(Contrast.API.Errors).Put(""Cache-Control"", ""private, no-cache"")")
	Do m.Implementation.WriteLine(" Write {""answered"": ""status""}.%ToJSON()")
	Do m.Implementation.WriteLine(" Quit $$$OK")
	Do def.Methods.Insert(m)
	Set m = ##class(%Dictionary.MethodDefinition).%New(handler_":decide")
	Set m.ClassMethod = 1, m.ReturnType = "%Status", m.FormalSpec = "id:%String"
	Do m.Implementation.WriteLine(" If id = ""raise"" Set x = 1 / 0")
	Do m.Implementation.WriteLine(" If id = ""status"" Quit $$$ERROR($$$GeneralError, ""refused"")")
	Do m.Implementation.WriteLine(" Write {""answered"": ""decide"", ""id"": (id)}.%ToJSON()")
	Do m.Implementation.WriteLine(" Quit $$$OK")
	Do def.Methods.Insert(m)
	$$$ThrowOnError(def.%Save())

	Set def = ##class(%Dictionary.ClassDefinition).%New(dispatcher)
	Set def.Super = "Contrast.API.Dispatch"
	Set x = ##class(%Dictionary.XDataDefinition).%New()
	Set x.Name = "UrlMap", x.XMLNamespace = "http://www.intersystems.com/urlmap"
	Do x.Data.WriteLine("<Routes>")
	Do x.Data.WriteLine("<Route Url=""/sample/status"" Method=""GET"" Call="""_handler_":status""/>")
	Do x.Data.WriteLine("<Route Url=""/sample/:id/decide"" Method=""POST"" Call="""_handler_":decide""/>")
	Do x.Data.WriteLine("<Route Url=""/sample/absent"" Method=""POST"" Call="""_handler_":absent""/>")
	Do x.Data.WriteLine("</Routes>")
	Do def.XDatas.Insert(x)
	$$$ThrowOnError(def.%Save())
	$$$ThrowOnError($System.OBJ.Compile(handler_","_dispatcher, "-d"))
}

/// The id of the newest row of the event log, or 0 when it is empty.
ClassMethod LastLogId() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) AS newest FROM Ens_Util.Log")
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): +rs.newest, 1: 0)
}

/// The texts of the event log's rows written by a request after the row <var>after</var> for <var>event</var>,
/// oldest first.
ClassMethod LogLines(after As %Integer, event As %String) As %List
{
	Set out = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? AND SourceClass = 'Contrast.API' AND SourceMethod = ? ORDER BY ID", after, event)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	While rs.%Next() { Set out = out_$ListBuild(rs.Text) }
	Quit out
}

/// A shortage's decision issue is sent with <code>simulated</code> and <code>productSteps</code>, which the API
/// requires of it, or not at all: a decision issue whose row cannot be found makes the read a server error rather than
/// an answer without them. A shortage with no decision issue needs neither. The KPI named on the raise step is the
/// one the product's KPIs are posted with.
Method TestStepsNeedTheRow()
{
	Set shortage = {"episodeId": "se-1-PART999-1", "decisionIssue": {"decisionIssueId": "di-1-PART999-1-r9"}}
	Set sc = ##class(Contrast.API.Shortages).WithSteps("test-api-none", shortage)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "server_error", "a decision issue with no row is a server error")
	Do $$$AssertEquals(shortage.decisionIssue.%GetTypeOf("productSteps")_" "_shortage.decisionIssue.%GetTypeOf("simulated"), "unassigned unassigned", "and gets no half answer")
	Set shortage = {"episodeId": "se-1-PART999-1"}
	Do $$$AssertStatusOK(##class(Contrast.API.Shortages).WithSteps("test-api-none", shortage), "a shortage with no decision issue needs no row")
	Set shortage = {"episodeId": "se-1-PART999-1", "decisionIssue": null}
	Do $$$AssertStatusOK(##class(Contrast.API.Shortages).WithSteps("test-api-none", shortage), "nor one whose decision issue is null")
	// The shortages' parameter is an expression that reads the KPI class's, so this holds while it stays one; it fails
	// if the parameter is ever written as a name of its own that differs.
	Do $$$AssertEquals(##class(Contrast.API.Shortages).#DECISIONKPI, ##class(Contrast.Product.Kpi).#DECISIONKPI, "the raise step names the KPI the product's KPIs are posted with")
}

/// Local mode of the workspace table, and every check of Resolve in its order: the change marker, the key, the
/// scenario, the body, the form of the generation header, a workspace with no row, and the generation check, which
/// writes nothing. It runs on a started instance as well as on one before its first start: the workspace with no row
/// is the base workspace while it has none, and otherwise the monday workspace, enabled for the test; the other checks
/// run on the base workspace, the instance's own when it has one (nothing of it is changed), or one the test writes
/// and removes.
Method TestResolve()
{
	New %request, %response
	Set saved = ..SaveSettings("CONTRAST_DEMO,CONTRAST_SCENARIOS")
	Set stage = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	Set base = ##class(Contrast.Data.Workspace).KeyIdxOpen("base", 0), made = 0
	Set empty = $Select('$IsObject(base): "base", '##class(Contrast.Data.Workspace).KeyIdxExists("monday"): "monday", 1: "")
	Try {
		Do ..PutSetting("CONTRAST_DEMO", "0"), ..PutSetting("CONTRAST_SCENARIOS", "friday")

		// A workspace with no row yet: 503 not_ready, naming the check that fails at this stage.
		If empty = "" {
			Do $$$AssertFailure("both the base and the monday workspaces have rows here, so no workspace without one is left to check")
		} Else {
			If empty = "monday" Do ..PutSetting("CONTRAST_SCENARIOS", "friday,monday")
			Set query = $Select(empty = "monday": "scenario=monday", 1: "")
			Do ..Resolve("GET", query, , , , .ok, .resp, .body)
			Set failed = $Select($IsObject(stage) && (stage.state = "done"): "plan", 1: "data")
			Do ..AssertError(resp, body, 503, "not_ready", "the "_empty_" workspace with no row")
			Do $$$AssertEquals(body.details.failedChecks.%ToJSON(), "["""_failed_"""]", "not_ready names "_failed_" while stage data is "_$Select($IsObject(stage): stage.state, 1: "not recorded"))
			Do $$$AssertEquals(resp.GetHeader("Retry-After"), 5, "not_ready: Retry-After 5")
			If '$IsObject(stage) {
				Set madeStage = ##class(Contrast.Data.InstallStage).%New()
				Set madeStage.stage = "data", madeStage.state = "done", madeStage.attempt = 1, madeStage.moduleVersion = "0.0.0", madeStage.productVersion = "0.0.0"
				Do $$$AssertStatusOK(madeStage.%Save(), "a stage data row done, for the time of the test")
				Do ..Resolve("GET", query, , , , .ok, .resp, .body)
				Do $$$AssertEquals(body.details.failedChecks.%ToJSON(), "[""plan""]", "not_ready names plan once stage data is done")
				Do ##class(Contrast.Data.InstallStage).%DeleteId(madeStage.%Id())
			}
			Do ..PutSetting("CONTRAST_SCENARIOS", "friday")
		}

		If '$IsObject(base) {
			Do ..MakeWorkspace("base", 1, 4)
			Set made = 1, base = ##class(Contrast.Data.Workspace).KeyIdxOpen("base", 0)
		}
		Set g = base.generation, r = base.revision
		Set audits = ..Written("AuditEvent"), keys = ..Written("RequestKey")
		Do ..Resolve("GET", , , , , .ok, .resp, .ws)
		Do $$$AssertTrue(ok, "GET with no scenario resolves")
		Do $$$AssertEquals(ws.workspaceId_" "_ws.kind_" "_ws.scenario_" "_ws.state_" "_ws.generation_" "_ws.revision_" "_ws.readOnly, "base base friday "_base.state_" "_g_" "_r_" 0", "no scenario is friday, the base workspace")
		Do $$$AssertEquals(ws.%GetTypeOf("generation")_" "_ws.%GetTypeOf("revision")_" "_ws.%GetTypeOf("readOnly"), "number number boolean", "the types of the workspace's fields")
		Do $$$AssertEquals($Get(^||Contrast.Request("workspaceId"))_" "_$Get(^||Contrast.Request("generation")), "base "_g, "the request holds the workspace and its generation")
		Do ..Resolve("GET", "scenario=friday", , , , .ok, .resp, .ws)
		Do $$$AssertEquals(ok_" "_ws.workspaceId, "1 base", "scenario=friday is the base workspace")
		Do ..Resolve("GET", "scenario=monday", , , , .ok, .resp, .body)
		Do ..AssertError(resp, body, 404, "not_found", "scenario=monday while only friday is enabled")
		For scenario = "base", "sunday", "", "Friday" {
			Do ..Resolve("GET", "scenario="_scenario, , , , .ok, .resp, .body)
			Do ..AssertError(resp, body, 400, "bad_request", "scenario="_scenario)
			Do $$$AssertEquals(body.details.field_" "_body.details.reason, "scenario out_of_range", "scenario="_scenario_" names the scenario")
		}
		If '##class(Contrast.Data.Workspace).KeyIdxExists("monday") {
			Do ..PutSetting("CONTRAST_SCENARIOS", "friday,monday")
			Do ..Resolve("GET", "scenario=monday", , , , .ok, .resp, .body)
			Do ..AssertError(resp, body, 503, "not_ready", "scenario=monday enabled, with no monday row")
			Do ..PutSetting("CONTRAST_SCENARIOS", "friday")
		}

		// The change marker, then the key.
		Do ..Resolve("POST", , "", , 1, .ok, .resp, .body)
		Do ..AssertError(resp, body, 403, "csrf", "POST without X-Contrast-Request")
		Do ..Resolve("POST", , $ListBuild("X-Contrast-Request", "true"), , , .ok, .resp, .body)
		Do ..AssertError(resp, body, 403, "csrf", "X-Contrast-Request other than 1")
		Do ..Resolve("POST", , ..Change(), , 1, .ok, .resp, .body)
		Do ..AssertError(resp, body, 400, "idempotency_key_required", "a keyed route without Idempotency-Key")
		For key = "not-a-key", "6F9619FF-8B86-4011-B42D-00C04FC964FF", "6f9619ff-8b86-1011-b42d-00c04fc964ff", "6f9619ff-8b86-4011-742d-00c04fc964ff" {
			Do ..Resolve("POST", , ..Change(key), , 1, .ok, .resp, .body)
			Do ..AssertError(resp, body, 400, "bad_request", "Idempotency-Key "_key)
			Do $$$AssertEquals(body.details.field_" "_body.details.reason, "Idempotency-Key malformed", "Idempotency-Key "_key_" is malformed")
		}
		Do ..Resolve("POST", , ..Change(), , , .ok, .resp, .body)
		Do $$$AssertTrue(ok, "a route that is not keyed needs no key")
		Do ..Resolve("GET", , , , , .ok, .resp, .body)
		Do $$$AssertTrue(ok, "GET needs no change marker")

		// The body.
		Do ..Resolve("POST", , ..Change(..Key(1), "text/plain"), "{""a"":1}", 1, .ok, .resp, .body)
		Do ..AssertError(resp, body, 400, "bad_request", "a body that is not application/json")
		Do $$$AssertEquals(body.details.field_" "_body.details.reason, "Content-Type malformed", "the Content-Type is named")
		Do ..Resolve("POST", , ..Change(..Key(1), "application/json; charset=latin1"), "{""a"":1}", 1, .ok, .resp, .body)
		Do ..AssertError(resp, body, 400, "bad_request", "a JSON body in another charset")
		For text = "{""a"":", "[1,2]", """text""", "12", "{""q"":1.5}", "{""q"":1e3}", "{""q"":2.0}" {
			Do ..Resolve("POST", , ..Change(..Key(1)), text, 1, .ok, .resp, .body)
			Do ..AssertError(resp, body, 400, "bad_request", "the body "_text)
			Do $$$AssertEquals(body.details.field_" "_body.details.reason, "body malformed", "the body "_text_" is named")
		}
		Do ..Resolve("POST", , ..Change(..Key(1), "application/json; charset=UTF-8"), "{""b"":[1,2],""a"":""x""}", 1, .ok, .resp, .ws, .body)
		Do $$$AssertTrue(ok, "a JSON object body resolves")
		Do $$$AssertEquals(body.%ToJSON(), "{""b"":[1,2],""a"":""x""}", "the parsed body is returned")
		Set first = $Get(^||Contrast.Request("requestHash"))
		Do $$$AssertTrue(first ? 64(1N,1"a",1"b",1"c",1"d",1"e",1"f"), "requestHash is 64 lower-case hex characters")
		Do $$$AssertEquals($Get(^||Contrast.Request("key")), ..Key(1), "the request holds its key")
		Set want = ##class(Contrast.Engine).Module().canonical."digest_json"("{""body"":{""a"":""x"",""b"":[1,2]},""method"":""POST"",""path"":""/contrast/api/v1/test"",""scenario"":""friday""}")
		Do $$$AssertEquals(first, want, "requestHash is the digest of method, path, scenario and body")
		Do ..Resolve("POST", "scenario=friday", ..Change(..Key(1)), "{ ""a"" : ""x"", ""b"" : [1, 2] }", 1, .ok, .resp, .body)
		Do $$$AssertEquals(^||Contrast.Request("requestHash"), first, "the same body written otherwise gives the same requestHash")
		Do ..Resolve("POST", , ..Change(..Key(1)), "{""a"":""y"",""b"":[1,2]}", 1, .ok, .resp, .body)
		Do $$$AssertTrue(^||Contrast.Request("requestHash") '= first, "another body gives another requestHash")
		Do ..Resolve("POST", , ..Change(..Key(1)), , 1, .ok, .resp, .ws, .body)
		Do $$$AssertEquals(ok_" "_body.%ToJSON(), "1 {}", "a keyed change with no body has an empty body")
		Set want = ##class(Contrast.Engine).Module().canonical."digest_json"("{""body"":null,""method"":""POST"",""path"":""/contrast/api/v1/test"",""scenario"":""friday""}")
		Do $$$AssertEquals(^||Contrast.Request("requestHash"), want, "with no body, body is null in requestHash")
		Do ..Resolve("POST", , ..Change(..Key(1)), "{""a"":1,""a"":2}", 1, .ok, .resp, .ws, .body)
		Do $$$AssertEquals(ok_" "_body.%ToJSON(), "1 {""a"":2}", "a key written twice keeps its last value, as the canonical function reads it")

		// The generation header, on a change only.
		For sent = "0", "-1", "x", "1.0", " 1" {
			Do ..Resolve("POST", , ..Change(, , sent), , , .ok, .resp, .body)
			Do ..AssertError(resp, body, 400, "bad_request", "X-Contrast-Generation "_sent)
			Do $$$AssertEquals(body.details.field_" "_body.details.reason, "X-Contrast-Generation malformed", "X-Contrast-Generation "_sent_" is named")
		}
		Do ..Resolve("POST", , ..Change(, , g), , , .ok, .resp, .body)
		Do $$$AssertTrue(ok, "the current generation goes on")
		Do ..Resolve("POST", , ..Change(, , g + 1), , , .ok, .resp, .body)
		Do ..AssertError(resp, body, 409, "generation_ended", "a generation other than the current one")
		Do $$$AssertEquals(body.details.%ToJSON()_" "_body.currentRevision, "{""currentGeneration"":"_g_"} "_r, "generation_ended names the current generation and revision")
		Do ..Resolve("POST", , ..Change(..Key(1), , g + 1), , 1, .ok, .resp, .ws, .body, 0)
		Do $$$AssertTrue(ok, "with the generation check off, another generation goes on")
		Do ..Resolve("GET", , $ListBuild("X-Contrast-Generation", g + 1), , , .ok, .resp, .body)
		Do $$$AssertTrue(ok, "GET does not check the generation")
		Do $$$AssertEquals(..Written("AuditEvent")_" "_..Written("RequestKey"), audits_" "_keys, "Resolve writes no row, generation_ended included")

		// In demo mode a request names its visitor by the cookie: one with none is asked to open the demo page first.
		Do ..PutSetting("CONTRAST_DEMO", "1")
		Do ..Resolve("GET", , , , , .ok, .resp, .body)
		Do ..AssertError(resp, body, 401, "visitor_required", "a workspace route in demo mode with no visitor's cookie")
	} Catch ex {
		Do $$$AssertFailure("TestResolve raised "_ex.DisplayString())
	}
	Do ..RestoreSettings(saved)
	If made Do ..RemoveWorkspace("base")
	Kill ^||Contrast.Request
}

/// The routes that answer <code>503 not_ready</code> while the base workspace has no row: the workspace routes that
/// list it, <code>POST /workspace</code>, which gives it itself, and the import report.
Parameter NOWORKSPACE = "POST /workspace,GET /workspace,GET /releases,GET /releases/:releaseId,GET /shortages,GET /shortages/:episodeId,GET /operations/:operationId,GET /audit,GET /weather/status,GET /import/report";

/// The error shape with no workspace: on an instance whose stage data is done and whose base workspace has no row
/// (the base workspace and everything written for it taken away after a first start), each route of
/// <parameter>NOWORKSPACE</parameter> called through the gateway as the page calls it answers <code>503
/// not_ready</code> in the error's shape, with a sentence, <code>details.failedChecks</code> <code>["plan"]</code>,
/// <code>Retry-After</code> 5 and the correlation id sent. A route of the list that this build does not serve is
/// named in the log and not called. No call makes the base workspace. It runs after <method>TestResolve</method> on
/// the same instance, which leaves the base workspace without a row as it found it.
Method TestErrorShapeNoWorkspace()
{
	Set stage = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	Set only = " (a precondition, not a fault of the product: this method runs only on fixture F0-bare, stage data done and the base workspace's row removed, after TestResolve; elsewhere it fails here)"
	If '$$$AssertTrue($IsObject(stage) && (stage.state = "done"), "stage data is done"_only) Quit
	If '$$$AssertEquals(##class(Contrast.Data.Workspace).KeyIdxExists("base"), 0, "the base workspace has no row"_only) Quit
	Set routes = ","_..#ROUTES_",", called = 0
	For i = 1:1:$Length(..#NOWORKSPACE, ",") {
		Set route = $Piece(..#NOWORKSPACE, ",", i), method = $Piece(route, " ", 1), path = ..Sample($Piece(route, " ", 2))
		If routes '[ (","_route_" ") {
			Do $$$LogMessage(route_" is not a route of this build, so it is not called")
			Continue
		}
		Set name = method_" "_path, cid = "no-workspace-"_$Translate($ZTimeStamp, ",.")_"-"_i
		Set sc = ..Http(method, path, cid, .status, .headers, .text, $Select(method = "POST": $ListBuild("X-Contrast-Request", "1"), 1: ""))
		If '$$$AssertStatusOK(sc, name_": the gateway answers") Continue
		Set called = called + 1
		Do $$$AssertEquals(status, 503, name_": status")
		Set body = ..Parse(text)
		If '$$$AssertTrue($IsObject(body) && ($ClassName(body) = "%Library.DynamicObject"), name_": the body is a JSON object") Continue
		Do $$$AssertEquals(body.code, "not_ready", name_": code")
		Do ..AssertShape(body, status, $Get(headers("RETRY-AFTER")), name)
		Do $$$AssertEquals($Select($IsObject(body.details) && $IsObject(body.details.failedChecks): body.details.failedChecks.%ToJSON(), 1: ""), "[""plan""]", name_": failedChecks names plan")
		Do $$$AssertEquals($Get(headers("RETRY-AFTER")), 5, name_": Retry-After 5")
		Do $$$AssertEquals(body.correlationId_" "_$Get(headers("X-CORRELATION-ID")), cid_" "_cid, name_": the correlation id sent, in the body and the header")
		Do $$$AssertEquals($ZConvert($Get(headers("CONTENT-TYPE")), "L"), "application/json; charset=utf-8", name_": Content-Type")
	}
	Do $$$AssertTrue(called >= 10, "the routes of the list were called ("_called_")")
	Do $$$AssertEquals(##class(Contrast.Data.Workspace).KeyIdxExists("base"), 0, "no call made the base workspace")
}

/// The rows of <var>table</var> (<code>AuditEvent</code> or <code>RequestKey</code>) a request of
/// <method>Resolve</method> could have written: those of its correlation id, or of the test's first key. Whatever else
/// runs on the instance writes neither.
ClassMethod Written(table As %String) As %Integer
{
	If table = "AuditEvent" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE correlationId = ?", "c-resolve-test-0000000000")
	} Else {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.RequestKey WHERE ""key"" = ?", ..Key(1))
	}
	Do rs.%Next()
	Quit rs.%GetData(1)
}

/// A second holder's Lock waits CONTRAST_LOCK_WAIT_SECONDS and returns 0; once the lock is free it is granted, with
/// the workspace's generation and revision read under it.
Method TestLock()
{
	Set saved = ..SaveSettings("CONTRAST_LOCK_WAIT_SECONDS")
	Set workspaceId = "t-lock-"_$Job
	Try {
		Do ..PutSetting("CONTRAST_LOCK_WAIT_SECONDS", "2")
		Do ..MakeWorkspace(workspaceId, 3, 7)
		Kill ^||Contrast.Request
		Do $$$AssertTrue(##class(Contrast.Workspace).Lock(workspaceId, .generation, .revision), "the lock is granted when free")
		Do $$$AssertEquals(generation_" "_revision, "3 7", "the generation and revision are read under the lock")
		Do $$$AssertEquals($Get(^||Contrast.Request("locked")), workspaceId, "the request holds the lock")
		Do ##class(Contrast.Workspace).Unlock(workspaceId)
		Do $$$AssertEquals($Data(^||Contrast.Request("locked")), 0, "Unlock clears it")

		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.API).HoldLock(workspaceId, 6, $Job)
		Set child = $ZChild
		Do $$$AssertEquals($System.Event.Wait("", 20), 1, "the second holder has the lock")
		Set started = $ZHorolog
		Set granted = ##class(Contrast.Workspace).Lock(workspaceId, .generation, .revision)
		Set waited = $ZHorolog - started
		Do $$$AssertEquals(granted, 0, "Lock returns 0 while another holder has the lock")
		Do $$$AssertTrue((waited >= 1.9) && (waited < 4), "it waited the setting's 2 seconds ("_$FNumber(waited, "", 1)_" s)")
		Do $$$AssertEquals(generation_" "_revision_" "_$Data(^||Contrast.Request("locked")), "  0", "not granted: no generation, no revision, no lock held")
		Do $$$AssertEquals($System.Event.Wait("", 20), 1, "the second holder let the lock go")
		Do $$$AssertTrue(##class(Contrast.Workspace).Lock(workspaceId, .generation, .revision), "then the lock is granted")
		Do ##class(Contrast.Workspace).Unlock(workspaceId)
		Do $$$AssertTrue(##class(Contrast.Workspace).Lock("t-no-row-"_$Job, .generation, .revision), "a workspace with no row can be locked")
		Do $$$AssertEquals(generation_"|"_revision, "|", "with no row, generation and revision are empty")
		Do ##class(Contrast.Workspace).Unlock("t-no-row-"_$Job)
	} Catch ex {
		Do $$$AssertFailure("TestLock raised "_ex.DisplayString())
	}
	Do ..RestoreSettings(saved)
	Do ..RemoveWorkspace(workspaceId)
	Kill ^||Contrast.Request
}

/// Run as a job by <method>TestLock</method>: takes the workspace lock, signals <var>parent</var>, keeps the lock for
/// <var>seconds</var>, lets it go and signals again.
ClassMethod HoldLock(workspaceId As %String, seconds As %Integer, parent As %Integer)
{
	If ##class(Contrast.Workspace).Lock(workspaceId) {
		Do $System.Event.Signal(parent)
		Hang seconds
		Do ##class(Contrast.Workspace).Unlock(workspaceId)
	}
	Do $System.Event.Signal(parent)
}

/// The stored answer of an idempotency key: the same request replays it, byte for byte; another request with the key
/// conflicts; a 429 or a 5xx is not stored; no refusal is stored, also one sent under the lock; an answer stored cut
/// answers server_error; and Remember's rules on the lock, the transaction and a second store.
Method TestReplay()
{
	New %request, %response
	Set workspaceId = "t-replay-"_$Job
	Try {
		Do ..MakeWorkspace(workspaceId, 2, 9)
		Do ..Holder(workspaceId, 2, ..Key(1), "hash-one")
		Do $$$AssertEquals(..Replay(.resp, .text), 1, "an unknown key goes on")
		Do $$$AssertStatusNotOK(##class(Contrast.Workspace).Remember(201, {"x": 1}), "an answer is not stored without the lock")
		Do $$$AssertEquals(..Count("RequestKey", workspaceId), 0, "so no row is written")

		Do ##class(Contrast.Workspace).Lock(workspaceId)
		Set answer = {"releaseId": "rel-2-1", "correlationId": "c-first-request-000000000"}
		Do $$$AssertStatusOK(##class(Contrast.Workspace).Remember(201, answer), "the success answer is stored")
		Do $$$AssertEquals($TLevel, 0, "in a transaction of its own, which is closed")
		Set row = ##class(Contrast.Data.RequestKey).KeyIdxOpen(workspaceId, 2, ..Key(1))
		If $$$AssertTrue($IsObject(row), "the row is written in the request's generation") {
			Do $$$AssertEquals(row.requestHash_" "_row.method_" "_row.path_" "_row.httpStatus_" "_row.truncated, "hash-one POST /contrast/api/v1/test 201 0", "the row holds the request and the answer")
			Do $$$AssertEquals(row.responseBody.Read(), answer.%ToJSON(), "the stored body is the answer")
			Do $$$AssertTrue(row.createdAt ? 4N1"-"2N1"-"2N1" "2N1":"2N1":"2N, "createdAt is set")
		}
		Do $$$AssertStatusOK(##class(Contrast.Workspace).Remember(200, {"other": 1}), "a second store of the key does nothing")
		Kill row
		Do $$$AssertEquals(..Stored(workspaceId, 2, ..Key(1)), answer.%ToJSON(), "and replaces nothing")
		Do ##class(Contrast.Workspace).Unlock(workspaceId)

		Do $$$AssertEquals(..Replay(.resp, .text), 0, "the same key and hash replays")
		Do $$$AssertEquals(+resp.Status_" "_resp.GetHeader("Idempotency-Replayed"), "201 true", "the first status, marked replayed")
		Do $$$AssertEquals(text, answer.%ToJSON(), "the first body, byte for byte")
		Do $$$AssertEquals(resp.GetHeader("X-Correlation-Id"), "c-first-request-000000000", "with the first request's correlation id")
		Do $$$AssertEquals(resp.GetHeader("Cache-Control")_" "_resp.GetHeader("X-Content-Type-Options")_" "_resp.ContentType, "no-store nosniff application/json", "and the headers of every answer")

		Set ^||Contrast.Request("requestHash") = "hash-two"
		Do $$$AssertEquals(..Replay(.resp, .text), 0, "the same key with another hash answers")
		Set body = {}.%FromJSON(text)
		Do ..AssertError(resp, body, 409, "idempotency_conflict", "the same key for another request")
		Do $$$AssertEquals(body.currentRevision, 9, "a 409 carries the workspace row's revision at the time of the answer")
		Do ..SetRevision(workspaceId, 10)
		Do ..Replay(.resp, .text)
		Do $$$AssertEquals({}.%FromJSON(text).currentRevision, 10, "read again at the next answer")

		// A 429 or a 5xx is never stored, whether through Remember or through Send.
		Do ##class(Contrast.Workspace).Lock(workspaceId)
		For status = 429, 500, 502, 503 {
			Do ..Holder(workspaceId, 2, ..Key(status), "h")
			Set ^||Contrast.Request("locked") = workspaceId
			Do $$$AssertStatusOK(##class(Contrast.Workspace).Remember(status, {"code": "x"}), status_" is not stored")
			Do $$$AssertTrue('##class(Contrast.Data.RequestKey).KeyIdxExists(workspaceId, 2, ..Key(status)), "no row for "_status)
		}
		For code = "rate_limited", "server_error", "workspace_busy" {
			Do ..Holder(workspaceId, 2, ..Key(2), "h")
			Set ^||Contrast.Request("locked") = workspaceId
			Do ..Answer(code, "", "", .resp, .body)
			Do $$$AssertTrue('##class(Contrast.Data.RequestKey).KeyIdxExists(workspaceId, 2, ..Key(2)), "Send does not store "_code)
		}

		// A refusal sent under the lock is not stored, so the same request sent again is checked again.
		Do ..Holder(workspaceId, 2, ..Key(3), "hash-three")
		Set ^||Contrast.Request("locked") = workspaceId
		Do ..Answer("invalid_state", {"state": "cancelled", "allowed": ["released"]}, "", .resp, .refusal)
		Do $$$AssertTrue('##class(Contrast.Data.RequestKey).KeyIdxExists(workspaceId, 2, ..Key(3)), "Send stores no refusal given under the lock")
		Do $$$AssertStatusOK(##class(Contrast.Workspace).Remember(409, refusal), "Remember answers OK for a refusal")
		Do $$$AssertTrue('##class(Contrast.Data.RequestKey).KeyIdxExists(workspaceId, 2, ..Key(3)), "and stores none")
		Do ##class(Contrast.Workspace).Unlock(workspaceId)
		Do ..Holder(workspaceId, 2, ..Key(3), "hash-three")
		Do $$$AssertEquals(..Replay(.resp, .text), 1, "the same request sent again goes on, to be checked again")
		Do ..Holder(workspaceId, 2, ..Key(4), "hash-four")
		Do ..Answer("invalid_state", "", "", .resp, .body)
		Do $$$AssertTrue('##class(Contrast.Data.RequestKey).KeyIdxExists(workspaceId, 2, ..Key(4)), "a refusal given before the lock is not stored")

		// In the caller's transaction, a row goes with the caller's rollback; and another generation may be named.
		Do ..Holder(workspaceId, 2, ..Key(5), "hash-five")
		Do ##class(Contrast.Workspace).Lock(workspaceId)
		TStart
		Do $$$AssertStatusOK(##class(Contrast.Workspace).Remember(200, {"a": 1}), "stored inside the caller's transaction")
		Do $$$AssertEquals($TLevel, 1, "without a transaction of its own")
		TRollback 1
		Do $$$AssertTrue('##class(Contrast.Data.RequestKey).KeyIdxExists(workspaceId, 2, ..Key(5)), "and rolled back with it")
		Do $$$AssertStatusOK(##class(Contrast.Workspace).Remember(200, {"a": 1}, 3), "stored for the generation passed")
		Do $$$AssertTrue(##class(Contrast.Data.RequestKey).KeyIdxExists(workspaceId, 3, ..Key(5)) && '##class(Contrast.Data.RequestKey).KeyIdxExists(workspaceId, 2, ..Key(5)), "in that generation only")

		// An answer over 131,072 characters is stored cut, and its replay is server_error.
		Do ..Holder(workspaceId, 2, ..Key(6), "hash-six")
		Set ^||Contrast.Request("locked") = workspaceId
		Set long = {"text": ($Translate($Justify("", 140000), " ", "z"))}
		Do $$$AssertStatusOK(##class(Contrast.Workspace).Remember(200, long), "an over-long answer is stored")
		Set row = ##class(Contrast.Data.RequestKey).KeyIdxOpen(workspaceId, 2, ..Key(6))
		If $$$AssertTrue($IsObject(row), "its row exists") {
			Do $$$AssertEquals(row.truncated_" "_row.responseBody.Size, "1 131072", "cut to 131,072 characters and marked truncated")
		}
		Set row = ##class(Contrast.Data.RequestKey).KeyIdxOpen(workspaceId, 2, ..Key(1))
		Do $$$AssertEquals(row.truncated, 0, "an answer within the limit is not marked")
		Do ##class(Contrast.Workspace).Unlock(workspaceId)
		Do $$$AssertEquals(..Replay(.resp, .text), 0, "the cut answer answers")
		Do ..AssertError(resp, {}.%FromJSON(text), 500, "server_error", "the replay of a cut answer")

		// No key: nothing to replay and nothing to store.
		Do ..Holder(workspaceId, 2, "", "")
		Set ^||Contrast.Request("locked") = workspaceId
		Set before = ..Count("RequestKey", workspaceId)
		Do $$$AssertEquals(..Replay(.resp, .text), 1, "a request with no key goes on")
		Do $$$AssertStatusOK(##class(Contrast.Workspace).Remember(200, {"a": 1}), "and Remember does nothing")
		Do $$$AssertEquals(..Count("RequestKey", workspaceId), before, "no row")
	} Catch ex {
		Do $$$AssertFailure("TestReplay raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Do ..Delete("RequestKey", workspaceId)
	Do ..RemoveWorkspace(workspaceId)
	Kill ^||Contrast.Request
}

/// Enqueue: the id, the columns it sets, each replacement of a queued row, the two routes on which it writes nothing,
/// the rollback with the caller, and the refusal outside a transaction.
Method TestEnqueue()
{
	Set saved = ..SaveSettings("CONTRAST_PACKING_ROUTE,CONTRAST_RESERVATION_MIRROR")
	Set ws = "t-enqueue-"_$Job, cid = "c-0123456789abcdef01234567"
	Try {
		Do ..PutSetting("CONTRAST_PACKING_ROUTE", "workflow"), ..PutSetting("CONTRAST_RESERVATION_MIRROR", "1")
		Set raised = 0
		Try {
			Do ##class(Contrast.Handoff).Enqueue(ws, 1, "decision_issue_raise", "decision_issue", "di-1", "", cid)
		} Catch {
			Set raised = 1
		}
		Do $$$AssertTrue(raised, "outside a transaction Enqueue throws")
		Do $$$AssertEquals(..Count("Handoff", ws), 0, "and writes nothing")

		TStart
		Set before = $ZDateTime($ZTimeStamp, 3, 1, 0)
		Set first = ##class(Contrast.Handoff).Enqueue(ws, 1, "packing_task_create", "packing_task", "pk-1-1", {"release": "rel-1-1", "b": [2, 1]}, cid)
		Set after = $ZDateTime($ZTimeStamp, 3, 1, 0)
		Do $$$AssertEquals(first, "ho-1-1", "the first id of the generation")
		Set row = ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, first)
		Do $$$AssertEquals(row.state_" "_row.attempts_" "_row.generation_" "_row.targetGeneration_" "_row.kind_" "_row.objectType_" "_row.objectId_" "_row.correlationId, "queued 0 1 1 packing_task_create packing_task pk-1-1 "_cid, "the row's columns")
		Do $$$AssertEquals(row.payload, "{""b"":[2,1],""release"":""rel-1-1""}", "the payload as canonical JSON")
		Do $$$AssertTrue(((row.createdAt ] before) || (row.createdAt = before)) && ((after ] row.createdAt) || (row.createdAt = after)), "createdAt is the writing instant ("_row.createdAt_")")
		Do $$$AssertEquals(row.nextAttemptAt, row.createdAt, "the first nextAttemptAt is the writing instant")
		Do $$$AssertEquals(row.claimedAt_row.deliveredAt_row.firstAttemptAt_row.productRef_row.lastError_row.replacedById, "", "the worker's columns are empty")
		Set start = ##class(Contrast.Handoff).Enqueue(ws, 1, "packing_task_start", "packing_task", "pk-1-1", "", cid)
		Do $$$AssertEquals(start_" "_##class(Contrast.Data.Handoff).KeyIdxOpen(ws, start).payload, "ho-1-2 {}", "the next id; an empty payload is {}")
		Set other = ##class(Contrast.Handoff).Enqueue(ws, 1, "packing_task_create", "packing_task", "pk-1-2", "", cid)
		Set cancel = ##class(Contrast.Handoff).Enqueue(ws, 1, "packing_task_cancel", "packing_task", "pk-1-1", "", cid)
		Do $$$AssertEquals(..State(ws, first)_" "_..State(ws, start)_" "_..State(ws, other)_" "_..State(ws, cancel), "cancelled cancelled queued queued", "packing_task_cancel cancels the queued create and start of its packing task only")
		Do $$$AssertEquals(..Replaced(ws, first)_" "_..Replaced(ws, start)_" "_..Replaced(ws, other), cancel_" "_cancel_" ", "each names the row that replaced it")

		For kind = "reservation_mirror", "decision_flag_sync", "humidity_flag_sync" {
			Set type = $Case(kind, "reservation_mirror": "product_lot", "decision_flag_sync": "product_part", : "product_location")
			Set one = ##class(Contrast.Handoff).Enqueue(ws, 1, kind, type, "obj-a", "", cid)
			Set elsewhere = ##class(Contrast.Handoff).Enqueue(ws, 1, kind, type, "obj-b", "", cid)
			Set two = ##class(Contrast.Handoff).Enqueue(ws, 1, kind, type, "obj-a", "", cid)
			Do $$$AssertEquals(..State(ws, one)_" "_..Replaced(ws, one)_" "_..State(ws, elsewhere)_" "_..State(ws, two), "cancelled "_two_" queued queued", kind_" replaces a queued earlier row of the same object only")
			Do ..SetState(ws, two, "running")
			Set three = ##class(Contrast.Handoff).Enqueue(ws, 1, kind, type, "obj-a", "", cid)
			Do $$$AssertEquals(..State(ws, two)_" "_..State(ws, three), "running queued", kind_" leaves a row that is not queued")
		}
		Set raise1 = ##class(Contrast.Handoff).Enqueue(ws, 1, "decision_issue_raise", "decision_issue", "di-1", "", cid)
		Set raise2 = ##class(Contrast.Handoff).Enqueue(ws, 1, "decision_issue_raise", "decision_issue", "di-1", "", cid)
		Do $$$AssertEquals(..State(ws, raise1)_" "_..State(ws, raise2), "queued queued", "a second decision_issue_raise cancels nothing")
		Set late = ##class(Contrast.Handoff).Enqueue(ws, 2, "decision_task_cancel", "decision_issue", "di-1", "", cid, 1)
		Set row = ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, late)
		Do $$$AssertEquals(late_" "_row.generation_" "_row.targetGeneration, "ho-2-1 2 1", "a hand-off for an earlier generation: its own counter and its target")

		// The two routes on which no row is written.
		Do ..PutSetting("CONTRAST_PACKING_ROUTE", "table")
		Set count = ..Count("Handoff", ws)
		For kind = "packing_task_create", "packing_task_start", "packing_task_cancel" {
			Do $$$AssertEquals(##class(Contrast.Handoff).Enqueue(ws, 1, kind, "packing_task", "pk-1-9", "", cid), "", kind_" with the table route writes no row")
		}
		Do $$$AssertTrue(##class(Contrast.Handoff).Enqueue(ws, 1, "reservation_mirror", "product_lot", "obj-c", "", cid) '= "", "the table route does not stop the mirror")
		Do ..PutSetting("CONTRAST_RESERVATION_MIRROR", "0")
		Do $$$AssertEquals(##class(Contrast.Handoff).Enqueue(ws, 1, "reservation_mirror", "product_lot", "obj-d", "", cid), "", "reservation_mirror with the mirror off writes no row")
		Do $$$AssertTrue(##class(Contrast.Handoff).Enqueue(ws, 1, "decision_flag_sync", "product_part", "obj-e", "", cid) '= "", "other kinds are written")
		Do $$$AssertEquals(..Count("Handoff", ws), count + 2, "only the two other rows were written")

		Set raised = 0
		Try {
			Do ##class(Contrast.Handoff).Enqueue(ws, 1, "no_such_kind", "decision_issue", "di-1", "", cid)
		} Catch {
			Set raised = 1
		}
		Do $$$AssertTrue(raised, "an unknown kind throws")
		TRollback 1
		Do $$$AssertEquals(..Count("Handoff", ws), 0, "every row goes with the caller's rollback")
	} Catch ex {
		Do $$$AssertFailure("TestEnqueue raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Do ..RestoreSettings(saved)
	Do ..Delete("Handoff", ws)
	Kill ^Contrast.Seq(ws)
}

/// The product's record of a shortage (<code>GET /shortages/{episodeId}/product-record</code>), called through the
/// gateway on the first shortage episode with a decision issue of the base workspace's current generation (an earlier
/// generation's episode, left by a reset, is answered not found): the record of its current decision
/// issue, with every member of the answer and nothing kept by a cache, the same when that issue is named; a malformed
/// <code>decisionIssueId</code>, an unknown query parameter, a decision issue the episode does not have, and an
/// episode the workspace does not have, each as an error of the API's shape.
Method TestProductRecordRoute()
{
	Set base = ##class(Contrast.Data.Workspace).KeyIdxOpen("base", 0)
	If '$$$AssertTrue($IsObject(base), "the base workspace has a row") Quit
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 id, lastDecisionIssueId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = 'base' AND generation = ? AND lastDecisionIssueId IS NOT NULL ORDER BY partId, id", base.generation)
	If '$$$AssertTrue(rs.%Next(), "the base workspace's generation "_base.generation_" has a shortage episode with a decision issue") Quit
	Set episodeId = rs.id, issueId = rs.lastDecisionIssueId, path = "/shortages/"_episodeId_"/product-record"
	Set members = "context,decisionIssueId,state,simulated,productIssueUid,answered,readAt,lastAnsweredAt,issue,analysis,task"
	For query = "", "?decisionIssueId="_issueId {
		Set name = "GET "_path_query
		Set sc = ..Http("GET", path_query, "c-record-route-"_$Length(query), .status, .headers, .text)
		If '$$$AssertStatusOK(sc, name_": the gateway answers") Continue
		Do $$$AssertEquals(status, 200, name_": status")
		Set body = ..Parse(text)
		If '$$$AssertTrue($IsObject(body), name_": the body is JSON") Continue
		Do $$$AssertEquals(..Keys(body), members, name_": every member of the record, in order, and no other")
		Do $$$AssertEquals(body.decisionIssueId_" "_body.%GetTypeOf("answered")_" "_body.%GetTypeOf("simulated"), issueId_" boolean boolean", name_": the episode's current decision issue")
		Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "no-store", name_": kept by no cache")
	}
	Set cases = $ListBuild(
		$ListBuild(path_"?decisionIssueId=di-x", 400, "bad_request", "decisionIssueId"),
		$ListBuild(path_"?foo=1", 400, "bad_request", "foo"),
		$ListBuild(path_"?decisionIssueId=di-1-PART999-1-r1", 404, "not_found", ""),
		$ListBuild("/shortages/se-1-PART999-1/product-record", 404, "not_found", ""))
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i), name = "GET "_$List(case, 1)
		Set sc = ..Http("GET", $List(case, 1), "c-record-route-e"_i, .status, .headers, .text)
		If '$$$AssertStatusOK(sc, name_": the gateway answers") Continue
		Do $$$AssertEquals(status, $List(case, 2), name_": status")
		Set body = ..Parse(text)
		If '$$$AssertTrue($IsObject(body), name_": the body is JSON") Continue
		Do $$$AssertEquals(body.code, $List(case, 3), name_": code")
		Do ..AssertSchema(body, status, name)
		If $List(case, 4) '= "" Do $$$AssertEquals(body.details.field, $List(case, 4), name_": the parameter named")
	}
}

/// The error shape of every route built so far, called through the gateway as a browser calls it: an unknown path,
/// a wrong method on a built route, each route whose handler is not compiled yet, and the import report before the
/// base workspace exists. Every body is checked against the API's Error schema field by field.
Method TestErrorShape()
{
	Set cases = $ListBuild($ListBuild("GET", "/no/such/route", 404, "not_found"), $ListBuild("POST", "/health/live", 405, "method_not_allowed"))
	Set cases = cases_$ListBuild($ListBuild("GET", "/ask", 404, "not_found"), $ListBuild("POST", "/ask", 404, "not_found"))
	Set cases = cases_$ListBuild($ListBuild("GET", "/receipts", 405, "method_not_allowed"), $ListBuild("GET", "/receipts/preview", 405, "method_not_allowed"))
	For i = 1:1:$Length(..#ROUTES, ",") {
		Set route = $Piece(..#ROUTES, ",", i), call = $Piece(route, " ", 3)
		If '##class(%Dictionary.CompiledMethod).%ExistsId($Piece(call, ":", 1)_"||"_$Piece(call, ":", 2)) {
			Set cases = cases_$ListBuild($ListBuild($Piece(route, " ", 1), ..Sample($Piece(route, " ", 2)), 404, "not_found"))
		}
	}
	If '##class(Contrast.Data.Workspace).KeyIdxExists("base") && ##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.API.Health||getImportReport") {
		Set stage = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
		Set cases = cases_$ListBuild($ListBuild("GET", "/import/report", 503, "not_ready", $Select($IsObject(stage) && (stage.state = "done"): "plan", 1: "data")))
	}
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i), method = $List(case, 1), path = $List(case, 2), name = method_" "_path
		Set cid = "shape-"_$Translate($ZTimeStamp, ",.")_"-"_i
		Set sc = ..Http(method, path, cid, .status, .headers, .text)
		If '$$$AssertStatusOK(sc, name_": the gateway answers") Continue
		Do $$$AssertEquals(status, $List(case, 3), name_": status")
		Try {
			Set body = {}.%FromJSON(text)
		} Catch {
			Set body = ""
		}
		If '$$$AssertTrue($IsObject(body) && ($ClassName(body) = "%Library.DynamicObject"), name_": the body is a JSON object") Continue
		Do $$$AssertEquals(body.code, $List(case, 4), name_": code")
		Do ..AssertSchema(body, status, name)
		Do $$$AssertEquals($Get(headers("X-CORRELATION-ID")), cid, name_": a sent correlation id comes back unchanged")
		Do $$$AssertEquals(body.correlationId, $Get(headers("X-CORRELATION-ID")), name_": correlationId equals the header")
		Do $$$AssertEquals($ZConvert($Get(headers("CONTENT-TYPE")), "L"), "application/json; charset=utf-8", name_": Content-Type")
		Do $$$AssertEquals($Get(headers("X-CONTENT-TYPE-OPTIONS"))_" "_$Get(headers("CACHE-CONTROL")), "nosniff no-store", name_": X-Content-Type-Options and Cache-Control")
		If (status = 429) || (status = 503) Do $$$AssertTrue($Get(headers("RETRY-AFTER")) ? 1.N, name_": Retry-After is set")
		If $ListLength(case) > 4 {
			Do $$$AssertEquals(body.details.failedChecks.%ToJSON(), "["""_$List(case, 5)_"""]", name_": failedChecks")
			Do $$$AssertEquals($Get(headers("RETRY-AFTER")), 5, name_": Retry-After 5")
		}
	}
}

/// The error answers of the description that are not errors: the readiness route answers its 503 with its own body,
/// the readiness answer, which names the checks that fail.
Parameter OWNBODY = "GET /health/ready 503";

/// Every error code answered in the one error shape of the description, on an instance whose base workspace is ready.
/// First the description as the gateway serves it (<code>GET /openapi.json</code>): its error codes are exactly those
/// of <parameter>CODES</parameter>; its <code>Error</code> holds exactly the fields of
/// <parameter>ERRORFIELDS</parameter>, no other, and needs <code>code</code>, <code>message</code> and
/// <code>correlationId</code>; every error answer of every operation but those of <parameter>OWNBODY</parameter> is an
/// <code>Error</code> or built on one; and only the answers of 429 and 503 name <code>Retry-After</code>. Then every
/// operation of the description is called through the gateway with each error case it lists that a request gives on
/// this instance without its data being changed (<method>RouteCases</method>), and the codes no such case reaches
/// through a request to a real route where this instance gives them (<method>ShapeCases</method>). Every code of
/// <parameter>CODES</parameter> no request reaches here (the demo's, the quotas', a busy or stopped workspace, a product
/// call that fails, and the conflicts of a route's own state, which each route's tests give) is answered by
/// <class>Contrast.API.Errors</class> in this process, the one writer of every route's errors. Each answer has
/// the code's status and the code, a message that is a sentence, <code>currentRevision</code> on a 409 only,
/// <code>details</code> only for a code of <parameter>DETAILCODES</parameter>, and <code>Retry-After</code> in whole
/// seconds on a 429 or a 503 only. It writes no row and changes no setting, and it holds no workspace's lock, so the
/// work the instance does by itself meanwhile is not held up.
Method TestErrorShapeAll()
{
	Set codes = ""
	For i = 1:1:$Length(..#CODES, ",") {
		Set pair = $Piece(..#CODES, ",", i), status($Piece(pair, ":", 1)) = $Piece(pair, ":", 2)
		Set codes = codes_$ListBuild($Piece(pair, ":", 1))
	}

	// The description the gateway serves.
	Set sc = ..Http("GET", "/openapi.json", "shape-all-description", .httpStatus, .headers, .text)
	If '$$$AssertStatusOK(sc, "the gateway serves the description") Quit
	Set doc = ..Parse(text)
	If '$$$AssertTrue((httpStatus = 200) && $IsObject(doc) && $IsObject(doc.components), "GET /openapi.json answers 200 with the description: "_httpStatus) Quit
	Set enum = doc.components.schemas.ErrorCode.enum, described = ""
	If $IsObject(enum) {
		Set iter = enum.%GetIterator()
		While iter.%GetNext(, .code) { Set described = described_$ListBuild(code) }
	}
	Do $$$AssertEquals(..Sorted(described), ..Sorted(codes), "the description's error codes are those of CODES")
	Set error = doc.components.schemas.Error
	If $$$AssertTrue($IsObject(error) && $IsObject(error.properties), "the description has its Error") {
		Set fields = "", iter = error.properties.%GetIterator()
		While iter.%GetNext(.field) { Set fields = fields_$ListBuild(field) }
		Do $$$AssertEquals(..Sorted(fields), ..Sorted($ListFromString($Extract(..#ERRORFIELDS, 2, *-1))), "its fields are those of ERRORFIELDS")
		Do $$$AssertEquals($Select($IsObject(error.required): error.required.%ToJSON(), 1: ""), "[""code"",""message"",""correlationId""]", "it needs code, message and correlationId")
		Do $$$AssertEquals(error.%GetTypeOf("additionalProperties")_" "_error.additionalProperties, "boolean 0", "and it allows no other field")
	}
	Set answers = 0, faults = ""
	Set paths = doc.paths.%GetIterator()
	While paths.%GetNext(.path, .operations) {
		Set each = operations.%GetIterator()
		While each.%GetNext(.method, .operation) {
			If '$IsObject(operation) || '$IsObject(operation.responses) Continue
			Set responses = operation.responses.%GetIterator()
			While responses.%GetNext(.code, .response) {
				If code < 400 Continue
				Set where = $ZConvert(method, "U")_" "_path_" "_code
				If (","_..#OWNBODY_",") [ (","_where_",") Continue
				Set answers = answers + 1, response = ..Resolved(doc, response)
				Set schema = $Select($IsObject(response) && $IsObject(response.content) && $IsObject(response.content.%Get("application/json")): response.content.%Get("application/json").schema, 1: "")
				If '..OnError(doc, schema) Set faults = faults_$ListBuild(where_" is not an Error")
				Set retry = $IsObject(response) && $IsObject(response.headers) && response.headers.%IsDefined("Retry-After")
				If retry '= ((code = 429) || (code = 503)) Set faults = faults_$ListBuild(where_$Select(retry: " names", 1: " does not name")_" Retry-After")
			}
		}
	}
	Do $$$AssertTrue(answers > 100, "the description lists the error answers of its operations ("_answers_")")
	Do $$$AssertTrue(faults = "", "every error answer of every operation is an Error, and only 429 and 503 name Retry-After: "_$Select(faults = "": "none differs", 1: $ListToString(faults, "; ")))

	// Every operation with each error case it lists that a request gives here, then the codes no such case reaches.
	Set cases = ..RouteCases(doc, .operations)
	Do $$$AssertTrue(operations > 30, "the error cases of "_operations_" operations of the description are called ("_$ListLength(cases)_" requests)")
	Set cases = cases_..ShapeCases()
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i), code = $List(case, 1), method = $List(case, 2), path = $List(case, 3), body = $List(case, 4)
		Kill extra
		Set extra("X-Correlation-Id") = "c-shape-all-"_i
		For h = 1:2:$ListLength($List(case, 5)) { Set extra($List($List(case, 5), h)) = $List($List(case, 5), h + 1) }
		Set name = code_" by "_method_" "_path
		Set got = ##class(Contrast.Test.Release).Http(method, path, body, $Select($ListLength(case) > 5: $List(case, 6), 1: ""), .extra, .answer, .headers, .text)
		If '$$$AssertEquals(got_" "_$Select($IsObject(answer): answer.code, 1: ""), status(code)_" "_code, name_": "_$Extract(text, 1, 300)) Continue
		Set done(code) = ""
		Do ..AssertShape(answer, got, $Get(headers("RETRY-AFTER")), name)
		Do $$$AssertEquals(answer.correlationId_" "_$Get(headers("X-CORRELATION-ID")), extra("X-Correlation-Id")_" "_extra("X-Correlation-Id"), name_": the request's correlation id, in the body and the header")
	}

	// Every other code as Contrast.API.Errors answers it for a route.
	Kill ^||Contrast.Request
	Set ^||Contrast.Request("cid") = "c-shape-all-in-process"
	For i = 1:1:$ListLength(codes) {
		Set code = $List(codes, i)
		Continue:$Data(done(code))
		Do ..Answer(code, ..ShapeDetails(code), "", .resp, .body)
		Do $$$AssertEquals(+resp.Status_" "_body.code, status(code)_" "_code, code_" in this process")
		Do ..AssertShape(body, +resp.Status, resp.GetHeader("Retry-After"), code_" in this process")
		Do ..AssertHeaders(resp, code)
	}
	Kill ^||Contrast.Request
}

/// The requests of <method>TestErrorShapeAll</method> that give an error code through the gateway on an instance whose
/// base workspace is ready, none of which changes its data: <code>$ListBuild(code, method, path, body, headers,
/// key)</code>, where <var>body</var> is JSON text, since a list holds no object, and <var>headers</var> is a list of
/// name and value pairs (an empty value leaves the header out).
ClassMethod ShapeCases() As %List
{
	Set marker = $ListBuild("X-Contrast-Request", "1"), plan = ..Value("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", "base")
	Set short = ..Value("SELECT TOP 1 orderId FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state NOT IN ('ready', 'released') ORDER BY position", "base", plan)
	Set big = "{""selection"": ""due_now"""_$Justify("", +##class(Contrast.Setup).Setting("CONTRAST_MAX_BODY_BYTES"))_"}", due = {"selection": "due_now"}.%ToJSON()
	Set cases = $ListBuild($ListBuild("bad_request", "GET", "/releases?limit=0", "", ""))
	Set cases = cases_$ListBuild($ListBuild("idempotency_key_required", "POST", "/releases", "", marker))
	Set cases = cases_$ListBuild($ListBuild("csrf", "POST", "/releases/preview", due, $ListBuild("X-Contrast-Request", "")))
	Set cases = cases_$ListBuild($ListBuild("not_found", "GET", "/releases/rel-1-999", "", ""))
	Set cases = cases_$ListBuild($ListBuild("method_not_allowed", "PUT", "/releases", "", marker))
	Set cases = cases_$ListBuild($ListBuild("preview_expired", "POST", "/releases", {"previewToken": ("pv-"_$Translate($Justify("", 32), " ", "0"))}.%ToJSON(), marker, ..Key(51)))
	Set cases = cases_$ListBuild($ListBuild("generation_ended", "POST", "/releases/rel-1-999/cancel", "", marker_$ListBuild("X-Contrast-Generation", "999999999"), ..Key(52)))
	Set cases = cases_$ListBuild($ListBuild("too_large", "POST", "/releases/preview", big, marker))
	If short '= "" Set cases = cases_$ListBuild($ListBuild("invalid_state", "POST", "/releases/preview", {"orderIds": [(short)]}.%ToJSON(), marker))
	Quit cases
}

/// The error cases of every operation of <var>doc</var>, the description, that a request gives on an instance whose
/// base workspace is ready, each refused before the route does its work, so none changes its data and no request key is
/// stored, in the form of <method>ShapeCases</method>. Where the operation lists the status: <code>403 csrf</code> for
/// a change sent without <code>X-Contrast-Request</code>; <code>400 idempotency_key_required</code> for a keyed change
/// sent without its key; <code>400 bad_request</code> for a body that is not JSON, for an
/// <code>X-Contrast-Generation</code> that is not a number and for a <code>scenario</code> that is none of the
/// scenarios; <code>413 too_large</code> for a body over the largest allowed; and <code>404 not_found</code> for a read
/// whose path names an object that does not exist. <var>operations</var> returns how many operations were called.
ClassMethod RouteCases(doc As %DynamicObject, Output operations As %Integer) As %List
{
	Set unknown = {"orderId": "00000000-0000-4000-8000-000000000000", "shipmentId": "00000000-0000-4000-8000-000000000000", "releaseId": "rel-1-999999", "episodeId": "se-1-PART999-999999", "decisionIssueId": "dh-1-ex-fixture-0000000000", "partId": "PART999", "operationId": "op-1-999999"}
	Set big = "{""selection"": ""due_now"""_$Justify("", +##class(Contrast.Setup).Setting("CONTRAST_MAX_BODY_BYTES"))_"}"
	Set marker = $ListBuild("X-Contrast-Request", "1"), cases = "", operations = 0, n = 0
	Set paths = doc.paths.%GetIterator()
	While paths.%GetNext(.template, .item) {
		Set each = item.%GetIterator()
		While each.%GetNext(.method, .operation) {
			If ",get,post,put,patch,delete," '[ (","_method_",") Continue
			If '$IsObject(operation) || '$IsObject(operation.responses) Continue
			Set operations = operations + 1, lists = operation.responses, verb = $ZConvert(method, "U"), write = (verb '= "GET")
			Set path = "", named = 1
			For i = 2:1:$Length(template, "/") {
				Set part = $Piece(template, "/", i)
				If $Extract(part) = "{" {
					Set part = unknown.%Get($Extract(part, 2, *-1))
					If part = "" Set part = "x-sample", named = 0
				}
				Set path = path_"/"_part
			}
			Set keyed = ..Takes(doc, item, operation, "Idempotency-Key"), body = $Select($IsObject(operation.requestBody): "{}", 1: "")
			Set n = n + 1, key = $Select(keyed: ..Key(100 + n), 1: "")
			If write && lists.%IsDefined("403") Set cases = cases_$ListBuild($ListBuild("csrf", verb, path, body, $ListBuild("X-Contrast-Request", "")))
			If lists.%IsDefined("400") {
				If keyed Set cases = cases_$ListBuild($ListBuild("idempotency_key_required", verb, path, body, marker))
				If body '= "" Set cases = cases_$ListBuild($ListBuild("bad_request", verb, path, "{""selection"": ", marker, key))
				If ..Takes(doc, item, operation, "X-Contrast-Generation") Set cases = cases_$ListBuild($ListBuild("bad_request", verb, path, body, marker_$ListBuild("X-Contrast-Generation", "first"), key))
				If ..Takes(doc, item, operation, "scenario") Set cases = cases_$ListBuild($ListBuild("bad_request", verb, path_"?scenario=nowhere", body, marker, key))
			}
			If (body '= "") && lists.%IsDefined("413") Set cases = cases_$ListBuild($ListBuild("too_large", verb, path, big, marker, key))
			If 'write && named && (path '= template) && lists.%IsDefined("404") Set cases = cases_$ListBuild($ListBuild("not_found", verb, path, "", ""))
		}
	}
	Quit cases
}

/// 1 when <var>operation</var>, of the path item <var>item</var> of the description <var>doc</var>, takes the parameter
/// <var>name</var>, given on the operation or on its path, directly or through a <code>$ref</code>.
ClassMethod Takes(doc As %DynamicObject, item As %DynamicObject, operation As %DynamicObject, name As %String) As %Boolean
{
	Set takes = 0
	For list = operation.parameters, item.parameters {
		If '$IsObject(list) Continue
		Set iter = list.%GetIterator()
		While iter.%GetNext(, .parameter) {
			Set parameter = ..Resolved(doc, parameter)
			If $IsObject(parameter) && (parameter.name = name) Set takes = 1
		}
	}
	Quit takes
}

/// The details a route gives with <var>code</var>, for the codes answered in this process: those of the description's
/// examples where it gives one, else a bad request's form, which the answer leaves out for a code that carries none.
ClassMethod ShapeDetails(code As %String) As %DynamicObject
{
	Set details = {"field": "body", "reason": "malformed"}
	If code = "stale_preview" Set details = {"changes": []}
	If code = "already_released" Set details = {"orderIds": [], "releaseIds": []}
	If code = "stale_evidence" Set details = {"currentEvidenceRevision": 2}
	If code = "option_not_legal" Set details = {"legalOptions": []}
	If code = "data_error" Set details = {"errors": [{"code": "invalid_date", "table": "orders", "id": null, "field": null, "value": null}]}
	If code = "rate_limited" Set details = {"limit": 120, "windowSeconds": 60}
	If code = "quota_exceeded" Set details = {"limit": "releases", "value": 10}
	If code = "not_ready" Set details = {"failedChecks": ["plan"]}
	If code = "plan_changed" Set details = {"currentPlanId": "pl-1-2"}
	Quit details
}

/// The one shape of an error answer: the schema's fields (<method>AssertSchema</method>), a message that is a
/// sentence, <code>details</code> on every code of <parameter>DETAILCODES</parameter> answered here, and
/// <var>retry</var>, the answer's <code>Retry-After</code>, whole seconds on a 429 or a 503 and absent otherwise.
Method AssertShape(body As %DynamicObject, status As %Integer, retry As %String, name As %String)
{
	Do ..AssertSchema(body, status, name)
	Do $$$AssertTrue($Match(body.message, "[A-Z].*[.?!]"), name_": the message is a sentence ("_body.message_")")
	Do $$$AssertEquals(body.%IsDefined("details"), ..#DETAILCODES [ (","_body.code_","), name_": details for a code of DETAILCODES only")
	If (status = 429) || (status = 503) {
		Do $$$AssertTrue((retry ? 1.N) && (retry > 0), name_": Retry-After is whole seconds ("_retry_")")
	} Else {
		Do $$$AssertEquals(retry, "", name_": no Retry-After")
	}
}

/// A part of the description with its <code>$ref</code> followed, as often as it names one.
ClassMethod Resolved(doc As %DynamicObject, part) As %DynamicObject
{
	For hop = 1:1:10 {
		If '$IsObject(part) || 'part.%IsDefined("$ref") Quit
		Set ref = part.%Get("$ref"), at = doc
		For i = 2:1:$Length(ref, "/") { Set at = $Select($IsObject(at): at.%Get($Piece(ref, "/", i)), 1: "") }
		Set part = at
	}
	Quit part
}

/// 1 when a schema of the description is the <code>Error</code> or built on it with <code>allOf</code>.
ClassMethod OnError(doc As %DynamicObject, schema) As %Boolean
{
	If '$IsObject(schema) Quit 0
	If schema.%Get("$ref") = "#/components/schemas/Error" Quit 1
	If schema.%IsDefined("$ref") Quit ..OnError(doc, ..Resolved(doc, schema))
	If '$IsObject(schema.allOf) Quit 0
	Set on = 0, iter = schema.allOf.%GetIterator()
	While iter.%GetNext(, .part) { If ..OnError(doc, part) Set on = 1 }
	Quit on
}

/// A list of names, sorted and joined with commas.
ClassMethod Sorted(names As %List) As %String
{
	Kill by
	For i = 1:1:$ListLength(names) { Set by($List(names, i)) = "" }
	Set out = "", name = ""
	For { Set name = $Order(by(name)) Quit:name=""  Set out = out_$ListBuild(name) }
	Quit $ListToString(out)
}

/// One value a statement reads, or "" when it reads no row.
ClassMethod Value(sql As %String, args...) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// Checks an error body against the API's Error schema: the required fields as strings, the code one of the error
/// codes with the status that goes with it, currentRevision an integer of 0 or more on every 409 and only there,
/// details an object only for the codes that carry them, and no other field.
Method AssertSchema(body As %DynamicObject, status As %Integer, name As %String)
{
	For field = "code", "message", "correlationId" {
		Do $$$AssertEquals(body.%GetTypeOf(field), "string", name_": "_field_" is a string")
	}
	Set codes = ","_..#CODES_","
	Do $$$AssertTrue(codes [ (","_body.code_":"_status_","), name_": "_body.code_" is an error code, with status "_status)
	Set it = body.%GetIterator()
	While it.%GetNext(.key) {
		Do $$$AssertTrue(..#ERRORFIELDS [ (","_key_","), name_": no field beyond the schema's ("_key_")")
	}
	If status = 409 {
		Do $$$AssertTrue((body.%GetTypeOf("currentRevision") = "number") && (body.currentRevision ? 1.N), name_": currentRevision is an integer of 0 or more")
	} Else {
		Do $$$AssertEquals(body.%IsDefined("currentRevision"), 0, name_": currentRevision on a 409 only")
	}
	If body.%IsDefined("details") {
		Do $$$AssertTrue(..#DETAILCODES [ (","_body.code_","), name_": details only for a code that carries them")
		Do $$$AssertEquals(body.%GetTypeOf("details"), "object", name_": details is an object")
	}
}

/// A route's path with each path parameter given a value.
ClassMethod Sample(path As %String) As %String
{
	Set out = ""
	For i = 1:1:$Length(path, "/") {
		Set part = $Piece(path, "/", i)
		Set $Piece(out, "/", i) = $Select($Extract(part) = ":": "x-sample", 1: part)
	}
	Quit out
}

/// Calls a route through the gateway at the instance tests' base address, with <var>cid</var> as its correlation id
/// and the headers of <var>send</var>, a list of name and value pairs. Returns the status, the headers (by upper-case
/// name) and the body.
ClassMethod Http(method As %String, path As %String, cid As %String, Output status As %Integer, Output headers, Output text As %String, send As %List = "") As %Status
{
	Kill headers
	Set status = "", text = ""
	Set base = ##class(Contrast.Test.Health).Base()
	Set request = ##class(%Net.HttpRequest).%New()
	Set hostport = $Piece(base, "/", 3)
	Set request.Server = $Piece(hostport, ":", 1)
	If $Piece(hostport, ":", 2) '= "" Set request.Port = $Piece(hostport, ":", 2)
	Set request.Timeout = 30
	Do request.SetHeader("X-Correlation-Id", cid)
	For i = 1:2:$ListLength(send) { Do request.SetHeader($List(send, i), $List(send, i + 1)) }
	Set sc = request.Send(method, "/"_$Piece(base, "/", 4, *)_path)
	If $$$ISERR(sc) Quit sc
	Set response = request.HttpResponse
	Set status = response.StatusCode
	Set name = "" For { Set name = response.GetNextHeader(name) Quit:name=""  Set headers($ZConvert(name, "U")) = response.GetHeader(name) }
	If $IsObject(response.Data) {
		While 'response.Data.AtEnd { Set text = text_response.Data.Read(32000) }
	} Else {
		Set text = response.Data
	}
	Set text = $ZConvert(text, "I", "UTF8")
	Quit $$$OK
}

/// Asserts an error answer: its status, its code, the envelope's fields and the headers every error carries.
Method AssertError(resp As %CSP.Response, body As %DynamicObject, status As %Integer, code As %String, name As %String)
{
	Do $$$AssertEquals(+resp.Status, status, name_" answers "_status)
	If '$$$AssertTrue($IsObject(body), name_": the body is JSON") Quit
	Do $$$AssertEquals(body.code, code, name_" answers "_code)
	Do ..AssertSchema(body, status, name)
	Do $$$AssertEquals(resp.GetHeader("X-Correlation-Id"), body.correlationId, name_": the header equals the body's correlation id")
	Do ..AssertHeaders(resp, code)
}

/// Runs one request through the dispatcher, in this process, and returns the response and the parsed body (or "" when
/// the body is not JSON). <var>headers</var> is a list of name and value pairs; <var>via</var> is the dispatcher class.
Method Dispatch(method As %String, path As %String, query As %String = "", headers As %List = "", text As %String = "", Output resp As %CSP.Response, Output body As %DynamicObject, via As %String = "Contrast.API.Dispatch")
{
	Do ..Prepare(method, "/contrast/api/v1"_path, query, headers, text)
	Do ..Begin(.io, .file)
	Try {
		Do $ClassMethod(via, "OnPreDispatch", path, method, .continue)
	} Catch ex {
		Set failure = ex.DisplayString()
	}
	Set out = ..End(io, file)
	If $Data(failure) Do $$$AssertFailure(method_" "_path_": the dispatcher raised "_failure)
	Set resp = %response, body = ..Parse(out)
}

/// Runs Resolve for one request, in this process. Returns whether it went on and the response; <var>result</var> is
/// Resolve's <var>ws</var> when it went on and the parsed answer when it answered; <var>parsed</var> is Resolve's
/// <var>body</var>.
Method Resolve(method As %String, query As %String = "", headers As %List = "", text As %String = "", keyed As %Boolean = 0, Output ok As %Boolean, Output resp As %CSP.Response, Output result As %DynamicObject, Output parsed As %DynamicObject, checkGeneration As %Boolean = 1)
{
	Kill ^||Contrast.Request
	Set ^||Contrast.Request("cid") = "c-resolve-test-0000000000"
	Do ..Prepare(method, "/contrast/api/v1/test", query, headers, text)
	Set ok = 0, ws = "", parsed = ""
	Do ..Begin(.io, .file)
	Try {
		Set ok = ##class(Contrast.Workspace).Resolve(keyed, .ws, .parsed, checkGeneration)
	} Catch ex {
		Set failure = ex.DisplayString()
	}
	Set out = ..End(io, file)
	If $Data(failure) Do $$$AssertFailure("Resolve raised "_failure)
	Set resp = %response, result = $Select(ok: ws, 1: ..Parse(out))
}

/// Runs Replay for the current request holder; returns what Replay returned, the response and what it wrote.
Method Replay(Output resp As %CSP.Response, Output text As %String) As %Boolean
{
	Set %response = ##class(%CSP.Response).%New(), result = ""
	Do ..Begin(.io, .file)
	Try {
		Set result = ##class(Contrast.Workspace).Replay()
	} Catch ex {
		Set failure = ex.DisplayString()
	}
	Set text = ..End(io, file)
	If $Data(failure) Do $$$AssertFailure("Replay raised "_failure)
	Set resp = %response
	Quit result
}

/// Sends what the current device writes to a new file, until <method>End</method>.
ClassMethod Begin(Output io As %String, Output file As %String)
{
	Set io = $IO, file = ##class(%File).TempFilename("json")
	Open file:("WNS"):2
	Use file
}

/// Closes the file of <method>Begin</method>, goes back to the device that was current, and returns what was
/// written, decoded from UTF-8.
ClassMethod End(io As %String, file As %String) As %String
{
	Close file
	Use io
	Set stream = ##class(%Stream.FileCharacter).%New()
	Do stream.LinkToFile(file)
	Set text = ""
	While 'stream.AtEnd { Set text = text_stream.Read(32000) }
	Kill stream
	Do ##class(%File).Delete(file)
	Quit $ZConvert(text, "I", "UTF8")
}

/// The JSON object a text holds, or "" when it holds none.
ClassMethod Parse(text As %String) As %DynamicObject
{
	Try {
		Set body = {}.%FromJSON(text)
	} Catch {
		Set body = ""
	}
	Quit body
}

/// Sets up %request and %response for one request.
ClassMethod Prepare(method As %String, url As %String, query As %String, headers As %List, text As %String)
{
	Set %response = ##class(%CSP.Response).%New()
	Set %request = ##class(%CSP.Request).%New()
	Set %request.URL = url, %request.Method = method
	Set %request.CgiEnvs("QUERY_STRING") = query
	For i = 1:1:$Length(query, "&") {
		Set pair = $Piece(query, "&", i)
		Continue:pair=""
		Set %request.Data($Piece(pair, "=", 1), 1) = $Piece(pair, "=", 2, *)
	}
	For i = 1:2:$ListLength(headers) {
		Set name = $List(headers, i)
		If $ZConvert(name, "U") = "CONTENT-TYPE" {
			Set %request.CgiEnvs("CONTENT_TYPE") = $List(headers, i + 1)
		} Else {
			Set %request.CgiEnvs("HTTP_"_$ZConvert($Translate(name, "-", "_"), "U")) = $List(headers, i + 1)
		}
	}
	If text '= "" {
		Set bytes = $ZConvert(text, "O", "UTF8")
		Set content = ##class(%CSP.BinaryStream).%New()
		Do content.Write(bytes)
		Do content.Rewind()
		Set %request.Content = content
		Set %request.CgiEnvs("CONTENT_LENGTH") = $Length(bytes)
		If '$Data(%request.CgiEnvs("CONTENT_TYPE")) Set %request.CgiEnvs("CONTENT_TYPE") = "application/json"
	}
}

/// The headers of a change: the change marker, an optional key, content type and generation.
ClassMethod Change(key As %String = "", type As %String = "", generation As %String = "") As %List
{
	Set out = $ListBuild("X-Contrast-Request", "1")
	If key '= "" Set out = out_$ListBuild("Idempotency-Key", key)
	If type '= "" Set out = out_$ListBuild("Content-Type", type)
	If generation '= "" Set out = out_$ListBuild("X-Contrast-Generation", generation)
	Quit out
}

/// A well-formed idempotency key, the same for the same <var>n</var>.
ClassMethod Key(n As %Integer) As %String
{
	Quit "6f9619ff-8b86-4011-b42d-"_$Translate($Justify(n, 12), " ", "0")
}

/// Sets the request holder as Resolve leaves it for a keyed change.
ClassMethod Holder(workspaceId As %String, generation As %Integer, key As %String, hash As %String)
{
	Kill ^||Contrast.Request
	Set ^||Contrast.Request("cid") = "c-replay-test-00000000000", ^||Contrast.Request("workspaceId") = workspaceId
	Set ^||Contrast.Request("generation") = generation
	If key '= "" Set ^||Contrast.Request("key") = key, ^||Contrast.Request("requestHash") = hash
	Do ..Prepare("POST", "/contrast/api/v1/test", "", "", "")
}

/// The settings named (comma separated) as stored now, for <method>RestoreSettings</method>.
ClassMethod SaveSettings(names As %String) As %List
{
	Set out = ""
	For i = 1:1:$Length(names, ",") {
		Set name = $Piece(names, ",", i)
		Set out = out_$ListBuild($ListBuild(name, $Data(^Contrast.Config("setting", name)) # 2, $Get(^Contrast.Config("setting", name))))
	}
	Quit out
}

/// Puts back the settings <method>SaveSettings</method> saved.
ClassMethod RestoreSettings(saved As %List)
{
	For i = 1:1:$ListLength(saved) {
		Set entry = $List(saved, i), name = $List(entry, 1)
		If $List(entry, 2) {
			Set ^Contrast.Config("setting", name) = $List(entry, 3)
		} Else {
			Kill ^Contrast.Config("setting", name)
		}
	}
}

/// Stores a setting's value for the time of a test.
ClassMethod PutSetting(name As %String, value As %String)
{
	Set ^Contrast.Config("setting", name) = value
}

/// Writes a workspace row for a test: the base workspace for the id "base", a visitor workspace otherwise.
ClassMethod MakeWorkspace(id As %String, generation As %Integer, revision As %Integer)
{
	Set now = $ZDateTime($ZTimeStamp, 3, 1, 0)
	Set row = ##class(Contrast.Data.Workspace).%New()
	Set row.id = id, row.kind = $Select(id = "base": "base", 1: "visitor"), row.scenario = "friday"
	Set row.generation = generation, row.revision = revision, row.planRevision = 1, row.currentPlanId = "pl-"_generation_"-1"
	Set row.state = "active", row.snapshotId = "crunchco-2026-12-11", row.planningDate = $ZDateH("2026-12-11", 3)
	Set row.shelfLifeDays = 21, row.priorityRule = "committed_placed_id", row.overdueBasis = "past_committed"
	Set row.timeZone = "America/New_York", row.aiPreference = "rules", row.rulesHash = "test"
	Set row.issuesRaised = 0, row.analysesRun = 0, row.resetTimes = "[]", row.releasesTotal = 0, row.decisionsTotal = 0
	Set row.resetsTotal = 0, row.createdAt = now, row.generationStartedAt = now
	$$$ThrowOnError(row.%Save())
}

/// Removes a test's workspace row.
ClassMethod RemoveWorkspace(id As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Workspace WHERE id = ?", id)
}

/// Sets a test workspace's revision.
ClassMethod SetRevision(id As %String, revision As %Integer)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET revision = ? WHERE id = ?", revision, id)
}

/// The rows of one of our tables, or of one workspace in it.
ClassMethod Count(table As %String, workspaceId As %String = "") As %Integer
{
	If workspaceId = "" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data."_table)
	} Else {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data."_table_" WHERE workspaceId = ?", workspaceId)
	}
	Do rs.%Next()
	Quit rs.%GetData(1)
}

/// Removes a test workspace's rows from one of our tables.
ClassMethod Delete(table As %String, workspaceId As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data."_table_" WHERE workspaceId = ?", workspaceId)
}

/// A hand-off's state and its replacing row, read by SQL (an object opened earlier would show what it held then),
/// and a change of state for a test.
ClassMethod State(workspaceId As %String, id As %String) As %String
{
	Quit ..Column("state", workspaceId, id)
}

ClassMethod Replaced(workspaceId As %String, id As %String) As %String
{
	Quit ..Column("replacedById", workspaceId, id)
}

ClassMethod Column(column As %String, workspaceId As %String, id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT "_column_" FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", workspaceId, id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The stored answer of a key, read from a freshly opened row.
ClassMethod Stored(workspaceId As %String, generation As %Integer, key As %String) As %String
{
	Set row = ##class(Contrast.Data.RequestKey).KeyIdxOpen(workspaceId, generation, key, 0)
	If '$IsObject(row) Quit ""
	Do row.responseBody.Rewind()
	Quit row.responseBody.Read(1000000)
}

ClassMethod SetState(workspaceId As %String, id As %String, state As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = ? WHERE workspaceId = ? AND id = ?", state, workspaceId, id)
}

/// The headers every error answer carries.
Method AssertHeaders(resp As %CSP.Response, code As %String)
{
	Do $$$AssertEquals(resp.ContentType_"; charset="_resp.CharSet, "application/json; charset=utf-8", code_": Content-Type")
	Do $$$AssertEquals(resp.GetHeader("X-Content-Type-Options"), "nosniff", code_": X-Content-Type-Options")
	Do $$$AssertEquals(resp.GetHeader("Cache-Control"), "no-store", code_": Cache-Control")
}

/// Calls Send with a fresh response object and returns the response and the parsed body it wrote.
Method Answer(code As %String, details As %DynamicObject, message As %String, Output resp As %CSP.Response, Output body As %DynamicObject)
{
	New %response
	Set %response = ##class(%CSP.Response).%New()
	Set text = ..Capture(code, details, message)
	Set resp = %response
	Set body = {}.%FromJSON(text)
}

/// What Send writes, read back from a file it was written to.
ClassMethod Capture(code As %String, details As %DynamicObject, message As %String) As %String
{
	Set io = $IO, file = ##class(%File).TempFilename("json")
	Open file:("WNS"):2
	Use file
	Try {
		Do ##class(Contrast.API.Errors).Send(code, details, message)
	} Catch ex {
	}
	Close file
	Use io
	Set stream = ##class(%Stream.FileCharacter).%New()
	Do stream.LinkToFile(file)
	Set text = stream.Read(1000000)
	Kill stream
	Do ##class(%File).Delete(file)
	Quit text
}

/// The keys of a dynamic object, comma separated, in order.
ClassMethod Keys(o As %DynamicObject) As %String
{
	Set out = "", it = o.%GetIterator()
	While it.%GetNext(.k) { Set out = out_$ListBuild(k) }
	Quit $ListToString(out)
}

}
