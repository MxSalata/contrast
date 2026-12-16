"""Where a short part runs out in the queue: figures_json's runOut, on small hand-made inputs.

Orders of one basket PROD001 each, one unit of PART001 and one of PART002,
committed on successive days so that their queue positions follow their ids.
PART002 is always plentiful; PART001 is what runs out.
"""

import json

import pytest

import contrast_engine

P = "2026-12-11"
FAR = "2027-03-01 10:00:00"


def _orders(document, count, per_basket="1"):
    document["orders"] = [{"orderId": "O" + str(number), "customerId": "CUST001", "status": "Open",
                           "placedDate": "2026-12-01", "requestedShipDate": "2026-12-" + str(10 + number),
                           "committedShipDate": "2026-12-" + str(10 + number)} for number in range(1, count + 1)]
    document["orderLines"] = [{"lineId": order["orderId"] + "-10", "orderId": order["orderId"], "lineNumber": 10,
                               "basketId": "PROD001", "quantity": "1"} for order in document["orders"]]
    document["bom"] = [{"basketId": "PROD001", "partId": "PART001", "quantity": per_basket},
                       {"basketId": "PROD001", "partId": "PART002", "quantity": "1"}]


def _lot(lot_id, quantity, part="PART001", expiry=FAR):
    return {"lotId": lot_id, "partId": part, "quantity": quantity, "expiry": expiry}


@pytest.fixture
def world(blank):
    document = blank(P)
    _orders(document, 4)
    # 3 usable canes: L1 and L2 last long enough, LS is usable but too short-lived; LX has expired.
    document["lots"] = [_lot("L1", "1"), _lot("L2", "1", expiry="2027-02-01 10:00:00"),
                        _lot("LS", "1", expiry="2026-12-20 10:00:00"), _lot("LX", "5", expiry="2026-12-01 10:00:00"),
                        _lot("P2", "50", part="PART002")]
    return document


def _run_out(document):
    answer = json.loads(contrast_engine.figures_json(json.dumps(document)))
    assert answer["ok"] is True, answer
    return answer["result"]["runOut"]


def _plan(document):
    return json.loads(contrast_engine.plan_json(json.dumps(document)))["result"]


def test_a_short_part_runs_out_at_the_last_order_that_picks_it(world):
    plan = _plan(world)
    assert [order["state"] for order in plan["orders"]] == ["ready", "ready", "short", "short"]
    assert _run_out(world) == [{"partId": "PART001", "runOutPosition": 2, "runOutOrderId": "O2", "usableUnits": 3}]
    # A released order holds reservations, not picks: the position is the last order the plan picks for.
    world["releases"] = [{"releaseId": "R1", "orderIds": ["O1"]}]
    world["reservations"] = [{"releaseId": "R1", "orderId": "O1", "lotId": "L1", "quantity": "1"},
                             {"releaseId": "R1", "orderId": "O1", "lotId": "P2", "quantity": "1"}]
    plan = _plan(world)
    assert [order["state"] for order in plan["orders"]] == ["released", "ready", "short", "short"]
    assert _run_out(world) == [{"partId": "PART001", "runOutPosition": 2, "runOutOrderId": "O2", "usableUnits": 2}]


def test_the_position_is_the_largest_that_picks_the_part_even_after_a_short_order(world):
    # Three usable canes and orders of 1, 4 and 2 baskets: O1 takes one, O2 is short of 4 and takes nothing, so the
    # 2 left still serve O3 after it. The canes run out at O3, not at the last order before the first short one.
    world["lots"] = [_lot("L1", "3"), _lot("P2", "50", part="PART002")]
    for line, quantity in zip(world["orderLines"], ("1", "4", "2", "1")):
        line["quantity"] = quantity
    world["orders"] = world["orders"][:3]
    world["orderLines"] = world["orderLines"][:3]
    plan = _plan(world)
    assert [(order["orderId"], order["position"], order["state"]) for order in plan["orders"]] == [
        ("O1", 1, "ready"), ("O2", 2, "short"), ("O3", 3, "ready")]
    assert plan["summary"]["partsShort"] == ["PART001"]
    first_short = min(order["position"] for order in plan["orders"]
                      if any(blocker["partId"] == "PART001" for blocker in order["blockers"]))
    run_out = _run_out(world)
    assert run_out == [{"partId": "PART001", "runOutPosition": 3, "runOutOrderId": "O3", "usableUnits": 3}]
    assert run_out[0]["runOutPosition"] > first_short


def test_a_short_part_no_order_picks_has_a_null_position(world):
    _orders(world, 2, per_basket="4")
    plan = _plan(world)
    assert [order["state"] for order in plan["orders"]] == ["short", "short"]
    assert plan["summary"]["partsShort"] == ["PART001"]
    assert _run_out(world) == [{"partId": "PART001", "runOutPosition": None, "runOutOrderId": None,
                                "usableUnits": 3}]


def test_run_out_lists_only_short_parts(world):
    world["lots"].append(_lot("L3", "5"))
    plan = _plan(world)
    assert plan["summary"]["partsShort"] == []
    assert _run_out(world) == []
    # One unit of PART003 for four orders: O1 takes it and every later order is short of it, taking nothing,
    # so the canes last and only PART003 is listed.
    world["bom"].append({"basketId": "PROD001", "partId": "PART003", "quantity": "1"})
    world["lots"].append(_lot("Q1", "1", part="PART003"))
    world["lots"][-2]["quantity"] = "0"
    assert _plan(world)["summary"]["partsShort"] == ["PART003"]
    assert _run_out(world) == [{"partId": "PART003", "runOutPosition": 1, "runOutOrderId": "O1", "usableUnits": 1}]
