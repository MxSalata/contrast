"""Small inputs whose plans are worked out by hand, each built to catch one way an allocation goes wrong.

Every input goes through plan_json. The working of each expected figure is in
the comment above it, from the rules alone: the queue, first to expire, the
shelf-life boundary, free quantity, all-or-nothing picking, the cause of each
blocker and its order, and whole-number arithmetic at any size.

Unless a test says otherwise: the planning date is 11 Dec 2026, shelf life is
21 days, so an order shipping on 11 Dec needs lots expiring on or after
1 Jan 2027; basket PROD001 is one PART001; lots expire on 1 Mar 2027.
"""

import json
import re

import pytest

import contrast_engine
from contrast_engine import canonical

P = "2026-12-11"
FAR = "2027-03-01 10:00:00"


def _plan(document):
    text = contrast_engine.plan_json(json.dumps(document))
    assert text == canonical.canonical_text(json.loads(text))
    answer = json.loads(text)
    assert answer["ok"] is True, answer
    return answer["result"]


def _start(blank, planning_date=P, shelf_life_days=21):
    document = blank(planning_date)
    document["settings"]["shelfLifeDays"] = shelf_life_days
    document["bom"] = [_bom("PROD001", "PART001")]
    return document


def _add_order(document, order_id, baskets, basket="PROD001", committed=P, placed="2026-12-01", requested=None,
               status="Open"):
    """An order with one line, <order_id>-10, of baskets of basket."""
    document["orders"].append({
        "orderId": order_id, "customerId": "CUST001", "status": status, "placedDate": placed,
        "requestedShipDate": committed if requested is None else requested, "committedShipDate": committed})
    document["orderLines"].append(_line(order_id + "-10", order_id, basket, baskets))


def _line(line_id, order_id, basket, quantity, number=10):
    return {"lineId": line_id, "orderId": order_id, "lineNumber": number, "basketId": basket, "quantity": quantity}


def _shipped(shipment_line_id, line_id, quantity):
    return {"shipmentLineId": shipment_line_id, "orderLineId": line_id, "quantity": quantity}


def _bom(basket, part, quantity="1"):
    return {"basketId": basket, "partId": part, "quantity": quantity}


def _lot(lot_id, quantity, part="PART001", expiry=FAR):
    return {"lotId": lot_id, "partId": part, "quantity": quantity, "expiry": expiry}


def _pick(lot_id, quantity, part="PART001", kind="supplied"):
    return (part, lot_id, quantity, kind)


def _blocker(needed, available, shortfall, cause, part="PART001"):
    return (part, needed, available, shortfall, cause)


def _ready(order_id, position, *picks):
    return (order_id, position, "ready", list(picks), [], None, None)


def _blocked(order_id, position, state, *blockers):
    return (order_id, position, state, [], list(blockers), blockers[0][0], None)


def _released(order_id, position, release_id):
    return (order_id, position, "released", [], [], None, release_id)


def _outcome(plan):
    """Each order of the plan, in the plan's order: id, position, state, picks, blockers, primary blocker, release."""
    return [
        (order["orderId"], order["position"], order["state"],
         [(p["partId"], p["lotId"], p["quantity"], p["lotKind"]) for p in order["picks"]],
         [(b["partId"], b["needed"], b["availableAtTurn"], b["shortfall"], b["cause"]) for b in order["blockers"]],
         order["primaryBlocker"], order["releaseId"])
        for order in plan["orders"]
    ]


def _order(plan, order_id):
    return next(order for order in plan["orders"] if order["orderId"] == order_id)


def _part(plan, part_id):
    return next(part for part in plan["parts"] if part["partId"] == part_id)


def _stock(stock, *fields):
    return tuple(stock[field] for field in fields)


TAKEN = "taken_by_earlier_orders"
NONE_FREE = "no_free_stock"
SHELF = "shelf_life"


# The queue and its tie-breaks.

def test_queue_by_committed_date_then_placed_date_then_order_id(blank):
    # C and D are committed for 12 Dec and placed on 3 Dec: they tie on both dates and go by id. B is
    # committed for 12 Dec but placed on 5 Dec; A is committed for 14 Dec. L1's 2 units go to C and D;
    # B and A find none left of the 2 free at the start: taken by earlier orders.
    document = _start(blank)
    _add_order(document, "A", "1", committed="2026-12-14", placed="2026-12-01")
    _add_order(document, "B", "1", committed="2026-12-12", placed="2026-12-05")
    _add_order(document, "D", "1", committed="2026-12-12", placed="2026-12-03")
    _add_order(document, "C", "1", committed="2026-12-12", placed="2026-12-03")
    document["lots"] = [_lot("L1", "2")]
    assert _outcome(_plan(document)) == [
        _ready("C", 1, _pick("L1", 1)),
        _ready("D", 2, _pick("L1", 1)),
        _blocked("B", 3, "short", _blocker(1, 0, 1, TAKEN)),
        _blocked("A", 4, "short", _blocker(1, 0, 1, TAKEN)),
    ]


def test_order_ids_compare_by_code_point(blank):
    # Same dates, so the ids decide, by code point: "OB" (O is U+004F) before "oB" (o is U+006F), "oB"
    # before "ob" (U+0042 against U+0062), "oz" before "o" with e acute (U+007A against U+00E9), the
    # full-width A (U+FF21) before the grinning face (U+1F600, which UTF-16 order would put first).
    # L1's 3 units go to the first three.
    ids = ["o\U0001f600", "ob", "oz", "OB", "oＡ", "oB", "oé"]
    document = _start(blank)
    for order_id in ids:
        _add_order(document, order_id, "1")
    document["lots"] = [_lot("L1", "3")]
    assert _outcome(_plan(document)) == [
        _ready("OB", 1, _pick("L1", 1)),
        _ready("oB", 2, _pick("L1", 1)),
        _ready("ob", 3, _pick("L1", 1)),
        _blocked("oz", 4, "short", _blocker(1, 0, 1, TAKEN)),
        _blocked("oé", 5, "short", _blocker(1, 0, 1, TAKEN)),
        _blocked("oＡ", 6, "short", _blocker(1, 0, 1, TAKEN)),
        _blocked("o\U0001f600", 7, "short", _blocker(1, 0, 1, TAKEN)),
    ]


def test_queue_reads_the_committed_date_not_the_ship_date_for_planning(blank):
    # Both are overdue, so both ship for planning on 11 Dec. The queue reads the committed dates: B (4 Dec)
    # before A (8 Dec), although A was placed first. L1's one unit goes to B.
    document = _start(blank)
    _add_order(document, "A", "1", committed="2026-12-08", placed="2026-12-01")
    _add_order(document, "B", "1", committed="2026-12-04", placed="2026-12-03")
    document["lots"] = [_lot("L1", "1")]
    plan = _plan(document)
    assert _outcome(plan) == [_ready("B", 1, _pick("L1", 1)), _blocked("A", 2, "short", _blocker(1, 0, 1, TAKEN))]
    assert [(o["committedShipDate"], o["shipDateForPlanning"], o["dueGroup"]) for o in plan["orders"]] == [
        ("2026-12-04", P, "overdue"), ("2026-12-08", P, "overdue")]
    assert plan["summary"]["pastCommittedOrders"] == 2


def test_order_dates_compare_by_day_only(blank):
    # An order's dates are days: the times are dropped. O-2 and O-1 are both committed for 12 Dec, and O-2
    # was placed a day earlier, so it is first, although O-1's committed time is earlier and its id lower.
    document = _start(blank)
    _add_order(document, "O-1", "1", committed="2026-12-12 01:00:00", placed="2026-12-02 06:00:00")
    _add_order(document, "O-2", "1", committed="2026-12-12 23:00:00", placed="2026-12-01T18:00:00Z")
    document["lots"] = [_lot("L1", "1")]
    plan = _plan(document)
    assert _outcome(plan) == [_ready("O-2", 1, _pick("L1", 1)), _blocked("O-1", 2, "short", _blocker(1, 0, 1, TAKEN))]
    assert [(o["committedShipDate"], o["placedDate"]) for o in plan["orders"]] == [
        ("2026-12-12", "2026-12-01"), ("2026-12-12", "2026-12-02")]


@pytest.mark.parametrize("rule, first, second", [
    # A is committed for 12 Dec, B for 15 Dec: A first.
    ("committed_placed_id", "A", "B"),
    # B is requested for 13 Dec, A for 20 Dec: B first.
    ("requested_placed_id", "B", "A"),
])
def test_requested_rule_orders_by_requested_date(blank, rule, first, second):
    document = _start(blank)
    document["settings"]["priorityRule"] = rule
    _add_order(document, "A", "1", committed="2026-12-12", requested="2026-12-20", placed="2026-12-01")
    _add_order(document, "B", "1", committed="2026-12-15", requested="2026-12-13", placed="2026-12-02")
    document["lots"] = [_lot("L1", "1")]
    assert _outcome(_plan(document)) == [
        _ready(first, 1, _pick("L1", 1)), _blocked(second, 2, "short", _blocker(1, 0, 1, TAKEN))]


# First to expire.

def test_first_to_expire_reads_the_time_of_day(blank):
    # Both lots expire on 1 Feb; LB at 08:59:59 goes before LA at 09:00:00, whatever their ids.
    document = _start(blank)
    _add_order(document, "O1", "1")
    document["lots"] = [_lot("LA", "5", expiry="2027-02-01 09:00:00"), _lot("LB", "5", expiry="2027-02-01 08:59:59")]
    assert _outcome(_plan(document)) == [_ready("O1", 1, _pick("LB", 1))]


def test_equal_expiry_goes_by_lot_id_as_code_points(blank):
    # Four lots of 1, all expiring at the same second: by id, LB, Lb, Lz, then L with e acute (U+00E9
    # after U+007A). O1 takes the first three and O2 the last.
    document = _start(blank)
    _add_order(document, "O1", "3", placed="2026-12-01")
    _add_order(document, "O2", "1", placed="2026-12-02")
    expiry = "2027-02-01 10:00:00"
    document["lots"] = [_lot(lot_id, "1", expiry=expiry) for lot_id in ("Lb", "Lé", "LB", "Lz")]
    assert _outcome(_plan(document)) == [
        _ready("O1", 1, _pick("LB", 1), _pick("Lb", 1), _pick("Lz", 1)),
        _ready("O2", 2, _pick("Lé", 1)),
    ]


def test_fraction_and_zone_marker_never_move_an_expiry(blank):
    # LC expires on 1 Feb with no time, which is 00:00:00, so it is first. LA's 09:00:00.999Z reads as
    # 09:00:00, equal to LB's, so the ids decide: LA, then LB.
    document = _start(blank)
    _add_order(document, "O1", "3")
    document["lots"] = [
        _lot("LB", "1", expiry="2027-02-01 09:00:00"),
        _lot("LA", "1", expiry="2027-02-01T09:00:00.999Z"),
        _lot("LC", "1", expiry="2027-02-01"),
    ]
    assert _outcome(_plan(document)) == [_ready("O1", 1, _pick("LC", 1), _pick("LA", 1), _pick("LB", 1))]


def test_expired_and_short_lived_lots_are_passed_over(blank):
    # L1 expired on 10 Dec and L2 expires on 20 Dec, before the boundary of 1 Jan: O1 takes from L3.
    document = _start(blank)
    _add_order(document, "O1", "2")
    document["lots"] = [
        _lot("L1", "5", expiry="2026-12-10 12:00:00"),
        _lot("L2", "5", expiry="2026-12-20 12:00:00"),
        _lot("L3", "5"),
    ]
    assert _outcome(_plan(document)) == [_ready("O1", 1, _pick("L3", 2))]


def test_a_lot_with_no_expiry_is_never_taken(blank):
    # A0 has no expiry, so it is never taken and is not usable stock. O1 takes 3 of B1's 10. O2 needs 12:
    # 7 are left; the usable free stock at the start is B1's 10 alone, below 12, so the cause is no free
    # stock (it would be taken by earlier orders if A0's 10 counted).
    document = _start(blank)
    _add_order(document, "O1", "3", placed="2026-12-01")
    _add_order(document, "O2", "12", placed="2026-12-02")
    document["lots"] = [_lot("A0", "10", expiry=None), _lot("B1", "10")]
    plan = _plan(document)
    assert _outcome(plan) == [
        _ready("O1", 1, _pick("B1", 3)),
        _blocked("O2", 2, "short", _blocker(12, 7, 5, NONE_FREE)),
    ]
    assert plan["summary"]["stock"]["noExpiry"] == 10
    assert [n for n in plan["notices"] if n["count"]] == [
        {"code": "lot_without_expiry", "count": 1, "examples": ["A0"]}]


# Dates around the planning date and the shelf-life boundary.

def test_due_groups_and_dates_around_the_planning_date(blank):
    # Due group by the committed date against 11 Dec: 10 Dec overdue, 11 Dec today, 12 and 18 Dec the next
    # 7 days, 19 Dec later. The ship date for planning is the later of the committed date and 11 Dec; the
    # boundary is 21 days after it (18 Dec plus 21 is 8 Jan). L1 has enough for all five.
    document = _start(blank)
    for day in ("10", "11", "12", "18", "19"):
        _add_order(document, "D-" + day, "1", committed="2026-12-" + day)
    document["lots"] = [_lot("L1", "10")]
    plan = _plan(document)
    assert [(o["orderId"], o["dueGroup"], o["shipDateForPlanning"], o["boundary"]) for o in plan["orders"]] == [
        ("D-10", "overdue", "2026-12-11", "2027-01-01"),
        ("D-11", "today", "2026-12-11", "2027-01-01"),
        ("D-12", "next_7_days", "2026-12-12", "2027-01-02"),
        ("D-18", "next_7_days", "2026-12-18", "2027-01-08"),
        ("D-19", "later", "2026-12-19", "2027-01-09"),
    ]
    assert [(g["dueGroup"], g["orders"], g["baskets"]) for g in plan["summary"]["byDueGroup"]] == [
        ("overdue", 1, 1), ("today", 1, 1), ("next_7_days", 2, 2), ("later", 1, 1)]
    assert plan["summary"]["pastCommittedOrders"] == 1
    assert all(order["state"] == "ready" for order in plan["orders"])


def test_due_groups_across_the_year_end(blank):
    # Planning date 28 Dec: 27 Dec is overdue (ships for planning on 28 Dec, boundary 18 Jan), 4 Jan is the
    # seventh day after (boundary 25 Jan), 5 Jan the eighth, later (boundary 26 Jan).
    document = _start(blank, planning_date="2026-12-28")
    _add_order(document, "A", "1", committed="2026-12-27")
    _add_order(document, "B", "1", committed="2027-01-04")
    _add_order(document, "C", "1", committed="2027-01-05")
    document["lots"] = [_lot("L1", "10")]
    plan = _plan(document)
    assert [(o["orderId"], o["dueGroup"], o["shipDateForPlanning"], o["boundary"]) for o in plan["orders"]] == [
        ("A", "overdue", "2026-12-28", "2027-01-18"),
        ("B", "next_7_days", "2027-01-04", "2027-01-25"),
        ("C", "later", "2027-01-05", "2027-01-26"),
    ]


@pytest.mark.parametrize("expiry, eligible", [
    ("2026-12-31 23:59:59", False),  # the day before the boundary
    ("2027-01-01 00:00:00", True),  # the boundary day: the last day counts
    ("2027-01-01 23:59:59", True),  # the time of day is ignored
    ("2027-01-02 00:00:00", True),  # the day after
])
def test_shelf_life_boundary_day(blank, expiry, eligible):
    # O1 ships on 11 Dec, boundary 1 Jan. A lot not eligible is still unexpired, so usable free stock is
    # 5 and eligible free stock 0: the cause is shelf life.
    document = _start(blank)
    _add_order(document, "O1", "1")
    document["lots"] = [_lot("L1", "5", expiry=expiry)]
    plan = _plan(document)
    assert _order(plan, "O1")["boundary"] == "2027-01-01"
    if eligible:
        assert _outcome(plan) == [_ready("O1", 1, _pick("L1", 1))]
    else:
        assert _outcome(plan) == [_blocked("O1", 1, "no_lasting_stock", _blocker(1, 0, 1, SHELF))]


@pytest.mark.parametrize("committed, expiry, eligible", [
    # Committed for 4 Dec, so it ships for planning on 11 Dec and its boundary is 1 Jan, not 25 Dec.
    ("2026-12-04", "2026-12-25 12:00:00", False),
    ("2026-12-04", "2027-01-01 12:00:00", True),
    # Committed for 20 Dec: boundary 10 Jan.
    ("2026-12-20", "2027-01-09 12:00:00", False),
    ("2026-12-20", "2027-01-10 12:00:00", True),
])
def test_the_boundary_runs_from_the_ship_date_for_planning(blank, committed, expiry, eligible):
    document = _start(blank)
    _add_order(document, "O1", "1", committed=committed)
    document["lots"] = [_lot("L1", "5", expiry=expiry)]
    outcome = _outcome(_plan(document))
    if eligible:
        assert outcome == [_ready("O1", 1, _pick("L1", 1))]
    else:
        assert outcome == [_blocked("O1", 1, "no_lasting_stock", _blocker(1, 0, 1, SHELF))]


@pytest.mark.parametrize("expiry, state, cause, expired, inside_window", [
    # Expired the day before the planning date: no usable stock at all.
    ("2026-12-10 23:59:59", "short", NONE_FREE, 5, 0),
    # Expiring on the planning date is not expired: usable, but not eligible.
    ("2026-12-11 00:00:00", "no_lasting_stock", SHELF, 0, 5),
    ("2026-12-12 00:00:00", "no_lasting_stock", SHELF, 0, 5),
])
def test_expiry_around_the_planning_date(blank, expiry, state, cause, expired, inside_window):
    document = _start(blank)
    _add_order(document, "O1", "1")
    document["lots"] = [_lot("L1", "5", expiry=expiry)]
    plan = _plan(document)
    assert _outcome(plan) == [_blocked("O1", 1, state, _blocker(1, 0, 1, cause))]
    assert _stock(plan["summary"]["stock"], "expired", "insideWindow", "eligible") == (expired, inside_window, 0)


@pytest.mark.parametrize("committed, expiry, eligible", [
    # With no shelf life the boundary is the ship date for planning, 11 Dec, and a lot expiring that day
    # is neither expired nor too short-lived.
    (P, "2026-12-11 06:00:00", True),
    ("2026-12-05", "2026-12-11 06:00:00", True),
    # Expired the day before: not usable, so no free stock.
    (P, "2026-12-10 23:59:59", False),
])
def test_shelf_life_of_zero_days(blank, committed, expiry, eligible):
    document = _start(blank, shelf_life_days=0)
    _add_order(document, "O1", "1", committed=committed)
    document["lots"] = [_lot("L1", "5", expiry=expiry)]
    plan = _plan(document)
    assert _order(plan, "O1")["boundary"] == P
    stock = plan["summary"]["stock"]
    if eligible:
        assert _outcome(plan) == [_ready("O1", 1, _pick("L1", 1))]
        # The window from the planning date to the day before the boundary is empty.
        assert _stock(stock, "expired", "insideWindow", "eligible", "boundaryDate") == (0, 0, 5, P)
    else:
        assert _outcome(plan) == [_blocked("O1", 1, "short", _blocker(1, 0, 1, NONE_FREE))]
        assert _stock(stock, "expired", "insideWindow", "eligible", "boundaryDate") == (5, 0, 0, P)


def test_stock_picture_against_the_planning_date(blank):
    # PART001: S1 expired on 10 Dec (1 unit); S2 on 11 Dec and S3 on 31 Dec are inside the window up to
    # the day before 1 Jan (2 + 4 = 6); S4 on 1 Jan and S5 in June are eligible (8 + 16 = 24). On hand
    # 1 + 6 + 24 = 31 in 5 lots. The release of O1 reserves 3 of S5: reserved is 3 and nothing is
    # subtracted from the bands. PART002: S6 has no expiry (32 units).
    document = _start(blank)
    _add_order(document, "O1", "3")
    document["lots"] = [
        _lot("S1", "1", expiry="2026-12-10 23:59:59"),
        _lot("S2", "2", expiry="2026-12-11 00:00:00"),
        _lot("S3", "4", expiry="2026-12-31 23:59:59"),
        _lot("S4", "8", expiry="2027-01-01 00:00:00"),
        _lot("S5", "16", expiry="2027-06-01 00:00:00"),
        _lot("S6", "32", part="PART002", expiry=None),
    ]
    document["releases"] = [{"releaseId": "REL1", "orderIds": ["O1"]}]
    document["reservations"] = [{"releaseId": "REL1", "orderId": "O1", "lotId": "S5", "quantity": "3"}]
    plan = _plan(document)
    assert _stock(_part(plan, "PART001")["stock"], "onHand", "reserved", "expired", "insideWindow", "eligible",
                  "noExpiry", "boundaryDate") == (31, 3, 1, 6, 24, 0, "2027-01-01")
    assert _stock(_part(plan, "PART002")["stock"], "reserved", "expired", "insideWindow", "eligible", "noExpiry") == (
        0, 0, 0, 0, 32)
    assert _stock(plan["summary"]["stock"], "reserved", "expired", "insideWindow", "eligible", "noExpiry",
                  "boundaryDate") == (3, 1, 6, 24, 32, "2027-01-01")


@pytest.mark.parametrize("expiry, eligible", [("2028-02-28 23:59:59", False), ("2028-02-29 00:00:00", True)])
def test_dates_across_a_leap_day(blank, expiry, eligible):
    # Planning date 25 Feb 2028, shelf life 4 days: A ships on 25 Feb, boundary 29 Feb (a leap day); B is
    # committed for 26 Feb, boundary 1 Mar, so the lot is never eligible for B.
    document = _start(blank, planning_date="2028-02-25", shelf_life_days=4)
    _add_order(document, "A", "1", committed="2028-02-25")
    _add_order(document, "B", "1", committed="2028-02-26")
    document["lots"] = [_lot("L1", "5", expiry=expiry)]
    plan = _plan(document)
    assert [(o["orderId"], o["dueGroup"], o["boundary"]) for o in plan["orders"]] == [
        ("A", "today", "2028-02-29"), ("B", "next_7_days", "2028-03-01")]
    if eligible:
        first = _ready("A", 1, _pick("L1", 1))
    else:
        first = _blocked("A", 1, "no_lasting_stock", _blocker(1, 0, 1, SHELF))
    assert _outcome(plan) == [first, _blocked("B", 2, "no_lasting_stock", _blocker(1, 0, 1, SHELF))]
    assert plan["summary"]["stock"]["boundaryDate"] == "2028-02-29"


# Remaining quantities, partial shipments and a part in several baskets.

def _several_lines(blank, part001_units):
    # PROD001 is 2 PART001 and 1 PART002; PROD002 is 3 PART001. O1 (PartialShip):
    #   O1-10, 5 PROD001, shipped 1 and 1: 3 left;
    #   O1-20, 2 PROD002, one shipment line of 0: 2 left;
    #   O1-30, 1 PROD009, shipped 1: nothing left (and PROD009 has no recipe, which is then ignored);
    #   O1-40, 1 PROD001, nothing shipped: 1 left.
    # Remaining baskets 3 + 2 + 0 + 1 = 6. Need: PART001 (3 + 1) x 2 + 2 x 3 = 14; PART002 (3 + 1) x 1 = 4.
    document = _start(blank)
    document["bom"] = [
        _bom("PROD001", "PART001", "2"), _bom("PROD001", "PART002", "1"), _bom("PROD002", "PART001", "3")]
    document["orders"] = [{"orderId": "O1", "customerId": "CUST001", "status": "PartialShip",
                           "placedDate": "2026-12-01", "requestedShipDate": P, "committedShipDate": P}]
    document["orderLines"] = [
        _line("O1-10", "O1", "PROD001", "5", 10), _line("O1-20", "O1", "PROD002", "2", 20),
        _line("O1-30", "O1", "PROD009", "1", 30), _line("O1-40", "O1", "PROD001", "1", 40),
    ]
    document["shipmentLines"] = [
        _shipped("S1", "O1-10", "1"), _shipped("S2", "O1-10", "1"), _shipped("S3", "O1-20", "0"),
        _shipped("S4", "O1-30", "1"),
    ]
    document["lots"] = [_lot("P1", part001_units), _lot("P2", "4", part="PART002")]
    return document


@pytest.mark.parametrize("part001_units, outcome", [
    ("14", _ready("O1", 1, _pick("P1", 14), _pick("P2", 4, part="PART002"))),
    # One unit fewer than the 14 needed: 13 at its turn, and 13 usable at the start, so no free stock.
    ("13", _blocked("O1", 1, "short", _blocker(14, 13, 1, NONE_FREE))),
])
def test_remaining_quantity_and_need_over_several_lines(blank, part001_units, outcome):
    plan = _plan(_several_lines(blank, part001_units))
    assert _outcome(plan) == [outcome]
    assert _order(plan, "O1")["remainingBaskets"] == 6
    assert plan["summary"]["remainingBaskets"] == 6
    assert (_part(plan, "PART001")["demandOpen"], _part(plan, "PART002")["demandOpen"]) == (14, 4)


def test_one_pick_per_lot_however_many_lines(blank):
    # O1 has two lines of PROD001, 4 and 3: one need of 7, taken as 5 from L1 (first to expire) and 2 from
    # L2. O2 takes L2's last unit.
    document = _start(blank)
    _add_order(document, "O1", "4", placed="2026-12-01")
    document["orderLines"].append(_line("O1-20", "O1", "PROD001", "3", 20))
    _add_order(document, "O2", "1", placed="2026-12-02")
    document["lots"] = [_lot("L2", "3", expiry="2027-02-02 10:00:00"), _lot("L1", "5", expiry="2027-02-01 10:00:00")]
    plan = _plan(document)
    assert _outcome(plan) == [_ready("O1", 1, _pick("L1", 5), _pick("L2", 2)), _ready("O2", 2, _pick("L2", 1))]
    assert _order(plan, "O1")["remainingBaskets"] == 7


# Free stock against stock on hand: reservations, releases, receipts and shipments on their way.

def test_a_reservation_leaves_only_the_free_quantity(blank):
    # L1 holds 10; release REL1 of R reserves 4, so 6 are free. Queue: A (10 Dec), R (11 Dec), C (12 Dec).
    # A needs 7: 6 at its turn and 6 usable at the start, so no free stock, 1 short; A takes nothing.
    # R is released: it keeps position 2 and takes nothing more. C needs 2 of the 6: ready.
    document = _start(blank)
    _add_order(document, "A", "7", committed="2026-12-10")
    _add_order(document, "R", "4", committed="2026-12-11")
    _add_order(document, "C", "2", committed="2026-12-12")
    document["lots"] = [_lot("L1", "10")]
    document["releases"] = [{"releaseId": "REL1", "orderIds": ["R"]}]
    document["reservations"] = [{"releaseId": "REL1", "orderId": "R", "lotId": "L1", "quantity": "4"}]
    plan = _plan(document)
    assert _outcome(plan) == [
        _blocked("A", 1, "short", _blocker(7, 6, 1, NONE_FREE)),
        _released("R", 2, "REL1"),
        _ready("C", 3, _pick("L1", 2)),
    ]
    assert _order(plan, "R")["dueGroup"] == "today"
    summary = plan["summary"]
    # Every open order counts, the released one too: 3 orders, 7 + 4 + 2 = 13 baskets.
    assert (summary["openOrders"], summary["remainingBaskets"], summary["pastCommittedOrders"]) == (3, 13, 1)
    assert [(row["state"], row["orders"], row["baskets"]) for row in summary["byState"]] == [
        ("ready", 1, 2), ("short", 1, 7), ("no_lasting_stock", 0, 0), ("released", 1, 4)]
    assert _stock(summary["stock"], "onHand", "reserved", "eligible") == (10, 4, 10)
    assert summary["partsShort"] == ["PART001"]
    part = _part(plan, "PART001")
    # Demand of the orders not released: A 7 and C 2; due now (committed on or before 11 Dec): A's 7.
    assert (part["demandOpen"], part["demandDueNow"], part["unitsShort"], part["short"]) == (9, 7, 1, True)
    assert (part["ordersBlocked"], part["ordersOnlyBlocker"], part["ordersBlockedShelfLife"],
            part["ordersBlockedShortage"]) == (1, 1, 0, 1)
    assert part["shortageByDueGroup"] == {"overdue": 1, "today": 0, "next7Days": 0, "later": 0}
    assert re.fullmatch("[0-9a-f]{64}", part["decisionDigest"])


@pytest.mark.parametrize("received", [False, True])
def test_a_receipt_is_stock_and_a_shipment_on_its_way_is_not(blank, received):
    # Shipment SH1 brings 10 PART001 and there is no other stock. Until a receipt names it, it is not
    # stock: O1's 5 have no free stock. Receipt RC1 (entered for 14 Dec, after the planning date, which
    # does not matter) makes lot RC1.PART001 of 10, expiring 1 Feb at 00:00:00: O1 takes 5 from it.
    document = _start(blank)
    _add_order(document, "O1", "5")
    document["inbound"] = [{
        "shipmentId": "SH1", "supplierId": "SUP-0001", "status": "Shipped", "shipDate": "2026-12-08 10:00:00",
        "eta": "2026-12-15 10:00:00", "requestedDelivery": "2026-12-14 00:00:00",
        "committedDelivery": "2026-12-15 00:00:00", "lines": [{"partId": "PART001", "quantity": "10"}]}]
    if received:
        document["receipts"] = [{"receiptId": "RC1", "shipmentId": "SH1", "kind": "dock", "receivedOn": "2026-12-14",
                                 "lines": [{"partId": "PART001", "quantity": "10", "expiryDate": "2027-02-01"}]}]
    plan = _plan(document)
    stock = plan["summary"]["stock"]
    if received:
        assert _outcome(plan) == [_ready("O1", 1, _pick("RC1.PART001", 5, kind="receipt"))]
        assert _stock(stock, "onHand", "eligible") == (10, 10)
    else:
        assert _outcome(plan) == [_blocked("O1", 1, "short", _blocker(5, 0, 5, NONE_FREE))]
        assert _stock(stock, "onHand", "eligible") == (0, 0)


def test_a_receipt_lot_expires_at_the_start_of_its_day(blank):
    # Receipt Z9's lot expires on 1 Feb, read as 00:00:00, one second before supplied lot S1: Z9.PART001
    # goes first, although its id sorts after S1.
    document = _start(blank)
    _add_order(document, "O1", "1", placed="2026-12-01")
    _add_order(document, "O2", "1", placed="2026-12-02")
    document["lots"] = [_lot("S1", "1", expiry="2027-02-01 00:00:01")]
    document["receipts"] = [{"receiptId": "Z9", "shipmentId": None, "kind": "simulated", "receivedOn": P,
                             "lines": [{"partId": "PART001", "quantity": "1", "expiryDate": "2027-02-01"}]}]
    assert _outcome(_plan(document)) == [
        _ready("O1", 1, _pick("Z9.PART001", 1, kind="receipt")),
        _ready("O2", 2, _pick("S1", 1)),
    ]


# All or nothing.

def test_an_order_that_cannot_fill_every_part_takes_nothing(blank):
    # PROD001 is 1 PART001 and 1 PART002; PROD002 is 1 PART001; PROD003 is 1 PART002. L1 has 2 PART001,
    # L2 has 1 PART002. In queue order:
    #   O1 wants 2 PROD001: PART001 2 of 2, PART002 1 of 2, so it takes nothing; PART002's usable free
    #     stock is 1, below 2: no free stock, 1 short.
    #   O2 wants 2 PROD002: the 2 PART001 O1 left: ready.
    #   O3 wants 1 PROD001: PART002 1 of 1, but PART001 0 of 1 now, with 2 free at the start: taken by
    #     earlier orders. It takes nothing, so PART002's unit stays.
    #   O4 wants 1 PROD003: that PART002 unit: ready.
    document = _start(blank)
    document["bom"] = [_bom("PROD001", "PART001"), _bom("PROD001", "PART002"), _bom("PROD002", "PART001"),
                       _bom("PROD003", "PART002")]
    _add_order(document, "O1", "2", basket="PROD001", placed="2026-12-01")
    _add_order(document, "O2", "2", basket="PROD002", placed="2026-12-02")
    _add_order(document, "O3", "1", basket="PROD001", placed="2026-12-03")
    _add_order(document, "O4", "1", basket="PROD003", placed="2026-12-04")
    document["lots"] = [_lot("L1", "2"), _lot("L2", "1", part="PART002")]
    plan = _plan(document)
    assert _outcome(plan) == [
        _blocked("O1", 1, "short", _blocker(2, 1, 1, NONE_FREE, part="PART002")),
        _ready("O2", 2, _pick("L1", 2)),
        _blocked("O3", 3, "short", _blocker(1, 0, 1, TAKEN)),
        _ready("O4", 4, _pick("L2", 1, part="PART002")),
    ]
    assert plan["summary"]["partsShort"] == ["PART001", "PART002"]


def test_all_or_nothing_within_one_part(blank):
    # L1 (3) and L2 (2) hold 5. O1 needs 6: no free stock, 1 short, and it takes nothing from either lot,
    # so O2 can take all 5, first L1 then L2.
    document = _start(blank)
    _add_order(document, "O1", "6", placed="2026-12-01")
    _add_order(document, "O2", "5", placed="2026-12-02")
    document["lots"] = [_lot("L1", "3", expiry="2027-02-01 10:00:00"), _lot("L2", "2", expiry="2027-02-02 10:00:00")]
    assert _outcome(_plan(document)) == [
        _blocked("O1", 1, "short", _blocker(6, 5, 1, NONE_FREE)),
        _ready("O2", 2, _pick("L1", 3), _pick("L2", 2)),
    ]


# Causes, blockers and their order.

def test_taken_by_earlier_orders_against_never_enough(blank):
    # L1 holds 5. O1 (10 Dec) takes all 5. O2 (11 Dec) needs 3: 0 left, but 5 usable and 5 eligible at
    # the start: taken by earlier orders. O3 (15 Dec) needs 6: more than the 5 usable at the start, so no
    # free stock. Units short 3 + 6 = 9.
    document = _start(blank)
    _add_order(document, "O1", "5", committed="2026-12-10")
    _add_order(document, "O2", "3", committed="2026-12-11")
    _add_order(document, "O3", "6", committed="2026-12-15")
    document["lots"] = [_lot("L1", "5")]
    plan = _plan(document)
    assert _outcome(plan) == [
        _ready("O1", 1, _pick("L1", 5)),
        _blocked("O2", 2, "short", _blocker(3, 0, 3, TAKEN)),
        _blocked("O3", 3, "short", _blocker(6, 0, 6, NONE_FREE)),
    ]
    part = _part(plan, "PART001")
    assert (part["unitsShort"], part["short"], part["ordersBlocked"], part["ordersOnlyBlocker"],
            part["ordersBlockedShelfLife"], part["ordersBlockedShortage"]) == (9, True, 2, 2, 0, 2)
    # Demand 5 + 3 + 6 = 14; due now (on or before 11 Dec) 5 + 3 = 8.
    assert (part["demandOpen"], part["demandDueNow"]) == (14, 8)
    assert part["shortageByDueGroup"] == {"overdue": 0, "today": 1, "next7Days": 1, "later": 0}
    summary = plan["summary"]
    assert [(row["state"], row["orders"], row["baskets"]) for row in summary["byState"]] == [
        ("ready", 1, 5), ("short", 2, 9), ("no_lasting_stock", 0, 0), ("released", 0, 0)]
    assert [(g["dueGroup"], g["orders"], g["baskets"]) for g in summary["byDueGroup"]] == [
        ("overdue", 1, 5), ("today", 1, 3), ("next_7_days", 1, 6), ("later", 0, 0)]


def test_shelf_life_is_tested_before_taken_by_earlier_orders(blank):
    # L1 (10) expires on 20 Dec: usable, never eligible. L2 (4) is eligible. O1 takes 2 of L2. O2 needs 3:
    # 2 left, 14 usable and 4 eligible at the start, so taken by earlier orders, 1 short. O3 needs 5: 2
    # left, 14 usable but only 4 eligible at the start, so shelf life, 3 short, and O3 is no lasting stock.
    # Only O2's 1 counts as units short.
    document = _start(blank)
    _add_order(document, "O1", "2", committed="2026-12-09")
    _add_order(document, "O2", "3", committed="2026-12-10")
    _add_order(document, "O3", "5", committed="2026-12-11")
    document["lots"] = [_lot("L1", "10", expiry="2026-12-20 10:00:00"), _lot("L2", "4")]
    plan = _plan(document)
    assert _outcome(plan) == [
        _ready("O1", 1, _pick("L2", 2)),
        _blocked("O2", 2, "short", _blocker(3, 2, 1, TAKEN)),
        _blocked("O3", 3, "no_lasting_stock", _blocker(5, 2, 3, SHELF)),
    ]
    part = _part(plan, "PART001")
    assert (part["unitsShort"], part["short"], part["ordersBlocked"], part["ordersBlockedShelfLife"],
            part["ordersBlockedShortage"]) == (1, True, 2, 1, 1)
    # O2 is overdue; O3's shelf-life blocker is not a shortage.
    assert part["shortageByDueGroup"] == {"overdue": 1, "today": 0, "next7Days": 0, "later": 0}


def test_blockers_by_shortfall_against_need_then_part_id(blank):
    # One basket needs 10 PART-A, 2 PART-B, 4 PART-C and 6 PART-D; the lots hold 7, 1, 2 and 6. Short
    # parts, each with no free stock: A 3 of 10, B 1 of 2, C 2 of 4. B and C tie at a half (1 x 4 = 2 x 2)
    # and go by part id; A's three tenths come last although its shortfall is the largest. D is not short.
    document = _start(blank)
    document["bom"] = [_bom("PROD001", "PART-A", "10"), _bom("PROD001", "PART-B", "2"),
                       _bom("PROD001", "PART-C", "4"), _bom("PROD001", "PART-D", "6")]
    _add_order(document, "O1", "1")
    document["lots"] = [_lot("LA", "7", part="PART-A"), _lot("LB", "1", part="PART-B"),
                        _lot("LC", "2", part="PART-C"), _lot("LD", "6", part="PART-D")]
    assert _outcome(_plan(document)) == [_blocked(
        "O1", 1, "short",
        _blocker(2, 1, 1, NONE_FREE, part="PART-B"),
        _blocker(4, 2, 2, NONE_FREE, part="PART-C"),
        _blocker(10, 7, 3, NONE_FREE, part="PART-A"),
    )]


def test_the_cause_that_gives_the_state_comes_first(blank):
    # PART-A: needs 2, lot of 1, so no free stock, half short. PART-B: needs 10, 9 eligible and 5 more
    # that expire on 20 Dec, so 14 usable but 9 eligible: shelf life, a tenth short. The order is no
    # lasting stock, so its shelf-life blocker comes first, although its share is smaller.
    document = _start(blank)
    document["bom"] = [_bom("PROD001", "PART-A", "2"), _bom("PROD001", "PART-B", "10")]
    _add_order(document, "O1", "1")
    document["lots"] = [_lot("A1", "1", part="PART-A"), _lot("B1", "9", part="PART-B"),
                        _lot("B2", "5", part="PART-B", expiry="2026-12-20 10:00:00")]
    assert _outcome(_plan(document)) == [_blocked(
        "O1", 1, "no_lasting_stock",
        _blocker(10, 9, 1, SHELF, part="PART-B"),
        _blocker(2, 1, 1, NONE_FREE, part="PART-A"),
    )]


def test_blocker_order_is_exact_on_large_quantities(blank):
    # PART-A: needs 10^17 + 1, 1 available, short 10^17. PART-B: needs 10^17 + 2, 1 available, short
    # 10^17 + 1. Cross-multiplied, A gives 10^17 x (10^17 + 2) = 10^34 + 2 x 10^17 and B gives
    # (10^17 + 1) x (10^17 + 1) = 10^34 + 2 x 10^17 + 1: B's share is larger, so B is first. In binary
    # floating point both shares round to 1, which would put A first by part id.
    document = _start(blank)
    document["bom"] = [_bom("BA", "PART-A"), _bom("BB", "PART-B")]
    _add_order(document, "O1", "100000000000000001", basket="BA")
    document["orderLines"].append(_line("O1-20", "O1", "BB", "100000000000000002", 20))
    document["lots"] = [_lot("LA", "1", part="PART-A"), _lot("LB", "1", part="PART-B")]
    plan = _plan(document)
    assert _outcome(plan) == [_blocked(
        "O1", 1, "short",
        _blocker(100000000000000002, 1, 100000000000000001, NONE_FREE, part="PART-B"),
        _blocker(100000000000000001, 1, 100000000000000000, NONE_FREE, part="PART-A"),
    )]
    assert _order(plan, "O1")["remainingBaskets"] == 200000000000000003


# Whole numbers of any size.

def test_quantities_beyond_double_precision(blank):
    # 2^53 + 1 = 9007199254740993 units, which a double would read as 9007199254740992. O1 takes them all;
    # O2's one unit was usable at the start: taken by earlier orders.
    document = _start(blank)
    _add_order(document, "O1", "9007199254740993", placed="2026-12-01")
    _add_order(document, "O2", "1", placed="2026-12-02")
    document["lots"] = [_lot("L1", "9007199254740993")]
    plan = _plan(document)
    assert _outcome(plan) == [
        _ready("O1", 1, _pick("L1", 9007199254740993)),
        _blocked("O2", 2, "short", _blocker(1, 0, 1, TAKEN)),
    ]
    assert _stock(plan["summary"]["stock"], "onHand", "eligible") == (9007199254740993, 9007199254740993)


def test_need_is_the_exact_product_of_large_quantities(blank):
    # O1 wants 12345678901234567890 baskets of PROD001, each 98765432109876543210 PART001: a need of
    # 12345678901234567890 x 98765432109876543210 = 1219326311370217952237463801111263526900 (40 digits).
    # L1 (first to expire) holds that less 1, L2 holds 7: O1 takes all of L1 and 1 of L2. O2 wants one
    # PROD002 of 7 PART001: 6 are left, with far more usable at the start: taken by earlier orders.
    # On hand 1219326311370217952237463801111263526899 + 7 = 1219326311370217952237463801111263526906.
    document = _start(blank)
    document["bom"] = [_bom("PROD001", "PART001", "98765432109876543210"), _bom("PROD002", "PART001", "7")]
    _add_order(document, "O1", "12345678901234567890", placed="2026-12-01")
    _add_order(document, "O2", "1", basket="PROD002", placed="2026-12-02")
    document["lots"] = [
        _lot("L1", "1219326311370217952237463801111263526899", expiry="2027-02-01 10:00:00"),
        _lot("L2", "7", expiry="2027-02-02 10:00:00"),
    ]
    plan = _plan(document)
    assert _outcome(plan) == [
        _ready("O1", 1, _pick("L1", 1219326311370217952237463801111263526899), _pick("L2", 1)),
        _blocked("O2", 2, "short", _blocker(7, 6, 1, TAKEN)),
    ]
    assert plan["summary"]["stock"]["onHand"] == 1219326311370217952237463801111263526906
    assert plan["summary"]["remainingBaskets"] == 12345678901234567891
    # Demand: the need of O1 plus O2's 7.
    assert _part(plan, "PART001")["demandOpen"] == 1219326311370217952237463801111263526907


def test_one_basket_left_of_a_very_large_line(blank):
    # O1-10 orders 10^39 (40 digits) and 10^39 - 1 have shipped, with a shipment line of 0 besides: exactly
    # 1 is left, so O1 is open with 1 basket. In floating point both round to 1e39 and nothing would be left.
    document = _start(blank)
    _add_order(document, "O1", "1" + "0" * 39)
    document["shipmentLines"] = [_shipped("S1", "O1-10", "9" * 39), _shipped("S2", "O1-10", "0")]
    document["lots"] = [_lot("L1", "1")]
    plan = _plan(document)
    assert _outcome(plan) == [_ready("O1", 1, _pick("L1", 1))]
    assert (_order(plan, "O1")["remainingBaskets"], plan["summary"]["remainingBaskets"]) == (1, 1)


# The order of the input.

def _reversed(value):
    """Every array and every object's keys in reverse order, at every depth."""
    if isinstance(value, list):
        return [_reversed(item) for item in reversed(value)]
    if isinstance(value, dict):
        return {key: _reversed(value[key]) for key in reversed(list(value))}
    return value


def test_input_order_never_changes_the_plan(blank):
    # A mixed input: a release with its reservation, a receipt of two parts, a shipment on its way, a
    # delivery, lots of two parts and two recipes. Reversing every array and every object's keys changes
    # no byte of the answer.
    document = _start(blank)
    document["bom"] = [_bom("PROD001", "PART001"), _bom("PROD001", "PART002", "2"), _bom("PROD002", "PART002")]
    _add_order(document, "B", "7", committed="2026-12-10")
    _add_order(document, "R", "4", committed="2026-12-11")
    _add_order(document, "C", "2", basket="PROD002", committed="2026-12-12")
    document["orderLines"].append(_line("C-20", "C", "PROD001", "1", 20))
    document["shipmentLines"] = [_shipped("S2", "B-10", "1"), _shipped("S1", "B-10", "0")]
    document["lots"] = [_lot("L1", "10"), _lot("L2", "5", part="PART002", expiry="2027-01-20 08:00:00"),
                        _lot("L3", "0", part="PART002")]
    document["releases"] = [{"releaseId": "REL1", "orderIds": ["R"]}]
    document["reservations"] = [{"releaseId": "REL1", "orderId": "R", "lotId": "L1", "quantity": "4"},
                                {"releaseId": "REL1", "orderId": "R", "lotId": "RC1.PART002", "quantity": "1"}]
    document["receipts"] = [{"receiptId": "RC1", "shipmentId": "SH2", "kind": "dock", "receivedOn": P,
                             "lines": [{"partId": "PART002", "quantity": "3", "expiryDate": "2027-02-10"},
                                       {"partId": "PART001", "quantity": "2", "expiryDate": "2027-02-11"}]}]
    document["inbound"] = [
        {"shipmentId": "SH2", "supplierId": "SUP-0003", "status": "Shipped", "shipDate": "2026-12-07 09:00:00",
         "eta": "2026-12-10 09:00:00", "requestedDelivery": "2026-12-10 00:00:00",
         "committedDelivery": "2026-12-10 00:00:00",
         "lines": [{"partId": "PART002", "quantity": "3"}, {"partId": "PART001", "quantity": "2"}]},
        {"shipmentId": "SH1", "supplierId": "SUP-0002", "status": "Shipped", "shipDate": None, "eta": None,
         "requestedDelivery": "2026-12-14 00:00:00", "committedDelivery": "2026-12-15 00:00:00",
         "lines": [{"partId": "PART002", "quantity": "6"}, {"partId": "PART001", "quantity": "5"}]},
    ]
    document["deliveries"] = [{"shipmentId": "SH0", "supplierId": "SUP-0001", "deliveredAt": "2026-12-01 10:00:00",
                               "requestedDelivery": "2026-12-02 00:00:00", "committedDelivery": None}]
    forward = contrast_engine.plan_json(json.dumps(document))
    assert json.loads(forward)["ok"] is True, forward
    assert contrast_engine.plan_json(json.dumps(_reversed(document))) == forward
