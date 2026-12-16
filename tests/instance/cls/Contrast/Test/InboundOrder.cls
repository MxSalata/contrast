/// Instance tests of the purchase order an expected shipment's line names (<code>InboundView.lines[].purchaseOrderId</code>),
/// on the base workspace in F1's state. The ids are read from the product's own shipment lines
/// (<code>SC_Data.SupplyShipmentLine</code>) and from the copied <code>board.json</code>, whose inbound lines carry the
/// purchase order the supplied data gives each line, never typed in. None of them changes anything but the engine's
/// effect cache.
Class Contrast.Test.InboundOrder Extends %UnitTest.TestCase
{

/// Where the instance holds the copies of <code>tests/reference/</code>.
Parameter REFERENCE = "/tmp/contrast-reference/";

/// The ingredient whose shipments the tests read: the candy canes of the shortage.
Parameter PART = "PART001";

/// AC-19 on F1: in the candy canes' answer every line of every expected shipment names the purchase order the
/// product's shipment line holds, which is the one the reference gives that line; each line's fields come in the
/// description's order. Among them the two shipments the shortage's options name, each on one purchase order.
Method TestPartAnswer()
{
	Set board = ..Reference("board.json")
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#REFERENCE) Quit
	Set sc = ##class(Contrast.Evidence).PartEvidence("base", ..Generation(), ..#PART, .answer)
	If '$$$AssertStatusOK(sc, "the part answer of "_..#PART) Quit
	If '$$$AssertTrue(answer.inbound.%Size() > 0, "the answer lists expected shipments") Quit
	Set lines = 0
	Set iter = answer.inbound.%GetIterator()
	While iter.%GetNext(, .ship) {
		Set ref = ..RefShipment(board, ship.shipmentId)
		If '$$$AssertTrue($IsObject(ref), ship.shipmentId_": board.json holds it") Continue
		Set each = ship.lines.%GetIterator()
		While each.%GetNext(, .line) {
			Set what = $Extract(ship.shipmentId, 1, 8)_" "_line.partId
			Do $$$AssertEquals(..Keys(line), "partId,quantity,purchaseOrderId", what_": the line's fields")
			Do $$$AssertEquals(line.%GetTypeOf("purchaseOrderId"), "string", what_": names a purchase order")
			Do $$$AssertEquals(line.purchaseOrderId, ..RefOrder(ref, line.partId, line.quantity), what_": the reference's purchase order")
			Do $$$AssertEquals(line.purchaseOrderId, ..TableOrders(ship.shipmentId, line.partId), what_": the product's shipment line's purchase order")
			Set lines = lines + 1
		}
		Set orders(ship.shipmentId) = ..Orders(ship)
	}
	Do $$$LogMessage(lines_" lines of "_answer.inbound.%Size()_" shipments compared")
	// The shipments of the shortage's two calls: the one the dock is asked about and the late one.
	For short = "a91f55ee", "d9882c88" {
		Set id = "", found = ""
		For { Set id = $Order(orders(id)) Quit:id=""  If $Extract(id, 1, 8) = short Set found = id }
		If '$$$AssertTrue(found '= "", "the answer lists shipment "_short) Continue
		Set ref = ..RefShipment(board, found)
		Do $$$AssertEquals($ListLength(orders(found)), 1, short_": its lines belong to one purchase order")
		Do $$$AssertEquals($ListGet(orders(found), 1), ref.lines.%Get(0).purchaseOrder, short_": the reference's purchase order")
		Do $$$LogMessage(short_" is on purchase order "_$ListGet(orders(found), 1))
	}
}

/// AC-19 on F1: <code>GET /parts/PART001</code> answers the purchase order of each line, as the answer built in the
/// instance does.
Method TestPartRoute()
{
	Set sc = ##class(Contrast.Test.Board).Http("/parts/"_..#PART, "", .status, .headers, .text)
	If '$$$AssertStatusOK(sc, "GET /parts/"_..#PART) Quit
	If '$$$AssertEquals(status, 200, "GET /parts/"_..#PART_": the status") Quit
	Set answer = ##class(%DynamicObject).%FromJSON(text)
	Set sc = ##class(Contrast.Evidence).PartEvidence("base", ..Generation(), ..#PART, .direct)
	If '$$$AssertStatusOK(sc, "the part answer built in the instance") Quit
	Do $$$AssertEquals(answer.inbound.%Size(), direct.inbound.%Size(), "the same shipments")
	For i = 0:1:direct.inbound.%Size() - 1 {
		Set got = answer.inbound.%Get(i), want = direct.inbound.%Get(i)
		If '$IsObject(got) Continue
		Do $$$AssertEquals(got.lines.%ToJSON(), want.lines.%ToJSON(), $Extract(want.shipmentId, 1, 8)_": its lines with their purchase orders")
		Do $$$AssertTrue(got.lines.%ToJSON() [ """purchaseOrderId"":""", $Extract(want.shipmentId, 1, 8)_": the route's lines name a purchase order")
	}
}

/// A line is matched to the product's shipment line by its ingredient (and its quantity first); a line the product's
/// data does not hold for that shipment names no purchase order, and says so with null, as does a shipment the data
/// holds no line of.
Method TestUnmatchedLines()
{
	Set board = ..Reference("board.json")
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#REFERENCE) Quit
	// A shipment of three ingredients, one purchase order: its lines in another order than the product's, one quantity
	// changed (matched by its ingredient alone) and one ingredient it does not carry.
	Set ref = "", iter = board.inbound.%GetIterator()
	While iter.%GetNext(, .one) { If (ref = "") && (one.lines.%Size() >= 2) Set ref = one }
	If '$$$AssertTrue($IsObject(ref), "board.json holds a shipment of two lines or more") Quit
	Set first = ref.lines.%Get(0), second = ref.lines.%Get(1)
	Set lines = [], absent = "PART999"
	Do lines.%Push({"partId": (second.part), "quantity": (second.qty)})
	Do lines.%Push({"partId": (first.part), "quantity": (first.qty + 1)})
	Do lines.%Push({"partId": (absent), "quantity": 5})
	Set real = ..Fact(ref.shipment, lines)
	Set nothing = ..Fact("5a1e0000-0000-4000-8000-000000000009", [{"partId": (..#PART), "quantity": 10}])
	Set bundle = {"facts": [(real), (nothing)], "sections": {"inbound": [(real.factId), (nothing.factId)]}}
	Set inbound = "", sc = $$$OK
	Try {
		Set inbound = ##class(Contrast.Evidence).InboundViews(bundle, ##class(Contrast.Evidence).Facts(bundle))
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If '$$$AssertStatusOK(sc, "the two shipments are listed") Quit
	Set view = "", none = "", iter = inbound.%GetIterator()
	While iter.%GetNext(, .one) { If one.shipmentId = ref.shipment { Set view = one } Else { Set none = one } }
	If '$$$AssertTrue($IsObject(view) && $IsObject(none), "both shipments are in the answer") Quit
	Do $$$AssertEquals(view.lines.%Get(0).purchaseOrderId, second.purchaseOrder, "a line in another order than the product's")
	Do $$$AssertEquals(view.lines.%Get(1).purchaseOrderId, first.purchaseOrder, "a line whose quantity differs, by its ingredient")
	Do $$$AssertEquals(view.lines.%Get(2).%GetTypeOf("purchaseOrderId"), "null", "an ingredient the shipment does not carry")
	Do $$$AssertEquals(none.lines.%Get(0).%GetTypeOf("purchaseOrderId"), "null", "a shipment the data holds no line of")
}

/// A shipment fact as the engine's bundle gives one, with <var>lines</var>.
ClassMethod Fact(shipmentId As %String, lines As %DynamicArray) As %DynamicObject
{
	Set fact = {"factId": ("shipment:"_shipmentId), "type": "shipment", "shipmentId": (shipmentId), "supplierId": "SUP901", "name": "North Pole Sweets"}
	Set fact.shipDate = "2026-12-01", fact.requestedDelivery = "2026-12-05", fact.committedDelivery = "2026-12-15", fact.eta = "2026-12-11"
	Do fact.%Set("pastCommitted", 0, "boolean"), fact.%Set("pastEta", 0, "boolean"), fact.%Set("overdue", 0, "boolean")
	Set fact.lines = lines
	Quit fact
}

/// The distinct purchase orders of a shipment view's lines, in the lines' order.
ClassMethod Orders(ship As %DynamicObject) As %List
{
	Set list = "", iter = ship.lines.%GetIterator()
	While iter.%GetNext(, .line) {
		If (line.purchaseOrderId '= "") && '$ListFind(list, line.purchaseOrderId) Set list = list_$ListBuild(line.purchaseOrderId)
	}
	Quit list
}

/// The purchase orders the product's lines of one shipment give one ingredient, distinct and joined by commas.
ClassMethod TableOrders(shipmentId As %String, partId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT DISTINCT %EXACT(purchaseOrderId) FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ? AND productId = ?", shipmentId, partId)
	Set list = ""
	While rs.%Next() { Set list = list_$ListBuild(rs.%GetData(1)) }
	Quit $ListToString(list)
}

/// board.json's record of one expected shipment, or "".
ClassMethod RefShipment(board As %DynamicObject, shipmentId As %String) As %DynamicObject
{
	Set found = "", iter = board.inbound.%GetIterator()
	While iter.%GetNext(, .one) { If one.shipment = shipmentId Set found = one }
	Quit found
}

/// The purchase order the reference gives a shipment's line of one ingredient and quantity (else of the ingredient).
ClassMethod RefOrder(ref As %DynamicObject, partId As %String, quantity As %Numeric) As %String
{
	Set exact = "", byPart = "", iter = ref.lines.%GetIterator()
	While iter.%GetNext(, .line) {
		If line.part '= partId Continue
		If (exact = "") && (line.qty = quantity) Set exact = line.purchaseOrder
		If byPart = "" Set byPart = line.purchaseOrder
	}
	Quit $Select(exact '= "": exact, 1: byPart)
}

/// The base workspace's generation.
ClassMethod Generation() As %Integer
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	Quit $Select($IsObject(row): row.generation, 1: "")
}

/// The keys of <var>object</var>, in order, joined by commas.
ClassMethod Keys(object As %DynamicObject) As %String
{
	If '$IsObject(object) Quit ""
	Set keys = "", iter = object.%GetIterator()
	While iter.%GetNext(.key) { Set keys = keys_$ListBuild(key) }
	Quit $ListToString(keys)
}

/// A file of the copied reference, read as JSON; "" when it is not there.
ClassMethod Reference(name As %String) As %DynamicObject
{
	If '##class(%File).Exists(..#REFERENCE_name) Quit ""
	Set stream = ##class(%Stream.FileCharacter).%New()
	Set stream.TranslateTable = "UTF8"
	Do stream.LinkToFile(..#REFERENCE_name)
	Quit ##class(%DynamicObject).%FromJSON(stream)
}

}
