"""The next lot under both readings of the shelf life's last day, held to the reference.

Three lots of the supplied data expire on 1 January 2027, the last day of the shelf life for an order shipping on the
planning date: one each of gingerbread cookies (PART004), PART007 and PART011. When the last day counts, each is the
next lot of its ingredient; when it is too soon, it is passed over as too close to expiry and the next lot is a later
one. The instance gives the answer under the reading in force with the other reading's lot beside it, both from
next_lots_json, one with the setting and one without; here every such answer, under either reading, is compared whole
with the reference's lot function for the same request, so whoever holds a reference answer for either reading
finds that lot in ours.
"""

import functools
import importlib.util
import json

import pytest

from conftest import FRIDAY, REFERENCE, build_input
from contrast_engine import rules
from test_evidence import compare, ok_result

COUNTS, TOO_SOON = "counts", "too_soon"
SHELF_LIFE_DAYS = 21
# The lots that expire on the last day of the shelf life for the planning date, by ingredient: id and units.
ON_THE_DAY = {"PART004": ("d205327a", 70), "PART007": ("9127f772", 2900), "PART011": ("d087019c", 410)}


@functools.lru_cache(maxsize=None)
def reference():
    spec = importlib.util.spec_from_file_location("reference_allocation_last_day", REFERENCE / "allocation.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@functools.lru_cache(maxsize=None)
def friday(value):
    """The supplied data's input for Friday under the reading value; counts is left out, as the instance leaves it."""
    document = build_input(FRIDAY)
    if value == TOO_SOON:
        document["settings"]["shelfLifeLastDay"] = TOO_SOON
    else:
        del document["settings"]["shelfLifeLastDay"]
    return json.dumps(document)


def engine_answer(value, part_id, quantity, ship_date):
    request = json.dumps({"partId": part_id, "quantity": quantity, "shipDate": ship_date})
    return ok_result("next_lots_json", friday(value), request)


def reference_answer(value, part_id, quantity, ship_date):
    ref = reference()
    answer = ref.next_lots(ref.PLANNING_DATE, ref.supplied_lots(), part_id, quantity, ship_date,
                           inclusive=value == COUNTS)
    return {key: item for key, item in answer.items() if key != "requestedShipDate"}


def lots_on_the_day():
    """{partId: (the first eight characters of the lot's id, its units)} of the lots expiring on the boundary day."""
    day = rules.boundary(FRIDAY, SHELF_LIFE_DAYS)
    return {lot["partId"]: (lot["lotId"][:8], int(float(lot["quantity"])))
            for lot in build_input(FRIDAY)["lots"] if (lot.get("expiry") or "")[:10] == day}


def test_three_lots_expire_on_the_last_day():
    assert rules.boundary(FRIDAY, SHELF_LIFE_DAYS) == "2027-01-01"
    assert lots_on_the_day() == ON_THE_DAY


# Every request: the three ingredients, a unit, the lot on the day's units and one more, on three ship dates.
REQUESTS = [(part_id, quantity, ship_date)
            for part_id, (_, units) in sorted(ON_THE_DAY.items())
            for quantity in (1, units, units + 1)
            for ship_date in (None, "2026-12-12", "2026-12-20")]


@pytest.mark.parametrize("value", [COUNTS, TOO_SOON])
@pytest.mark.parametrize("part_id, quantity, ship_date", REQUESTS,
                         ids=[" ".join(map(str, request)) for request in REQUESTS])
def test_the_engine_agrees_with_the_reference_under_each_reading(value, part_id, quantity, ship_date):
    what = value + " " + part_id + " x" + str(quantity) + " ship " + str(ship_date)
    compare(reference_answer(value, part_id, quantity, ship_date), engine_answer(value, part_id, quantity, ship_date),
            what)


@pytest.mark.parametrize("part_id", sorted(ON_THE_DAY))
def test_the_lot_on_the_day_is_next_only_when_the_last_day_counts(part_id):
    lot_on_the_day, units = ON_THE_DAY[part_id]
    counts = engine_answer(COUNTS, part_id, 1, None)
    too_soon = engine_answer(TOO_SOON, part_id, 1, None)
    assert counts["boundary"] == too_soon["boundary"] == "2027-01-01"
    assert counts["lot"]["lotId"][:8] == lot_on_the_day
    assert counts["lot"]["freeQuantity"] == units
    other = too_soon["lot"]["lotId"]
    assert other[:8] != lot_on_the_day
    # The other reading's lot is the reference's, and expires after the last day.
    assert other == reference_answer(TOO_SOON, part_id, 1, None)["lot"]["lotId"]
    assert too_soon["lot"]["expiry"][:10] > "2027-01-01"
    passed_over = {lot["lotId"][:8]: lot["status"] for lot in too_soon["skipped"]}
    assert passed_over[lot_on_the_day] == "shelf_life_too_short"
    assert lot_on_the_day not in {lot["lotId"][:8] for lot in counts["skipped"]}
    # Both readings' lots are candidates when the last day counts: the other reading's lot comes second there.
    assert [lot["lotId"] for lot in counts["candidates"][:2]] == [counts["lot"]["lotId"], other]


@pytest.mark.parametrize("part_id", sorted(ON_THE_DAY))
def test_a_ship_date_one_day_later_passes_the_lot_over_under_both_readings(part_id):
    # Shipping on 12 December the last day is 2 January, so the lot of 1 January is too soon under both readings.
    counts = engine_answer(COUNTS, part_id, 1, "2026-12-12")
    too_soon = engine_answer(TOO_SOON, part_id, 1, "2026-12-12")
    assert counts["boundary"] == "2027-01-02"
    assert counts["lot"]["lotId"][:8] != ON_THE_DAY[part_id][0]
    assert too_soon["lot"]["lotId"][:8] != ON_THE_DAY[part_id][0]
