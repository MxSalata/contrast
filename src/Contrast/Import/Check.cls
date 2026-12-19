/// The import check report: every supplied file and every loaded table checked against the snapshot, as one JSON
/// document (checks <code>IC-01</code> to <code>IC-31</code>). Stage <code>data</code> returns it as its detail.
/// <p>Every quantity is read by the engine's quantity reader, so a value this report passes is a value the engine
/// accepts, and the report is written with the engine's canonical JSON. Nothing here writes a row.</p>
Class Contrast.Import.Check [ Abstract ]
{

/// The checksum file, relative to the dataset folder.
Parameter SUMSFILE = "SHA256SUMS";

/// The 17 supplied files in their fixed order: each with its target table in <code>SC_Data</code> and its data rows
/// (the lines of the file less the header).
ClassMethod Files() As %DynamicArray
{
	Quit [
		{"file": "locations.csv", "table": "Location", "rows": 17},
		{"file": "carriers.csv", "table": "Carrier", "rows": 3},
		{"file": "products.csv", "table": "Product", "rows": 24},
		{"file": "customers.csv", "table": "Customer", "rows": 10},
		{"file": "suppliers.csv", "table": "Supplier", "rows": 6},
		{"file": "inventoryThresholds.csv", "table": "InventoryThreshold", "rows": 24},
		{"file": "productInventory.csv", "table": "ProductInventory", "rows": 120},
		{"file": "salesOrders.csv", "table": "SalesOrder", "rows": 3620},
		{"file": "salesOrderLines.csv", "table": "SalesOrderLine", "rows": 7161},
		{"file": "salesShipments.csv", "table": "SalesShipment", "rows": 4204},
		{"file": "salesShipmentLines.csv", "table": "SalesShipmentLine", "rows": 6625},
		{"file": "purchaseOrders.csv", "table": "PurchaseOrder", "rows": 1510},
		{"file": "purchaseOrderLines.csv", "table": "PurchaseOrderLine", "rows": 2974},
		{"file": "supplyShipments.csv", "table": "SupplyShipment", "rows": 1777},
		{"file": "supplyShipmentLines.csv", "table": "SupplyShipmentLine", "rows": 2786},
		{"file": "demandPlan.csv", "table": "DemandPlan", "rows": 38},
		{"file": "BOM.csv", "table": "BOM", "rows": 39}
	]
}

/// Builds the report for <var>mode</var> <code>loaded</code> (this run loaded the files) or <code>existing</code>
/// (it loaded nothing) over the files in <var>folder</var> and the tables as they are. <var>report</var> is the
/// canonical JSON text. An error status only when the report cannot be made at all.
ClassMethod Build(mode As %String, folder As %String, Output report As %String) As %Status
{
	Set report = "", sc = $$$OK
	Try {
		If (mode '= "loaded") && (mode '= "existing") {
			Set sc = $$$ERROR($$$GeneralError, "unknown report mode "_mode)
			Quit
		}
		Set settings = {}
		Do settings.%Set("CONTRAST_PLANNING_DATE", ##class(Contrast.Setup).Setting("CONTRAST_PLANNING_DATE"))
		Do settings.%Set("CONTRAST_SHELF_LIFE_DAYS", ##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_DAYS"))
		Do settings.%Set("CONTRAST_SHELF_LIFE_LAST_DAY", ##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY"))
		Set exists = ..Attributes(.attributeDetail)
		Set loadedAt = $Translate($ZDateTime($ZTimeStamp, 3, 1, 0), " ", "T")_"Z"
		Set report = ..Compute(mode, folder, folder_..#SUMSFILE, ..Files().%ToJSON(), settings.%ToJSON(), exists, attributeDetail, loadedAt)
	} Catch ex {
		Set sc = ex.AsStatus(), report = ""
	}
	Quit sc
}

/// Whether the two custom attributes exist, read through the product's attribute class with no wait.
/// A call that cannot be made counts as missing attributes, with <var>detail</var> saying so.
ClassMethod Attributes(Output detail As %String) As %Boolean
{
	Set detail = "", exists = 0
	Try {
		Set exists = ##class(Contrast.Product.Attributes).Exist(.detail)
	} Catch ex {
		Set exists = 0, detail = "the custom attributes could not be read: "_ex.Name
	}
	Quit +exists
}

/// The files of the dataset in <var>folder</var>, or the one file <var>only</var>, whose SHA-256 over the bytes as
/// shipped differs from its line in the checksum file, comma separated; empty when every one matches. A file that is
/// not in the folder, or has no line in the checksum file, is listed with those words after its name.
/// Throws when the checksum file cannot be read.
ClassMethod Mismatched(folder As %String, only As %String = "") As %String
{
	Set names = $Select(only '= "": [(only)], 1: [])
	If only = "" {
		Set iter = ..Files().%GetIterator()
		While iter.%GetNext(, .row) { Do names.%Push(row.file) }
	}
	Quit ..Differ(folder, folder_..#SUMSFILE, names.%ToJSON())
}

/// <method>Mismatched</method>'s comparison: <var>names</var> is a JSON array of file names.
ClassMethod Differ(folder As %String, sums As %String, names As %String) As %String [ Language = python ]
{
    import hashlib, json, os
    expected = {}
    with open(sums, "r", encoding="utf-8") as f:
        for line in f:
            parts = line.split()
            if len(parts) == 2:
                expected[parts[1]] = parts[0]
    differ = []
    for name in json.loads(names):
        if name not in expected:
            differ.append(name + " (no line in SHA256SUMS)")
            continue
        if not os.path.isfile(folder + name):
            differ.append(name + " (not in the folder)")
            continue
        with open(folder + name, "rb") as f:
            if hashlib.sha256(f.read()).hexdigest() != expected[name]:
                differ.append(name)
    return ", ".join(differ)
}

/// The report itself, as canonical JSON text. <var>files</var> is <method>Files</method> as JSON, <var>settings</var> the
/// two base settings as JSON, <var>exists</var> and <var>attributeDetail</var> the attribute read.
ClassMethod Compute(mode As %String, folder As %String, sums As %String, files As %String, settings As %String, exists As %Boolean, attributeDetail As %String, loadedAt As %String) As %String [ Language = python ]
{
    import csv, datetime, hashlib, io, json, re
    import iris

    engine = iris.cls("Contrast.Engine").Module()
    read_quantity = engine.model.read_quantity
    files = json.loads(files)
    settings = json.loads(settings)

    # The columns each check reads, by table. Every value comes back as text: SQL hands Python a NULL as an empty
    # string and an empty string as a NUL character, so those two are turned back into None and "".
    columns = {
        "Location": ["uid"],
        "Product": ["uid", "type", "productCategory"],
        "ProductInventory": ["uid", "siteLocationId", "productId", "quantity", "expirationDate", "quantityReserved"],
        "SalesOrder": ["uid", "orderStatus", "requestedShipDate", "committedShipDate", "requestedDeliveryDate"],
        "SalesOrderLine": ["uid", "salesOrderId", "lineNumber", "productId", "quantity"],
        "SalesShipment": ["uid", "status", "estimatedTimeOfArrival"],
        "SalesShipmentLine": ["uid", "salesOrderLineId", "productId", "quantityShipped"],
        "SupplyShipment": ["uid", "status", "estimatedTimeOfArrival", "actualTimeOfArrival", "requestedTimeOfArrival",
                           "committedTimeOfArrival"],
        "SupplyShipmentLine": ["uid", "supplyShipmentId", "productId", "quantityShipped"],
        "BOM": ["uid", "productId", "itemId", "parentItemId", "quantity", "isAlternate", "substituteFor"],
    }

    def text(v):
        if v is None or v == "":
            return None
        return "" if v == "\x00" else str(v)

    tables = {}
    for f in files:
        cols = columns.get(f["table"], ["uid"])
        # The lots Contrast added for its own receipts are not the supplied file's rows.
        where = (" WHERE " + iris.cls("Contrast.Handoff.ReceiptMirror").NotOurs("")) if f["table"] == "ProductInventory" else ""
        query = "SELECT " + ", ".join("CAST(%s AS VARCHAR(4000))" % c for c in cols) + \
                " FROM SC_Data." + f["table"] + where + " ORDER BY ID"
        tables[f["table"]] = [dict(zip(cols, (text(v) for v in row))) for row in iris.sql.exec(query)]

    planning = settings["CONTRAST_PLANNING_DATE"]
    window_end = (datetime.date.fromisoformat(planning)
                  + datetime.timedelta(days=int(settings["CONTRAST_SHELF_LIFE_DAYS"]))).isoformat()
    # With too_soon a lot expiring on the last day of the shelf life is inside the window, not eligible.
    too_soon = settings.get("CONTRAST_SHELF_LIFE_LAST_DAY") == "too_soon"
    # The figures of IC-11, IC-22 and IC-31 hold for the default planning date and shelf life only; IC-11's are given for
    # each reading of the last day.
    rules_default = planning == "2026-12-11" and settings["CONTRAST_SHELF_LIFE_DAYS"] == "21"
    checks = []

    def day(v):
        return v[:10] if v else None

    def in_file_order(ids):
        # Examples are given in the order of the files, whatever order the loader stored the rows in.
        return sorted(ids, key=lambda i: position.get(i[0] if isinstance(i, tuple) else i, len(position)))

    # The rows the snapshot's own description names for a check, by the first 8 characters of their ids. They come
    # first in that check's examples when the data holds them, so a reader finds the cited rows first.
    cited = {"IC-08": ["aa0ef143"], "IC-09": ["3a96c0df"], "IC-11": ["e8df585d"], "IC-15": ["7d40f396"],
             "IC-16": ["12879be1", "074e7c7b"], "IC-18": ["a3251b8f"], "IC-22": ["b92202a7"]}

    def cited_first(cid, examples):
        first = []
        for prefix in cited.get(cid, ()):
            for e in examples:
                if e[0].startswith(prefix) and e not in first:
                    first.append(e)
                    break
        return first + [e for e in examples if e not in first]

    def check(cid, severity, always, expected, actual, examples=(), passed=None, snapshot=True, ordered=True):
        # A check that does not pass fails, except that one valued from the snapshot only differs when this run
        # loaded nothing or the rules are not the defaults; a check marked always fails on any data.
        if ordered:
            examples = cited_first(cid, in_file_order(list(examples)))
        if passed is None:
            passed = actual == expected
        if passed:
            result = "passed"
        elif always or (mode == "loaded" and snapshot):
            result = "failed"
        else:
            result = "differs"
        checks.append({"id": cid, "severity": severity, "expected": expected, "actual": actual, "result": result,
                       "examples": [{"id": i, "reason": r} for i, r in list(examples)[:3]]})

    lots = tables["ProductInventory"]
    orders = tables["SalesOrder"]
    lines = tables["SalesOrderLine"]
    sships = tables["SalesShipment"]
    slines = tables["SalesShipmentLine"]
    pships = tables["SupplyShipment"]
    plines = tables["SupplyShipmentLine"]
    bom = tables["BOM"]
    products = tables["Product"]

    # Every quantity, read once by the engine's reader. One that breaks a rule counts as 0 in the sums below and
    # is reported by IC-07.
    readings = []
    reading = {}
    for table, column, rows in (("ProductInventory", "quantity", lots), ("SalesOrderLine", "quantity", lines),
                                ("SalesShipmentLine", "quantityShipped", slines),
                                ("SupplyShipmentLine", "quantityShipped", plines), ("BOM", "quantity", bom)):
        for r in rows:
            rd = read_quantity(r[column])
            reading[(table, r["uid"])] = rd
            readings.append((r["uid"], rd))

    def value(table, r):
        return reading[(table, r["uid"])].value

    def qty(table, r):
        v = value(table, r)
        return v if v is not None else 0

    # The files: checksums over the bytes as shipped, data rows, and the text of the columns read as written.
    with open(sums, "r", encoding="utf-8") as fh:
        expected_sums = {p[1]: p[0] for p in (line.split() for line in fh) if len(p) == 2}
    file_rows = {}
    position = {}
    out_files = []
    matched, mismatched = 0, []
    for f in files:
        name = f["file"]
        if name not in expected_sums:
            raise ValueError("SHA256SUMS has no line for " + name)
        with open(folder + name, "rb") as fh:
            data = fh.read()
        sha = hashlib.sha256(data).hexdigest()
        records = [r for r in csv.reader(io.StringIO(data.decode("utf-8"), newline="")) if r]
        file_rows[name] = records
        for r in records[1:]:
            if r and r[0] not in position:
                position[r[0]] = len(position)
        out_files.append({"file": name, "sha256": sha, "expectedSha256": expected_sums[name],
                          "dataRows": max(len(records) - 1, 0), "tableRows": len(tables[f["table"]])})
        if sha == expected_sums[name]:
            matched += 1
        else:
            mismatched.append(name)

    def column(name, header):
        rows = file_rows[name]
        i = rows[0].index(header)
        return [r[i] if i < len(r) else "" for r in rows[1:]]

    # IC-01 to IC-07: the files are the supplied ones, and the tables are whole and consistent.
    check("IC-01", "error", False, {"matched": 17, "files": 17}, {"matched": matched, "files": len(files)},
          [(n, None) for n in mismatched])
    check("IC-02", "error", False, {f["file"]: f["rows"] for f in files},
          {f["file"]: len(tables[f["table"]]) for f in files},
          [(f["file"], None) for f in files if len(tables[f["table"]]) != f["rows"]])
    dup = []
    for f in files:
        seen = set()
        for r in tables[f["table"]]:
            if r["uid"] in seen:
                dup.append(r["uid"])
            seen.add(r["uid"])
    check("IC-03", "error", True, 0, len(dup), [(i, None) for i in dup])
    bad = [r["uid"] for r in lines if r["uid"] != "%s-%s" % (r["salesOrderId"], r["lineNumber"])]
    check("IC-04", "error", True, 0, len(bad), [(i, None) for i in bad])
    line_by_id = {r["uid"]: r for r in lines}
    bad = [r["uid"] for r in slines if r["salesOrderLineId"] not in line_by_id
           or line_by_id[r["salesOrderLineId"]]["productId"] != r["productId"]]
    check("IC-05", "error", True, 0, len(bad), [(i, None) for i in bad])
    product_ids = {r["uid"] for r in products}
    location_ids = {r["uid"] for r in tables["Location"]}
    pship_ids = {r["uid"] for r in pships}
    bad = [r["uid"] for r in bom if r["productId"] not in product_ids or r["itemId"] not in product_ids]
    bad += [r["uid"] for r in lots if r["productId"] not in product_ids or r["siteLocationId"] not in location_ids]
    bad += [r["uid"] for r in lines if r["productId"] not in product_ids]
    bad += [r["uid"] for r in plines if r["productId"] not in product_ids or r["supplyShipmentId"] not in pship_ids]
    check("IC-06", "error", True, 0, len(bad), [(i, None) for i in bad])
    bad = [(uid, "missing" if rd.code == "missing_quantity" else None) for uid, rd in readings if rd.code is not None]
    check("IC-07", "error", True, 0, len(bad), bad)

    # IC-08 to IC-12: the stock.
    written = column("productInventory.csv", "Quantity")
    decimal = [(uid, None) for uid, v in zip(column("productInventory.csv", "id"), written) if "." in v]
    check("IC-08", "info", False, {"decimal": 91, "whole": 29},
          {"decimal": len(decimal), "whole": len(written) - len(decimal)}, decimal)
    empty = [r["uid"] for r in lots if value("ProductInventory", r) == 0]
    check("IC-09", "info", False, 1, len(empty), [(i, "empty") for i in empty])
    check("IC-10", "error", False, {"lots": 120, "units": 122783, "parts": 16, "locations": 1},
          {"lots": len(lots), "units": sum(qty("ProductInventory", r) for r in lots),
           "parts": len({r["productId"] for r in lots}), "locations": len({r["siteLocationId"] for r in lots})})
    bands = {"expired": [0, 0], "window": [0, 0], "eligible": [0, 0]}
    expired = []
    for r in lots:
        d = day(r["expirationDate"])
        if d is None:
            continue
        band = "expired" if d < planning else ("window" if d < window_end or (too_soon and d == window_end)
                                              else "eligible")
        bands[band][0] += 1
        bands[band][1] += qty("ProductInventory", r)
        if band == "expired":
            expired.append((r["uid"], None))
    check("IC-11", "error", False,
          {"expiredLots": 8, "expiredUnits": 5091, "windowLots": 54, "windowUnits": 64569, "eligibleLots": 58,
           "eligibleUnits": 53123} if too_soon else
          {"expiredLots": 8, "expiredUnits": 5091, "windowLots": 51, "windowUnits": 61189, "eligibleLots": 61,
           "eligibleUnits": 56503},
          {"expiredLots": bands["expired"][0], "expiredUnits": bands["expired"][1], "windowLots": bands["window"][0],
           "windowUnits": bands["window"][1], "eligibleLots": bands["eligible"][0],
           "eligibleUnits": bands["eligible"][1]}, expired, snapshot=rules_default)
    # IC-12's rule, an expiry date-time on every lot, holds on any data; its count of 120 is the snapshot's.
    stamp = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}")
    without = [r["uid"] for r in lots if not (r["expirationDate"] and stamp.fullmatch(r["expirationDate"]))]
    check("IC-12", "error", bool(without), {"withExpiry": 120, "lots": 120},
          {"withExpiry": len(lots) - len(without), "lots": len(lots)}, [(i, "missing") for i in without],
          passed=not without and len(lots) == 120)

    # IC-13 to IC-19: orders and what is left of them. An order line's remaining quantity is its quantity less every
    # shipment line for it, whatever the shipment's status.
    status = {}
    for r in orders:
        status[r["orderStatus"]] = status.get(r["orderStatus"], 0) + 1
    check("IC-13", "error", False, {"closed": 2950, "open": 400, "fullShip": 150, "partialShip": 120},
          {"closed": status.get("Closed", 0), "open": status.get("Open", 0), "fullShip": status.get("FullShip", 0),
           "partialShip": status.get("PartialShip", 0)})
    shipped = {}
    for r in slines:
        shipped[r["salesOrderLineId"]] = shipped.get(r["salesOrderLineId"], 0) + qty("SalesShipmentLine", r)
    lines_of = {}
    for r in lines:
        lines_of.setdefault(r["salesOrderId"], []).append(r)
    remaining = {r["uid"]: qty("SalesOrderLine", r) - shipped.get(r["uid"], 0) for r in lines}
    order_status = {r["uid"]: r["orderStatus"] for r in orders}
    open_orders = [r for r in orders if r["orderStatus"] in ("Open", "PartialShip")
                   and any(remaining[l["uid"]] > 0 for l in lines_of.get(r["uid"], []))]
    open_ids = {r["uid"] for r in open_orders}
    check("IC-14", "error", False, {"total": 504, "open": 400, "partialShip": 104},
          {"total": len(open_orders), "open": sum(1 for r in open_orders if r["orderStatus"] == "Open"),
           "partialShip": sum(1 for r in open_orders if r["orderStatus"] == "PartialShip")})
    nothing_left = [r["uid"] for r in orders if r["orderStatus"] == "PartialShip" and r["uid"] not in open_ids]
    check("IC-15", "warning", False, 16, len(nothing_left), [(i, None) for i in nothing_left])
    nothing_shipped = [r["uid"] for r in orders if r["orderStatus"] == "PartialShip"
                       and sum(shipped.get(l["uid"], 0) for l in lines_of.get(r["uid"], [])) == 0]
    check("IC-16", "warning", False, 34, len(nothing_shipped), [(i, None) for i in nothing_shipped])
    check("IC-17", "error", False, 916,
          sum(max(remaining[l["uid"]], 0) for r in open_orders for l in lines_of.get(r["uid"], [])))
    zero = [r for r in slines if value("SalesShipmentLine", r) == 0]

    def order_status_of(r):
        line = line_by_id.get(r["salesOrderLineId"])
        return order_status.get(line["salesOrderId"]) if line else None

    check("IC-18", "info", False, {"total": 380, "onClosed": 346, "onPartialShip": 34},
          {"total": len(zero), "onClosed": sum(1 for r in zero if order_status_of(r) == "Closed"),
           "onPartialShip": sum(1 for r in zero if order_status_of(r) == "PartialShip")},
          [(r["uid"], "zero") for r in zero])
    not_one = [r["uid"] for r in lines if value("SalesOrderLine", r) != 1]
    check("IC-19", "info", False, 0, len(not_one), [(i, None) for i in not_one])

    # IC-20 to IC-23: shipments. IC-20's set of statuses is checked on any data, its counts against the snapshot.
    other = [r["uid"] for r in sships if r["status"] not in ("Shipped", "Delivered")]
    expected = {"shipped": 270, "delivered": 3934}
    actual = {"shipped": sum(1 for r in sships if r["status"] == "Shipped"),
              "delivered": sum(1 for r in sships if r["status"] == "Delivered")}
    check("IC-20", "error", bool(other), expected, actual, [(i, None) for i in other],
          passed=not other and actual == expected)
    broken = [(r["uid"], None) for r in pships if r["status"] == "Shipped" and r["actualTimeOfArrival"]]
    broken += [(r["uid"], "missing") for r in pships if r["status"] == "Delivered" and not r["actualTimeOfArrival"]]
    expected = {"shipped": 110, "delivered": 1667}
    actual = {"shipped": sum(1 for r in pships if r["status"] == "Shipped"),
              "delivered": sum(1 for r in pships if r["status"] == "Delivered")}
    check("IC-21", "error", False, expected, actual, broken, passed=not broken and actual == expected)
    undelivered = [r for r in pships if r["status"] == "Shipped"]
    past_eta = [r["uid"] for r in undelivered
                if day(r["estimatedTimeOfArrival"]) and day(r["estimatedTimeOfArrival"]) < planning]
    past_committed = [r["uid"] for r in undelivered
                      if day(r["committedTimeOfArrival"]) and day(r["committedTimeOfArrival"]) < planning]
    check("IC-22", "info", False, {"pastEta": 48, "pastCommitted": 22},
          {"pastEta": len(past_eta), "pastCommitted": len(past_committed)}, [(i, None) for i in past_eta],
          snapshot=rules_default)
    delivered = [r for r in pships if r["status"] == "Delivered" and r["actualTimeOfArrival"]]

    def on_time(r, target):
        return bool(r[target]) and day(r["actualTimeOfArrival"]) <= day(r[target])

    check("IC-23", "error", False, {"onTimeRequested": 1381, "onTimeCommitted": 994, "delivered": 1667},
          {"onTimeRequested": sum(1 for r in delivered if on_time(r, "requestedTimeOfArrival")),
           "onTimeCommitted": sum(1 for r in delivered if on_time(r, "committedTimeOfArrival")),
           "delivered": len(delivered)})

    # IC-24 to IC-27: the BOM and the products.
    check("IC-24", "error", False, {"rows": 39, "baskets": 8, "parts": 16},
          {"rows": len(bom), "baskets": len({r["productId"] for r in bom}), "parts": len({r["itemId"] for r in bom})})
    odd = [r["uid"] for r in bom if r["isAlternate"] != "0" or r["substituteFor"] or r["parentItemId"]]
    check("IC-25", "error", True, 0, len(odd), [(i, None) for i in odd])
    with_bom = {r["productId"] for r in bom}
    missing = []
    for r in lines:
        if r["salesOrderId"] in open_ids and remaining[r["uid"]] > 0 and r["productId"] not in with_bom \
                and r["productId"] not in missing:
            missing.append(r["productId"])
    check("IC-26", "error", True, 0, len(missing), [(i, None) for i in missing])
    check("IC-27", "info", False, {"product": 8, "part": 16},
          {"product": sum(1 for r in products if r["type"] == "Product"),
           "part": sum(1 for r in products if r["type"] == "Part")})

    # IC-28: date formats, read in the files, where a date-only value can still be told from a date-time. The figure is
    # the shipment date-times at 09:00:00 (ship date, ETA and delivery date of both shipment files).
    date_time = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}")
    date_only = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}")
    wrong = []
    for header in ("PlacedDate", "RequestShipDate", "RequestedDeliveryDate", "CommittedShipDate",
                   "CommittedDeliveryDate"):
        for uid, v in zip(column("salesOrders.csv", "ID"), column("salesOrders.csv", header)):
            if v and not date_only.fullmatch(v):
                wrong.append(uid)
    for uid, v in zip(column("productInventory.csv", "id"), column("productInventory.csv", "ExpirationDate")):
        if v and not date_time.fullmatch(v):
            wrong.append(uid)
    at_nine = 0
    for name in ("salesShipments.csv", "supplyShipments.csv"):
        ids = column(name, "ID")
        for header in ("ShipDate", "ETA", "DeliveryDate", "RequestedDeliveryDate", "CommittedDeliveryDate"):
            for uid, v in zip(ids, column(name, header)):
                if not v:
                    continue
                if not date_time.fullmatch(v):
                    wrong.append(uid)
                elif header in ("ShipDate", "ETA", "DeliveryDate") and v[11:] == "09:00:00":
                    at_nine += 1
    check("IC-28", "info", False, 17563, at_nine, [(i, None) for i in wrong], passed=not wrong and at_nine == 17563)

    # IC-29 and IC-30: the three product fields we write.
    reserved = [r["uid"] for r in lots if r["quantityReserved"] not in (None, "0")]
    check("IC-29", "warning", False, {"nullOrZero": 120, "lots": 120},
          {"nullOrZero": len(lots) - len(reserved), "lots": len(lots)}, [(i, None) for i in reserved])
    names = ("contrastDecisionRequired", "contrastHumidityAlert")
    if int(exists):
        absent = []
    else:
        absent = [n for n in names if n in str(attributeDetail)] or list(names)
    check("IC-30", "error", True, 2, 2 - len(absent), [(n, None) for n in absent])

    # IC-31: the other oddities, each with its count. Its three examples are the cited rows of row5, row9 and row11
    # (row12's cited row comes first in IC-22's examples), then the first row of each other oddity, in that order.
    category = {r["uid"]: r["productCategory"] for r in products}
    rows = {
        "row4": [r["uid"] for r in lots if category.get(r["productId"]) == "Packaging" and r["expirationDate"]],
        "row5": [r["uid"] for r in lots if day(r["expirationDate"]) and day(r["expirationDate"]) > "2027-01-31"],
        "row9": [r["uid"] for r in orders if day(r["requestedDeliveryDate"]) and day(r["requestedShipDate"])
                 and day(r["requestedDeliveryDate"]) < day(r["requestedShipDate"])],
        "row10": [r["uid"] for r in open_orders if day(r["committedShipDate"]) and day(r["requestedShipDate"])
                  and day(r["committedShipDate"]) < day(r["requestedShipDate"])],
        "row11": [r["uid"] for r in pships if day(r["committedTimeOfArrival"]) and day(r["requestedTimeOfArrival"])
                  and day(r["committedTimeOfArrival"]) < day(r["requestedTimeOfArrival"])],
        "row12": past_eta,
        "row13": [r["uid"] for r in sships if r["status"] == "Shipped" and day(r["estimatedTimeOfArrival"])
                  and day(r["estimatedTimeOfArrival"]) < planning],
        "row16": [uid for uid, v in zip(column("products.csv", "ID"), column("products.csv", "ImageUrl"))
                  if v == "USD"],
    }
    order = ("row4", "row5", "row9", "row10", "row11", "row12", "row13", "row16")
    named = (("row5", "94ea57b8"), ("row9", "a5557b72"), ("row11", "c535e132"))
    examples = []
    for k, prefix in named:
        found = [i for i in in_file_order(rows[k]) if i.startswith(prefix)]
        if found:
            examples.append(found[0])
    for k in order:
        first = in_file_order(rows[k])[:1]
        if first and first[0] not in examples:
            examples.append(first[0])
    check("IC-31", "info", False,
          {"row4": 5, "row5": 8, "row9": 1, "row10": 67, "row11": 999, "row12": 48, "row13": 126, "row16": 24},
          {k: len(rows[k]) for k in order}, [(i, None) for i in examples], snapshot=rules_default, ordered=False)

    report = {"snapshotId": "crunchco-2026-12-11", "mode": mode, "loadedAt": loadedAt, "files": out_files,
              "checks": checks,
              "errors": sum(1 for c in checks if c["severity"] == "error" and c["result"] == "failed"),
              "snapshotMatch": all(c["result"] == "passed" for c in checks)}
    return engine.canonical.canonical_text(report)
}

}
