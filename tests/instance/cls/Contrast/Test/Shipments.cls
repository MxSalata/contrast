/// Instance tests of <code>GET /shipments/{shipmentId}</code>, through the gateway as the page calls it.
/// <p><method>TestExampleOnFriday</method> needs the base workspace as a first start leaves it (revision 0, nothing
/// received) and is skipped otherwise. <method>TestReceived</method> records a receipt with the test hook
/// <code>Contrast.Release:TestReceipt</code>, so it runs only with <code>CONTRAST_TEST_MODE</code> 1, and changes the base
/// workspace: run it on an instance of its own, after the example. <method>TestOtherGenerationAndExpired</method> also
/// runs only in test mode: it writes receipt rows of its own and removes them. The other tests change nothing.</p>
Class Contrast.Test.Shipments Extends %UnitTest.TestCase
{

/// The workspace the scenario friday names.
Parameter WS = "base";

/// The 117 packs of candy canes expected on the Friday.
Parameter EXAMPLE = "a91f55ee-528e-43a5-9dfc-97b445ea05e6";

/// The route's answer for the 117 packs on a first start equals the description's own example of the route, field for
/// field but the context, and its context is the workspace's: lots 7 from 2028-01-14 to 2028-12-05, none expired,
/// due now from 2027-01-02, every order from 2027-02-16 (a day earlier each when the last day counts), 249 orders
/// waiting and 3 of them due now. The answer carries its tag, and the tag sent back answers 304 with no body.
Method TestExampleOnFriday()
{
	If (..Ws("revision") '= 0) || (..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ?", ..#WS) '= 0) {
		Do $$$AssertSkipped("the base workspace is no longer as a first start leaves it (revision "_..Ws("revision")_")")
		Quit
	}
	Set status = ..Http("/shipments/"_..#EXAMPLE, , .headers, .text)
	If '$$$AssertEquals(status, 200, "the shipment answers 200: "_$Extract(text, 1, 300)) Quit
	Set answer = {}.%FromJSON(text)
	Set example = ..Example()
	If '$$$AssertTrue($IsObject(example), "the description's example of the route is readable") Quit
	For key = "shipment", "lines" {
		Do $$$AssertEquals(..Canonical(answer.%Get(key).%ToJSON()), ..Canonical(example.%Get(key).%ToJSON()), "the answer's "_key_" equals the description's example")
	}
	Do $$$AssertEquals(answer.%GetTypeOf("canRecord")_" "_answer.canRecord, "boolean 1", "canRecord is true")
	Do $$$AssertEquals(answer.%GetTypeOf("whyNot"), "null", "whyNot is null")
	Set guide = answer.lines.%Get(0).guide
	Do $$$AssertEquals(answer.lines.%Get(0).partId_" "_answer.lines.%Get(0).quantity, "PART001 117", "PART001, 117 packs")
	Do $$$AssertEquals(guide.stockLots_" "_guide.stockEarliestExpiry_" "_guide.stockLatestExpiry_" "_guide.stockExpiredLots, "7 2028-01-14 2028-12-05 0", "7 lots in date, 2028-01-14 to 2028-12-05, none expired")
	// Under the default reading a lot that expires on the last day of the shelf life may not ship, so each date is a
	// day later than when the last day counts.
	Set dates = $Select(##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY") = "counts": "2027-01-01 2027-02-15", 1: "2027-01-02 2027-02-16")
	Do $$$AssertEquals(guide.dueNowFrom_" "_guide.everyOrderFrom, dates, "due now from "_$Piece(dates, " ")_", every order from "_$Piece(dates, " ", 2))
	Do $$$AssertEquals(guide.waitingOrders_" "_guide.waitingDueNow, "249 3", "249 orders waiting, 3 due now")
	Do $$$AssertEquals(answer.context.workspaceId_" "_answer.context.planId, ..#WS_" "_..Ws("currentPlanId"), "the context is the base workspace's, on its current plan")
	Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "private, no-cache", "workspace data: private, no-cache")
	Set tag = $Get(headers("ETAG"))
	Do $$$AssertTrue($Match(tag, """pl-[0-9]+-[0-9]+\.[0-9]+\.[0-9a-f]{16}"""), "the tag names the plan, the revision and the body's digest: "_tag)
	Set status = ..Http("/shipments/"_..#EXAMPLE, tag, .headers, .text)
	Do $$$AssertEquals(status_" "_$Length(text), "304 0", "the tag sent back answers 304 with no body")
}

/// A shipment the data does not mark Shipped: its lines and guide, nothing received, canRecord false with
/// not_shipped.
Method TestNotShipped()
{
	Set id = ..Value("SELECT TOP 1 s.uid FROM SC_Data.SupplyShipment s WHERE s.status <> 'Shipped' AND EXISTS (SELECT 1 FROM SC_Data.SupplyShipmentLine l WHERE l.supplyShipmentId = s.uid) ORDER BY s.uid")
	If '$$$AssertNotEquals(id, "", "the data holds a shipment that is not Shipped") Quit
	Set status = ..Http("/shipments/"_id, , .headers, .text)
	If '$$$AssertEquals(status, 200, "the shipment answers 200: "_$Extract(text, 1, 300)) Quit
	Set answer = {}.%FromJSON(text)
	Do $$$AssertEquals(answer.shipment.status, ..Value("SELECT status FROM SC_Data.SupplyShipment WHERE uid = ?", id), "the status as the data gives it")
	Do $$$AssertEquals(answer.shipment.%GetTypeOf("received"), "null", "nothing received")
	Do $$$AssertEquals(answer.canRecord_" "_answer.whyNot, "0 not_shipped", "canRecord false, not_shipped")
	Do $$$AssertEquals(answer.lines.%Size(), ..Value("SELECT COUNT(DISTINCT productId) FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ?", id), "one line per part")
	Set tooSoon = (##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY") '= "counts")
	Set iter = answer.lines.%GetIterator()
	While iter.%GetNext(, .line) {
		Do $$$AssertEquals(line.quantity, ..Value("SELECT SUM(quantityShipped) FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ? AND productId = ?", id, line.partId), "the shipped quantity of "_line.partId)
		Do $$$AssertEquals(line.guide.dueNowFrom, $ZDate(..Ws("planningDate") + ..Ws("shelfLifeDays") + tooSoon, 3), "due now from the planning date plus the shelf life, a day later under the default reading of the last day")
	}
}

/// A receipt recorded with the test hook: the shipment then shows it in its ReceiptView form, its lots count in the
/// guide's stock, and canRecord is false with received. Test mode only.
Method TestReceived()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" {
		Do $$$AssertSkipped("test hooks are off (CONTRAST_TEST_MODE is not 1)")
		Quit
	}
	Set generation = ..Ws("generation")
	Set id = ..#EXAMPLE
	If ..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ? AND shipmentId = ?", ..#WS, generation, id) {
		Set id = ..Value("SELECT TOP 1 s.uid FROM SC_Data.SupplyShipment s WHERE s.status = 'Shipped' AND s.uid NOT IN (SELECT shipmentId FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ?) ORDER BY s.uid", ..#WS, generation)
	}
	If '$$$AssertNotEquals(id, "", "a shipped shipment with no receipt in this generation exists") Quit
	Set status = ..Http("/shipments/"_id, , , .text)
	If '$$$AssertEquals(status, 200, "before: 200") Quit
	Set before = {}.%FromJSON(text)
	Do $$$AssertEquals(before.canRecord_" "_before.%GetTypeOf("whyNot"), "1 null", "before: canRecord true")
	Set lines = []
	Set iter = before.lines.%GetIterator()
	While iter.%GetNext(, .line) {
		Set one = {"partId": (line.partId), "expiryDate": "2028-12-31"}
		Do one.%Set("quantity", line.quantity, "number")
		Do lines.%Push(one)
		Set lots(line.partId) = line.guide.stockLots
	}
	Set sc = ##class(Contrast.Release).TestReceipt(..#WS, id, lines)
	If '$$$AssertStatusOK(sc, "the test hook records the receipt") Quit
	Set receiptId = ..Value("SELECT id FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ? AND shipmentId = ?", ..#WS, generation, id)

	Set status = ..Http("/shipments/"_id, , , .text)
	If '$$$AssertEquals(status, 200, "after: 200") Quit
	Set after = {}.%FromJSON(text)
	Do $$$AssertEquals(after.canRecord_" "_after.whyNot, "0 received", "after: canRecord false, received")
	Do $$$AssertEquals(after.context.planId, ..Ws("currentPlanId"), "the context names the plan the receipt published")
	Set view = after.shipment.received
	If '$$$AssertTrue($IsObject(view), "received is the receipt") Quit
	Do $$$AssertEquals(..Keys(view), "kind,label,lines,receiptId,receivedDate,recordedAt,shipmentId,supplierName", "the ReceiptView's fields, no other")
	Do $$$AssertEquals(view.receiptId_" "_view.kind_" "_view.shipmentId, receiptId_" dock "_id, "the receipt, a dock receipt of the shipment")
	Do $$$AssertEquals(view.%GetTypeOf("label"), "null", "a dock receipt carries no label")
	Do $$$AssertEquals(view.supplierName, after.shipment.supplierName, "the supplier's name")
	Do $$$AssertEquals(view.receivedDate, $ZDate(..Ws("planningDate"), 3), "received on the planning date")
	Do $$$AssertTrue($Match(view.recordedAt, "[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z"), "recordedAt is an instant: "_view.recordedAt)
	Do $$$AssertEquals(view.lines.%Size(), lines.%Size(), "a line per part received")
	Set iter = view.lines.%GetIterator()
	While iter.%GetNext(, .line) {
		Do $$$AssertEquals(..Keys(line), "expiryDate,lotId,partId,partName,quantity", "the receipt line's fields")
		Do $$$AssertEquals(line.lotId_" "_line.expiryDate, receiptId_"."_line.partId_" 2028-12-31", "the lot and the date of "_line.partId)
	}
	Set iter = after.lines.%GetIterator()
	While iter.%GetNext(, .line) {
		Do $$$AssertEquals(line.guide.stockLots, $Get(lots(line.partId)) + 1, "the receipt's lot counts in the stock of "_line.partId)
		Do $$$AssertEquals(line.guide.stockLatestExpiry, "2028-12-31", "the latest expiry of "_line.partId_" is the receipt's")
	}
}

/// A part whose stock holds lots that expired before the planning date: its guide counts them apart from the lots in
/// date, and the lots in date, the expired ones and the earliest and latest expiry dates in date equal what SQL counts
/// in the part's lots and this generation's receipt lots.
Method TestExpiredLots()
{
	Set planningDate = ..Ws("planningDate"), generation = ..Ws("generation"), part = "", id = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT DISTINCT %EXACT(productId) FROM SC_Data.ProductInventory WHERE quantity > 0 AND CAST(expirationDate AS DATE) < ? ORDER BY 1", planningDate)
	While rs.%Next() {
		Set one = rs.%GetData(1)
		If part = "" Set part = one
		Set id = ..Value("SELECT TOP 1 supplyShipmentId FROM SC_Data.SupplyShipmentLine WHERE productId = ? ORDER BY supplyShipmentId", one)
		If id '= "" Set part = one Quit
	}
	If '$$$AssertNotEquals(part, "", "the data holds a part with lots in stock that expired before the planning date") Quit
	If id '= "" {
		Set status = ..Http("/shipments/"_id, , , .text)
		If '$$$AssertEquals(status, 200, "the shipment "_id_" of "_part_" answers 200: "_$Extract(text, 1, 300)) Quit
		Set guide = ""
		Set iter = {}.%FromJSON(text).lines.%GetIterator()
		While iter.%GetNext(, .line) {
			If line.partId = part Set guide = line.guide
		}
		If '$$$AssertTrue($IsObject(guide), "the shipment has a line of "_part) Quit
	} Else {
		// No shipment carries such a part: the guide is read as the route reads it.
		Set guide = ##class(Contrast.API.Shipments).Guide(..#WS, generation, ..Ws("currentPlanId"), part, planningDate, ..Ws("shelfLifeDays"))
	}
	Set expected = ..Lots(part, generation, planningDate)
	Do $$$AssertTrue($Piece(expected, " ", 2) > 0, "SQL counts expired lots of "_part_": "_expected)
	Do $$$AssertEquals(guide.stockLots_" "_guide.stockExpiredLots_" "_guide.stockEarliestExpiry_" "_guide.stockLatestExpiry, expected, "the lots in date, the expired ones, the earliest and the latest expiry of "_part_" as SQL counts them")
}

/// Receipt rows the test writes and removes: a simulated receipt of the shipment in the generation before this one,
/// with a lot in date, and a lot of this generation that expired the day before the planning date. The earlier
/// generation's receipt and lot are not this workspace's any more: the shipment's received and canRecord are as before
/// and its lot does not count. The expired lot counts among the expired ones, not in date. The earlier receipt, read
/// in its own generation, carries the label Simulated event. Test mode only.
Method TestOtherGenerationAndExpired()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" {
		Do $$$AssertSkipped("test hooks are off (CONTRAST_TEST_MODE is not 1)")
		Quit
	}
	Set generation = ..Ws("generation"), planningDate = ..Ws("planningDate"), id = ..#EXAMPLE
	Set earlier = "rc-test-earlier", expiredId = "rc-test-expired"
	Set status = ..Http("/shipments/"_id, , , .text)
	If '$$$AssertEquals(status, 200, "before: 200") Quit
	Set before = {}.%FromJSON(text)
	Set part = before.lines.%Get(0).partId, was = before.lines.%Get(0).guide
	Set lineId = ..Value("SELECT TOP 1 uid FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ? AND productId = ? ORDER BY uid", id, part)
	Try {
		Set receipt = ##class(Contrast.Data.Receipt).%New()
		Set receipt.workspaceId = ..#WS, receipt.generation = generation - 1, receipt.id = earlier, receipt.kind = "simulated"
		Set receipt.shipmentId = id, receipt.receivedDate = planningDate, receipt.planningDate = planningDate
		Set receipt.label = "Simulated event", receipt.recordedAt = $ZDateTime($ZTimeStamp, 3, 1)
		If '$$$AssertStatusOK(receipt.%Save(), "the earlier generation's simulated receipt is written") Quit
		For pair = $ListBuild(earlier, generation - 1, $ZDateH("2028-12-31", 3)), $ListBuild(expiredId, generation, planningDate - 1) {
			Set one = ##class(Contrast.Data.ReceiptLine).%New()
			Set one.workspaceId = ..#WS, one.receiptId = $List(pair, 1), one.generation = $List(pair, 2), one.expiryDate = $List(pair, 3)
			Set one.partId = part, one.shipmentLineId = lineId, one.lotId = $List(pair, 1)_"."_part, one.quantity = 5
			If '$$$AssertStatusOK(one.%Save(), "the lot "_one.lotId_" is written") Quit
		}

		Set status = ..Http("/shipments/"_id, , , .text)
		If '$$$AssertEquals(status, 200, "after: 200") Quit
		Set after = {}.%FromJSON(text)
		Set now = after.lines.%Get(0).guide
		Do $$$AssertEquals(after.shipment.%GetTypeOf("received")_" "_after.canRecord_" "_after.whyNot, before.shipment.%GetTypeOf("received")_" "_before.canRecord_" "_before.whyNot, "the earlier generation's receipt is not this generation's")
		Do $$$AssertEquals(now.stockLots_" "_now.stockEarliestExpiry_" "_now.stockLatestExpiry, was.stockLots_" "_was.stockEarliestExpiry_" "_was.stockLatestExpiry, "neither the earlier generation's lot nor the expired one counts in date")
		Do $$$AssertEquals(now.stockExpiredLots, was.stockExpiredLots + 1, "this generation's expired lot counts among the expired ones")

		Set view = ##class(Contrast.API.Shipments).Received(..#WS, generation - 1, id)
		If '$$$AssertTrue($IsObject(view), "the earlier receipt, read in its own generation") Quit
		Do $$$AssertEquals(view.receiptId_" "_view.kind_" "_view.label, earlier_" simulated Simulated event", "a simulated receipt carries the label Simulated event")
		Do $$$AssertEquals(view.lines.%Size()_" "_view.lines.%Get(0).lotId_" "_view.lines.%Get(0).expiryDate, "1 "_earlier_"."_part_" 2028-12-31", "its one lot")
	} Catch ex {
		Do $$$AssertFailure("the planted rows raised "_ex.DisplayString())
	}
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND receiptId IN (?, ?)", ..#WS, earlier, expiredId)
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Receipt WHERE workspaceId = ? AND id = ?", ..#WS, earlier)
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND receiptId IN (?, ?)", ..#WS, earlier, expiredId)_" "_..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND id = ?", ..#WS, earlier), "0 0", "the test's rows are removed")
}

/// The lots of part <var>partId</var> as SQL counts them against <var>planningDate</var>, its stock and generation
/// <var>generation</var>'s receipt lots of the base workspace together, each with a quantity above 0: "in-date expired
/// earliest latest", the two dates as YYYY-MM-DD in date, empty when there is none.
ClassMethod Lots(partId As %String, generation As %Integer, planningDate As %Date) As %String
{
	Set inDate = 0, expired = 0, earliest = "", latest = ""
	For sql = "SELECT CAST(expirationDate AS DATE) FROM SC_Data.ProductInventory WHERE productId = ? AND quantity > 0 AND expirationDate IS NOT NULL", "SELECT expiryDate FROM Contrast_Data.ReceiptLine WHERE partId = ? AND quantity > 0 AND workspaceId = '"_..#WS_"' AND generation = "_(+generation) {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, partId)
		While rs.%Next() {
			Set day = rs.%GetData(1)
			If day < planningDate Set expired = expired + 1 Continue
			Set inDate = inDate + 1
			If (earliest = "") || (day < earliest) Set earliest = day
			If (latest = "") || (day > latest) Set latest = day
		}
	}
	Quit inDate_" "_expired_" "_$Select(earliest = "": "", 1: $ZDate(earliest, 3))_" "_$Select(latest = "": "", 1: $ZDate(latest, 3))
}

/// The refusals: an id that is not a lower-case UUID (400 naming shipmentId), an id the data does not hold (404 with
/// the route's sentence), a query parameter that is not scenario (400 naming it); and the order in which whyNot is
/// chosen.
Method TestRefusals()
{
	For id = "not-a-uuid", $ZConvert(..#EXAMPLE, "U"), $Extract(..#EXAMPLE, 1, *-1) {
		Set status = ..Http("/shipments/"_id, , , .text)
		Set body = ..Json(text)
		Do $$$AssertEquals(status_" "_body.code_" "_body.details.field_" "_body.details.reason, "400 bad_request shipmentId malformed", "the id "_id_" is refused")
	}
	Set status = ..Http("/shipments/00000000-0000-4000-8000-000000000000", , , .text)
	Set body = ..Json(text)
	Do $$$AssertEquals(status_" "_body.code_" "_body.message, "404 not_found This shipment is not in the data.", "a shipment the data does not hold")
	Set status = ..Http("/shipments/"_..#EXAMPLE_"?limit=1", , , .text)
	Set body = ..Json(text)
	Do $$$AssertEquals(status_" "_body.code_" "_body.details.field_" "_body.details.reason, "400 bad_request limit unknown", "a query parameter the route does not take")
	Do $$$AssertEquals(##class(Contrast.API.Shipments).WhyNot(1, 1, "Delivered"), "read_only", "read only first")
	Do $$$AssertEquals(##class(Contrast.API.Shipments).WhyNot(0, 1, "Delivered"), "received", "then received")
	Do $$$AssertEquals(##class(Contrast.API.Shipments).WhyNot(0, 0, "Delivered"), "not_shipped", "then not shipped")
	Do $$$AssertEquals(##class(Contrast.API.Shipments).WhyNot(0, 0, "Shipped"), "", "a shipped shipment not received in a workspace that can change")
}

/// The description's example of the route's 200 answer, read from the installed description.
ClassMethod Example() As %DynamicObject
{
	Set file = ##class(Contrast.API.Description).Path(##class(Contrast.API.Description).%GetParameter("DESCRIPTION"))
	Set document = {}.%FromJSON(##class(Contrast.REST.ApiPage).YamlAsJson(file))
	Quit document.paths.%Get("/shipments/{shipmentId}").get.responses.%Get("200").content.%Get("application/json").example
}

/// <var>json</var> with its keys sorted at every level, so two texts of the same value compare equal.
ClassMethod Canonical(json As %String) As %String [ Language = python ]
{
	import json as j
	return j.dumps(j.loads(json), sort_keys=True)
}

/// The keys of <var>object</var>, sorted and comma separated.
ClassMethod Keys(object As %DynamicObject) As %String
{
	Set iter = object.%GetIterator(), keys = ""
	While iter.%GetNext(.key) { Set sorted(key) = "" }
	Set key = "" For { Set key = $Order(sorted(key)) Quit:key=""  Set keys = keys_$Select(keys = "": "", 1: ",")_key }
	Quit keys
}

/// GET of <var>path</var> under the API through the gateway, with <var>tag</var> as If-None-Match when given. Returns
/// the status, the headers by upper-case name and the body as text.
ClassMethod Http(path As %String, tag As %String = "", Output headers, Output text As %String) As %Integer
{
	Kill headers
	Set text = ""
	Set base = ##class(Contrast.Test.Health).Base()
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece($Piece(base, "/", 3), ":", 1)
	If $Piece($Piece(base, "/", 3), ":", 2) '= "" Set request.Port = $Piece($Piece(base, "/", 3), ":", 2)
	Set request.Timeout = 30, request.FollowRedirect = 0
	Do request.SetHeader("X-Correlation-Id", "c-shipments-test-0001")
	If tag '= "" Do request.SetHeader("If-None-Match", tag)
	Set sc = request.Get("/"_$Piece(base, "/", 4, *)_path)
	If $$$ISERR(sc) Quit 0
	Set response = request.HttpResponse
	Set name = "" For { Set name = response.GetNextHeader(name) Quit:name=""  Set headers($ZConvert(name, "U")) = response.GetHeader(name) }
	If $IsObject(response.Data) {
		While 'response.Data.AtEnd { Set text = text_response.Data.Read(32000) }
	} Else {
		Set text = response.Data
	}
	Set text = $ZConvert(text, "I", "UTF8")
	Quit response.StatusCode
}

/// The JSON object a text holds, or an empty object.
ClassMethod Json(text As %String) As %DynamicObject
{
	Try {
		Set body = {}.%FromJSON(text)
	} Catch {
		Set body = {}
	}
	Quit body
}

/// A column of the base workspace's row.
ClassMethod Ws(column As %String) As %String
{
	Quit ..Value("SELECT "_column_" FROM Contrast_Data.Workspace WHERE id = ?", ..#WS)
}

/// The first column of the first row of <var>sql</var>, or "".
ClassMethod Value(sql As %String, args...) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

}
