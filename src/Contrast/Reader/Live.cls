/// <p><b>In short.</b> The reader of the live tables: each name of <class>Contrast.Reader.Base</class> is one SQL
/// statement on <code>SC_Data</code>, run as it is asked and handed back unbuffered. It is what
/// <method>Contrast.Engine.BuildInput</method> reads through when no other reader is given.</p>
Class Contrast.Reader.Live Extends Contrast.Reader.Base
{

/// The rows of <var>name</var> from the live tables, as a <class>%SQL.StatementResult</class> in logical mode.
/// Throws a <code>server_error</code> status when the name is unknown or the statement fails; the log gets the
/// SQLCODE and the statement's text, which holds no value (a part id is passed as an argument).
Method Rows(name As %String, args...) As %RegisteredObject
{
	Set sql = ..Statement(name)
	Set statement = ##class(%SQL.Statement).%New()
	Set sc = statement.%Prepare(sql)
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "engine_input_failed", "a statement did not prepare: "_$Extract($SYSTEM.Status.GetErrorText(sc), 1, 300))
		$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a statement did not prepare"))
	}
	Set rs = statement.%Execute(args...)
	If rs.%SQLCODE < 0 {
		Do ##class(Contrast.Log).Write("error", "engine_input_failed", "a statement failed: SQLCODE "_rs.%SQLCODE_" in "_$Extract(sql, 1, 200))
		$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a statement failed"))
	}
	Quit rs
}

/// The statement of <var>name</var>. The lots Contrast added for its own receipts are left out by the condition of
/// <method>Contrast.Handoff.ReceiptMirror.NotOurs</method>: the plan counts each receipt from Contrast's own tables.
ClassMethod Statement(name As %String) As %String
{
	Set open = "SELECT o.uid FROM SC_Data.SalesOrder o WHERE o.orderStatus IN ("_##class(Contrast.Engine).#OPENSTATUSES_")"
	Set ours = ##class(Contrast.Handoff.ReceiptMirror).NotOurs()
	If name = "openOrders" Quit "SELECT uid, customerId, orderStatus, orderPlacedDate, requestedShipDate, committedShipDate FROM SC_Data.SalesOrder WHERE orderStatus IN ("_##class(Contrast.Engine).#OPENSTATUSES_")"
	If name = "openOrderLines" Quit "SELECT l.uid, l.salesOrderId, l.lineNumber, l.productId, l.quantity FROM SC_Data.SalesOrderLine l WHERE l.salesOrderId IN ("_open_")"
	If name = "openShipmentLines" Quit "SELECT s.uid, s.salesOrderLineId, s.quantityShipped FROM SC_Data.SalesShipmentLine s WHERE s.salesOrderLineId IN (SELECT l.uid FROM SC_Data.SalesOrderLine l WHERE l.salesOrderId IN ("_open_"))"
	If name = "bom" Quit "SELECT productId, itemId, quantity FROM SC_Data.BOM WHERE isAlternate = 0 AND substituteFor IS NULL"
	If name = "lots" Quit "SELECT uid, productId, quantity, expirationDate FROM SC_Data.ProductInventory WHERE "_ours
	If name = "lotsOfPart" Quit "SELECT uid, productId, quantity, expirationDate FROM SC_Data.ProductInventory WHERE productId = ? AND "_ours
	If name = "shipmentLines" Quit "SELECT supplyShipmentId, productId, quantityShipped FROM SC_Data.SupplyShipmentLine"
	If name = "shipmentLinesOfPart" Quit "SELECT supplyShipmentId, productId, quantityShipped FROM SC_Data.SupplyShipmentLine WHERE productId = ?"
	If name = "shipments" Quit "SELECT uid, supplierId, status, actualShipDate, estimatedTimeOfArrival, requestedTimeOfArrival, committedTimeOfArrival, actualTimeOfArrival FROM SC_Data.SupplyShipment"
	If name = "customers" Quit "SELECT uid, name FROM SC_Data.Customer"
	If name = "products" Quit "SELECT uid, name, type FROM SC_Data.Product"
	If name = "suppliers" Quit "SELECT uid, name FROM SC_Data.Supplier"
	Do ..Unknown(name)
	Quit ""
}

}
