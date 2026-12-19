"""How many packs of a shipment are enough: packs_json and packs_at_json, held to the reference calculation.

On F3, the Friday snapshot, for the two shipments of candy canes the shortage weighs: the late 440 packs and the 117
expected today. Every quantity of the sweep is compared with the reference calculation, tests/reference/allocation.py,
run here with the shipment's candy canes received as that quantity and its other lines in full; the full quantity is
compared with effect_json, the figures the page gives for the whole shipment.
"""

import functools
import importlib.util
import json

import pytest

from conftest import REFERENCE, clean_reading
from contrast_engine import allocate, effects, packs, rules
from test_effects import DEMONSTRATION_ORDER, effect_answer
from test_evidence import (CANES, GINGERBREAD, OVERDUE_CANES, TODAYS_CANES, friday_text, nonempty, ok_result,
                           refusal)

FIGURES = ("ordersGained", "gainedDueNow", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets")
SWEEP_FIELDS = {"shipmentId", "partId", "partName", "fullQuantity", "otherLines", "label", "labelText", "computedTo",
                "steps", "firstLoss", "lossAtEveryQuantityFrom", "orders", "eachAlone"}
AT_FIELDS = {"shipmentId", "partId", "quantity", "fullQuantity", "label", "labelText", "lostByPart", "gained",
             "lost"} | set(FIGURES)
NOT_READY = ("short", "no_lasting_stock")
DUE_NOW = ("overdue", "today")


def sweep_request(shipment_id, part_id=CANES):
    return json.dumps({"shipmentId": shipment_id, "partId": part_id})


def at_request(shipment_id, quantity, part_id=CANES, **more):
    return json.dumps(dict({"shipmentId": shipment_id, "partId": part_id, "quantity": quantity}, **more))


@functools.lru_cache(maxsize=None)
def reference_frees(shipment_id):
    """The reference's own figures for receiving the whole shipment: board.json's inbound row, whatItFrees."""
    with open(REFERENCE / "board.json", encoding="utf-8") as handle:
        rows = json.load(handle)["inbound"]
    return next(row["whatItFrees"] for row in rows if row["shipment"] == shipment_id)


def sweep(shipment_id, part_id=CANES):
    answer = ok_result("packs_json", friday_text(), sweep_request(shipment_id, part_id))
    assert set(answer) == SWEEP_FIELDS, repr(sorted(answer))
    return answer


def at(shipment_id, quantity, part_id=CANES, **more):
    answer = ok_result("packs_at_json", friday_text(), at_request(shipment_id, quantity, part_id, **more))
    assert set(answer) == AT_FIELDS, repr(sorted(answer))
    return answer


def per_quantity(answer):
    """The figures of every quantity from 0 to the full one, read from the answer's steps."""
    out = []
    for expected_from, step in zip(range(len(answer["steps"])), answer["steps"]):
        assert step["from"] == len(out) and step["to"] >= step["from"], (expected_from, step)
        out.extend({key: step[key] for key in FIGURES} for _ in range(step["from"], step["to"] + 1))
    assert len(out) == answer["fullQuantity"] + 1
    return out


# The reference calculation, run at every quantity.

@functools.lru_cache(maxsize=None)
def reference():
    spec = importlib.util.spec_from_file_location("reference_allocation", REFERENCE / "allocation.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@functools.lru_cache(maxsize=None)
def reference_base():
    ref = reference()
    rows, _, _ = ref.plan(ref.PLANNING_DATE, ref.supplied_lots())
    return rows


def reference_rows(shipment_id, quantity, part_id=CANES):
    """The reference's plan with the shipment's lines of the part received as quantity units, the rest in full."""
    ref = reference()
    hypothetical = [dict(lot, qty=quantity) if lot["part"] == part_id else lot for lot in ref.hypo_for(shipment_id)]
    rows, _, _ = ref.plan(ref.PLANNING_DATE, ref.supplied_lots() + [lot for lot in hypothetical if lot["qty"] > 0])
    return rows


def reference_change(rows):
    base = reference_base()
    gained = [key for key in base if base[key]["state"] in NOT_READY and rows[key]["state"] == "ready"]
    lost = [key for key in base if base[key]["state"] == "ready" and rows[key]["state"] in NOT_READY]
    return gained, lost


def reference_figures(rows):
    ref = reference()
    gained, lost = reference_change(rows)
    baskets = lambda keys: sum(ref.OPEN_BY_ID[key]["baskets"] for key in keys)
    return {"ordersGained": len(gained),
            "gainedDueNow": sum(1 for key in gained if reference_base()[key]["dueGroup"] in DUE_NOW),
            "basketsGained": baskets(gained), "ordersLost": len(lost), "basketsLost": baskets(lost),
            "netOrders": len(gained) - len(lost), "netBaskets": baskets(gained) - baskets(lost)}


@functools.lru_cache(maxsize=None)
def reference_sweep(shipment_id, full):
    """[(figures, ids gained)] for every quantity from 0 to full, by the reference."""
    out = []
    for quantity in range(full + 1):
        rows = reference_rows(shipment_id, quantity)
        out.append((reference_figures(rows), set(reference_change(rows)[0])))
    return out


# The sweep on the supplied data.

@pytest.mark.parametrize("shipment_id, full, other_lines", [
    (OVERDUE_CANES, 440, [{"partId": "PART002", "partName": None, "quantity": 370},
                          {"partId": "PART015", "partName": None, "quantity": 60}]),
    (TODAYS_CANES, 117, []),
])
def test_the_full_quantity_is_the_whole_shipments_effect(shipment_id, full, other_lines):
    answer = sweep(shipment_id)
    assert (answer["shipmentId"], answer["partId"], answer["fullQuantity"]) == (shipment_id, CANES, full)
    assert answer["otherLines"] == other_lines
    assert answer["label"] == "conditional"
    whole = effect_answer(shipment_id)
    expected = {key: whole[key] for key in FIGURES if key != "gainedDueNow"}
    expected["gainedDueNow"] = whole["gainedByDueGroup"]["overdue"] + whole["gainedByDueGroup"]["today"]
    assert per_quantity(answer)[full] == {key: expected[key] for key in FIGURES}


def test_the_page_s_figures_for_the_whole_shipments_hold():
    # What the page says of each whole shipment, as the reference has it: 440 packs, 104 more ready and 9 short (113
    # and 10 when the last day counts); 117 packs, 56 and none.
    late, today = per_quantity(sweep(OVERDUE_CANES))[440], per_quantity(sweep(TODAYS_CANES))[117]
    want = reference_frees(OVERDUE_CANES)
    assert (late["ordersGained"], late["ordersLost"], late["netOrders"]) == (
        want["ordersGained"], want["ordersLost"], want["netOrders"])
    assert late["ordersLost"] > 0
    assert (today["ordersGained"], today["ordersLost"], today["netOrders"]) == (56, 0, 56)


def test_no_packs_free_nothing():
    for shipment_id in (OVERDUE_CANES, TODAYS_CANES):
        first = sweep(shipment_id)["steps"][0]
        assert first["from"] == 0 and all(first[key] == 0 for key in FIGURES), first


@pytest.mark.parametrize("shipment_id, full", [(OVERDUE_CANES, 440), (TODAYS_CANES, 117)])
def test_every_quantity_is_the_reference_s(shipment_id, full):
    # Every whole quantity, the quantities the engine takes from the full receipt included, as the reference counts.
    engine = per_quantity(sweep(shipment_id))
    expected = reference_sweep(shipment_id, full)
    wrong = [(quantity, engine[quantity], expected[quantity][0]) for quantity in range(full + 1)
             if engine[quantity] != expected[quantity][0]]
    assert wrong == [], wrong[:3]


def test_where_the_late_shipment_starts_to_cost():
    # Up to 119 packs no ready order becomes short; at 120 and 121 one does, at 122 and 123 none, and from 124 on
    # at least one at every quantity: a reversal the sentence must not hide.
    answer = sweep(OVERDUE_CANES)
    lost = [values["ordersLost"] for values in per_quantity(answer)]
    assert answer["firstLoss"] == 120 and max(lost[:120]) == 0
    assert lost[120:124] == [1, 1, 0, 0]
    assert answer["lossAtEveryQuantityFrom"] == 124 and min(lost[124:]) > 0
    # The reference agrees on both quantities.
    reference_lost = [figures["ordersLost"] for figures, _ in reference_sweep(OVERDUE_CANES, 440)]
    assert reference_lost.index(next(n for n in reference_lost if n > 0)) == 120


def test_the_packs_expected_today_cost_nothing_at_any_quantity():
    answer = sweep(TODAYS_CANES)
    assert answer["firstLoss"] is None and answer["lossAtEveryQuantityFrom"] is None
    assert all(values["ordersLost"] == 0 for values in per_quantity(answer))


def test_the_steps_are_runs_of_equal_figures():
    for shipment_id in (OVERDUE_CANES, TODAYS_CANES):
        steps = sweep(shipment_id)["steps"]
        assert all(steps[i]["to"] + 1 == steps[i + 1]["from"] for i in range(len(steps) - 1))
        assert all(any(steps[i][key] != steps[i + 1][key] for key in FIGURES) for i in range(len(steps) - 1))


def test_the_sweep_runs_the_allocation_only_up_to_what_the_full_receipt_gives_out():
    # The full receipt gives out fewer packs than the late shipment holds; above that the figures are the full ones.
    answer = sweep(OVERDUE_CANES)
    assert answer["computedTo"] < 440
    full = per_quantity(answer)[440]
    assert all(values == full for values in per_quantity(answer)[answer["computedTo"]:])


def test_a_run_without_its_record_of_turns_gives_the_same_orders():
    # The sweep's runs keep no record of each turn; the orders, their states, picks and blockers are the same.
    reading = clean_reading(json.loads(friday_text()))
    for quantity in (0, 120, 440):
        made = effects.hypothetical_lots(reading.document, OVERDUE_CANES, {CANES: quantity})
        recorded = allocate.allocation(reading, hypothetical_lots=made)
        bare = allocate.allocation_without_turns(reading, hypothetical_lots=made)
        assert bare.orders == recorded.orders and bare.pool_after == recorded.pool_after, quantity
        assert bare.turns == {} and recorded.turns


# The fewest packs that free a named order.

@pytest.mark.parametrize("shipment_id, full", [(OVERDUE_CANES, 440), (TODAYS_CANES, 117)])
def test_each_order_s_fewest_packs_are_the_reference_s(shipment_id, full):
    expected = reference_sweep(shipment_id, full)
    ready_at = {}
    for quantity, (_, gained) in enumerate(expected):
        for order_id in gained:
            ready_at.setdefault(order_id, []).append(quantity)
    engine = {entry["orderId"]: entry for entry in sweep(shipment_id)["orders"]}
    assert set(engine) == set(ready_at)
    for order_id, quantities in ready_at.items():
        stays = None
        if quantities[-1] == full:
            stays = full
            while stays - 1 in quantities:
                stays -= 1
        assert (engine[order_id]["fewest"], engine[order_id]["readyFrom"]) == (quantities[0], stays), order_id
    positions = [entry["position"] for entry in sweep(shipment_id)["orders"]]
    assert positions == sorted(positions)


def test_the_fewest_packs_that_free_the_marked_order():
    # Lakeview Supermarket, queue 93, due today: the fewest of the 117 packs that make it ready, and from then on.
    entry = {item["orderId"]: item for item in sweep(TODAYS_CANES)["orders"]}[DEMONSTRATION_ORDER]
    assert entry["position"] == 93
    assert 1 <= entry["fewest"] <= entry["readyFrom"] <= 117
    figures = per_quantity(sweep(TODAYS_CANES))[entry["fewest"]]
    assert figures["ordersGained"] >= 1 and figures["ordersLost"] == 0
    assert DEMONSTRATION_ORDER not in reference_sweep(TODAYS_CANES, 117)[entry["fewest"] - 1][1]
    assert DEMONSTRATION_ORDER in reference_sweep(TODAYS_CANES, 117)[entry["fewest"]][1]


# Each order counted once over the shipments.

def test_orders_freed_by_several_shipments_are_counted_once(extras):
    stored = [effect for effect in extras["effects"]
              if any(lot["partId"] == CANES for lot in effect["hypotheticalLots"])]
    gained = set().union(*({entry["orderId"] for entry in effect["gained"]} for effect in stored))
    lost = set().union(*({entry["orderId"] for entry in effect["lost"]} for effect in stored))
    expected = {"shipments": len(stored), "ordersGained": len(gained),
                "ordersGainedSum": sum(len(effect["gained"]) for effect in stored),
                "ordersLost": len(lost), "ordersLostSum": sum(len(effect["lost"]) for effect in stored)}
    for shipment_id in (OVERDUE_CANES, TODAYS_CANES):
        assert sweep(shipment_id)["eachAlone"] == expected
    # The two the shortage weighs free orders in common, so a sum counts some twice.
    assert expected["ordersGainedSum"] > expected["ordersGained"] >= reference_frees(OVERDUE_CANES)["ordersGained"]


# One quantity, with its orders.

@pytest.mark.parametrize("quantity", [0, 8, 119, 120, 122, 124, 244, 440])
def test_one_quantity_is_the_sweep_s_own(quantity):
    answer = at(OVERDUE_CANES, quantity)
    assert (answer["quantity"], answer["fullQuantity"]) == (quantity, 440)
    assert {key: answer[key] for key in FIGURES} == per_quantity(sweep(OVERDUE_CANES))[quantity]
    assert answer["gained"]["total"] == answer["ordersGained"] and answer["lost"]["total"] == answer["ordersLost"]


def test_every_part_of_every_shipment_on_its_way_at_full_quantity_is_its_effect():
    # The full quantity of any part is the whole shipment: the same lots, the same run as the conditional effect.
    # The module's functions are called on one reading, so the plan is run once for all of them.
    reading = clean_reading(json.loads(friday_text()))
    run = allocate.allocation(reading)
    shipments = nonempty(rules.inbound_records(reading.document), "the shipments on their way")
    checked = 0
    for shipment in shipments:
        whole = effects.effect(reading, run, shipment["shipmentId"])
        for part_id, quantity in effects.shipment_units(reading.document, shipment["shipmentId"]).items():
            answer = packs.at(reading, run, {"shipmentId": shipment["shipmentId"], "partId": part_id,
                                             "quantity": quantity, "listLimit": 0})
            assert [answer[key] for key in FIGURES if key != "gainedDueNow"] == \
                [whole[key] for key in FIGURES if key != "gainedDueNow"], (shipment["shipmentId"], part_id)
            checked += 1
    assert checked >= len(shipments)


def test_each_order_made_short_names_the_earlier_orders_that_take_its_ingredient():
    # At the full 440 packs, the orders made short are short of gingerbread; each names the orders the receipt
    # makes ready earlier in the queue that take gingerbread, nearest first, as the reference's picks show them.
    answer = at(OVERDUE_CANES, 440)
    rows = reference_rows(OVERDUE_CANES, 440)
    gained, _ = reference_change(rows)
    lost = nonempty(answer["lost"]["orders"], "the orders made short")
    assert len(lost) == reference_frees(OVERDUE_CANES)["ordersLost"]
    for order in lost:
        assert [short["partId"] for short in order["shortOf"]] == [GINGERBREAD]
        taken = order["shortOf"][0]["takenBy"]
        expected = sorted((key for key in gained if rows[key]["position"] < order["position"]
                           and any(pick["part"] == GINGERBREAD for pick in rows[key]["picks"])),
                          key=lambda key: -rows[key]["position"])
        assert taken["total"] == len(expected) > 0
        assert [entry["orderId"] for entry in taken["orders"]] == expected[:50]
        assert taken["more"] == max(len(expected) - 50, 0)
        assert all(entry["position"] < order["position"] for entry in taken["orders"])



@pytest.mark.parametrize("quantity", [120, 440])
def test_each_order_made_short_says_what_it_misses(quantity):
    # Every order the packs make short says, for each ingredient it lacks, what it needs of it, what is left at its
    # turn and what it misses, each the reference's own for that order in the plan with the packs received.
    answer = at(OVERDUE_CANES, quantity)
    rows = reference_rows(OVERDUE_CANES, quantity)
    lost = nonempty(answer["lost"]["orders"], "the orders made short")
    for order in lost:
        blockers = {blocker["part"]: blocker for blocker in rows[order["orderId"]]["blockers"]}
        assert [short["partId"] for short in order["shortOf"]] == list(blockers)
        for short in order["shortOf"]:
            assert set(short) == {"partId", "partName", "needed", "availableAtTurn", "shortfall", "takenBy"}
            figures = (short["needed"], short["availableAtTurn"], short["shortfall"])
            assert all(type(figure) is int for figure in figures), figures
            assert short["shortfall"] == short["needed"] - short["availableAtTurn"] >= 1
            mine = blockers[short["partId"]]
            assert figures == (mine["needed"], mine["availableAtTurn"], mine["shortfall"])

def test_the_list_limit_cuts_every_list_and_counts_the_rest():
    answer = at(OVERDUE_CANES, 440, listLimit=2)
    whole = reference_frees(OVERDUE_CANES)
    assert len(answer["gained"]["orders"]) == 2 and answer["gained"]["more"] == whole["ordersGained"] - 2
    assert len(answer["lost"]["orders"]) == 2 and answer["lost"]["more"] == whole["ordersLost"] - 2
    for order in answer["lost"]["orders"]:
        taken = order["shortOf"][0]["takenBy"]
        assert len(taken["orders"]) == min(2, taken["total"]) and taken["more"] == max(taken["total"] - 2, 0)
    # The orders made ready: due now first.
    assert [order["dueGroup"] for order in at(OVERDUE_CANES, 440, listLimit=3)["gained"]["orders"]] == ["today"] * 3


def test_the_lost_orders_by_ingredient_are_the_effect_s():
    answer = at(OVERDUE_CANES, 440)
    assert [(entry["partId"], entry["orders"], entry["baskets"]) for entry in answer["lostByPart"]] == \
        [(entry["partId"], entry["orders"], entry["baskets"]) for entry in effect_answer(OVERDUE_CANES)["lostByPart"]]


# What is refused.

@pytest.mark.parametrize("request_text, field", [
    ("[]", "request"),
    ('{"shipmentId": "x"}', "request"),
    ('{"shipmentId": "x", "partId": "PART001", "quantity": 1}', "request"),
    ('{"shipmentId": "", "partId": "PART001"}', "shipmentId"),
    ('{"shipmentId": "x", "partId": 7}', "partId"),
])
def test_a_malformed_sweep_request_is_refused(request_text, field):
    error = refusal("packs_json", friday_text(), request_text)
    assert error["code"] == "bad_request" and error["message"].startswith(field), error


@pytest.mark.parametrize("request_text, field", [
    ('{"shipmentId": "x", "partId": "PART001"}', "request"),
    ('{"shipmentId": "x", "partId": "PART001", "quantity": -1}', "quantity"),
    ('{"shipmentId": "x", "partId": "PART001", "quantity": 1.5}', "quantity"),
    ('{"shipmentId": "x", "partId": "PART001", "quantity": "3"}', "quantity"),
    ('{"shipmentId": "x", "partId": "PART001", "quantity": 1, "listLimit": 51}', "listLimit"),
    ('{"shipmentId": "x", "partId": "PART001", "quantity": 1, "other": 1}', "request"),
])
def test_a_malformed_quantity_request_is_refused(request_text, field):
    error = refusal("packs_at_json", friday_text(), request_text)
    assert error["code"] == "bad_request" and error["message"].startswith(field), error


def test_what_is_not_on_its_way_or_not_on_the_shipment_is_refused():
    missing = "00000000-0000-4000-8000-000000000000"
    assert refusal("packs_json", friday_text(), sweep_request(missing))["code"] == "not_found"
    delivered = nonempty(json.loads(friday_text())["deliveries"], "the delivered shipments")[0]["shipmentId"]
    error = refusal("packs_json", friday_text(), sweep_request(delivered))
    assert error["code"] == "bad_request" and error["message"].startswith("shipmentId"), error
    error = refusal("packs_json", friday_text(), sweep_request(TODAYS_CANES, GINGERBREAD))
    assert error["code"] == "bad_request" and error["message"].startswith("partId"), error
    error = refusal("packs_at_json", friday_text(), at_request(TODAYS_CANES, 118))
    assert error["code"] == "bad_request" and error["message"].startswith("quantity"), error
