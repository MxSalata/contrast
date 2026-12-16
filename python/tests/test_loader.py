"""The test loader: the input it builds from the supplied files, checked against the reference answers."""

import json

from contrast_engine import model
from conftest import START_LAST_DAY, build_input, by_key, read_file


def test_orders_are_the_open_and_partial_ship_orders(f3, board):
    counts = {}
    for order in f3["orders"]:
        counts[order["status"]] = counts.get(order["status"], 0) + 1
    assert counts == {
        "Open": by_key(board, "summary.salesOrderStatusCounts.Open"),
        "PartialShip": by_key(board, "summary.salesOrderStatusCounts.PartialShip"),
    }


def test_inbound_and_deliveries(f3, board):
    assert len(f3["inbound"]) == len(by_key(board, "inbound"))
    assert len(f3["deliveries"]) == by_key(board, "suppliers[supplierId=ALL].delivered")
    assert {shipment["shipmentId"] for shipment in f3["inbound"]} == {
        entry["shipment"] for entry in by_key(board, "inbound")}
    assert all(shipment["status"] != "Delivered" for shipment in f3["inbound"])
    assert all(shipment["lines"] for shipment in f3["inbound"])


def test_lots_and_bom_counts(f3, board):
    assert len(f3["lots"]) == 120  # productInventory.csv has 120 data rows
    assert len(f3["bom"]) == 39  # BOM.csv has 39 data rows
    assert by_key(board, "oddities.bomAlternateOrSubstituteRows") == 0


def test_lines_belong_to_the_orders(f3):
    order_ids = {order["orderId"] for order in f3["orders"]}
    line_ids = {line["lineId"] for line in f3["orderLines"]}
    assert f3["orderLines"] and all(line["orderId"] in order_ids for line in f3["orderLines"])
    assert all(type(line["lineNumber"]) is int for line in f3["orderLines"])
    assert f3["shipmentLines"] and all(s["orderLineId"] in line_ids for s in f3["shipmentLines"])
    every_line = {row["ID"] for row in read_file("salesOrderLines.csv") if row["OrderId"] in order_ids}
    assert line_ids == every_line


def test_values_pass_as_the_file_text(f3):
    assert f3["schemaVersion"] == "contrast-engine-input/1"
    assert f3["settings"] == {"planningDate": "2026-12-11", "shelfLifeDays": 21, "priorityRule": "committed_placed_id",
                              "overdueBasis": "past_committed", "timeZone": "America/New_York",
                              "shelfLifeLastDay": START_LAST_DAY}
    assert "catalogue" not in f3
    assert f3["releases"] == [] and f3["reservations"] == [] and f3["receipts"] == []
    first = read_file("productInventory.csv")[0]
    lot = next(lot for lot in f3["lots"] if lot["lotId"] == first["id"])
    assert lot == {"lotId": first["id"], "partId": first["ProductId"], "quantity": first["Quantity"],
                   "expiry": first["ExpirationDate"]}
    assert all(isinstance(lot["quantity"], str) for lot in f3["lots"])


def test_empty_cells_pass_as_null(f3):
    # Undelivered shipments have no delivery date; their ETA and dates are text or null, never "".
    for shipment in f3["inbound"]:
        for field in ("shipDate", "eta", "requestedDelivery", "committedDelivery"):
            assert shipment[field] is None or shipment[field] != ""
    for table in ("orders", "orderLines", "shipmentLines", "bom", "lots", "deliveries"):
        for row in f3[table]:
            assert "" not in row.values(), table


def test_planning_date_is_the_argument(f4, make_input):
    assert f4["settings"]["planningDate"] == "2026-12-14"
    receipts = [{"receiptId": "R1", "shipmentId": None, "kind": "simulated", "receivedOn": "2026-12-14",
                 "lines": [{"partId": "PART001", "quantity": "1", "expiryDate": "2027-01-31"}]}]
    built = make_input("2026-12-14", receipts=receipts)
    assert built["receipts"] == receipts and built["receipts"] is not receipts
    assert build_input()["lots"] == build_input()["lots"]


def test_snapshot_has_no_missing_quantity(f3):
    quantities = [line["quantity"] for line in f3["orderLines"]] + [s["quantity"] for s in f3["shipmentLines"]]
    quantities += [row["quantity"] for row in f3["bom"]] + [lot["quantity"] for lot in f3["lots"]]
    quantities += [line["quantity"] for shipment in f3["inbound"] for line in shipment["lines"]]
    assert None not in quantities
    reading = model.read(json.dumps(f3))
    assert [item for item in reading.errors if item["code"] == "missing_quantity"] == []


def test_f3_passes_the_model(f3, f4):
    for document in (f3, f4):
        reading = model.read(json.dumps(document))
        assert reading.errors == []
        assert reading.catalogue is None
