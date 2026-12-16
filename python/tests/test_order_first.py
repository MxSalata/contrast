"""What if an order went first: order_first_json, held to the reference calculation.

On F3, the Friday snapshot, under both readings of the shelf life's last day. Each order that is short only because
earlier orders took an ingredient is put first alone, and the three short orders due now together; the ready orders
of every such look are compared with the reference calculation, tests/reference/allocation.py, run with its queue key
sort_first. Every figure is read from the engine or the reference, never written here, so the tests hold whichever
reading is the default.
"""

import functools
import importlib.util
import json

import pytest

from conftest import FRIDAY, REFERENCE, build_input, clean_reading, counts, too_soon
from contrast_engine import allocate, first, rules
from test_effects import DEMONSTRATION_ORDER
from test_evidence import nonempty, ok_result, refusal

READINGS = ("counts", "too_soon")
NOT_READY = ("short", "no_lasting_stock")
DUE_NOW = ("overdue", "today")
LOOK_FIELDS = {"orderIds", "planningDate", "priorityRule", "shelfLifeDays", "lastDayTooSoon", "first",
               "otherChanged", "readyBefore", "readyAfter", "gained", "lost"} | set(first.FIGURES)
FIRST_FIELDS = {"orderId", "customerName", "position", "positionFirst", "committedShipDate", "shipDateForPlanning",
                "boundary", "dueGroup", "remainingBaskets", "state", "stateFirst", "helps", "keepsShipDate", "shortOf"}
READY_FIELDS = {"orders", "baskets", "dueNow", "dueNowReady"}


def document(reading):
    out = build_input(FRIDAY)
    return too_soon(out) if reading == "too_soon" else counts(out)


@functools.lru_cache(maxsize=None)
def input_text(reading):
    return json.dumps(document(reading))


@functools.lru_cache(maxsize=None)
def engine_reading(reading):
    return clean_reading(document(reading))


@functools.lru_cache(maxsize=None)
def base_run(reading):
    return allocate.allocation_without_turns(engine_reading(reading))


def look(reading, order_ids, **more):
    answer = ok_result("order_first_json", input_text(reading), json.dumps(dict({"orderIds": list(order_ids)}, **more)))
    assert set(answer) == LOOK_FIELDS, repr(sorted(answer))
    return answer


def helped(reading):
    """The plan's orders that going first would help, in queue order."""
    return [record["orderId"] for record in base_run(reading).orders if first.helps(record)]


# The reference calculation.

@functools.lru_cache(maxsize=None)
def reference():
    spec = importlib.util.spec_from_file_location("reference_allocation", REFERENCE / "allocation.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@functools.lru_cache(maxsize=None)
def reference_ready(reading, order_ids=frozenset()):
    """The ids of the orders the reference makes ready, with order_ids first in its queue."""
    ref = reference()
    key = ref.sort_first(order_ids) if order_ids else ref.sort_committed
    results, _ = ref.allocate(ref.PLANNING_DATE, priority=key, inclusive=reading == "counts")
    return frozenset(order_id for order_id, row in results.items() if row["state"] == "ready")


def reference_change(reading, order_ids):
    """(gained, lost): the ids the reference makes ready and short by putting order_ids first."""
    before, after = reference_ready(reading), reference_ready(reading, frozenset(order_ids))
    return after - before, before - after


def ids(order_list):
    assert order_list["total"] == len(order_list["orders"]) + order_list["more"]
    return [entry["orderId"] for entry in order_list["orders"]]


# The answer for the Start-here order, Lakeview Supermarket.

@pytest.mark.parametrize("reading", READINGS)
def test_the_start_here_order_is_ready_first_and_the_reference_names_who_pays(reading):
    record = base_run(reading).by_order[DEMONSTRATION_ORDER]
    assert record["state"] == "short" and first.helps(record)
    answer = look(reading, [DEMONSTRATION_ORDER])
    (entry,) = answer["first"]
    assert set(entry) == FIRST_FIELDS
    assert (entry["state"], entry["stateFirst"], entry["helps"], entry["shortOf"]) == ("short", "ready", True, [])
    assert (entry["position"], entry["positionFirst"]) == (record["position"], 1)
    gained, lost = reference_change(reading, [DEMONSTRATION_ORDER])
    assert DEMONSTRATION_ORDER in gained
    assert set(ids(answer["gained"])) == gained and set(ids(answer["lost"])) == lost
    # Someone pays: going first moves the shortage to an order that was ready.
    nonempty(lost, "the orders that pay")
    assert answer["ordersGained"] == len(gained) and answer["ordersLost"] == len(lost)


@pytest.mark.parametrize("reading", READINGS)
def test_gained_lost_and_net_add_up_to_the_two_runs_ready_orders(reading):
    answer = look(reading, [DEMONSTRATION_ORDER])
    assert set(answer["readyBefore"]) == READY_FIELDS == set(answer["readyAfter"])
    assert answer["netOrders"] == answer["ordersGained"] - answer["ordersLost"]
    assert answer["netBaskets"] == answer["basketsGained"] - answer["basketsLost"]
    assert answer["readyAfter"]["orders"] - answer["readyBefore"]["orders"] == answer["netOrders"]
    assert answer["readyAfter"]["baskets"] - answer["readyBefore"]["baskets"] == answer["netBaskets"]
    run = base_run(reading)
    baskets = {record["orderId"]: record["remainingBaskets"] for record in run.orders}
    assert answer["basketsGained"] == sum(baskets[order_id] for order_id in ids(answer["gained"]))
    assert answer["basketsLost"] == sum(baskets[order_id] for order_id in ids(answer["lost"]))
    groups = {record["orderId"]: record["dueGroup"] for record in run.orders}
    assert answer["gainedDueNow"] == sum(1 for order_id in ids(answer["gained"]) if groups[order_id] in DUE_NOW)
    assert answer["lostDueNow"] == sum(1 for order_id in ids(answer["lost"]) if groups[order_id] in DUE_NOW)
    ready = [record for record in run.orders if record["state"] == "ready"]
    assert answer["readyBefore"]["orders"] == len(ready)
    assert answer["readyBefore"]["baskets"] == sum(record["remainingBaskets"] for record in ready)


@pytest.mark.parametrize("reading", READINGS)
def test_the_lists_name_gained_due_now_first_and_lost_in_queue_order_with_what_each_becomes_short_of(reading):
    answer = look(reading, [DEMONSTRATION_ORDER])
    gained = answer["gained"]["orders"]
    keys = [(0 if entry["dueGroup"] in DUE_NOW else 1, entry["position"]) for entry in gained]
    assert keys == sorted(keys)
    lost = answer["lost"]["orders"]
    assert [entry["position"] for entry in lost] == sorted(entry["position"] for entry in lost)
    run = allocate.allocation_with_first(engine_reading(reading), {DEMONSTRATION_ORDER})
    for entry in lost:
        assert [short["partId"] for short in entry["shortOf"]] == [
            blocker["partId"] for blocker in run.by_order[entry["orderId"]]["blockers"]]
        nonempty(entry["shortOf"], "what a lost order becomes short of")


def test_the_list_limit_cuts_the_lists_and_counts_the_rest():
    whole = look("counts", [DEMONSTRATION_ORDER])
    cut = look("counts", [DEMONSTRATION_ORDER], listLimit=0)
    for key in ("gained", "lost"):
        assert cut[key] == {"total": whole[key]["total"], "orders": [], "more": whole[key]["total"]}
    assert {key: cut[key] for key in first.FIGURES} == {key: whole[key] for key in first.FIGURES}


# Every order going first can help, and every one it cannot.

@pytest.mark.parametrize("reading", READINGS)
def test_each_order_short_only_for_taken_stock_is_ready_first_as_the_reference_has_it(reading):
    orders = helped(reading)
    nonempty(orders, "the orders going first would help")
    reading_ = engine_reading(reading)
    for order_id in orders:
        run = allocate.allocation_with_first(reading_, {order_id})
        assert run.by_order[order_id]["state"] == "ready", order_id
        engine = frozenset(record["orderId"] for record in run.orders if record["state"] == "ready")
        assert engine == reference_ready(reading, frozenset([order_id])), order_id


@pytest.mark.parametrize("reading", READINGS)
def test_an_order_whose_stock_does_not_last_or_is_not_there_is_not_ready_first_and_is_said_so(reading):
    run = base_run(reading)
    others = [record for record in run.orders if record["state"] in NOT_READY and not first.helps(record)]
    nonempty(others, "the orders going first would not help")
    reading_ = engine_reading(reading)
    for record in others:
        assert any(blocker["cause"] != "taken_by_earlier_orders" for blocker in record["blockers"])
        after = allocate.allocation_with_first(reading_, {record["orderId"]}).by_order[record["orderId"]]
        assert after["state"] in NOT_READY, record["orderId"]
    # The look says so too: the order is named with helps false and still not ready.
    record = others[0]
    (entry,) = look(reading, [record["orderId"]])["first"]
    assert (entry["helps"], entry["stateFirst"] in NOT_READY) == (False, True)
    nonempty(entry["shortOf"], "what an order going first would not help is still short of")


@pytest.mark.parametrize("reading", READINGS)
def test_the_short_orders_due_now_all_first_agree_with_the_reference(reading):
    run = base_run(reading)
    due = [record["orderId"] for record in run.orders if record["state"] in NOT_READY and record["dueGroup"] in DUE_NOW]
    assert len(due) > 1
    answer = look(reading, list(reversed(due)))
    assert answer["orderIds"] == due
    assert [entry["positionFirst"] for entry in answer["first"]] == list(range(1, len(due) + 1))
    gained, lost = reference_change(reading, due)
    assert set(ids(answer["gained"])) == gained and set(ids(answer["lost"])) == lost


def test_a_ready_order_and_the_helps_rule():
    run = base_run("counts")
    ready = next(record for record in run.orders if record["state"] == "ready")
    assert first.helps(ready) is False
    (entry,) = look("counts", [ready["orderId"]])["first"]
    assert (entry["state"], entry["helps"]) == ("ready", False)


# The order keeps its ship date.

@pytest.mark.parametrize("reading", READINGS)
def test_an_order_due_later_keeps_its_ship_date_and_boundary_first(reading):
    run = base_run(reading)
    later = next(record for record in run.orders
                 if first.helps(record) and record["shipDateForPlanning"] > run.settings["planningDate"])
    (entry,) = look(reading, [later["orderId"]])["first"]
    assert entry["keepsShipDate"] is True
    after = allocate.allocation_with_first(engine_reading(reading), {later["orderId"]}).by_order[later["orderId"]]
    assert (entry["shipDateForPlanning"], entry["boundary"]) == (later["shipDateForPlanning"], later["boundary"])
    assert (after["shipDateForPlanning"], after["boundary"]) == (later["shipDateForPlanning"], later["boundary"])
    (today,) = look(reading, [DEMONSTRATION_ORDER])["first"]
    assert today["keepsShipDate"] is (today["shipDateForPlanning"] > run.settings["planningDate"])


@pytest.mark.parametrize("reading", READINGS)
def test_the_answer_names_the_rules_it_used(reading):
    answer = look(reading, [DEMONSTRATION_ORDER])
    settings = engine_reading(reading).document["settings"]
    assert answer["lastDayTooSoon"] is (reading == "too_soon") is rules.last_day_too_soon(settings)
    assert (answer["planningDate"], answer["priorityRule"], answer["shelfLifeDays"]) == (
        settings["planningDate"], settings["priorityRule"], settings["shelfLifeDays"])


# The default plan does not move.

def test_with_no_order_first_the_queue_and_the_allocation_are_the_rule_s_own():
    reading = engine_reading("counts")
    orders = rules.open_orders(reading.document)
    rule = reading.document["settings"]["priorityRule"]
    assert rules.queue(orders, rule, frozenset()) == rules.queue(orders, rule)
    assert [order["orderId"] for order in rules.queue(orders, rule)] == [
        order["orderId"] for order in sorted(orders, key=lambda order: rules.queue_key(order, rule))]
    plain, empty = allocate.allocation_without_turns(reading), allocate.allocation_with_first(reading, set())
    assert plain.orders == empty.orders and plain.pool_after == empty.pool_after


def test_a_look_changes_neither_the_input_nor_the_plan():
    text = input_text("counts")
    plan_before = ok_result("plan_json", text)
    look("counts", [DEMONSTRATION_ORDER])
    assert text == json.dumps(document("counts"))
    import contrast_engine
    assert json.loads(contrast_engine.plan_json(text))["result"]["planDigest"] == plan_before["planDigest"]


# Refusals.

@pytest.mark.parametrize("request_text, field", [
    ("not json", "request"),
    ("[]", "request"),
    ("{}", "request"),
    ('{"orderIds": [], "listLimit": 1}', "orderIds"),
    ('{"orderIds": "x"}', "orderIds"),
    ('{"orderIds": [1]}', "orderIds[0]"),
    ('{"orderIds": [""]}', "orderIds[0]"),
    ('{"orderIds": ["a", "a"]}', "orderIds[1]"),
    ('{"orderIds": ["a"], "listLimit": 51}', "listLimit"),
    ('{"orderIds": ["a"], "listLimit": 1.0}', "listLimit"),
    ('{"orderIds": ["a"], "listLimit": -1}', "listLimit"),
    ('{"orderIds": ["a"], "other": 1}', "request"),
])
def test_a_malformed_request_is_refused_before_the_input_is_read(request_text, field):
    error = refusal("order_first_json", "not an input", request_text)
    assert error["code"] == "bad_request" and error["message"].startswith(field), error


def test_an_order_not_in_the_input_is_not_found():
    error = refusal("order_first_json", input_text("counts"), json.dumps({"orderIds": ["no-such-order"]}))
    assert error["code"] == "not_found"


def test_an_order_that_is_not_open_or_is_released_is_refused(released_due_now):
    reading = engine_reading("counts")
    open_ids = {order["orderId"] for order in rules.open_orders(reading.document)}
    closed = next(order["orderId"] for order in reading.document["orders"] if order["orderId"] not in open_ids)
    error = refusal("order_first_json", input_text("counts"), json.dumps({"orderIds": [DEMONSTRATION_ORDER, closed]}))
    assert (error["code"], error["message"]) == ("bad_request", "orderIds[1] names an order that is not open")
    released = build_input(FRIDAY, releases=released_due_now["releases"],
                           reservations=released_due_now["reservations"])
    order_id = released_due_now["orderIds"][0]
    error = refusal("order_first_json", json.dumps(released), json.dumps({"orderIds": [order_id]}))
    assert (error["code"], error["message"]) == ("bad_request", "orderIds[0] names an order already released")
