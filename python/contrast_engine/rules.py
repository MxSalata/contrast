"""The rules of the plan: open orders, the queue, dates and shelf life, free
quantity, causes and states, the stock picture, inbound shipments and the
supplier record, and the check of the data that the rules need.

Every function reads the normalised input document the model gives (quantities
as int, dates as "YYYY-MM-DD", date-times as "YYYY-MM-DD hh:mm:ss", null as
None) or values taken from it, and returns plain lists, dicts, ints, strings
and booleans. Dates are compared as text, which orders "YYYY-MM-DD" correctly,
and moved with datetime.date and timedelta only.

A lot, wherever these functions take or give one, is the dict
{"lotId", "partId", "quantity", "expiry", "lotKind", "receiptId", "simulated"}:
expiry a date-time or None (no expiry date, or a hypothetical lot); lotKind
"supplied", "receipt" or "hypothetical"; receiptId the receipt of a receipt lot,
else None; simulated true only for a lot of a simulated receipt.
"""

import collections
import functools
from datetime import date as _date, timedelta as _timedelta

from . import model

OPEN_STATUSES = ("Open", "PartialShip")
PRIORITY_RULES = ("committed_placed_id", "requested_placed_id")
DUE_GROUPS = ("overdue", "today", "next_7_days", "later")
STATES = ("ready", "short", "no_lasting_stock", "released")
CAUSES = ("no_free_stock", "shelf_life", "taken_by_earlier_orders")
SHORTAGE_CAUSES = ("no_free_stock", "taken_by_earlier_orders")
BANDS = ("expired", "inside_window", "eligible", "no_expiry")
LOT_KINDS = ("supplied", "receipt", "hypothetical")
# The two readings of the shelf life's last day, setting shelfLifeLastDay: "counts" lets a lot that expires on the
# boundary day ship, "too_soon" (the start's default) does not. An input that does not name it reads as "counts".
LAST_DAY_VALUES = ("counts", "too_soon")

# The codes of the data errors found by the rules, after the model's own.
RULES_ERROR_CODES = (
    "missing_date", "missing_bom", "bad_bom_quantity", "duplicate_bom_row", "over_shipped",
    "unknown_reference", "over_reserved", "bad_reservation_quantity", "duplicate_release",
    "bad_receipt_quantity", "duplicate_receipt_part", "duplicate_id",
)
NOTICE_CODES = (
    "delivery_without_date", "empty_lot", "lot_without_expiry", "no_lines", "nothing_remaining",
    "released_order_not_open", "zero_quantity_line",
)
NOTICE_EXAMPLES = 20


# The check of the data, and the notices.

def _reservation_key(row):
    return row["releaseId"] + "/" + row["orderId"] + "/" + row["lotId"]


def _quantity(value):
    """The whole number a received quantity reads as (the model has accepted it already)."""
    return model.read_quantity(value).value


def check(reading):
    """Every breach of the data the rules find in the whole input.

    reading: the model's ModelResult of a clean input (no errors). Returns the
    data error items {"code", "table", "id", "field", "value"} sorted as the
    model sorts its own errors; [] when there is none. value is the text exactly
    as it was written in the input, read from reading.received (the document as
    received), or None when the value is missing. A reading made without
    received echoes the values of the normalised document instead.
    """
    document = reading.document
    received = getattr(reading, "received", None) or document
    settings = document["settings"]
    items = []

    def breach(code, table, row_id, field, value):
        items.append({"code": code, "table": table, "id": row_id, "field": field, "value": model._as_text(value)})

    remaining = line_remaining(document)
    lines_by_order = collections.defaultdict(list)
    for line in document["orderLines"]:
        lines_by_order[line["orderId"]].append(line)

    # A missing date on an open order: the queue and the due group cannot be read.
    date_fields = ["committedShipDate", "placedDate"]
    if settings["priorityRule"] == "requested_placed_id":
        date_fields.append("requestedShipDate")
    for order in document["orders"]:
        if not _is_open(order, lines_by_order, remaining):
            continue
        for field in date_fields:
            if order[field] is None:
                breach("missing_date", "orders", order["orderId"], field, None)

    # A line with something remaining needs its basket's recipe.
    baskets = {row["basketId"] for row in document["bom"]}
    for line in document["orderLines"]:
        if remaining[line["lineId"]] > 0 and line["basketId"] not in baskets:
            breach("missing_bom", "orderLines", line["lineId"], "basketId", line["basketId"])

    # A recipe row of 0 units, or two rows for one basket and part.
    for row in received["bom"]:
        if _quantity(row["quantity"]) == 0:
            breach("bad_bom_quantity", "bom", row["basketId"] + "/" + row["partId"], "quantity", row["quantity"])
    bom_keys = collections.Counter((row["basketId"], row["partId"]) for row in document["bom"])
    for (basket_id, part_id), count in sorted(bom_keys.items()):
        if count > 1:
            breach("duplicate_bom_row", "bom", basket_id + "/" + part_id, "partId", part_id)

    # Shipped more than ordered on a line: the line is named once, with its ordered quantity.
    received_lines = {line["lineId"]: line for line in received["orderLines"]}
    for line in document["orderLines"]:
        if remaining[line["lineId"]] < 0:
            breach("over_shipped", "orderLines", line["lineId"], "quantity",
                   received_lines[line["lineId"]]["quantity"])

    # One id, one lot: no input may make one lot stand in for another. A receipt's lot takes the id
    # "<receiptId>.<partId>", so two receipts can come to one id ("R.1" with part "P", "R" with part "1.P"), and
    # a supplied lot can take a receipt lot's id. An expected shipment's lot, made when its effect is worked
    # out, takes the id "hypo.<shipmentId>.<partId>", which a supplied or receipt lot must not hold either.
    # A clash is named once per id and table: a supplied lot by its id, a receipt lot by the first receipt in
    # the input's order that makes it.
    first_receipt = {}
    receipts_making = collections.defaultdict(set)
    for receipt in received["receipts"]:
        for line in receipt["lines"]:
            lot_id = receipt["receiptId"] + "." + line["partId"]
            first_receipt.setdefault(lot_id, (receipt["receiptId"], line["partId"]))
            receipts_making[lot_id].add(receipt["receiptId"])
    named = set()

    def clash(table, lot_id):
        if (table, lot_id) in named:
            return
        named.add((table, lot_id))
        if table == "lots":
            breach(model.DUPLICATE_ID, "lots", lot_id, "lotId", lot_id)
        else:
            receipt_id, part_id = first_receipt[lot_id]
            breach(model.DUPLICATE_ID, "receipts", receipt_id, "lines." + part_id + ".partId", lot_id)

    hypothetical_ids = {hypothetical_lot_id(record["shipmentId"], line["partId"])
                        for record in inbound_records(document) for line in record["lines"]}
    for lot in document["lots"]:
        if lot["lotId"] in first_receipt or lot["lotId"] in hypothetical_ids:
            clash("lots", lot["lotId"])
    for lot_id in sorted(first_receipt):
        if len(receipts_making[lot_id]) > 1 or lot_id in hypothetical_ids:
            clash("receipts", lot_id)

    # References to rows the input lacks.
    line_ids = {line["lineId"] for line in document["orderLines"]}
    for row in document["shipmentLines"]:
        if row["orderLineId"] not in line_ids:
            breach("unknown_reference", "shipmentLines", row["shipmentLineId"], "orderLineId", row["orderLineId"])
    lot_ids = {lot["lotId"] for lot in stock_lots(document)}
    release_ids = {release["releaseId"] for release in document["releases"]}
    for row in document["reservations"]:
        if row["lotId"] not in lot_ids:
            breach("unknown_reference", "reservations", _reservation_key(row), "lotId", row["lotId"])
        if row["releaseId"] not in release_ids:
            breach("unknown_reference", "reservations", _reservation_key(row), "releaseId", row["releaseId"])

    # Reservations above a lot's quantity: the lot (or its receipt line) is named once, with its quantity.
    reserved = reserved_by_lot(document)
    received_lots = {lot["lotId"]: lot for lot in received["lots"]}
    for lot in document["lots"]:
        if reserved.get(lot["lotId"], 0) > lot["quantity"]:
            breach("over_reserved", "lots", lot["lotId"], "quantity", received_lots[lot["lotId"]]["quantity"])
    received_receipts = {receipt["receiptId"]: receipt for receipt in received["receipts"]}
    for receipt in document["receipts"]:
        parts = collections.Counter(line["partId"] for line in receipt["lines"])
        for line in received_receipts[receipt["receiptId"]]["lines"]:
            if parts[line["partId"]] > 1:
                continue
            lot_id = receipt["receiptId"] + "." + line["partId"]
            if reserved.get(lot_id, 0) > _quantity(line["quantity"]):
                breach("over_reserved", "receipts", receipt["receiptId"], "lines." + line["partId"] + ".quantity",
                       line["quantity"])

    for row in received["reservations"]:
        if _quantity(row["quantity"]) == 0:
            breach("bad_reservation_quantity", "reservations", _reservation_key(row), "quantity", row["quantity"])

    # An order named by two releases.
    releases_naming = collections.defaultdict(set)
    for release in document["releases"]:
        for order_id in release["orderIds"]:
            releases_naming[order_id].add(release["releaseId"])
    for release in document["releases"]:
        for order_id in sorted(set(release["orderIds"])):
            if len(releases_naming[order_id]) > 1:
                breach("duplicate_release", "releases", release["releaseId"], "orderIds", order_id)

    # Receipt lines: an expiry date and a quantity above 0, and one line per part.
    for receipt in received["receipts"]:
        receipt_id = receipt["receiptId"]
        for line in receipt["lines"]:
            prefix = "lines." + line["partId"] + "."
            if line["expiryDate"] is None:
                breach("missing_date", "receipts", receipt_id, prefix + "expiryDate", None)
            if _quantity(line["quantity"]) == 0:
                breach("bad_receipt_quantity", "receipts", receipt_id, prefix + "quantity", line["quantity"])
        parts = collections.Counter(line["partId"] for line in receipt["lines"])
        for part_id, count in sorted(parts.items()):
            if count > 1:
                breach("duplicate_receipt_part", "receipts", receipt_id, "lines." + part_id + ".partId", part_id)

    return sorted(items, key=model._error_order)


def _examples(keys):
    keys = sorted(keys)
    return {"count": len(keys), "examples": keys[:NOTICE_EXAMPLES]}


def notices(document):
    """The notices of the input: [{"code", "count", "examples"}], sorted by code.

    Only codes that occur are listed. count is the number of rows concerned;
    examples their keys, ascending, at most NOTICE_EXAMPLES of them.
    """
    remaining = line_remaining(document)
    lines_by_order = collections.defaultdict(list)
    for line in document["orderLines"]:
        lines_by_order[line["orderId"]].append(line)
    open_ids = {order["orderId"] for order in document["orders"] if _is_open(order, lines_by_order, remaining)}
    found = {
        "delivery_without_date": [
            row["shipmentId"] for row in document["deliveries"]
            if None in (row["deliveredAt"], row["requestedDelivery"], row["committedDelivery"])],
        "empty_lot": [lot["lotId"] for lot in document["lots"] if lot["quantity"] == 0],
        "lot_without_expiry": [lot["lotId"] for lot in document["lots"] if lot["expiry"] is None],
        "no_lines": [order["orderId"] for order in document["orders"] if not lines_by_order[order["orderId"]]],
        "nothing_remaining": [
            order["orderId"] for order in document["orders"]
            if order["status"] in OPEN_STATUSES and lines_by_order[order["orderId"]]
            and order["orderId"] not in open_ids],
        "released_order_not_open": [
            release["releaseId"] for release in document["releases"]
            if any(order_id not in open_ids for order_id in release["orderIds"])],
        "zero_quantity_line": [line["lineId"] for line in document["orderLines"] if line["quantity"] == 0],
    }
    return [dict({"code": code}, **_examples(found[code])) for code in NOTICE_CODES if found[code]]


# Open orders and their need.

def _shipped_by_line(document):
    shipped = collections.Counter()
    for row in document["shipmentLines"]:
        shipped[row["orderLineId"]] += row["quantity"]
    return shipped


def line_remaining(document):
    """The remaining quantity of every order line: {lineId: ordered minus shipped}."""
    shipped = _shipped_by_line(document)
    return {line["lineId"]: line["quantity"] - shipped[line["lineId"]] for line in document["orderLines"]}


def _is_open(order, lines_by_order, remaining):
    return order["status"] in OPEN_STATUSES and any(
        remaining[line["lineId"]] > 0 for line in lines_by_order[order["orderId"]])


def recipes(document):
    """Each basket's parts: {basketId: {partId: units per basket}}, parts by part id."""
    out = {}
    for row in sorted(document["bom"], key=lambda row: (row["basketId"], row["partId"])):
        out.setdefault(row["basketId"], {})[row["partId"]] = row["quantity"]
    return out


def open_orders(document):
    """Every open order, by order id.

    Each is {"orderId", "customerId", "status", "placedDate", "requestedShipDate",
    "committedShipDate", "remainingBaskets", "lines"}; lines by line id, every
    line of the order, each {"lineId", "lineNumber", "basketId", "ordered",
    "shipped", "remaining"}.
    """
    shipped = _shipped_by_line(document)
    lines_by_order = collections.defaultdict(list)
    for line in sorted(document["orderLines"], key=lambda line: line["lineId"]):
        lines_by_order[line["orderId"]].append({
            "lineId": line["lineId"],
            "lineNumber": line["lineNumber"],
            "basketId": line["basketId"],
            "ordered": line["quantity"],
            "shipped": shipped[line["lineId"]],
            "remaining": line["quantity"] - shipped[line["lineId"]],
        })
    out = []
    for order in sorted(document["orders"], key=lambda order: order["orderId"]):
        lines = lines_by_order[order["orderId"]]
        if order["status"] not in OPEN_STATUSES or not any(line["remaining"] > 0 for line in lines):
            continue
        out.append({
            "orderId": order["orderId"],
            "customerId": order["customerId"],
            "status": order["status"],
            "placedDate": order["placedDate"],
            "requestedShipDate": order["requestedShipDate"],
            "committedShipDate": order["committedShipDate"],
            "remainingBaskets": sum(line["remaining"] for line in lines),
            "lines": [dict(line) for line in lines],
        })
    return out


def need(order, recipes):
    """One open order's need: {partId: units}, by part id, over its lines with something remaining."""
    units = collections.Counter()
    for line in order["lines"]:
        if line["remaining"] > 0:
            for part_id, per_basket in recipes[line["basketId"]].items():
                units[part_id] += line["remaining"] * per_basket
    return {part_id: units[part_id] for part_id in sorted(units)}


def part_ids(document):
    """Every part named by a lot, a BOM row, an inbound line or a receipt line, ascending."""
    parts = {lot["partId"] for lot in document["lots"]}
    parts.update(row["partId"] for row in document["bom"])
    parts.update(line["partId"] for shipment in document["inbound"] for line in shipment["lines"])
    parts.update(line["partId"] for receipt in document["receipts"] for line in receipt["lines"])
    return sorted(parts)


def releases_by_order(document):
    """The release that names each order: {orderId: releaseId}."""
    out = {}
    for release in document["releases"]:
        for order_id in release["orderIds"]:
            out.setdefault(order_id, release["releaseId"])
    return {order_id: out[order_id] for order_id in sorted(out)}


# The queue.

def queue_key(order, priority_rule):
    """The order's key in the queue under the priority rule: a tuple of dates and its id."""
    if priority_rule == "committed_placed_id":
        return (order["committedShipDate"], order["placedDate"], order["orderId"])
    if priority_rule == "requested_placed_id":
        return (order["requestedShipDate"], order["placedDate"], order["orderId"])
    raise ValueError("unknown priority rule: " + str(priority_rule))


def queue(orders, priority_rule, first=frozenset()):
    """The orders in queue order. Position is the index plus 1.

    first: order ids that go ahead of every other order, overdue ones included, keeping the rule's order among
    themselves. Empty, the queue is the rule's alone.
    """
    if not first:
        return sorted(orders, key=lambda order: queue_key(order, priority_rule))
    return sorted(orders, key=lambda order: (order["orderId"] not in first, queue_key(order, priority_rule)))


# Dates and shelf life.

def add_days(date, days):
    """The date "YYYY-MM-DD" moved by a whole number of calendar days."""
    return (_date.fromisoformat(date) + _timedelta(days=days)).isoformat()


def ship_date_for_planning(committed_ship_date, planning_date):
    """The later of the committed ship date and the planning date."""
    return max(committed_ship_date, planning_date)


def due_group(committed_ship_date, planning_date):
    """"overdue", "today", "next_7_days" or "later": the committed ship date against the planning date."""
    if committed_ship_date < planning_date:
        return "overdue"
    if committed_ship_date == planning_date:
        return "today"
    if committed_ship_date <= add_days(planning_date, 7):
        return "next_7_days"
    return "later"


def last_day_too_soon(settings):
    """Whether the settings make the boundary day itself too soon to ship: shelfLifeLastDay "too_soon".

    A document without the setting reads as "counts", the reading of every input made before the setting existed.
    """
    return settings.get("shelfLifeLastDay", "counts") == "too_soon"


def boundary(ship_date, shelf_life_days):
    """The order's boundary: its ship date for planning plus the shelf life in days."""
    return add_days(ship_date, shelf_life_days)


def expiry_date(lot):
    """The calendar date of the lot's expiry, "YYYY-MM-DD", or None when it has none."""
    return None if lot["expiry"] is None else lot["expiry"][:10]


def is_expired(lot, planning_date):
    """Whether the lot's expiry date is before the planning date. Never for a hypothetical lot."""
    if lot["lotKind"] == "hypothetical" or lot["expiry"] is None:
        return False
    return expiry_date(lot) < planning_date


def is_eligible(lot, boundary, exclusive=False):
    """Whether the lot may ship for an order with this boundary.

    On or after the boundary day (after it, when exclusive). A lot with no
    expiry date never is; a hypothetical lot always is.
    """
    if lot["lotKind"] == "hypothetical":
        return True
    if lot["expiry"] is None:
        return False
    if exclusive:
        return expiry_date(lot) > boundary
    return expiry_date(lot) >= boundary


def is_usable(lot, planning_date):
    """Whether the lot is not expired and has an expiry date; a hypothetical lot is."""
    if lot["lotKind"] == "hypothetical":
        return True
    return lot["expiry"] is not None and not is_expired(lot, planning_date)


def band(lot, planning_date, shelf_life_days, exclusive=False):
    """The lot's stock band against the planning date: one of BANDS; None for a hypothetical lot.

    The boundary is the stock window's boundaryDate, the planning date plus the
    shelf life. With exclusive, a lot expiring on that day is inside the window,
    not eligible.
    """
    if lot["lotKind"] == "hypothetical":
        return None
    if lot["expiry"] is None:
        return "no_expiry"
    if is_expired(lot, planning_date):
        return "expired"
    if is_eligible(lot, stock_window(planning_date, shelf_life_days)["boundaryDate"], exclusive):
        return "eligible"
    return "inside_window"


# Lots and free quantity.

def hypothetical_lot_id(shipment_id, part_id):
    """The id of the lot an expected shipment's lines of one part would make: "hypo.<shipmentId>.<partId>"."""
    return "hypo." + shipment_id + "." + part_id


def _lot(lot_id, part_id, quantity, expiry, lot_kind, receipt_id=None, simulated=False):
    return {"lotId": lot_id, "partId": part_id, "quantity": quantity, "expiry": expiry, "lotKind": lot_kind,
            "receiptId": receipt_id, "simulated": simulated}


def supplied_lots(document):
    """The supplied lots as lot dicts, by lot id."""
    return [_lot(lot["lotId"], lot["partId"], lot["quantity"], lot["expiry"], "supplied")
            for lot in sorted(document["lots"], key=lambda lot: lot["lotId"])]


def receipt_lots(document):
    """One lot per receipt line, id "<receiptId>.<partId>", expiring at 00:00:00 on its expiry date, by lot id."""
    out = []
    for receipt in document["receipts"]:
        for line in receipt["lines"]:
            expiry = None if line["expiryDate"] is None else line["expiryDate"] + " 00:00:00"
            out.append(_lot(receipt["receiptId"] + "." + line["partId"], line["partId"], line["quantity"], expiry,
                            "receipt", receipt["receiptId"], receipt["kind"] == "simulated"))
    return sorted(out, key=lambda lot: lot["lotId"])


def stock_lots(document):
    """The supplied lots and the receipt lots together, by lot id."""
    return sorted(supplied_lots(document) + receipt_lots(document), key=lambda lot: lot["lotId"])


def reserved_by_lot(document):
    """The units reserved on each lot: {lotId: sum of its reservations}, lots with a reservation only."""
    reserved = collections.Counter()
    for row in document["reservations"]:
        reserved[row["lotId"]] += row["quantity"]
    return {lot_id: reserved[lot_id] for lot_id in sorted(reserved)}


def free_quantities(lots, reserved):
    """Each lot's free quantity: {lotId: quantity minus reserved}."""
    return {lot["lotId"]: lot["quantity"] - reserved.get(lot["lotId"], 0) for lot in lots}


# Causes, states and the order of blockers.

def usable_free(part_lots, free, planning_date):
    """The free quantity in the part's lots that are not expired and have an expiry date."""
    return sum(free.get(lot["lotId"], 0) for lot in part_lots if is_usable(lot, planning_date))


def eligible_free(part_lots, free, boundary, exclusive=False):
    """The free quantity in the part's lots eligible for an order with this boundary."""
    return sum(free.get(lot["lotId"], 0) for lot in part_lots if is_eligible(lot, boundary, exclusive))


def cause(needed, usable, eligible):
    """The cause of a blocker from its needed, usable and eligible quantities.

    "no_free_stock" when usable is below needed; else "shelf_life" when
    eligible is below needed; else "taken_by_earlier_orders".
    """
    if usable < needed:
        return "no_free_stock"
    if eligible < needed:
        return "shelf_life"
    return "taken_by_earlier_orders"


def state_of(blockers):
    """"no_lasting_stock" when a blocker's cause is "shelf_life", else "short"."""
    if any(blocker["cause"] == "shelf_life" for blocker in blockers):
        return "no_lasting_stock"
    return "short"


def _gives_state(blocker, state):
    if state == "no_lasting_stock":
        return blocker["cause"] == "shelf_life"
    return blocker["cause"] in SHORTAGE_CAUSES


def blocker_order(blockers, state):
    """The blockers with the primary blocker first.

    First those whose cause gives the state, then the rest; within each, the
    largest shortfall over needed first, compared on whole numbers, then the
    lowest part id.
    """
    def compare(a, b):
        group_a, group_b = (0 if _gives_state(a, state) else 1), (0 if _gives_state(b, state) else 1)
        if group_a != group_b:
            return group_a - group_b
        # a's share of its need against b's, by cross-multiplication: the larger share first.
        left, right = a["shortfall"] * b["needed"], b["shortfall"] * a["needed"]
        if left != right:
            return -1 if left > right else 1
        return -1 if a["partId"] < b["partId"] else (1 if a["partId"] > b["partId"] else 0)
    return sorted(blockers, key=functools.cmp_to_key(compare))


# The stock picture against the planning date.

def stock_window(planning_date, shelf_life_days, exclusive=False):
    """The window of the stock picture: {"from", "to", "boundaryDate"}.

    from is the planning date, boundaryDate the planning date plus the shelf
    life, and to the day before boundaryDate (boundaryDate itself, when
    exclusive: then a lot expiring on that day is too soon to ship). A lot
    expiring from "from" to "to" is inside the window.
    """
    boundary_date = add_days(planning_date, shelf_life_days)
    last = boundary_date if exclusive else add_days(boundary_date, -1)
    return {"from": planning_date, "to": last, "boundaryDate": boundary_date}


def lots_by_band(lots, planning_date, shelf_life_days, exclusive=False):
    """The lots in each stock band: {band: [lot, ...]} for every band of BANDS, each by lot id."""
    out = {name: [] for name in BANDS}
    for lot in sorted(lots, key=lambda lot: lot["lotId"]):
        name = band(lot, planning_date, shelf_life_days, exclusive)
        if name is not None:
            out[name].append(lot)
    return out


def stock_picture(lots, reserved, planning_date, shelf_life_days, exclusive=False):
    """The stock of the plan document over the given lots.

    {"onHand", "reserved", "expired", "insideWindow", "eligible", "noExpiry",
    "boundaryDate", "lots"}: units in lot quantities, the reserved units beside
    them, boundaryDate the stock window's (the planning date plus the shelf life),
    lots the number of lots. Hypothetical lots are never stock and are left out.
    """
    boundary_date = stock_window(planning_date, shelf_life_days)["boundaryDate"]
    bands = lots_by_band(lots, planning_date, shelf_life_days, exclusive)
    counted = [lot for name in BANDS for lot in bands[name]]

    def units(name):
        return sum(lot["quantity"] for lot in bands[name])

    return {
        "onHand": sum(lot["quantity"] for lot in counted),
        "reserved": sum(reserved.get(lot["lotId"], 0) for lot in counted),
        "expired": units("expired"),
        "insideWindow": units("inside_window"),
        "eligible": units("eligible"),
        "noExpiry": units("no_expiry"),
        "boundaryDate": boundary_date,
        "lots": len(counted),
    }


def lots_within_one_day_of_boundary(lots, planning_date, shelf_life_days):
    """The lots whose expiry date is within one day of the planning date plus the shelf life, by expiry then lot id."""
    boundary_date = stock_window(planning_date, shelf_life_days)["boundaryDate"]
    low, high = add_days(boundary_date, -1), add_days(boundary_date, 1)
    near = [lot for lot in lots
            if lot["lotKind"] != "hypothetical" and lot["expiry"] is not None
            and low <= expiry_date(lot) <= high]
    return sorted(near, key=lambda lot: (lot["expiry"], lot["lotId"]))


# Inbound shipments and the supplier record.

def received_shipments(document):
    """The shipments a receipt of the input names: {shipmentId: [receiptId, ...]}, receipts ascending."""
    out = collections.defaultdict(list)
    for receipt in document["receipts"]:
        if receipt["shipmentId"] is not None:
            out[receipt["shipmentId"]].append(receipt["receiptId"])
    return {shipment_id: sorted(out[shipment_id]) for shipment_id in sorted(out)}


def _date_before(value, planning_date):
    return value is not None and value[:10] < planning_date


def inbound_records(document):
    """Every undelivered shipment, by shipment id.

    Each is {"shipmentId", "supplierId", "status", "shipDate", "eta",
    "requestedDelivery", "committedDelivery", "lines", "pastCommitted",
    "pastEta", "overdue"}: the dates as the input gives them (date-time or
    None), lines [{"partId", "quantity"}] by part id then quantity, and the
    three flags booleans; overdue follows the overdue basis of the settings.
    """
    settings = document["settings"]
    planning_date = settings["planningDate"]
    received = received_shipments(document)
    out = []
    for shipment in sorted(document["inbound"], key=lambda shipment: shipment["shipmentId"]):
        if shipment["status"] != "Shipped" or shipment["shipmentId"] in received:
            continue
        past_committed = _date_before(shipment["committedDelivery"], planning_date)
        past_eta = _date_before(shipment["eta"], planning_date)
        lines = sorted(({"partId": line["partId"], "quantity": line["quantity"]} for line in shipment["lines"]),
                       key=lambda line: (line["partId"], line["quantity"]))
        out.append({
            "shipmentId": shipment["shipmentId"],
            "supplierId": shipment["supplierId"],
            "status": shipment["status"],
            "shipDate": shipment["shipDate"],
            "eta": shipment["eta"],
            "requestedDelivery": shipment["requestedDelivery"],
            "committedDelivery": shipment["committedDelivery"],
            "lines": lines,
            "pastCommitted": past_committed,
            "pastEta": past_eta,
            "overdue": past_committed if settings["overdueBasis"] == "past_committed" else past_eta,
        })
    return out


def _supplier_record(supplier_id, rows):
    delivered = [row["deliveredAt"][:10] for row in rows]
    return {
        "supplierId": supplier_id,
        "delivered": len(rows),
        "onTimeRequested": sum(1 for row in rows if row["deliveredAt"][:10] <= row["requestedDelivery"][:10]),
        "onTimeCommitted": sum(1 for row in rows if row["deliveredAt"][:10] <= row["committedDelivery"][:10]),
        "firstDelivery": min(delivered) if delivered else None,
        "lastDelivery": max(delivered) if delivered else None,
    }


def supplier_records(document):
    """Deliveries on time against both targets, as whole numbers.

    {"all": record, "suppliers": [record, ...] by supplier id}, each record
    {"supplierId" (None in "all"), "delivered", "onTimeRequested",
    "onTimeCommitted", "firstDelivery", "lastDelivery"}: the counts of the
    delivered shipments counted, and the first and last delivery dates
    ("YYYY-MM-DD", None when none is counted). A delivery is counted when it has
    all three dates and was delivered on or before the planning date. A counted
    delivery with no supplier id counts in "all" and in no supplier's record.
    """
    planning_date = document["settings"]["planningDate"]
    counted = [row for row in document["deliveries"]
               if None not in (row["deliveredAt"], row["requestedDelivery"], row["committedDelivery"])
               and row["deliveredAt"][:10] <= planning_date]
    by_supplier = collections.defaultdict(list)
    for row in counted:
        if row.get("supplierId") is not None:
            by_supplier[row["supplierId"]].append(row)
    return {
        "all": _supplier_record(None, counted),
        "suppliers": [_supplier_record(supplier_id, by_supplier[supplier_id]) for supplier_id in sorted(by_supplier)],
    }
