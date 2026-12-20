"""The conditional effect of each undelivered shipment through effect_json, held to the reference.

One shipment per call, on F3, the Friday snapshot; and today's 117 packs of canes with the late 440 received together,
through effect_together, held to the reference's own calculation under both readings of the shelf life's last day.
The expected effect of every shipment is extras.json effects, by shipment id, put in the answer's shape; board.json
gives the six counts of what a shipment frees for the shipments it has them for. A shipment's lots are expected, never
stock: the effect is the plan run again with one hypothetical lot per part of the shipment.
"""

import functools
import importlib.util
import json

import pytest

from conftest import FRIDAY, REFERENCE, build_input, clean_reading, counts as counts_reading, too_soon
from contrast_engine import allocate, effects, lots
from test_evidence import (EFFECT_COUNTS, EFFECT_FIELDS, GINGERBREAD, LOST_BY_PART_FIELDS, OVERDUE_CANES,
                           TODAYS_CANES, assert_same_keys, compare, friday_text, index, lost_by_part, nonempty,
                           ok_result, plan_result, reference_effect, refusal)

ANSWER_FIELDS = EFFECT_FIELDS | {"gained", "lost"}
# Four more shipments whose whole-shipment effect board.json gives, besides the overdue one.
NAMED_SHIPMENTS = ("a4d7b9fc-95b6-4c94-b1f9-dbc8a34f44d0", "cbe56f78-404e-4c9c-9dae-1df0fc329629",
                   "5b2b1e26-e10d-48fc-90d2-22e30e4f4551", "190f9f52-8de6-4678-932d-a945ba701d12")
# The shipment whose hypothetical lots move orders between the two kinds of not ready.
MOVES_OTHERS = "5b2b1e26-e10d-48fc-90d2-22e30e4f4551"
DEMONSTRATION_ORDER = "ee05a91c-f442-4a86-847b-0d0cd7c277d9"
NOT_READY = ("short", "no_lasting_stock")
# The two readings of the shelf life's last day.
COUNTS, TOO_SOON = "counts", "too_soon"
# What effect_together answers besides effect()'s fields: the ids in place of the one id.
TOGETHER_FIELDS = ANSWER_FIELDS - {"shipmentId"} | {"shipmentIds"}
# The fields of an effect the reference also computes, and so compares whole.
SHARED_FIELDS = ("hypotheticalLots", "gainedByDueGroup", "lostByDueGroup", "gained", "lost") + EFFECT_COUNTS


def effect_request(shipment_id):
    return json.dumps({"shipmentId": shipment_id})


def effect_answer(shipment_id, text=None):
    answer = ok_result("effect_json", friday_text() if text is None else text, effect_request(shipment_id))
    assert set(answer) == ANSWER_FIELDS, shipment_id + ": the answer's keys are " + repr(sorted(answer))
    return answer


def what_it_frees(board, shipment_id):
    frees = index(board["inbound"], "shipment", "board.json inbound")[shipment_id]["whatItFrees"]
    assert frees is not None, shipment_id + ": board.json gives no whatItFrees"
    return frees


def counts(answer):
    return {count: answer[count] for count in EFFECT_COUNTS[:6]}


def effect_run_states(answer):
    """The state of every order in the plan run with the answer's hypothetical lots, by the allocation itself."""
    reading = clean_reading(build_input(FRIDAY))
    made = [lots.hypothetical_lot(answer["shipmentId"], lot["partId"], lot["quantity"])
            for lot in nonempty(answer["hypotheticalLots"], "the hypothetical lots")]
    # A run with hypothetical lots is never a plan of record, so its order records are read as the run keeps them.
    return dict(allocate.allocation(reading, hypothetical_lots=made).by_order)


# Every shipment.

def test_every_inbound(board, extras):
    shipments = index(board["inbound"], "shipment", "board.json inbound")
    stored = index(extras["effects"], "shipmentId", "extras.json effects")
    assert_same_keys(shipments, stored, "the undelivered shipments of the two reference files")
    answers = {shipment_id: effect_answer(shipment_id) for shipment_id in sorted(shipments)}
    compare({shipment_id: reference_effect(board, extras, shipment_id) for shipment_id in shipments}, answers,
            "the effect of each undelivered shipment")
    for shipment_id, answer in answers.items():
        assert answer["computed"] is True, shipment_id
        assert answer["netOrders"] == answer["ordersGained"] - answer["ordersLost"], shipment_id
        assert answer["netBaskets"] == answer["basketsGained"] - answer["basketsLost"], shipment_id
    freeing = nonempty([shipment_id for shipment_id in sorted(shipments) if shipments[shipment_id]["whatItFrees"]
                        is not None], "the shipments board.json gives what they free for")
    compare({shipment_id: shipments[shipment_id]["whatItFrees"] for shipment_id in freeing},
            {shipment_id: counts(answers[shipment_id]) for shipment_id in freeing},
            "the effects' counts against board.json")
    # The reference records that its two files agree on every shipment they both give.
    assert extras["meta"]["crossChecks"]["effectsDisagreeingWithBoard"] == []


# Named shipments.

def test_the_overdue_cane_shipment_frees_the_orders_board_json_gives(board):
    answer = effect_answer(OVERDUE_CANES)
    compare(what_it_frees(board, OVERDUE_CANES), counts(answer), "the effect of the overdue cane shipment")
    parts = {line["part"] for line in index(board["inbound"], "shipment", "board.json inbound")[OVERDUE_CANES]["lines"]}
    # Every line of the shipment becomes one hypothetical lot of its part.
    assert {lot["partId"] for lot in answer["hypotheticalLots"]} == parts and len(parts) > 1


def test_the_overdue_cane_shipment_by_due_group_and_the_orders_it_costs(board, extras):
    answer = effect_answer(OVERDUE_CANES)
    stored = index(extras["effects"], "shipmentId", "extras.json effects")[OVERDUE_CANES]
    compare({"gainedByDueGroup": stored["gainedByDueGroup"], "lostByDueGroup": stored["lostByDueGroup"],
             "stateChangedOther": stored["stateChangedOther"]},
            {key: answer[key] for key in ("gainedByDueGroup", "lostByDueGroup", "stateChangedOther")},
            "the overdue cane shipment by due group")
    assert DEMONSTRATION_ORDER in {entry["orderId"] for entry in answer["gained"]}
    lost = nonempty(answer["lost"], "the orders the shipment costs")
    want = index(stored["lost"], "orderId", "the reference's lost orders")
    compare({order_id: entry["blockingParts"] for order_id, entry in want.items()},
            {entry["orderId"]: entry["blockingParts"] for entry in lost}, "what blocks each order it costs")
    # The reference has every order it costs due later and blocked by one part, the same one.
    assert {entry["dueGroup"] for entry in lost} == {"later"}
    assert len({tuple(entry["blockingParts"]) for entry in lost}) == 1 and len(lost[0]["blockingParts"]) == 1


def test_the_overdue_cane_shipment_leaves_its_lost_orders_short_of_gingerbread(board, extras):
    answer = effect_answer(OVERDUE_CANES)
    stored = index(extras["effects"], "shipmentId", "extras.json effects")[OVERDUE_CANES]
    # The reference's own lost orders, grouped by the part that blocks each, as many as its board names (10 when the
    # last day counts, 9 when it is too soon).
    lost = next(row["whatItFrees"]["ordersLost"] for row in board["inbound"] if row["shipment"] == OVERDUE_CANES)
    want = lost_by_part(nonempty(stored["lost"], "the reference's lost orders"))
    assert [entry["partId"] for entry in want] == [GINGERBREAD], want
    assert want[0]["orders"] == stored["ordersLost"] == lost, want
    assert want[0]["baskets"] == stored["basketsLost"], want
    got = answer["lostByPart"]
    assert isinstance(got, list) and len(got) == len(want), got
    for entry in got:
        assert set(entry) == LOST_BY_PART_FIELDS, entry
    assert got == want


def test_every_effect_says_what_the_orders_it_costs_become_short_of(extras):
    stored = index(extras["effects"], "shipmentId", "extras.json effects")
    answers = {shipment_id: effect_answer(shipment_id) for shipment_id in sorted(stored)}
    want = {shipment_id: lost_by_part(stored[shipment_id]["lost"]) for shipment_id in stored}
    # Some effects cost orders and some cost none: both kinds are held, so neither can pass by being absent.
    costing = nonempty([shipment_id for shipment_id in sorted(want) if want[shipment_id]], "effects that cost orders")
    assert len(costing) < len(want)
    compare(want, {shipment_id: answer["lostByPart"] for shipment_id, answer in answers.items()},
            "what the orders each effect costs become short of")
    for shipment_id in costing:
        entries = answers[shipment_id]["lostByPart"]
        assert all(set(entry) == LOST_BY_PART_FIELDS for entry in entries), shipment_id
        assert all(type(entry["orders"]) is int and type(entry["baskets"]) is int for entry in entries), shipment_id
        # Every order the effect costs is counted under at least one part.
        assert sum(entry["orders"] for entry in entries) >= answers[shipment_id]["ordersLost"], shipment_id


def test_the_four_other_named_shipments_free_the_orders_board_json_gives(board):
    compare({shipment_id: what_it_frees(board, shipment_id) for shipment_id in NAMED_SHIPMENTS},
            {shipment_id: counts(effect_answer(shipment_id)) for shipment_id in NAMED_SHIPMENTS},
            "the effects of the named shipments")


def test_a_shipment_that_removes_a_shelf_life_blocker_moves_orders_from_no_lasting_stock_to_short(extras):
    answer = effect_answer(MOVES_OTHERS)
    stored = index(extras["effects"], "shipmentId", "extras.json effects")[MOVES_OTHERS]
    assert answer["stateChangedOther"] == stored["stateChangedOther"] > 0
    # The moves counted are those the allocation itself gives with the shipment's hypothetical lots.
    base = {order["orderId"]: order for order in plan_result(friday_text())["orders"]}
    after = effect_run_states(answer)
    assert_same_keys(base, after, "the orders of the two runs")
    moves = sorted((base[order_id]["state"], after[order_id]["state"]) for order_id in base
                   if base[order_id]["state"] in NOT_READY and after[order_id]["state"] in NOT_READY
                   and base[order_id]["state"] != after[order_id]["state"])
    assert moves == [("no_lasting_stock", "short")] * stored["stateChangedOther"], moves[:5]


def test_the_effect_run_is_the_allocation_with_the_hypothetical_lots():
    answer = effect_answer(OVERDUE_CANES)
    base = {order["orderId"]: order["state"] for order in plan_result(friday_text())["orders"]}
    after = {order_id: order["state"] for order_id, order in effect_run_states(answer).items()}
    gained = sorted(order_id for order_id in base if base[order_id] in NOT_READY and after[order_id] == "ready")
    lost = sorted(order_id for order_id in base if base[order_id] == "ready" and after[order_id] in NOT_READY)
    assert gained == sorted(entry["orderId"] for entry in answer["gained"]) and gained
    assert lost == sorted(entry["orderId"] for entry in answer["lost"])


# What is not an undelivered shipment.

def test_a_shipment_the_input_lacks_is_not_found():
    error = refusal("effect_json", friday_text(), effect_request("00000000-0000-4000-8000-000000000000"))
    assert error["code"] == "not_found", error


def test_a_delivered_shipment_is_a_bad_request_saying_so():
    delivered = nonempty(build_input(FRIDAY)["deliveries"], "the delivered shipments")[0]["shipmentId"]
    error = refusal("effect_json", friday_text(), effect_request(delivered))
    assert error["code"] == "bad_request" and error["message"].startswith("shipmentId"), error
    assert "delivered" in error["message"], error


def test_a_received_shipment_is_a_bad_request_saying_so(extras):
    # The first receipt of the reference's two cane receipts, on Friday.
    lot = nonempty(extras["fridayAfterTwoCaneReceipts"]["receipts"], "the reference's cane receipts")[0]
    receipt = {"receiptId": lot["receiptId"], "shipmentId": lot["shipmentId"], "kind": "dock", "receivedOn": FRIDAY,
               "lines": [{"partId": lot["partId"], "quantity": lot["quantity"], "expiryDate": lot["expiry"]}]}
    text = json.dumps(build_input(FRIDAY, receipts=[receipt]))
    assert json.loads(text)["receipts"] == [receipt]
    error = refusal("effect_json", text, effect_request(lot["shipmentId"]))
    assert error["code"] == "bad_request" and error["message"].startswith("shipmentId"), error
    assert "received" in error["message"], error


# Today's 117 packs and the late 440 received together.

@functools.lru_cache(maxsize=None)
def reference():
    spec = importlib.util.spec_from_file_location("reference_allocation_together", REFERENCE / "allocation.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@functools.lru_cache(maxsize=None)
def friday_reading(value):
    """The engine's reading of F3 under the reading value of the last day, and its plan with no hypothetical lot."""
    reading = clean_reading((counts_reading if value == COUNTS else too_soon)(build_input(FRIDAY)))
    return reading, allocate.allocation(reading)


def engine_together(value, shipment_ids):
    reading, base = friday_reading(value)
    answer = effects.effect_together(reading, base, shipment_ids)
    assert set(answer) == TOGETHER_FIELDS, repr(sorted(answer))
    return answer


def engine_alone(value, shipment_id):
    reading, base = friday_reading(value)
    return effects.effect(reading, base, shipment_id)


def reference_together(value, shipment_ids):
    ref = reference()
    inclusive = value == COUNTS
    base, _, _ = ref.plan(ref.PLANNING_DATE, ref.supplied_lots(), inclusive=inclusive)
    answer, _ = ref.effect_together(ref.PLANNING_DATE, base, list(shipment_ids), inclusive=inclusive)
    return answer


def order_ids(entries):
    return sorted(entry["orderId"] for entry in entries)


BOTH = (TODAYS_CANES, OVERDUE_CANES)


@pytest.mark.parametrize("value", [COUNTS, TOO_SOON])
@pytest.mark.parametrize("shipment_ids", [BOTH, BOTH[::-1]], ids=["117 first", "440 first"])
def test_both_received_together_is_the_reference_under_each_reading(value, shipment_ids):
    answer = engine_together(value, shipment_ids)
    want = reference_together(value, shipment_ids)
    compare({key: want[key] for key in SHARED_FIELDS}, {key: answer[key] for key in SHARED_FIELDS},
            "both received together, " + value)
    assert answer["shipmentIds"] == list(shipment_ids) == want["shipmentIds"]
    assert answer["computed"] is True
    assert answer["lostByPart"] == lost_by_part(nonempty(want["lost"], "the lost orders"))
    # Both shipments' lines become lots: the 117's one line and the 440's three, two of them canes.
    assert len(answer["hypotheticalLots"]) == 4
    assert sum(lot["quantity"] for lot in answer["hypotheticalLots"] if lot["partId"] == "PART001") == 117 + 440


@pytest.mark.parametrize("value", [COUNTS, TOO_SOON])
def test_the_order_of_receipt_changes_nothing(value):
    first, second = engine_together(value, BOTH), engine_together(value, BOTH[::-1])
    del first["shipmentIds"], second["shipmentIds"]
    assert first == second


@pytest.mark.parametrize("value", [COUNTS, TOO_SOON])
def test_both_together_make_ready_and_cost_exactly_the_orders_the_late_440_alone_does(value):
    both = engine_together(value, BOTH)
    late, today = engine_alone(value, OVERDUE_CANES), engine_alone(value, TODAYS_CANES)
    assert order_ids(both["gained"]) == order_ids(late["gained"])
    assert order_ids(nonempty(both["lost"], "the orders both cost")) == order_ids(late["lost"])
    assert {key: both[key] for key in EFFECT_COUNTS} == {key: late[key] for key in EFFECT_COUNTS}
    # Today's 117 alone cost no order, and every order they make ready is among the 440's.
    assert today["ordersLost"] == 0 and set(order_ids(nonempty(today["gained"], "the 117's orders"))) < set(
        order_ids(late["gained"]))
    # Every order both cost is left short of gingerbread cookies alone.
    assert [entry["partId"] for entry in both["lostByPart"]] == [GINGERBREAD]


def test_the_stored_figures_are_the_engines_under_both_readings(extras):
    stored = extras["todayAndLateCanesTogether"]
    assert stored["shipmentIds"] == list(BOTH) and stored["otherReading"]["reading"] == COUNTS
    assert stored["receivedInEitherOrder"] and stored["sameGainedAsLateAlone"] and stored["sameLostAsLateAlone"]
    other = stored["otherReading"]
    assert other["receivedInEitherOrder"] and other["sameGainedAsLateAlone"] and other["sameLostAsLateAlone"]
    default = engine_together(TOO_SOON, BOTH)
    compare({key: stored[key] for key in SHARED_FIELDS}, {key: default[key] for key in SHARED_FIELDS},
            "the stored effect of both, too_soon")
    last_day = engine_together(COUNTS, BOTH)
    compare({key: other[key] for key in EFFECT_COUNTS}, {key: last_day[key] for key in EFFECT_COUNTS},
            "the stored effect of both, counts")
    compare(other["lateAlone"], {key: engine_alone(COUNTS, OVERDUE_CANES)[key] for key in EFFECT_COUNTS},
            "the stored effect of the late 440 alone, counts")


@pytest.mark.parametrize("value", [COUNTS, TOO_SOON])
def test_one_shipment_together_is_its_effect(value):
    together = engine_together(value, [OVERDUE_CANES])
    alone = engine_alone(value, OVERDUE_CANES)
    assert together.pop("shipmentIds") == [OVERDUE_CANES] and alone.pop("shipmentId") == OVERDUE_CANES
    assert together == alone


@pytest.mark.parametrize("shipment_ids, error", [
    ([], ValueError), ([OVERDUE_CANES, OVERDUE_CANES], ValueError),
    ([TODAYS_CANES, "00000000-0000-4000-8000-000000000000"], KeyError)])
def test_together_refuses_an_empty_list_a_repeat_and_a_shipment_not_on_its_way(shipment_ids, error):
    reading, base = friday_reading(TOO_SOON)
    with pytest.raises(error):
        effects.effect_together(reading, base, shipment_ids)
