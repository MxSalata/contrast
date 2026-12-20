/// <p><b>In short.</b> The one way from ObjectScript into the Python engine <code>contrast_engine</code>: it builds a
/// workspace's input document, calls the engine and publishes a plan inside the caller's transaction. Callers enter by
/// <method>Plan</method>, <method>Publish</method>, <method>Bundle</method>, <method>NextLots</method>,
/// <method>Effect</method>, <method>Packs</method>, <method>ReleaseCheck</method> and <method>ReceiptPreview</method>;
/// <method>Ready</method> is the readiness check <code>python</code>. It never calls the product's API.</p>
/// The wrapper of the Python engine <code>contrast_engine</code>.
/// <p><method>Module</method> is the one place that puts the engine on the Python path and imports it.
/// <method>Ready</method> is the readiness check <code>python</code>.</p>
/// <p>A workspace's rows become one input document (<method>BuildInput</method>), one call of an entry point
/// (<method>Call</method>) and, for a plan, one publication inside the caller's transaction (<method>Plan</method>,
/// <method>Publish</method>). <method>Bundle</method> answers the shortage decision's evidence and keeps the effects it
/// computed in a cache per plan.</p>
/// <p>Errors: an error of ours travels as a <code>%Status</code> made by <method>Error</method>, which holds the error
/// code, its details and the engine's message as JSON. <method>ErrorCode</method> reads it back and
/// <method>SendError</method> answers it on a route. The methods that answer an object throw that status instead.</p>
Class Contrast.Engine [ Abstract ]
{

/// The text an error status of ours starts with, so it stays readable in a log.
Parameter ERRORMARKER = "contrast-error ";

/// The longest parameter text of an error status that keeps its details inline: a status keeps 4,000 characters.
Parameter MAXINLINE = 3900;

/// How many sets of long details <method>Error</method> keeps in the process.
Parameter KEPTDETAILS = 20;

/// The entry points <method>Call</method> accepts, between commas.
Parameter ENTRIES = ",plan_json,next_lots_json,effect_json,release_check_json,bundle_json,figures_json,receipt_preview_json,packs_json,packs_at_json,order_first_json,";

/// The <code>planDigest</code> that <code>plan_json</code> gives for <xdata>SelfTestInput</xdata>.
Parameter SELFTESTDIGEST = "52e5e6988e2560aa79b69e4cbeffec15d0af34c6109d36c8c32e34f0abe349e4";

/// The longest the self-test of the readiness check may take, in milliseconds.
Parameter SELFTESTLIMITMS = 2000;

/// The orders that count as open: the same statuses the input document reads.
Parameter OPENSTATUSES = "'Open', 'PartialShip'";

/// A fixed two-order input for the self-test of the readiness check: the first order takes four of the lot's five
/// units and is ready, the second needs two more and is short.
XData SelfTestInput [ MimeType = application/json ]
{
{"schemaVersion": "contrast-engine-input/1",
 "settings": {"planningDate": "2026-12-11", "shelfLifeDays": 21, "priorityRule": "committed_placed_id",
              "overdueBasis": "past_committed", "timeZone": "America/New_York"},
 "orders": [
  {"orderId": "SELFTEST-O1", "customerId": "SELFTEST-C1", "status": "Open", "placedDate": "2026-12-01 00:00:00",
   "requestedShipDate": "2026-12-11 00:00:00", "committedShipDate": "2026-12-11 00:00:00"},
  {"orderId": "SELFTEST-O2", "customerId": "SELFTEST-C2", "status": "Open", "placedDate": "2026-12-02 00:00:00",
   "requestedShipDate": "2026-12-14 00:00:00", "committedShipDate": "2026-12-14 00:00:00"}],
 "orderLines": [
  {"lineId": "SELFTEST-LINE1", "orderId": "SELFTEST-O1", "lineNumber": 1, "basketId": "SELFTEST-B1", "quantity": "2"},
  {"lineId": "SELFTEST-LINE2", "orderId": "SELFTEST-O2", "lineNumber": 1, "basketId": "SELFTEST-B1", "quantity": "1"}],
 "shipmentLines": [],
 "bom": [{"basketId": "SELFTEST-B1", "partId": "SELFTEST-P1", "quantity": "2"}],
 "lots": [{"lotId": "SELFTEST-LOT1", "partId": "SELFTEST-P1", "quantity": "5", "expiry": "2027-02-01 00:00:00"}],
 "inbound": [], "deliveries": [], "releases": [], "reservations": [], "receipts": []}
}

/// Returns the imported package <code>contrast_engine</code>.
/// It puts <code>^Contrast.Config("pythonPath")</code> on <code>sys.path</code> if it is not there yet.
/// Python keeps the imported package for the rest of the process, so the import runs once per process.
ClassMethod Module() As %SYS.Python
{
	Set path = $Get(^Contrast.Config("pythonPath"))
	If path '= "" {
		Set sys = ##class(%SYS.Python).Import("sys")
		If 'sys.path."__contains__"(path) {
			Do sys.path.insert(0, path)
		}
	}
	Quit ##class(%SYS.Python).Import("contrast_engine")
}

/// Readiness check <code>python</code>. Passes when the engine's <code>version()</code> equals
/// <code>^Contrast.Config("engineVersion")</code>, the value stage <code>code</code> recorded, and the self-test, one
/// <code>plan_json</code> call on <xdata>SelfTestInput</xdata>, gives <parameter>SELFTESTDIGEST</parameter> within
/// 2 seconds. On a pass <var>detail</var> is "Engine 1.0.0 self-test passed." and <var>figures</var> holds
/// <code>engineVersion</code>, <code>selfTestMs</code> and <code>selfTestDigest</code>, the digest the self-test's
/// plan gave. Whenever the engine is imported <var>figures</var> also says what ran it, read inside this process:
/// <code>pythonVersion</code>, the version of the Python embedded in IRIS, and <code>engineFile</code>, the file the
/// engine was imported from. A failure's detail is a plain sentence that says what failed and what to do; a Python
/// error goes to the log, never into the detail. It never throws.
ClassMethod Ready(Output detail As %String, Output figures As %DynamicObject) As %Boolean
{
	Set detail = "", figures = {}, ok = 0
	Try {
		Set recorded = $Get(^Contrast.Config("engineVersion"))
		Set module = ..Module(), version = module.version()
		Set figures = {"engineVersion": (version)}
		// What ran the engine, read here inside the IRIS process: the embedded Python's version and the engine's file.
		Do figures.%Set("pythonVersion", $Piece(##class(%SYS.Python).Import("sys").version, " "))
		Do figures.%Set("engineFile", module."__file__")
		If recorded = "" {
			Set detail = "Engine "_version_": no engine version recorded. Start the instance again so that the install's code step records it."
		} ElseIf version '= recorded {
			Set detail = "Engine "_version_": recorded engine version is "_recorded_". The engine changed after the first start; start again so that the install's code step records it."
		} Else {
			Set started = $ZHorolog
			Set answer = ..Call("plan_json", ..SelfTestInput())
			Set ms = ..Milliseconds(started)
			Do figures.%Set("selfTestMs", ms, "number")
			If answer.ok Do figures.%Set("selfTestDigest", answer.result.planDigest)
			If 'answer.ok {
				Do ##class(Contrast.Log).Write("error", "engine_self_test_failed", $Extract(answer.error.code_": "_answer.error.message, 1, 400))
				Set detail = "Engine "_version_": self-test answered "_answer.error.code_". The engine's error is in "_##class(Contrast.Log).WhereToLook()_"; rebuild the image and start again."
			} ElseIf answer.result.planDigest '= ..#SELFTESTDIGEST {
				Set detail = "Engine "_version_": self-test digest differs. The engine plans its fixed input differently; rebuild the image from a clean checkout and start again."
			} ElseIf ms > ..#SELFTESTLIMITMS {
				Set detail = "Engine "_version_": self-test took "_ms_" ms, over 2 s. The instance is short of CPU or memory; free some and ask again."
			} Else {
				Set detail = "Engine "_version_" self-test passed.", ok = 1
			}
		}
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "engine_import_failed", $Extract(..Describe(ex), 1, 400))
		Set detail = "Engine import failed: "_..ErrorClass(ex)_". The Python error is in "_##class(Contrast.Log).WhereToLook()_"; rebuild the image and start again."
		Set figures = {}, ok = 0
	}
	Quit ok
}

/// The text of <xdata>SelfTestInput</xdata>.
ClassMethod SelfTestInput() As %String
{
	Set xdata = ##class(%Dictionary.CompiledXData).%OpenId("Contrast.Engine||SelfTestInput")
	Set text = ""
	Do xdata.Data.Rewind()
	While 'xdata.Data.AtEnd {
		Set text = text_xdata.Data.Read(32000)
	}
	Quit text
}

/// The input document of a workspace as one JSON text (one read per source, no call per row).
/// <var>scope</var> is <code>full</code>, or a part id: then the orders, their lines and shipment lines are empty, and
/// the lots, reservations, receipts and inbound shipments are those of the part. The settings come from the
/// <code>Workspace</code> row; the releases, reservations and receipts are the workspace's in <var>generation</var>
/// (<method>WorkspacePart</method>, always read live from Contrast's own tables). The product's rows are read through
/// <var>reader</var> (<method>ProductPart</method>): the live tables (<class>Contrast.Reader.Live</class>) when it is
/// "", or a Scenario Analysis snapshot (<class>Contrast.Reader.Snapshot</class>).
/// Quantities and dates are passed as SQL gives them, as strings; an SQL NULL is JSON null, never "".
/// <p>Throws a status of ours: <code>not_found</code> when the workspace has no row, <code>server_error</code> when a
/// statement fails.</p>
ClassMethod BuildInput(workspaceId As %String, generation As %Integer, scope As %String, reader As Contrast.Reader.Base = "") As %String
{
	Set part = $Select(scope = "full": "", 1: scope)
	Set workspace = ..WorkspacePart(workspaceId, generation, scope)
	If '$IsObject(reader) Set reader = ##class(Contrast.Reader.Live).%New()
	Set product = {}
	Do ..ProductPart(reader, part, product)
	// The members in the document's own order: the engine's input hash and every stored digest depend on the text.
	Set document = {"schemaVersion": "contrast-engine-input/1"}
	Do document.%Set("settings", workspace.settings)
	For key = "orders", "orderLines", "shipmentLines", "bom", "lots", "inbound", "deliveries" {
		Do document.%Set(key, product.%Get(key))
	}
	For key = "releases", "reservations", "receipts" {
		Do document.%Set(key, workspace.%Get(key))
	}
	Do document.%Set("catalogue", product.catalogue)
	Quit document.%ToJSON()
}

/// The workspace's own part of the input document, read live from Contrast's tables:
/// <code>{"settings", "releases", "reservations", "receipts"}</code>, each as <method>BuildInput</method> puts it in
/// the document. The settings come from the <code>Workspace</code> row; the releases, reservations and receipts are the
/// workspace's in <var>generation</var>, and with a part id as <var>scope</var> the reservations and receipts are
/// those of the part.
/// <p>Throws a status of ours: <code>not_found</code> when the workspace has no row, <code>server_error</code> when a
/// statement fails.</p>
ClassMethod WorkspacePart(workspaceId As %String, generation As %Integer, scope As %String = "full") As %DynamicObject
{
	Set part = $Select(scope = "full": "", 1: scope)
	Set rs = ..Rows("SELECT %ODBCOUT(planningDate), shelfLifeDays, priorityRule, overdueBasis, timeZone, shelfLifeLastDay FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If 'rs.%Next() {
		Do ..Ended(rs)
		$$$ThrowStatus(..Error("not_found", , "no workspace "_workspaceId))
	}
	Set settings = {}
	Do ..Put(settings, "planningDate", rs.%GetData(1))
	Do settings.%Set("shelfLifeDays", +rs.%GetData(2), "number")
	Do ..Put(settings, "priorityRule", rs.%GetData(3))
	Do ..Put(settings, "overdueBasis", rs.%GetData(4))
	Do ..Put(settings, "timeZone", rs.%GetData(5))
	// The reading counts of the shelf life's last day is left out, so the input is the one made before that setting.
	If rs.%GetData(6) = "too_soon" Do settings.%Set("shelfLifeLastDay", "too_soon")
	Set workspace = {}
	Do workspace.%Set("settings", settings)

	// Our own rows of this workspace and generation.
	Set releases = []
	Set rs = ..Rows("SELECT id, orderIds FROM Contrast_Data.Release WHERE workspaceId = ? AND generation = ? AND state = 'released'", workspaceId, generation)
	While rs.%Next() {
		Set row = {}
		Do ..Put(row, "releaseId", rs.%GetData(1))
		Do row.%Set("orderIds", ##class(%DynamicArray).%FromJSON(rs.%GetData(2)))
		Do releases.%Push(row)
	}
	Do ..Ended(rs)
	Do workspace.%Set("releases", releases)
	Set reservations = []
	If part = "" {
		Set rs = ..Rows("SELECT releaseId, orderId, lotId, quantity FROM Contrast_Data.Reservation WHERE workspaceId = ? AND generation = ? AND state = 'active'", workspaceId, generation)
	} Else {
		Set rs = ..Rows("SELECT releaseId, orderId, lotId, quantity FROM Contrast_Data.Reservation WHERE workspaceId = ? AND generation = ? AND state = 'active' AND partId = ?", workspaceId, generation, part)
	}
	While rs.%Next() {
		Set row = {}
		Do ..Put(row, "releaseId", rs.%GetData(1)), ..Put(row, "orderId", rs.%GetData(2)), ..Put(row, "lotId", rs.%GetData(3)), ..Put(row, "quantity", rs.%GetData(4))
		Do reservations.%Push(row)
	}
	Do ..Ended(rs)
	Do workspace.%Set("reservations", reservations)
	If part = "" {
		Set rs = ..Rows("SELECT receiptId, partId, quantity, %ODBCOUT(expiryDate) FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND generation = ?", workspaceId, generation)
	} Else {
		Set rs = ..Rows("SELECT receiptId, partId, quantity, %ODBCOUT(expiryDate) FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND generation = ? AND partId = ?", workspaceId, generation, part)
	}
	Kill lines
	While rs.%Next() {
		Set receipt = rs.%GetData(1), row = {}
		Do ..Put(row, "partId", rs.%GetData(2)), ..Put(row, "quantity", rs.%GetData(3)), ..Put(row, "expiryDate", rs.%GetData(4))
		If '$Data(lines(" "_receipt)) Set lines(" "_receipt) = []
		Do lines(" "_receipt).%Push(row)
	}
	Do ..Ended(rs)
	Set receipts = []
	Set rs = ..Rows("SELECT id, shipmentId, kind, %ODBCOUT(receivedDate) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ?", workspaceId, generation)
	While rs.%Next() {
		Set receipt = rs.%GetData(1)
		// A receipt without a line of the part is not one of the part's.
		If (part '= "") && '$Data(lines(" "_receipt)) Continue
		Set row = {}
		Do ..Put(row, "receiptId", receipt), ..Put(row, "shipmentId", rs.%GetData(2)), ..Put(row, "kind", rs.%GetData(3)), ..Put(row, "receivedOn", rs.%GetData(4))
		Do row.%Set("lines", $Select($Data(lines(" "_receipt)): lines(" "_receipt), 1: []))
		Do receipts.%Push(row)
	}
	Do ..Ended(rs)
	Do workspace.%Set("receipts", receipts)
	Quit workspace
}

/// The product's part of the input document, read through <var>reader</var> into <var>document</var>: the members
/// <code>orders</code>, <code>orderLines</code>, <code>shipmentLines</code>, <code>bom</code>, <code>lots</code>,
/// <code>inbound</code>, <code>deliveries</code> and <code>catalogue</code>. <var>part</var> is "" for the whole
/// input, or a part id.
ClassMethod ProductPart(reader As Contrast.Reader.Base, part As %String, document As %DynamicObject) [ Private ]
{
	Set orders = [], orderLines = [], shipmentLines = []
	If part = "" {
		Set rs = reader.Rows("openOrders")
		While rs.%Next() {
			Set row = {}
			Do ..Put(row, "orderId", rs.%GetData(1)), ..Put(row, "customerId", rs.%GetData(2)), ..Put(row, "status", rs.%GetData(3))
			Do ..Put(row, "placedDate", rs.%GetData(4)), ..Put(row, "requestedShipDate", rs.%GetData(5)), ..Put(row, "committedShipDate", rs.%GetData(6))
			Do orders.%Push(row)
		}
		Do ..Ended(rs)
		Set rs = reader.Rows("openOrderLines")
		While rs.%Next() {
			Set row = {}
			Do ..Put(row, "lineId", rs.%GetData(1)), ..Put(row, "orderId", rs.%GetData(2)), ..Put(row, "lineNumber", rs.%GetData(3), "number")
			Do ..Put(row, "basketId", rs.%GetData(4)), ..Put(row, "quantity", rs.%GetData(5))
			Do orderLines.%Push(row)
		}
		Do ..Ended(rs)
		Set rs = reader.Rows("openShipmentLines")
		While rs.%Next() {
			Set row = {}
			Do ..Put(row, "shipmentLineId", rs.%GetData(1)), ..Put(row, "orderLineId", rs.%GetData(2)), ..Put(row, "quantity", rs.%GetData(3))
			Do shipmentLines.%Push(row)
		}
		Do ..Ended(rs)
	}
	Do document.%Set("orders", orders), document.%Set("orderLines", orderLines), document.%Set("shipmentLines", shipmentLines)

	// The BOM rows that are neither an alternate nor a substitute.
	Set bom = []
	Set rs = reader.Rows("bom")
	While rs.%Next() {
		Set row = {}
		Do ..Put(row, "basketId", rs.%GetData(1)), ..Put(row, "partId", rs.%GetData(2)), ..Put(row, "quantity", rs.%GetData(3))
		Do bom.%Push(row)
	}
	Do ..Ended(rs)
	Do document.%Set("bom", bom)

	// Every lot but the ones Contrast added for its own receipts: the plan counts each receipt from Contrast's tables.
	Set lots = []
	If part = "" {
		Set rs = reader.Rows("lots")
	} Else {
		Set rs = reader.Rows("lotsOfPart", part)
	}
	While rs.%Next() {
		Set row = {}
		Do ..Put(row, "lotId", rs.%GetData(1)), ..Put(row, "partId", rs.%GetData(2)), ..Put(row, "quantity", rs.%GetData(3)), ..Put(row, "expiry", rs.%GetData(4))
		Do lots.%Push(row)
	}
	Do ..Ended(rs)
	Do document.%Set("lots", lots)

	// Supply shipments: every one that is not Delivered (a NULL status included) is inbound, with its lines.
	If part = "" {
		Set rs = reader.Rows("shipmentLines")
	} Else {
		Set rs = reader.Rows("shipmentLinesOfPart", part)
	}
	Kill lines
	While rs.%Next() {
		Set shipment = rs.%GetData(1)
		If shipment = "" Continue
		Set row = {}
		Do ..Put(row, "partId", rs.%GetData(2)), ..Put(row, "quantity", rs.%GetData(3))
		If '$Data(lines(" "_shipment)) Set lines(" "_shipment) = []
		Do lines(" "_shipment).%Push(row)
	}
	Do ..Ended(rs)
	Set inbound = [], deliveries = []
	Set rs = reader.Rows("shipments")
	While rs.%Next() {
		Set shipment = rs.%GetData(1), row = {}
		If rs.%GetData(3) = "Delivered" {
			Do ..Put(row, "shipmentId", shipment), ..Put(row, "supplierId", rs.%GetData(2)), ..Put(row, "deliveredAt", rs.%GetData(8))
			Do ..Put(row, "requestedDelivery", rs.%GetData(6)), ..Put(row, "committedDelivery", rs.%GetData(7))
			Do deliveries.%Push(row)
		} Else {
			If (part '= "") && '$Data(lines(" "_shipment)) Continue
			Do ..Put(row, "shipmentId", shipment), ..Put(row, "supplierId", rs.%GetData(2)), ..Put(row, "status", rs.%GetData(3))
			Do ..Put(row, "shipDate", rs.%GetData(4)), ..Put(row, "eta", rs.%GetData(5))
			Do ..Put(row, "requestedDelivery", rs.%GetData(6)), ..Put(row, "committedDelivery", rs.%GetData(7))
			Do row.%Set("lines", $Select($Data(lines(" "_shipment)): lines(" "_shipment), 1: []))
			Do inbound.%Push(row)
		}
	}
	Do ..Ended(rs)
	Do document.%Set("inbound", inbound), document.%Set("deliveries", deliveries)

	// Display names only: the engine's rules never read them.
	Set customers = {}, baskets = {}, parts = {}, suppliers = {}
	Set rs = reader.Rows("customers")
	While rs.%Next() {
		If (rs.%GetData(1) '= "") && (rs.%GetData(2) '= "") Do customers.%Set(rs.%GetData(1), rs.%GetData(2), "string")
	}
	Do ..Ended(rs)
	Set rs = reader.Rows("products")
	While rs.%Next() {
		Set id = rs.%GetData(1), name = rs.%GetData(2), type = rs.%GetData(3)
		If (id = "") || (name = "") Continue
		If type = "Product" Do baskets.%Set(id, name, "string")
		If type = "Part" Do parts.%Set(id, name, "string")
	}
	Do ..Ended(rs)
	Set rs = reader.Rows("suppliers")
	While rs.%Next() {
		If (rs.%GetData(1) '= "") && (rs.%GetData(2) '= "") Do suppliers.%Set(rs.%GetData(1), rs.%GetData(2), "string")
	}
	Do ..Ended(rs)
	Do document.%Set("catalogue", {"customers": (customers), "baskets": (baskets), "parts": (parts), "suppliers": (suppliers)})
}

/// One call of the engine's entry point <var>entry</var> (one of <parameter>ENTRIES</parameter>) on the input text,
/// with <var>request</var> for the entry points that take one. Returns the envelope, parsed once:
/// <code>{"ok": true, "result": ...}</code> or <code>{"ok": false, "error": {"code", "message", "errors"?}}</code>.
/// It never throws: an unknown entry is a <code>server_error</code> envelope with the message
/// <code>unknown entry</code>; a Python exception, or an answer that does not parse or is not an envelope, is one with
/// the message <code>PythonException</code>, and what went wrong goes to the log, never the input.
ClassMethod Call(entry As %String, input As %String, request As %String = "") As %DynamicObject
{
	If (entry = "") || (..#ENTRIES '[ (","_entry_",")) Quit ..Failure("server_error", "unknown entry")
	Set answer = ""
	Try {
		Set module = ..Module()
		If entry = "plan_json" {
			Set text = module."plan_json"(input)
		} ElseIf entry = "figures_json" {
			Set text = module."figures_json"(input)
		} ElseIf entry = "bundle_json" {
			Set text = module."bundle_json"(input, request)
		} ElseIf entry = "effect_json" {
			Set text = module."effect_json"(input, request)
		} ElseIf entry = "next_lots_json" {
			Set text = module."next_lots_json"(input, request)
		} ElseIf entry = "receipt_preview_json" {
			Set text = module."receipt_preview_json"(input, request)
		} Else {
			Set text = ..Entry(module, entry, input, request)
		}
		Set answer = ##class(%DynamicObject).%FromJSON(text)
		If '$IsObject(answer) || (answer.%GetTypeOf("ok") '= "boolean") {
			Do ##class(Contrast.Log).Write("error", "engine_call_failed", entry_": the answer is not an envelope")
			Set answer = ..Failure("server_error", "PythonException")
		}
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "engine_call_failed", entry_": "_$Extract(..Describe(ex), 1, 400))
		Set answer = ..Failure("server_error", "PythonException")
	}
	Quit answer
}

/// The error helper beside <method>Call</method>. For an envelope with <code>ok</code> true it returns $$$OK and
/// <var>result</var>, the envelope's <code>result</code>. For <code>ok</code> false it returns the status of
/// <method>Error</method> with the envelope's code and message; a <code>data_error</code> carries
/// <code>{"errors": [...]}</code>, every item of the envelope's <code>error.errors</code> unchanged.
ClassMethod Unwrap(envelope As %DynamicObject, Output result As %DynamicObject) As %Status
{
	Set result = ""
	If '$IsObject(envelope) Quit ..Error("server_error", , "no answer from the engine")
	If envelope.ok {
		Set result = envelope.result
		Quit $$$OK
	}
	Set error = envelope.error, code = "", message = "", details = ""
	If $IsObject(error) Set code = error.code, message = error.message
	If code = "" Set code = "server_error"
	If code = "data_error" {
		Set errors = $Select($IsObject(error) && $IsObject(error.errors): error.errors, 1: [])
		Set details = {"errors": (errors)}
	}
	Quit ..Error(code, details, message)
}

/// Packs an error of ours into a <code>%Status</code>: error 5001 whose one parameter is
/// <parameter>ERRORMARKER</parameter> followed by <code>{"code", "details", "message"}</code> as JSON.
/// <var>code</var> is an error code of the API; <var>details</var> the object that code carries, or "" for none.
/// A status keeps at most 4,000 characters of a parameter, so when the JSON would be longer the details are kept in
/// this process, in <code>^||Contrast.ErrorDetails(n)</code>, and the parameter holds <code>"detailsRef": n</code>
/// instead; <method>ErrorCode</method> reads them back in the same process. The last
/// <parameter>KEPTDETAILS</parameter> are kept. A message whose JSON would still not fit is cut until it does.
/// Never put a secret, a header or a customer's name in <var>message</var> or <var>details</var>.
ClassMethod Error(code As %String, details As %DynamicObject = "", message As %String = "") As %Status
{
	Set payload = {}
	Do payload.%Set("code", code, "string")
	If $IsObject(details) {
		Do payload.%Set("details", details)
	} Else {
		Do payload.%Set("details", "", "null")
	}
	Do payload.%Set("message", $Extract(message, 1, 1000), "string")
	Set text = payload.%ToJSON()
	If ($Length(..#ERRORMARKER_text) > ..#MAXINLINE) && $IsObject(details) {
		Set n = $Increment(^||Contrast.ErrorDetails)
		Set ^||Contrast.ErrorDetails(n) = details.%ToJSON()
		Kill ^||Contrast.ErrorDetails(n - ..#KEPTDETAILS)
		Do payload.%Remove("details")
		Do payload.%Set("detailsRef", n, "number")
		Set text = payload.%ToJSON()
	}
	// A message that escapes long (quotes, control characters) is cut until the packed text fits. A character escapes
	// to at most six, so a sixth of the excess is cut each time.
	Set kept = payload.message
	While ($Length(..#ERRORMARKER_text) > ..#MAXINLINE) && (kept '= "") {
		Set excess = $Length(..#ERRORMARKER_text) - ..#MAXINLINE
		Set kept = $Extract(kept, 1, $Length(kept) - ((excess + 5) \ 6))
		Do payload.%Set("message", kept, "string")
		Set text = payload.%ToJSON()
	}
	Quit $$$ERROR($$$GeneralError, ..#ERRORMARKER_text)
}

/// Reads back an error of ours from <var>sc</var>: returns its code, with <var>details</var> (the object, or "") and
/// <var>message</var>. The first error of ours in the status wins. A status <method>Error</method> did not make (an
/// SQL or compiler error) reads as <code>server_error</code> with no details. Long details kept in the process by
/// <method>Error</method> are read back from there; in another process they are gone and read as "". An OK status
/// gives "".
ClassMethod ErrorCode(sc As %Status, Output details As %DynamicObject, Output message As %String) As %String
{
	Set details = "", message = ""
	If $$$ISOK(sc) Quit ""
	Set code = "", marker = ..#ERRORMARKER
	Do $SYSTEM.Status.DecomposeStatus(sc, .err)
	For i = 1:1:+$Get(err) {
		If $Get(err(i, "code")) '= 5001 Continue
		Set text = $Get(err(i, "param", 1))
		If $Extract(text, 1, $Length(marker)) '= marker Continue
		Set payload = ""
		Try {
			Set payload = ##class(%DynamicObject).%FromJSON($Extract(text, $Length(marker) + 1, *))
		} Catch {
			Set payload = ""
		}
		If '$IsObject(payload) || (payload.code = "") Continue
		Set code = payload.code, message = payload.message
		Set details = $Select($IsObject(payload.details): payload.details, 1: "")
		If payload.%IsDefined("detailsRef") {
			Set kept = $Get(^||Contrast.ErrorDetails(+payload.detailsRef))
			If kept '= "" {
				Set details = ##class(%DynamicObject).%FromJSON(kept)
			} Else {
				Do ##class(Contrast.Log).Write("warn", "error_details_lost", "the details of a "_code_" error are not kept in this process (reference "_(+payload.detailsRef)_")")
			}
		}
		Quit
	}
	Quit $Select(code = "": "server_error", 1: code)
}

/// Answers the error of ours in <var>sc</var> on the route being answered, with the code's own sentence (the
/// engine's message stays in the log). A route ends with <code>Quit ##class(Contrast.Engine).SendError(sc)</code>.
ClassMethod SendError(sc As %Status) As %Status
{
	Set code = ..ErrorCode(sc, .details)
	Quit ##class(Contrast.API.Errors).Send(code, details)
}

/// The <code>rulesHash</code> of a workspace's rule settings: <var>settings</var> holds <code>planningDate</code> as
/// <code>YYYY-MM-DD</code>, <code>shelfLifeDays</code> as a JSON number, <code>priorityRule</code>,
/// <code>overdueBasis</code> and <code>timeZone</code>; other keys are ignored. The engine's own function makes it,
/// with the engine's version, so it equals the plan's. Throws a <code>server_error</code> status on a Python error.
ClassMethod RulesHash(settings As %DynamicObject) As %String
{
	Set hash = ""
	Try {
		Set module = ..Module()
		Set dict = ##class(%SYS.Python).Import("json").loads(settings.%ToJSON())
		Set hash = module.canonical."rules_hash"(dict, module.version())
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "rules_hash_failed", $Extract(..Describe(ex), 1, 400))
		Set hash = ""
	}
	If hash = "" $$$ThrowStatus(..Error("server_error", , "the rules hash could not be made"))
	Quit hash
}

/// Plans a workspace: <method>BuildInput</method> for the whole workspace, one <code>plan_json</code> call and
/// <method>Unwrap</method>. <var>plan</var> is the plan document; <var>durationMs</var> the milliseconds of the engine
/// call alone; <var>input</var> the input text, which <method>Publish</method> takes so that the input is built once per
/// publication. It writes nothing and opens no transaction. On an error the log gets the code, the first five data
/// errors and the correlation id, never the input.
ClassMethod Plan(workspaceId As %String, generation As %Integer, correlationId As %String, Output plan As %DynamicObject, Output durationMs As %Integer, Output input As %String) As %Status
{
	Set plan = "", durationMs = 0, input = "", sc = $$$OK
	Try {
		Set input = ..BuildInput(workspaceId, generation, "full")
		Set started = $ZHorolog
		Set answer = ..Call("plan_json", input)
		Set durationMs = ..Milliseconds(started)
		Set sc = ..Unwrap(answer, .plan)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) {
		Set plan = ""
		Do ##class(Contrast.Log).Write("error", "plan_failed", ..Summary(sc), correlationId, workspaceId, generation)
	}
	Quit sc
}

/// Publishes a plan inside the caller's transaction and under the caller's workspace lock, with <var>input</var> the
/// text <method>Plan</method> built. <var>cause</var> is the plan cause (<code>create</code>, <code>reset</code>,
/// <code>refresh</code>, <code>release</code>, <code>cancel</code>, <code>receipt</code> or <code>settings</code>);
/// <var>skipEqual</var> is 1 only for a refresh. In this order:
/// <ol><li>with <var>skipEqual</var> 1 and a <code>planDigest</code> equal to the current plan's, it writes nothing and
/// <var>planId</var> is "";</li>
/// <li>the figures of the same input (<code>figures_json</code>): their <code>inputsHash</code> must be the plan's, and
/// the plan's <code>rulesHash</code> the workspace's;</li>
/// <li>one <code>PlanRun</code> and one <code>PlanLine</code> per order;</li>
/// <li>the workspace's plan revision and current plan;</li>
/// <li>the four <code>BoardFigure</code> rows, the figures' <code>runOut</code> whole on the <code>PlanRun</code> row
/// (a <code>server_error</code> when the figures carry no <code>runOut</code> list), and their <code>nextLots</code>
/// whole beside it when they carry that object (nothing, and no error, when they do not: the board's next lot is a
/// convenience and never stops a publication),
/// and for <code>base</code> the <code>LotEligibility</code> rows, a lot with no expiry among them;</li>
/// <li>the audit event <code>plan_published</code>;</li>
/// <li><code>Contrast.Shortage.Step</code>, whose error undoes the publication;</li>
/// <li>when the step recorded a re-review trigger, the trigger in the detail of <code>plan_published</code> and of
/// the event that caused the plan (<code>receipt_recorded</code> or <code>settings_changed</code> with the same
/// correlation id, written by the caller before it publishes; when there is none, a warning log line says the
/// trigger is on <code>plan_published</code> only);</li>
/// <li><code>^Contrast.CubeDirty</code>; once committed, <method>PacksAhead</method> asks for the packs' job.</li></ol>
/// <var>trigger</var> is the step's re-review trigger, "" when none held or nothing was written. <var>timing</var> holds
/// the milliseconds of the figures' call (<code>figuresMs</code>), of the rows up to <code>plan_published</code>
/// (<code>writeMs</code>) and of the shortage step (<code>stepMs</code>), each only when that part ran.
/// With <var>deferEffects</var> 1 the shortage step takes the options of each decision issue it raises from the input
/// alone and computes no effect; <var>deferred</var> then names, comma separated, the parts whose effects wait: those
/// parts, and in any workspace but <code>base</code> also every part the new plan shows short that has an undelivered
/// shipment. It is set once the publication is committed, and the caller has their effects computed after it has
/// released the lock.
/// On any error nothing of the publication is left: it rolls back to the transaction level it was entered at and
/// returns the status; the lock stays the caller's.
ClassMethod Publish(plan As %DynamicObject, workspaceId As %String, generation As %Integer, correlationId As %String, skipEqual As %Boolean, Output planId As %String, durationMs As %Integer, input As %String, cause As %String, Output trigger As %String, Output timing As %DynamicObject, deferEffects As %Boolean = 0, Output deferred As %String) As %Status
{
	Set planId = "", trigger = "", deferred = "", entry = $TLevel, timing = {}, started = $ZHorolog
	If entry = 0 Quit ..Error("server_error", , "a plan is published only inside the caller's transaction")
	If $Get(^||Contrast.Request("locked")) '= workspaceId Quit ..Error("server_error", , "a plan is published only under the workspace lock")
	Set sc = $$$OK, opened = 0, newId = ""
	Try {
		Set rs = ..Rows("SELECT kind, generation, revision, planRevision, currentPlanId, rulesHash FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
		If 'rs.%Next() $$$ThrowStatus(..Error("not_found", , "no workspace "_workspaceId))
		Set kind = rs.%GetData(1), rowGeneration = rs.%GetData(2), revision = rs.%GetData(3)
		Set planRevision = rs.%GetData(4), currentPlanId = rs.%GetData(5), rulesHash = rs.%GetData(6)
		Do ..Ended(rs)
		If rowGeneration '= generation $$$ThrowStatus(..Error("generation_ended", {"currentGeneration": (+rowGeneration)}, "the workspace is in another generation"))
		If '$IsObject(plan) $$$ThrowStatus(..Error("server_error", , "no plan to publish"))

		// 1. A refresh that changes nothing writes nothing.
		Set skip = 0
		If skipEqual {
			Set rs = ..Rows("SELECT planDigest FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND id = ?", workspaceId, currentPlanId)
			If rs.%Next() && (rs.%GetData(1) = plan.planDigest) Set skip = 1
			Do ..Ended(rs)
		}
		If 'skip {
			// 2. The figures of the same input; they and the plan must come from one input document.
			Set sc = ..Unwrap(..Call("figures_json", input), .figures)
			If $$$ISERR(sc) $$$ThrowStatus(sc)
			Do timing.%Set("figuresMs", ..Milliseconds(started), "number")
			Set started = $ZHorolog
			If figures.inputsHash '= plan.inputsHash $$$ThrowStatus(..Error("server_error", , "the figures and the plan come from different inputs"))
			If plan.rulesHash '= rulesHash $$$ThrowStatus(..Error("server_error", , "the plan's rules hash differs from the workspace's"))

			TStart
			Set opened = 1
			Set newRevision = planRevision + 1, newId = "pl-"_generation_"-"_newRevision
			Do ..WritePlanRun(plan, workspaceId, generation, newId, newRevision, revision, cause, correlationId, durationMs)
			Do ..WritePlanLines(plan, workspaceId, generation, newId)
			// 4. The workspace points at the new plan before the shortage step reads it.
			&sql(UPDATE Contrast_Data.Workspace SET planRevision = :newRevision, currentPlanId = :newId WHERE id = :workspaceId)
			If (SQLCODE '= 0) || (%ROWCOUNT '= 1) $$$ThrowStatus(..Error("server_error", , "the workspace row was not updated: SQLCODE "_SQLCODE))
			Do ..WriteFigures(plan, figures, workspaceId, generation, newId, input)
			$$$ThrowOnError(##class(Contrast.Weather.Status).WriteFigure(workspaceId, newId))
			// The run-out positions are part of every figures answer: without them the board would lose its run-out
			// line and still look complete, so the publication stops instead.
			If figures.%GetTypeOf("runOut") '= "array" $$$ThrowStatus(..Error("server_error", , "the figures carry no run-out positions"))
			Set runOutJson = figures.runOut.%ToJSON()
			&sql(UPDATE Contrast_Data.PlanRun SET runOut = :runOutJson WHERE workspaceId = :workspaceId AND id = :newId)
			If (SQLCODE '= 0) || (%ROWCOUNT '= 1) $$$ThrowStatus(..Error("server_error", , "the run-out positions were not stored: SQLCODE "_SQLCODE))
			// The next lot of each part, for the board's next lot: a convenience the board reads as it is, so a figures
			// answer without it stores nothing and the publication goes on (the board then names no lot).
			If figures.%GetTypeOf("nextLots") = "object" {
				Set nextLotsJson = figures.nextLots.%ToJSON()
				&sql(UPDATE Contrast_Data.PlanRun SET nextLots = :nextLotsJson WHERE workspaceId = :workspaceId AND id = :newId)
				If (SQLCODE '= 0) || (%ROWCOUNT '= 1) Do ##class(Contrast.Log).Write("warn", "next_lots_not_stored", "the next lots of plan "_newId_" were not stored: SQLCODE "_SQLCODE, correlationId, workspaceId, generation)
			}
			If kind = "base" Do ..WriteLotEligibility(plan, figures, workspaceId, generation, newId)
			Set detail = {"cause": (cause), "planRevision": (newRevision), "planDigest": (plan.planDigest)}
			$$$ThrowOnError(..Audit(workspaceId, generation, "plan_published", "system", correlationId, "plan", newId, detail, .publishedId))
			Do timing.%Set("writeMs", ..Milliseconds(started), "number")
			Set started = $ZHorolog
			$$$ThrowOnError(##class(Contrast.Shortage).Step(workspaceId, generation, newId, plan, .held, input, deferEffects, .parts))
			Do timing.%Set("stepMs", ..Milliseconds(started), "number")
			If held '= "" {
				Do ..AddTrigger(workspaceId, publishedId, held)
				Set causeType = $Case(cause, "receipt": "receipt_recorded", "settings": "settings_changed", : "")
				If causeType '= "" {
					Set rs = ..Rows("SELECT TOP 1 id FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND generation = ? AND type = ? AND correlationId = ? ORDER BY seq DESC", workspaceId, generation, causeType, correlationId)
					If rs.%Next() {
						Do ..AddTrigger(workspaceId, rs.%GetData(1), held)
					} Else {
						Do ##class(Contrast.Log).Write("warn", "trigger_not_recorded", "no "_causeType_" event shares the publication's correlation id, so the trigger "_held_" is recorded on plan_published only", correlationId, workspaceId, generation)
					}
					Do ..Ended(rs)
				}
			}
			Do ##class(Contrast.BS.HandoffWorker).MarkCubes()
			TCommit
			Set opened = 0, planId = newId, trigger = held, deferred = parts  Do ..PacksAhead(workspaceId, generation, newId)
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) {
		While $TLevel > entry {
			TRollback 1
		}
		Set planId = "", trigger = "", deferred = ""
		Do ##class(Contrast.Log).Write("error", "publish_failed", ..Summary(sc), correlationId, workspaceId, generation)
	}
	Quit sc
}

/// The engine's options of a shortage of <var>partId</var> on the input text <var>input</var>, read from the input alone
/// with no plan run and no effect at hand (<code>{optionId, letter, legal, shipmentId, rulesPick}</code>, in table
/// order): the dock is then asked about the largest overdue shipment, where the bundle's option fact may name the
/// shipment whose receipt harms no order. Throws a <code>server_error</code> when the input does not read cleanly or
/// the engine fails; what went wrong goes to the log, never the input.
ClassMethod ShortageOptions(input As %String, partId As %String) As %DynamicArray
{
	Set text = ""
	Try {
		Do ..Module()
		Set text = ..OptionsText(input, partId)
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "engine_call_failed", "options of "_partId_": "_$Extract(..Describe(ex), 1, 400))
		Set text = ""
	}
	If text = "" $$$ThrowStatus(..Error("server_error", , "the engine gave no options for part "_partId))
	Quit ##class(%DynamicArray).%FromJSON(text)
}

/// The JSON text of the engine's options of <var>partId</var> on <var>input</var>; "" when the input has data errors.
ClassMethod OptionsText(input As %String, partId As %String) As %String [ Language = python, Private ]
{
    import json
    from contrast_engine import evidence, model
    reading = model.read(str(input))
    if reading.errors:
        return ""
    return json.dumps(evidence.options(reading.document, str(partId)))
}

/// The release check of a workspace under the caller's workspace lock: <method>BuildInput</method> for the whole
/// workspace, one <code>release_check_json</code> call with <var>request</var> (<code>{"selection": "due_now"}</code>
/// or <code>{"orderIds": [...]}</code>, already checked by the caller) and <method>Unwrap</method>. Returns the
/// engine's result: <code>releaseDigest</code> (null when nothing is accepted), <code>rulesHash</code>,
/// <code>planDigest</code>, <code>selection</code>, <code>selected</code>, <code>accepted</code>,
/// <code>excluded</code>, <code>refused</code> and <code>totals</code>. It writes nothing and opens no transaction,
/// so an approval calls it before its own.
/// <p>Throws a status of ours: <code>server_error</code> when the caller does not hold the workspace's lock, or when
/// the engine refuses the request (the caller checked the body, so that is our fault, and the log says so);
/// <code>data_error</code> with the engine's <code>errors</code>; any other code the engine gives.</p>
ClassMethod ReleaseCheck(workspaceId As %String, generation As %Integer, request As %DynamicObject) As %DynamicObject
{
	If $Get(^||Contrast.Request("locked")) '= workspaceId {
		$$$ThrowStatus(..Error("server_error", , "the release check runs only under the workspace lock"))
	}
	Set input = ..BuildInput(workspaceId, generation, "full")
	Set sc = ..Unwrap(..Call("release_check_json", input, request.%ToJSON()), .result)
	If $$$ISERR(sc) {
		Set code = ..ErrorCode(sc, , .message)
		If code = "bad_request" {
			Do ##class(Contrast.Log).Write("error", "release_request_refused", "the engine refused a release request the route had accepted: "_$Extract(message, 1, 200), $Get(^||Contrast.Request("cid")), workspaceId, generation)
			Set sc = ..Error("server_error", , "the engine refused the release request")
		}
		$$$ThrowStatus(sc)
	}
	Quit result
}

/// Adds the re-review trigger <var>trigger</var> to the detail of the audit row <var>auditId</var>, written earlier in
/// the same transaction, as canonical JSON again. Throws a <code>server_error</code> status when the row is not there.
ClassMethod AddTrigger(workspaceId As %String, auditId As %String, trigger As %String) [ Private ]
{
	Set row = ##class(Contrast.Data.AuditEvent).KeyIdxOpen(workspaceId, auditId)
	If '$IsObject(row) $$$ThrowStatus(..Error("server_error", , "no audit row "_auditId_" to record the trigger on"))
	Set detail = ##class(%DynamicObject).%FromJSON(row.detail)
	Do detail.%Set("trigger", trigger, "string")
	Set row.detail = ..Module().canonical."canonical_json"(detail.%ToJSON())
	$$$ThrowOnError(row.%Save())
}

/// The plan's one <code>PlanRun</code> row: the counts by state from <code>summary.byState</code>.
ClassMethod WritePlanRun(plan As %DynamicObject, workspaceId As %String, generation As %Integer, planId As %String, planRevision As %Integer, revision As %Integer, cause As %String, correlationId As %String, durationMs As %Integer) [ Private ]
{
	Set summary = plan.summary
	Set iter = summary.byState.%GetIterator()
	While iter.%GetNext(.key, .row) {
		Set orders(row.state) = row.orders, baskets(row.state) = row.baskets
	}
	Set run = ##class(Contrast.Data.PlanRun).%New()
	Set run.workspaceId = workspaceId, run.generation = generation, run.id = planId, run.planRevision = planRevision
	Set run.workspaceRevision = revision, run.cause = cause, run.planningDate = $ZDateH(plan.settings.planningDate, 3)
	Set run.rulesHash = plan.rulesHash, run.planDigest = plan.planDigest, run.inputsHash = plan.inputsHash
	Set run.engineVersion = plan.engineVersion, run.correlationId = correlationId
	Set run.openOrders = summary.openOrders, run.readyOrders = +$Get(orders("ready")), run.shortOrders = +$Get(orders("short"))
	Set run.noLastingStockOrders = +$Get(orders("no_lasting_stock")), run.releasedOrders = +$Get(orders("released"))
	Set run.remainingBaskets = summary.remainingBaskets, run.readyBaskets = +$Get(baskets("ready"))
	Set run.summary = summary.%ToJSON(), run.durationMs = durationMs, run.createdAt = $ZDateTime($ZTimeStamp, 3, 1, 0)
	$$$ThrowOnError(run.%Save())
}

/// One <code>PlanLine</code> per order of the plan, with the customer of each order read in one statement. Picks are
/// <code>{lotId, partId, quantity}</code> sorted by part, then lot; blockers are sorted by part.
ClassMethod WritePlanLines(plan As %DynamicObject, workspaceId As %String, generation As %Integer, planId As %String) [ Private ]
{
	Set rs = ..Rows("SELECT uid, customerId FROM SC_Data.SalesOrder WHERE orderStatus IN ("_..#OPENSTATUSES_")")
	While rs.%Next() {
		If rs.%GetData(1) '= "" Set customer(" "_rs.%GetData(1)) = rs.%GetData(2)
	}
	Do ..Ended(rs)
	Set iter = plan.orders.%GetIterator()
	While iter.%GetNext(.key, .order) {
		Set line = ##class(Contrast.Data.PlanLine).%New()
		Set line.workspaceId = workspaceId, line.generation = generation, line.planId = planId
		Set line.orderId = order.orderId, line.position = order.position, line.state = order.state, line.dueGroup = order.dueGroup
		Set line.committedShipDate = $ZDateH(order.committedShipDate, 3), line.placedDate = $ZDateH(order.placedDate, 3)
		Set line.shipDateForPlanning = $ZDateH(order.shipDateForPlanning, 3), line.boundaryDate = $ZDateH(order.boundary, 3)
		Set line.customerId = $Get(customer(" "_order.orderId))
		Set line.remainingBaskets = order.remainingBaskets
		Set line.remainingDemandBaskets = $Select(order.state = "released": 0, 1: order.remainingBaskets)
		Set line.primaryBlockerPartId = order.primaryBlocker, line.releaseId = order.releaseId
		Kill sorted
		Set picks = order.picks.%GetIterator()
		While picks.%GetNext(.k, .pick) {
			Set sorted(" "_pick.partId, " "_pick.lotId) = pick
		}
		Set out = [], p = ""
		For {
			Set p = $Order(sorted(p))
			Quit:p=""
			Set l = ""
			For {
				Set l = $Order(sorted(p, l), 1, pick)
				Quit:l=""
				Set item = {}
				Do item.%Set("lotId", pick.lotId, "string"), item.%Set("partId", pick.partId, "string"), item.%Set("quantity", pick.quantity, "number")
				Do out.%Push(item)
			}
		}
		Set line.picks = out.%ToJSON()
		Kill sorted
		Set blockers = order.blockers.%GetIterator()
		While blockers.%GetNext(.k, .blocker) {
			Set sorted(" "_blocker.partId) = blocker
		}
		Set out = [], p = ""
		For {
			Set p = $Order(sorted(p), 1, blocker)
			Quit:p=""
			Set item = {}
			Do item.%Set("availableAtTurn", blocker.availableAtTurn, "number"), item.%Set("cause", blocker.cause, "string")
			Do item.%Set("needed", blocker.needed, "number"), item.%Set("partId", blocker.partId, "string")
			Do item.%Set("shortfall", blocker.shortfall, "number")
			Do out.%Push(item)
		}
		Set line.blockers = out.%ToJSON()
		$$$ThrowOnError(line.%Save())
	}
}

/// The four <code>BoardFigure</code> rows of the workspace, rewritten: the supplier figure from the figures' record
/// of all suppliers, with its list of late deliveries by supplier named from the catalogue of <var>input</var>, the
/// document the figures were computed from; the two counts from the plan's summary; the stock figure's units, also out
/// of every unit on hand, its lots and their last day from the figures' lot bands and stock window; and humidity with
/// every figure null, which the weather's own figure then fills in <method>Publish</method>.
ClassMethod WriteFigures(plan As %DynamicObject, figures As %DynamicObject, workspaceId As %String, generation As %Integer, planId As %String, input As %String) [ Private ]
{
	&sql(DELETE FROM Contrast_Data.BoardFigure WHERE workspaceId = :workspaceId)
	If SQLCODE < 0 $$$ThrowStatus(..Error("server_error", , "the board figures were not removed: SQLCODE "_SQLCODE))
	Set date = $ZDateH(plan.settings.planningDate, 3), now = $ZDateTime($ZTimeStamp, 3, 1, 0)
	Set all = figures.suppliers.all
	For figureId = "supplier_on_time", "stock_inside_window", "orders_past_committed", "humidity" {
		Set row = ##class(Contrast.Data.BoardFigure).%New()
		Set row.workspaceId = workspaceId, row.generation = generation, row.figureId = figureId, row.formulaId = figureId_"_v1"
		Set row.planId = planId, row.planningDate = date, row.calculatedAt = now
		If figureId = "supplier_on_time" {
			Set row.numerator = all.onTimeRequested, row.secondNumerator = all.onTimeCommitted, row.denominator = all.delivered
			Set row.bySupplier = ..SupplierList(figures, input)
		} ElseIf figureId = "stock_inside_window" {
			Set row.value = plan.summary.stock.insideWindow, row.numerator = row.value, row.denominator = plan.summary.stock.onHand
			Set row.lotCount = figures.lotsByBand.insideWindow
			Set row.lotsExpireBy = $Select(figures.stockWindow.to = "": "", 1: $ZDateH(figures.stockWindow.to, 3))
		} ElseIf figureId = "orders_past_committed" {
			Set row.value = plan.summary.pastCommittedOrders
		}
		$$$ThrowOnError(row.%Save())
	}
}

/// The list "Late deliveries by supplier" of the supplier figure, as canonical JSON, from the figures' supplier
/// records and undelivered shipments and the names in the catalogue of <var>input</var>:
/// <ul><li><code>rows</code>: one per supplier with at least one delivered shipment, ranked by the share of its
/// deliveries late against the date it promised, compared as an exact fraction, most often late first, equal shares
/// by supplier id; <code>rank</code> from 1. A supplier the catalogue does not name is named by its id.</li>
/// <li><code>all</code>: every delivered shipment, with no rank and no supplier id, named "All suppliers".</li>
/// <li>On each, <code>delivered</code>, <code>lateCommitted</code> and <code>lateRequested</code> (late is delivered
/// minus on time, over delivered, in tenths of a percent rounded half up), <code>inTransit</code>, its shipments
/// still on the way, and <code>overdueShipments</code>, those of them past their promised date on the planning date
/// (the engine's own flag on each undelivered shipment, whatever the overdue basis says); the list's own
/// <code>inTransit</code> is that of <code>all</code>, for the list's foot.</li>
/// <li><code>allLateInTen</code>, the N of "N in 10 late" on <code>all</code>'s late against the promised date,
/// rounded half up; <code>dateRange</code>, the first and last delivery counted; <code>ranking</code> and
/// <code>rule</code>, the two fixed words of how the list is made.</li></ul>
/// Returns "" when no shipment is delivered at all: there is no share to rank and no date range to give.
ClassMethod SupplierList(figures As %DynamicObject, input As %String) As %String [ Private ]
{
	Set all = figures.suppliers.all
	If +all.delivered = 0 Quit ""
	Set names = ##class(%DynamicObject).%FromJSON(input).catalogue.suppliers
	Set iter = figures.inbound.%GetIterator()
	While iter.%GetNext(.key, .shipment) {
		If shipment.supplierId '= "" Set onTheWay(" "_shipment.supplierId) = $Get(onTheWay(" "_shipment.supplierId)) + 1
		If shipment.pastCommitted {
			Set pastPromised = $Get(pastPromised) + 1
			If shipment.supplierId '= "" Set pastPromised(" "_shipment.supplierId) = $Get(pastPromised(" "_shipment.supplierId)) + 1
		}
	}
	// Each supplier goes in before the first ranked one it is more often late than, or as often late and with an
	// earlier id; the shares are compared crosswise in whole numbers, never as rounded percentages.
	Set n = 0
	Set iter = figures.suppliers.suppliers.%GetIterator()
	While iter.%GetNext(.key, .record) {
		If +record.delivered = 0 Continue
		Set late = record.delivered - record.onTimeCommitted, at = n + 1
		For i = 1:1:n {
			Set other = ranked(i), ahead = (late * other.delivered) - ((other.delivered - other.onTimeCommitted) * record.delivered)
			If (ahead > 0) || ((ahead = 0) && (other.supplierId ] record.supplierId)) Set at = i Quit
		}
		For i = n:-1:at Set ranked(i + 1) = ranked(i)
		Set ranked(at) = record, n = n + 1
	}
	Set rows = []
	For i = 1:1:(n + 1) {
		Set record = $Select(i > n: all, 1: ranked(i)), delivered = record.delivered, out = {}
		If i > n {
			Do out.%Set("rank", "", "null"), out.%Set("supplierId", "", "null"), out.%Set("supplierName", "All suppliers", "string")
			Do out.%Set("inTransit", figures.inbound.%Size(), "number")
			Do out.%Set("overdueShipments", +$Get(pastPromised), "number")
		} Else {
			Set id = record.supplierId, name = $Select($IsObject(names): names.%Get(id), 1: "")
			Do out.%Set("rank", i, "number"), out.%Set("supplierId", id, "string"), out.%Set("supplierName", $Select(name = "": id, 1: name), "string")
			Do out.%Set("inTransit", +$Get(onTheWay(" "_id)), "number")
			Do out.%Set("overdueShipments", +$Get(pastPromised(" "_id)), "number")
		}
		Do out.%Set("delivered", delivered, "number")
		For target = "Committed", "Requested" {
			Set late = delivered - record.%Get("onTime"_target), percent = {}
			Do percent.%Set("numerator", late, "number"), percent.%Set("denominator", delivered, "number")
			Do percent.%Set("tenths", (2000 * late + delivered) \ (2 * delivered), "number")
			Do out.%Set("late"_target, percent)
		}
		If i > n Set allRow = out
		If i '> n Do rows.%Push(out)
	}
	Set list = {"ranking": "late_committed_share", "rule": "same_day_on_time", "rows": (rows), "all": (allRow)}
	Do list.%Set("dateRange", [(all.firstDelivery), (all.lastDelivery)])
	Set late = all.delivered - all.onTimeCommitted
	Do list.%Set("allLateInTen", (20 * late + all.delivered) \ (2 * all.delivered), "number")
	Do list.%Set("inTransit", allRow.inTransit, "number")
	Quit ..Module().canonical."canonical_json"(list.%ToJSON())
}

/// The base workspace's <code>LotEligibility</code> rows, rewritten whole from the figures' lots.
ClassMethod WriteLotEligibility(plan As %DynamicObject, figures As %DynamicObject, workspaceId As %String, generation As %Integer, planId As %String) [ Private ]
{
	&sql(DELETE FROM Contrast_Data.LotEligibility WHERE workspaceId = :workspaceId)
	If SQLCODE < 0 $$$ThrowStatus(..Error("server_error", , "the lot rows were not removed: SQLCODE "_SQLCODE))
	Set date = $ZDateH(plan.settings.planningDate, 3), window = $ZDateH(figures.stockWindow.boundaryDate, 3)
	Set iter = figures.lots.%GetIterator()
	While iter.%GetNext(.key, .lot) {
		Set row = ##class(Contrast.Data.LotEligibility).%New()
		Set row.workspaceId = workspaceId, row.generation = generation, row.lotId = lot.lotId, row.partId = lot.partId
		Set row.planId = planId, row.planningDate = date, row.windowDate = window, row.expiry = lot.expiry
		Set row.band = lot.band, row.quantity = lot.quantity, row.freeQuantity = lot.freeQuantity
		$$$ThrowOnError(row.%Save())
	}
}

/// The evidence bundle of <var>kind</var> for <var>subjectId</var> (kinds <code>shortage_decision</code> and
/// <code>part</code>: a part id; kind <code>order</code>: an order id), with <var>context</var>
/// <code>{"episodeId", "episodeState"}</code> (both null for an order or a part). The input and the current plan id
/// are read together under the workspace lock: the caller's when it holds it, else one taken for the reads only and
/// released before the engine call. The cached effects under that plan go to the engine: for a part, those of its
/// shipments; for an order, those of the shipments of every part that blocks it in the current plan, and none for an
/// order with no blockers. The effects the engine computed are stored by <method>StoreEffects</method>, only while the
/// workspace is still in the state, generation and plan read here. Returns the bundle; throws an error of ours (<code>workspace_busy</code>,
/// <code>not_found</code>, <code>generation_ended</code>, <code>data_error</code>, <code>server_error</code>).
/// <p>With <var>computeEffects</var> 0, for a read that must not wait while another process is computing these
/// effects, a bundle whose shipments are not all cached is made with no effect computed: every effect fact is the
/// engine's own for an effect it did not calculate (computed false, its counts null), even one the cache holds, since
/// which of them is ready is then not known for certain. <var>pending</var> is 1 for such a bundle, else 0.</p>
ClassMethod Bundle(workspaceId As %String, generation As %Integer, kind As %String, subjectId As %String, context As %DynamicObject, computeEffects As %Boolean = 1, Output pending As %Boolean) As %DynamicObject
{
	Set held = 0, sc = $$$OK, pending = 0
	If $Get(^||Contrast.Request("locked")) '= workspaceId {
		If '##class(Contrast.Workspace).Lock(workspaceId) $$$ThrowStatus(..Error("workspace_busy", , "the workspace is busy"))
		Set held = 1
	}
	Try {
		Set rs = ..Rows("SELECT generation, currentPlanId, state FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
		If 'rs.%Next() $$$ThrowStatus(..Error("not_found", , "no workspace "_workspaceId))
		Set rowGeneration = rs.%GetData(1), planId = rs.%GetData(2), rowState = rs.%GetData(3)
		Do ..Ended(rs)
		If rowGeneration '= generation $$$ThrowStatus(..Error("generation_ended", {"currentGeneration": (+rowGeneration)}, "the workspace is in another generation"))
		Set rs = ..Rows("SELECT rulesHash FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND id = ?", workspaceId, planId)
		If 'rs.%Next() $$$ThrowStatus(..Error("server_error", , "the workspace has no current plan"))
		Set planRulesHash = rs.%GetData(1)
		Do ..Ended(rs)
		Set input = ..BuildInput(workspaceId, generation, "full")
		Set shipments = ..BundleShipments(workspaceId, planId, kind, subjectId)
		Set cached = ..CachedEffects(workspaceId, generation, planId, shipments)
		Set pending = 'computeEffects && (cached.%Size() < shipments.%Size())
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If held Do ##class(Contrast.Workspace).Unlock(workspaceId)
	If $$$ISERR(sc) $$$ThrowStatus(sc)

	Set request = {}
	Do request.%Set("kind", kind, "string"), request.%Set("subjectId", subjectId, "string")
	If $IsObject(context) {
		Do request.%Set("context", context)
	} Else {
		Do request.%Set("context", "", "null")
	}
	Do request.%Set("effects", cached)
	If pending {
		Set sc = ..Unwrap(..Uncalculated(input, request.%ToJSON()), .result)
	} Else {
		Set sc = ..Unwrap(..Call("bundle_json", input, request.%ToJSON()), .result)
	}
	If $$$ISERR(sc) {
		Set code = ..ErrorCode(sc, , .message)
		Do ##class(Contrast.Log).Write("error", "bundle_failed", ..Summary(sc), , workspaceId, generation)
		// The request is made here, so the engine refusing it is a fault of ours.
		If code = "bad_request" Set sc = ..Error("server_error", , message)
		$$$ThrowStatus(sc)
	}
	If result.bundle.rulesHash '= planRulesHash $$$ThrowStatus(..Error("server_error", , "the bundle's rules hash differs from the plan's"))
	$$$ThrowOnError(..StoreEffects(workspaceId, generation, planId, result.computedEffects, rowState))
	Quit result.bundle
}

/// The envelope of <code>bundle_json</code> on <var>input</var> and <var>request</var> with no effect computed, as
/// <method>Call</method> answers it: the engine's limit on the effects one bundle computes is set to none for this
/// call and put back after it, so each effect fact is the one the engine gives past its limit. It never throws.
ClassMethod Uncalculated(input As %String, request As %String) As %DynamicObject [ Private ]
{
	Set answer = ""
	Try {
		Do ..Module()
		Set answer = ##class(%DynamicObject).%FromJSON(..UncalculatedText(input, request))
		If '$IsObject(answer) || (answer.%GetTypeOf("ok") '= "boolean") {
			Do ##class(Contrast.Log).Write("error", "engine_call_failed", "bundle_json with no effect: the answer is not an envelope")
			Set answer = ..Failure("server_error", "PythonException")
		}
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "engine_call_failed", "bundle_json with no effect: "_$Extract(..Describe(ex), 1, 400))
		Set answer = ..Failure("server_error", "PythonException")
	}
	Quit answer
}

/// The text <code>bundle_json</code> answers on <var>input</var> and <var>request</var> while the engine computes
/// no effect.
ClassMethod UncalculatedText(input As %String, request As %String) As %String [ Language = python, Private ]
{
    import contrast_engine
    from contrast_engine import evidence
    limit = evidence.EFFECT_LIMIT
    evidence.EFFECT_LIMIT = 0
    try:
        return contrast_engine.bundle_json(str(input), str(request))
    finally:
        evidence.EFFECT_LIMIT = limit
}

/// The shipments whose cached effects a bundle of <var>kind</var> for <var>subjectId</var> takes under the plan
/// <var>planId</var>: for an order, those of the parts in its plan line's blockers, each once, in part order; for any
/// other kind, those of the part <var>subjectId</var>.
ClassMethod BundleShipments(workspaceId As %String, planId As %String, kind As %String, subjectId As %String) As %DynamicArray
{
	If kind '= "order" Quit ..PartShipments(subjectId)
	Set shipments = []
	Set rs = ..Rows("SELECT blockers FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND orderId = ?", workspaceId, planId, subjectId)
	Set blockers = $Select(rs.%Next(): rs.%GetData(1), 1: "")
	Do ..Ended(rs)
	If blockers = "" Quit shipments
	Set iter = ##class(%DynamicArray).%FromJSON(blockers).%GetIterator()
	While iter.%GetNext(.key, .blocker) {
		If blocker.partId '= "" Set part(" "_blocker.partId) = ""
	}
	Set p = ""
	For {
		Set p = $Order(part(p))
		Quit:p=""
		Set each = ..PartShipments($Extract(p, 2, *)).%GetIterator()
		While each.%GetNext(.key, .shipmentId) {
			If '$Data(seen(" "_shipmentId)) Set seen(" "_shipmentId) = "" Do shipments.%Push(shipmentId, "string")
		}
	}
	Quit shipments
}

/// Which lots of <var>partId</var> would serve <var>quantity</var> units now, for a ship date of <var>shipDate</var>
/// (<code>YYYY-MM-DD</code>; "" for the planning date), the next to expire first. It takes no lock, opens no
/// transaction and writes nothing: the input of the part is built and <code>next_lots_json</code> answers on it.
/// Returns the engine's answer without its <code>planningDate</code>, and with <code>shipDate</code> (the argument, or
/// the planning date for ""), <code>shipDateRaised</code> (true only when a given ship date is before the planning
/// date), <code>shelfLifeDays</code> and <code>partName</code> (null for a part the catalogue does not name), both
/// read from the same input, and the two members of <method>NextLotsOtherReading</method>. Throws an error of ours:
/// <code>not_found</code> (no workspace, or a part not in its input), <code>generation_ended</code>, <code>data_error</code>,
/// and <code>server_error</code> when the engine refuses the request, since the route has checked it first.
ClassMethod NextLots(workspaceId As %String, generation As %Integer, partId As %String, quantity As %Integer, shipDate As %String = "") As %DynamicObject
{
	Do ..CurrentPlan(workspaceId, generation)
	Set input = ..BuildInput(workspaceId, generation, partId)
	Set request = {}
	Do request.%Set("partId", partId, "string"), request.%Set("quantity", quantity, "number")
	If shipDate = "" {
		Do request.%Set("shipDate", "", "null")
	} Else {
		Do request.%Set("shipDate", shipDate, "string")
	}
	Set sc = ..Unwrap(..Call("next_lots_json", input, request.%ToJSON()), .result)
	If $$$ISERR(sc) {
		If ..ErrorCode(sc, , .message) = "bad_request" {
			Do ##class(Contrast.Log).Write("error", "next_lots_request_refused", "the engine refused a next-lot request the route had accepted: "_$Extract(message, 1, 200), $Get(^||Contrast.Request("cid")), workspaceId, generation)
			Set sc = ..Error("server_error", , "the engine refused the next-lot request")
		}
		$$$ThrowStatus(sc)
	}
	Do ..NextLotsOtherReading(input, request.%ToJSON(), result)
	Set document = ##class(%DynamicObject).%FromJSON(input)
	Set planningDate = result.planningDate
	Do result.%Remove("planningDate")
	Do result.%Set("shipDate", $Select(shipDate = "": planningDate, 1: shipDate), "string")
	Do result.%Set("shipDateRaised", (shipDate '= "") && (planningDate ] shipDate), "boolean")
	Do result.%Set("shelfLifeDays", document.settings.shelfLifeDays, "number")
	Set parts = document.catalogue.parts
	If $IsObject(parts) && (parts.%GetTypeOf(partId) = "string") {
		Do result.%Set("partName", parts.%Get(partId), "string")
	} Else {
		Do result.%Set("partName", "", "null")
	}
	Quit result
}

/// The conditional effect of one undelivered shipment <var>shipmentId</var> on the current plan: the orders it would
/// make ready and those it would hold up. The plan id and the cached effect are read under the workspace lock, the
/// caller's when it holds it, else one taken for the reads only and released on every way out of them. A cached
/// effect of that plan answers without the engine; otherwise <code>effect_json</code> answers on the whole input read
/// under the same lock, and its result is stored under that plan id once the lock is released. A hit and a miss give
/// equal JSON. Throws an error of ours: <code>workspace_busy</code>, <code>not_found</code> (no workspace, or a
/// shipment that is not in its input), <code>generation_ended</code>, <code>bad_request</code> with
/// <code>{"field": "shipmentId", "reason"}</code> for a shipment that is delivered or received, <code>data_error</code>
/// and <code>server_error</code>.
ClassMethod Effect(workspaceId As %String, generation As %Integer, shipmentId As %String) As %DynamicObject
{
	Set held = 0, sc = $$$OK, result = "", input = "", planId = ""
	If $Get(^||Contrast.Request("locked")) '= workspaceId {
		If '##class(Contrast.Workspace).Lock(workspaceId) $$$ThrowStatus(..Error("workspace_busy", , "the workspace is busy"))
		Set held = 1
	}
	Try {
		Set planId = ..CurrentPlan(workspaceId, generation)
		Set ids = []
		Do ids.%Push(shipmentId, "string")
		Set cached = ..CachedEffects(workspaceId, generation, planId, ids)
		If cached.%Size() > 0 {
			Set result = cached.%Get(0)
		} Else {
			Set input = ..BuildInput(workspaceId, generation, "full")
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If held Do ##class(Contrast.Workspace).Unlock(workspaceId)
	If $$$ISERR(sc) $$$ThrowStatus(sc)
	If $IsObject(result) Quit result

	Set request = {}
	Do request.%Set("shipmentId", shipmentId, "string")
	Set sc = ..Unwrap(..Call("effect_json", input, request.%ToJSON()), .result)
	If $$$ISERR(sc) {
		If ..ErrorCode(sc, , .message) = "bad_request" Set sc = ..Error("bad_request", {"field": "shipmentId", "reason": (message)}, message)
		$$$ThrowStatus(sc)
	}
	Set effects = []
	Do effects.%Push(result)
	$$$ThrowOnError(..StoreEffects(workspaceId, generation, planId, effects))
	Quit result
}

/// The answer of the engine's entry point <var>entry</var> that takes an input and a request, called by its name on
/// <var>module</var>, the imported engine: <code>release_check_json</code>, <code>packs_json</code> and
/// <code>packs_at_json</code>, the entries <method>Call</method> does not name itself.
ClassMethod Entry(module As %SYS.Python, entry As %String, input As %String, request As %String) As %String [ Language = python, Private ]
{
	return getattr(module, entry)(input, request)
}

/// The subscript under a plan's node of the effect cache that holds the sweeps of <method>Packs</method>: a shipment
/// id never starts with a space, so it is never read as a shipment's effect.
Parameter PACKSNODE = " packs";

/// How many packs of an undelivered shipment are enough: the effect of <var>shipmentId</var> on the current plan at
/// every whole quantity of part <var>partId</var>, the shipment's other lines received in full, and at one quantity,
/// with the orders it makes ready and short. Returns <code>{"planId", "sweep", "at"}</code>: the plan the input was
/// read under, the sweep as
/// <code>packs_json</code> gives it, and <code>packs_at_json</code>'s answer at <var>quantity</var> (a whole number of
/// 0 or more, or "" for the fewest that make <var>orderId</var> ready, or for the full quantity when no order is given
/// or none makes it ready). The sweep runs the allocation once per quantity, so it is kept in the effect cache under
/// the plan it was computed for (<parameter>PACKSNODE</parameter>): the plan id, a kept sweep and the input are read
/// under the workspace lock, the caller's or one taken for the reads only, and the engine runs after it is released;
/// a new sweep is stored only while that plan is still the workspace's (<method>StorePacks</method>).
/// <var>timing</var> holds <code>sweepMs</code> (0 when the sweep was kept) and <code>atMs</code>. Throws an error of
/// ours: <code>workspace_busy</code>, <code>not_found</code> (no workspace, or a shipment that is not in its input),
/// <code>generation_ended</code>, <code>bad_request</code> with <code>{"field", "reason"}</code> for a shipment that
/// is delivered or received or carries none of the part (field <code>shipmentId</code>) and for a quantity above the
/// shipment's units of the part (field <code>quantity</code>), <code>data_error</code> and <code>server_error</code>.
ClassMethod Packs(workspaceId As %String, generation As %Integer, shipmentId As %String, partId As %String, orderId As %String = "", quantity As %String = "", Output timing As %DynamicObject) As %DynamicObject
{
	Set held = 0, sc = $$$OK, sweep = "", input = "", planId = "", timing = {"sweepMs": 0, "atMs": 0}
	If $Get(^||Contrast.Request("locked")) '= workspaceId {
		If '##class(Contrast.Workspace).Lock(workspaceId) $$$ThrowStatus(..Error("workspace_busy", , "the workspace is busy"))
		Set held = 1
	}
	Try {
		Set planId = ..CurrentPlan(workspaceId, generation)
		Set text = $Get(^Contrast.Effect(workspaceId, generation, planId, ..#PACKSNODE, shipmentId, partId))
		If text '= "" Set sweep = ##class(%DynamicObject).%FromJSON(text)
		Set input = ..BuildInput(workspaceId, generation, "full")
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If held Do ##class(Contrast.Workspace).Unlock(workspaceId)
	If $$$ISERR(sc) $$$ThrowStatus(sc)

	If '$IsObject(sweep) {
		Set started = $ZHorolog
		Set request = {"shipmentId": (shipmentId), "partId": (partId)}
		Set sc = ..Unwrap(..Call("packs_json", input, request.%ToJSON()), .sweep)
		If $$$ISERR(sc) $$$ThrowStatus(..PacksRefusal(sc, "shipmentId"))
		Do timing.%Set("sweepMs", ..Milliseconds(started), "number")
		$$$ThrowOnError(..StorePacks(workspaceId, generation, planId, sweep))
	}
	If quantity = "" {
		Set quantity = sweep.fullQuantity
		If orderId '= "" {
			Set iter = sweep.orders.%GetIterator()
			While iter.%GetNext(, .entry) {
				If entry.orderId = orderId Set quantity = entry.fewest Quit
			}
		}
	}
	Set request = {"shipmentId": (shipmentId), "partId": (partId)}
	Do request.%Set("quantity", +quantity, "number")
	Set started = $ZHorolog
	Set sc = ..Unwrap(..Call("packs_at_json", input, request.%ToJSON()), .at)
	If $$$ISERR(sc) $$$ThrowStatus(..PacksRefusal(sc, "shipmentId"))
	Do timing.%Set("atMs", ..Milliseconds(started), "number")
	Quit {"planId": (planId), "sweep": (sweep), "at": (at)}
}

/// A refusal of the engine on a packs call as the route answers it: a <code>bad_request</code> carries
/// <code>{"field", "reason": "out_of_range"}</code>, the field <code>quantity</code> when the engine's message is about
/// the quantity and <var>field</var> otherwise (a shipment that is not on its way or carries none of the part is the
/// shipment's fault); the engine's message stays in the log. Any other error is returned as it is.
ClassMethod PacksRefusal(sc As %Status, field As %String) As %Status [ Private ]
{
	If ..ErrorCode(sc, , .message) '= "bad_request" Quit sc
	If $Extract(message, 1, 8) = "quantity" Set field = "quantity"
	Quit ..Error("bad_request", {"field": (field), "reason": "out_of_range"}, message)
}

/// Keeps the sweep <var>sweep</var> of <method>Packs</method> under the plan <var>planId</var>, keyed by its shipment
/// and part, as canonical JSON, only while the workspace is still what it was computed for: under the workspace lock
/// (the caller's when it holds it, else one taken for the store alone), the row must still exist in generation
/// <var>generation</var> with <var>planId</var> its current plan. Otherwise, or when the lock is not granted, it keeps
/// nothing and answers OK: the sweep is derived, and a later read computes it again. A reset, a purge and the
/// housekeeping of old plans remove it with the plan's effects.
ClassMethod StorePacks(workspaceId As %String, generation As %Integer, planId As %String, sweep As %DynamicObject) As %Status [ Private ]
{
	Set sc = $$$OK, held = 0
	Try {
		If $Get(^||Contrast.Request("locked")) '= workspaceId {
			If '##class(Contrast.Workspace).Lock(workspaceId) Quit
			Set held = 1
		}
		Set rs = ..Rows("SELECT generation, currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
		Set current = rs.%Next() && (rs.%GetData(1) = generation) && (rs.%GetData(2) = planId)
		Do ..Ended(rs)
		If 'current Quit
		Set canonical = ..Module().canonical
		Set ^Contrast.Effect(workspaceId, generation, planId, ..#PACKSNODE, sweep.shipmentId, sweep.partId) = canonical."canonical_json"(sweep.%ToJSON())
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "packs_not_stored", $Extract(..Describe(ex), 1, 400), , workspaceId, generation)
		Set sc = ..Error("server_error", , "the sweep was not stored")
	}
	If held Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit sc
}

/// What recording a dock receipt would change, under the caller's workspace lock: <method>BuildInput</method> for the
/// whole workspace (its catalogue names every customer, part and supplier the answer mentions), one
/// <code>receipt_preview_json</code> call with <var>request</var> (<code>{"receiptId", "shipmentId", "receivedOn",
/// "lines", "listLimit"}</code>, already checked by the caller) and <method>Unwrap</method>. Returns the answer of
/// <code>POST /receipts/preview</code>: <code>context</code>; <code>basis</code>, the plan and the revisions the preview
/// ran on; the engine's <code>shipment</code>, <code>lines</code> and <code>change</code> as the engine gives them; and
/// <code>conditionalEffect</code>, the effect cached for the basis plan (<method>CachedEffects</method>) or null. It
/// writes nothing and opens no transaction, so the record runs it before its own; it never computes an effect, since
/// that would write the cache. <var>timing</var> holds the milliseconds of the input's build and of the engine's run.
/// <p>Throws a status of ours: <code>server_error</code> when the caller does not hold the workspace's lock, or when
/// the engine refuses a request or a shipment the caller had accepted (the log says so); <code>generation_ended</code>;
/// <code>data_error</code> with the engine's <code>errors</code>; any other code the engine gives.</p>
ClassMethod ReceiptPreview(workspaceId As %String, generation As %Integer, request As %DynamicObject, Output timing As %DynamicObject) As %DynamicObject
{
	Set timing = {}
	If $Get(^||Contrast.Request("locked")) '= workspaceId {
		$$$ThrowStatus(..Error("server_error", , "a receipt's preview runs only under the workspace lock"))
	}
	Set rs = ..Rows("SELECT generation, revision, planRevision, currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If 'rs.%Next() $$$ThrowStatus(..Error("not_found", , "no workspace "_workspaceId))
	Set rowGeneration = rs.%GetData(1), revision = rs.%GetData(2), planRevision = rs.%GetData(3), planId = rs.%GetData(4)
	Do ..Ended(rs)
	If rowGeneration '= generation $$$ThrowStatus(..Error("generation_ended", {"currentGeneration": (+rowGeneration)}, "the workspace is in another generation"))

	Set started = $ZHorolog
	Set input = ..BuildInput(workspaceId, generation, "full")
	Do timing.%Set("inputMs", ..Milliseconds(started), "number")
	Set started = $ZHorolog
	Set sc = ..Unwrap(..Call("receipt_preview_json", input, request.%ToJSON()), .result)
	Do timing.%Set("engineMs", ..Milliseconds(started), "number")
	If $$$ISERR(sc) {
		Set code = ..ErrorCode(sc, , .message)
		If (code = "bad_request") || (code = "not_found") {
			Do ##class(Contrast.Log).Write("error", "receipt_request_refused", "the engine refused a receipt the route had accepted: "_code_": "_$Extract(message, 1, 200), $Get(^||Contrast.Request("cid")), workspaceId, generation)
			Set sc = ..Error("server_error", , "the engine refused the receipt")
		}
		$$$ThrowStatus(sc)
	}

	Set answer = {}
	Do answer.%Set("context", ##class(Contrast.Workspace).Context(workspaceId))
	Set basis = {"planId": (planId)}
	Do basis.%Set("planRevision", planRevision, "number")
	Do basis.%Set("workspaceRevision", revision, "number")
	Do answer.%Set("basis", basis)
	Do answer.%Set("shipment", result.shipment)
	Do answer.%Set("lines", result.lines)
	Do answer.%Set("change", result.change)
	Set ids = []
	Do ids.%Push(request.shipmentId, "string")
	Set cached = ..CachedEffects(workspaceId, generation, planId, ids)
	If cached.%Size() > 0 {
		Do answer.%Set("conditionalEffect", ..ConditionalEffect(cached.%Get(0)))
	} Else {
		Do answer.%Set("conditionalEffect", "", "null")
	}
	Quit answer
}

/// A cached effect of the engine as the API's <code>ConditionalEffect</code>: whether it was computed, its six counts
/// (null when it was not), the basis, and what the orders it costs become short of, each ingredient with its name
/// from the product's records (null when it was not computed).
ClassMethod ConditionalEffect(effect As %DynamicObject) As %DynamicObject [ Private ]
{
	Set computed = ''effect.computed
	Set out = {}
	Do out.%Set("computed", computed, "boolean")
	For key = "ordersGained", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets" {
		If computed && (effect.%GetTypeOf(key) = "number") {
			Do out.%Set(key, effect.%Get(key), "number")
		} Else {
			Do out.%Set(key, "", "null")
		}
	}
	Do out.%Set("basis", "verified_receipt_with_expiry")
	If 'computed || (effect.%GetTypeOf("lostByPart") '= "array") {
		Do out.%Set("lostByPart", "", "null")
		Quit out
	}
	Set lost = []
	Set iter = effect.lostByPart.%GetIterator()
	While iter.%GetNext(, .entry) {
		Set one = {"partId": (entry.partId)}
		Set rs = ..Rows("SELECT name FROM SC_Data.Product WHERE uid = ?", entry.partId)
		Set name = $Select(rs.%Next(): rs.%GetData(1), 1: "")
		Do ..Ended(rs)
		If name = "" { Do one.%Set("partName", "", "null") } Else { Do one.%Set("partName", name) }
		Do one.%Set("orders", entry.orders, "number"), one.%Set("baskets", entry.baskets, "number")
		Do lost.%Push(one)
	}
	Do out.%Set("lostByPart", lost)
	Quit out
}

/// The current plan id of the workspace row, after the checks every reader makes: no row is <code>not_found</code>,
/// another generation is <code>generation_ended</code> with <code>{"currentGeneration"}</code>. Throws the error.
ClassMethod CurrentPlan(workspaceId As %String, generation As %Integer) As %String [ Private ]
{
	Set rs = ..Rows("SELECT generation, currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If 'rs.%Next() $$$ThrowStatus(..Error("not_found", , "no workspace "_workspaceId))
	Set rowGeneration = rs.%GetData(1), planId = rs.%GetData(2)
	Do ..Ended(rs)
	If rowGeneration '= generation $$$ThrowStatus(..Error("generation_ended", {"currentGeneration": (+rowGeneration)}, "the workspace is in another generation"))
	Quit planId
}

/// The ids of the supply shipments that have a line of <var>partId</var>, in one statement. A cached effect is always
/// of one of them, so this is the only filter <method>Bundle</method> applies before the engine picks its set.
/// <code>%EXACT</code> keeps each id as stored: <code>DISTINCT</code> alone gives the collated, upper-case form.
ClassMethod PartShipments(partId As %String) As %DynamicArray
{
	Set shipments = []
	Set rs = ..Rows("SELECT DISTINCT %EXACT(supplyShipmentId) FROM SC_Data.SupplyShipmentLine WHERE productId = ?", partId)
	While rs.%Next() {
		If rs.%GetData(1) '= "" Do shipments.%Push(rs.%GetData(1), "string")
	}
	Do ..Ended(rs)
	Quit shipments
}

/// The cached effects of <var>shipmentIds</var> under the plan <var>planId</var>, in the order of
/// <var>shipmentIds</var>; a shipment with no cached effect is left out.
ClassMethod CachedEffects(workspaceId As %String, generation As %Integer, planId As %String, shipmentIds As %DynamicArray) As %DynamicArray
{
	Set effects = []
	Set iter = shipmentIds.%GetIterator()
	While iter.%GetNext(.key, .shipmentId) {
		Set text = $Get(^Contrast.Effect(workspaceId, generation, planId, shipmentId))
		If text '= "" Do effects.%Push(##class(%DynamicObject).%FromJSON(text))
	}
	Quit effects
}

/// The one writer of the effect cache: stores each effect of <var>effects</var> under the plan <var>planId</var> as
/// canonical JSON, keyed by its <code>shipmentId</code>, only when no effect is stored for that shipment yet, and only
/// while the workspace is still what they were computed for. It looks under the workspace lock, the one a reset and a
/// purge take (the caller's when it holds it, else one taken for the store alone, never for the computing): the
/// workspace's row must still exist, in generation <var>generation</var>, with <var>planId</var> its current plan and,
/// when <var>state</var> is given, in that state. Otherwise, or when the lock is not granted, it stores nothing, writes
/// one log line <code>effects_outdated</code> saying why, sets <code>^||Contrast.EffectsOutdated</code> for the
/// process, and answers OK: the effects are derived, and a later read computes them again, while a reset or a purge
/// that came between the computing and the store leaves no entry of an ended generation or a gone workspace behind. It
/// opens no transaction: inside a publication its nodes roll back with it.
/// <p>In test mode, <code>^Contrast.Test("hold", "storeEffects", workspaceId)</code> set holds the call before the
/// lock, for at most a minute while the node stays, with <code>^Contrast.Test("held", "storeEffects", workspaceId)</code>
/// holding the process id meanwhile, so a test can change the workspace between the computing and the store.</p>
ClassMethod StoreEffects(workspaceId As %String, generation As %Integer, planId As %String, effects As %DynamicArray, state As %String = "") As %Status
{
	Set sc = $$$OK, held = 0
	Try {
		If '$IsObject(effects) || (effects.%Size() = 0) Quit
		If $Data(^Contrast.Test("hold", "storeEffects", workspaceId)) Do ..HoldStore(workspaceId)
		If $Get(^||Contrast.Request("locked")) '= workspaceId {
			If '##class(Contrast.Workspace).Lock(workspaceId) {
				Do ..Outdated(workspaceId, generation, planId, effects, "lock was not granted")
				Quit
			}
			Set held = 1
		}
		Set rs = ..Rows("SELECT generation, currentPlanId, state FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
		If 'rs.%Next() {
			Set why = "no longer exists"
		} Else {
			Set why = $Select(rs.%GetData(1) '= generation: "is now in generation "_rs.%GetData(1), rs.%GetData(2) '= planId: "now has the plan "_rs.%GetData(2), (state '= "") && (rs.%GetData(3) '= state): "is now "_rs.%GetData(3), 1: "")
		}
		Do ..Ended(rs)
		If why '= "" {
			Do ..Outdated(workspaceId, generation, planId, effects, why)
			Quit
		}
		Set canonical = ..Module().canonical
		Set iter = effects.%GetIterator()
		While iter.%GetNext(.key, .effect) {
			Set shipmentId = effect.shipmentId
			If shipmentId = "" Continue
			If $Data(^Contrast.Effect(workspaceId, generation, planId, shipmentId)) Continue
			Set ^Contrast.Effect(workspaceId, generation, planId, shipmentId) = canonical."canonical_json"(effect.%ToJSON())
		}
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "effects_not_stored", $Extract(..Describe(ex), 1, 400), , workspaceId, generation)
		Set sc = ..Error("server_error", , "the effects were not stored")
	}
	If held Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit sc
}

/// <method>StoreEffects</method> stores nothing: one log line says why, and the process is marked.
ClassMethod Outdated(workspaceId As %String, generation As %Integer, planId As %String, effects As %DynamicArray, why As %String) [ Private ]
{
	Set ^||Contrast.EffectsOutdated = 1
	Do ##class(Contrast.Log).Write("info", "effects_outdated", "the effects of "_effects.%Size()_" shipments computed under "_planId_" of generation "_generation_" were not stored: the workspace "_why, , workspaceId, generation)
}

/// The test point of <method>StoreEffects</method>: in test mode only, waits while
/// <code>^Contrast.Test("hold", "storeEffects", workspaceId)</code> is set, at most a minute.
ClassMethod HoldStore(workspaceId As %String) [ Private ]
{
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" Quit
	Set ^Contrast.Test("held", "storeEffects", workspaceId) = $Job
	Set until = $ZHorolog + 60
	While $Data(^Contrast.Test("hold", "storeEffects", workspaceId)) && ($ZHorolog < until) { Hang 0.1 }
	Kill ^Contrast.Test("held", "storeEffects", workspaceId)
}

/// The one audit method: writes one <code>AuditEvent</code> inside the caller's transaction and under its workspace
/// lock, after the caller's own row writes. Its id is <code>au-&lt;generation&gt;-&lt;n&gt;</code> and its
/// <code>seq</code> <code>n</code>, from <code>^Contrast.Seq(workspaceId, generation, "au")</code>; the planning date
/// and the workspace revision are read from the <code>Workspace</code> row; <var>detail</var> is stored as canonical
/// JSON (<code>{}</code> when ""). <var>objectType</var> "" is null. Refused, with nothing written: no transaction, no
/// lock, an empty correlation id, or a type, actor or object type outside its list.
ClassMethod Audit(workspaceId As %String, generation As %Integer, type As %String, actor As %String, correlationId As %String, objectType As %String = "", objectId As %String = "", detail As %DynamicObject = "", Output auditId As %String) As %Status
{
	Set auditId = ""
	If $TLevel = 0 Quit ..Error("server_error", , "an audit row is written only inside the caller's transaction")
	If $Get(^||Contrast.Request("locked")) '= workspaceId Quit ..Error("server_error", , "an audit row is written only under the workspace lock")
	If correlationId = "" Quit ..Error("server_error", , "an audit row needs a correlation id")
	If (type = "") || $$$ISERR(##class(Contrast.Data.AuditEvent).typeIsValid(type)) Quit ..Error("server_error", , "unknown audit type "_$Extract(type, 1, 32))
	If (actor = "") || $$$ISERR(##class(Contrast.Data.AuditEvent).actorIsValid(actor)) Quit ..Error("server_error", , "unknown actor "_$Extract(actor, 1, 16))
	If (objectType '= "") && $$$ISERR(##class(Contrast.Data.AuditEvent).objectTypeIsValid(objectType)) Quit ..Error("server_error", , "unknown object type "_$Extract(objectType, 1, 32))
	Set sc = $$$OK
	Try {
		&sql(SELECT planningDate, revision INTO :planningDate, :revision FROM Contrast_Data.Workspace WHERE id = :workspaceId)
		If SQLCODE = 100 $$$ThrowStatus(..Error("not_found", , "no workspace "_workspaceId))
		If SQLCODE '= 0 $$$ThrowStatus(..Error("server_error", , "the workspace row was not read: SQLCODE "_SQLCODE))
		Set text = $Select($IsObject(detail): ..Module().canonical."canonical_json"(detail.%ToJSON()), 1: "{}")
		Set n = $Increment(^Contrast.Seq(workspaceId, generation, "au"))
		Set row = ##class(Contrast.Data.AuditEvent).%New()
		Set row.workspaceId = workspaceId, row.generation = generation, row.id = "au-"_generation_"-"_n, row.seq = n
		Set row.type = type, row.at = $ZDateTime($ZTimeStamp, 3, 1, 0), row.planningDate = planningDate
		Set row.workspaceRevision = revision, row.actor = actor, row.objectType = objectType, row.objectId = objectId
		Set row.detail = text, row.correlationId = correlationId
		$$$ThrowOnError(row.%Save())
		Set auditId = row.id
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// A prepared statement in logical mode, executed with <var>args</var>: a quantity comes as a canonical number and a
/// time stamp as <code>YYYY-MM-DD hh:mm:ss</code>; our own date columns are read through <code>%ODBCOUT</code>. Throws a <code>server_error</code> status when
/// it fails; the log gets the SQLCODE and our statement's text, which holds no value (they are passed as arguments).
ClassMethod Rows(sql As %String, args...) As %SQL.StatementResult [ Private ]
{
	Set statement = ##class(%SQL.Statement).%New()
	Set sc = statement.%Prepare(sql)
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "engine_input_failed", "a statement did not prepare: "_$Extract($SYSTEM.Status.GetErrorText(sc), 1, 300))
		$$$ThrowStatus(..Error("server_error", , "a statement did not prepare"))
	}
	Set rs = statement.%Execute(args...)
	If rs.%SQLCODE < 0 {
		Do ##class(Contrast.Log).Write("error", "engine_input_failed", "a statement failed: SQLCODE "_rs.%SQLCODE_" in "_$Extract(sql, 1, 200))
		$$$ThrowStatus(..Error("server_error", , "a statement failed"))
	}
	Quit rs
}

/// Throws a <code>server_error</code> status when the fetch loop over <var>rs</var> ended on an error; the log gets its
/// SQLCODE only, since the product's message can quote a value.
ClassMethod Ended(rs As %SQL.StatementResult) [ Private ]
{
	If rs.%SQLCODE < 0 {
		Do ##class(Contrast.Log).Write("error", "engine_input_failed", "a fetch failed: SQLCODE "_rs.%SQLCODE)
		$$$ThrowStatus(..Error("server_error", , "a fetch failed"))
	}
}

/// Sets <var>key</var> of <var>object</var> to a value as SQL gives it: NULL ("") as JSON null, an empty string
/// ($Char(0)) as "", anything else as <var>type</var> (a string unless said otherwise).
ClassMethod Put(object As %DynamicObject, key As %String, value As %String, type As %String = "string") [ Private ]
{
	If value = "" {
		Do object.%Set(key, "", "null")
	} ElseIf value = $Char(0) {
		Do object.%Set(key, "", "string")
	} Else {
		Do object.%Set(key, $Select(type = "number": +value, 1: value), type)
	}
}

/// An envelope with <code>ok</code> false, made here rather than by the engine.
ClassMethod Failure(code As %String, message As %String) As %DynamicObject [ Private ]
{
	Set error = {}
	Do error.%Set("code", code, "string"), error.%Set("message", message, "string")
	Quit {"ok": false, "error": (error)}
}

/// The whole milliseconds since <var>started</var>, a value of <code>$ZHorolog</code>.
ClassMethod Milliseconds(started As %Numeric) As %Integer
{
	Set seconds = $ZHorolog - started
	If seconds < 0 Set seconds = seconds + 86400
	Quit seconds * 1000 \ 1
}

/// The class of what an exception reports, without its message: the Python class that <code>DisplayString()</code>
/// names (as <code>ModuleNotFoundError</code>), or else the exception's own name without its angle brackets.
ClassMethod ErrorClass(ex As %Exception.AbstractException) As %String [ Private ]
{
	Set text = ..Describe(ex), class = ""
	If text [ "<class '" Set class = $Piece($Piece(text, "<class '", 2), "'", 1)
	If class '? 1(1A,1"_")0.200(1AN,1"_",1".") Set class = $ZStrip($Translate(ex.Name, "<>"), "<>W")
	Quit $Select(class '= "": class, 1: "an unknown error")
}

/// What an exception says, its Python class and message included, for the log.
ClassMethod Describe(ex As %Exception.AbstractException) As %String [ Private ]
{
	Set text = ""
	Try {
		Set text = ex.DisplayString()
	} Catch {
		Set text = ex.Name
	}
	Quit text
}

/// One line for the log about an error status: the code, the engine's message and the first five data errors
/// (code, table, id, field). For a status we did not make, its error numbers only, since its text can quote a value.
/// Never a value of the input.
ClassMethod Summary(sc As %Status) As %String [ Private ]
{
	Set code = ..ErrorCode(sc, .details, .message)
	Set line = {}
	Do line.%Set("code", code, "string"), line.%Set("message", $Extract(message, 1, 120), "string")
	If code = "server_error", '$IsObject(details), message = "" {
		Do $SYSTEM.Status.DecomposeStatus(sc, .err)
		Set numbers = ""
		For i = 1:1:+$Get(err) {
			Set numbers = numbers_$Select(numbers = "": "", 1: ",")_$Get(err(i, "code"))
		}
		Do line.%Set("statusCodes", numbers, "string")
	}
	If $IsObject(details) && $IsObject(details.errors) {
		Do line.%Set("errorCount", details.errors.%Size(), "number")
		Set first = []
		For i = 0:1:4 {
			Quit:i'<details.errors.%Size()
			Set item = details.errors.%Get(i), short = {}
			If $IsObject(item) {
				Do short.%Set("code", item.code, "string"), short.%Set("table", item.table, "string")
				Do short.%Set("id", item.id, "string"), short.%Set("field", item.field, "string")
			}
			Do first.%Push(short)
		}
		Do line.%Set("errors", first)
	}
	Quit line.%ToJSON()
}

/// The input text <var>input</var> under the reading <var>lastDay</var> of the shelf life's last day
/// (<code>counts</code> or <code>too_soon</code>), all else unchanged. The reading <code>counts</code> is left out,
/// as <method>BuildInput</method> leaves it out, so the input under it is the one made before that setting existed.
ClassMethod WithLastDay(input As %String, lastDay As %String) As %String
{
	Set document = ##class(%DynamicObject).%FromJSON(input)
	If lastDay = "too_soon" {
		Do document.settings.%Set("shelfLifeLastDay", "too_soon")
	} Else {
		Do document.settings.%Remove("shelfLifeLastDay")
	}
	Quit document.%ToJSON()
}

/// The reading of the shelf life's last day that the input text <var>input</var> holds: <code>too_soon</code>, or
/// <code>counts</code> when its settings leave it out.
ClassMethod LastDayOf(input As %String) As %String
{
	Set settings = ##class(%DynamicObject).%FromJSON(input).settings
	Quit $Select($IsObject(settings) && (settings.shelfLifeLastDay = "too_soon"): "too_soon", 1: "counts")
}

/// Adds to <var>result</var>, the answer of <code>next_lots_json</code> on <var>input</var> for the request text
/// <var>request</var>, <code>shelfLifeLastDay</code> (the reading of the shelf life's last day it follows) and
/// <code>otherReading</code>: what the other reading gives for the same request, a second lot selection on the same
/// free quantities by the same entry point with only the setting changed. Some read the brief's rule one way and some
/// the other, so whoever holds an answer of either reading finds it here. It is null when both readings give the same
/// result, shortfall, free units, first lot and picks; otherwise it is <code>{"shelfLifeLastDay", "result",
/// "shortfall", "freeEligibleUnits", "lot", "picks"}</code> of the other reading. Nothing is written. Throws the
/// engine's error when the second answer fails.
ClassMethod NextLotsOtherReading(input As %String, request As %String, result As %DynamicObject)
{
	Set inForce = ..LastDayOf(input), other = $Select(inForce = "too_soon": "counts", 1: "too_soon")
	Set sc = ..Unwrap(..Call("next_lots_json", ..WithLastDay(input, other), request), .answer)
	If $$$ISERR(sc) $$$ThrowStatus(sc)
	Do result.%Set("shelfLifeLastDay", inForce)
	Set mine = ..LotSelection(result, ""), theirs = ..LotSelection(answer, other)
	Do mine.%Set("shelfLifeLastDay", other)
	If mine.%ToJSON() = theirs.%ToJSON() {
		Do result.%Set("otherReading", "", "null")
	} Else {
		Do result.%Set("otherReading", theirs)
	}
}

/// The members of a next-lot answer that say which lots it takes, under the reading <var>lastDay</var>:
/// <code>{"shelfLifeLastDay", "result", "shortfall", "freeEligibleUnits", "lot", "picks"}</code>.
ClassMethod LotSelection(answer As %DynamicObject, lastDay As %String) As %DynamicObject [ Private ]
{
	Set one = {}
	Do one.%Set("shelfLifeLastDay", lastDay)
	Do one.%Set("result", answer.result), one.%Set("shortfall", answer.shortfall, "number")
	Do one.%Set("freeEligibleUnits", answer.freeEligibleUnits, "number")
	If $IsObject(answer.lot) { Do one.%Set("lot", answer.lot) } Else { Do one.%Set("lot", "", "null") }
	Do one.%Set("picks", $Select($IsObject(answer.picks): answer.picks, 1: []))
	Quit one
}

/// The shelf life's last day read both ways on the workspace's current data, worked out on request and never kept:
/// the plan made twice from one input, once under each reading (<code>plan_json</code>), with each reading's counts of
/// open orders by state, and the lots that expire on the last day of the shelf life for an order shipping on the
/// planning date, each with the next lot of its ingredient (one unit, for the planning date) under each reading.
/// Nothing is written: the plan in force and the board are left as they are. Returns <code>{"shelfLifeDays",
/// "boundary", "shelfLifeLastDay" (the reading in force), "readings" (counts first, then too_soon: each
/// <code>{"shelfLifeLastDay", "inForce", "openOrders", "ready", "short", "noLastingStock", "released"}</code>, the last
/// four <code>{"orders", "baskets"}</code>), "lotsOnTheLastDay"}</code>, the lots by ingredient and lot id, each
/// <code>{"partId", "partName", "lotId", "quantity", "expiry", "nextLot": {"counts", "too_soon"}}</code> with the lot
/// ids (null where no lot may ship). Throws an error of ours as <method>NextLots</method> does.
ClassMethod LastDayReadings(workspaceId As %String, generation As %Integer) As %DynamicObject
{
	Do ..CurrentPlan(workspaceId, generation)
	Set input = ..BuildInput(workspaceId, generation, "full")
	Set document = ##class(%DynamicObject).%FromJSON(input)
	Set inForce = ..LastDayOf(input), shelfLifeDays = document.settings.shelfLifeDays
	Set boundary = $ZDate($ZDateH(document.settings.planningDate, 3) + shelfLifeDays, 3)
	Set out = {}
	Do out.%Set("shelfLifeDays", shelfLifeDays, "number"), out.%Set("boundary", boundary)
	Do out.%Set("shelfLifeLastDay", inForce)
	Set readings = []
	For lastDay = "counts", "too_soon" {
		Set text(lastDay) = ..WithLastDay(input, lastDay)
		Set sc = ..Unwrap(..Call("plan_json", text(lastDay)), .plan)
		If $$$ISERR(sc) $$$ThrowStatus(sc)
		Set reading = {"shelfLifeLastDay": (lastDay)}
		Do reading.%Set("inForce", lastDay = inForce, "boolean")
		Do reading.%Set("openOrders", plan.summary.openOrders, "number")
		Set byState = {}, iter = plan.summary.byState.%GetIterator()
		While iter.%GetNext(, .one) { Do byState.%Set(one.state, {"orders": (one.orders), "baskets": (one.baskets)}) }
		For state = "ready", "short", "no_lasting_stock", "released" {
			Set counts = byState.%Get(state)
			If '$IsObject(counts) Set counts = {"orders": 0, "baskets": 0}
			Do reading.%Set($Case(state, "no_lasting_stock": "noLastingStock", : state), counts)
		}
		Do readings.%Push(reading)
	}
	Do out.%Set("readings", readings)
	// The lots that expire on the boundary day itself, the one day the two readings treat differently.
	Set iter = document.lots.%GetIterator()
	While iter.%GetNext(, .lot) {
		If $Extract(lot.expiry, 1, 10) '= boundary Continue
		Set onDay(lot.partId, lot.lotId) = lot
	}
	Set names = document.catalogue.parts, lots = []
	Set part = ""
	For {
		Set part = $Order(onDay(part)) Quit:part=""
		Set request = {"partId": (part), "quantity": 1}
		Do request.%Set("shipDate", "", "null")
		Set next = {}
		For lastDay = "counts", "too_soon" {
			Set sc = ..Unwrap(..Call("next_lots_json", text(lastDay), request.%ToJSON()), .answer)
			If $$$ISERR(sc) $$$ThrowStatus(sc)
			If $IsObject(answer.lot) { Do next.%Set(lastDay, answer.lot.lotId) } Else { Do next.%Set(lastDay, "", "null") }
		}
		Set lotId = ""
		For {
			Set lotId = $Order(onDay(part, lotId), 1, lot) Quit:lotId=""
			Set one = {"partId": (part)}
			Set name = $Select($IsObject(names) && (names.%GetTypeOf(part) = "string"): names.%Get(part), 1: part)
			Do one.%Set("partName", name), one.%Set("lotId", lotId)
			Do one.%Set("quantity", +lot.quantity, "number")
			Do one.%Set("expiry", ##class(Contrast.Evidence).Supplied(lot.expiry))
			Do one.%Set("nextLot", next)
			Do lots.%Push(one)
		}
	}
	Do out.%Set("lotsOnTheLastDay", lots)
	Quit out
}

/// What putting the open order <var>orderId</var> first in the queue, ahead of every other order, would change against
/// the current plan, recording nothing. The plan id and the input are read under the workspace lock, the caller's or
/// one taken for the reads only, and the engine runs after it is released; nothing is written, so a look never moves
/// the plan, the audit or a count of events. Returns <code>{"planId", "look"}</code>: the plan the input was read
/// under and <code>order_first_json</code>'s answer, its lists cut at <var>listLimit</var> (0 to 50). <var>timing</var>
/// holds <code>inputMs</code> and <code>engineMs</code>. Throws an error of ours: <code>workspace_busy</code>,
/// <code>not_found</code> (no workspace, or an order that is not an open order of its input), <code>invalid_state</code>
/// for an order already released, <code>generation_ended</code>, <code>data_error</code> and <code>server_error</code>.
ClassMethod OrderFirst(workspaceId As %String, generation As %Integer, orderId As %String, listLimit As %Integer = 50, Output timing As %DynamicObject) As %DynamicObject
{
	Set held = 0, sc = $$$OK, input = "", planId = "", timing = {"inputMs": 0, "engineMs": 0}
	If $Get(^||Contrast.Request("locked")) '= workspaceId {
		If '##class(Contrast.Workspace).Lock(workspaceId) $$$ThrowStatus(..Error("workspace_busy", , "the workspace is busy"))
		Set held = 1
	}
	Try {
		Set planId = ..CurrentPlan(workspaceId, generation)
		Set started = $ZHorolog
		Set input = ..BuildInput(workspaceId, generation, "full")
		Do timing.%Set("inputMs", ..Milliseconds(started), "number")
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If held Do ##class(Contrast.Workspace).Unlock(workspaceId)
	If $$$ISERR(sc) $$$ThrowStatus(sc)

	Set request = {"orderIds": [(orderId)]}
	Do request.%Set("listLimit", +listLimit, "number")
	Set started = $ZHorolog
	Set sc = ..Unwrap(..Call("order_first_json", input, request.%ToJSON()), .look)
	Do timing.%Set("engineMs", ..Milliseconds(started), "number")
	If $$$ISERR(sc) {
		// The engine refuses an order that is not open, or is released, as a bad request: the route asked for one
		// order by its id, so the first is an order this plan does not hold and the second a state.
		If ..ErrorCode(sc, , .message) = "bad_request" {
			If message [ "already released" {
				Set sc = ..Error("invalid_state", , "the order is released")
			} ElseIf message [ "not open" {
				Set sc = ..Error("not_found", , "the order is not open")
			}
		}
		$$$ThrowStatus(sc)
	}
	Quit {"planId": (planId), "look": (look)}
}

/// How long a read of the packs waits for the same sweep worked out by another process, the instance's own work ahead
/// or another read (<method>PacksHold</method>), in seconds. A read whose wait runs out while the sweep is still being
/// worked out answers busy; the page waits two minutes for the packs' answer, which covers the wait and a sweep.
Parameter PACKSWAIT = 50;

/// Takes the lock a sweep of <method>Packs</method> is worked out under: one per workspace, generation, plan, shipment
/// and part, so a sweep is worked out once for a plan whoever asks first, and whoever asks while it runs waits for it
/// (<var>wait</var> seconds at most) and then finds it kept. The lock goes with the process, so a stop never leaves it.
/// Answers whether it was granted.
ClassMethod PacksHold(workspaceId As %String, generation As %Integer, planId As %String, shipmentId As %String, partId As %String, wait As %Integer = {..#PACKSWAIT}) As %Boolean
{
	Lock +^Contrast.PacksRun(workspaceId, generation, planId, shipmentId, partId):wait
	Quit $Test
}

/// Releases the lock <method>PacksHold</method> took.
ClassMethod PacksFree(workspaceId As %String, generation As %Integer, planId As %String, shipmentId As %String, partId As %String)
{
	Lock -^Contrast.PacksRun(workspaceId, generation, planId, shipmentId, partId)
}

/// After plan <var>planId</var> is published: puts the plan on the queue of <method>PacksAheadJob</method>, the one
/// process that works out the packs of every open shortage's shipments before anyone asks, and starts that process
/// when none is running, so the publication never waits for the work and many plans published together (tests,
/// visitors) never start more than one process. Once per plan: <code>^IRIS.Temp.ContrastPacksAhead($Namespace,
/// workspaceId, generation, planId)</code> marks the plan from the start, and a second call for it does nothing. The
/// global lives in the temporary database, so a stop or a restart leaves no mark and no queue. A process that cannot
/// start is logged once; the first read of each sweep then works it out, as before. Never throws.
/// <p>Called inside a transaction, as every publication is, it marks and queues nothing then: the temporary database
/// is not rolled back, so a publication undone would leave its mark, and the plan id it would have had, given again to
/// the next plan, would never be worked out ahead. A process of its own (<method>PacksAheadCommitted</method>) asks
/// again once the transaction has ended, and only when the plan was committed.</p>
/// <p>In demo mode the queue is bounded, since every new visitor's workspace publishes a plan: when more than
/// <var>bound</var> plans are ahead of this one (<method>PacksAheadWaiting</method>), it is not queued, its mark ends
/// at once saying why, and the first read of each of its sweeps works it out, as before. <var>bound</var> is
/// <code>CONTRAST_MAX_PACKS_AHEAD</code> in demo mode and "" (no bound) otherwise (<method>PacksAheadBound</method>).</p>
ClassMethod PacksAhead(workspaceId As %String, generation As %Integer, planId As %String, bound As %String = {..PacksAheadBound()})
{
	Try {
		If planId = "" Quit
		If $TLevel > 0 {
			Job ##class(Contrast.Engine).PacksAheadCommitted(workspaceId, generation, planId)::5
			If $Test Quit
			Do ##class(Contrast.Log).Write("error", "packs_ahead_failed", "the process that waits for the publication of "_planId_" to commit did not start", , workspaceId, generation)
			Quit
		}
		If $Increment(^IRIS.Temp.ContrastPacksAhead($Namespace, workspaceId, generation, planId, "asked")) > 1 Quit
		If bound '= "" {
			Set ahead = ..PacksAheadWaiting()
			If ahead > bound {
				Set why = ahead_" plans were ahead of it, more than the "_bound_" of CONTRAST_MAX_PACKS_AHEAD"
				Set ^IRIS.Temp.ContrastPacksAhead($Namespace, workspaceId, generation, planId, "done") = $ListBuild(0, 0, 0, 0, why)
				Do ##class(Contrast.Log).Write("info", "packs_ahead_stopped", "the packs under "_planId_" were not worked out ahead: "_why_"; each first read works its sweep out", , workspaceId, generation)
				Quit
			}
		}
		Set ^IRIS.Temp.ContrastPacksAhead($Namespace, " queue", $Increment(^IRIS.Temp.ContrastPacksAhead($Namespace, " queue"))) = $ListBuild(workspaceId, generation, planId)
		// A running process takes the plan from the queue itself. No lock is taken here: inside the publication's
		// transaction a lock let go is held until the transaction ends, and the process would find it taken.
		Set worker = $Get(^IRIS.Temp.ContrastPacksAhead($Namespace, " worker"))
		If (worker '= "") && $Data(^$JOB(worker)) Quit
		Job ##class(Contrast.Engine).PacksAheadJob()::5
		If $Test Quit
		Do ##class(Contrast.Log).Write("error", "packs_ahead_failed", "the process for the packs under "_planId_" did not start", , workspaceId, generation)
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "packs_ahead_failed", $Extract(..Describe(ex), 1, 300), , workspaceId, generation)
	}
}

/// The process <method>PacksAhead</method> starts for a plan published inside a transaction: it waits until the
/// workspace's lock is free, which the publication holds until its transaction ends, ten minutes at most and never in
/// a queue ahead of a request, then asks for the plan's work ahead (<method>PacksAhead</method>, now outside any
/// transaction) only when the plan is the workspace's current plan, that is, when its publication was committed. A
/// publication undone, a later plan or a reset leaves nothing behind. Never throws.
ClassMethod PacksAheadCommitted(workspaceId As %String, generation As %Integer, planId As %String)
{
	Try {
		Set granted = 0, current = 0
		For try = 1:1:3000 {
			Set granted = ##class(Contrast.Workspace).Lock(workspaceId, , , 0)
			Quit:granted
			Hang 0.2
		}
		If 'granted {
			Do ##class(Contrast.Log).Write("info", "packs_ahead_stopped", "the packs under "_planId_" were not worked out ahead: the workspace stayed busy for ten minutes after its publication", , workspaceId, generation)
			Quit
		}
		Try {
			Set current = (..CurrentPlan(workspaceId, generation) = planId)
		} Catch {
			Set current = 0
		}
		Do ##class(Contrast.Workspace).Unlock(workspaceId)
		If current Do ..PacksAhead(workspaceId, generation, planId)
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "packs_ahead_failed", "the packs under "_planId_": "_$Extract(..Describe(ex), 1, 300), , workspaceId, generation)
	}
}

/// How many plans the work ahead holds before a plan put on its queue now: those waiting on the queue, and the one the
/// process is working on while it runs.
ClassMethod PacksAheadWaiting() As %Integer
{
	Set queue = $Name(^IRIS.Temp.ContrastPacksAhead($Namespace, " queue")), ahead = 0, key = ""
	For {
		Set key = $Order(@queue@(key))
		Quit:key=""
		Set ahead = ahead + 1
	}
	Set worker = $Get(^IRIS.Temp.ContrastPacksAhead($Namespace, " worker"))
	If (worker '= "") && $Data(^$JOB(worker)) Set ahead = ahead + 1
	Quit ahead
}

/// The most plans that may be ahead of a plan the work ahead queues (<method>PacksAhead</method>): in demo mode
/// <code>CONTRAST_MAX_PACKS_AHEAD</code>, a whole number of 0 or more; otherwise "", no bound. In demo mode a value that
/// is not a whole number, or cannot be read, gives the setting's default, 3.
ClassMethod PacksAheadBound() As %String
{
	Set demo = 0, bound = ""
	Try { Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1") } Catch { Set demo = 0 }
	If 'demo Quit ""
	Try { Set bound = ##class(Contrast.Setup).Setting("CONTRAST_MAX_PACKS_AHEAD") } Catch { Set bound = "" }
	Quit $Select(bound?1.N: +bound, 1: 3)
}

/// The one process <method>PacksAhead</method> starts: it takes the plans off the queue in the order they were
/// published and works each out (<method>PacksAheadPlan</method>), a plan no longer its workspace's ending at once, and
/// ends when the queue is empty, looking once more after it lets the queue go so that no plan put on it meanwhile is
/// left. While it runs, <code>^IRIS.Temp.ContrastPacksAhead($Namespace, " worker")</code> holds its process id, so no
/// second one is started; one started all the same waits for the first's lock and takes over its queue.
ClassMethod PacksAheadJob()
{
	Set queue = $Name(^IRIS.Temp.ContrastPacksAhead($Namespace, " queue"))
	Set worker = $Name(^IRIS.Temp.ContrastPacksAhead($Namespace, " worker"))
	For {
		Lock +^Contrast.PacksAheadOne:30
		If '$Test Quit
		Set @worker = $Job
		For {
			Set key = $Order(@queue@(""), 1, entry)
			Quit:key=""
			Kill @queue@(key)
			Do ..PacksAheadPlan($List(entry, 1), $List(entry, 2), $List(entry, 3))
		}
		// Let go first, then look again: a plan put on the queue meanwhile is either seen here or starts a process.
		Kill @worker
		Lock -^Contrast.PacksAheadOne
		If $Order(@queue@("")) = "" Quit
	}
}

/// The work of <method>PacksAheadJob</method> on one plan: the sweep of every undelivered shipment of every open
/// shortage's part under plan <var>planId</var>, episodes by part and each part's shipments in the order their effects
/// are computed (overdue first), so the shipment the shortage view opens on comes first. The plan's publication holds
/// the workspace lock until its transaction ends, so the work takes the lock once it is free (a minute at most) and
/// reads the plan id, the episodes and the input under it, as <method>Packs</method> does; a plan that is no longer the
/// workspace's (a later plan, a publication undone, a reset) ends the work with nothing done. Each sweep runs outside
/// the workspace lock under its own (<method>PacksHold</method>): one already kept, or worked out by a read meanwhile,
/// is not worked out again. The work stops at the first shipment after its plan has been replaced. While it runs, its
/// mark holds its process id and the shipment it is on, and once it ends <code>done</code>: <code>$ListBuild(shipments,
/// worked out, already kept, milliseconds, why it stopped or "")</code>. Logs <code>packs_ahead</code> with what it did
/// and the time taken, or <code>packs_ahead_stopped</code> when its plan was replaced, and removes its mark's job and
/// shipment.
ClassMethod PacksAheadPlan(workspaceId As %String, generation As %Integer, planId As %String) [ Private ]
{
	Set started = $ZHorolog, mark = $Name(^IRIS.Temp.ContrastPacksAhead($Namespace, workspaceId, generation, planId))
	Set @mark@("job") = $Job, worked = 0, kept = 0, stopped = "", pairs = ""
	Try {
		Set input = "", parts = "", granted = 0
		If '..PacksPlanIs(workspaceId, generation, planId) {
			Set stopped = "a later plan was published first"
		} Else {
			// The workspace's lock is taken only when it is free, never waited for in a queue ahead of a request: the
			// publication holds it until its transaction ends, and a request may hold it after that.
			For try = 1:1:300 {
				Set granted = ##class(Contrast.Workspace).Lock(workspaceId, , , 0)
				Quit:granted
				Hang 0.2
			}
			If 'granted Set stopped = "the workspace stayed busy"
		}
		If granted {
			Try {
				If ..CurrentPlan(workspaceId, generation) '= planId {
					Set stopped = "a later plan was published first"
				} Else {
					Set rs = ..Rows("SELECT partId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND state <> 'resolved' ORDER BY partId", workspaceId, generation)
					While rs.%Next() { Set parts = parts_$Select(parts = "": "", 1: ",")_rs.%GetData(1) }
					Do ..Ended(rs)
					If parts '= "" Set input = ..BuildInput(workspaceId, generation, "full")
				}
			} Catch inner {
				Set stopped = "the workspace was not readable: "_$Extract($System.Status.GetOneErrorText(inner.AsStatus()), 1, 200)
			}
			Do ##class(Contrast.Workspace).Unlock(workspaceId)
		}
		If (stopped = "") && (input '= "") {
			Do ..Module()
			Set pairs = ##class(%DynamicArray).%FromJSON(..PacksAheadList(input, parts))
			Set iter = pairs.%GetIterator()
			While iter.%GetNext(, .pair) {
				Set shipmentId = pair.%Get(0), partId = pair.%Get(1)
				If '..PacksPlanIs(workspaceId, generation, planId) Set stopped = "a later plan was published" Quit
				Set @mark@("shipment") = shipmentId_" "_partId
				If '..PacksHold(workspaceId, generation, planId, shipmentId, partId, 120) Continue
				Try {
					If $Data(^Contrast.Effect(workspaceId, generation, planId, ..#PACKSNODE, shipmentId, partId)) # 2 {
						Set kept = kept + 1
					} Else {
						Set request = {"shipmentId": (shipmentId), "partId": (partId)}
						If $$$ISOK(..Unwrap(..Call("packs_json", input, request.%ToJSON()), .sweep)) {
							If $$$ISOK(..StorePacks(workspaceId, generation, planId, sweep)) Set worked = worked + 1
						}
					}
				} Catch inner {
					Do ##class(Contrast.Log).Write("error", "packs_ahead_failed", "the packs of "_shipmentId_": "_$Extract(..Describe(inner), 1, 300), , workspaceId, generation)
				}
				Do ..PacksFree(workspaceId, generation, planId, shipmentId, partId)
			}
		}
		Set count = $Select($IsObject(pairs): pairs.%Size(), 1: 0)
		Set @mark@("done") = $ListBuild(count, worked, kept, ..Milliseconds(started), stopped)
		If stopped '= "" {
			Do ##class(Contrast.Log).Write("info", "packs_ahead_stopped", "the packs under "_planId_" were not worked out ahead: "_stopped, , workspaceId, generation)
		} Else {
			Do ##class(Contrast.Log).Write("info", "packs_ahead", "the packs of "_count_" shipments under "_planId_" made ready ahead in "_..Milliseconds(started)_" ms: "_worked_" worked out, "_kept_" already kept", , workspaceId, generation)
		}
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "packs_ahead_failed", "the packs under "_planId_": "_$Extract(..Describe(ex), 1, 300), , workspaceId, generation)
	}
	Kill @mark@("job"), @mark@("shipment")
}

/// Whether plan <var>planId</var> is still the current plan of the workspace in generation <var>generation</var>, read
/// without the workspace lock: a plan replaced since is no longer worth a sweep. A read that fails answers 0.
ClassMethod PacksPlanIs(workspaceId As %String, generation As %Integer, planId As %String) As %Boolean [ Private ]
{
	Try {
		Set rs = ..Rows("SELECT generation, currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
		Set is = rs.%Next() && (rs.%GetData(1) = generation) && (rs.%GetData(2) = planId)
	} Catch {
		Set is = 0
	}
	Quit is
}

/// The shipments <method>PacksAheadJob</method> works out, as JSON text: <code>[[shipmentId, partId], ...]</code>, for
/// each part of <var>parts</var> (comma separated) its undelivered shipments in the order the engine computes their
/// effects (<code>evidence.effect_set</code>); "[]" when the input does not read cleanly.
ClassMethod PacksAheadList(input As %String, parts As %String) As %String [ Language = python, Private ]
{
    import json
    from contrast_engine import evidence, model
    reading = model.read(str(input))
    if reading.errors:
        return "[]"
    pairs = []
    for part_id in str(parts).split(","):
        if part_id:
            pairs.extend([shipment_id, part_id] for shipment_id in evidence.effect_set(reading.document, [part_id]))
    return json.dumps(pairs)
}

/// The next working day previewed on the workspace's current data, worked out on request and never kept: the plan made
/// from one input twice, once for the planning date and once for the next working day (the next day from Monday to
/// Friday) with nothing else changed, so nothing is received in between and the releases, receipts and settings of the
/// workspace stay as they are. Each day gets the open orders due on it (overdue or due that day) and, of those, the
/// ready, short, no-lasting-stock and released ones; then the orders ready on the planning date that are short on the
/// next working day, with the ingredients that stop them. Nothing is written: the plan in force, the board and the
/// workspace are left as they are. Returns <code>{"today", "next", "becomeShort"}</code>: each day
/// <code>{"date", "due", "ready", "short", "noLastingStock", "released"}</code> in orders, and <code>becomeShort</code>
/// <code>{"orders", "orderIds" (in queue order, at most 50), "parts": [{"partId", "partName", "orders"}]}</code>, the
/// parts most orders first, then by id. Throws an error of ours as <method>NextLots</method> does.
ClassMethod DayAhead(workspaceId As %String, generation As %Integer) As %DynamicObject
{
	Do ..CurrentPlan(workspaceId, generation)
	Set input = ..BuildInput(workspaceId, generation, "full")
	Set document = ##class(%DynamicObject).%FromJSON(input)
	Set today = document.settings.planningDate, day = $ZDateH(today, 3) + 1
	// Saturday (6) and Sunday (0) are no working days.
	While (",0,6,") [ (","_$ZDate(day, 10)_",") { Set day = day + 1 }
	Set next = $ZDate(day, 3)
	Do document.settings.%Set("planningDate", next)
	Set sc = ..Unwrap(..Call("plan_json", input), .first)
	If $$$ISERR(sc) $$$ThrowStatus(sc)
	Set sc = ..Unwrap(..Call("plan_json", document.%ToJSON()), .second)
	If $$$ISERR(sc) $$$ThrowStatus(sc)
	Set out = {}
	For key = "today", "next" {
		Set plan = $Select(key = "today": first, 1: second)
		Set one = {"date": ($Select(key = "today": today, 1: next)), "due": 0, "ready": 0, "short": 0, "noLastingStock": 0, "released": 0}
		Set groups = plan.summary.byDueGroup.%GetIterator()
		While groups.%GetNext(, .group) {
			If (group.dueGroup '= "overdue") && (group.dueGroup '= "today") Continue
			Set cells = group.byState.%GetIterator()
			While cells.%GetNext(, .cell) {
				Set state = $Case(cell.state, "no_lasting_stock": "noLastingStock", : cell.state)
				Do one.%Set("due", one.due + cell.orders, "number")
				If ",ready,short,noLastingStock,released," [ (","_state_",") Do one.%Set(state, one.%Get(state) + cell.orders, "number")
			}
		}
		Do out.%Set(key, one)
	}
	// The orders ready on the planning date, by id, then each one short on the next working day with what stops it.
	Set iter = first.orders.%GetIterator()
	While iter.%GetNext(, .order) { If order.state = "ready" Set ready(order.orderId) = 1 }
	Set ids = [], count = 0
	Set iter = second.orders.%GetIterator()
	While iter.%GetNext(, .order) {
		If (order.state '= "short") || '$Data(ready(order.orderId)) Continue
		Set count = count + 1
		If ids.%Size() < 50 Do ids.%Push(order.orderId)
		Kill seen
		Set blockers = order.blockers.%GetIterator()
		While blockers.%GetNext(, .blocker) {
			If $Data(seen(blocker.partId)) Continue
			Set seen(blocker.partId) = 1, parts(blocker.partId) = $Get(parts(blocker.partId)) + 1
		}
	}
	Set names = document.catalogue.parts, part = ""
	For {
		Set part = $Order(parts(part), 1, orders) Quit:part=""
		Set byCount(-orders, part) = ""
	}
	Set list = [], orders = ""
	For {
		Set orders = $Order(byCount(orders)) Quit:orders=""
		Set part = ""
		For {
			Set part = $Order(byCount(orders, part)) Quit:part=""
			Set name = $Select($IsObject(names) && (names.%GetTypeOf(part) = "string"): names.%Get(part), 1: part)
			Do list.%Push({"partId": (part), "partName": (name), "orders": (-orders)})
		}
	}
	Do out.%Set("becomeShort", {"orders": (count), "orderIds": (ids), "parts": (list)})
	Quit out
}

}
