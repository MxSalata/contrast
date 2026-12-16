"""The next lot to expire through next_lots_json, on a small hand-made input.

PART004 has six supplied lots, first to expire first: LX expired on
30 Nov, LS expires on 20 Dec (too soon for a boundary of 1 Jan), LB expires on
the boundary day itself, L0 is empty, LR has all of its 3 units reserved and
LF expires in March. One open order is released with that reservation, and
one more order is ready and waiting in the queue: the answer works on free
quantities at the start, so the queue never changes it.
"""

import ast
import copy
import json
import pathlib

import pytest

import contrast_engine
from contrast_engine import canonical

P = "2026-12-11"
ENGINE_DIR = pathlib.Path(contrast_engine.__file__).resolve().parent


def _lot(lot_id, quantity, expiry, part="PART004"):
    return {"lotId": lot_id, "partId": part, "quantity": quantity, "expiry": expiry}


def _order(order_id, committed):
    return {"orderId": order_id, "customerId": "CUST001", "status": "Open", "placedDate": "2026-12-01",
            "requestedShipDate": committed, "committedShipDate": committed}


@pytest.fixture
def world(blank):
    document = blank(P)
    document["orders"] = [_order("O1", "2026-12-10"), _order("O2", "2026-12-11")]
    document["orderLines"] = [{"lineId": order["orderId"] + "-10", "orderId": order["orderId"], "lineNumber": 10,
                               "basketId": "PROD004", "quantity": "1"} for order in document["orders"]]
    document["bom"] = [{"basketId": "PROD004", "partId": "PART004", "quantity": "3"},
                       {"basketId": "PROD009", "partId": "PART009", "quantity": "1"}]
    document["lots"] = [_lot("LF", "20", "2027-03-01 10:00:00"), _lot("LB", "4", "2027-01-01 11:05:00"),
                        _lot("LX", "9", "2026-11-30 13:01:00"), _lot("LS", "6", "2026-12-20 08:00:00"),
                        _lot("L0", "0", "2027-01-20 10:00:00"), _lot("LR", "3", "2027-01-10 10:00:00")]
    document["releases"] = [{"releaseId": "R1", "orderIds": ["O1"]}]
    document["reservations"] = [{"releaseId": "R1", "orderId": "O1", "lotId": "LR", "quantity": "3"}]
    return document


def _request(part="PART004", quantity=4, ship_date=None):
    return json.dumps({"partId": part, "quantity": quantity, "shipDate": ship_date})


def _answer(document, request):
    text = contrast_engine.next_lots_json(json.dumps(document), request)
    assert text == canonical.canonical_text(json.loads(text))
    return json.loads(text)


def _result(document, request=None):
    answer = _answer(document, _request() if request is None else request)
    assert answer["ok"] is True, answer
    return answer["result"]


def _statuses(result):
    return [(view["lotId"], view["status"]) for view in result["candidates"] + result["skipped"]]


@pytest.mark.parametrize("text, start", [
    (_request(part=""), "partId must be a non-empty string"),
    (_request(part=4), "partId must be a non-empty string"),
    (_request(quantity=0), "quantity must be an integer of 1 or more"),
    (_request(quantity=-2), "quantity must be an integer of 1 or more"),
    (_request(quantity="4"), "quantity must be an integer of 1 or more"),
    (_request(quantity=True), "quantity must be an integer of 1 or more"),
    ('{"partId": "PART004", "quantity": 4.0, "shipDate": null}', "quantity must be an integer of 1 or more"),
    ('{"partId": "PART004", "quantity": 4e0, "shipDate": null}', "quantity must be an integer of 1 or more"),
    (_request(ship_date="2026-02-30"), "shipDate must be null or a calendar date"),
    (_request(ship_date="20261211"), "shipDate must be null or a calendar date"),
    (_request(ship_date="2026-12-11 10:00:00"), "shipDate must be null or a calendar date"),
    (_request(ship_date=20261211), "shipDate must be null or a calendar date"),
    ("not json", "request is not JSON"),
    ('{"partId": "PART004", "partId": "PART001", "quantity": 4, "shipDate": null}', "request is not JSON"),
    ("[1]", "request must be a JSON object"),
    (None, "request must be JSON text"),
])
def test_each_malformed_request_field_is_a_bad_request_naming_the_field(world, text, start):
    answer = _answer(world, text)
    assert answer["ok"] is False and answer["error"]["code"] == "bad_request", answer
    assert answer["error"]["message"].startswith(start), answer
    # The request is checked before the input is read.
    assert _answer({"not": "an input"}, text)["error"]["code"] == "bad_request"


@pytest.mark.parametrize("request_object", [
    {"partId": "PART004", "quantity": 4},
    {"partId": "PART004", "shipDate": None},
    {"quantity": 4, "shipDate": None},
    {"partId": "PART004", "quantity": 4, "shipDate": None, "scenario": "friday"},
])
def test_a_request_with_a_key_too_many_or_too_few_is_a_bad_request(world, request_object):
    assert _answer(world, json.dumps(request_object)) == {"ok": False, "error": {
        "code": "bad_request", "message": "request must hold exactly the keys partId, quantity and shipDate"}}


def test_a_part_the_input_lacks_is_not_found(world):
    assert _answer(world, _request(part="PART099")) == {
        "ok": False, "error": {"code": "not_found", "message": "part PART099 is not in the input"}}
    # A part named only by a BOM row is in the input: it has no lot, so nothing is free.
    result = _result(world, _request(part="PART009"))
    assert (result["result"], result["lot"], result["candidates"], result["skipped"]) == ("none_free", None, [], [])


def test_a_data_error_comes_before_an_unknown_part(world):
    world["reservations"][0]["lotId"] = "NOPE"
    answer = _answer(world, _request(part="PART099"))
    assert answer["ok"] is False and answer["error"]["code"] == "data_error", answer
    assert [(item["code"], item["table"]) for item in answer["error"]["errors"]] == [
        ("unknown_reference", "reservations")]
    assert _answer({"not": "an input"}, _request())["error"]["code"] == "server_error"


def test_a_null_ship_date_plans_for_the_planning_date(world):
    result = _result(world)
    assert sorted(result) == ["boundary", "candidates", "freeEligibleUnits", "lot", "partId", "picks",
                              "planningDate", "quantity", "result", "shipDateForPlanning", "shortfall", "skipped"]
    assert (result["partId"], result["quantity"], result["planningDate"], result["shipDateForPlanning"],
            result["boundary"]) == ("PART004", 4, P, P, "2027-01-01")
    # The lot expiring on the boundary day counts: the last day counts.
    assert (result["result"], result["shortfall"], result["freeEligibleUnits"]) == ("covered", 0, 24)
    assert result["lot"] == {"lotId": "LB", "partId": "PART004", "expiry": "2027-01-01 11:05:00", "quantity": 4,
                             "freeQuantity": 4, "lotKind": "supplied", "simulated": False, "status": "picked",
                             "pickedQuantity": 4}
    assert result["picks"] == [{"partId": "PART004", "lotId": "LB", "quantity": 4, "expiry": "2027-01-01 11:05:00",
                                "lotKind": "supplied"}]
    assert _statuses(result) == [("LB", "picked"), ("LF", "candidate"), ("LX", "expired"),
                                 ("LS", "shelf_life_too_short"), ("LR", "fully_reserved"), ("L0", "empty")]
    # Five units take all of LB and one of LF.
    five = _result(world, _request(quantity=5))
    assert [(pick["lotId"], pick["quantity"]) for pick in five["picks"]] == [("LB", 4), ("LF", 1)]
    assert [(view["status"], view["pickedQuantity"]) for view in five["candidates"]] == [("picked", 4), ("picked", 1)]


def test_a_ship_date_before_the_planning_date_is_raised_to_it(world):
    result = _result(world, _request(ship_date="2026-12-01"))
    assert (result["shipDateForPlanning"], result["boundary"]) == (P, "2027-01-01")
    assert result == _result(world)
    later = _result(world, _request(ship_date="2026-12-12"))
    assert (later["shipDateForPlanning"], later["boundary"]) == ("2026-12-12", "2027-01-02")
    # The day after LB's boundary day it lasts too short, and LF serves.
    assert ("LB", "shelf_life_too_short") in _statuses(later)
    assert [(pick["lotId"], pick["quantity"]) for pick in later["picks"]] == [("LF", 4)]


def test_a_lot_with_no_expiry_is_last_in_skipped(world):
    world["lots"] += [_lot("LN2", "5", None), _lot("LN1", "5", None)]
    skipped = _result(world)["skipped"]
    assert [(view["lotId"], view["status"], view["expiry"]) for view in skipped[-2:]] == [
        ("LN1", "no_expiry", None), ("LN2", "no_expiry", None)]
    assert [view["lotId"] for view in skipped] == ["LX", "LS", "LR", "L0", "LN1", "LN2"]


def test_a_receipt_lot_is_a_candidate_with_its_kind(world):
    world["receipts"] = [{"receiptId": "RC1", "shipmentId": None, "kind": "simulated", "receivedOn": "2026-12-10",
                          "lines": [{"partId": "PART004", "quantity": "7", "expiryDate": "2027-02-01"}]}]
    result = _result(world, _request(quantity=6))
    receipt = next(view for view in result["candidates"] if view["lotId"] == "RC1.PART004")
    assert receipt == {"lotId": "RC1.PART004", "partId": "PART004", "expiry": "2027-02-01 00:00:00", "quantity": 7,
                       "freeQuantity": 7, "lotKind": "receipt", "simulated": True, "status": "picked",
                       "pickedQuantity": 2}
    assert [(pick["lotId"], pick["lotKind"]) for pick in result["picks"]] == [("LB", "supplied"),
                                                                             ("RC1.PART004", "receipt")]
    assert result["freeEligibleUnits"] == 31


def test_a_lot_with_every_unit_reserved_is_fully_reserved(world):
    view = next(view for view in _result(world)["skipped"] if view["lotId"] == "LR")
    assert view == {"lotId": "LR", "partId": "PART004", "expiry": "2027-01-10 10:00:00", "quantity": 3,
                    "freeQuantity": 0, "lotKind": "supplied", "simulated": False, "status": "fully_reserved",
                    "pickedQuantity": None}
    # One unit freed: the lot is a candidate with that one unit.
    world["lots"][5]["quantity"] = "4"
    candidates = _result(world)["candidates"]
    assert [(view["lotId"], view["freeQuantity"]) for view in candidates] == [("LB", 4), ("LR", 1), ("LF", 20)]


def test_picks_are_empty_unless_the_quantity_is_covered(world):
    short = _result(world, _request(quantity=25))
    assert (short["result"], short["shortfall"], short["freeEligibleUnits"], short["picks"]) == (
        "not_enough", 1, 24, [])
    assert [(view["lotId"], view["status"], view["pickedQuantity"]) for view in short["candidates"]] == [
        ("LB", "candidate", None), ("LF", "candidate", None)]
    assert short["lot"]["lotId"] == "LB" and short["lot"]["status"] == "candidate"
    exact = _result(world, _request(quantity=24))
    assert (exact["result"], exact["shortfall"]) == ("covered", 0)
    assert [(pick["lotId"], pick["quantity"]) for pick in exact["picks"]] == [("LB", 4), ("LF", 20)]
    none = _result(world, _request(ship_date="2027-03-01"))
    assert (none["result"], none["shortfall"], none["freeEligibleUnits"], none["lot"], none["picks"]) == (
        "none_free", 4, 0, None, [])


def test_the_answer_never_names_taken_by_earlier_orders(world):
    # O2 is ready and its plan takes LB, but the lot answer is the free quantity at the start.
    plan = json.loads(contrast_engine.plan_json(json.dumps(world)))["result"]
    order = next(order for order in plan["orders"] if order["orderId"] == "O2")
    assert order["state"] == "ready" and [pick["lotId"] for pick in order["picks"]] == ["LB"]
    result = _result(world)
    assert result["lot"]["lotId"] == "LB" and result["lot"]["freeQuantity"] == 4
    text = contrast_engine.next_lots_json(json.dumps(world), _request(quantity=30))
    assert "taken_by_earlier_orders" not in text
    # The lot function passes on the reading of the boundary day it was given, and examine is its only test of a lot.
    tree = ast.parse((ENGINE_DIR / "lots.py").read_text(encoding="utf-8"))
    function = next(node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name == "next_lots")
    calls = [node for node in ast.walk(function) if isinstance(node, ast.Call)
             and isinstance(node.func, ast.Name) and node.func.id in ("examine", "lot_statuses", "_reason")]
    assert [(call.func.id, len(call.args), call.keywords) for call in calls] == [("examine", 5, [])]
    assert isinstance(calls[0].args[4], ast.Name) and calls[0].args[4].id == "exclusive"
    # The answer is built by that one function: of the lots module's own functions it calls examine alone.
    own = {node.name for node in tree.body if isinstance(node, ast.FunctionDef)}
    assert [node.func.id for node in ast.walk(function) if isinstance(node, ast.Call)
            and isinstance(node.func, ast.Name) and node.func.id in own] == ["examine"]
    unchanged = copy.deepcopy(world)
    _result(world)
    assert world == unchanged
