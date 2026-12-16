"""The bundles of one order and of one part, each on a small hand-made input.

The starting input: three open orders of one basket PROD001 each (one unit of
PART001 and one of PART002), committed overdue (O1), today (O2) and within
seven days (O3), and one closed order (O9). PART001 has lot L1 of 2 units
that every order may take, an expired lot LX, a lot LS that expires too soon
and an empty lot L0. PART002 has P2A (1 unit) and P2B (5 units), both
lasting. So O1 takes L1 and P2A, O2 takes L1 and P2B, and O3 finds nothing
left of PART001: it is short, taken by earlier orders, while its PART002
would come from P2B. Two shipments bring PART001: S1 (past its committed
date) and S2 (with a line of PART002 too); S3 brings PART002 only and S4 has
been delivered.
"""

import copy
import json

import pytest

import contrast_engine
from contrast_engine import canonical, evidence

P = "2026-12-11"
FAR = "2027-03-01 10:00:00"  # eligible for every order in these inputs
NULL_CONTEXT = {"episodeId": None, "episodeState": None}


def _order(order_id, committed, placed="2026-12-01", customer="CUST001", status="Open"):
    return {"orderId": order_id, "customerId": customer, "status": status, "placedDate": placed,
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


@pytest.fixture
def world(blank):
    document = blank(P)
    document["orders"] = [_order("O1", "2026-12-10"), _order("O2", P), _order("O3", "2026-12-15", customer="CUST002"),
                          _order("O9", "2026-12-12", status="Closed")]
    document["orderLines"] = [_line(order["orderId"]) for order in document["orders"]]
    document["bom"] = [{"basketId": "PROD001", "partId": "PART001", "quantity": "1"},
                       {"basketId": "PROD001", "partId": "PART002", "quantity": "1"}]
    document["lots"] = [_lot("L1", "2"), _lot("L0", "0", expiry="2027-02-01 10:00:00"),
                        _lot("LX", "5", expiry="2026-12-01 10:00:00"), _lot("LS", "4", expiry="2026-12-20 10:00:00"),
                        _lot("P2A", "1", part="PART002", expiry="2027-02-01 10:00:00"),
                        _lot("P2B", "5", part="PART002")]
    document["inbound"] = [
        _shipment("S2", [("PART002", "1"), ("PART001", "5")], "2026-12-12 00:00:00", "2026-12-13 08:00:00",
                  supplier="SUP-2"),
        _shipment("S1", [("PART001", "3")], "2026-12-09 00:00:00", "2026-12-08 08:00:00"),
        _shipment("S3", [("PART002", "7")], "2026-12-10 00:00:00", "2026-12-10 08:00:00", supplier="SUP-3"),
        _shipment("S4", [("PART001", "9")], "2026-12-05 00:00:00", "2026-12-04 08:00:00", status="Delivered"),
    ]
    document["catalogue"] = {"customers": {"CUST002": "Lakeside Grocer"}, "baskets": {"PROD001": "Winter Basket"},
                             "parts": {"PART001": "Candy Canes"}, "suppliers": {"SUP-1": "North Mill"}}
    return document


def _request(subject, kind="order", effects_given=(), context=NULL_CONTEXT):
    return json.dumps({"kind": kind, "subjectId": subject, "context": context, "effects": list(effects_given)})


def _answer(document, request):
    text = contrast_engine.bundle_json(json.dumps(document), request)
    assert text == canonical.canonical_text(json.loads(text))
    return json.loads(text)


def _result(document, request):
    answer = _answer(document, request)
    assert answer["ok"] is True, answer
    return answer["result"]


def _facts(bundle):
    return {fact["factId"]: fact for fact in bundle["facts"]}


def _fields(fact):
    return {key: value for key, value in fact.items() if key not in ("factId", "type")}


# The order bundle.

def test_an_order_bundle_holds_its_lines_parts_lots_and_skips(world):
    result = _result(world, _request("O3"))
    bundle = result["bundle"]
    facts = _facts(bundle)
    sections = bundle["sections"]
    assert (bundle["bundleSchema"], bundle["kind"], bundle["subjectId"], bundle["planningDate"]) == (
        "contrast-evidence/1", "order", "O3", P)

    assert sections["order"] == ["order:O3"]
    assert _fields(facts["order:O3"]) == {
        "orderId": "O3", "customerId": "CUST002", "name": "Lakeside Grocer", "status": "Open",
        "placedDate": "2026-12-01", "requestedShipDate": "2026-12-15", "committedShipDate": "2026-12-15",
        "dueGroup": "next_7_days", "position": 3, "state": "short", "shipDateForPlanning": "2026-12-15",
        "boundary": "2027-01-05", "remainingBaskets": 1, "primaryBlocker": "PART001"}

    assert sections["lines"] == ["line:O3-10"]
    assert _fields(facts["line:O3-10"]) == {
        "lineId": "O3-10", "orderId": "O3", "lineNumber": 10, "basketId": "PROD001", "name": "Winter Basket",
        "ordered": 1, "shipped": 0, "remaining": 1,
        "recipe": [{"partId": "PART001", "perBasket": 1}, {"partId": "PART002", "perBasket": 1}]}

    # The blocker first, then the met parts.
    assert sections["parts"] == ["part:PART001", "part:PART002"]
    assert _fields(facts["part:PART001"]) == {
        "partId": "PART001", "name": "Candy Canes", "needed": 1, "eligibleFreeAtStart": 2, "takenByEarlierOrders": 2,
        "availableAtTurn": 0, "shortfall": 1, "cause": "taken_by_earlier_orders", "picks": None, "wouldPick": None}

    # Every lot of a needed part that was passed over has a skip, and each lot fact is followed by its skip.
    assert sections["lots"] == [
        "lot:LX", "skip:O3/LX", "lot:LS", "skip:O3/LS", "lot:L0", "skip:O3/L0", "lot:L1", "skip:O3/L1",
        "lot:P2A", "skip:O3/P2A", "lot:P2B"]
    reasons = {fact["lotId"]: (fact["reason"], fact["freeQuantityAtStart"], fact["freeQuantityAtTurn"])
               for fact in bundle["facts"] if fact["type"] == "skip"}
    assert reasons == {"LX": ("expired", 5, 5), "LS": ("shelf_life_too_short", 4, 4), "L0": ("empty", 0, 0),
                       "L1": ("taken_by_earlier_orders", 2, 0), "P2A": ("taken_by_earlier_orders", 1, 0)}
    assert all(facts["skip:O3/" + lot_id]["orderId"] == "O3" for lot_id in reasons)
    assert _fields(facts["lot:L1"]) == {
        "lotId": "L1", "partId": "PART001", "lotKind": "supplied", "quantity": 2, "freeQuantity": 2, "expiry": FAR,
        "band": "eligible", "receiptId": None, "simulated": False}

    # The blocker's undelivered shipments, overdue first; S3 has no line of the blocker and S4 is delivered.
    assert sections["inbound"] == ["shipment:S1", "shipment:S2"]
    assert sections["effects"] == ["effect:S1", "effect:S2"]
    assert sections["suppliers"] == ["supplier:SUP-1/requested", "supplier:SUP-1/committed",
                                     "supplier:SUP-2/requested", "supplier:SUP-2/committed"]
    assert sections["rules"] == ["rule:overdueBasis", "rule:planningDate", "rule:priorityRule", "rule:shelfLifeDays",
                                 "rule:timeZone"]
    assert sections["shortage"] == [] and sections["options"] == []
    assert [effect["shipmentId"] for effect in result["computedEffects"]] == ["S1", "S2"]
    assert all(facts["effect:" + shipment_id]["computed"] is True for shipment_id in ("S1", "S2"))
    assert "gained" not in facts["effect:S1"] and "lost" not in facts["effect:S1"]


def test_a_met_part_of_a_blocked_order_shows_what_it_would_pick(world):
    world["lots"].append(_lot("P2C", "3", part="PART002", expiry="2027-02-15 10:00:00"))
    world["orderLines"][2]["quantity"] = "4"
    facts = _facts(_result(world, _request("O3"))["bundle"])
    part = facts["part:PART002"]
    # O1 takes P2A and O2 one unit of P2C, so at O3's turn P2C holds 2 and P2B 5: 4 units take 2 of each.
    assert (part["needed"], part["eligibleFreeAtStart"], part["availableAtTurn"], part["takenByEarlierOrders"]) == (
        4, 9, 7, 2)
    assert (part["shortfall"], part["cause"], part["picks"]) == (0, None, None)
    assert part["wouldPick"] == [{"partId": "PART002", "lotId": "P2C", "quantity": 2, "lotKind": "supplied"},
                                 {"partId": "PART002", "lotId": "P2B", "quantity": 2, "lotKind": "supplied"}]
    # Four canes need more than the 2 that last long enough: the order has no lasting stock, and still shows
    # what PART002 would take. Nothing is reserved: the plan's figures are the same after asking.
    assert facts["order:O3"]["state"] == "no_lasting_stock"
    assert facts["part:PART001"]["cause"] == "shelf_life" and facts["part:PART001"]["wouldPick"] is None
    plan = json.loads(contrast_engine.plan_json(json.dumps(world)))["result"]
    assert [order["state"] for order in plan["orders"]] == ["ready", "ready", "no_lasting_stock"]


def test_the_parts_list_its_blockers_in_their_order_before_the_met_parts(world):
    # One order of 2 baskets, each needing PART001, PART002 and PART003. PART001 is plentiful, PART002 has 1 of
    # the 2 units and PART003 none, so PART003 is the primary blocker although its id is the highest.
    world["orders"] = [world["orders"][2]]
    world["orderLines"] = [_line("O3", quantity="2")]
    world["bom"].append({"basketId": "PROD001", "partId": "PART003", "quantity": "1"})
    world["lots"] = [_lot("L1", "5"), _lot("P2B", "1", part="PART002"), _lot("P3", "0", part="PART003")]
    plan = json.loads(contrast_engine.plan_json(json.dumps(world)))["result"]
    assert [blocker["partId"] for blocker in plan["orders"][0]["blockers"]] == ["PART003", "PART002"]
    bundle = _result(world, _request("O3"))["bundle"]
    assert bundle["sections"]["parts"] == ["part:PART003", "part:PART002", "part:PART001"]
    # The lots follow the same order of parts: the empty lot of PART003, then the lot PART001 would take
    # (PART002's one unit is free but untaken, so it has neither a skip nor a place in a list).
    lots = [fact_id for fact_id in bundle["sections"]["lots"] if fact_id.startswith("lot:")]
    assert lots == ["lot:P3", "lot:L1"]


def test_a_ready_order_shows_its_picks_and_has_no_effects(world):
    result = _result(world, _request("O1"))
    bundle = result["bundle"]
    facts = _facts(bundle)
    assert facts["order:O1"]["state"] == "ready" and facts["order:O1"]["primaryBlocker"] is None
    assert facts["part:PART001"]["picks"] == [{"partId": "PART001", "lotId": "L1", "quantity": 1,
                                                "lotKind": "supplied"}]
    assert facts["part:PART002"]["picks"] == [{"partId": "PART002", "lotId": "P2A", "quantity": 1,
                                                "lotKind": "supplied"}]
    assert facts["part:PART001"]["wouldPick"] is None and facts["part:PART001"]["shortfall"] == 0
    assert (facts["part:PART001"]["eligibleFreeAtStart"], facts["part:PART001"]["availableAtTurn"],
            facts["part:PART001"]["takenByEarlierOrders"]) == (2, 2, 0)
    assert bundle["sections"]["lots"] == ["lot:LX", "skip:O1/LX", "lot:LS", "skip:O1/LS", "lot:L0", "skip:O1/L0",
                                          "lot:L1", "lot:P2A"]
    assert bundle["sections"]["inbound"] == [] and bundle["sections"]["effects"] == []
    assert bundle["sections"]["suppliers"] == [] and result["computedEffects"] == []
    computed = _result(world, _request("O3"))["computedEffects"][0]
    answer = _answer(world, _request("O1", effects_given=[computed]))
    assert answer["ok"] is False and answer["error"]["code"] == "bad_request", answer


def test_a_released_order_shows_its_reservations_as_picks(world):
    world["releases"] = [{"releaseId": "R1", "orderIds": ["O1"]}]
    world["reservations"] = [{"releaseId": "R1", "orderId": "O1", "lotId": "P2A", "quantity": "1"},
                             {"releaseId": "R1", "orderId": "O1", "lotId": "L1", "quantity": "1"}]
    world["receipts"] = [{"receiptId": "RC1", "shipmentId": "S3", "kind": "dock", "receivedOn": "2026-12-10",
                          "lines": [{"partId": "PART002", "quantity": "2", "expiryDate": "2027-04-01"}]}]
    result = _result(world, _request("O1"))
    bundle = result["bundle"]
    facts = _facts(bundle)
    assert facts["order:O1"]["state"] == "released"
    assert bundle["sections"]["parts"] == ["part:PART001", "part:PART002"]
    assert _fields(facts["part:PART001"]) == {
        "partId": "PART001", "name": "Candy Canes", "needed": 1, "eligibleFreeAtStart": None,
        "takenByEarlierOrders": None, "availableAtTurn": None, "shortfall": 0, "cause": None,
        "picks": [{"partId": "PART001", "lotId": "L1", "quantity": 1, "lotKind": "supplied"}], "wouldPick": None}
    assert facts["part:PART002"]["picks"] == [{"partId": "PART002", "lotId": "P2A", "quantity": 1,
                                                "lotKind": "supplied"}]
    assert bundle["sections"]["lots"] == ["lot:L1", "lot:P2A", "receipt:RC1"]
    assert facts["lot:L1"]["freeQuantity"] == 1
    assert not any(fact["type"] in ("skip", "shipment", "supplier", "effect") for fact in bundle["facts"])
    assert result["computedEffects"] == []


def test_thirteen_shipments_compute_twelve_in_their_order(world):
    world["inbound"] = []
    for number in range(1, 14):
        committed = "2026-12-" + str(12 + number) + " 00:00:00"
        world["inbound"].append(_shipment("S" + str(number).zfill(2), [("PART001", "1")], committed, committed))
    # The last by id is the one overdue: it comes first. Two share a date: the lower id first.
    world["inbound"][12]["committedDelivery"] = "2026-12-09 00:00:00"
    world["inbound"][5]["committedDelivery"] = world["inbound"][4]["committedDelivery"]
    result = _result(world, _request("O3"))
    bundle = result["bundle"]
    order = ["S13", "S01", "S02", "S03", "S04", "S05", "S06", "S07", "S08", "S09", "S10", "S11", "S12"]
    assert bundle["sections"]["effects"] == ["effect:" + shipment_id for shipment_id in order]
    assert bundle["sections"]["inbound"] == ["shipment:" + shipment_id for shipment_id in order]
    assert [effect["shipmentId"] for effect in result["computedEffects"]] == order[:12]
    facts = _facts(bundle)
    last = facts["effect:S12"]
    assert last["computed"] is False and last["ordersGained"] is None and last["gainedByDueGroup"] is None
    assert all(facts["effect:" + shipment_id]["computed"] is True for shipment_id in order[:12])
    # The uncomputed fact names no hypothetical lot; each computed one names the lot it was run with.
    assert "hypotheticalLots" in last and last["hypotheticalLots"] is None
    assert facts["effect:S11"]["hypotheticalLots"] == [{"lotId": "hypo.S11.PART001", "partId": "PART001", "quantity": 1}]
    assert all(facts["effect:" + shipment_id]["hypotheticalLots"] for shipment_id in order[:12])
    # Passing the twelve back computes nothing and gives the same bytes; one past the twelve is ignored.
    given = list(result["computedEffects"])
    extra = dict(given[0], shipmentId="S12")
    again = _result(world, _request("O3", effects_given=given + [extra]))
    assert again["computedEffects"] == []
    assert again["bundle"] == bundle


def test_a_part_bundle_past_twelve_shipments_names_no_lots_for_the_uncomputed(world):
    world["inbound"] = [_shipment("S" + str(number).zfill(2), [("PART001", "1"), ("PART002", "2")],
                                  "2026-12-" + str(12 + number) + " 00:00:00", "2026-12-" + str(12 + number) + " 00:00:00")
                        for number in range(1, 15)]
    result = _result(world, _request("PART001", kind="part"))
    facts = _facts(result["bundle"])
    order = ["S" + str(number).zfill(2) for number in range(1, 15)]
    assert result["bundle"]["sections"]["effects"] == ["effect:" + shipment_id for shipment_id in order]
    assert [effect["shipmentId"] for effect in result["computedEffects"]] == order[:12]
    for shipment_id in order[12:]:
        fact = facts["effect:" + shipment_id]
        assert fact["computed"] is False and "hypotheticalLots" in fact and fact["hypotheticalLots"] is None
        assert fact["ordersGained"] is None and fact["lostByDueGroup"] is None
    # A computed fact lists one lot per part of its shipment, by lot id, as the effect it came from.
    first = facts["effect:S01"]
    assert first["computed"] is True
    assert first["hypotheticalLots"] == [{"lotId": "hypo.S01.PART001", "partId": "PART001", "quantity": 1},
                                         {"lotId": "hypo.S01.PART002", "partId": "PART002", "quantity": 2}]
    assert result["computedEffects"][0]["hypotheticalLots"] == first["hypotheticalLots"]


def test_an_effect_outside_the_set_is_a_bad_request_for_order_and_part(world):
    computed = _result(world, _request("O3"))["computedEffects"][0]
    outside = dict(computed, shipmentId="S3")
    answer = _answer(world, _request("O3", effects_given=[outside]))
    assert answer["ok"] is False and answer["error"]["code"] == "bad_request", answer
    assert "S3" in answer["error"]["message"]
    computed = _result(world, _request("PART002", kind="part"))["computedEffects"][0]
    outside = dict(computed, shipmentId="S1")
    answer = _answer(world, _request("PART002", kind="part", effects_given=[outside]))
    assert answer["ok"] is False and answer["error"]["code"] == "bad_request", answer
    assert "S1" in answer["error"]["message"]


def test_an_order_that_is_not_open_is_not_found(world):
    for subject in ("O9", "NOPE"):
        answer = _answer(world, _request(subject))
        assert answer == {"ok": False, "error": {"code": "not_found",
                                                 "message": "order " + subject + " is not an open order of the input"}}


# The part bundle.

def test_a_part_bundle_holds_every_lot_of_the_part(world):
    world["receipts"] = [{"receiptId": "RC1", "shipmentId": "S1", "kind": "simulated", "receivedOn": "2026-12-10",
                          "lines": [{"partId": "PART001", "quantity": "2", "expiryDate": "2027-04-01"}]}]
    result = _result(world, _request("PART001", kind="part"))
    bundle = result["bundle"]
    facts = _facts(bundle)
    plan = json.loads(contrast_engine.plan_json(json.dumps(world)))["result"]
    row = next(row for row in plan["parts"] if row["partId"] == "PART001")
    assert _fields(facts["part:PART001"]) == dict(row, name="Candy Canes")
    # Every lot of the part first to expire first, the empty one too, then its receipts.
    assert bundle["sections"]["lots"] == ["lot:LX", "lot:LS", "lot:L0", "lot:L1", "lot:RC1.PART001",
                                          "receipt:RC1"]
    assert facts["lot:RC1.PART001"]["lotKind"] == "receipt" and facts["lot:RC1.PART001"]["simulated"] is True
    assert facts["receipt:RC1"]["simulated"] is True
    # S1 is received now, so only S2 is on the way.
    assert bundle["sections"]["inbound"] == ["shipment:S2"]
    assert bundle["sections"]["effects"] == ["effect:S2"]
    assert [effect["shipmentId"] for effect in result["computedEffects"]] == ["S2"]
    for name in ("order", "lines", "shortage", "options"):
        assert bundle["sections"][name] == []
    assert not any(fact["type"] == "skip" for fact in bundle["facts"])
    # A part that is not short is answered too; a basket id or an unknown part is not found.
    assert _result(world, _request("PART002", kind="part"))["bundle"]["subjectId"] == "PART002"
    for subject in ("PROD001", "PART099"):
        answer = _answer(world, _request(subject, kind="part"))
        assert answer == {"ok": False, "error": {"code": "not_found",
                                                 "message": "part " + subject + " is not in the input"}}


def test_the_sections_follow_the_display_order_constants(world):
    assert evidence.ORDER_SECTION_ORDER == ("order", "lines", "parts", "lots", "inbound", "effects", "suppliers",
                                            "rules")
    assert set(evidence.ORDER_SECTION_ORDER) <= set(evidence.SECTION_KEYS)
    bundle = _result(world, _request("O3"))["bundle"]
    assert sorted(bundle["sections"]) == sorted(evidence.SECTION_KEYS)
    filled = [name for name in evidence.SECTION_KEYS if bundle["sections"][name]]
    assert sorted(filled) == sorted(evidence.ORDER_SECTION_ORDER)
    listed = [fact_id for name in evidence.ORDER_SECTION_ORDER for fact_id in bundle["sections"][name]]
    assert sorted(listed) == [fact["factId"] for fact in bundle["facts"]]
    assert evidence.PART_SECTION_ORDER == ("parts", "lots", "inbound", "effects", "suppliers", "rules")
    bundle = _result(world, _request("PART001", kind="part"))["bundle"]
    filled = [name for name in evidence.SECTION_KEYS if bundle["sections"][name]]
    assert sorted(filled) == sorted(evidence.PART_SECTION_ORDER)
    listed = [fact_id for name in evidence.PART_SECTION_ORDER for fact_id in bundle["sections"][name]]
    assert sorted(listed) == [fact["factId"] for fact in bundle["facts"]]


def test_the_bundle_hash_covers_the_bundle_without_its_hash(world):
    bundle = _result(world, _request("O3"))["bundle"]
    rest = {key: value for key, value in bundle.items() if key != "bundleHash"}
    assert bundle["bundleHash"] == canonical.digest(rest)
    part = _result(world, _request("PART001", kind="part"))["bundle"]
    assert part["bundleHash"] == canonical.digest({key: value for key, value in part.items() if key != "bundleHash"})
    assert [fact["factId"] for fact in bundle["facts"]] == sorted(fact["factId"] for fact in bundle["facts"])
    # The context changes no byte of an order's bundle; a changed name changes the hash.
    other = _result(world, _request("O3", context={"episodeId": "x", "episodeState": "y"}))["bundle"]
    assert other == bundle
    renamed = copy.deepcopy(world)
    renamed["catalogue"]["customers"]["CUST002"] = "Lakeside Grocers"
    assert _result(renamed, _request("O3"))["bundle"]["bundleHash"] != bundle["bundleHash"]
