"""Lots in first-to-expire order, and why a lot is passed over.

The allocation and the next-expiring-lot answer call the same functions here,
so the two can never disagree: the allocation passes what is left of each lot
at an order's turn, the lot answer the free quantities at the start.
A lot is the dict that rules describes; the date tests are the ones in rules.
"""

from . import rules

# The reasons a lot is passed over, in the order they are tested.
SKIP_REASONS = ("expired", "no_expiry", "shelf_life_too_short", "empty", "fully_reserved")

# A lot's status at an order's turn, for the order's evidence.
LOT_STATUSES = ("candidate",) + SKIP_REASONS + ("taken_by_earlier_orders",)


def first_to_expire(lots):
    """The lots in first-to-expire order.

    Lots with an expiry date by expiry date-time, then lot id; then the
    hypothetical lots by lot id; then the lots with no expiry date by lot id.
    """
    def key(lot):
        if lot["lotKind"] == "hypothetical":
            return (1, "", lot["lotId"])
        if lot["expiry"] is None:
            return (2, "", lot["lotId"])
        return (0, lot["expiry"], lot["lotId"])
    return sorted(lots, key=key)


def _reason(lot, boundary, planning_date, free, exclusive):
    if rules.is_expired(lot, planning_date):
        return "expired"
    if lot["lotKind"] != "hypothetical" and lot["expiry"] is None:
        return "no_expiry"
    if not rules.is_eligible(lot, boundary, exclusive):
        return "shelf_life_too_short"
    if lot["quantity"] == 0:
        return "empty"
    if free <= 0:
        return "fully_reserved"
    return None


def examine(part_lots, boundary, planning_date, pool, exclusive=False):
    """Every lot of one part, in first-to-expire order, with the first test it fails.

    part_lots: the part's lots. boundary: the order's boundary. pool: what each
    lot holds, {lotId: units}. Returns [{"lot", "free", "reason"}]: free the
    lot's units in pool, reason one of SKIP_REASONS or None for a lot that may
    be taken (a candidate).
    """
    out = []
    for lot in first_to_expire(part_lots):
        free = pool.get(lot["lotId"], 0)
        out.append({"lot": lot, "free": free, "reason": _reason(lot, boundary, planning_date, free, exclusive)})
    return out


def lot_statuses(part_lots, boundary, planning_date, free_at_start, pool_at_turn, exclusive=False):
    """Every lot of one needed part with its status at an order's turn, in first-to-expire order.

    The status is the reason examine() gives on the free quantities at the
    start; for a lot that passes, "taken_by_earlier_orders" when nothing of it
    is left at the turn, else "candidate". Returns [{"lot", "status",
    "freeQuantityAtStart", "freeQuantityAtTurn"}].
    """
    out = []
    for entry in examine(part_lots, boundary, planning_date, free_at_start, exclusive):
        at_turn = pool_at_turn.get(entry["lot"]["lotId"], 0)
        status = entry["reason"]
        if status is None:
            status = "taken_by_earlier_orders" if at_turn <= 0 else "candidate"
        out.append({"lot": entry["lot"], "status": status, "freeQuantityAtStart": entry["free"],
                    "freeQuantityAtTurn": at_turn})
    return out


def next_lots(part_lots, boundary, planning_date, free, quantity, exclusive=False):
    """Which lots of one part would serve this quantity now, from the free quantities at the start.

    part_lots: the part's stock lots. free: each lot's free quantity,
    {lotId: units}. Every lot is examined once, exactly as the allocation
    examines it; nothing is reserved. Returns {"result", "shortfall",
    "freeEligibleUnits", "lot", "picks", "candidates", "skipped"}: result
    "covered" when the candidates hold the quantity, "not_enough" when they
    hold less, "none_free" when there is none; picks taken from the candidates
    first to expire first, only when they cover the quantity. exclusive: a lot
    expiring on the boundary day itself is too soon to ship.
    """
    examined = examine(part_lots, boundary, planning_date, free, exclusive)
    candidates = [entry for entry in examined if entry["reason"] is None]
    free_eligible = sum(entry["free"] for entry in candidates)
    if not candidates:
        result = "none_free"
    elif free_eligible >= quantity:
        result = "covered"
    else:
        result = "not_enough"
    picks = []
    picked = {}
    if result == "covered":
        left = quantity
        for entry in candidates:
            if left == 0:
                break
            take = min(left, entry["free"])
            lot = entry["lot"]
            picks.append({"partId": lot["partId"], "lotId": lot["lotId"], "quantity": take, "expiry": lot["expiry"],
                          "lotKind": lot["lotKind"]})
            picked[lot["lotId"]] = take
            left -= take
    views = []
    skipped = []
    for entry in examined:
        lot = entry["lot"]
        status = entry["reason"]
        picked_quantity = None
        if status is None:
            picked_quantity = picked.get(lot["lotId"])
            status = "candidate" if picked_quantity is None else "picked"
        view = {"lotId": lot["lotId"], "partId": lot["partId"], "expiry": lot["expiry"], "quantity": lot["quantity"],
                "freeQuantity": entry["free"], "lotKind": lot["lotKind"], "simulated": lot["simulated"],
                "status": status, "pickedQuantity": picked_quantity}
        if entry["reason"] is None:
            views.append(view)
        else:
            skipped.append(view)
    return {
        "result": result,
        "shortfall": max(quantity - free_eligible, 0),
        "freeEligibleUnits": free_eligible,
        "lot": views[0] if views else None,
        "picks": picks,
        "candidates": views,
        "skipped": skipped,
    }


def hypothetical_lot(shipment_id, part_id, quantity):
    """The lot an expected shipment's lines of one part would make: id "hypo.<shipmentId>.<partId>", no expiry date."""
    return {"lotId": rules.hypothetical_lot_id(shipment_id, part_id), "partId": part_id, "quantity": quantity, "expiry": None,
            "lotKind": "hypothetical", "receiptId": None, "simulated": False}
