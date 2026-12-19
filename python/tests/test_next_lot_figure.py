"""The next lot the board names: the figures' nextLots, one entry per ingredient of the input.

For one unit on the planning date, under the reading of the shelf life's last day that the input names, each entry is
the lot next_lots_json names first for the same input ({"lotId", "expiry"}), or null exactly where no lot of that
ingredient may ship. The plan stores the entries when it is published, and the board answers its nextLot from them, so
the contest tasks' row, the start's task line and GET /lots/next name one lot.
"""

import json

import pytest

from conftest import FRIDAY, build_input
from test_evidence import GINGERBREAD, ok_result
from test_last_day import COUNTS, TOO_SOON, friday

READINGS = (COUNTS, TOO_SOON)


def first_lot(text, part_id):
    """The lot next_lots_json names first for one unit of part_id on the planning date, as {lotId, expiry}, or None."""
    request = json.dumps({"partId": part_id, "quantity": 1, "shipDate": None})
    lot = ok_result("next_lots_json", text, request)["lot"]
    return None if lot is None else {"lotId": lot["lotId"], "expiry": lot["expiry"]}


def part_ids(text):
    """Every ingredient the input names, as the engine counts them: by a lot, a BOM row, an inbound or a receipt line."""
    document = json.loads(text)
    parts = {lot["partId"] for lot in document["lots"]}
    parts.update(row["partId"] for row in document["bom"])
    parts.update(line["partId"] for shipment in document["inbound"] for line in shipment["lines"])
    parts.update(line["partId"] for receipt in document["receipts"] for line in receipt["lines"])
    return sorted(parts)


@pytest.mark.parametrize("reading", READINGS)
def test_each_ingredient_names_the_lot_the_call_names_first(reading):
    text = friday(reading)
    next_lots = ok_result("figures_json", text)["nextLots"]
    assert sorted(next_lots) == part_ids(text)
    for part_id in part_ids(text):
        assert next_lots[part_id] == first_lot(text, part_id), part_id


@pytest.mark.parametrize("reading", READINGS)
def test_the_gingerbread_lot_is_the_call_s_and_has_an_expiry(reading):
    entry = ok_result("figures_json", friday(reading))["nextLots"][GINGERBREAD]
    assert entry == first_lot(friday(reading), GINGERBREAD)
    assert set(entry) == {"lotId", "expiry"}
    assert entry["lotId"] and entry["expiry"]


def test_the_two_readings_name_different_gingerbread_lots():
    # The gingerbread lot that expires on the 21st day ships only when the last day counts.
    counts = ok_result("figures_json", friday(COUNTS))["nextLots"][GINGERBREAD]
    too_soon = ok_result("figures_json", friday(TOO_SOON))["nextLots"][GINGERBREAD]
    assert counts["lotId"] != too_soon["lotId"]
    assert counts["expiry"] < too_soon["expiry"]


@pytest.mark.parametrize("reading", READINGS)
def test_an_ingredient_with_no_lot_that_may_ship_is_null(reading):
    document = build_input(FRIDAY)
    document["settings"]["shelfLifeLastDay"] = reading
    # Every gingerbread lot expired before the planning date: the call names no lot, and the entry is null.
    for lot in document["lots"]:
        if lot["partId"] == GINGERBREAD:
            lot["expiry"] = "2026-01-01 00:00:00"
    text = json.dumps(document)
    assert first_lot(text, GINGERBREAD) is None
    assert ok_result("figures_json", text)["nextLots"][GINGERBREAD] is None


@pytest.mark.parametrize("reading", READINGS)
def test_after_the_release_of_the_orders_due_now_each_entry_is_still_the_call_s(reading, released_due_now):
    document = build_input(FRIDAY, releases=released_due_now["releases"],
                           reservations=released_due_now["reservations"])
    document["settings"]["shelfLifeLastDay"] = reading
    text = json.dumps(document)
    next_lots = ok_result("figures_json", text)["nextLots"]
    assert sorted(next_lots) == part_ids(text)
    for part_id in part_ids(text):
        assert next_lots[part_id] == first_lot(text, part_id), part_id
