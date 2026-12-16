"""The setting shelfLifeLastDay: whether a lot that expires on an order's boundary day may ship.

"counts" lets it ship; "too_soon", the start's default, does not. Every entry point takes the value from
the input's settings and from nowhere else. With "counts", every answer is the answer of an input that
does not name the setting at all. Times of day are never compared: a lot expiring at 00:00:00 or at
23:59:59 on the boundary day is judged by its date alone.
"""

import json

import pytest

import contrast_engine
from conftest import FRIDAY, blank_input, build_input, too_soon
from contrast_engine import allocate, canonical, lots, model
from test_evidence import GINGERBREAD, OVERDUE_CANES, ok_result, refusal

COUNTS, TOO_SOON = "counts", "too_soon"
# The lot of the gingerbread part that expires exactly 21 days after the planning date, and the next one.
BOUNDARY_LOT = "d205327a"
NEXT_LOT = "7c6c1fec"


def friday(value=None):
    """The supplied data's input for Friday under the reading value, or naming none when value is None."""
    document = build_input(FRIDAY)
    if value is None:
        del document["settings"]["shelfLifeLastDay"]
    else:
        document["settings"]["shelfLifeLastDay"] = value
    return json.dumps(document)


def by_state(plan):
    return {row["state"]: (row["orders"], row["baskets"]) for row in plan["summary"]["byState"]}


def small(value=None, lot_expiries=("2027-01-01 11:05:00",), committed=FRIDAY, days=21):
    """One order of one basket of one unit of P1, and one lot of P1 per expiry, five units each."""
    document = blank_input()
    document["settings"]["shelfLifeDays"] = days
    if value is not None:
        document["settings"]["shelfLifeLastDay"] = value
    document["orders"] = [{"orderId": "O1", "customerId": "C1", "status": "Open", "placedDate": "2026-12-01",
                           "requestedShipDate": committed, "committedShipDate": committed}]
    document["orderLines"] = [{"lineId": "O1-10", "orderId": "O1", "lineNumber": 10, "basketId": "B1", "quantity": 1}]
    document["bom"] = [{"basketId": "B1", "partId": "P1", "quantity": 1}]
    document["lots"] = [{"lotId": "L" + str(index), "partId": "P1", "quantity": 5, "expiry": expiry}
                        for index, expiry in enumerate(lot_expiries, start=1)]
    return document


def state(document):
    return ok_result("plan_json", json.dumps(document))["orders"][0]["state"]


# counts: nothing moves.

@pytest.mark.parametrize("name, request_text", [
    ("plan_json", None),
    ("figures_json", None),
    ("next_lots_json", json.dumps({"partId": GINGERBREAD, "quantity": 1, "shipDate": None})),
    ("effect_json", json.dumps({"shipmentId": OVERDUE_CANES})),
])
def test_counts_named_is_the_input_that_does_not_name_it(name, request_text):
    texts = (request_text,) if request_text else ()
    entry = getattr(contrast_engine, name)
    assert entry(friday(COUNTS), *texts) == entry(friday(), *texts)


def test_the_rules_digest_takes_the_setting_only_when_it_is_too_soon():
    base = dict(model.read(friday()).document["settings"])
    assert canonical.rule_names(base) == canonical.RULES_FIELDS
    assert canonical.rules_hash(dict(base, shelfLifeLastDay=COUNTS), "1.0.0") == canonical.rules_hash(base, "1.0.0")
    assert canonical.rule_names(dict(base, shelfLifeLastDay=TOO_SOON)) == tuple(
        sorted(canonical.RULES_FIELDS + ("shelfLifeLastDay",)))
    assert canonical.rules_hash(dict(base, shelfLifeLastDay=TOO_SOON), "1.0.0") != canonical.rules_hash(base, "1.0.0")
    plain, other = ok_result("plan_json", friday()), ok_result("plan_json", friday(TOO_SOON))
    assert plain["rulesHash"] != other["rulesHash"]


def test_a_value_that_is_neither_is_a_data_error():
    document = small()
    document["settings"]["shelfLifeLastDay"] = "toosoon"
    error = refusal("plan_json", json.dumps(document))
    assert "shelfLifeLastDay" in json.dumps(error)


# The supplied data, Friday 11 December 2026, under "too_soon".

def test_friday_under_too_soon():
    default, other = ok_result("plan_json", friday()), ok_result("plan_json", friday(TOO_SOON))
    assert by_state(default)["ready"] == (178, 241)
    counts = by_state(other)
    assert counts["ready"] == (173, 231)
    assert counts["short"][0] == 139
    assert counts["no_lasting_stock"][0] == 192
    assert other["summary"]["openOrders"] == default["summary"]["openOrders"] == 504


def test_the_next_lot_of_gingerbread_under_each_value(extras):
    request = json.dumps({"partId": GINGERBREAD, "quantity": 1, "shipDate": None})
    default = ok_result("next_lots_json", friday(), request)
    other = ok_result("next_lots_json", friday(TOO_SOON), request)
    # The texts name this lot from the reference's example of the same call, made under the start's default, too_soon;
    # when the last day counts, it is the second candidate.
    example = extras["lotExamples"][5]["example"]
    assert (example["partId"], example["lot"]["lotId"]) == (GINGERBREAD, other["picks"][0]["lotId"])
    assert default["candidates"][1]["lotId"] == example["lot"]["lotId"]
    assert default["boundary"] == other["boundary"] == "2027-01-01"
    assert default["picks"][0]["lotId"].startswith(BOUNDARY_LOT)
    assert other["picks"][0]["lotId"].startswith(NEXT_LOT)
    passed_over = {lot["lotId"][:8]: lot["status"] for lot in other["skipped"]}
    assert passed_over[BOUNDARY_LOT] == "shelf_life_too_short"
    assert BOUNDARY_LOT not in {lot["lotId"][:8] for lot in default["skipped"]}


def test_the_late_shipment_of_440_packs_under_too_soon():
    effect = ok_result("effect_json", friday(TOO_SOON), json.dumps({"shipmentId": OVERDUE_CANES}))
    assert effect["ordersGained"] == 104
    assert [(entry["partId"], entry["orders"]) for entry in effect["lostByPart"]] == [(GINGERBREAD, 9)]
    default = ok_result("effect_json", friday(), json.dumps({"shipmentId": OVERDUE_CANES}))
    assert default["ordersGained"] == 113
    assert [(entry["partId"], entry["orders"]) for entry in default["lostByPart"]] == [(GINGERBREAD, 10)]


# The boundary day on small inputs.

@pytest.mark.parametrize("expiry", ["2027-01-01 00:00:00", "2027-01-01 23:59:59"])
def test_the_boundary_day_at_any_time_is_judged_by_its_date(expiry):
    assert state(small(lot_expiries=(expiry,))) == "ready"
    assert state(small(COUNTS, lot_expiries=(expiry,))) == "ready"
    assert state(small(TOO_SOON, lot_expiries=(expiry,))) == "no_lasting_stock"
    # The day after serves under both; the day before under neither.
    assert state(small(TOO_SOON, lot_expiries=("2027-01-02 00:00:00",))) == "ready"
    assert state(small(lot_expiries=("2026-12-31 23:59:59",))) == "no_lasting_stock"


def test_a_future_order_has_its_own_boundary():
    # Committed for 20 December: the boundary is 10 January 2027, not the planning date's 1 January.
    on_its_day = ("2027-01-10 09:00:00",)
    assert state(small(lot_expiries=on_its_day, committed="2026-12-20")) == "ready"
    assert state(small(TOO_SOON, lot_expiries=on_its_day, committed="2026-12-20")) == "no_lasting_stock"
    assert state(small(lot_expiries=("2027-01-01 11:05:00",), committed="2026-12-20")) == "no_lasting_stock"


def test_no_days_of_shelf_life():
    # With 0 days a lot expiring on the planning date is not expired, and ships only when the last day counts.
    today = ("2026-12-11 18:00:00",)
    assert state(small(lot_expiries=today, days=0)) == "ready"
    assert state(small(TOO_SOON, lot_expiries=today, days=0)) == "no_lasting_stock"
    figures = ok_result("figures_json", json.dumps(small(TOO_SOON, lot_expiries=today, days=0)))
    assert [lot["band"] for lot in figures["lots"]] == ["inside_window"]


def test_a_lot_with_no_expiry_and_a_hypothetical_lot_keep_their_exceptions():
    for value in (COUNTS, TOO_SOON):
        # A lot with no expiry date is never usable stock, whatever the last day's reading.
        assert state(small(value, lot_expiries=(None,))) == "short"
        reading = model.read(json.dumps(small(value, lot_expiries=())))
        run = allocate.allocation(reading, hypothetical_lots=[lots.hypothetical_lot("S1", "P1", 5)])
        assert run.orders[0]["state"] == "ready", value


@pytest.mark.parametrize("value, window_to, bands, eligible", [
    (None, "2026-12-31", ["inside_window", "eligible", "eligible"], 10),
    (COUNTS, "2026-12-31", ["inside_window", "eligible", "eligible"], 10),
    (TOO_SOON, "2027-01-01", ["inside_window", "inside_window", "eligible"], 5),
])
def test_the_stock_picture_and_the_bands_around_the_boundary(value, window_to, bands, eligible):
    document = small(value, lot_expiries=("2026-12-31 12:00:00", "2027-01-01 12:00:00", "2027-01-02 12:00:00"))
    figures = ok_result("figures_json", json.dumps(document))
    assert figures["stockWindow"] == {"from": FRIDAY, "to": window_to, "boundaryDate": "2027-01-01"}
    assert [lot["band"] for lot in sorted(figures["lots"], key=lambda lot: lot["lotId"])] == bands
    stock = ok_result("plan_json", json.dumps(document))["summary"]["stock"]
    assert (stock["eligible"], stock["insideWindow"]) == (eligible, 15 - eligible)


def test_the_next_lot_call_on_a_small_input():
    request = json.dumps({"partId": "P1", "quantity": 1, "shipDate": None})
    document = small(lot_expiries=("2027-01-01 23:59:59", "2027-01-03 08:00:00"))
    assert ok_result("next_lots_json", json.dumps(document), request)["picks"][0]["lotId"] == "L1"
    document["settings"]["shelfLifeLastDay"] = TOO_SOON
    answer = ok_result("next_lots_json", json.dumps(document), request)
    assert answer["picks"][0]["lotId"] == "L2"
    assert [(lot["lotId"], lot["status"]) for lot in answer["skipped"]] == [("L1", "shelf_life_too_short")]


def test_the_evidence_names_the_setting_as_a_rule_only_when_it_is_too_soon():
    plain = canonical.rule_names(model.read(friday()).document["settings"])
    other = canonical.rule_names(model.read(friday(TOO_SOON)).document["settings"])
    assert "shelfLifeLastDay" not in plain and "shelfLifeLastDay" in other

