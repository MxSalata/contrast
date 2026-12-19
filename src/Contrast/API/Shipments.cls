/// The shipment route of <code>/contrast/api/v1</code>: <code>GET /shipments/{shipmentId}</code>, one supply shipment as
/// the workspace sees it, with the lines the receipt form starts from and the facts the guide under each line's expiry
/// date states.
/// <p>It reads rows only: the product's shipment, its lines, its supplier, the part's lots, the workspace's receipts of
/// this generation and the current plan's lines. It takes no lock, calls no engine and writes nothing. None of the guide's
/// figures is a suggested date: each is a fact of the data or of the rules. The answer is workspace data, so it carries
/// <code>private, no-cache</code> and the entity tag of the whole body, and answers <code>304</code> with no body when
/// <code>If-None-Match</code> holds that tag.</p>
Class Contrast.API.Shipments [ Abstract ]
{

/// The form of a supply shipment's id in the data: a lower-case UUID.
Parameter IDPATTERN = "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}";

/// The sentence of a <code>404</code> for a shipment id that names no supply shipment of the data.
Parameter NOSHIPMENT = "This shipment is not in the data.";

/// The status the data gives a supply shipment that is on its way, the only one a receipt is recorded for.
Parameter SHIPPED = "Shipped";

/// The due groups whose orders are due now.
Parameter DUENOW = "overdue,today";

/// <code>GET /shipments/{shipmentId}</code>. Query: <code>scenario</code> only.
/// <p>Answers <code>200 {"context", "shipment", "lines", "canRecord", "whyNot"}</code>: <code>shipment.received</code>
/// is this generation's receipt of the shipment, or null; each line gives the part, its shipped quantity (the lines of
/// one part added up, as a receipt counts them) and its guide (<method>Guide</method>); <code>canRecord</code> is false
/// with <code>whyNot</code> <code>read_only</code>, <code>received</code> or <code>not_shipped</code>, in that order of
/// precedence. Refusals: <code>400 bad_request</code> for an id that is not a lower-case UUID or for any query parameter
/// but <code>scenario</code>, <code>404 not_found</code> for a shipment the data does not hold, <code>503 not_ready</code>
/// while the workspace has no current plan, and the refusals of <class>Contrast.Workspace</class>'s
/// <method>Resolve</method>.</p>
ClassMethod getShipment(shipmentId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	If '..OnlyScenario() Quit $$$OK
	If '$Match(shipmentId, ..#IDPATTERN) Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "shipmentId", "reason": "malformed"})
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) || (context.planId = "") Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	Set sc = ..Detail(ws.workspaceId, ws.generation, context, shipmentId, .answer)
	If $$$ISERR(sc) {
		If ##class(Contrast.Engine).ErrorCode(sc) = "not_found" Quit ##class(Contrast.API.Errors).Send("not_found", , ..#NOSHIPMENT)
		Quit ##class(Contrast.Engine).SendError(sc)
	}
	Quit ..Respond(answer)
}

/// The answer of <method>getShipment</method> for shipment <var>shipmentId</var> in generation <var>generation</var> of
/// workspace <var>workspaceId</var>, whose <code>context</code> is <var>context</var>. Returns a <code>not_found</code>
/// status of ours when the data holds no such supply shipment, and a <code>server_error</code> one when a statement
/// fails.
ClassMethod Detail(workspaceId As %String, generation As %Integer, context As %DynamicObject, shipmentId As %String, Output answer As %DynamicObject) As %Status
{
	Set answer = "", sc = $$$OK
	Try {
		Set rs = ..Rows("SELECT uid, supplierId, status, committedTimeOfArrival, estimatedTimeOfArrival FROM SC_Data.SupplyShipment WHERE uid = ?", shipmentId)
		If 'rs.%Next() $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no supply shipment "_shipmentId))
		Set supplierId = rs.%GetData(2), status = rs.%GetData(3)
		Set committed = ##class(Contrast.Evidence).Supplied(rs.%GetData(4)), eta = ##class(Contrast.Evidence).Supplied(rs.%GetData(5))

		Set rs = ..Rows("SELECT planningDate, shelfLifeDays, shelfLifeLastDay FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
		If 'rs.%Next() $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the workspace row could not be read"))
		Set planningDate = rs.%GetData(1), shelfLifeDays = +rs.%GetData(2), tooSoon = (rs.%GetData(3) = "too_soon")

		Set received = ..Received(workspaceId, generation, shipmentId)
		Set shipment = {"shipmentId": (shipmentId), "supplierId": (supplierId), "supplierName": (..Name("Supplier", supplierId)), "status": (status)}
		Do ..Put(shipment, "committed", committed), ..Put(shipment, "eta", eta)
		Do shipment.%Set("received", $Select($IsObject(received): received, 1: ""), $Select($IsObject(received): "", 1: "null"))

		// The shipment's lines, one per part: the lines of one part added up, as the receipt's check counts them.
		Set rs = ..Rows("SELECT productId, quantityShipped FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ?", shipmentId)
		Kill shipped
		While rs.%Next() {
			Set part = rs.%GetData(1)
			Continue:part=""
			Set shipped(part) = $Get(shipped(part)) + rs.%GetData(2)
		}
		Set lines = [], part = ""
		For {
			Set part = $Order(shipped(part), 1, quantity)
			Quit:part=""
			Set line = {"partId": (part), "partName": (..Name("Product", part))}
			Do line.%Set("quantity", +quantity, "number")
			Do line.%Set("guide", ..Guide(workspaceId, generation, context.planId, part, planningDate, shelfLifeDays, tooSoon))
			Do lines.%Push(line)
		}

		Set whyNot = ..WhyNot(context.readOnly, $IsObject(received), status)
		Set answer = {"context": (context), "shipment": (shipment), "lines": (lines)}
		Do answer.%Set("canRecord", whyNot = "", "boolean")
		Do answer.%Set("whyNot", whyNot, $Select(whyNot = "": "null", 1: "string"))
	} Catch ex {
		Set sc = ex.AsStatus(), answer = ""
	}
	Quit sc
}

/// Why a receipt of the shipment cannot be recorded, or "" when it can: <code>read_only</code> when the workspace is
/// read only (<var>readOnly</var>), else <code>received</code> when it was received in this generation
/// (<var>received</var>), else <code>not_shipped</code> when the data does not give it the status
/// <code>Shipped</code>.
ClassMethod WhyNot(readOnly As %Boolean, received As %Boolean, status As %String) As %String
{
	If readOnly Quit "read_only"
	If received Quit "received"
	If status '= ..#SHIPPED Quit "not_shipped"
	Quit ""
}

/// The facts the guide under the expiry date of a line of part <var>partId</var> states, for the plan
/// <var>planId</var> of the workspace:
/// <ul><li><code>stockLots</code>, <code>stockEarliestExpiry</code>, <code>stockLatestExpiry</code>: the part's lots with
/// a quantity above 0 whose expiry date is on or after the planning date, the product's lots and this generation's
/// receipt lots alike, and the earliest and latest of their expiry dates (null when there is none);</li>
/// <li><code>stockExpiredLots</code>: the part's lots with a quantity above 0 that expired before the planning date;</li>
/// <li><code>dueNowFrom</code>: the planning date plus the shelf life in days, the date packs must keep until for an
/// order due now; a day later when <var>tooSoon</var>, the workspace's reading that a lot expiring on the last day of
/// the shelf life may not ship;</li>
/// <li><code>waitingOrders</code>, <code>waitingDueNow</code>: the plan's orders with a blocker of the part, and of them
/// those due now (overdue or due today);</li>
/// <li><code>everyOrderFrom</code>: the latest expiry boundary of those waiting orders (a day later when
/// <var>tooSoon</var>), null when none waits.</li></ul>
/// Throws a <code>server_error</code> status of ours when a statement fails.
ClassMethod Guide(workspaceId As %String, generation As %Integer, planId As %String, partId As %String, planningDate As %Date, shelfLifeDays As %Integer, tooSoon As %Boolean = 0) As %DynamicObject
{
	Set inDate = 0, expired = 0, earliest = "", latest = ""
	Set rs = ..Rows("SELECT %ODBCOUT(expirationDate) FROM SC_Data.ProductInventory WHERE productId = ? AND quantity > 0 AND "_##class(Contrast.Handoff.ReceiptMirror).NotOurs(), partId)
	While rs.%Next() {
		Do ..Count($Extract(rs.%GetData(1), 1, 10), planningDate, .inDate, .expired, .earliest, .latest)
	}
	Set rs = ..Rows("SELECT %ODBCOUT(expiryDate) FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND generation = ? AND partId = ? AND quantity > 0", workspaceId, generation, partId)
	While rs.%Next() {
		Do ..Count(rs.%GetData(1), planningDate, .inDate, .expired, .earliest, .latest)
	}

	// The plan's lines whose blockers name the part. The text test only narrows the rows read; each row's blockers are
	// then parsed, so a part id that is the start of another (PART001 and PART0011) never counts the other's orders.
	Set waiting = 0, dueNow = 0, every = ""
	Set rs = ..Rows("SELECT dueGroup, %ODBCOUT(boundaryDate), blockers FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND blockers [ ?", workspaceId, planId, """partId"":"""_partId_"""")
	While rs.%Next() {
		If '..Blocks(rs.%GetData(3), partId) Continue
		Set waiting = waiting + 1
		If $ListFind($ListFromString(..#DUENOW), rs.%GetData(1)) Set dueNow = dueNow + 1
		If rs.%GetData(2) ] every Set every = rs.%GetData(2)
	}

	Set guide = {}
	Do guide.%Set("stockLots", inDate, "number")
	Do guide.%Set("stockExpiredLots", expired, "number")
	Do ..Put(guide, "stockEarliestExpiry", earliest), ..Put(guide, "stockLatestExpiry", latest)
	Do guide.%Set("dueNowFrom", $ZDate(planningDate + shelfLifeDays + ''tooSoon, 3))
	If (every '= "") && tooSoon Set every = $ZDate($ZDateH(every, 3) + 1, 3)
	Do ..Put(guide, "everyOrderFrom", every)
	Do guide.%Set("waitingOrders", waiting, "number")
	Do guide.%Set("waitingDueNow", dueNow, "number")
	Quit guide
}

/// Counts one lot whose expiry date is <var>expiry</var> (<code>YYYY-MM-DD</code>) against the planning date: in date
/// when it expires on or after it, expired otherwise. A lot with no date is not counted.
ClassMethod Count(expiry As %String, planningDate As %Date, ByRef inDate As %Integer, ByRef expired As %Integer, ByRef earliest As %String, ByRef latest As %String) [ Private ]
{
	Set day = $ZDateH(expiry, 3, , , , , , , "")
	If day = "" Quit
	If day < planningDate {
		Set expired = expired + 1
		Quit
	}
	Set inDate = inDate + 1
	If (earliest = "") || (earliest ] expiry) Set earliest = expiry
	If (latest = "") || (expiry ] latest) Set latest = expiry
}

/// Whether the blockers <var>text</var> (a JSON array of <code>{partId, ...}</code>) hold a blocker of part
/// <var>partId</var>.
ClassMethod Blocks(text As %String, partId As %String) As %Boolean [ Private ]
{
	Set found = 0
	Try {
		Set iter = ##class(%DynamicArray).%FromJSON(text).%GetIterator()
		While iter.%GetNext(, .blocker) {
			If $IsObject(blocker) && (blocker.partId = partId) Set found = 1 Quit
		}
	} Catch {
		Set found = 0
	}
	Quit found
}

/// This generation's receipt of shipment <var>shipmentId</var> in its <code>ReceiptView</code> form, or "" when there is
/// none: its id, kind, shipment and supplier, the date received, the time recorded in UTC, the label
/// <code>Simulated event</code> for a receipt of kind <code>simulated</code> (null for a dock receipt), and its lines by
/// part with each line's lot.
ClassMethod Received(workspaceId As %String, generation As %Integer, shipmentId As %String) As %DynamicObject
{
	Set rs = ..Rows("SELECT id, kind, %ODBCOUT(receivedDate), recordedAt FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ? AND shipmentId = ?", workspaceId, generation, shipmentId)
	If 'rs.%Next() Quit ""
	Set receiptId = rs.%GetData(1), kind = rs.%GetData(2)
	Set view = {"receiptId": (receiptId), "kind": (kind), "shipmentId": (shipmentId)}
	Set supplier = ..Value("SELECT supplierId FROM SC_Data.SupplyShipment WHERE uid = ?", shipmentId)
	Do view.%Set("supplierName", ..Name("Supplier", supplier))
	Do view.%Set("receivedDate", rs.%GetData(3))
	Do view.%Set("recordedAt", $Translate($Extract(rs.%GetData(4), 1, 19), " ", "T")_"Z")
	If kind = "simulated" {
		Do view.%Set("label", "Simulated event")
	} Else {
		Do view.%Set("label", "", "null")
	}
	Set lines = []
	Set rs = ..Rows("SELECT lotId, partId, quantity, %ODBCOUT(expiryDate) FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND receiptId = ? ORDER BY partId", workspaceId, receiptId)
	While rs.%Next() {
		Set line = {"lotId": (rs.%GetData(1)), "partId": (rs.%GetData(2)), "partName": (..Name("Product", rs.%GetData(2)))}
		Do line.%Set("quantity", +rs.%GetData(3), "number")
		Do line.%Set("expiryDate", rs.%GetData(4))
		Do lines.%Push(line)
	}
	Do view.%Set("lines", lines)
	Quit view
}

/// The name the product's records give a supplier (<var>table</var> <code>Supplier</code>) or a product
/// (<code>Product</code>) with id <var>id</var>, or the id itself when the record has none.
ClassMethod Name(table As %String, id As %String) As %String [ Private ]
{
	If id = "" Quit ""
	Set name = ..Value("SELECT name FROM SC_Data."_table_" WHERE uid = ?", id)
	Quit $Select(name '= "": name, 1: id)
}

/// Sets <var>key</var> of <var>object</var> to the text <var>value</var>, or to JSON null when it is empty.
ClassMethod Put(object As %DynamicObject, key As %String, value As %String) [ Private ]
{
	If value = "" {
		Do object.%Set(key, "", "null")
	} Else {
		Do object.%Set(key, value, "string")
	}
}

/// Answers <code>400 bad_request</code> naming the first query parameter that is not <code>scenario</code>, or a
/// <code>scenario</code> given twice, and returns 0; returns 1 when there is none.
ClassMethod OnlyScenario() As %Boolean [ Private ]
{
	Set name = ""
	For {
		Set name = $Order(%request.Data(name))
		If name = "" Quit
		If name '= "scenario" Quit
		If $Order(%request.Data(name, 1)) '= "" Quit
	}
	If name = "" Quit 1
	Do ##class(Contrast.API.Errors).Send("bad_request", {"field": (name), "reason": ($Select(name = "scenario": "malformed", 1: "unknown"))})
	Quit 0
}

/// Writes the answer with <code>private, no-cache</code> and the entity tag of the whole body, or <code>304</code> with
/// no body when the request's <code>If-None-Match</code> names that tag.
ClassMethod Respond(answer As %DynamicObject) As %Status [ Private ]
{
	Set json = answer.%ToJSON()
	Set tag = ##class(Contrast.API.Board).Tag(answer.context, json)
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "private, no-cache")
	Do ##class(Contrast.API.Errors).Put("ETag", tag)
	If ##class(Contrast.API.Health).Matches($Get(%request.CgiEnvs("HTTP_IF_NONE_MATCH")), tag) {
		Set %response.Status = "304 Not Modified"
		Quit $$$OK
	}
	Write json
	Quit $$$OK
}

/// The first column of the first row of <var>sql</var>, or "" when it returns no row.
ClassMethod Value(sql As %String, args...) As %String [ Private ]
{
	Set rs = ..Rows(sql, args...)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// Runs <var>sql</var> with <var>args</var>. Throws a <code>server_error</code> status of ours when it does not prepare
/// or fails.
ClassMethod Rows(sql As %String, args...) As %SQL.StatementResult [ Private ]
{
	Set statement = ##class(%SQL.Statement).%New()
	Set sc = statement.%Prepare(sql)
	If $$$ISERR(sc) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a statement of the shipment's read did not prepare"))
	Set rs = statement.%Execute(args...)
	If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a statement of the shipment's read failed: SQLCODE "_rs.%SQLCODE))
	Quit rs
}

}
