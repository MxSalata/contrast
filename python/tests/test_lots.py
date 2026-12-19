"""The next lot of a part, task 2, through next_lots_json, held to the reference's lot examples.

Every answer is read through its envelope and compared whole with its entry of extras.json
lotExamples, found by the entry's label and its example's partId, quantity and
requestedShipDate (the reference's name for the request's shipDate; None is a null shipDate).
The example holds every key of the answer and, besides, the requested ship date, which the
answer does not repeat. Each test also checks, from the reference's own fields, the one thing
its request is about, so a test that passed on an empty or wrong example would still fail.

Inputs: F3, the Friday snapshot; the same after the release of the orders due now (the
released_due_now fixture); and F3 with the one reservation the reference's
fridayWithReservation entry holds.
"""

import ast
import json

import pytest

from conftest import FRIDAY, PYTHON_DIR, build_input
from test_evidence import compare, friday_text, nonempty, ok_result, refusal

ANSWER_KEYS = {"partId", "quantity", "planningDate", "shipDateForPlanning", "boundary", "result", "shortfall",
               "freeEligibleUnits", "lot", "picks", "candidates", "skipped"}
LOT_VIEW_KEYS = {"lotId", "partId", "expiry", "quantity", "freeQuantity", "lotKind", "simulated", "status",
                 "pickedQuantity"}
PICK_KEYS = {"partId", "lotId", "quantity", "expiry", "lotKind"}
# The reasons a lot is passed over when it is examined on its own, never against the queue.
SKIP_REASONS = {"expired", "no_expiry", "shelf_life_too_short", "empty", "fully_reserved"}
TAKEN = "taken_by_earlier_orders"

FRIDAY_LABEL = "friday"
AFTER_DUE_NOW = "afterReleaseOfDueNow"
WITH_RESERVATION = "fridayWithReservation"
# The release under which the reference's one reservation is put in the input: the input takes
# a reservation only as part of a release of an order.
RESERVATION_RELEASE_ID = "rel-1-1"

# Every request of the reference's lot examples: label, part, quantity, requested ship date.
EXAMPLES = (
    (FRIDAY_LABEL, "PART004", 4, None),
    (FRIDAY_LABEL, "PART002", 1, "2027-01-20"),
    (FRIDAY_LABEL, "PART001", 1, None),
    (FRIDAY_LABEL, "PART001", 71, None),
    (FRIDAY_LABEL, "PART016", 1, None),
    (AFTER_DUE_NOW, "PART001", 4, None),
    (FRIDAY_LABEL, "PART004", 1, "2026-12-01"),
    (FRIDAY_LABEL, "PART001", 4, None),
    (FRIDAY_LABEL, "PART001", 70, None),
    (FRIDAY_LABEL, "PART001", 4, "2027-01-20"),
    (FRIDAY_LABEL, "PART004", 1, None),
    (FRIDAY_LABEL, "PART004", 10, None),
    (FRIDAY_LABEL, "PART004", 100, None),
    (AFTER_DUE_NOW, "PART004", 100, None),
    (FRIDAY_LABEL, "PART004", 1, "2026-12-12"),
    (FRIDAY_LABEL, "PART001", 1, "2026-12-01"),
    (WITH_RESERVATION, "PART001", 1, None),
)


# The reference's examples and the inputs they stand on.

def lot_example(extras, label, part_id, quantity, ship_date):
    """The one lotExamples entry of this label and request."""
    matches = [entry for entry in nonempty(extras["lotExamples"], "extras.json lotExamples")
               if entry["label"] == label and entry["example"]["partId"] == part_id
               and entry["example"]["quantity"] == quantity and entry["example"]["requestedShipDate"] == ship_date]
    assert len(matches) == 1, (label, part_id, quantity, ship_date, str(len(matches)) + " lotExamples entries match")
    return matches[0]


def after_due_now_text(released):
    return json.dumps(build_input(FRIDAY, releases=released["releases"], reservations=released["reservations"]))


def with_reservation_text(entry):
    """F3 with the entry's reservations, under one release of the first open order by id."""
    document = build_input(FRIDAY)
    reserved = nonempty(entry["reservations"], "the reservations of " + entry["label"])
    order_id = sorted(order["orderId"] for order in nonempty(document["orders"], "the open orders"))[0]
    document["releases"] = [{"releaseId": RESERVATION_RELEASE_ID, "orderIds": [order_id]}]
    document["reservations"] = [{"releaseId": RESERVATION_RELEASE_ID, "orderId": order_id, "lotId": row["lotId"],
                                 "quantity": row["quantity"]} for row in reserved]
    return json.dumps(document)


def input_text(label, entry, released):
    if label == FRIDAY_LABEL:
        return friday_text()
    if label == AFTER_DUE_NOW:
        return after_due_now_text(released)
    if label == WITH_RESERVATION:
        return with_reservation_text(entry)
    raise AssertionError("no input for the label " + label)


def lots_request(part_id, quantity, ship_date):
    return json.dumps({"partId": part_id, "quantity": quantity, "shipDate": ship_date})


def next_lots(text, part_id, quantity, ship_date):
    return ok_result("next_lots_json", text, lots_request(part_id, quantity, ship_date))


def check_shape(answer, what):
    assert set(answer) == ANSWER_KEYS, what + ": the answer's keys are " + repr(sorted(answer))
    views = ([answer["lot"]] if answer["lot"] is not None else []) + answer["candidates"] + answer["skipped"]
    nonempty(answer["candidates"] + answer["skipped"], what + ": the lots of the part")
    for view in views:
        assert set(view) == LOT_VIEW_KEYS, what + ": a lot's keys are " + repr(sorted(view))
    for pick in answer["picks"]:
        assert set(pick) == PICK_KEYS, what + ": a pick's keys are " + repr(sorted(pick))


def held(extras, label, part_id, quantity, ship_date, released=None):
    """next_lots_json's answer for one example, compared whole with the reference's."""
    entry = lot_example(extras, label, part_id, quantity, ship_date)
    expected = {key: value for key, value in entry["example"].items() if key != "requestedShipDate"}
    what = label + " " + part_id + " x" + str(quantity) + " ship " + str(ship_date)
    answer = next_lots(input_text(label, entry, released), part_id, quantity, ship_date)
    check_shape(answer, what)
    compare(expected, answer, what)
    return answer


def statuses(views):
    return [view["status"] for view in views]


# One test per example, the README's call first.

def test_the_readme_call_for_part004_passes_over_the_boundary_day_lot(extras):
    answer = held(extras, FRIDAY_LABEL, "PART004", 1, None)
    assert answer["shipDateForPlanning"] == answer["planningDate"]
    assert [pick["lotId"] for pick in answer["picks"]] == [answer["lot"]["lotId"]]
    # The last day is too soon: the lot that expires on the boundary day is passed over, and the lot picked expires
    # after it.
    assert answer["lot"]["expiry"][:10] > answer["boundary"]
    assert [view["status"] for view in answer["skipped"] if view["expiry"][:10] == answer["boundary"]] == [
        "shelf_life_too_short"]


def test_four_of_part004_come_from_the_first_lot_after_the_boundary_day(extras):
    answer = held(extras, FRIDAY_LABEL, "PART004", 4, None)
    # The last day is too soon: the first candidate is the first lot that expires after the boundary day.
    assert answer["lot"]["expiry"][:10] > answer["boundary"]
    assert answer["lot"]["status"] == "picked" and answer["lot"]["pickedQuantity"] == 4
    assert set(statuses(answer["skipped"])) == {"expired", "shelf_life_too_short"}


def test_part002_shipped_on_20_january_has_no_lot_that_lasts(extras):
    answer = held(extras, FRIDAY_LABEL, "PART002", 1, "2027-01-20")
    assert answer["shipDateForPlanning"] == "2027-01-20"
    assert answer["result"] == "none_free" and answer["lot"] is None and answer["candidates"] == []
    assert answer["freeEligibleUnits"] == 0 and answer["shortfall"] == 1 and answer["picks"] == []
    assert set(statuses(nonempty(answer["skipped"], "the skipped lots"))) == {"shelf_life_too_short"}


def test_one_cane_comes_from_the_first_lot_to_expire_and_the_empty_lot_is_skipped(extras):
    answer = held(extras, FRIDAY_LABEL, "PART001", 1, None)
    assert answer["lot"]["lotId"] == answer["candidates"][0]["lotId"] == answer["picks"][0]["lotId"]
    assert statuses(answer["skipped"]) == ["empty"]


def test_seventy_one_canes_are_not_enough_and_nothing_is_picked(extras):
    answer = held(extras, FRIDAY_LABEL, "PART001", 71, None)
    assert answer["result"] == "not_enough" and answer["picks"] == []
    assert set(statuses(nonempty(answer["candidates"], "the candidates"))) == {"candidate"}
    assert answer["shortfall"] == 71 - answer["freeEligibleUnits"] > 0


def test_one_of_part016_passes_over_the_expired_lot_and_two_that_expire_too_soon(extras):
    answer = held(extras, FRIDAY_LABEL, "PART016", 1, None)
    assert sorted(statuses(answer["skipped"])) == ["expired", "shelf_life_too_short", "shelf_life_too_short"]
    assert answer["freeEligibleUnits"] == sum(view["freeQuantity"] for view in answer["candidates"])


def test_after_the_due_now_release_every_cane_lot_is_fully_reserved_or_empty(extras, released_due_now):
    answer = held(extras, AFTER_DUE_NOW, "PART001", 4, None, released_due_now)
    assert answer["result"] == "none_free" and answer["candidates"] == [] and answer["shortfall"] == 4
    assert set(statuses(nonempty(answer["skipped"], "the skipped lots"))) == {"fully_reserved", "empty"}


def test_a_ship_date_before_the_planning_date_is_raised_to_it(extras):
    answer = held(extras, FRIDAY_LABEL, "PART004", 1, "2026-12-01")
    assert answer["shipDateForPlanning"] == answer["planningDate"] == FRIDAY
    # The raised request answers exactly as one with no ship date.
    assert answer == next_lots(friday_text(), "PART004", 1, None)


def test_four_canes_come_from_the_first_lot_to_expire(extras):
    answer = held(extras, FRIDAY_LABEL, "PART001", 4, None)
    assert answer["picks"] == [{"partId": "PART001", "lotId": answer["lot"]["lotId"], "quantity": 4,
                                "expiry": answer["lot"]["expiry"], "lotKind": answer["lot"]["lotKind"]}]


def test_seventy_canes_take_ten_from_each_of_the_seven_lots(extras):
    answer = held(extras, FRIDAY_LABEL, "PART001", 70, None)
    candidates = nonempty(answer["candidates"], "the candidates")
    assert [pick["lotId"] for pick in answer["picks"]] == [view["lotId"] for view in candidates]
    assert set(statuses(candidates)) == {"picked"}
    assert [pick["quantity"] for pick in answer["picks"]] == [view["freeQuantity"] for view in candidates]


def test_four_canes_shipped_on_20_january_still_come_from_the_first_lot(extras):
    answer = held(extras, FRIDAY_LABEL, "PART001", 4, "2027-01-20")
    assert answer["shipDateForPlanning"] == "2027-01-20"
    friday_answer = next_lots(friday_text(), "PART001", 4, None)
    assert answer["picks"] == friday_answer["picks"] and answer["boundary"] > friday_answer["boundary"]


def test_ten_of_part004_come_from_the_boundary_day_lot(extras):
    answer = held(extras, FRIDAY_LABEL, "PART004", 10, None)
    assert [(pick["lotId"], pick["quantity"]) for pick in answer["picks"]] == [(answer["lot"]["lotId"], 10)]


def test_a_hundred_of_part004_take_the_boundary_day_lot_and_thirty_from_the_next(extras):
    answer = held(extras, FRIDAY_LABEL, "PART004", 100, None)
    candidates = answer["candidates"]
    assert [pick["lotId"] for pick in answer["picks"]] == [view["lotId"] for view in candidates[:2]]
    # The first lot gives all it has free and the next one the rest.
    assert answer["picks"][0]["quantity"] == candidates[0]["freeQuantity"]
    assert sum(pick["quantity"] for pick in answer["picks"]) == 100


def test_a_hundred_of_part004_after_the_due_now_release_take_three_lots(extras, released_due_now):
    answer = held(extras, AFTER_DUE_NOW, "PART004", 100, None, released_due_now)
    assert len(answer["picks"]) == 3 and sum(pick["quantity"] for pick in answer["picks"]) == 100
    friday_answer = next_lots(friday_text(), "PART004", 100, None)
    # The release leaves less of the boundary-day lot free than Friday had.
    assert answer["candidates"][0]["lotId"] == friday_answer["candidates"][0]["lotId"]
    assert answer["candidates"][0]["freeQuantity"] < friday_answer["candidates"][0]["freeQuantity"]


def test_a_ship_date_one_day_later_passes_over_the_boundary_day_lot(extras):
    answer = held(extras, FRIDAY_LABEL, "PART004", 1, "2026-12-12")
    friday = next_lots(friday_text(), "PART004", 1, None)
    boundary_day_lot = next(view["lotId"] for view in friday["skipped"] if view["expiry"][:10] == friday["boundary"])
    skipped = {view["lotId"]: view["status"] for view in answer["skipped"]}
    assert skipped.get(boundary_day_lot) == "shelf_life_too_short"
    assert answer["lot"]["lotId"] != boundary_day_lot


def test_one_cane_with_an_early_ship_date_plans_for_the_planning_date(extras):
    answer = held(extras, FRIDAY_LABEL, "PART001", 1, "2026-12-01")
    assert answer["shipDateForPlanning"] == answer["planningDate"] == FRIDAY
    assert answer == next_lots(friday_text(), "PART001", 1, None)


def test_ten_reserved_canes_make_the_first_lot_fully_reserved(extras):
    entry = lot_example(extras, WITH_RESERVATION, "PART001", 1, None)
    answer = held(extras, WITH_RESERVATION, "PART001", 1, None)
    reserved = {row["lotId"] for row in entry["reservations"]}
    skipped = {view["lotId"]: view for view in answer["skipped"]}
    for lot_id in nonempty(reserved, "the reserved lots"):
        assert skipped[lot_id]["status"] == "fully_reserved" and skipped[lot_id]["freeQuantity"] == 0, lot_id
    assert answer["lot"]["lotId"] not in reserved


# Across the examples.

@pytest.mark.parametrize("example", EXAMPLES, ids=[" ".join(map(str, example)) for example in EXAMPLES])
def test_no_answer_names_taken_by_earlier_orders(extras, released_due_now, example):
    label, part_id, quantity, ship_date = example
    entry = lot_example(extras, label, part_id, quantity, ship_date)
    answer = next_lots(input_text(label, entry, released_due_now), part_id, quantity, ship_date)
    views = ([answer["lot"]] if answer["lot"] is not None else []) + answer["candidates"] + answer["skipped"]
    for view in nonempty(views, "the lots of the answer"):
        assert view["status"] in SKIP_REASONS | {"candidate", "picked"}, view
    assert TAKEN not in json.dumps(answer)


def test_the_examples_list_every_entry_of_the_reference(extras):
    # Each example of the reference has its own test above, and EXAMPLES lists them all.
    assert len(EXAMPLES) == len(set(EXAMPLES))
    listed = [(entry["label"], entry["example"]["partId"], entry["example"]["quantity"],
               entry["example"]["requestedShipDate"]) for entry in nonempty(extras["lotExamples"], "lotExamples")]
    assert sorted(listed, key=repr) == sorted(EXAMPLES, key=repr)


# The task's calls: the README's call as typed, then the nine calls of the task's check. A call
# that writes the planning date answers as the example with no ship date.
TASK_CALLS = (
    ((FRIDAY_LABEL, "PART004", 1, FRIDAY), None),
    ((FRIDAY_LABEL, "PART004", 100, FRIDAY), None),
    ((FRIDAY_LABEL, "PART004", 1, "2026-12-12"), "2026-12-12"),
    ((FRIDAY_LABEL, "PART004", 1, "2026-12-01"), "2026-12-01"),
    ((FRIDAY_LABEL, "PART016", 1, FRIDAY), None),
    ((FRIDAY_LABEL, "PART001", 71, FRIDAY), None),
    ((FRIDAY_LABEL, "PART002", 1, "2027-01-20"), "2027-01-20"),
    ((AFTER_DUE_NOW, "PART001", 4, FRIDAY), None),
    ((AFTER_DUE_NOW, "PART004", 100, FRIDAY), None),
)


@pytest.mark.parametrize("call, example_ship_date", TASK_CALLS,
                         ids=[" ".join(map(str, call)) for call, _ in TASK_CALLS])
def test_each_call_of_the_task_answers_as_its_example(extras, released_due_now, call, example_ship_date):
    label, part_id, quantity, ship_date = call
    entry = lot_example(extras, label, part_id, quantity, example_ship_date)
    expected = {key: value for key, value in entry["example"].items() if key != "requestedShipDate"}
    answer = next_lots(input_text(label, entry, released_due_now), part_id, quantity, ship_date)
    check_shape(answer, repr(call))
    compare(expected, answer, repr(call))


def test_the_readme_call_as_typed_answers_one_of_part004_for_the_planning_date(extras):
    # The README's call names the part only: the quantity is 1 and there is no ship date.
    entry = lot_example(extras, FRIDAY_LABEL, "PART004", 1, None)
    expected = {key: value for key, value in entry["example"].items() if key != "requestedShipDate"}
    compare(expected, next_lots(friday_text(), "PART004", 1, None), "the README's call")


def test_a_basket_id_is_not_a_part_and_is_not_found():
    error = refusal("next_lots_json", friday_text(), lots_request("PROD007", 1, None))
    assert error["code"] == "not_found", error


# One function decides which lots may serve, for the lot answer and for the allocation alike.

MODULES = PYTHON_DIR / "contrast_engine"
# What a module would call if it tested a lot itself rather than through the lots module.
OWN_LOT_TESTS = {"is_expired", "is_eligible", "_reason"}
LOT_FIELDS_TESTED = {"expiry", "quantity"}


def function_node(module, name):
    tree = ast.parse((MODULES / module).read_text(encoding="utf-8"))
    found = [node for node in ast.walk(tree) if isinstance(node, ast.FunctionDef) and node.name == name]
    assert len(found) == 1, module + " defines " + name + " " + str(len(found)) + " times"
    return found[0]


def called_names(node):
    """(object, name) of every call in a function: ("lots", "examine") for lots.examine(), (None, "examine") for examine()."""
    names = []
    for call in ast.walk(node):
        if isinstance(call, ast.Call):
            if isinstance(call.func, ast.Name):
                names.append((None, call.func.id))
            elif isinstance(call.func, ast.Attribute):
                owner = call.func.value.id if isinstance(call.func.value, ast.Name) else "?"
                names.append((owner, call.func.attr))
    return names


def compared_fields(node):
    """The constant keys read by a subscript inside a comparison of the function."""
    fields = set()
    for compare_node in ast.walk(node):
        if isinstance(compare_node, ast.Compare):
            for part in ast.walk(compare_node):
                if isinstance(part, ast.Subscript) and isinstance(part.slice, ast.Constant):
                    fields.add(part.slice.value)
    return fields


def test_the_lot_answer_and_the_allocation_call_the_one_lot_function():
    next_lots_node = function_node("lots.py", "next_lots")
    # The allocation's pass is _allocation, which allocation() and allocation_without_turns() both run.
    allocation_node = function_node("allocate.py", "_allocation")
    # The entry point and the figures' next lots both reach the lot function through _next_lots_of.
    entry_node = function_node("__init__.py", "_next_lots_of")
    assert (None, "_next_lots_of") in called_names(function_node("__init__.py", "_next_lots"))
    assert (None, "_next_lots_of") in called_names(function_node("__init__.py", "_first_lots"))
    # The lot answer examines the lots once, as the allocation does at each order's turn.
    assert called_names(next_lots_node).count((None, "examine")) == 1
    assert ("lots", "examine") in called_names(allocation_node)
    assert ("lots", "next_lots") in called_names(entry_node)
    assert not [name for name in called_names(entry_node) if name[1] == "examine"]
    for module, node in (("lots.py next_lots", next_lots_node), ("allocate.py allocation", allocation_node),
                         ("__init__.py _next_lots", function_node("__init__.py", "_next_lots")),
                         ("__init__.py _next_lots_of", entry_node), ("__init__.py _first_lots",
                                                                     function_node("__init__.py", "_first_lots"))):
        own = sorted({name for _, name in called_names(node)} & OWN_LOT_TESTS)
        assert not own, module + " tests a lot itself: " + repr(own)
        tested = sorted(compared_fields(node) & LOT_FIELDS_TESTED)
        assert not tested, module + " compares a lot's " + repr(tested) + " itself"
    # The lot answer passes on the reading of the boundary day its caller took from the input, and nothing else.
    for call in ast.walk(next_lots_node):
        if isinstance(call, ast.Call) and isinstance(call.func, ast.Name) and call.func.id == "examine":
            assert [keyword.arg for keyword in call.keywords] == [] and len(call.args) == 5
            assert isinstance(call.args[4], ast.Name) and call.args[4].id == "exclusive"
