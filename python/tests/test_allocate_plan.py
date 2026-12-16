"""The allocation and the plan document, on small hand-made inputs with figures worked out by hand.

Planning date 2026-12-11 and a shelf life of 21 days throughout: an order shipping on the
planning date has the boundary 2027-01-01.
"""

import json

import pytest

import contrast_engine
from contrast_engine import allocate, canonical, lots, model, rules

P = "2026-12-11"


def _order(order_id, committed=P, placed="2026-12-01", status="Open"):
    return {"orderId": order_id, "customerId": "CUST001", "status": status, "placedDate": placed,
            "requestedShipDate": committed, "committedShipDate": committed}


def _line(order_id, basket, quantity, number=10):
    return {"lineId": order_id + "-" + str(number), "orderId": order_id, "lineNumber": number, "basketId": basket,
            "quantity": quantity}


def _lot(lot_id, part_id, quantity, expiry):
    return {"lotId": lot_id, "partId": part_id, "quantity": quantity, "expiry": expiry}


def _bom(basket, part_id, quantity):
    return {"basketId": basket, "partId": part_id, "quantity": quantity}


def _shipment(shipment_id, part_id, quantity, eta="2026-12-12 09:00:00", committed="2026-12-13 09:00:00"):
    return {"shipmentId": shipment_id, "supplierId": "SUP-0001", "status": "Shipped",
            "shipDate": "2026-12-08 09:00:00", "eta": eta, "requestedDelivery": committed,
            "committedDelivery": committed, "lines": [{"partId": part_id, "quantity": quantity}]}


def _reading(document):
    reading = model.read(json.dumps(document))
    assert reading.errors == []
    return reading


def _plan(document):
    answer = json.loads(contrast_engine.plan_json(json.dumps(document)))
    assert answer["ok"] is True, answer
    return answer["result"]


def _orders(plan):
    return {order["orderId"]: order for order in plan["orders"]}


def _two_part_input(blank):
    """O1 asks for 3 baskets of B1, each 2 of P1 and 1 of P2."""
    document = blank()
    document["orders"] = [_order("O1")]
    document["orderLines"] = [_line("O1", "B1", 3)]
    document["bom"] = [_bom("B1", "P1", 2), _bom("B1", "P2", 1)]
    document["lots"] = [
        _lot("L1", "P1", 4, "2027-01-05 10:00:00"),
        _lot("L2", "P1", 4, "2027-01-03 10:00:00"),
        _lot("L3", "P1", 10, "2026-12-20 10:00:00"),
        _lot("L4", "P2", 3, "2027-02-01 00:00:00"),
    ]
    return document


def test_a_ready_order_takes_its_need_in_first_to_expire_order(blank):
    plan = _plan(_two_part_input(blank))
    (order,) = plan["orders"]
    # P1 needs 6: lot L3 expires before the boundary, L2 (3 Jan) gives 4 and L1 (5 Jan) the other 2.
    assert order == {
        "orderId": "O1", "position": 1, "dueGroup": "today", "state": "ready", "committedShipDate": P,
        "placedDate": "2026-12-01", "shipDateForPlanning": P, "boundary": "2027-01-01", "remainingBaskets": 3,
        "picks": [
            {"partId": "P1", "lotId": "L2", "quantity": 4, "lotKind": "supplied"},
            {"partId": "P1", "lotId": "L1", "quantity": 2, "lotKind": "supplied"},
            {"partId": "P2", "lotId": "L4", "quantity": 3, "lotKind": "supplied"},
        ],
        "blockers": [], "primaryBlocker": None, "releaseId": None,
    }


def test_an_order_short_on_one_part_takes_nothing(blank):
    document = _two_part_input(blank)
    document["orders"].append(_order("O2", placed="2026-12-02"))
    document["orderLines"].append(_line("O2", "B2", 1))
    document["bom"].append(_bom("B2", "P1", 8))
    document["lots"][3]["quantity"] = 2
    plan = _plan(document)
    o1, o2 = plan["orders"]
    # O1 needs 3 of P2 and only 2 exist, so it takes none of P1 either; O2 then takes all 8 of P1.
    assert (o1["orderId"], o1["state"], o1["picks"]) == ("O1", "short", [])
    assert o1["blockers"] == [{"partId": "P2", "needed": 3, "availableAtTurn": 2, "shortfall": 1,
                               "cause": "no_free_stock"}]
    assert o1["primaryBlocker"] == "P2"
    assert (o2["orderId"], o2["state"]) == ("O2", "ready")
    assert [(pick["lotId"], pick["quantity"]) for pick in o2["picks"]] == [("L2", 4), ("L1", 4)]


def _three_causes_input(blank):
    document = blank()
    document["orders"] = [
        _order("O1", committed="2026-12-10"),
        _order("O2"),
        _order("O3", committed="2026-12-18"),
        _order("O4", committed="2026-12-21"),
    ]
    document["orderLines"] = [_line("O1", "B1", 1), _line("O2", "B1", 1), _line("O3", "B2", 1),
                              _line("O4", "B3", 1)]
    document["bom"] = [_bom("B1", "P1", 5), _bom("B2", "P2", 4), _bom("B3", "P3", 2)]
    document["lots"] = [
        _lot("L1", "P1", 5, "2027-02-01 00:00:00"),
        _lot("L2", "P2", 3, "2027-02-01 00:00:00"),
        _lot("L3", "P2", 9, "2027-01-05 00:00:00"),
        _lot("L4", "P3", 4, "2027-02-01 00:00:00"),
    ]
    document["releases"] = [{"releaseId": "rel-1-1", "orderIds": ["O9"]}]
    document["reservations"] = [{"releaseId": "rel-1-1", "orderId": "O9", "lotId": "L4", "quantity": 3}]
    return document


def test_each_cause_and_the_state_it_gives(blank):
    orders = _orders(_plan(_three_causes_input(blank)))
    assert orders["O1"]["state"] == "ready"
    # O2 needs 5 of P1; all 5 were free at the start, and O1 took them.
    assert orders["O2"]["state"] == "short"
    assert orders["O2"]["blockers"] == [{"partId": "P1", "needed": 5, "availableAtTurn": 0, "shortfall": 5,
                                         "cause": "taken_by_earlier_orders"}]
    # O3 ships 18 Dec, boundary 8 Jan: 12 of P2 are usable but only L2's 3 last long enough.
    assert orders["O3"]["boundary"] == "2027-01-08"
    assert orders["O3"]["state"] == "no_lasting_stock"
    assert orders["O3"]["blockers"] == [{"partId": "P2", "needed": 4, "availableAtTurn": 3, "shortfall": 1,
                                         "cause": "shelf_life"}]
    # O4 needs 2 of P3; a release holds 3 of L4's 4.
    assert orders["O4"]["blockers"] == [{"partId": "P3", "needed": 2, "availableAtTurn": 1, "shortfall": 1,
                                         "cause": "no_free_stock"}]
    assert [order["dueGroup"] for order in orders.values()] == ["overdue", "today", "next_7_days", "later"]


def test_a_released_order_takes_nothing_and_keeps_its_place(blank):
    document = blank()
    document["orders"] = [_order("O1"), _order("O2", placed="2026-12-02")]
    document["orderLines"] = [_line("O1", "B1", 2), _line("O2", "B1", 2)]
    document["bom"] = [_bom("B1", "P1", 1)]
    document["lots"] = [_lot("L1", "P1", 3, "2027-02-01 00:00:00")]
    document["releases"] = [{"releaseId": "rel-1-1", "orderIds": ["O1"]}]
    document["reservations"] = [{"releaseId": "rel-1-1", "orderId": "O1", "lotId": "L1", "quantity": 2}]
    plan = _plan(document)
    o1, o2 = plan["orders"]
    assert (o1["orderId"], o1["position"], o1["state"], o1["dueGroup"], o1["releaseId"]) == (
        "O1", 1, "released", "today", "rel-1-1")
    assert (o1["picks"], o1["blockers"], o1["primaryBlocker"], o1["remainingBaskets"]) == ([], [], None, 2)
    # One unit is free after the release, and O2 needs two: no free stock.
    assert (o2["position"], o2["state"]) == (2, "short")
    assert o2["blockers"][0]["cause"] == "no_free_stock"
    assert plan["summary"]["byState"][3] == {"state": "released", "orders": 1, "baskets": 2}
    assert plan["summary"]["stock"]["reserved"] == 2
    (part,) = plan["parts"]
    assert (part["demandOpen"], part["demandDueNow"]) == (2, 2)


def test_a_receipt_lot_is_stock_and_is_taken_like_any_lot(blank):
    document = blank()
    document["orders"] = [_order("O1")]
    document["orderLines"] = [_line("O1", "B1", 3)]
    document["bom"] = [_bom("B1", "P1", 1)]
    document["lots"] = [_lot("L1", "P1", 1, "2027-03-01 00:00:00")]
    document["inbound"] = [_shipment("S1", "P1", 5)]
    document["receipts"] = [{"receiptId": "rc-1-1", "shipmentId": "S1", "kind": "simulated",
                             "receivedOn": P, "lines": [{"partId": "P1", "quantity": 5, "expiryDate": "2027-02-01"}]}]
    plan = _plan(document)
    (order,) = plan["orders"]
    assert order["picks"] == [{"partId": "P1", "lotId": "rc-1-1.P1", "quantity": 3, "lotKind": "receipt"}]
    assert plan["summary"]["stock"]["onHand"] == 6
    assert plan["summary"]["stock"]["lots"] == 2
    # The received shipment is no longer inbound.
    assert rules.inbound_records(_reading(document).document) == []


def test_a_hypothetical_lot_comes_last_counts_as_usable_and_is_never_stock(blank):
    document = blank()
    document["orders"] = [_order("O1"), _order("O2", placed="2026-12-02")]
    document["orderLines"] = [_line("O1", "B1", 3), _line("O2", "B1", 2)]
    document["bom"] = [_bom("B1", "P1", 1)]
    document["lots"] = [_lot("L1", "P1", 2, "2099-12-31 23:59:59"), _lot("L0", "P1", 50, "2026-12-01 00:00:00")]
    reading = _reading(document)
    base = allocate.allocation(reading)
    # Without it O1 needs 3 and only 2 are usable, so O2 takes those 2.
    assert [record["state"] for record in base.orders] == ["short", "ready"]
    assert base.by_order["O1"]["blockers"][0]["cause"] == "no_free_stock"
    hypothetical = lots.hypothetical_lot("S1", "P1", 4)
    run = allocate.allocation(reading, hypothetical_lots=[hypothetical])
    assert run.hypothetical == ["hypo.S1.P1"]
    # O1 takes L1's 2 first, even though L1 expires in 2099, then 1 from the hypothetical lot.
    assert run.by_order["O1"]["picks"] == [
        {"partId": "P1", "lotId": "L1", "quantity": 2, "lotKind": "supplied"},
        {"partId": "P1", "lotId": "hypo.S1.P1", "quantity": 1, "lotKind": "hypothetical"},
    ]
    assert run.by_order["O2"]["picks"] == [
        {"partId": "P1", "lotId": "hypo.S1.P1", "quantity": 2, "lotKind": "hypothetical"}]
    turn = allocate.order_turn(run, "O2")["P1"]
    assert (turn["usable"], turn["eligible"], turn["availableAtTurn"]) == (6, 6, 3)
    assert turn["pool"] == {"L0": 50, "L1": 0, "hypo.S1.P1": 3}
    assert run.free_at_start["hypo.S1.P1"] == 4 and run.pool_after["hypo.S1.P1"] == 1
    stock = rules.stock_picture(list(run.lots.values()), {}, P, 21)
    assert (stock["onHand"], stock["lots"]) == (52, 2)
    with pytest.raises(ValueError):
        allocate.plan_document(run)
    with pytest.raises(ValueError):
        allocate.allocation(reading, hypothetical_lots=[dict(hypothetical, lotKind="supplied")])
    with pytest.raises(ValueError):
        allocate.allocation(reading, hypothetical_lots=[hypothetical, hypothetical])


def _shortage_input(blank, released=False):
    """O1 takes the only 2 units of P1; O2 then needs 1 and O3 needs 4 of P1 and 1 of P2."""
    document = blank()
    document["orders"] = [_order("O1"), _order("O2", placed="2026-12-02"), _order("O3", committed="2026-12-30")]
    document["orderLines"] = [_line("O1", "B1", 2), _line("O2", "B1", 1), _line("O3", "B2", 1)]
    document["bom"] = [_bom("B1", "P1", 1), _bom("B2", "P1", 4), _bom("B2", "P2", 1)]
    document["lots"] = [_lot("L1", "P1", 2, "2027-02-01 00:00:00"), _lot("L2", "P2", 9, "2027-03-01 00:00:00")]
    document["inbound"] = [_shipment("S2", "P1", 30, eta=None, committed="2026-12-15 09:00:00"),
                           _shipment("S1", "P1", 20)]
    if released:
        document["releases"] = [{"releaseId": "rel-1-1", "orderIds": ["O1"]}]
        document["reservations"] = [{"releaseId": "rel-1-1", "orderId": "O1", "lotId": "L1", "quantity": 2}]
    return document


def test_the_decision_digest_of_a_short_part(blank):
    plan = _plan(_shortage_input(blank))
    parts = {part["partId"]: part for part in plan["parts"]}
    expected = canonical.digest({
        "partId": "P1",
        "rulesHash": plan["rulesHash"],
        "blockedOrders": [
            {"orderId": "O2", "needed": 1, "shortfall": 1, "causeClass": "shortage"},
            {"orderId": "O3", "needed": 4, "shortfall": 4, "causeClass": "shortage"},
        ],
        "inbound": [
            {"shipmentId": "S1", "quantity": 20, "committedDelivery": "2026-12-13", "eta": "2026-12-12"},
            {"shipmentId": "S2", "quantity": 30, "committedDelivery": "2026-12-15", "eta": None},
        ],
        "receipts": [],
    })
    assert parts["P1"]["short"] is True
    assert parts["P1"]["decisionDigest"] == expected
    assert (parts["P2"]["short"], parts["P2"]["decisionDigest"]) == (False, None)
    assert plan["summary"]["partsShort"] == ["P1"]
    p1 = parts["P1"]
    assert (p1["ordersBlocked"], p1["ordersOnlyBlocker"], p1["ordersBlockedShortage"], p1["unitsShort"]) == (
        2, 2, 2, 5)
    assert p1["shortageByDueGroup"] == {"overdue": 0, "today": 1, "next7Days": 0, "later": 1}
    assert (p1["demandOpen"], p1["demandDueNow"]) == (7, 3)
    assert parts["P2"]["ordersBlocked"] == 0


def test_a_release_that_leaves_the_blocked_orders_alone_keeps_the_decision_digest(blank):
    before = _plan(_shortage_input(blank))
    after = _plan(_shortage_input(blank, released=True))
    # The release holds the 2 units O1 would have taken: O2 and O3 keep needed and
    # shortfall, and O2's cause becomes no free stock, as O3's already was.
    assert [blocker["cause"] for order in after["orders"] for blocker in order["blockers"]] == [
        "no_free_stock", "no_free_stock"]
    assert after["parts"][0]["decisionDigest"] == before["parts"][0]["decisionDigest"]
    assert after["planDigest"] != before["planDigest"]
    changed = _shortage_input(blank)
    changed["orderLines"][1]["quantity"] = 2
    assert _plan(changed)["parts"][0]["decisionDigest"] != before["parts"][0]["decisionDigest"]


def test_the_plan_digest_is_over_the_rules_and_each_order(blank):
    plan = _plan(_shortage_input(blank))
    expected = canonical.digest({
        "rulesHash": plan["rulesHash"],
        "orders": [
            {"orderId": "O1", "position": 1, "state": "ready",
             "picks": [{"partId": "P1", "lotId": "L1", "quantity": 2}], "blockers": []},
            {"orderId": "O2", "position": 2, "state": "short", "picks": [],
             "blockers": [{"partId": "P1", "needed": 1, "availableAtTurn": 0, "shortfall": 1,
                           "cause": "taken_by_earlier_orders"}]},
            {"orderId": "O3", "position": 3, "state": "short", "picks": [],
             "blockers": [{"partId": "P1", "needed": 4, "availableAtTurn": 0, "shortfall": 4,
                           "cause": "no_free_stock"}]},
        ],
    })
    assert plan["planDigest"] == expected


def test_the_plan_document_has_exactly_its_fields(blank):
    document = _shortage_input(blank)
    plan = _plan(document)
    reading = _reading(document)
    assert sorted(plan) == ["engineVersion", "inputsHash", "notices", "orders", "parts", "planDigest", "rulesHash",
                            "schemaVersion", "settings", "summary"]
    assert plan["schemaVersion"] == "contrast-engine-plan/1"
    assert plan["engineVersion"] == contrast_engine.ENGINE_VERSION
    assert plan["inputsHash"] == canonical.inputs_hash(reading.document)
    assert plan["rulesHash"] == canonical.rules_hash(reading.document["settings"], contrast_engine.ENGINE_VERSION)
    assert plan["settings"] == reading.document["settings"]
    summary = plan["summary"]
    assert sorted(summary) == ["byDueGroup", "byState", "openOrders", "partsShort", "pastCommittedOrders",
                               "remainingBaskets", "stock"]
    assert (summary["openOrders"], summary["remainingBaskets"], summary["pastCommittedOrders"]) == (3, 4, 0)
    assert summary["byState"] == [
        {"state": "ready", "orders": 1, "baskets": 2}, {"state": "short", "orders": 2, "baskets": 2},
        {"state": "no_lasting_stock", "orders": 0, "baskets": 0}, {"state": "released", "orders": 0, "baskets": 0}]
    assert [row["dueGroup"] for row in summary["byDueGroup"]] == ["overdue", "today", "next_7_days", "later"]
    today = summary["byDueGroup"][1]
    assert (today["orders"], today["baskets"]) == (2, 3)
    assert [row["state"] for row in today["byState"]] == ["ready", "short", "no_lasting_stock", "released"]
    assert summary["stock"] == {"onHand": 11, "reserved": 0, "expired": 0, "insideWindow": 0, "eligible": 11,
                                "noExpiry": 0, "boundaryDate": "2027-01-01", "lots": 2}
    for order in plan["orders"]:
        assert sorted(order) == sorted(["orderId", "position", "dueGroup", "state", "committedShipDate",
                                        "placedDate", "shipDateForPlanning", "boundary", "remainingBaskets", "picks",
                                        "blockers", "primaryBlocker", "releaseId"])
    for part in plan["parts"]:
        assert sorted(part) == sorted(["partId", "stock", "demandOpen", "demandDueNow", "ordersBlocked",
                                       "ordersOnlyBlocker", "ordersBlockedShelfLife", "ordersBlockedShortage",
                                       "shortageByDueGroup", "unitsShort", "short", "decisionDigest"])
    assert [part["partId"] for part in plan["parts"]] == ["P1", "P2"]
    assert plan["notices"] == []


def test_the_same_input_in_any_order_gives_the_same_bytes(blank):
    document = _three_causes_input(blank)
    document["orders"].append(_order("O5", committed="2026-12-21", placed="2026-11-01"))
    document["orderLines"] += [_line("O5", "B1", 1), _line("O5", "B3", 1, number=20)]
    forward = contrast_engine.plan_json(json.dumps(document))
    for table in ("orders", "orderLines", "bom", "lots", "reservations"):
        document[table] = list(reversed(document[table]))
    document["settings"] = dict(reversed(list(document["settings"].items())))
    assert contrast_engine.plan_json(json.dumps(document)) == forward
    assert json.loads(forward)["ok"] is True


def test_quantities_stay_exact_however_large(blank):
    big = 10 ** 30
    document = blank()
    document["orders"] = [_order("O1"), _order("O2", placed="2026-12-02")]
    document["orderLines"] = [_line("O1", "B1", str(big)), _line("O2", "B2", 2)]
    document["bom"] = [_bom("B1", "P1", 3), _bom("B2", "P1", 1)]
    document["lots"] = [_lot("L1", "P1", str(3 * big + 1), "2027-02-01 00:00:00"),
                        _lot("L2", "P1", 1, "2027-02-02 00:00:00")]
    plan = _plan(document)
    o1, o2 = plan["orders"]
    assert o1["picks"] == [{"partId": "P1", "lotId": "L1", "quantity": 3 * big, "lotKind": "supplied"}]
    assert o2["picks"] == [{"partId": "P1", "lotId": "L1", "quantity": 1, "lotKind": "supplied"},
                           {"partId": "P1", "lotId": "L2", "quantity": 1, "lotKind": "supplied"}]
    assert plan["summary"]["remainingBaskets"] == big + 2


def test_the_boundary_day_counts_unless_the_setting_says_too_soon(blank):
    document = blank()
    document["orders"] = [_order("O1")]
    document["orderLines"] = [_line("O1", "B1", 1)]
    document["bom"] = [_bom("B1", "P1", 1)]
    document["lots"] = [_lot("L1", "P1", 5, "2027-01-01 11:05:00")]
    reading = _reading(document)
    inclusive = allocate.plan(reading)
    too_soon = json.loads(json.dumps(document))
    too_soon["settings"]["shelfLifeLastDay"] = "too_soon"
    exclusive = allocate.plan(_reading(too_soon))
    assert inclusive["orders"][0]["state"] == "ready"
    assert exclusive["orders"][0]["state"] == "no_lasting_stock"
    assert exclusive["orders"][0]["blockers"][0]["cause"] == "shelf_life"
    assert (inclusive["summary"]["stock"]["eligible"], exclusive["summary"]["stock"]["eligible"]) == (5, 0)
    assert inclusive == _plan(document)


def test_what_each_turn_recorded(blank):
    reading = _reading(_shortage_input(blank, released=False))
    run = allocate.allocation(reading)
    assert allocate.order_turn(run, "O1") == {
        "P1": {"needed": 2, "usable": 2, "eligible": 2, "availableAtTurn": 2, "pool": {"L1": 2}}}
    assert allocate.order_turn(run, "O3") == {
        "P1": {"needed": 4, "usable": 2, "eligible": 2, "availableAtTurn": 0, "pool": {"L1": 0}},
        "P2": {"needed": 1, "usable": 9, "eligible": 9, "availableAtTurn": 9, "pool": {"L2": 9}},
    }
    # The record is a copy: changing it changes nothing the run holds.
    allocate.order_turn(run, "O3")["P1"]["pool"]["L1"] = 7
    assert run.turns["O3"]["P1"]["pool"] == {"L1": 0}
    (status,) = allocate.lot_statuses_at_turn(run, "O2", "P1")
    assert (status["lot"]["lotId"], status["status"], status["freeQuantityAtStart"],
            status["freeQuantityAtTurn"]) == ("L1", "taken_by_earlier_orders", 2, 0)
    with pytest.raises(KeyError):
        allocate.order_turn(run, "O9")
    released = allocate.allocation(_reading(_shortage_input(blank, released=True)))
    assert allocate.order_turn(released, "O1") == {}
    assert released.by_order["O1"]["need"] == {}
    assert run.by_order["O3"]["need"] == {"P1": 4, "P2": 1}
    assert [record["status"] for record in run.orders] == ["Open", "Open", "Open"]


def test_a_plan_that_breaks_its_own_checks_is_refused(blank):
    reading = _reading(_shortage_input(blank))
    run = allocate.allocation(reading)
    run.orders[0]["picks"][0]["quantity"] = 3
    with pytest.raises(allocate.InvariantError):
        allocate.plan_document(run)
    run = allocate.allocation(reading)
    run.orders[0]["boundary"] = "2027-02-02"
    with pytest.raises(allocate.InvariantError):
        allocate.plan_document(run)
    run = allocate.allocation(reading)
    run.orders[0]["remainingBaskets"] = 5
    with pytest.raises(allocate.InvariantError):
        allocate.plan_document(run)


def test_a_breach_of_the_rules_gives_no_plan(blank):
    document = _shortage_input(blank)
    document["orderLines"].append(_line("O1", "B9", 1, number=20))
    reading = _reading(document)
    with pytest.raises(allocate.RulesDataError) as raised:
        allocate.allocation(reading)
    assert raised.value.errors == [{"code": "missing_bom", "table": "orderLines", "id": "O1-20",
                                    "field": "basketId", "value": "B9"}]
    answer = json.loads(contrast_engine.plan_json(json.dumps(document)))
    assert answer == {"ok": False, "error": {"code": "data_error",
                                             "message": "The input breaks 1 rule(s) of the data.",
                                             "errors": raised.value.errors}}
