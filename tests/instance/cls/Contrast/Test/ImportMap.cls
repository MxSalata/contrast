/// The column map of the 17 files: every header we map names a column that exists on the instance, and after the load
/// that column holds exactly as many values as the file has non-empty cells in that header. So an empty cell is NULL
/// in the table, and no mapped value is lost.
Class Contrast.Test.ImportMap Extends %UnitTest.TestCase
{

/// Each mapped file with its table and "header=column" pairs, as the import's column map gives them.
ClassMethod Map() As %DynamicArray
{
	Quit [
		{"file": "locations.csv", "table": "Location", "map": ["ID=uid", "Name=name", "Coordinates=coordinates"]},
		{"file": "carriers.csv", "table": "Carrier", "map": ["ID=uid"]},
		{"file": "products.csv", "table": "Product", "map": ["ID=uid", "Name=name", "Type=type", "Brand=productBrand", "Category=productCategory"]},
		{"file": "customers.csv", "table": "Customer", "map": ["ID=uid", "Name=name"]},
		{"file": "suppliers.csv", "table": "Supplier", "map": ["ID=uid", "Name=name", "Type=type", "Status=status", "PrimaryLocation=primaryLocationId"]},
		{"file": "inventoryThresholds.csv", "table": "InventoryThreshold", "map": ["id=uid"]},
		{"file": "productInventory.csv", "table": "ProductInventory", "map": ["id=uid", "LocationId=siteLocationId", "ProductId=productId", "Quantity=quantity", "UoM=quantityUom", "ExpirationDate=expirationDate"]},
		{"file": "salesOrders.csv", "table": "SalesOrder", "map": ["ID=uid", "Status=orderStatus", "PlacedDate=orderPlacedDate", "ShipTo=shipToLocationId", "ValueCurrency=orderCurrency", "RequestShipDate=requestedShipDate", "CustomerId=customerId", "CommittedShipDate=committedShipDate"]},
		{"file": "salesOrderLines.csv", "table": "SalesOrderLine", "map": ["ID=uid", "OrderId=salesOrderId", "lineNumber=lineNumber", "ProductId=productId", "Quantity=quantity"]},
		{"file": "salesShipments.csv", "table": "SalesShipment", "map": ["ID=uid", "Status=status"]},
		{"file": "salesShipmentLines.csv", "table": "SalesShipmentLine", "map": ["ID=uid", "OrderLineId=salesOrderLineId", "ProductId=productId", "Quantity=quantityShipped"]},
		{"file": "purchaseOrders.csv", "table": "PurchaseOrder", "map": ["ID=uid"]},
		{"file": "purchaseOrderLines.csv", "table": "PurchaseOrderLine", "map": ["ID=uid"]},
		{"file": "supplyShipments.csv", "table": "SupplyShipment", "map": ["ID=uid", "OriginId=originLocationId", "ShipDate=actualShipDate", "ETA=estimatedTimeOfArrival", "DeliveryDate=actualTimeOfArrival", "RequestedDeliveryDate=requestedTimeOfArrival", "CommittedDeliveryDate=committedTimeOfArrival", "SupplierId=supplierId", "Status=status"]},
		{"file": "supplyShipmentLines.csv", "table": "SupplyShipmentLine", "map": ["ID=uid", "ShipmentId=supplyShipmentId", "ProductId=productId", "Quantity=quantityShipped"]},
		{"file": "demandPlan.csv", "table": "DemandPlan", "map": ["ID=uid", "PeriodLength=timeFrameDays"]},
		{"file": "BOM.csv", "table": "BOM", "map": ["bomid=uid", "ProductId=productId", "ItemId=itemId", "Parent Item Id=parentItemId", "Quantity=quantity", "Unit of Measure=unitOfMeasure", "Is Alternate=isAlternate", "SubstituteFor=substituteFor"]}
	]
}

/// Every mapped column exists on the instance, and its non-null count equals the file's count of non-empty values.
Method TestMap()
{
	Set folder = ##class(Contrast.Stage.Data).Folder()
	Set files = ..Map().%GetIterator()
	While files.%GetNext(, .entry) {
		Set pairs = entry.map.%GetIterator()
		While pairs.%GetNext(, .pair) {
			Set header = $Piece(pair, "=", 1), column = $Piece(pair, "=", 2), where = entry.file_" "_header_" to "_entry.table_"."_column
			Set exists = ##class(%Dictionary.CompiledProperty).%ExistsId("SC.Data."_entry.table_"||"_column)
			If '$$$AssertTrue(exists, where_": the column exists") Continue
			Set inFile = ..NonEmpty(folder_entry.file, header)
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT("_column_") FROM SC_Data."_entry.table)
			Set inTable = $Select(rs.%Next(): +rs.%GetData(1), 1: "")
			Do $$$AssertEquals(inTable, inFile, where_": "_inFile_" values")
		}
	}
}

/// The number of non-empty cells under <var>header</var> in the CSV file at <var>path</var>; -1 when the file has no
/// such header.
ClassMethod NonEmpty(path As %String, header As %String) As %Integer [ Language = python ]
{
    import csv
    with open(path, "r", encoding="utf-8", newline="") as f:
        rows = [r for r in csv.reader(f) if r]
    if header not in rows[0]:
        return -1
    i = rows[0].index(header)
    return sum(1 for r in rows[1:] if i < len(r) and r[i] != "")
}

}
