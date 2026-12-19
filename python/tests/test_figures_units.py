"""The board's figures that the plan does not hold, through figures_json, on small hand-made inputs.

The planning date is 11 Dec 2026 and the shelf life 21 days, so the stock
window runs from 11 Dec to 31 Dec and a lot expiring on 1 Jan 2027 is eligible.
"""

import copy
import json

import pytest

import contrast_engine
from contrast_engine import canonical, rules

P = "2026-12-11"


def _lot(lot_id, quantity, expiry, part="PART001"):
    return {"lotId": lot_id, "partId": part, "quantity": quantity, "expiry": expiry}


@pytest.fixture
def stock(blank):
    document = blank(P)
    document["orders"] = [{"orderId": "O1", "customerId": "CUST001", "status": "Open", "placedDate": "2026-12-01",
                           "requestedShipDate": P, "committedShipDate": P}]
    document["orderLines"] = [{"lineId": "O1-10", "orderId": "O1", "lineNumber": 10, "basketId": "PROD001",
                               "quantity": "2"}]
    document["bom"] = [{"basketId": "PROD001", "partId": "PART001", "quantity": "1"}]
    document["lots"] = [
        _lot("LE", "4", "2026-12-10 23:59:00"),            # expired: the day before the planning date
        _lot("LP", "6", "2026-12-11 00:00:00"),            # inside the window: the planning date itself
        _lot("LW", "7", "2026-12-31 23:00:00"),            # inside the window: its last day
        _lot("LB", "9", "2027-01-01 08:00:00"),            # eligible: the boundary day
        _lot("LN", "3", None, part="PART002"),             # no expiry date
        _lot("L0", "0", "2027-02-01 00:00:00"),            # empty, still a lot
    ]
    document["releases"] = [{"releaseId": "REL1", "orderIds": ["O1"]}]
    document["reservations"] = [{"releaseId": "REL1", "orderId": "O1", "lotId": "LB", "quantity": "2"}]
    document["receipts"] = [{"receiptId": "R1", "shipmentId": "S9", "kind": "simulated", "receivedOn": P,
                             "lines": [{"partId": "PART001", "quantity": "5", "expiryDate": "2027-01-15"}]}]
    document["inbound"] = [
        {"shipmentId": "S1", "supplierId": "SUP-1", "status": "Shipped", "shipDate": None,
         "eta": "2026-12-12 10:00:00", "requestedDelivery": None, "committedDelivery": "2026-12-10 00:00:00",
         "lines": [{"partId": "PART001", "quantity": "8"}]},
        {"shipmentId": "S9", "supplierId": "SUP-1", "status": "Shipped", "shipDate": None, "eta": None,
         "requestedDelivery": None, "committedDelivery": None, "lines": [{"partId": "PART001", "quantity": "5"}]},
        {"shipmentId": "S7", "supplierId": "SUP-2", "status": "Delivered", "shipDate": None, "eta": None,
         "requestedDelivery": None, "committedDelivery": None, "lines": [{"partId": "PART001", "quantity": "1"}]},
    ]
    document["deliveries"] = [
        {"shipmentId": "DEL1", "supplierId": "SUP-2", "deliveredAt": "2026-12-03 10:00:00",
         "requestedDelivery": "2026-12-02 00:00:00", "committedDelivery": "2026-12-03 00:00:00"},
        {"shipmentId": "DEL2", "supplierId": "SUP-1", "deliveredAt": "2026-12-11 18:00:00",
         "requestedDelivery": "2026-12-12 00:00:00", "committedDelivery": "2026-12-11 00:00:00"},
        {"shipmentId": "DEL3", "supplierId": "SUP-1", "deliveredAt": "2026-12-12 09:00:00",
         "requestedDelivery": "2026-12-12 00:00:00", "committedDelivery": "2026-12-12 00:00:00"},
        {"shipmentId": "DEL4", "supplierId": "SUP-2", "deliveredAt": "2026-12-01 09:00:00",
         "requestedDelivery": None, "committedDelivery": "2026-12-01 00:00:00"},
    ]
    return document


def _answer(document):
    text = contrast_engine.figures_json(json.dumps(document))
    assert text == canonical.canonical_text(json.loads(text))
    return json.loads(text)


def _figures(document):
    answer = _answer(document)
    assert answer["ok"] is True, answer
    return answer["result"]


def test_the_figures_hold_these_keys_and_never_the_plan(stock):
    figures = _figures(stock)
    assert sorted(figures) == ["engineVersion", "inbound", "inputsHash", "lots", "lotsByBand", "nextLots",
                               "planningDate", "rulesHash", "runOut", "stockWindow", "suppliers"]
    assert (figures["planningDate"], figures["engineVersion"]) == (P, contrast_engine.ENGINE_VERSION)


def test_the_hashes_are_the_plans_for_the_same_input(stock):
    text = json.dumps(stock)
    plan = json.loads(contrast_engine.plan_json(text))["result"]
    figures = json.loads(contrast_engine.figures_json(text))["result"]
    assert (figures["inputsHash"], figures["rulesHash"]) == (plan["inputsHash"], plan["rulesHash"])
    other = copy.deepcopy(stock)
    other["lots"][0]["quantity"] = "5"
    assert _figures(other)["inputsHash"] != figures["inputsHash"]
    other["settings"]["shelfLifeDays"] = 14
    assert _figures(other)["rulesHash"] != figures["rulesHash"]


def test_the_names_of_the_catalogue_change_no_hash(stock):
    named = copy.deepcopy(stock)
    named["catalogue"] = {"parts": {"PART001": "Candy canes"}}
    assert _figures(named) == _figures(stock)


def test_each_lot_with_its_band_and_free_quantity(stock):
    lots = _figures(stock)["lots"]
    assert [(lot["lotId"], lot["band"], lot["quantity"], lot["freeQuantity"]) for lot in lots] == [
        ("L0", "eligible", 0, 0), ("LB", "eligible", 9, 7), ("LE", "expired", 4, 4), ("LN", "no_expiry", 3, 3),
        ("LP", "inside_window", 6, 6), ("LW", "inside_window", 7, 7), ("R1.PART001", "eligible", 5, 5)]
    assert lots[-1] == {"lotId": "R1.PART001", "partId": "PART001", "lotKind": "receipt", "quantity": 5,
                        "freeQuantity": 5, "expiry": "2027-01-15 00:00:00", "band": "eligible", "receiptId": "R1",
                        "simulated": True}
    assert lots[3] == {"lotId": "LN", "partId": "PART002", "lotKind": "supplied", "quantity": 3, "freeQuantity": 3,
                       "expiry": None, "band": "no_expiry", "receiptId": None, "simulated": False}


def test_the_lots_per_band_and_the_window(stock):
    figures = _figures(stock)
    assert figures["lotsByBand"] == {"expired": 1, "insideWindow": 2, "eligible": 3, "noExpiry": 1}
    assert figures["stockWindow"] == {"from": P, "to": "2026-12-31", "boundaryDate": "2027-01-01"}
    stock["settings"]["shelfLifeDays"] = 22
    moved = _figures(stock)
    assert moved["stockWindow"]["boundaryDate"] == "2027-01-02"
    assert moved["lotsByBand"] == {"expired": 1, "insideWindow": 3, "eligible": 2, "noExpiry": 1}


def test_the_units_per_band_agree_with_the_plans_stock(stock):
    figures = _figures(stock)
    plan = json.loads(contrast_engine.plan_json(json.dumps(stock)))["result"]
    units = {name: 0 for name in rules.BANDS}
    for lot in figures["lots"]:
        units[lot["band"]] += lot["quantity"]
    picture = plan["summary"]["stock"]
    assert (units["expired"], units["inside_window"], units["eligible"], units["no_expiry"]) == (
        picture["expired"], picture["insideWindow"], picture["eligible"], picture["noExpiry"])
    assert len(figures["lots"]) == picture["lots"]


def test_the_inbound_records_are_the_undelivered_shipments(stock):
    inbound = _figures(stock)["inbound"]
    # S7 is delivered and S9 is received by R1: only S1 is still expected.
    assert inbound == [{"shipmentId": "S1", "supplierId": "SUP-1", "status": "Shipped", "shipDate": None,
                        "eta": "2026-12-12 10:00:00", "requestedDelivery": None,
                        "committedDelivery": "2026-12-10 00:00:00", "lines": [{"partId": "PART001", "quantity": 8}],
                        "pastCommitted": True, "pastEta": False, "overdue": True}]
    stock["settings"]["overdueBasis"] = "past_eta"
    assert _figures(stock)["inbound"][0]["overdue"] is False


def test_the_supplier_record_counts_whole_deliveries_on_or_before_the_planning_date(stock):
    suppliers = _figures(stock)["suppliers"]
    # DEL3 is after the planning date and DEL4 has no requested date: neither is counted.
    assert suppliers == {
        "all": {"supplierId": None, "delivered": 2, "onTimeRequested": 1, "onTimeCommitted": 2,
                "firstDelivery": "2026-12-03", "lastDelivery": "2026-12-11"},
        "suppliers": [
            {"supplierId": "SUP-1", "delivered": 1, "onTimeRequested": 1, "onTimeCommitted": 1,
             "firstDelivery": "2026-12-11", "lastDelivery": "2026-12-11"},
            {"supplierId": "SUP-2", "delivered": 1, "onTimeRequested": 0, "onTimeCommitted": 1,
             "firstDelivery": "2026-12-03", "lastDelivery": "2026-12-03"}]}


def test_an_input_with_nothing_gives_empty_figures(blank):
    figures = _figures(blank(P))
    assert figures["lots"] == [] and figures["inbound"] == []
    assert figures["lotsByBand"] == {"expired": 0, "insideWindow": 0, "eligible": 0, "noExpiry": 0}
    assert figures["suppliers"] == {"all": {"supplierId": None, "delivered": 0, "onTimeRequested": 0,
                                            "onTimeCommitted": 0, "firstDelivery": None, "lastDelivery": None},
                                    "suppliers": []}


def test_a_breach_the_model_finds_is_a_data_error(stock):
    stock["lots"][0]["quantity"] = "4.5"
    answer = _answer(stock)
    assert answer["ok"] is False and answer["error"]["code"] == "data_error"
    assert answer["error"]["errors"] == [{"code": "fractional_quantity", "table": "lots", "id": "LE",
                                          "field": "quantity", "value": "4.5"}]


def test_a_breach_the_rules_find_is_a_data_error(stock):
    # The same breaches the plan answers with.
    stock["reservations"][0]["quantity"] = "10"
    answer = _answer(stock)
    plan = json.loads(contrast_engine.plan_json(json.dumps(stock)))
    assert answer["ok"] is False and answer["error"] == plan["error"]
    assert [error["code"] for error in answer["error"]["errors"]] == ["over_reserved"]


@pytest.mark.parametrize("text", ["", "{", "[1, 2]", None])
def test_an_input_that_is_not_a_document_is_a_server_error(text):
    answer = json.loads(contrast_engine.figures_json(text))
    assert answer["ok"] is False and answer["error"]["code"] == "server_error"
    assert "errors" not in answer["error"]


def test_the_figures_do_not_depend_on_the_order_of_the_input(stock):
    text = contrast_engine.figures_json(json.dumps(stock))
    reversed_input = copy.deepcopy(stock)
    for value in reversed_input.values():
        if isinstance(value, list):
            value.reverse()
    assert contrast_engine.figures_json(json.dumps(reversed_input)) == text
    assert contrast_engine.figures_json(json.dumps(stock)) == text
