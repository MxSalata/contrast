"""First-to-expire order, the tests a lot must pass, and a lot's status at an order's turn."""

from contrast_engine import lots

P = "2026-12-11"
BOUNDARY = "2027-01-01"


def _lot(lot_id, expiry, quantity=10, part_id="P1"):
    return {"lotId": lot_id, "partId": part_id, "quantity": quantity, "expiry": expiry, "lotKind": "supplied",
            "receiptId": None, "simulated": False}


def test_first_to_expire_reads_the_time_of_day_then_the_lot_id():
    part_lots = [_lot("b", "2027-01-05 10:00:00"), _lot("a", "2027-01-05 10:00:00"), _lot("c", "2027-01-05 09:59:59"),
                 _lot("d", "2027-01-04 23:00:00")]
    assert [lot["lotId"] for lot in lots.first_to_expire(part_lots)] == ["d", "c", "a", "b"]


def test_hypothetical_lots_come_after_every_known_expiry_and_lots_with_none_last():
    part_lots = [_lot("z-none", None), lots.hypothetical_lot("S2", "P1", 5), _lot("late", "2099-12-31 23:59:59"),
                 _lot("a-none", None), lots.hypothetical_lot("S1", "P1", 5), _lot("early", "2026-12-01 00:00:00")]
    assert [lot["lotId"] for lot in lots.first_to_expire(part_lots)] == [
        "early", "late", "hypo.S1.P1", "hypo.S2.P1", "a-none", "z-none"]


def test_the_first_failing_test_gives_the_reason():
    part_lots = [
        _lot("expired-and-empty", "2026-12-01 00:00:00", quantity=0),
        _lot("no-expiry", None),
        _lot("too-short", "2026-12-31 23:59:59"),
        _lot("empty", "2027-02-01 00:00:00", quantity=0),
        _lot("reserved", "2027-02-02 00:00:00"),
        _lot("boundary-day", "2027-01-01 11:05:00"),
        lots.hypothetical_lot("S1", "P1", 4),
    ]
    pool = {"expired-and-empty": 0, "no-expiry": 10, "too-short": 10, "empty": 0, "reserved": 0,
            "boundary-day": 7, "hypo.S1.P1": 4}
    examined = lots.examine(part_lots, BOUNDARY, P, pool)
    assert [(entry["lot"]["lotId"], entry["free"], entry["reason"]) for entry in examined] == [
        ("expired-and-empty", 0, "expired"),
        ("too-short", 10, "shelf_life_too_short"),
        ("boundary-day", 7, None),
        ("empty", 0, "empty"),
        ("reserved", 0, "fully_reserved"),
        ("hypo.S1.P1", 4, None),
        ("no-expiry", 10, "no_expiry"),
    ]
    exclusive = lots.examine(part_lots, BOUNDARY, P, pool, exclusive=True)
    assert [entry["reason"] for entry in exclusive if entry["lot"]["lotId"] == "boundary-day"] == [
        "shelf_life_too_short"]


def test_a_lot_missing_from_the_pool_holds_nothing():
    (entry,) = lots.examine([_lot("L1", "2027-02-01 00:00:00")], BOUNDARY, P, {})
    assert (entry["free"], entry["reason"]) == (0, "fully_reserved")


def test_statuses_at_a_turn_tell_taken_lots_from_candidates():
    part_lots = [_lot("taken", "2027-01-10 00:00:00"), _lot("partly", "2027-01-11 00:00:00"),
                 _lot("reserved", "2027-01-12 00:00:00"), _lot("old", "2026-12-01 00:00:00"),
                 _lot("empty", "2027-01-13 00:00:00", quantity=0)]
    at_start = {"taken": 10, "partly": 10, "reserved": 0, "old": 10, "empty": 0}
    at_turn = {"taken": 0, "partly": 3, "reserved": 0, "old": 10, "empty": 0}
    statuses = lots.lot_statuses(part_lots, BOUNDARY, P, at_start, at_turn)
    assert [(entry["lot"]["lotId"], entry["status"], entry["freeQuantityAtStart"], entry["freeQuantityAtTurn"])
            for entry in statuses] == [
        ("old", "expired", 10, 10),
        ("taken", "taken_by_earlier_orders", 10, 0),
        ("partly", "candidate", 10, 3),
        ("reserved", "fully_reserved", 0, 0),
        ("empty", "empty", 0, 0),
    ]
    assert {entry["status"] for entry in statuses} <= set(lots.LOT_STATUSES)


def test_a_hypothetical_lot():
    assert lots.hypothetical_lot("d9882c88", "PART001", 440) == {
        "lotId": "hypo.d9882c88.PART001", "partId": "PART001", "quantity": 440, "expiry": None,
        "lotKind": "hypothetical", "receiptId": None, "simulated": False}
