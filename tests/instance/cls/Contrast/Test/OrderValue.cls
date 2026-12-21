/// Instance tests of the order value beside the counts: the sum itself and its guards (<method>TestValueSum</method>),
/// the board's <code>summary.dueNow.shortOrderValue</code> (<method>TestBoardShortValue</method>) and, on the candy
/// canes' shortage, each delivery's <code>whatItFrees.gainedOrderValue</code> and <code>lostOrderValue</code> and its
/// option's effect (<method>TestShortageValues</method>). The figures are the reference's
/// (<code>extras.json</code>, <code>orderValues</code>), worked out from the contest's CSV files; the routes read the
/// product's sales orders. They read and change nothing: where the base workspace is no longer as it starts (a
/// receipt recorded, or orders released), the figures that hold only at the start are not compared, and the test says
/// so in its log.
Class Contrast.Test.OrderValue Extends %UnitTest.TestCase
{

/// The workspace the tests read.
Parameter WS = "base";

/// Today's 117 packs of candy canes and the late 440.
Parameter TODAY = "a91f55ee-528e-43a5-9dfc-97b445ea05e6";

Parameter LATE = "d9882c88-e199-4d8b-a7c6-42243814230c";

/// The sum and its guards, on values and currencies given here: each value rounded to two places and added; a value of
/// 0 is a value; an order without a value or a currency, or two currencies, make the sum incomplete with no amount and
/// no currency; no order gives no sum at all.
Method TestValueSum()
{
	Set sum = ##class(Contrast.Evidence).ValueSum($ListBuild($ListBuild("129.97", "USD"), $ListBuild("124.97999999999999", "USD"), $ListBuild("144.97", "USD")))
	Do $$$AssertEquals(..Shape(sum), "3 399.92 USD 1", "three orders: each rounded to cents, then added")
	Do $$$AssertEquals(..Shape(##class(Contrast.Evidence).ValueSum($ListBuild($ListBuild("10.005", "USD"), $ListBuild("0.004", "USD")))), "2 10.01 USD 1", "half a cent rounds up, less rounds down")
	Do $$$AssertEquals(..Shape(##class(Contrast.Evidence).ValueSum($ListBuild($ListBuild("0", "USD"), $ListBuild("5.5", "USD")))), "2 5.50 USD 1", "a value of 0 is a value")
	Do $$$AssertEquals(..Shape(##class(Contrast.Evidence).ValueSum($ListBuild($ListBuild("0", "USD")))), "1 0.00 USD 1", "an order of value 0 alone sums to 0.00, complete")
	Do $$$AssertEquals(..Shape(##class(Contrast.Evidence).ValueSum($ListBuild($ListBuild("12", "USD"), $ListBuild("", "USD")))), "2 null null 0", "an order with no value: incomplete, no amount")
	Do $$$AssertEquals(..Shape(##class(Contrast.Evidence).ValueSum($ListBuild($ListBuild("12", "USD"), $ListBuild("3", "")))), "2 null null 0", "an order with no currency: incomplete")
	Do $$$AssertEquals(..Shape(##class(Contrast.Evidence).ValueSum($ListBuild($ListBuild("12", "USD"), $ListBuild("3", "EUR")))), "2 null null 0", "two currencies: incomplete, nothing added across them")
	Do $$$AssertEquals(##class(Contrast.Evidence).ValueSum(""), "", "no order: no sum")
	Do $$$AssertEquals(##class(Contrast.Evidence).OrdersValue([]), "", "no order id: no sum")
	Do $$$AssertEquals(..Shape(##class(Contrast.Evidence).OrdersValue(["no-such-order"])), "1 null null 0", "an order the product does not hold: incomplete")
}

/// The board's short orders due now carry their order value beside the count, as the reference sums it from the CSV
/// files at the start; always as many orders as the count, and a whole sum in the data's one currency.
Method TestBoardShortValue()
{
	Set status = ..Http("GET", "/board?limit=1", .board)
	If '$$$AssertEquals(status, 200, "GET /board answers 200") Quit
	Set d = board.summary.dueNow
	If d.short.orders = 0 {
		Do $$$AssertEquals(d.%GetTypeOf("shortOrderValue"), "null", "no short order due now: no money")
		Quit
	}
	If '$$$AssertEquals(d.%GetTypeOf("shortOrderValue"), "object", "the short orders due now carry their order value") Quit
	Set v = d.shortOrderValue
	Do $$$AssertEquals(v.orders, d.short.orders, "summed over the short orders due now, as many as the count")
	Do $$$AssertEquals(v.complete_" "_v.currency, "1 USD", "every order has a value, in one currency")
	Set ref = ..Reference("shortDueNow")
	If '$$$AssertTrue($IsObject(ref), "the reference holds orderValues.shortDueNow") Quit
	If (d.short.orders '= ref.orders) || (d.released.orders > 0) || ..Received() {
		Do $$$LogMessage("the base workspace is no longer as it starts; the amount is not compared with the reference")
		Quit
	}
	Do $$$AssertEquals(v.amount, ref.amount, "the amount is the reference's, from the CSV files")
}

/// On the candy canes' shortage, each delivery's effect carries the order value of the orders it makes ready and of
/// the ready orders it makes short; none where the count is none; the option that names the delivery carries the same.
Method TestShortageValues()
{
	Set generation = ##class(Contrast.Test.EffectsRead).Ws("generation")
	Set episodeId = ##class(Contrast.Test.EffectsRead).Episode(generation, "PART001", ..#WS)
	If '$$$AssertNotEquals(episodeId, "", "the candy canes have an open shortage") Quit
	Set status = ..Http("GET", "/shortages/"_episodeId, .answer)
	If '$$$AssertEquals(status, 200, "GET /shortages/"_episodeId_" answers 200") Quit
	Set iter = answer.evidence.inbound.%GetIterator()
	While iter.%GetNext(, .one) { Set byId(one.shipmentId) = one.whatItFrees }
	If '$$$AssertTrue($Data(byId(..#TODAY)) && $Data(byId(..#LATE)), "both deliveries are in the answer") Quit
	Set start = '..Received()
	For pair = "todaysCanes:"_..#TODAY, "lateCanes:"_..#LATE {
		Set key = $Piece(pair, ":", 1), id = $Piece(pair, ":", 2), frees = byId(id)
		If '$$$AssertTrue(frees.computed, id_": its effect is calculated") Continue
		For side = "gained", "lost" {
			Set count = $Select(side = "gained": frees.ordersGained, 1: frees.ordersLost), field = side_"OrderValue"
			If count = 0 {
				Do $$$AssertEquals(frees.%GetTypeOf(field), "null", id_": no "_side_" order, no money")
				Continue
			}
			If '$$$AssertEquals(frees.%GetTypeOf(field), "object", id_": "_field_" given beside "_count) Continue
			Set v = frees.%Get(field)
			Do $$$AssertEquals(v.orders_" "_v.complete_" "_v.currency, count_" 1 USD", id_": "_field_" over the "_count_" orders, whole, in one currency")
			If 'start Continue
			Set ref = ..Reference(key)
			If '$$$AssertTrue($IsObject(ref) && $IsObject(ref.%Get(side)), "the reference holds orderValues."_key_"."_side) Continue
			Do $$$AssertEquals(v.amount, ref.%Get(side).amount, id_": "_field_" is the reference's")
		}
	}
	If 'start Do $$$LogMessage("a receipt is recorded in the base workspace; the amounts are not compared with the reference")
	Set issue = answer.shortage.decisionIssue
	If '$IsObject(issue) || '$IsObject(issue.options) {
		Do $$$LogMessage("the shortage has no decision issue yet; its options' effects are not read")
		Quit
	}
	Set iter = issue.options.%GetIterator(), seen = 0
	While iter.%GetNext(, .option) {
		Continue:'$IsObject(option.effect)
		Set frees = $Get(byId(option.shipmentId))
		Continue:'$IsObject(frees)
		Set seen = seen + 1
		Do $$$AssertEquals(..Shape(option.effect.gainedOrderValue)_"/"_..Shape(option.effect.lostOrderValue), ..Shape(frees.gainedOrderValue)_"/"_..Shape(frees.lostOrderValue), option.optionId_": the option's effect carries its delivery's order values")
	}
	Do $$$AssertTrue(seen > 0, "at least one option names a delivery and carries its effect")
}

// ---- Helpers ----

/// "orders amount currency complete" of an <code>OrderValueSum</code>, null fields written null; "none" for no sum.
ClassMethod Shape(v) As %String
{
	If '$IsObject(v) Quit "none"
	Quit v.orders_" "_$Select(v.%GetTypeOf("amount") = "null": "null", 1: v.amount)_" "_$Select(v.%GetTypeOf("currency") = "null": "null", 1: v.currency)_" "_(+v.complete)
}

/// The reference's <code>orderValues</code> entry <var>key</var>, or "".
ClassMethod Reference(key As %String) As %DynamicObject
{
	Set extras = ##class(Contrast.Test.Shortage).Extras()
	If '$IsObject(extras) || '$IsObject(extras.orderValues) Quit ""
	Quit extras.orderValues.%Get(key)
}

/// 1 when any receipt is recorded in the base workspace's generation.
ClassMethod Received() As %Boolean
{
	Quit ##class(Contrast.Test.EffectsRead).Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ?", ..#WS, ##class(Contrast.Test.EffectsRead).Ws("generation")) > 0
}

ClassMethod Http(method As %String, path As %String, Output answer As %DynamicObject) As %Integer
{
	Quit ##class(Contrast.Test.Release).Http(method, path, "", "", , .answer)
}

}
