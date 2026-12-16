"""The release check: which orders a release takes, the picks it reserves, and the digest that ties a preview
to its approval.

Every call goes through release_check_json and its envelope. The figures a test expects are read by key from
tests/reference/ while it runs: board.json for each order's position, baskets, picks and blockers on Friday,
extras.json for the release of the orders due now and for the release of the first three in the queue.
"""

import copy
import json

import pytest

import contrast_engine
from conftest import FRIDAY, blank_input, build_input, cell, plan_of, read_file
from contrast_engine import canonical, rules

# The fields of the check's result, of its totals and of each entry of its lists.
RESULT_FIELDS = ("releaseDigest", "rulesHash", "planDigest", "selection", "selected", "accepted", "excluded",
                 "refused", "totals")
TOTAL_FIELDS = ("orders", "baskets", "units", "lots")
ACCEPTED_FIELDS = ("orderId", "position", "remainingBaskets", "picks")
PICK_FIELDS = ("partId", "lotId", "quantity", "lotKind")
EXCLUDED_FIELDS = ("orderId", "position", "state", "primaryBlocker", "blocker")
BLOCKER_FIELDS = ("partId", "needed", "availableAtTurn", "shortfall", "cause")
# A refused order carries more fields for some reasons: the release it is in, or what an excluded order shows.
REFUSED_FIELDS = {
    "unknown": ("orderId", "reason"),
    "not_open": ("orderId", "reason"),
    "already_released": ("orderId", "reason", "releaseId"),
    "not_ready": ("orderId", "reason", "position", "state", "primaryBlocker", "blocker"),
}
NOT_READY_STATES = ("short", "no_lasting_stock")
SHORTAGE_CAUSES = ("no_free_stock", "taken_by_earlier_orders")
# The due groups the selection of the orders due now covers.
DUE_NOW_GROUPS = ("overdue", "today")
# The product's order statuses that can be open.
OPEN_STATUSES = ("Open", "PartialShip")
# The reference's blocker causes in the plan's words.
BOARD_CAUSES = {"shelfLife": "shelf_life", "takenByEarlierOrders": "taken_by_earlier_orders"}
# The candy canes, the one part short on Friday.
CANES = "PART001"
# The release the tests reserve the due-now picks under.
RELEASE_ID = "rel-1-1"
# An order id that no supplied file holds.
NO_SUCH_ORDER = "00000000-0000-4000-8000-000000000000"
NO_TOTALS = {"orders": 0, "baskets": 0, "units": 0, "lots": 0}
MISSING = "<missing>"


# Calling the entry point.

def answer_of(document, request):
    """release_check_json's answer, parsed, after checking that it is canonical JSON text."""
    entry = getattr(contrast_engine, "release_check_json", None)
    assert callable(entry), "contrast_engine offers no release_check_json"
    input_text = document if isinstance(document, str) else json.dumps(document)
    request_text = request if isinstance(request, str) else json.dumps(request)
    text = entry(input_text, request_text)
    assert isinstance(text, str), "the answer is not text: " + type(text).__name__
    answer = json.loads(text)
    assert text == canonical.canonical_text(answer), "the answer is not canonical JSON"
    assert answer.get("ok") in (True, False), "the envelope has no ok of true or false: " + text[:300]
    return answer


def check(document, request):
    """The result of a check that must answer ok, its shape checked."""
    answer = answer_of(document, request)
    if answer["ok"] is not True:
        error = answer.get("error") or {}
        raise AssertionError("release_check_json did not answer ok: " + str(error.get("code")) + ": "
                             + str(error.get("message")) + " " + json.dumps(error.get("errors", []))[:800])
    assert sorted(answer) == ["ok", "result"]
    result = answer["result"]
    assert_result_shape(result)
    return result


def refusal(document, request):
    """The error of a check that must answer ok false."""
    answer = answer_of(document, request)
    assert answer["ok"] is False, "release_check_json answered ok: " + json.dumps(answer)[:300]
    assert sorted(answer) == ["error", "ok"]
    error = answer["error"]
    assert {"code", "message"} <= set(error) <= {"code", "message", "errors"}, sorted(error)
    assert type(error["code"]) is str and type(error["message"]) is str and error["message"]
    return error


def bad_request(request):
    """A request the check cannot read: bad_request, with no list of errors."""
    error = refusal(blank_input(), request)
    assert error["code"] == "bad_request", error
    assert "errors" not in error, error


def is_count(value):
    return type(value) is int and value >= 0


def assert_fields(item, fields, what):
    assert sorted(item) == sorted(fields), what + " holds " + repr(sorted(item)) + ", not " + repr(sorted(fields))


def assert_blocker(blocker, primary, what):
    if primary is None:
        assert blocker is None, what + ": a blocker with no primary blocker"
        return
    assert_fields(blocker, BLOCKER_FIELDS, what + "'s blocker")
    assert blocker["partId"] == primary, what + ": the blocker is not the primary blocker"


def assert_result_shape(result):
    """Every key, every field of every entry, and the order of each list."""
    assert_fields(result, RESULT_FIELDS, "the result")
    for name in ("rulesHash", "planDigest"):
        assert type(result[name]) is str and len(result[name]) == 64, name + ": " + repr(result[name])
    assert result["releaseDigest"] is None or (type(result["releaseDigest"]) is str
                                               and len(result["releaseDigest"]) == 64), result["releaseDigest"]
    assert (result["releaseDigest"] is None) == (result["accepted"] == []), "a digest without an accepted order"
    assert result["selection"] in ("due_now", None), result["selection"]
    assert is_count(result["selected"]), result["selected"]
    assert_fields(result["totals"], TOTAL_FIELDS, "the totals")
    assert all(is_count(result["totals"][name]) for name in TOTAL_FIELDS), result["totals"]
    for name in ("accepted", "excluded", "refused"):
        assert type(result[name]) is list, name + " is not a list"
    for item in result["accepted"]:
        assert_fields(item, ACCEPTED_FIELDS, "an accepted order")
        assert type(item["picks"]) is list and item["picks"], "an accepted order with no picks: " + item["orderId"]
        for pick in item["picks"]:
            assert_fields(pick, PICK_FIELDS, "a pick")
            assert type(pick["quantity"]) is int and pick["quantity"] >= 1, pick
            assert pick["lotKind"] in ("supplied", "receipt"), pick
    for item in result["excluded"]:
        assert_fields(item, EXCLUDED_FIELDS, "an excluded order")
        assert item["state"] in NOT_READY_STATES, item
        assert_blocker(item["blocker"], item["primaryBlocker"], "excluded " + item["orderId"])
    for item in result["refused"]:
        assert item.get("reason") in REFUSED_FIELDS, item
        assert_fields(item, REFUSED_FIELDS[item["reason"]], "a refusal for " + item["reason"])
        if item["reason"] == "not_ready":
            assert item["state"] in NOT_READY_STATES, item
            assert_blocker(item["blocker"], item["primaryBlocker"], "refused " + item["orderId"])
    for name in ("accepted", "excluded"):
        positions = [item["position"] for item in result[name]]
        assert positions == sorted(positions) and len(set(positions)) == len(positions), (
            name + " is not in queue order: " + repr(positions[:10]))
    refused_ids = [item["orderId"] for item in result["refused"]]
    assert refused_ids == sorted(refused_ids), "refused is not sorted by order id"
    if result["selection"] == "due_now":
        assert result["refused"] == [], "a refusal for the orders due now"
    else:
        assert result["excluded"] == [], "an excluded order for named orders"


# Comparing values.

def same(expected, engine):
    """Equal values of the same type, all the way down (True is not 1)."""
    if type(expected) is not type(engine):
        return False
    if isinstance(expected, dict):
        return expected.keys() == engine.keys() and all(same(expected[key], engine[key]) for key in expected)
    if isinstance(expected, (list, tuple)):
        return len(expected) == len(engine) and all(same(a, b) for a, b in zip(expected, engine))
    return expected == engine


def same_keys(expected, engine, what):
    """Both hold the same keys, and the expected side holds at least one."""
    expected, engine = set(expected), set(engine)
    assert expected, what + ": nothing is expected"
    assert expected == engine, (what + ": the keys differ; missing from the engine "
                                + repr(sorted(expected - engine)[:10]) + " (" + str(len(expected - engine))
                                + "), not expected " + repr(sorted(engine - expected)[:10]) + " ("
                                + str(len(engine - expected)) + ")")


def compare_mapping(expected, engine, what):
    """Two dicts with the same keys and the same value under each key; each difference is reported."""
    same_keys(expected, engine, what)
    differences = [(key, expected[key], engine[key]) for key in sorted(expected) if not same(expected[key],
                                                                                              engine[key])]
    assert not differences, (what + ": " + str(len(differences)) + " of " + str(len(expected)) + " differ\n"
                             + "\n".join("  " + str(key) + ": expected " + repr(want)[:300] + ", engine "
                                         + repr(got)[:300] for key, want, got in differences[:20]))


def by_id(items, what):
    """Entries by orderId; fails on an empty list or an id given twice."""
    items = list(items)
    assert items, what + ": the list is empty"
    found = {}
    for item in items:
        assert item["orderId"] not in found, what + ": " + item["orderId"] + " appears twice"
        found[item["orderId"]] = item
    return found


def pick_rows(picks):
    """Picks as sorted (partId, lotId, quantity, lotKind) rows."""
    return sorted((pick.get("partId", MISSING), pick.get("lotId", MISSING), pick.get("quantity", MISSING),
                   pick.get("lotKind", MISSING)) for pick in picks)


def blocker_row(blocker):
    if blocker is None:
        return None
    return {name: blocker.get(name, MISSING) for name in BLOCKER_FIELDS}


def units_by_lot(accepted):
    units = {}
    for item in accepted:
        for pick in item["picks"]:
            units[pick["lotId"]] = units.get(pick["lotId"], 0) + pick["quantity"]
    return units


def expected_totals(rows):
    """The totals of orders given as {orderId: (remaining baskets, pick rows)}."""
    return {"orders": len(rows),
            "baskets": sum(baskets for baskets, _ in rows.values()),
            "units": sum(quantity for _, picks in rows.values() for _, _, quantity, _ in picks),
            "lots": len({lot for _, picks in rows.values() for _, lot, _, _ in picks})}


def expected_digest(rules_hash, picks_by_order):
    """The release digest over the rules in force, the order ids sorted, and their picks sorted."""
    order_ids = sorted(picks_by_order)
    picks = sorted(({"orderId": order_id, "partId": part, "lotId": lot, "quantity": quantity}
                    for order_id in order_ids for part, lot, quantity, _ in picks_by_order[order_id]),
                   key=lambda pick: (pick["orderId"], pick["partId"], pick["lotId"], pick["quantity"]))
    return canonical.digest({"rulesHash": rules_hash, "orderIds": order_ids, "picks": picks})


def engine_picks(result):
    return {item["orderId"]: pick_rows(item["picks"]) for item in result["accepted"]}


def plan_order(plan, order_id):
    found = [order for order in plan["orders"] if order["orderId"] == order_id]
    assert len(found) == 1, order_id + " is " + str(len(found)) + " times in the plan"
    return found[0]


def plan_blocker(order):
    """The plan order's blocker for its primary blocker part, or None."""
    if order["primaryBlocker"] is None:
        return None
    found = [blocker for blocker in order["blockers"] if blocker["partId"] == order["primaryBlocker"]]
    assert found, order["orderId"] + " has no blocker for its primary blocker"
    return blocker_row(found[0])


# The reference's answers, by key.

def reference_orders(board):
    """board.json's open orders on Friday by id: position, baskets, state, picks and blockers."""
    orders = {}
    for order in board["orders"]:
        picks = []
        for pick in order["picks"]:
            assert pick["hypothetical"] is False, order["id"] + " picks a hypothetical lot on Friday"
            picks.append((pick["part"], pick["lot"], pick["qty"], "supplied"))
        orders[order["id"]] = {
            "position": order["position"],
            "remainingBaskets": order["remainingBaskets"],
            "state": order["state"],
            "picks": sorted(picks),
            "blockers": {blocker["part"]: {"partId": blocker["part"], "needed": blocker["needed"],
                                           "availableAtTurn": blocker["availableAtTurn"],
                                           "shortfall": blocker["shortfall"],
                                           "cause": BOARD_CAUSES[blocker["cause"]]}
                         for blocker in order["blockers"]},
        }
    assert orders, "board.json lists no order"
    return orders


def due_now_release(extras):
    return extras["afterReleaseOfDueNow"]


def due_now_released_ids(extras):
    """The orders the release of the orders due now takes, from the reference's transitions against Friday."""
    after = due_now_release(extras)
    ids = [row["orderId"] for row in after["againstFriday"]["orders"] if (row["from"], row["to"]) == ("ready",
                                                                                                    "released")]
    assert ids and len(ids) == len(set(ids)) == after["releasedOrders"], len(ids)
    return ids


def first_three(extras):
    """The release of the first three orders of the queue: {orderId: (position, remaining baskets, pick rows)}."""
    rows = {}
    for order in extras["releaseOfFirstThree"]["orders"]:
        rows[order["orderId"]] = (order["position"], order["remainingBaskets"],
                                  sorted((pick["part"], pick["lot"], pick["qty"], pick["kind"])
                                         for pick in order["picks"]))
    assert rows, "releaseOfFirstThree lists no order"
    return rows


def first_three_ids(plan, extras):
    """The ids at queue positions 1 to 3, read from the plan, which the reference's release names too."""
    ids = [order["orderId"] for order in plan["orders"] if order["position"] <= 3]
    assert [plan_order(plan, order_id)["position"] for order_id in ids] == [1, 2, 3]
    same_keys(first_three(extras), ids, "the first three orders of the queue")
    return ids


def released_document(board, extras):
    """Friday with the orders due now released under one release and each of their picks reserved.

    The release and its reservations come from the reference: the orders it releases, and their Friday picks.
    """
    orders = reference_orders(board)
    released = sorted(due_now_released_ids(extras))
    reservations = [{"releaseId": RELEASE_ID, "orderId": order_id, "lotId": lot, "quantity": quantity}
                    for order_id in released for _, lot, quantity, _ in orders[order_id]["picks"]]
    return build_input(FRIDAY, releases=[{"releaseId": RELEASE_ID, "orderIds": released}],
                       reservations=reservations)


def closed_order(document):
    """Add the first order of the file whose status cannot be open, with no lines, and give its id.

    The snapshot's input holds only orders that can be open.
    """
    row = min((row for row in read_file("salesOrders.csv") if row["Status"] not in OPEN_STATUSES),
              key=lambda row: row["ID"])
    assert cell(row, "ID") not in {order["orderId"] for order in document["orders"]}
    document["orders"].append({"orderId": cell(row, "ID"), "customerId": cell(row, "CustomerId"),
                               "status": cell(row, "Status"), "placedDate": cell(row, "PlacedDate"),
                               "requestedShipDate": cell(row, "RequestShipDate"),
                               "committedShipDate": cell(row, "CommittedShipDate")})
    return cell(row, "ID")


def nothing_remaining_order(document, friday_orders):
    """An order of an open status that the reference does not list, since nothing of it remains."""
    return min(order["orderId"] for order in document["orders"]
               if order["status"] in OPEN_STATUSES and order["orderId"] not in friday_orders)


def first_ready(friday_orders):
    order_id = min(friday_orders, key=lambda key: friday_orders[key]["position"])
    assert friday_orders[order_id]["state"] == "ready"
    return order_id


@pytest.fixture(scope="module")
def friday_orders(board):
    return reference_orders(board)


@pytest.fixture(scope="module")
def after_due_now_release(board, extras):
    """The Friday input after the release of the orders due now, with its plan, which must hold that release."""
    document = released_document(board, extras)
    plan = plan_of(document)
    released = sorted(order["orderId"] for order in plan["orders"] if order["state"] == "released")
    assert released == sorted(due_now_released_ids(extras)), "the plan does not hold the reference's release"
    assert all(plan_order(plan, order_id)["releaseId"] == RELEASE_ID for order_id in released)
    return document, plan


# The release of the orders due now on Friday, and the same check once that release is made.

def test_due_now_on_friday(f3, extras, friday_orders, plan_f3):
    after = due_now_release(extras)
    takes = extras["dueNowReleaseTakes"]
    result = check(f3, {"selection": "due_now"})
    assert result["selection"] == "due_now"
    assert result["refused"] == []
    assert result["rulesHash"] == plan_f3["rulesHash"] and result["planDigest"] == plan_f3["planDigest"]
    compare_mapping({"selected": after["dueNowSelected"], "accepted": after["releasedOrders"],
                     "excluded": len(after["excluded"])},
                    {"selected": result["selected"], "accepted": len(result["accepted"]),
                     "excluded": len(result["excluded"])}, "the counts of the release")
    compare_mapping({"orders": after["releasedOrders"], "baskets": after["releasedBaskets"],
                     "units": sum(after["reservedUnitsByPart"].values()), "lots": after["reservedLots"]},
                    result["totals"], "the totals of the release")
    # The orders it takes, and each one's position, baskets and Friday picks.
    accepted = by_id(result["accepted"], "accepted")
    released = due_now_released_ids(extras)
    same_keys(released, accepted, "the orders the release takes")
    compare_mapping({order_id: (friday_orders[order_id]["position"], friday_orders[order_id]["remainingBaskets"],
                                friday_orders[order_id]["picks"]) for order_id in released},
                    {order_id: (item["position"], item["remainingBaskets"], pick_rows(item["picks"]))
                     for order_id, item in accepted.items()}, "the position, baskets and picks of each order")
    # What it reserves, part by part and lot by lot.
    units, lots = {}, {}
    for item in result["accepted"]:
        for pick in item["picks"]:
            units[pick["partId"]] = units.get(pick["partId"], 0) + pick["quantity"]
            part_lots = lots.setdefault(pick["partId"], {})
            part_lots[pick["lotId"]] = part_lots.get(pick["lotId"], 0) + pick["quantity"]
    compare_mapping(after["reservedUnitsByPart"], units, "the units reserved by part")
    assert CANES in units
    compare_mapping({part: {lot["lotId"]: lot["quantity"] for lot in take["lots"]} for part, take in takes.items()},
                    lots, "the units reserved by lot, part by part")
    compare_mapping({part: (take["units"], take["lotCount"]) for part, take in takes.items()},
                    {part: (units[part], len(lots[part])) for part in lots}, "the units and lots of each part")
    # The orders it leaves out, in queue order, with their primary blocker's figures.
    want = after["excluded"]
    assert want, "the reference excludes no order"
    assert [(item["orderId"], item["state"], item["primaryBlocker"]) for item in result["excluded"]] == [
        (item["orderId"], item["state"], item["primaryBlocker"]) for item in want]
    excluded = by_id(result["excluded"], "excluded")
    compare_mapping({order_id: (friday_orders[order_id]["position"],
                                friday_orders[order_id]["blockers"][item["primaryBlocker"]])
                     for order_id, item in excluded.items()},
                    {order_id: (item["position"], blocker_row(item["blocker"])) for order_id, item in excluded.items()},
                    "the position and primary blocker of each excluded order")
    assert all(item["blocker"]["cause"] in SHORTAGE_CAUSES for item in result["excluded"])
    # The digest holds the orders it takes and their picks, and nothing of the orders it leaves out.
    assert result["releaseDigest"] == expected_digest(plan_f3["rulesHash"], {
        order_id: friday_orders[order_id]["picks"] for order_id in released})


def test_due_now_again_after_releasing_due_now(after_due_now_release, extras, friday_orders):
    document, plan = after_due_now_release
    after = due_now_release(extras)
    states = after["statesByDueGroup"]
    assert all(states[group]["ready"]["orders"] == 0 for group in DUE_NOW_GROUPS), "the reference has orders ready"
    result = check(document, {"selection": "due_now"})
    assert result["selection"] == "due_now"
    assert result["accepted"] == [] and result["refused"] == []
    assert result["releaseDigest"] is None
    assert result["totals"] == NO_TOTALS
    assert result["rulesHash"] == plan["rulesHash"] and result["planDigest"] == plan["planDigest"]
    assert result["selected"] == len(result["excluded"]) == sum(
        states[group][state]["orders"] for group in DUE_NOW_GROUPS for state in states[group] if state != "released")
    want = after["excluded"]
    assert want, "the reference excludes no order"
    assert [(item["orderId"], item["state"], item["primaryBlocker"]) for item in result["excluded"]] == [
        (item["orderId"], item["state"], item["primaryBlocker"]) for item in want]
    # Every candy cane is reserved now: the excluded orders keep their need and shortfall, and the cause changes.
    assert after["part001Blockers"]["neededAndShortfallUnchanged"] == after["part001Blockers"]["friday"]
    causes = after["blockerCausesByPart"][CANES]
    assert len(causes) == 1, causes
    excluded = by_id(result["excluded"], "excluded")
    expected = {}
    for order_id in excluded:
        friday = friday_orders[order_id]["blockers"][CANES]
        order = plan_order(plan, order_id)
        expected[order_id] = (order["position"], {"partId": CANES, "needed": friday["needed"],
                                                  "availableAtTurn": plan_blocker(order)["availableAtTurn"],
                                                  "shortfall": friday["shortfall"], "cause": next(iter(causes))})
    compare_mapping(expected, {order_id: (item["position"], blocker_row(item["blocker"]))
                               for order_id, item in excluded.items()},
                    "the position and primary blocker of each excluded order after the release")


# A release of named orders.

def test_first_three_orders_by_id(f3, extras, plan_f3):
    want = first_three(extras)
    ids = first_three_ids(plan_f3, extras)
    reservations = {row["lotId"]: row["quantity"] for row in extras["releaseOfFirstThree"]["reservations"]}
    result = check(f3, {"orderIds": ids})
    assert result["selection"] is None
    assert result["selected"] == len(ids)
    assert result["refused"] == []
    accepted = by_id(result["accepted"], "accepted")
    compare_mapping({order_id: row for order_id, row in want.items()},
                    {order_id: (item["position"], item["remainingBaskets"], pick_rows(item["picks"]))
                     for order_id, item in accepted.items()}, "the position, baskets and picks of the first three")
    compare_mapping(reservations, units_by_lot(result["accepted"]), "the units reserved by lot")
    compare_mapping(expected_totals({order_id: (row[1], row[2]) for order_id, row in want.items()}),
                    result["totals"], "the totals of the first three")
    assert result["totals"]["lots"] == len(reservations)
    assert result["releaseDigest"] == expected_digest(plan_f3["rulesHash"], {order_id: row[2]
                                                                             for order_id, row in want.items()})


def test_every_open_order_by_id(f3, board, friday_orders, plan_f3):
    ids = sorted(friday_orders)
    assert len(ids) == board["summary"]["V2"]["open"]
    result = check(f3, {"orderIds": ids})
    assert result["selected"] == len(ids)
    ready = {order_id for order_id, order in friday_orders.items() if order["state"] == "ready"}
    same_keys(ready, by_id(result["accepted"], "accepted"), "the ready orders")
    compare_mapping({order_id: "not_ready" for order_id in ids if order_id not in ready},
                    {item["orderId"]: item["reason"] for item in result["refused"]}, "the orders not ready")
    compare_mapping({"orders": board["summary"]["V2"]["ready"], "baskets": board["summary"]["V2"]["readyBaskets"]},
                    {"orders": result["totals"]["orders"], "baskets": result["totals"]["baskets"]},
                    "the totals of every ready order")
    assert result["releaseDigest"] == expected_digest(plan_f3["rulesHash"], {
        order_id: friday_orders[order_id]["picks"] for order_id in ready})


# Refusals.

def assert_refused_beside_one_ready(result, order_id, reason, ready_id, ready_picks, rules_hash):
    assert result["selected"] == 2
    assert [(item["orderId"], item["reason"]) for item in result["refused"]] == [(order_id, reason)]
    assert [item["orderId"] for item in result["accepted"]] == [ready_id]
    assert engine_picks(result) == {ready_id: ready_picks}
    assert result["releaseDigest"] == expected_digest(rules_hash, {ready_id: ready_picks})
    return result["refused"][0]


def test_unknown_order_is_refused(f3, friday_orders, plan_f3):
    assert NO_SUCH_ORDER not in {order["orderId"] for order in f3["orders"]}
    ready_id = first_ready(friday_orders)
    result = check(f3, {"orderIds": [ready_id, NO_SUCH_ORDER]})
    assert_refused_beside_one_ready(result, NO_SUCH_ORDER, "unknown", ready_id, friday_orders[ready_id]["picks"],
                                    plan_f3["rulesHash"])


@pytest.mark.parametrize("kind", ["closed status", "nothing remaining"])
def test_order_that_is_not_open_is_refused(kind, f3, friday_orders, plan_f3):
    order_id = closed_order(f3) if kind == "closed status" else nothing_remaining_order(f3, friday_orders)
    assert order_id not in {order["orderId"] for order in plan_f3["orders"]}
    ready_id = first_ready(friday_orders)
    result = check(f3, {"orderIds": [ready_id, order_id]})
    assert_refused_beside_one_ready(result, order_id, "not_open", ready_id, friday_orders[ready_id]["picks"],
                                    plan_f3["rulesHash"])


def test_released_order_is_refused(after_due_now_release, extras):
    document, plan = after_due_now_release
    order_id = sorted(due_now_released_ids(extras))[0]
    ready = [order for order in plan["orders"] if order["state"] == "ready"]
    assert ready, "no order is ready after the release"
    result = check(document, {"orderIds": [ready[0]["orderId"], order_id]})
    refused = assert_refused_beside_one_ready(result, order_id, "already_released", ready[0]["orderId"],
                                              pick_rows(ready[0]["picks"]), plan["rulesHash"])
    assert refused["releaseId"] == RELEASE_ID


@pytest.mark.parametrize("state", NOT_READY_STATES)
def test_order_that_is_not_ready_is_refused(state, f3, friday_orders, plan_f3):
    blocked = [order for order in plan_f3["orders"] if order["state"] == state]
    assert blocked, "no order is " + state + " on Friday"
    order = blocked[0]
    assert friday_orders[order["orderId"]]["state"] != "ready"
    ready_id = first_ready(friday_orders)
    result = check(f3, {"orderIds": [ready_id, order["orderId"]]})
    refused = assert_refused_beside_one_ready(result, order["orderId"], "not_ready", ready_id,
                                              friday_orders[ready_id]["picks"], plan_f3["rulesHash"])
    compare_mapping({"position": friday_orders[order["orderId"]]["position"], "state": state,
                     "primaryBlocker": order["primaryBlocker"], "blocker": plan_blocker(order)},
                    {"position": refused["position"], "state": refused["state"],
                     "primaryBlocker": refused["primaryBlocker"], "blocker": blocker_row(refused["blocker"])},
                    "what the refusal of an order not ready shows")
    assert refused["blocker"]["partId"] in friday_orders[order["orderId"]]["blockers"]


def test_every_reason_in_one_request_sorted_by_order_id(after_due_now_release, friday_orders, extras):
    document, plan = after_due_now_release
    document = copy.deepcopy(document)
    still_ready = sorted(order["orderId"] for order in plan["orders"] if order["state"] == "ready")
    assert still_ready, "no order is ready after the release"
    want = {
        NO_SUCH_ORDER: "unknown",
        closed_order(document): "not_open",
        sorted(due_now_released_ids(extras))[0]: "already_released",
        due_now_release(extras)["excluded"][0]["orderId"]: "not_ready",
    }
    result = check(document, {"orderIds": list(reversed(sorted(want))) + still_ready[:1]})
    assert result["selected"] == len(want) + 1
    assert [(item["orderId"], item["reason"]) for item in result["refused"]] == sorted(want.items())
    assert [item["orderId"] for item in result["accepted"]] == still_ready[:1]
    assert engine_picks(result) == {still_ready[0]: pick_rows(plan_order(plan, still_ready[0])["picks"])}
    assert result["releaseDigest"] == expected_digest(plan["rulesHash"], engine_picks(result))


# The digest, and the plan it names.

def test_digest_ignores_the_order_of_order_ids(f3, extras, plan_f3):
    ids = first_three_ids(plan_f3, extras)
    digests = {check(f3, {"orderIds": order})["releaseDigest"]
               for order in (ids, list(reversed(ids)), ids[1:] + ids[:1])}
    assert len(digests) == 1 and None not in digests, digests


def test_digest_changes_with_the_rules(extras, plan_f3):
    # The basis for overdue shipments is a rule in force that leaves the first three orders' picks as they are,
    # so only the rules hash can change the digest.
    ids = first_three_ids(plan_f3, extras)
    default = check(build_input(FRIDAY), {"orderIds": ids})
    document = build_input(FRIDAY)
    assert document["settings"]["overdueBasis"] == "past_committed"
    document["settings"]["overdueBasis"] = "past_eta"
    changed = check(document, {"orderIds": ids})
    assert engine_picks(changed) == engine_picks(default) == {order_id: row[2]
                                                              for order_id, row in first_three(extras).items()}
    assert changed["rulesHash"] != default["rulesHash"]
    assert changed["releaseDigest"] != default["releaseDigest"]
    for result in (default, changed):
        assert result["releaseDigest"] == expected_digest(result["rulesHash"], engine_picks(result))


def test_nothing_accepted_has_no_digest(f3, extras):
    order_id = due_now_release(extras)["excluded"][0]["orderId"]
    result = check(f3, {"orderIds": [order_id]})
    assert result["accepted"] == []
    assert [(item["orderId"], item["reason"]) for item in result["refused"]] == [(order_id, "not_ready")]
    assert result["releaseDigest"] is None
    assert result["totals"] == NO_TOTALS


def test_plan_digest_is_the_plan_the_check_ran_on(extras, plan_f3):
    ids = first_three_ids(plan_f3, extras)
    friday = check(build_input(FRIDAY), {"orderIds": ids})
    # A lot that expires long after every other: no earlier order picks it, so the first three pick as before,
    # while the orders it unblocks change the plan. A preview's plan digest is then stale, its release digest not.
    document = build_input(FRIDAY)
    part = "PART016"
    assert any(lot["partId"] == part for lot in document["lots"])
    document["lots"].append({"lotId": "test-late-lot", "partId": part, "quantity": 5000,
                             "expiry": "2029-06-30 12:00:00"})
    plan = plan_of(document)
    later = check(document, {"orderIds": ids})
    assert friday["planDigest"] == plan_f3["planDigest"]
    assert later["planDigest"] == plan["planDigest"]
    assert later["planDigest"] != friday["planDigest"], "the added lot did not change the plan"
    assert later["rulesHash"] == friday["rulesHash"]
    assert engine_picks(later) == engine_picks(friday)
    assert later["releaseDigest"] == friday["releaseDigest"]


def test_due_now_with_no_open_order_is_an_empty_selection(blank):
    result = check(blank(), {"selection": "due_now"})
    assert result["selection"] == "due_now"
    assert result["selected"] == 0
    assert result["accepted"] == [] and result["excluded"] == [] and result["refused"] == []
    assert result["releaseDigest"] is None
    assert result["totals"] == NO_TOTALS


# Requests the check cannot read.

def many_ids(count):
    return ["00000000-0000-4000-8000-" + str(number).zfill(12) for number in range(1, count + 1)]


def test_request_that_is_not_json():
    bad_request('{"selection": ')
    bad_request('{"orderIds": NaN}')


def test_request_with_a_key_twice():
    bad_request('{"selection": "due_now", "selection": "due_now"}')


def test_request_that_is_not_an_object():
    for text in ('["due_now"]', '"due_now"', "null", "7"):
        bad_request(text)


def test_request_with_both_keys():
    bad_request({"selection": "due_now", "orderIds": many_ids(1)})


def test_request_with_neither_key():
    bad_request({})


def test_request_with_another_key():
    bad_request({"selection": "due_now", "note": "today"})
    bad_request({"orderIds": many_ids(1), "note": "today"})


def test_selection_other_than_due_now():
    for selection in ("today", "DUE_NOW", None, ["due_now"]):
        bad_request({"selection": selection})


def test_order_ids_empty():
    bad_request({"orderIds": []})


def test_order_ids_over_504():
    bad_request({"orderIds": many_ids(505)})


def test_order_ids_up_to_504_are_read():
    result = check(blank_input(), {"orderIds": many_ids(504)})
    assert result["selected"] == 504
    assert [item["reason"] for item in result["refused"]] == ["unknown"] * 504
    assert result["accepted"] == [] and result["releaseDigest"] is None


def test_order_ids_not_in_a_list():
    bad_request({"orderIds": many_ids(1)[0]})


def test_order_id_given_twice():
    bad_request({"orderIds": many_ids(1) * 2})


def test_order_id_that_is_not_a_string():
    for entry in (7, None, ["x"], "", "x" * 201):
        bad_request({"orderIds": [entry]})


# Inputs the check cannot plan: each answers what plan_json answers for the same input.

def plan_error(document):
    answer = json.loads(contrast_engine.plan_json(document if isinstance(document, str) else json.dumps(document)))
    assert answer["ok"] is False, "plan_json planned the input"
    return answer["error"]


def test_input_that_is_not_json():
    error = refusal("not json", {"selection": "due_now"})
    assert error["code"] == "server_error"
    assert error == plan_error("not json")


def test_input_that_breaks_the_model(blank):
    document = blank()
    document["lots"] = [{"lotId": "L1", "partId": CANES, "quantity": "1.5", "expiry": "2027-01-20 10:00:00"}]
    error = refusal(document, {"selection": "due_now"})
    assert error["code"] == "data_error" and error["errors"]
    assert error == plan_error(document)


def test_input_that_breaks_the_rules(blank, monkeypatch):
    breach = {"code": "over_reserved", "table": "lots", "id": "L1", "field": "quantity", "value": "480.00"}
    monkeypatch.setattr(rules, "check", lambda reading: [dict(breach)])
    error = refusal(blank(), {"selection": "due_now"})
    assert error["code"] == "data_error"
    assert error["errors"] == [breach]
    assert error == plan_error(blank())
