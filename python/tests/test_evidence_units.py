"""The shortage decision bundle and the conditional effect, each on a small hand-made input.

The starting input: four open orders of one basket each, every basket one
unit of PART001, committed overdue (O1), today (O2), within seven days (O3)
and later (O4). Lot L1 holds 2 units of PART001, so O1 and O2 are ready and
O3 and O4 are short of PART001, taken by earlier orders. Two shipments are
expected: S1 (3 PART001, past its committed date) and S2 (5 PART001 and
1 PART002); S3 brings PART002 only and S4 has been delivered.
"""

import copy
import functools
import json
import pathlib
import subprocess
import sys

import pytest

import contrast_engine
from contrast_engine import allocate, canonical, effects, evidence, model

PYTHON_DIR = pathlib.Path(__file__).resolve().parent.parent
P = "2026-12-11"
FAR = "2027-03-01 10:00:00"  # eligible for every order in these inputs
EPISODE = "se-1-PART001-1"
CONTEXT = {"episodeId": EPISODE, "episodeState": "decision_required"}


def _order(order_id, committed, placed="2026-12-01", customer="CUST001"):
    return {"orderId": order_id, "customerId": customer, "status": "Open", "placedDate": placed,
            "requestedShipDate": committed, "committedShipDate": committed}


def _line(order_id, basket="PROD001", quantity="1"):
    return {"lineId": order_id + "-10", "orderId": order_id, "lineNumber": 10, "basketId": basket,
            "quantity": quantity}


def _lot(lot_id, quantity, part="PART001", expiry=FAR):
    return {"lotId": lot_id, "partId": part, "quantity": quantity, "expiry": expiry}


def _shipment(shipment_id, lines, committed, eta, supplier="SUP-1", status="Shipped"):
    return {"shipmentId": shipment_id, "supplierId": supplier, "status": status, "shipDate": "2026-12-01 09:00:00",
            "eta": eta, "requestedDelivery": committed, "committedDelivery": committed,
            "lines": [{"partId": part, "quantity": quantity} for part, quantity in lines]}


def _delivery(shipment_id, supplier, delivered, requested, committed):
    return {"shipmentId": shipment_id, "supplierId": supplier, "deliveredAt": delivered,
            "requestedDelivery": requested, "committedDelivery": committed}


@pytest.fixture
def world(blank):
    document = blank(P)
    document["orders"] = [_order("O1", "2026-12-10"), _order("O2", P), _order("O3", "2026-12-15"),
                          _order("O4", "2026-12-30", customer="CUST002")]
    document["orderLines"] = [_line(order["orderId"]) for order in document["orders"]]
    document["bom"] = [{"basketId": "PROD001", "partId": "PART001", "quantity": "1"},
                       {"basketId": "PROD002", "partId": "PART002", "quantity": "1"}]
    document["lots"] = [_lot("L1", "2"), _lot("L0", "0", expiry="2027-02-01 10:00:00"),
                        _lot("LX", "5", expiry="2026-12-01 10:00:00"), _lot("P2", "4", part="PART002")]
    document["inbound"] = [
        _shipment("S2", [("PART002", "1"), ("PART001", "5")], "2026-12-12 00:00:00", "2026-12-13 08:00:00",
                  supplier="SUP-2"),
        _shipment("S1", [("PART001", "3")], "2026-12-09 00:00:00", "2026-12-08 08:00:00"),
        _shipment("S3", [("PART002", "7")], "2026-12-10 00:00:00", "2026-12-10 08:00:00", supplier="SUP-3"),
        _shipment("S4", [("PART001", "9")], "2026-12-05 00:00:00", "2026-12-04 08:00:00", status="Delivered"),
    ]
    document["deliveries"] = [
        _delivery("DEL1", "SUP-1", "2026-12-02 10:00:00", "2026-12-02 00:00:00", "2026-12-01 00:00:00"),
        _delivery("DEL2", "SUP-1", "2026-12-04 10:00:00", "2026-12-05 00:00:00", "2026-12-05 00:00:00"),
    ]
    return document


def _request(subject="PART001", context=CONTEXT, effects_given=(), kind="shortage_decision"):
    return json.dumps({"kind": kind, "subjectId": subject, "context": context, "effects": list(effects_given)})


def _answer(document, request=None):
    text = contrast_engine.bundle_json(json.dumps(document), _request() if request is None else request)
    assert text == canonical.canonical_text(json.loads(text))
    return json.loads(text)


def _result(document, request=None):
    answer = _answer(document, request)
    assert answer["ok"] is True, answer
    return answer["result"]


def _facts(bundle):
    return {fact["factId"]: fact for fact in bundle["facts"]}


def _section(bundle, name):
    facts = _facts(bundle)
    return [facts[fact_id] for fact_id in bundle["sections"][name]]


def _plan(document):
    return json.loads(contrast_engine.plan_json(json.dumps(document)))["result"]


# The request.

@pytest.mark.parametrize("request_text, field", [
    ("not json", "not JSON"),
    ('{"kind": "part", "kind": "part", "subjectId": "PART001", "context": {}, "effects": []}', "not JSON"),
    ("[]", "request must be an object"),
    (json.dumps({"kind": "shortage_decision", "subjectId": "PART001", "context": CONTEXT}), "lacks effects"),
    (json.dumps({"kind": "shortage_decision", "subjectId": "PART001", "context": CONTEXT, "effects": [],
                 "extra": 1}), "unknown keys extra"),
    (_request(kind="lot"), "kind"),
    (_request(subject=""), "subjectId"),
    (_request(subject=7), "subjectId"),
    (_request(context={"episodeId": EPISODE}), "context lacks episodeState"),
    (_request(context={"episodeId": EPISODE, "episodeState": 3}), "context.episodeState"),
    (_request(context={"episodeId": None, "episodeState": None}), "context.episodeId"),
    (_request(context={"episodeId": "", "episodeState": None}), "context.episodeId"),
    (json.dumps({"kind": "shortage_decision", "subjectId": "PART001", "context": CONTEXT, "effects": {}}), "effects"),
    (_request(effects_given=[{"shipmentId": "S1"}]), "effects[0] lacks"),
    (None, "JSON text"),
])
def test_a_malformed_request_is_a_bad_request(world, request_text, field):
    answer = json.loads(contrast_engine.bundle_json(json.dumps(world), request_text))
    assert answer["ok"] is False and answer["error"]["code"] == "bad_request", answer
    assert field in answer["error"]["message"]


@pytest.mark.parametrize("kind, subject", [("order", "O3"), ("part", "PART001")])
def test_a_null_episode_is_accepted_for_an_order_or_a_part_and_the_bundle_is_built(world, kind, subject):
    # An order or a part has no episode: the null pair is its context, and the bundle is answered.
    result = _result(world, _request(kind=kind, subject=subject, context={"episodeId": None, "episodeState": None}))
    bundle = result["bundle"]
    assert (bundle["kind"], bundle["subjectId"]) == (kind, subject)
    assert bundle["bundleHash"] == canonical.digest({key: value for key, value in bundle.items() if key != "bundleHash"})
    assert _facts(bundle)[kind + ":" + subject]["type"] == kind
    assert bundle["sections"]["shortage"] == [] and bundle["sections"]["options"] == []
    # No fact of these two kinds reads the context, so a context with strings gives the same bytes.
    given = _answer(world, _request(kind=kind, subject=subject, context=CONTEXT))
    assert given == {"ok": True, "result": result}


def _computed(world):
    return _result(world)["computedEffects"]


@pytest.mark.parametrize("change, token", [
    (lambda entry: entry.update(ordersGained="<<1.0>>"), "1.0"),
    (lambda entry: entry.update(ordersGained="<<1e0>>"), "1e0"),
    (lambda entry: entry.update(ordersGained=True), None),
    (lambda entry: entry.update(computed=False), None),
    (lambda entry: entry.update(gainedByDueGroup={"overdue": "1"}), None),
    (lambda entry: entry.update(lost={}), None),
    (lambda entry: entry.pop("lost"), None),
    (lambda entry: entry.update(more=1), None),
])
def test_a_malformed_effect_is_a_bad_request(world, change, token):
    entry = copy.deepcopy(_computed(world)[0])
    change(entry)
    text = _request(effects_given=[entry])
    if token is not None:
        text = text.replace('"<<' + token + '>>"', token)
    assert _answer(world, text)["error"]["code"] == "bad_request"


def test_one_shipment_given_twice_in_effects_is_a_bad_request(world):
    entry = _computed(world)[0]
    answer = _answer(world, _request(effects_given=[entry, entry]))
    assert answer["error"]["code"] == "bad_request" and "given twice" in answer["error"]["message"]


def _given_effect(lost=()):
    """A hand-made given effect of S1 with every key but lostByPart."""
    entry = {key: [] for key in ("hypotheticalLots", "gained")}
    entry.update({key: 1 for key in ("basketsGained", "basketsLost", "netBaskets", "netOrders", "ordersGained",
                                     "ordersLost", "stateChangedOther")})
    entry.update(shipmentId="S1", label=effects.LABEL, labelText=effects.EFFECT_LABEL, computed=True,
                 gainedByDueGroup={"later": 2}, lostByDueGroup={}, lost=list(lost))
    return entry


def test_read_request_gives_whole_numbers_as_int():
    entry = dict(_given_effect(), lostByPart=[{"partId": "PART001", "orders": 1, "baskets": 2}])
    checked = evidence.read_request(_request(effects_given=[entry]))
    assert checked["effects"] == [entry]
    assert type(checked["effects"][0]["ordersGained"]) is int
    assert type(checked["effects"][0]["gainedByDueGroup"]["later"]) is int
    assert type(checked["effects"][0]["lostByPart"][0]["baskets"]) is int


@pytest.mark.parametrize("lost_by_part", [
    None, {}, [{"partId": "PART001", "orders": 1}], [{"partId": "", "orders": 1, "baskets": 1}],
    [{"partId": "PART001", "orders": "1", "baskets": 1}], [{"partId": "PART001", "orders": 1, "baskets": 1, "x": 0}],
])
def test_a_given_effect_with_a_malformed_list_of_lost_orders_by_part_is_a_bad_request(world, lost_by_part):
    entry = dict(_computed(world)[0], lostByPart=lost_by_part)
    answer = _answer(world, _request(effects_given=[entry]))
    assert answer["error"]["code"] == "bad_request" and "lostByPart" in answer["error"]["message"]


TWO_LOST = [{"orderId": "O1", "dueGroup": "today", "remainingBaskets": 2, "blockingParts": ["PART001", "PART002"]},
            {"orderId": "O2", "dueGroup": "later", "remainingBaskets": 1, "blockingParts": ["PART002"]}]


def test_a_given_effect_without_its_lost_orders_by_part_gets_them_from_its_lost_orders():
    # An effect cached before effects carried lostByPart: the list is derived as a computed effect's is.
    checked = evidence.read_request(_request(effects_given=[_given_effect(TWO_LOST)]))
    assert checked["effects"] == [dict(_given_effect(TWO_LOST), lostByPart=effects.lost_by_part(TWO_LOST))]
    assert checked["effects"][0]["lostByPart"] == [{"partId": "PART002", "orders": 2, "baskets": 3},
                                                   {"partId": "PART001", "orders": 1, "baskets": 2}]
    # A given list is checked and kept as it stands, never derived again.
    given = dict(_given_effect(TWO_LOST), lostByPart=[])
    assert evidence.read_request(_request(effects_given=[given]))["effects"] == [given]


def _one_order_lost(blank):
    # O1 (first in the queue) needs PART001 and PART002; O2 needs PART002 only; one PART002 is in stock.
    # Without the shipment O1 is short and O2 takes the PART002. With it, O1 takes it and O2 is short.
    document = blank(P)
    document["orders"] = [_order("O1", "2026-12-10"), _order("O2", "2026-12-20")]
    document["orderLines"] = [_line("O1"), _line("O2", basket="PROD002")]
    document["bom"] = [{"basketId": "PROD001", "partId": "PART001", "quantity": "1"},
                       {"basketId": "PROD001", "partId": "PART002", "quantity": "1"},
                       {"basketId": "PROD002", "partId": "PART002", "quantity": "1"}]
    document["lots"] = [_lot("L2", "1", part="PART002")]
    document["inbound"] = [_shipment("S1", [("PART001", "1"), ("PART001", "2")], "2026-12-20 00:00:00",
                                     "2026-12-20 00:00:00")]
    return document


def test_a_given_effect_without_its_lost_orders_by_part_gives_the_same_bundle_as_with_them(blank):
    document = _one_order_lost(blank)
    request = functools.partial(_request, subject="PART001", kind="part",
                                context={"episodeId": None, "episodeState": None})
    fresh = _result(document, request())
    cached = fresh["computedEffects"]
    assert [entry["lostByPart"] for entry in cached] == [[{"partId": "PART002", "orders": 1, "baskets": 1}]]
    older = [{key: value for key, value in entry.items() if key != "lostByPart"} for entry in cached]
    with_them = _result(document, request(effects_given=cached))
    without_them = _result(document, request(effects_given=older))
    assert with_them["computedEffects"] == [] and without_them["computedEffects"] == []
    assert without_them["bundle"] == with_them["bundle"] == fresh["bundle"]
    assert canonical.canonical_text(without_them["bundle"]) == canonical.canonical_text(fresh["bundle"])


@pytest.mark.parametrize("lost", [
    [1], [{"remainingBaskets": 1}], [{"remainingBaskets": 1, "blockingParts": "PART001"}],
    [{"remainingBaskets": 1, "blockingParts": [""]}], [{"remainingBaskets": 1, "blockingParts": [7]}],
    [{"blockingParts": ["PART001"]}], [{"remainingBaskets": "1", "blockingParts": ["PART001"]}],
])
def test_a_given_effect_without_its_lost_orders_by_part_and_with_malformed_lost_orders_is_a_bad_request(world, lost):
    answer = _answer(world, _request(effects_given=[_given_effect(lost)]))
    assert answer["error"]["code"] == "bad_request" and "effects[0].lost[0]" in answer["error"]["message"]


def test_a_given_effect_that_lacks_any_other_key_is_a_bad_request(world):
    entry = _computed(world)[0]
    others = [key for key in entry if key != "lostByPart"]
    assert len(others) == 16
    for key in others:
        for keep in ((), ("lostByPart",)):
            given = {name: value for name, value in entry.items() if name != key and (name != "lostByPart" or keep)}
            answer = _answer(world, _request(effects_given=[given]))
            assert answer["error"] == {"code": "bad_request", "message": "effects[0] lacks " + key}, (key, keep)


# The order of the checks after the request.

def test_an_input_that_is_not_json_is_a_server_error(world):
    answer = json.loads(contrast_engine.bundle_json("{", _request()))
    assert answer["ok"] is False and answer["error"]["code"] == "server_error"
    assert answer["error"]["message"].startswith("InputNotJSON")


def test_a_breach_the_model_finds_is_a_data_error(world):
    world["lots"][0]["quantity"] = "1.5"
    answer = _answer(world)
    assert answer["error"]["code"] == "data_error"
    assert [error["code"] for error in answer["error"]["errors"]] == ["fractional_quantity"]


def test_a_breach_the_rules_find_is_a_data_error(world):
    world["orderLines"][0]["basketId"] = "PROD009"
    answer = _answer(world)
    assert answer["error"]["code"] == "data_error"
    assert answer["error"]["errors"] == [{"code": "missing_bom", "table": "orderLines", "id": "O1-10",
                                          "field": "basketId", "value": "PROD009"}]


def test_a_bad_request_comes_before_the_input_is_read(world):
    answer = json.loads(contrast_engine.bundle_json("{", _request(subject="")))
    assert answer["error"]["code"] == "bad_request"


@pytest.mark.parametrize("subject", ["PART999", "PART002"])
def test_a_part_not_in_the_input_or_not_short_is_not_found(world, subject):
    answer = _answer(world, _request(subject=subject))
    assert answer["ok"] is False and answer["error"]["code"] == "not_found", answer
    assert subject in answer["error"]["message"]


def test_an_effect_for_a_shipment_outside_the_set_is_a_bad_request(world):
    entry = dict(_computed(world)[0], shipmentId="S3")
    answer = _answer(world, _request(effects_given=[entry]))
    assert answer["error"]["code"] == "bad_request" and "S3" in answer["error"]["message"]


# The bundle.

def test_the_bundle_holds_every_section_and_its_hash(world):
    result = _result(world)
    bundle = result["bundle"]
    assert sorted(result) == ["bundle", "computedEffects"]
    assert sorted(bundle) == ["bundleHash", "bundleSchema", "engineVersion", "facts", "kind", "planningDate",
                              "rulesHash", "sections", "subjectId"]
    assert bundle["bundleSchema"] == "contrast-evidence/1" == evidence.BUNDLE_SCHEMA
    assert (bundle["kind"], bundle["subjectId"], bundle["planningDate"]) == ("shortage_decision", "PART001", P)
    assert bundle["engineVersion"] == contrast_engine.ENGINE_VERSION
    assert bundle["rulesHash"] == _plan(world)["rulesHash"]
    assert tuple(sorted(bundle["sections"])) == evidence.SECTION_KEYS
    assert set(evidence.SHORTAGE_SECTION_ORDER) == set(evidence.SECTION_KEYS) - {"lines"}
    assert bundle["sections"]["lines"] == []
    without = {key: value for key, value in bundle.items() if key != "bundleHash"}
    assert bundle["bundleHash"] == canonical.digest(without)


def test_each_fact_is_in_exactly_one_section(world):
    bundle = _result(world)["bundle"]
    ids = [fact["factId"] for fact in bundle["facts"]]
    assert ids == sorted(ids) and len(set(ids)) == len(ids)
    listed = [fact_id for name in evidence.SECTION_KEYS for fact_id in bundle["sections"][name]]
    assert sorted(listed) == ids
    for fact in bundle["facts"]:
        assert fact["factId"] == fact["type"] + ":" + fact["factId"].split(":", 1)[1]


def test_the_shortage_and_part_facts_come_from_the_plan(world):
    bundle = _result(world)["bundle"]
    row = [part for part in _plan(world)["parts"] if part["partId"] == "PART001"][0]
    assert _section(bundle, "parts") == [dict(row, factId="part:PART001", type="part", name=None)]
    assert row["ordersBlockedShortage"] == 2 and row["unitsShort"] == 2
    assert _section(bundle, "shortage") == [{
        "factId": "shortage:" + EPISODE, "type": "shortage", "episodeId": EPISODE, "partId": "PART001",
        "episodeState": "decision_required", "ordersBlocked": 2,
        "shortageByDueGroup": {"overdue": 0, "today": 0, "next7Days": 1, "later": 1}, "unitsShort": 2,
        "decisionDigest": row["decisionDigest"], "rulesPick": "ask_dock"}]


def test_the_lot_facts_are_every_lot_of_the_part_first_to_expire(world):
    world["receipts"] = [{"receiptId": "R1", "shipmentId": None, "kind": "simulated", "receivedOn": P,
                          "lines": [{"partId": "PART001", "quantity": "1", "expiryDate": "2027-01-20"},
                                    {"partId": "PART002", "quantity": "2", "expiryDate": "2027-01-20"}]},
                         {"receiptId": "R2", "shipmentId": None, "kind": "simulated", "receivedOn": P,
                          "lines": [{"partId": "PART002", "quantity": "2", "expiryDate": "2027-01-20"}]}]
    world["releases"] = [{"releaseId": "REL1", "orderIds": ["O1"]}]
    world["reservations"] = [{"releaseId": "REL1", "orderId": "O1", "lotId": "L1", "quantity": "1"}]
    lot_facts = _section(_result(world)["bundle"], "lots")
    summary = [(fact["factId"], fact.get("band"), fact.get("quantity"), fact.get("freeQuantity")) for fact in lot_facts]
    assert summary == [
        ("lot:LX", "expired", 5, 5), ("lot:R1.PART001", "eligible", 1, 1), ("lot:L0", "eligible", 0, 0),
        ("lot:L1", "eligible", 2, 1), ("receipt:R1", None, None, None)]
    assert lot_facts[1] == {"factId": "lot:R1.PART001", "type": "lot", "lotId": "R1.PART001", "partId": "PART001",
                            "lotKind": "receipt", "quantity": 1, "freeQuantity": 1, "expiry": "2027-01-20 00:00:00",
                            "band": "eligible", "receiptId": "R1", "simulated": True}
    assert (lot_facts[3]["receiptId"], lot_facts[3]["simulated"], lot_facts[3]["lotKind"]) == (None, False, "supplied")
    assert lot_facts[4] == {"factId": "receipt:R1", "type": "receipt", "receiptId": "R1", "shipmentId": None,
                            "kind": "simulated", "receivedOn": P, "simulated": True,
                            "lines": [{"partId": "PART001", "quantity": 1, "expiryDate": "2027-01-20"},
                                      {"partId": "PART002", "quantity": 2, "expiryDate": "2027-01-20"}]}


def test_the_order_facts_are_the_blocked_orders_due_within_seven_days(world):
    # O4 is short too, but due later: it is counted in the shortage fact only.
    orders = _section(_result(world)["bundle"], "order")
    assert orders == [{
        "factId": "order:O3", "type": "order", "orderId": "O3", "customerId": "CUST001", "name": None,
        "status": "Open", "placedDate": "2026-12-01", "requestedShipDate": "2026-12-15",
        "committedShipDate": "2026-12-15", "dueGroup": "next_7_days", "position": 3, "state": "short",
        "shipDateForPlanning": "2026-12-15", "boundary": "2027-01-05", "remainingBaskets": 1,
        "primaryBlocker": "PART001", "needed": 1, "shortfall": 1, "cause": "taken_by_earlier_orders"}]


def test_the_order_facts_follow_the_queue(world):
    # O6 (overdue, placed after O1) takes the second unit, so O2, O5 (both today) and O3 are short.
    world["orders"] += [_order("O5", P), _order("O6", "2026-12-10", placed="2026-12-02")]
    world["orderLines"] += [_line("O5"), _line("O6")]
    orders = _section(_result(world)["bundle"], "order")
    assert [(order["orderId"], order["position"], order["dueGroup"]) for order in orders] == [
        ("O2", 3, "today"), ("O5", 4, "today"), ("O3", 5, "next_7_days")]
    world["orders"] = [order for order in world["orders"] if order["orderId"] != "O1"]
    world["orderLines"] = [line for line in world["orderLines"] if line["orderId"] != "O1"]
    assert [order["orderId"] for order in _section(_result(world)["bundle"], "order")] == ["O5", "O3"]


def test_an_order_blocked_by_shelf_life_only_is_not_an_order_fact(blank):
    # The one PART001 lot expires inside the window: OA needs 1 (usable, not eligible: shelf life), OC needs 2
    # (more than is usable: no free stock). Both are due today; only OC's blocker is a shortage.
    document = blank(P)
    document["orders"] = [_order("OA", P), _order("OC", P, placed="2026-12-02")]
    document["orderLines"] = [_line("OA"), _line("OC", quantity="2")]
    document["bom"] = [{"basketId": "PROD001", "partId": "PART001", "quantity": "1"}]
    document["lots"] = [_lot("LA", "1", expiry="2026-12-20 10:00:00")]
    bundle = _result(document)["bundle"]
    assert [(order["orderId"], order["cause"], order["needed"], order["shortfall"])
            for order in _section(bundle, "order")] == [("OC", "no_free_stock", 2, 2)]
    assert _section(bundle, "parts")[0]["ordersBlocked"] == 2


def test_the_shortage_fact_counts_only_the_orders_blocked_by_a_shortage(blank):
    # O1 needs 2 PART001 and only 1 is usable: a shortage. O2 needs 1 and the one unit expires inside its
    # window: shelf life only. The part counts both blocked orders, the shortage only O1.
    document = blank(P)
    document["orders"] = [_order("O1", "2026-12-10"), _order("O2", "2026-12-20")]
    document["orderLines"] = [_line("O1", basket="K2"), _line("O2")]
    document["bom"] = [{"basketId": "K2", "partId": "PART001", "quantity": "2"},
                       {"basketId": "PROD001", "partId": "PART001", "quantity": "1"}]
    document["lots"] = [_lot("L1", "1", expiry="2026-12-25 10:00:00")]
    bundle = _result(document)["bundle"]
    assert _section(bundle, "parts")[0]["ordersBlocked"] == 2
    assert _section(bundle, "shortage")[0]["ordersBlocked"] == 1


def test_shipment_and_supplier_facts(world):
    bundle = _result(world)["bundle"]
    shipments = _section(bundle, "inbound")
    assert [fact["factId"] for fact in shipments] == ["shipment:S1", "shipment:S2"]
    assert shipments[0] == {
        "factId": "shipment:S1", "type": "shipment", "shipmentId": "S1", "supplierId": "SUP-1", "name": None,
        "status": "Shipped", "shipDate": "2026-12-01 09:00:00", "eta": "2026-12-08 08:00:00",
        "requestedDelivery": "2026-12-09 00:00:00", "committedDelivery": "2026-12-09 00:00:00",
        "lines": [{"partId": "PART001", "quantity": 3}], "pastCommitted": True, "pastEta": True, "overdue": True,
        "daysPastCommitted": 2, "daysPastEta": 3, "received": False, "receiptId": None, "stock": False}
    assert shipments[1]["lines"] == [{"partId": "PART001", "quantity": 5}, {"partId": "PART002", "quantity": 1}]
    assert (shipments[1]["daysPastCommitted"], shipments[1]["daysPastEta"]) == (None, None)
    suppliers = _section(bundle, "suppliers")
    assert [fact["factId"] for fact in suppliers] == [
        "supplier:SUP-1/requested", "supplier:SUP-1/committed", "supplier:SUP-2/requested", "supplier:SUP-2/committed"]
    assert suppliers[0] == {"factId": "supplier:SUP-1/requested", "type": "supplier", "supplierId": "SUP-1",
                            "name": None, "target": "requested", "onTime": 2, "delivered": 2,
                            "firstDelivery": "2026-12-02", "lastDelivery": "2026-12-04", "convention": "on_or_before"}
    assert (suppliers[1]["onTime"], suppliers[1]["delivered"]) == (1, 2)
    assert [(fact["onTime"], fact["delivered"], fact["firstDelivery"], fact["lastDelivery"])
            for fact in suppliers[2:]] == [(0, 0, None, None)] * 2


def test_the_rule_facts_are_the_five_settings(world):
    rules_ = _section(_result(world)["bundle"], "rules")
    settings = world["settings"]
    assert [(fact["factId"], fact["name"], fact["value"]) for fact in rules_] == [
        ("rule:" + name, name, settings[name])
        for name in ("overdueBasis", "planningDate", "priorityRule", "shelfLifeDays", "timeZone")]


def test_names_come_from_the_catalogue_and_a_missing_one_is_null(world):
    world["catalogue"] = {"parts": {"PART001": "Candy canes"}, "customers": {"CUST001": "Lakeview"},
                          "suppliers": {"SUP-1": "North Pole Sweets"}}
    bundle = _result(world)["bundle"]
    facts = _facts(bundle)
    assert facts["part:PART001"]["name"] == "Candy canes"
    assert facts["order:O3"]["name"] == "Lakeview"
    assert facts["shipment:S1"]["name"] == "North Pole Sweets" == facts["supplier:SUP-1/committed"]["name"]
    assert facts["shipment:S2"]["name"] is None and facts["supplier:SUP-2/requested"]["name"] is None
    del world["catalogue"]
    plain = _result(world)["bundle"]
    assert plain["bundleHash"] != bundle["bundleHash"] and plain["rulesHash"] == bundle["rulesHash"]


# Options.

def _options(document, part="PART001"):
    return [(option["optionId"], option["letter"], option["legal"], option["shipmentId"], option["rulesPick"])
            for option in evidence.options(model.read(json.dumps(document)).document, part)]


def test_options_with_a_shipment_overdue(world):
    assert _options(world) == [("ask_dock", "A", True, "S1", True), ("chase_supplier", "B", True, "S1", False),
                               ("hold_review", "C", True, None, False)]
    assert [(fact["optionId"], fact["rulesPick"]) for fact in _section(_result(world)["bundle"], "options")] == [
        ("ask_dock", True), ("chase_supplier", False), ("hold_review", False)]


def test_the_overdue_shipment_named_is_the_largest_then_the_lowest_id(world):
    world["inbound"] += [_shipment("S0", [("PART001", "2"), ("PART001", "1")], "2026-12-01 00:00:00",
                                   "2026-12-01 00:00:00"),
                         _shipment("S9", [("PART001", "4")], "2026-12-02 00:00:00", "2026-12-01 00:00:00")]
    assert _options(world)[0][3] == "S9"
    world["inbound"][-1]["lines"][0]["quantity"] = "3"
    assert _options(world)[0][3] == "S0"


def test_options_with_none_overdue_name_the_earliest_committed(world):
    world["inbound"] = [shipment for shipment in world["inbound"] if shipment["shipmentId"] != "S1"]
    world["inbound"].append(_shipment("S5", [("PART001", "1")], None, None))
    world["inbound"].append(_shipment("S6", [("PART001", "1")], "2026-12-12 23:00:00", None))
    assert _options(world) == [("ask_dock", "A", False, None, False), ("chase_supplier", "B", True, "S2", True),
                               ("hold_review", "C", True, None, False)]


def test_shipments_on_one_committed_date_are_ordered_by_id_whatever_the_time(world):
    # S-A and S-B are both due on 20 Dec, neither overdue; S-A has the lower id and the later time of day.
    # Times of day are ignored, so S-A comes first in the effect set, in the inbound section and in the
    # option to chase the supplier.
    world["inbound"] = [_shipment("S-B", [("PART001", "1")], "2026-12-20 06:00:00", "2026-12-21 06:00:00"),
                        _shipment("S-A", [("PART001", "1")], "2026-12-20 18:00:00", "2026-12-21 18:00:00")]
    reading = model.read(json.dumps(world))
    assert evidence.effect_set(reading.document, ["PART001"]) == ["S-A", "S-B"]
    bundle = _result(world)["bundle"]
    assert bundle["sections"]["inbound"] == ["shipment:S-A", "shipment:S-B"]
    assert [fact["shipmentId"] for fact in _section(bundle, "effects")] == ["S-A", "S-B"]
    assert _options(world)[1] == ("chase_supplier", "B", True, "S-A", True)


def test_options_with_no_shipment_leave_hold_review(world):
    world["inbound"] = []
    assert _options(world) == [("ask_dock", "A", False, None, False), ("chase_supplier", "B", False, None, False),
                               ("hold_review", "C", True, None, True)]
    assert _section(_result(world)["bundle"], "shortage")[0]["rulesPick"] == "hold_review"


def test_the_overdue_basis_decides_what_is_overdue(world):
    # With S2's arrival date moved before the planning date, S1 and S2 are both overdue under past_eta, and S2
    # holds more PART001; under past_committed only S1 is overdue.
    world["inbound"][0]["eta"] = "2026-12-10 08:00:00"
    world["settings"]["overdueBasis"] = "past_eta"
    world["inbound"][0]["lines"][1]["quantity"] = "9"
    assert _options(world)[0] == ("ask_dock", "A", True, "S2", True)
    world["settings"]["overdueBasis"] = "past_committed"
    assert _options(world)[0] == ("ask_dock", "A", True, "S1", True)


def _effect(lost, overdue=0, today=0, computed=True):
    """The fields of an effect fact that the options read."""
    if not computed:
        return {"computed": False, "ordersLost": None, "gainedByDueGroup": None}
    return {"computed": True, "ordersLost": lost,
            "gainedByDueGroup": {"overdue": overdue, "today": today, "next7Days": 4, "later": 5}}


def _options_with(document, effects, part="PART001"):
    return [(option["optionId"], option["letter"], option["legal"], option["shipmentId"], option["rulesPick"])
            for option in evidence.options(model.read(json.dumps(document)).document, part, effects)]


def test_the_dock_is_asked_about_the_shipment_whose_receipt_frees_orders_due_now_and_harms_none(world):
    # S1 is overdue and its receipt would make a ready order short; S2 is not overdue and its receipt would not.
    effects = {"S1": _effect(1, overdue=1, today=1), "S2": _effect(0, today=1)}
    assert _options_with(world, effects) == [("ask_dock", "A", True, "S2", True),
                                             ("chase_supplier", "B", True, "S1", False),
                                             ("hold_review", "C", True, None, False)]


@pytest.mark.parametrize("effects", [
    None,
    {},
    # Each receipt would make a ready order short.
    {"S1": _effect(1, today=1), "S2": _effect(2, overdue=1)},
    # No receipt would make an order due now ready.
    {"S1": _effect(0), "S2": _effect(0)},
    # The harmless effect is not computed.
    {"S1": _effect(1, today=1), "S2": _effect(0, today=1, computed=False)},
])
def test_with_no_such_shipment_the_dock_is_asked_about_the_largest_overdue_one(world, effects):
    assert _options_with(world, effects) == _options(world) == [
        ("ask_dock", "A", True, "S1", True), ("chase_supplier", "B", True, "S1", False),
        ("hold_review", "C", True, None, False)]


def test_of_several_such_shipments_the_most_orders_due_now_then_expected_first_then_the_lowest_id(world):
    # S1 is expected on 8 Dec and S2 on 13 Dec; S6 on 13 Dec too, later in the day; S7 has no expected date.
    world["inbound"] += [_shipment("S6", [("PART001", "1")], "2026-12-20 00:00:00", "2026-12-13 20:00:00"),
                         _shipment("S7", [("PART001", "1")], "2026-12-20 00:00:00", None)]
    harmless = {name: _effect(0, today=1) for name in ("S1", "S2", "S6", "S7")}
    # The most orders due now, whatever the dates.
    assert _options_with(world, dict(harmless, S7=_effect(0, overdue=1, today=1)))[0][3] == "S7"
    assert _options_with(world, dict(harmless, S6=_effect(0, today=2)))[0][3] == "S6"
    # As many: the one expected first.
    assert _options_with(world, harmless)[0][3] == "S1"
    # Expected on one day, whatever the time: the lowest id. A missing date comes after every date.
    assert _options_with(world, {name: harmless[name] for name in ("S2", "S6", "S7")})[0][3] == "S2"
    assert _options_with(world, {name: harmless[name] for name in ("S6", "S7")})[0][3] == "S6"
    assert _options_with(world, {"S7": harmless["S7"]})[0][3] == "S7"
    # The supplier is chased about the largest overdue shipment throughout.
    assert _options_with(world, harmless)[1] == ("chase_supplier", "B", True, "S1", False)


def test_with_none_overdue_the_dock_is_asked_only_about_a_shipment_that_harms_no_order(world):
    world["inbound"] = [shipment for shipment in world["inbound"] if shipment["shipmentId"] != "S1"]
    assert _options_with(world, {"S2": _effect(0, today=1)}) == [
        ("ask_dock", "A", True, "S2", True), ("chase_supplier", "B", True, "S2", False),
        ("hold_review", "C", True, None, False)]
    assert _options_with(world, {"S2": _effect(1, today=1)}) == [
        ("ask_dock", "A", False, None, False), ("chase_supplier", "B", True, "S2", True),
        ("hold_review", "C", True, None, False)]


def test_an_effect_of_another_parts_shipment_names_nothing(world):
    # S3 holds no PART001: its effect, however harmless, is not an answer to this part's shortage.
    assert _options_with(world, {"S3": _effect(0, today=3)}) == _options(world)


def test_the_bundles_options_are_named_by_the_bundles_own_effects(world):
    bundle = _result(world)["bundle"]
    effects = {fact["shipmentId"]: fact for fact in _section(bundle, "effects")}
    assert [(fact["optionId"], fact["letter"], fact["legal"], fact["shipmentId"], fact["rulesPick"])
            for fact in _section(bundle, "options")] == _options_with(world, effects)


# Effects in the bundle.

def test_every_effect_of_the_set_is_computed_and_returned(world):
    result = _result(world)
    reading = model.read(json.dumps(world))
    run = allocate.allocation(reading)
    expected = [effects.effect(reading, run, shipment_id) for shipment_id in ("S1", "S2")]
    assert result["computedEffects"] == expected
    assert _section(result["bundle"], "effects") == [
        dict(effects.effect_fact(effect), factId="effect:" + effect["shipmentId"], type="effect")
        for effect in expected]


def test_effects_passed_in_give_the_same_bytes_and_are_not_computed_again(world):
    first = contrast_engine.bundle_json(json.dumps(world), _request())
    computed = json.loads(first)["result"]["computedEffects"]
    again = json.loads(contrast_engine.bundle_json(json.dumps(world), _request(effects_given=computed)))["result"]
    assert again["computedEffects"] == []
    assert canonical.canonical_text(again["bundle"]) == canonical.canonical_text(json.loads(first)["result"]["bundle"])
    one = json.loads(contrast_engine.bundle_json(json.dumps(world), _request(effects_given=computed[1:])))["result"]
    assert [effect["shipmentId"] for effect in one["computedEffects"]] == ["S1"]


def test_past_the_first_twelve_shipments_the_effects_are_not_computed(world):
    # Fourteen shipments of PART001: S1 is overdue; the rest by committed date, then id.
    world["inbound"] += [_shipment("T" + str(number).zfill(2), [("PART001", "1")],
                                   "2026-12-" + str(14 + number % 3) + " 00:00:00", "2026-12-20 00:00:00")
                         for number in range(12)]
    reading = model.read(json.dumps(world))
    order = evidence.effect_set(reading.document, ["PART001"])
    assert order[:2] == ["S1", "S2"] and len(order) == 14
    assert order[2:] == ["T00", "T03", "T06", "T09", "T01", "T04", "T07", "T10", "T02", "T05", "T08", "T11"]
    result = _result(world)
    effect_facts = _section(result["bundle"], "effects")
    assert [fact["shipmentId"] for fact in effect_facts] == order
    assert [effect["shipmentId"] for effect in result["computedEffects"]] == order[:12]
    assert [fact["computed"] for fact in effect_facts] == [True] * 12 + [False] * 2
    # A computed fact names the lots it was run with; an uncomputed one names none, its key present and null.
    assert effect_facts[11]["hypotheticalLots"] == [{"lotId": "hypo.T05.PART001", "partId": "PART001", "quantity": 1}]
    assert all(isinstance(fact["hypotheticalLots"], list) and fact["hypotheticalLots"] for fact in effect_facts[:12])
    assert [fact["hypotheticalLots"] for fact in effect_facts[12:]] == [None, None]
    assert effect_facts[13] == {
        "factId": "effect:T11", "type": "effect", "shipmentId": "T11", "label": "conditional",
        "labelText": effects.EFFECT_LABEL, "computed": False, "hypotheticalLots": None,
        "ordersGained": None, "basketsGained": None, "ordersLost": None, "basketsLost": None, "netOrders": None,
        "netBaskets": None, "stateChangedOther": None, "gainedByDueGroup": None, "lostByDueGroup": None,
        "lostByPart": None}
    # An effect given for a shipment past the first twelve is ignored, so the bytes never depend on the cache.
    late = dict(result["computedEffects"][0], shipmentId="T11")
    again = _result(world, _request(effects_given=result["computedEffects"] + [late]))
    assert again["computedEffects"] == [] and again["bundle"] == result["bundle"]


# The effect itself.

def test_an_effect_gains_and_loses_orders(blank):
    document = _one_order_lost(blank)
    reading = model.read(json.dumps(document))
    result = effects.effect(reading, allocate.allocation(reading), "S1")
    assert result == {
        "shipmentId": "S1", "label": "conditional", "labelText": effects.EFFECT_LABEL,
        "hypotheticalLots": [{"lotId": "hypo.S1.PART001", "partId": "PART001", "quantity": 3}], "computed": True,
        "ordersGained": 1, "basketsGained": 1, "ordersLost": 1, "basketsLost": 1, "netOrders": 0, "netBaskets": 0,
        "stateChangedOther": 0,
        "gainedByDueGroup": {"overdue": 1, "today": 0, "next7Days": 0, "later": 0},
        "lostByDueGroup": {"overdue": 0, "today": 0, "next7Days": 0, "later": 1},
        "lostByPart": [{"partId": "PART002", "orders": 1, "baskets": 1}],
        "gained": [{"orderId": "O1", "dueGroup": "overdue", "remainingBaskets": 1}],
        "lost": [{"orderId": "O2", "dueGroup": "later", "remainingBaskets": 1, "blockingParts": ["PART002"]}]}


def test_a_move_from_no_lasting_stock_to_short_is_neither_gained_nor_lost(blank):
    # O1 needs PART001 (none at all) and PART003 (only a lot inside the window): no lasting stock. The
    # shipment of PART003 removes the shelf-life blocker, and the PART001 shortage is what is left.
    document = blank(P)
    document["orders"] = [_order("O1", P)]
    document["orderLines"] = [_line("O1")]
    document["bom"] = [{"basketId": "PROD001", "partId": "PART001", "quantity": "1"},
                       {"basketId": "PROD001", "partId": "PART003", "quantity": "1"}]
    document["lots"] = [_lot("L3", "5", part="PART003", expiry="2026-12-20 10:00:00")]
    document["inbound"] = [_shipment("S1", [("PART003", "1")], "2026-12-20 00:00:00", "2026-12-20 00:00:00")]
    reading = model.read(json.dumps(document))
    run = allocate.allocation(reading)
    assert run.by_order["O1"]["state"] == "no_lasting_stock"
    result = effects.effect(reading, run, "S1")
    assert (result["ordersGained"], result["ordersLost"], result["stateChangedOther"]) == (0, 0, 1)
    assert (result["gained"], result["lost"]) == ([], [])
    # No order is lost, so nothing is short because of the shipment: an empty list, not null.
    assert result["lostByPart"] == []


def test_a_move_from_short_to_no_lasting_stock_is_neither_gained_nor_lost(blank):
    # O1 needs 2 PART001 and the one lot holds 1 unit that expires inside the window: short of usable stock.
    # The shipment's unit is eligible for every order, so with it O1 has the 2 usable units it needs but
    # only 1 of them lasts: no lasting stock.
    document = blank(P)
    document["orders"] = [_order("O1", "2026-12-10")]
    document["orderLines"] = [_line("O1")]
    document["bom"] = [{"basketId": "PROD001", "partId": "PART001", "quantity": "2"}]
    document["lots"] = [_lot("C", "1", expiry="2026-12-20 10:00:00")]
    document["inbound"] = [_shipment("S1", [("PART001", "1")], "2026-12-20 00:00:00", "2026-12-20 00:00:00")]
    reading = model.read(json.dumps(document))
    run = allocate.allocation(reading)
    assert run.by_order["O1"]["state"] == "short"
    result = effects.effect(reading, run, "S1")
    assert (result["ordersGained"], result["ordersLost"], result["stateChangedOther"]) == (0, 0, 1)
    assert (result["gained"], result["lost"]) == ([], [])


def test_a_lost_order_lists_every_blocking_part_in_blocker_order(blank):
    # O1 (first in the queue) waits for PART002; O2 takes the stock of PART001 and PART003. With the shipment
    # of PART002, O1 takes one of each and O2 is short of both: PART003 by 1 of 1 needed, PART001 by 1 of 2.
    # The larger share short comes first, so PART003 leads, although PART001 has the lower id.
    document = blank(P)
    document["orders"] = [_order("O1", "2026-12-10"), _order("O2", "2026-12-20")]
    document["orderLines"] = [_line("O1", basket="K1"), _line("O2", basket="K2")]
    document["bom"] = [{"basketId": "K1", "partId": "PART001", "quantity": "1"},
                       {"basketId": "K1", "partId": "PART003", "quantity": "1"},
                       {"basketId": "K1", "partId": "PART002", "quantity": "1"},
                       {"basketId": "K2", "partId": "PART001", "quantity": "2"},
                       {"basketId": "K2", "partId": "PART003", "quantity": "1"}]
    document["lots"] = [_lot("A1", "2"), _lot("A3", "1", part="PART003")]
    document["inbound"] = [_shipment("S1", [("PART002", "1")], "2026-12-20 00:00:00", "2026-12-20 00:00:00")]
    reading = model.read(json.dumps(document))
    run = allocate.allocation(reading)
    assert (run.by_order["O1"]["state"], run.by_order["O2"]["state"]) == ("short", "ready")
    result = effects.effect(reading, run, "S1")
    assert result["gained"] == [{"orderId": "O1", "dueGroup": "overdue", "remainingBaskets": 1}]
    assert result["lost"] == [{"orderId": "O2", "dueGroup": "later", "remainingBaskets": 1,
                               "blockingParts": ["PART003", "PART001"]}]
    # One order short of two parts counts under each; equal counts go by part id.
    assert result["lostByPart"] == [{"partId": "PART001", "orders": 1, "baskets": 1},
                                    {"partId": "PART003", "orders": 1, "baskets": 1}]


def test_two_orders_lost_to_the_same_part_are_counted_together(blank):
    # O1 (first in the queue) waits for PART002 and also needs four PART001. O2 (one basket) and O3 (three
    # baskets) take the four PART001 in stock. With the shipment of PART002, O1 takes all four, and O2 and O3
    # are both short of PART001: one entry, two orders, four baskets.
    document = blank(P)
    document["orders"] = [_order("O1", "2026-12-10"), _order("O2", "2026-12-20"), _order("O3", "2026-12-21")]
    document["orderLines"] = [_line("O1", basket="K1"), _line("O2", basket="K2"),
                              _line("O3", basket="K2", quantity="3")]
    document["bom"] = [{"basketId": "K1", "partId": "PART001", "quantity": "4"},
                       {"basketId": "K1", "partId": "PART002", "quantity": "1"},
                       {"basketId": "K2", "partId": "PART001", "quantity": "1"}]
    document["lots"] = [_lot("A1", "4")]
    document["inbound"] = [_shipment("S1", [("PART002", "1")], "2026-12-20 00:00:00", "2026-12-20 00:00:00")]
    reading = model.read(json.dumps(document))
    run = allocate.allocation(reading)
    assert [run.by_order[order]["state"] for order in ("O1", "O2", "O3")] == ["short", "ready", "ready"]
    result = effects.effect(reading, run, "S1")
    assert [record["orderId"] for record in result["lost"]] == ["O2", "O3"]
    assert result["lostByPart"] == [{"partId": "PART001", "orders": 2, "baskets": 4}]


def test_the_part_with_more_lost_orders_comes_first(blank):
    # O1 (first in the queue) waits for PART003 and needs one PART001 and three PART002. O2 needs one PART001;
    # O3 (one basket) and O4 (two baskets) one PART002 a basket. With the shipment of PART003, O1 takes the one
    # PART001 and all three PART002, so O2 is short of PART001 and O3 and O4 of PART002: PART002 leads with two
    # orders although its id is later.
    document = blank(P)
    document["orders"] = [_order("O1", "2026-12-10"), _order("O2", "2026-12-20"), _order("O3", "2026-12-21"),
                          _order("O4", "2026-12-22")]
    document["orderLines"] = [_line("O1", basket="K1"), _line("O2", basket="K2"), _line("O3", basket="K3"),
                              _line("O4", basket="K3", quantity="2")]
    document["bom"] = [{"basketId": "K1", "partId": "PART001", "quantity": "1"},
                       {"basketId": "K1", "partId": "PART002", "quantity": "3"},
                       {"basketId": "K1", "partId": "PART003", "quantity": "1"},
                       {"basketId": "K2", "partId": "PART001", "quantity": "1"},
                       {"basketId": "K3", "partId": "PART002", "quantity": "1"}]
    document["lots"] = [_lot("A1", "1"), _lot("B1", "3", part="PART002")]
    document["inbound"] = [_shipment("S1", [("PART003", "1")], "2026-12-20 00:00:00", "2026-12-20 00:00:00")]
    reading = model.read(json.dumps(document))
    run = allocate.allocation(reading)
    states = [run.by_order[order]["state"] for order in ("O1", "O2", "O3", "O4")]
    assert states == ["short", "ready", "ready", "ready"]
    result = effects.effect(reading, run, "S1")
    assert [record["orderId"] for record in result["lost"]] == ["O2", "O3", "O4"]
    assert result["lostByPart"] == [{"partId": "PART002", "orders": 2, "baskets": 3},
                                    {"partId": "PART001", "orders": 1, "baskets": 1}]


def test_an_effect_of_a_shipment_that_is_not_expected_is_a_key_error(world):
    reading = model.read(json.dumps(world))
    run = allocate.allocation(reading)
    for shipment_id in ("S4", "S99"):
        with pytest.raises(KeyError):
            effects.effect(reading, run, shipment_id)


def test_the_effect_fact_leaves_out_the_order_lists(world):
    effect = _computed(world)[0]
    fact = effects.effect_fact(effect)
    assert sorted(fact) == sorted(set(effect) - {"gained", "lost"})


def test_each_effect_fact_of_a_bundle_carries_its_lost_orders_by_part(world):
    result = _result(world)
    facts = {fact["shipmentId"]: fact for fact in _section(result["bundle"], "effects")}
    assert result["computedEffects"]
    for effect in result["computedEffects"]:
        assert facts[effect["shipmentId"]]["lostByPart"] == effect["lostByPart"]
        assert isinstance(effect["lostByPart"], list)
    given = _result(world, _request(effects_given=result["computedEffects"]))
    assert given["computedEffects"] == [] and given["bundle"] == result["bundle"]


def test_an_uncomputed_fact_has_the_fields_of_a_computed_one_with_no_lots(world):
    reading = model.read(json.dumps(world))
    computed = effects.effect_fact(effects.effect(reading, allocate.allocation(reading), "S2"))
    uncomputed = effects.uncomputed_fact(reading.document, "S2")
    assert sorted(uncomputed) == sorted(computed)
    assert computed["hypotheticalLots"] == [{"lotId": "hypo.S2.PART001", "partId": "PART001", "quantity": 5},
                                            {"lotId": "hypo.S2.PART002", "partId": "PART002", "quantity": 1}]
    assert uncomputed["computed"] is False and uncomputed["hypotheticalLots"] is None
    assert computed["lostByPart"] == [] and uncomputed["lostByPart"] is None
    assert all(value is None for key, value in uncomputed.items()
               if key not in ("shipmentId", "label", "labelText", "computed"))
    for shipment_id in ("S4", "S99"):
        with pytest.raises(KeyError):
            effects.uncomputed_fact(reading.document, shipment_id)


# The same bytes every time.

def test_the_bundle_does_not_depend_on_the_order_of_the_input(world):
    text = contrast_engine.bundle_json(json.dumps(world), _request())
    assert contrast_engine.bundle_json(json.dumps(world), _request()) == text
    reversed_input = copy.deepcopy(world)
    for value in reversed_input.values():
        if isinstance(value, list):
            value.reverse()
    for shipment in reversed_input["inbound"]:
        shipment["lines"].reverse()
    assert contrast_engine.bundle_json(json.dumps(reversed_input), _request()) == text


def test_the_bundle_is_the_same_in_an_isolated_child(world):
    code = ("import sys; sys.path.insert(0, sys.argv[1]); import contrast_engine; "
            "print(contrast_engine.bundle_json(sys.argv[2], sys.argv[3]))")
    done = subprocess.run([sys.executable, "-I", "-c", code, str(PYTHON_DIR), json.dumps(world), _request()],
                          env={}, capture_output=True, text=True, timeout=60)
    assert done.returncode == 0, done.stderr
    assert done.stdout.rstrip("\n") == contrast_engine.bundle_json(json.dumps(world), _request())
