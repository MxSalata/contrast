"""The rules' check of the data and the notices, through plan_json, on small hand-made inputs."""

import json

import contrast_engine
from contrast_engine import model, rules


def _order(order_id, committed="2026-12-11", placed="2026-12-01", status="Open"):
    return {"orderId": order_id, "customerId": "CUST001", "status": status, "placedDate": placed,
            "requestedShipDate": "2026-12-10", "committedShipDate": committed}


def _line(order_id, number, basket, quantity):
    return {"lineId": order_id + "-" + str(number), "orderId": order_id, "lineNumber": number, "basketId": basket,
            "quantity": quantity}


def _answer(document):
    return json.loads(contrast_engine.plan_json(json.dumps(document)))


def _errors(document):
    answer = _answer(document)
    assert answer["ok"] is False and "result" not in answer
    assert answer["error"]["code"] == "data_error"
    return answer["error"]["errors"]


def _item(code, table, row_id, field, value):
    return {"code": code, "table": table, "id": row_id, "field": field, "value": value}


def _small(blank):
    """One open order of one basket of one part, and one lot that covers it."""
    document = blank()
    document["orders"] = [_order("O1")]
    document["orderLines"] = [_line("O1", 10, "B1", 2)]
    document["bom"] = [{"basketId": "B1", "partId": "P1", "quantity": 1}]
    document["lots"] = [{"lotId": "L1", "partId": "P1", "quantity": "480.00", "expiry": "2027-02-01 10:00:00"}]
    return document


def test_a_clean_input_has_no_breach(blank):
    reading = model.read(json.dumps(_small(blank)))
    assert reading.received is not None
    assert rules.check(reading) == []
    assert _answer(_small(blank))["ok"] is True


def test_missing_dates_on_an_open_order(blank):
    document = _small(blank)
    document["orders"] = [_order("O1", committed=None, placed=None), _order("O2", committed=None, status="Closed")]
    document["orderLines"].append(_line("O2", 10, "B1", 1))
    assert _errors(document) == [
        _item("missing_date", "orders", "O1", "committedShipDate", None),
        _item("missing_date", "orders", "O1", "placedDate", None),
    ]


def test_the_requested_date_is_needed_only_under_its_rule(blank):
    document = _small(blank)
    document["orders"][0]["requestedShipDate"] = None
    assert _answer(document)["ok"] is True
    document["settings"]["priorityRule"] = "requested_placed_id"
    assert _errors(document) == [_item("missing_date", "orders", "O1", "requestedShipDate", None)]


def test_a_basket_with_something_remaining_needs_a_recipe(blank):
    document = _small(blank)
    document["orderLines"].append(_line("O1", 20, "B9", 1))
    document["orderLines"].append(_line("O1", 30, "B8", 1))
    document["shipmentLines"] = [{"shipmentLineId": "S1", "orderLineId": "O1-30", "quantity": 1}]
    assert _errors(document) == [_item("missing_bom", "orderLines", "O1-20", "basketId", "B9")]


def test_a_quantity_is_echoed_as_it_was_written(blank):
    document = _small(blank)
    document["releases"] = [{"releaseId": "rel-1-1", "orderIds": ["O1"]}]
    document["reservations"] = [
        {"releaseId": "rel-1-1", "orderId": "O1", "lotId": "L1", "quantity": 300},
        {"releaseId": "rel-1-1", "orderId": "O2", "lotId": "L1", "quantity": "181"},
    ]
    document["orderLines"][0]["quantity"] = "2.00"
    document["shipmentLines"] = [{"shipmentLineId": "S1", "orderLineId": "O1-10", "quantity": 3}]
    document["bom"].append({"basketId": "B2", "partId": "P1", "quantity": "0.0"})
    assert _errors(document) == [
        _item("over_shipped", "orderLines", "O1-10", "quantity", "2.00"),
        _item("bad_bom_quantity", "bom", "B2/P1", "quantity", "0.0"),
        _item("over_reserved", "lots", "L1", "quantity", "480.00"),
    ]


def test_references_to_rows_the_input_lacks(blank):
    document = _small(blank)
    document["shipmentLines"] = [{"shipmentLineId": "S1", "orderLineId": "O9-10", "quantity": 1}]
    document["reservations"] = [{"releaseId": "rel-1-9", "orderId": "O1", "lotId": "L9", "quantity": 1}]
    assert _errors(document) == [
        _item("unknown_reference", "shipmentLines", "S1", "orderLineId", "O9-10"),
        _item("unknown_reference", "reservations", "rel-1-9/O1/L9", "lotId", "L9"),
        _item("unknown_reference", "reservations", "rel-1-9/O1/L9", "releaseId", "rel-1-9"),
    ]


def test_an_order_named_by_two_releases(blank):
    document = _small(blank)
    document["releases"] = [{"releaseId": "rel-1-1", "orderIds": ["O1", "O1"]},
                            {"releaseId": "rel-1-2", "orderIds": ["O1", "O3"]}]
    assert _errors(document) == [
        _item("duplicate_release", "releases", "rel-1-1", "orderIds", "O1"),
        _item("duplicate_release", "releases", "rel-1-2", "orderIds", "O1"),
    ]


def test_receipt_lines_need_a_date_a_quantity_and_one_line_per_part(blank):
    document = _small(blank)
    document["receipts"] = [
        {"receiptId": "rc-1-1", "shipmentId": None, "kind": "dock", "receivedOn": "2026-12-11",
         "lines": [{"partId": "P1", "quantity": "0", "expiryDate": None}]},
        {"receiptId": "rc-1-2", "shipmentId": None, "kind": "dock", "receivedOn": "2026-12-11",
         "lines": [{"partId": "P2", "quantity": 1, "expiryDate": "2027-02-01"},
                   {"partId": "P2", "quantity": 2, "expiryDate": "2027-02-01"}]},
    ]
    assert _errors(document) == [
        _item("missing_date", "receipts", "rc-1-1", "lines.P1.expiryDate", None),
        _item("bad_receipt_quantity", "receipts", "rc-1-1", "lines.P1.quantity", "0"),
        _item("duplicate_receipt_part", "receipts", "rc-1-2", "lines.P2.partId", "P2"),
    ]


def test_reservations_above_a_receipt_line(blank):
    document = _small(blank)
    document["receipts"] = [{"receiptId": "rc-1-1", "shipmentId": None, "kind": "dock", "receivedOn": "2026-12-11",
                             "lines": [{"partId": "P1", "quantity": "5.0", "expiryDate": "2027-02-01"}]}]
    document["releases"] = [{"releaseId": "rel-1-1", "orderIds": ["O1"]}]
    document["reservations"] = [{"releaseId": "rel-1-1", "orderId": "O1", "lotId": "rc-1-1.P1", "quantity": 6}]
    assert _errors(document) == [_item("over_reserved", "receipts", "rc-1-1", "lines.P1.quantity", "5.0")]


def test_notices_are_sorted_by_code_with_their_first_examples(blank):
    document = _small(blank)
    document["orders"] += [_order("O" + str(n), status="PartialShip") for n in range(10, 35)]
    document["orderLines"] += [_line("O" + str(n), 10, "B1", 0) for n in range(10, 35)]
    document["orders"].append(_order("O5"))
    document["lots"].append({"lotId": "L0", "partId": "P1", "quantity": 0, "expiry": None})
    document["releases"] = [{"releaseId": "rel-1-1", "orderIds": ["O5"]}]
    answer = _answer(document)
    assert answer["ok"] is True
    names = ["O" + str(n) for n in range(10, 35)]
    lines = sorted(name + "-10" for name in names)
    assert answer["result"]["notices"] == [
        {"code": "empty_lot", "count": 1, "examples": ["L0"]},
        {"code": "lot_without_expiry", "count": 1, "examples": ["L0"]},
        {"code": "no_lines", "count": 1, "examples": ["O5"]},
        {"code": "nothing_remaining", "count": 25, "examples": sorted(names)[:20]},
        {"code": "released_order_not_open", "count": 1, "examples": ["rel-1-1"]},
        {"code": "zero_quantity_line", "count": 25, "examples": lines[:20]},
    ]
