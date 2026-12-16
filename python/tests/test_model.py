"""The input model: schema, dates, normalisation."""

import copy
import json

import pytest

import contrast_engine
from contrast_engine import canonical, model
from conftest import by_key


def _answer(document_or_text):
    text = document_or_text if isinstance(document_or_text, str) else json.dumps(document_or_text)
    return json.loads(contrast_engine.plan_json(text))


def _assert_schema_breach(document_or_text):
    answer = _answer(document_or_text)
    assert answer["ok"] is False and "result" not in answer
    assert answer["error"]["code"] == "server_error"
    assert answer["error"]["message"].startswith("SchemaError")


def _order(order_id="O1", **changes):
    order = {"orderId": order_id, "customerId": "CUST001", "status": "Open", "placedDate": "2026-12-07",
             "requestedShipDate": "2026-12-11", "committedShipDate": "2026-12-11"}
    order.update(changes)
    return order


def _lot(lot_id="L1", **changes):
    lot = {"lotId": lot_id, "partId": "PART001", "quantity": "10", "expiry": "2027-01-20 10:00:00"}
    lot.update(changes)
    return lot


SCHEMA_BREACHES = [
    ("a missing table", lambda d: d.pop("receipts")),
    ("an unknown table", lambda d: d.update(extra=[])),
    ("a wrong schema id", lambda d: d.update(schemaVersion="contrast-engine-input/2")),
    ("a setting missing", lambda d: d["settings"].pop("timeZone")),
    ("an unknown setting", lambda d: d["settings"].update(scenario="friday")),
    ("shelf life above 365", lambda d: d["settings"].update(shelfLifeDays=366)),
    ("shelf life below 0", lambda d: d["settings"].update(shelfLifeDays=-1)),
    ("shelf life a string", lambda d: d["settings"].update(shelfLifeDays="21")),
    ("shelf life true", lambda d: d["settings"].update(shelfLifeDays=True)),
    ("an unknown priority rule", lambda d: d["settings"].update(priorityRule="fifo")),
    ("an empty time zone", lambda d: d["settings"].update(timeZone="")),
    ("a date-time as the planning date", lambda d: d["settings"].update(planningDate="2026-12-11 00:00:00")),
    ("a planning date with a Z", lambda d: d["settings"].update(planningDate="2026-12-11Z")),
    ("a null planning date", lambda d: d["settings"].update(planningDate=None)),
    ("an order field missing", lambda d: d["orders"].append({k: v for k, v in _order().items() if k != "status"})),
    ("an unknown order field", lambda d: d["orders"].append(_order(value="1.00"))),
    ("an empty id", lambda d: d["orders"].append(_order(""))),
    ("an id of 201 characters", lambda d: d["orders"].append(_order("x" * 201))),
    ("a number as a date", lambda d: d["orders"].append(_order(placedDate=20261207))),
    ("a quantity true", lambda d: d["lots"].append(_lot(quantity=True))),
    ("a quantity as a list", lambda d: d["lots"].append(_lot(quantity=["1"]))),
    ("a table that is not an array", lambda d: d.update(lots={})),
    ("a line number as a string", lambda d: d["orderLines"].append(
        {"lineId": "OL1", "orderId": "O1", "lineNumber": "10", "basketId": "PROD001", "quantity": "1"})),
    ("a release with no orders", lambda d: d["releases"].append({"releaseId": "rel-1-1", "orderIds": []})),
    ("an unknown receipt kind", lambda d: d["receipts"].append(
        {"receiptId": "R1", "shipmentId": None, "kind": "manual", "receivedOn": "2026-12-11",
         "lines": [{"partId": "PART001", "quantity": "1", "expiryDate": None}]})),
    ("a receipt date-time", lambda d: d["receipts"].append(
        {"receiptId": "R1", "shipmentId": None, "kind": "dock", "receivedOn": "2026-12-11 10:00:00",
         "lines": [{"partId": "PART001", "quantity": "1", "expiryDate": None}]})),
    ("a receipt with no lines", lambda d: d["receipts"].append(
        {"receiptId": "R1", "shipmentId": None, "kind": "dock", "receivedOn": "2026-12-11", "lines": []})),
    ("a catalogue name that is not a string", lambda d: d.update(catalogue={"parts": {"PART001": 1}})),
    ("an unknown catalogue list", lambda d: d.update(catalogue={"locations": {}})),
    ("a delivery with no supplier", lambda d: d["deliveries"].append(
        {"shipmentId": "SH1", "supplierId": None, "deliveredAt": None, "requestedDelivery": None,
         "committedDelivery": None})),
]


@pytest.mark.parametrize("name, change", SCHEMA_BREACHES, ids=[name for name, _ in SCHEMA_BREACHES])
def test_schema_breach_is_server_error(blank, name, change):
    document = blank()
    change(document)
    _assert_schema_breach(document)
    with pytest.raises(model.SchemaError):
        model.read(json.dumps(document))


def test_input_not_an_object_is_server_error():
    for text in ("[]", "null", '"x"', "1"):
        _assert_schema_breach(text)


def test_catalogue_is_allowed_and_kept_apart(blank):
    document = blank()
    document["catalogue"] = {"parts": {"PART001": "Flour"}, "customers": {}}
    reading = model.read(json.dumps(document))
    assert reading.errors == []
    assert reading.catalogue == {"parts": {"PART001": "Flour"}, "customers": {}}
    assert "catalogue" not in reading.document


@pytest.mark.parametrize(
    "value, read",
    [
        ("2026-12-11", "2026-12-11 00:00:00"),
        ("2026-12-11 09:00:00", "2026-12-11 09:00:00"),
        ("2026-12-11T09:00:00", "2026-12-11 09:00:00"),
        ("2026-12-11T00:00:00Z", "2026-12-11 00:00:00"),
        ("2026-12-11 09:00:00.5", "2026-12-11 09:00:00"),
        ("2026-12-11 23:59:59.123456789Z", "2026-12-11 23:59:59"),
        ("2028-02-29 00:00:00", "2028-02-29 00:00:00"),
        (None, None),
    ],
)
def test_date_grammar_accepts(blank, value, read):
    document = blank()
    document["lots"] = [_lot(expiry=value)]
    document["orders"] = [_order(placedDate=value)]
    reading = model.read(json.dumps(document))
    assert reading.errors == []
    assert reading.document["lots"][0]["expiry"] == read
    assert reading.document["orders"][0]["placedDate"] == (None if read is None else read[:10])


@pytest.mark.parametrize(
    "value",
    ["2026-12-11 9:00", "2026-12-11T09:00", "2026-12-11Z", "2026-02-30", "2027-02-29 10:00:00", "2026-12-11 24:00:00",
     "2026-12-11 23:60:00", "2026-12-11 23:59:60", "0000-01-01", "2026-12-11 09:00:00.1234567890", "2026-12-11 ",
     " 2026-12-11", "2026/12/11", "11-12-2026", "", "2026-12-11T09:00:00+00:00", "2026-12-11 09:00:00 Z"],
)
def test_date_grammar_refuses(blank, value):
    document = blank()
    document["lots"] = [_lot(expiry=value)]
    reading = model.read(json.dumps(document))
    assert reading.errors == [
        {"code": "invalid_date", "table": "lots", "id": "L1", "field": "expiry", "value": value}
    ]


def test_planning_date_not_a_real_date(blank):
    document = blank("2026-02-30")
    answer = _answer(document)
    assert answer["ok"] is False and "result" not in answer
    assert answer["error"]["code"] == "data_error"
    assert answer["error"]["errors"] == [
        {"code": "invalid_date", "table": "settings", "id": None, "field": "planningDate", "value": "2026-02-30"}
    ]


def test_planning_date_read_as_it_stands(blank):
    reading = model.read(json.dumps(blank("2026-12-14")))
    assert reading.errors == []
    assert reading.document["settings"]["planningDate"] == "2026-12-14"


def _scrambled(blank):
    document = blank()
    document["orders"] = [_order("O2"), _order("O1")]
    document["orderLines"] = [
        {"lineId": "OL2", "orderId": "O2", "lineNumber": 10, "basketId": "PROD001", "quantity": "1"},
        {"lineId": "OL1", "orderId": "O1", "lineNumber": 10, "basketId": "PROD002", "quantity": "1"},
    ]
    document["shipmentLines"] = [
        {"shipmentLineId": "S2", "orderLineId": "OL1", "quantity": "0"},
        {"shipmentLineId": "S1", "orderLineId": "OL2", "quantity": "1"},
    ]
    document["bom"] = [
        {"basketId": "PROD002", "partId": "PART001", "quantity": "2"},
        {"basketId": "PROD001", "partId": "PART003", "quantity": "1"},
        {"basketId": "PROD001", "partId": "PART001", "quantity": "1"},
    ]
    document["lots"] = [_lot("L3"), _lot("L1"), _lot("L2")]
    shipment = {"supplierId": "SUP-0001", "status": "Shipped", "shipDate": None, "eta": None,
                "requestedDelivery": None, "committedDelivery": None}
    document["inbound"] = [
        dict(shipment, shipmentId="SH2", lines=[{"partId": "PART002", "quantity": "5"},
                                                {"partId": "PART001", "quantity": "9"},
                                                {"partId": "PART001", "quantity": "10"}]),
        dict(shipment, shipmentId="SH1", lines=[]),
    ]
    delivery = {"supplierId": "SUP-0001", "deliveredAt": None, "requestedDelivery": None, "committedDelivery": None}
    document["deliveries"] = [dict(delivery, shipmentId="SH4"), dict(delivery, shipmentId="SH3")]
    document["releases"] = [{"releaseId": "rel-1-2", "orderIds": ["O2", "O1"]}, {"releaseId": "rel-1-1", "orderIds": ["O3"]}]
    document["reservations"] = [
        {"releaseId": "rel-1-2", "orderId": "O1", "lotId": "L2", "quantity": "1"},
        {"releaseId": "rel-1-1", "orderId": "O3", "lotId": "L1", "quantity": "1"},
        {"releaseId": "rel-1-2", "orderId": "O1", "lotId": "L1", "quantity": "1"},
    ]
    document["receipts"] = [
        {"receiptId": "R2", "shipmentId": None, "kind": "dock", "receivedOn": "2026-12-11",
         "lines": [{"partId": "PART002", "quantity": "1", "expiryDate": None},
                   {"partId": "PART001", "quantity": "1", "expiryDate": "2027-01-01"}]},
        {"receiptId": "R1", "shipmentId": None, "kind": "dock", "receivedOn": "2026-12-11",
         "lines": [{"partId": "PART001", "quantity": "1", "expiryDate": None}]},
    ]
    return document


def test_normalisation_sort_keys(blank):
    reading = model.read(json.dumps(_scrambled(blank)))
    assert reading.errors == []
    doc = reading.document
    assert [o["orderId"] for o in doc["orders"]] == ["O1", "O2"]
    assert [line["lineId"] for line in doc["orderLines"]] == ["OL1", "OL2"]
    assert [s["shipmentLineId"] for s in doc["shipmentLines"]] == ["S1", "S2"]
    assert [(b["basketId"], b["partId"]) for b in doc["bom"]] == [
        ("PROD001", "PART001"), ("PROD001", "PART003"), ("PROD002", "PART001")]
    assert [lot["lotId"] for lot in doc["lots"]] == ["L1", "L2", "L3"]
    assert [s["shipmentId"] for s in doc["inbound"]] == ["SH1", "SH2"]
    assert [(line["partId"], line["quantity"]) for line in doc["inbound"][1]["lines"]] == [
        ("PART001", 9), ("PART001", 10), ("PART002", 5)]
    assert [d["shipmentId"] for d in doc["deliveries"]] == ["SH3", "SH4"]
    assert [r["releaseId"] for r in doc["releases"]] == ["rel-1-1", "rel-1-2"]
    assert doc["releases"][1]["orderIds"] == ["O1", "O2"]
    assert [(r["releaseId"], r["orderId"], r["lotId"]) for r in doc["reservations"]] == [
        ("rel-1-1", "O3", "L1"), ("rel-1-2", "O1", "L1"), ("rel-1-2", "O1", "L2")]
    assert [r["receiptId"] for r in doc["receipts"]] == ["R1", "R2"]
    assert [line["partId"] for line in doc["receipts"][1]["lines"]] == ["PART001", "PART002"]
    assert doc["receipts"][1]["lines"][0]["expiryDate"] == "2027-01-01"


def _reverse_every_array(document):
    document = copy.deepcopy(document)
    for table, rows in document.items():
        if isinstance(rows, list):
            rows.reverse()
            for row in rows:
                for value in row.values():
                    if isinstance(value, list):
                        value.reverse()
    return document


def test_reversed_arrays_normalise_to_the_same_bytes(blank, f3):
    for document in (_scrambled(blank), f3):
        forward = model.read(json.dumps(document))
        backward = model.read(json.dumps(_reverse_every_array(document)))
        assert forward.errors == [] and backward.errors == []
        assert canonical.canonical(forward.document) == canonical.canonical(backward.document)
        assert canonical.inputs_hash(forward.document) == canonical.inputs_hash(backward.document)


def test_permuted_keys_normalise_to_the_same_bytes(blank):
    document = _scrambled(blank)
    text = json.dumps(document, sort_keys=True)
    reverse = json.dumps(json.loads(text, object_pairs_hook=lambda pairs: dict(reversed(pairs))))
    assert text != reverse
    assert canonical.canonical(model.read(text).document) == canonical.canonical(model.read(reverse).document)


def test_f3_lot_quantities_against_the_reference(f3, board):
    decimal_style = [lot for lot in f3["lots"] if "." in lot["quantity"]]
    assert len(decimal_style) == by_key(board, "oddities.inventoryQtyWrittenWithDecimal")
    reading = model.read(json.dumps(f3))
    assert reading.errors == []
    assert sum(lot["quantity"] for lot in reading.document["lots"]) == by_key(board, "summary.stock.onHand")
    zero = [lot["lotId"] for lot in reading.document["lots"] if lot["quantity"] == 0]
    assert len(zero) == by_key(board, "oddities.inventoryZeroQtyLots.count")
    assert set(by_key(board, "oddities.inventoryZeroQtyLots.example")) <= set(zero)


# An object holding one key twice, anywhere in the document, is not JSON for the engine.

def _with_key_twice(blank, where):
    text = json.dumps(blank())
    if where == "top":
        return text[:-1] + ', "orders": []}'
    if where == "settings":
        assert text.count('"settings": {') == 1
        return text.replace('"settings": {', '"settings": {"timeZone": "UTC", ', 1)
    document = blank()
    document["lots"] = [_lot()]
    text = json.dumps(document)
    assert text.count('"lotId": "L1"') == 1
    return text.replace('"lotId": "L1"', '"lotId": "L1", "lotId": "L2"', 1)


@pytest.mark.parametrize("where", ["top", "settings", "a lot"])
def test_key_twice_is_not_json(blank, where):
    text = _with_key_twice(blank, where)
    with pytest.raises(model.InputNotJSON):
        model.parse(text)
    answer = _answer(text)
    assert answer["ok"] is False and "result" not in answer
    assert answer["error"]["code"] == "server_error"
    assert answer["error"]["message"].startswith("InputNotJSON")


def test_key_twice_in_a_nested_line(blank):
    document = blank()
    document["receipts"] = [{"receiptId": "R1", "shipmentId": None, "kind": "dock", "receivedOn": "2026-12-11",
                             "lines": [{"partId": "PART001", "quantity": "1", "expiryDate": None}]}]
    text = json.dumps(document).replace('"partId": "PART001"', '"partId": "PART001", "partId": "PART002"', 1)
    answer = _answer(text)
    assert answer["error"]["code"] == "server_error"
    assert answer["error"]["message"].startswith("InputNotJSON")


@pytest.mark.parametrize("depth", [10000, 100000])
@pytest.mark.parametrize("opening, closing", [("[", "]"), ('{"a":', "}")])
def test_deep_nesting_is_server_error(blank, depth, opening, closing):
    deep = opening * depth + "1" + closing * depth
    texts = [deep, json.dumps(blank())[:-1] + ', "catalogue": ' + deep + "}"]
    for text in texts:
        out = contrast_engine.plan_json(text)
        assert isinstance(out, str)
        answer = json.loads(out)
        assert answer["ok"] is False and "result" not in answer
        assert answer["error"]["code"] == "server_error"
