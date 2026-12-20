"""The quantities "How many packs are enough?" marks on the late 440 packs of candy canes, under both readings of the
shelf life's last day.

Each test holds one sentence the page and the documents say of the late shipment, on F3, the Friday snapshot: the
quantity that frees every order due now, the last quantity before a ready order becomes short, the first that makes one
short, and the whole shipment. Each runs under "too_soon", the start's default, and "counts", the other reading the
setting CONTRAST_SHELF_LIFE_LAST_DAY allows, and each expected figure is held twice: to the engine's answer and to the
reference calculation, tests/reference/allocation.py, run under the same reading.
"""

import functools
import json

import pytest

from test_evidence import CANES, OVERDUE_CANES, ok_result
from test_last_day import COUNTS, TOO_SOON, friday
from test_packs import DUE_NOW, NOT_READY, at_request, per_quantity, reference, sweep_request

READINGS = [TOO_SOON, COUNTS]
SHORTAGE_CAUSES = ("no_free_stock", "taken_by_earlier_orders")


# The engine, under one reading.

@functools.lru_cache(maxsize=None)
def engine_text(reading):
    """The supplied data's input for Friday under the reading; "counts" leaves the setting out, as the instance does."""
    return friday(TOO_SOON) if reading == TOO_SOON else friday()


@functools.lru_cache(maxsize=None)
def engine_sweep(reading):
    return ok_result("packs_json", engine_text(reading), sweep_request(OVERDUE_CANES))


@functools.lru_cache(maxsize=None)
def engine_figures(reading):
    """The engine's figures of every quantity of the late packs, from 0 to 440."""
    return per_quantity(engine_sweep(reading))


def engine_at(reading, quantity):
    return ok_result("packs_at_json", engine_text(reading), at_request(OVERDUE_CANES, quantity))


@functools.lru_cache(maxsize=None)
def engine_short_due_now(reading):
    """How many orders due now are short of candy canes before any of the late packs arrive: the shortage's own count."""
    plan = ok_result("plan_json", engine_text(reading))
    canes = next(row for row in plan["parts"] if row["partId"] == CANES)
    return canes["shortageByDueGroup"]["overdue"] + canes["shortageByDueGroup"]["today"]


# The reference, under the same reading.

def _inclusive(reading):
    return reading == COUNTS


@functools.lru_cache(maxsize=None)
def reference_base(reading):
    ref = reference()
    rows, _, _ = ref.plan(ref.PLANNING_DATE, ref.supplied_lots(), inclusive=_inclusive(reading))
    return rows


@functools.lru_cache(maxsize=None)
def reference_at(reading, quantity):
    """(figures, ids made ready, ids made short) with quantity of the late packs received and its other lines in full."""
    ref = reference()
    made = [dict(lot, qty=quantity) if lot["part"] == CANES else lot for lot in ref.hypo_for(OVERDUE_CANES)]
    rows, _, _ = ref.plan(ref.PLANNING_DATE, ref.supplied_lots() + [lot for lot in made if lot["qty"] > 0],
                          inclusive=_inclusive(reading))
    base = reference_base(reading)
    gained = [key for key in base if base[key]["state"] in NOT_READY and rows[key]["state"] == "ready"]
    lost = [key for key in base if base[key]["state"] == "ready" and rows[key]["state"] in NOT_READY]
    baskets = lambda keys: sum(ref.OPEN_BY_ID[key]["baskets"] for key in keys)
    figures = {"ordersGained": len(gained),
               "gainedDueNow": sum(1 for key in gained if base[key]["dueGroup"] in DUE_NOW),
               "basketsGained": baskets(gained), "ordersLost": len(lost), "basketsLost": baskets(lost),
               "netOrders": len(gained) - len(lost), "netBaskets": baskets(gained) - baskets(lost)}
    return figures, set(gained), set(lost)


def reference_short_due_now(reading):
    base = reference_base(reading)
    return sum(1 for row in base.values()
               if row["dueGroup"] in DUE_NOW and row["state"] in NOT_READY
               and any(blocker["part"] == CANES and blocker["cause"] in SHORTAGE_CAUSES for blocker in row["blockers"]))


def figures_at(reading, quantity):
    """The engine's figures at one quantity, first held whole to the reference's under the same reading."""
    engine = engine_figures(reading)[quantity]
    assert engine == reference_at(reading, quantity)[0], (reading, quantity)
    return engine


# The stops.

@pytest.mark.parametrize("reading", READINGS)
def test_8_packs_make_all_3_orders_due_now_ready(reading):
    # "8 packs free all 3 orders due now": at 8 every order due now that is short of candy canes is ready, at 7 not.
    assert engine_short_due_now(reading) == reference_short_due_now(reading) == 3
    assert figures_at(reading, 8)["gainedDueNow"] == 3
    assert figures_at(reading, 7)["gainedDueNow"] < 3
    # No quantity frees more of them, so 8 is the fewest that free the most.
    assert max(values["gainedDueNow"] for values in engine_figures(reading)) == 3


@pytest.mark.parametrize("reading", READINGS)
def test_up_to_119_packs_no_ready_order_becomes_short(reading):
    # "Up to 119 packs no ready order becomes short": no quantity from none to 119 costs a ready order.
    assert engine_sweep(reading)["firstLoss"] == 120
    assert [quantity for quantity in range(120) if figures_at(reading, quantity)["ordersLost"] > 0] == []


@pytest.mark.parametrize("reading", READINGS)
def test_the_120th_pack_makes_the_first_ready_order_short(reading):
    # "120: the first that makes a ready order short": at 120 exactly one ready order becomes short, the reference's.
    assert figures_at(reading, 120)["ordersLost"] == 1
    answer = engine_at(reading, 120)
    assert answer["lost"]["total"] == 1
    assert {order["orderId"] for order in answer["lost"]["orders"]} == reference_at(reading, 120)[2]


def test_122_and_123_packs_make_none_short_again_and_from_124_every_quantity_does():
    # "At 120 packs the first ready order becomes short; at 122 and 123 packs none is short again, and from 124 packs
    # on at least one is short at every quantity", under the start's default reading: 120 and 121 cost a ready order,
    # 122 and 123 cost none, and every quantity from 124 to the whole 440 costs at least one.
    assert engine_sweep(TOO_SOON)["lossAtEveryQuantityFrom"] == 124
    lost = {quantity: figures_at(TOO_SOON, quantity)["ordersLost"] for quantity in range(120, 125)}
    assert lost[120] > 0 and lost[121] > 0 and lost[122] == 0 and lost[123] == 0 and lost[124] > 0, lost
    figures = engine_figures(TOO_SOON)
    assert [quantity for quantity in range(124, 441) if figures[quantity]["ordersLost"] == 0] == []


@pytest.mark.parametrize("reading, gained, lost, net", [(TOO_SOON, 104, 9, 95), (COUNTS, 113, 10, 103)])
def test_all_440_packs(reading, gained, lost, net):
    # "All 440 packs free 104 orders and leave 9 short, net +95" when the last day is too soon; 113, 10 and +103 when
    # it counts.
    figures = figures_at(reading, 440)
    assert (figures["ordersGained"], figures["ordersLost"], figures["netOrders"]) == (gained, lost, net)
    whole = ok_result("effect_json", engine_text(reading), json.dumps({"shipmentId": OVERDUE_CANES}))
    assert (whole["ordersGained"], whole["ordersLost"], whole["netOrders"]) == (gained, lost, net)


@pytest.mark.parametrize("reading", READINGS)
def test_119_and_120_packs_leave_the_same_net(reading):
    # "The first 119 of the late 440 cost no ready order; the 120th costs one, for the same net": at the quantity before
    # the first loss and at the first loss the net orders are equal, the ready orders differ by exactly the orders made
    # short at the first loss, and none is short at the quantity before it.
    first = engine_sweep(reading)["firstLoss"]
    safe, loss = figures_at(reading, first - 1), figures_at(reading, first)
    assert safe["ordersLost"] == 0
    assert loss["ordersLost"] > 0
    assert loss["netOrders"] == safe["netOrders"]
    assert loss["ordersGained"] - safe["ordersGained"] == loss["ordersLost"]
    # The orders the reference makes short there are as many, and they are the ones the engine names.
    assert len(reference_at(reading, first)[2]) == loss["ordersLost"]
    assert {order["orderId"] for order in engine_at(reading, first)["lost"]["orders"]} == reference_at(reading, first)[2]
