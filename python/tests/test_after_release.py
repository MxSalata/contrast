"""The plan once orders are released and their picks reserved, compared with the reference answers.

Two releases on Friday: the orders due now (the release the conftest fixture released_due_now
describes) and the first three orders of the queue. Every expected figure is read at run time,
by key, from tests/reference/board.json or extras.json, and every plan comes from plan_json
through its envelope. Key sets are asserted equal before values are compared over them, and no
loop runs over a list that has not been checked to hold something.
"""

import pytest

from conftest import FRIDAY, allocation_of, build_input, plan_of
from contrast_engine import allocate
from test_reference import (CANES, DUE_GROUP_KEYS, SHORTAGE_CAUSES, STATES, Differences, assert_same_keys,
                            compare_due_groups, compare_mapping, count_by, index, nonempty, plan_blockers,
                            plan_orders, primary_blocker_order, state_changes, state_counts)

# The release the first three orders of the queue are released under.
FIRST_THREE_RELEASE_ID = "rel-1-1"


@pytest.fixture(scope="module")
def plan_after_due_now(released_due_now):
    """The plan of Friday with the orders due now released, which must hold exactly that release."""
    plan = plan_of(build_input(FRIDAY, releases=released_due_now["releases"],
                               reservations=released_due_now["reservations"]))
    released = sorted(order["orderId"] for order in plan["orders"] if order["state"] == "released")
    assert released == released_due_now["orderIds"], "the plan does not hold the release of the orders due now"
    return plan


def first_three_release(extras):
    """The release of the first three orders: (releases, reservations) for the input.

    One reservation per order and lot of each order's picks, with the quantities summed. The
    reference's own reservations list carries no order id, so it cannot be the input; the
    sums per lot are held to it instead.
    """
    stored = extras["releaseOfFirstThree"]
    orders = index(stored["orders"], "orderId", "releaseOfFirstThree.orders")
    quantities = {}
    for order_id, order in sorted(orders.items()):
        for pick in nonempty(order["picks"], order_id + ": its picks"):
            key = (order_id, pick["lot"])
            quantities[key] = quantities.get(key, 0) + pick["qty"]
    reservations = [{"releaseId": FIRST_THREE_RELEASE_ID, "orderId": order_id, "lotId": lot_id, "quantity": quantity}
                    for (order_id, lot_id), quantity in sorted(quantities.items())]
    per_lot = {}
    for row in reservations:
        per_lot[row["lotId"]] = per_lot.get(row["lotId"], 0) + row["quantity"]
    stored_lots = index(stored["reservations"], "lotId", "releaseOfFirstThree.reservations")
    compare_mapping({lot_id: row["quantity"] for lot_id, row in stored_lots.items()}, per_lot,
                    "the first three orders' reserved units by lot")
    return [{"releaseId": FIRST_THREE_RELEASE_ID, "orderIds": sorted(orders)}], reservations


@pytest.fixture(scope="module")
def plan_after_first_three(extras):
    """The plan of Friday with the first three orders of the queue released."""
    releases, reservations = first_three_release(extras)
    plan = plan_of(build_input(FRIDAY, releases=releases, reservations=reservations))
    released = sorted(order["orderId"] for order in plan["orders"] if order["state"] == "released")
    assert released == releases[0]["orderIds"], "the plan does not hold the release of the first three orders"
    return plan


def blockers_by_part_and_cause(plan):
    counts = {}
    for blocker in nonempty([b for order in plan["orders"] for b in order["blockers"]], "the plan's blockers"):
        causes = counts.setdefault(blocker["partId"], {})
        causes[blocker["cause"]] = causes.get(blocker["cause"], 0) + 1
    return counts


def test_the_candy_canes_decision_digest_is_unchanged_by_releasing_the_orders_due_now(plan_f3, plan_after_due_now):
    before = index(plan_f3["parts"], "partId", "Friday's parts")[CANES]["decisionDigest"]
    after = index(plan_after_due_now["parts"], "partId", "the parts after the release")[CANES]["decisionDigest"]
    assert type(before) is str and before, "the candy canes have no decision digest on Friday: " + repr(before)
    assert after == before, "the candy canes' decision digest: Friday " + before + ", after the release " + repr(after)


def test_releasing_the_first_three_orders_changes_only_their_states(extras, plan_f3, plan_after_first_three):
    stored = extras["releaseOfFirstThree"]
    plan = plan_after_first_three
    counts = stored["counts"]
    assert_same_keys(STATES, counts, "releaseOfFirstThree.counts")
    compare_mapping({state: (counts[state]["orders"], counts[state]["baskets"]) for state in STATES},
                    state_counts(plan), "the states after releasing the first three")
    compare_due_groups(plan, stored["statesByDueGroup"], "after releasing the first three")
    against = stored["againstFriday"]
    rows = index(against["orders"], "orderId", "releaseOfFirstThree.againstFriday.orders")
    changes = state_changes(plan_f3, plan)
    assert_same_keys(rows, changes, "the orders whose state changes")
    after = plan_orders(plan)
    differences = Differences("after releasing the first three, against Friday")
    differences.check("ordersChanged", against["ordersChanged"], len(changes))
    differences.check("transitions", against["transitions"], count_by(changes.values(), lambda change: change))
    for order_id, row in sorted(rows.items()):
        got = after[order_id]
        differences.check(order_id + ".change", row["from"] + "->" + row["to"], changes[order_id])
        differences.check(order_id + ".dueGroup", row["dueGroup"], DUE_GROUP_KEYS[got["dueGroup"]])
        differences.check(order_id + ".remainingBaskets", row["remainingBaskets"], got["remainingBaskets"])
        differences.check(order_id + ".blockingParts", row["blockingParts"],
                          sorted(blocker["partId"] for blocker in got["blockers"]))
        differences.check(order_id + ".releaseId", FIRST_THREE_RELEASE_ID, got["releaseId"])
    differences.done()


def test_the_candy_canes_stay_the_only_short_part_after_releasing_the_first_three(extras, plan_after_first_three):
    stored = extras["releaseOfFirstThree"]
    plan = plan_after_first_three
    compare_mapping(stored["blockerCausesByPart"], blockers_by_part_and_cause(plan),
                    "blockers by part and cause after releasing the first three")
    short = index(stored["shortParts"], "part", "releaseOfFirstThree.shortParts")
    assert plan["summary"]["partsShort"] == sorted(short), plan["summary"]["partsShort"]
    parts = index(plan["parts"], "partId", "the parts after releasing the first three")
    for part, want in sorted(short.items()):
        got = parts[part]
        blocked = nonempty([order for order in plan["orders"]
                            if any(b["partId"] == part and b["cause"] in SHORTAGE_CAUSES for b in order["blockers"])],
                           part + ": the orders it blocks")
        baskets = {key: 0 for key in DUE_GROUP_KEYS.values()}
        for order in blocked:
            baskets[DUE_GROUP_KEYS[order["dueGroup"]]] += order["remainingBaskets"]
        causes = count_by([b for order in plan["orders"] for b in order["blockers"] if b["partId"] == part],
                          lambda b: b["cause"])
        assert set(causes) <= set(want["causes"]), part + ": causes " + repr(causes)
        assert len(want["orderIds"]) == len(set(want["orderIds"])), part + ": an order is listed twice"
        compare_mapping({"short": True, "ordersBlockedShortage": want["ordersBlocked"],
                         "ordersOnlyBlocker": want["ordersOnlyBlocker"], "shortageByDueGroup": want["ordersByDueGroup"],
                         "unitsShort": want["unitsShort"], "causes": want["causes"], "orders": sorted(want["orderIds"]),
                         "baskets by due group": want["basketsByDueGroup"]},
                        {"short": got["short"], "ordersBlockedShortage": got["ordersBlockedShortage"],
                         "ordersOnlyBlocker": got["ordersOnlyBlocker"], "shortageByDueGroup": got["shortageByDueGroup"],
                         "unitsShort": got["unitsShort"],
                         "causes": {cause: causes.get(cause, 0) for cause in want["causes"]},
                         "orders": sorted(order["orderId"] for order in blocked), "baskets by due group": baskets},
                        part + " after releasing the first three")
    compare_mapping(stored["reservedUnitsByPart"],
                    {part: row["stock"]["reserved"] for part, row in parts.items() if row["stock"]["reserved"]},
                    "the reserved units by part after releasing the first three")


def test_the_demonstration_order_stays_short_after_releasing_the_orders_due_now(extras, released_due_now,
                                                                              plan_after_due_now):
    demo = extras["demonstrationOrder"]
    want = demo["afterReleaseOfDueNow"]
    got = plan_orders(plan_after_due_now)[demo["orderId"]]
    expected_blockers = [{"partId": b["part"], "needed": b["needed"], "availableAtTurn": b["availableAtTurn"],
                          "shortfall": b["shortfall"], "cause": b["cause"]}
                         for b in nonempty(want["blockers"], "the demonstration order's blockers after the release")]
    differences = Differences("the demonstration order after the release of the orders due now")
    differences.check("state", want["state"], got["state"])
    differences.check("blockers", primary_blocker_order(expected_blockers, want["state"]), plan_blockers(got))
    differences.check("releaseId", None, got["releaseId"])
    # What the run saw at its turn: the usable and the eligible free units of each blocking part.
    run = allocation_of(build_input(FRIDAY, releases=released_due_now["releases"],
                                    reservations=released_due_now["reservations"]))
    turn = allocate.order_turn(run, demo["orderId"])
    for blocker in want["blockers"]:
        part = turn.get(blocker["part"], {})
        differences.check(blocker["part"] + ".U", blocker["U"], part.get("usable"))
        differences.check(blocker["part"] + ".E", blocker["E"], part.get("eligible"))
    # The release of the orders due now leaves it out, with its state and primary blocker.
    excluded = index(extras["afterReleaseOfDueNow"]["excluded"], "orderId", "afterReleaseOfDueNow.excluded")
    differences.check("excluded", True, demo["orderId"] in excluded)
    if demo["orderId"] in excluded:
        differences.check("excluded.state", excluded[demo["orderId"]]["state"], got["state"])
        differences.check("excluded.primaryBlocker", excluded[demo["orderId"]]["primaryBlocker"],
                          got["primaryBlocker"])
    differences.done()
