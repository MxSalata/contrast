/// <p><b>In short.</b> What <method>Contrast.Engine.BuildInput</method> reads the product's rows through: one named
/// set of rows per source of the input document. <class>Contrast.Reader.Live</class> reads the live tables;
/// <class>Contrast.Reader.Snapshot</class> reads a Scenario Analysis snapshot of Supply Chain Orchestrator. Both give
/// the same rows for the same data, in the same order, so the document built from either is the same text.</p>
/// <p>The names and their columns, in order:</p>
/// <ul>
/// <li><code>openOrders</code>: uid, customerId, orderStatus, orderPlacedDate, requestedShipDate, committedShipDate
/// of every order whose status is open (<parameter>Contrast.Engine.OPENSTATUSES</parameter>);</li>
/// <li><code>openOrderLines</code>: uid, salesOrderId, lineNumber, productId, quantity of their lines;</li>
/// <li><code>openShipmentLines</code>: uid, salesOrderLineId, quantityShipped of the shipment lines of those lines;</li>
/// <li><code>bom</code>: productId, itemId, quantity of the BOM rows that are neither an alternate nor a
/// substitute;</li>
/// <li><code>lots</code>, and <code>lotsOfPart</code> with a part id: uid, productId, quantity, expirationDate of
/// every lot but the ones Contrast added for its own receipts;</li>
/// <li><code>shipmentLines</code>, and <code>shipmentLinesOfPart</code> with a part id: supplyShipmentId,
/// productId, quantityShipped of the supply shipment lines;</li>
/// <li><code>shipments</code>: uid, supplierId, status, actualShipDate, estimatedTimeOfArrival,
/// requestedTimeOfArrival, committedTimeOfArrival, actualTimeOfArrival of every supply shipment;</li>
/// <li><code>customers</code>: uid, name; <code>products</code>: uid, name, type; <code>suppliers</code>: uid,
/// name.</li>
/// </ul>
/// <p>Values come as SQL gives them in logical mode: NULL as "", an empty string as <code>$Char(0)</code>.</p>
Class Contrast.Reader.Base Extends %RegisteredObject [ Abstract ]
{

/// The names <method>Rows</method> answers, between commas.
Parameter NAMES = ",openOrders,openOrderLines,openShipmentLines,bom,lots,lotsOfPart,shipmentLines,shipmentLinesOfPart,shipments,customers,products,suppliers,";

/// The rows of <var>name</var> (one of <parameter>NAMES</parameter>), with <var>args</var> for the names that take
/// one (the part id of <code>lotsOfPart</code> and <code>shipmentLinesOfPart</code>). The result answers
/// <code>%Next()</code>, <code>%GetData(n)</code> and <code>%SQLCODE</code> as a <class>%SQL.StatementResult</class>
/// does. Throws a <code>server_error</code> status of <class>Contrast.Engine</class> for an unknown name or a statement
/// that fails.
Method Rows(name As %String, args...) As %RegisteredObject [ Abstract ]
{
}

/// How many columns the rows of <var>name</var> have; throws the <code>server_error</code> status of an unknown name.
ClassMethod Columns(name As %String) As %Integer
{
	If name = "openOrders" Quit 6
	If name = "openOrderLines" Quit 5
	If name = "shipments" Quit 8
	If (name = "lots") || (name = "lotsOfPart") Quit 4
	If (name = "customers") || (name = "suppliers") Quit 2
	If (name = "openShipmentLines") || (name = "bom") || (name = "shipmentLines") || (name = "shipmentLinesOfPart") || (name = "products") Quit 3
	Do ..Unknown(name)
	Quit 0
}

/// Throws the <code>server_error</code> status of an unknown name, the same for every reader.
ClassMethod Unknown(name As %String) [ Private ]
{
	Do ##class(Contrast.Log).Write("error", "engine_input_failed", "no rows are named "_$Extract(name, 1, 40))
	$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "unknown rows"))
}

}
