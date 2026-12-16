"""What recording a dock receipt would change, before it is recorded.

The input is copied with the entered lines added as one more receipt of kind
dock, under the id the record would give it, so each line becomes a real
receipt lot "<receiptId>.<partId>" with the quantity and the expiry date
entered. The allocation runs on that copy exactly as it runs on any input,
taking the new lots in its own order of lots, and the two runs are compared
order by order with the same comparison as the conditional effect. Nothing is
stored and nothing outside the answer changes.

Unlike the conditional effect, whose lot has no expiry and is taken last, a
receipt lot here has the date entered: a date that is too short for an order
gives that order nothing, and a date before the planning date gives no order
anything.
"""

import collections
import re

from . import allocate, effects, model, rules

# The most lines one receipt may hold, as the receipt form allows.
LINES_MAX = 20
# The most orders each list of the answer names; the rest are counted.
LIST_LIMIT_MAX = 50
_REQUIRED_KEYS = ("lines", "receiptId", "receivedOn", "shipmentId")
_OPTIONAL_KEYS = ("listLimit",)
_LINE_KEYS = ["expiryDate", "partId", "quantity"]
_DATE_FORM = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}")
_DUE_NOW = ("overdue", "today")
# The plan's states as the answer names them, each counted in orders and in baskets.
_STATES = (("ready", "ready"), ("short", "short"), ("no_lasting_stock", "noLastingStock"), ("released", "released"))
# The table and id form of a fault in the lines against the shipment, as the receipt's own check names it.
LINES_TABLE = "receiptLines"


class ReceiptRequestError(ValueError):
    """The preview's request is malformed; the text begins with the field's name."""


class ReceiptLinesError(ValueError):
    """The lines do not match the shipment; errors holds every fault as a data error item."""

    def __init__(self, errors):
        self.errors = errors
        super().__init__(str(len(errors)) + " fault(s) in the lines against the shipment")


def _whole_number(value):
    """The int of a JSON number token written as a whole number with no fraction or exponent, else None."""
    if (not isinstance(value, model.JSONNumber) or not isinstance(value.value, int)
            or "e" in value.text.lower() or "." in value.text):
        return None
    return value.value


def _non_empty_string(request, key, where):
    value = request[key]
    if not isinstance(value, str) or not value:
        raise ReceiptRequestError(where + " must be a non-empty string")
    return value


def _calendar_date(text):
    """Whether text is YYYY-MM-DD and a real calendar date."""
    if not _DATE_FORM.fullmatch(text):
        return False
    return model.read_calendar_date(text)[1]


def _read_line(index, line):
    where = "lines." + str(index)
    if not isinstance(line, dict):
        raise ReceiptRequestError(where + " must be a JSON object")
    if sorted(line) != _LINE_KEYS:
        raise ReceiptRequestError(where + " must hold exactly the keys partId, quantity and expiryDate")
    part_id = _non_empty_string(line, "partId", where + ".partId")
    quantity = _whole_number(line["quantity"])
    if quantity is None or quantity < 1:
        raise ReceiptRequestError(where + ".quantity must be an integer of 1 or more")
    expiry_date = line["expiryDate"]
    if not isinstance(expiry_date, str) or not _DATE_FORM.fullmatch(expiry_date):
        raise ReceiptRequestError(where + ".expiryDate must be a date written YYYY-MM-DD")
    return {"partId": part_id, "quantity": quantity, "expiryDate": expiry_date}


def read_request(text):
    """The checked request of a preview.

    The request is {"receiptId", "shipmentId", "receivedOn", "lines": [{"partId",
    "quantity", "expiryDate"}], "listLimit"}, listLimit optional (50 when it is
    left out). Returns {"receiptId", "shipmentId", "receivedOn", "lines",
    "listLimit"} with the lines as given. Raises ReceiptRequestError, its text
    beginning with the field's name, when the text is not JSON, holds a key
    twice, is not an object with those keys, or a field breaks its rule: ids
    non-empty strings, receivedOn a calendar date, 1 to 20 lines, each with a
    non-empty partId, a whole quantity of 1 or more and an expiry date written
    YYYY-MM-DD, and listLimit a whole number from 0 to 50. Whether an expiry
    date is on the calendar, and every rule about the shipment, are judged
    later against the input.
    """
    try:
        request = model.parse(text)
    except model.InputNotJSON as error:
        raise ReceiptRequestError("request is " + str(error)) from None
    except TypeError:
        raise ReceiptRequestError("request must be JSON text") from None
    if not isinstance(request, dict):
        raise ReceiptRequestError("request must be a JSON object")
    keys = set(request)
    if not set(_REQUIRED_KEYS) <= keys or not keys <= set(_REQUIRED_KEYS + _OPTIONAL_KEYS):
        raise ReceiptRequestError("request must hold exactly the keys receiptId, shipmentId, receivedOn and lines,"
                                  " and may hold listLimit")
    receipt_id = _non_empty_string(request, "receiptId", "receiptId")
    shipment_id = _non_empty_string(request, "shipmentId", "shipmentId")
    received_on = request["receivedOn"]
    if not isinstance(received_on, str) or not _calendar_date(received_on):
        raise ReceiptRequestError("receivedOn must be a calendar date written YYYY-MM-DD")
    lines = request["lines"]
    if not isinstance(lines, list) or not 1 <= len(lines) <= LINES_MAX:
        raise ReceiptRequestError("lines must be an array of 1 to " + str(LINES_MAX) + " lines")
    checked_lines = [_read_line(index, line) for index, line in enumerate(lines)]
    list_limit = LIST_LIMIT_MAX
    if "listLimit" in request:
        list_limit = _whole_number(request["listLimit"])
        if list_limit is None or not 0 <= list_limit <= LIST_LIMIT_MAX:
            raise ReceiptRequestError("listLimit must be an integer from 0 to " + str(LIST_LIMIT_MAX))
    return {"receiptId": receipt_id, "shipmentId": shipment_id, "receivedOn": received_on,
            "lines": checked_lines, "listLimit": list_limit}


def _shipment(document, shipment_id):
    for record in rules.inbound_records(document):
        if record["shipmentId"] == shipment_id:
            return record
    raise KeyError(shipment_id)


def _line_fault(code, shipment_id, part_id, field, value):
    return {"code": code, "table": LINES_TABLE, "id": shipment_id + "/" + part_id, "field": field, "value": value}


def check_lines(document, checked):
    """The lines against the undelivered shipment the request names, by part id.

    Every fault at once, in the order of the lines: a part that is not on the
    shipment (unknown_reference), a part given twice (duplicate_id), more units
    than the shipment holds of the part (bad_receipt_quantity), and an expiry
    date that is not on the calendar (invalid_date). A date before the planning
    date is no fault. Returns the lines sorted by part id, each with "shipped",
    the shipment's units of the part over all its lines; raises
    ReceiptLinesError otherwise.
    """
    shipment_id = checked["shipmentId"]
    shipped = collections.Counter()
    for line in _shipment(document, shipment_id)["lines"]:
        shipped[line["partId"]] += line["quantity"]
    errors, given, out = [], set(), []
    for line in checked["lines"]:
        part_id = line["partId"]
        if part_id not in shipped:
            errors.append(_line_fault("unknown_reference", shipment_id, part_id, "partId", part_id))
            continue
        if part_id in given:
            errors.append(_line_fault("duplicate_id", shipment_id, part_id, "partId", part_id))
            continue
        given.add(part_id)
        if line["quantity"] > shipped[part_id]:
            errors.append(_line_fault("bad_receipt_quantity", shipment_id, part_id, "quantity", line["quantity"]))
        if not _calendar_date(line["expiryDate"]):
            errors.append(_line_fault("invalid_date", shipment_id, part_id, "expiryDate", line["expiryDate"]))
        out.append(dict(line, shipped=shipped[part_id]))
    if errors:
        raise ReceiptLinesError(errors)
    return sorted(out, key=lambda line: line["partId"])


def _with_receipt(reading, checked, lines):
    """The model's reading of the input as received with the receipt added to its receipts."""
    receipt = {"receiptId": checked["receiptId"], "shipmentId": checked["shipmentId"], "kind": "dock",
               "receivedOn": checked["receivedOn"],
               "lines": [{"partId": line["partId"], "quantity": model.JSONNumber(str(line["quantity"])),
                          "expiryDate": line["expiryDate"]} for line in lines]}
    document = dict(reading.received)
    document["receipts"] = list(document["receipts"]) + [receipt]
    model.check_schema(document)
    return model.read_document(document)


def _name(catalogue, group, key):
    if not catalogue:
        return None
    return (catalogue.get(group) or {}).get(key)


class Names:
    """The names of the input's catalogue, None when it has none, and an order as the receipt preview names it."""

    def __init__(self, reading):
        self.catalogue = reading.catalogue
        self.customers = {order["orderId"]: order["customerId"] for order in reading.document["orders"]}

    def part(self, part_id):
        return _name(self.catalogue, "parts", part_id)

    def customer(self, order_id):
        return _name(self.catalogue, "customers", self.customers.get(order_id))

    def reference(self, before, after):
        """{"orderId", "position", "customerName", "committedShipDate", "dueGroup", "remainingBaskets", "shortOf"}:
        an order of two compared runs, shortOf the parts that block it in the second, [] when it is ready there."""
        shorts = [] if after["state"] == "ready" else [
            {"partId": blocker["partId"], "partName": self.part(blocker["partId"])} for blocker in after["blockers"]]
        return {"orderId": before["orderId"], "position": before["position"],
                "customerName": self.customer(before["orderId"]),
                "committedShipDate": before["committedShipDate"], "dueGroup": before["dueGroup"],
                "remainingBaskets": before["remainingBaskets"], "shortOf": shorts}


def _date_time(value):
    """A date and time of the input, YYYY-MM-DD hh:mm:ss, written YYYY-MM-DDThh:mm:ss; None stays None."""
    return None if value is None else value[:10] + "T" + value[11:]


def _order_list(pairs, limit, reference):
    """{"total", "orders", "more"}: the first limit of the (before, after) pairs as order references."""
    return {"total": len(pairs), "orders": [reference(before, after) for before, after in pairs[:limit]],
            "more": max(len(pairs) - limit, 0)}


def _short_parts(run):
    """{partId: (orders blocked, of them due now)} for each part that blocks an order for want of stock."""
    blocked = collections.defaultdict(lambda: [0, 0])
    for record in run.orders:
        for part_id in sorted({blocker["partId"] for blocker in record["blockers"]
                               if blocker["cause"] in rules.SHORTAGE_CAUSES}):
            blocked[part_id][0] += 1
            if record["dueGroup"] in _DUE_NOW:
                blocked[part_id][1] += 1
    return {part_id: tuple(blocked[part_id]) for part_id in sorted(blocked)}


def _group_counts(records):
    """{"overdue", "today", "next_7_days", "later", "total"}: the orders of records in each due group, and all of them."""
    count = collections.Counter(record["dueGroup"] for record in records)
    return dict({group: count[group] for group in rules.DUE_GROUPS}, total=len(records))


def _after(run):
    """The plan's counts: each state as {"orders", "baskets"}, and the orders due now in each state.

    The baskets of a state are the remaining baskets of its orders, as the board counts them.
    """
    orders, baskets = collections.Counter(), collections.Counter()
    for record in run.orders:
        orders[record["state"]] += 1
        baskets[record["state"]] += record["remainingBaskets"]
    after = {name: {"orders": orders[state], "baskets": baskets[state]} for state, name in _STATES}
    due_now = collections.Counter(record["state"] for record in run.orders if record["dueGroup"] in _DUE_NOW)
    after["dueNow"] = dict({name: due_now[state] for state, name in _STATES}, orders=sum(due_now.values()))
    return after


def preview(reading, base_run, checked):
    """What recording the checked receipt would change.

    reading: the model's reading of a clean input, which must hold the reading
    as received; base_run: the Allocation of that reading; checked: the
    request as read_request() gives it. Raises ShipmentNotFound or
    EffectRequestError of the effects module for a shipment that is not on its
    way, ReceiptLinesError for lines that do not match it, and RulesDataError
    of the allocation when the input with the receipt breaks a rule of the
    data (a receipt id already used, say).

    Returns {"shipment", "lines", "change"}, the parts of the API's answer that
    the engine computes, in the API's own shapes. shipment is {"shipmentId",
    "supplierName", "committed", "eta"}. Each line, by part id, is {"partId",
    "partName", "quantity", "shipped", "expiryDate", "unitsPicked",
    "waitingOrders", "waitingDueNow", "suitedOrders", "suitedDueNow",
    "gainedUsingLot", "earliestBoundary", "everyOrderFrom",
    "expiredOnArrival"}: waitingOrders are the orders of the
    plan as it stands with a blocker of the part, waitingDueNow those of them
    due now; suitedOrders and suitedDueNow count those of them whose boundary
    the line's lot meets; gainedUsingLot counts the orders gained that take the
    line's lot; unitsPicked is what the new plan takes of the lot;
    earliestBoundary and everyOrderFrom are the earliest and latest boundary of
    the waiting orders (None when none waits); expiredOnArrival is whether the
    expiry date is before the planning date. change holds the counts of the
    conditional effect, with gainedByDueGroup and lostByDueGroup as
    {"overdue", "today", "next_7_days", "later", "total"}, gainedDueNow,
    lostByPart with part names, otherChanges, the gained orders (due now
    first, then by queue position) and the lost ones (by queue position), each
    list {"total", "orders", "more"} cut at listLimit, the plan after the
    receipt (each state as {"orders", "baskets"}, and dueNow in orders), and
    the parts short before and after. The lots of the receipt are
    "<receiptId>.<partId>", the id given in the request; names are the
    input's catalogue's, None when it has none.
    """
    document = reading.document
    effects.check_shipment(document, checked["shipmentId"])
    lines = check_lines(document, checked)
    after_reading = _with_receipt(reading, checked, lines)
    if after_reading.errors:
        raise allocate.RulesDataError(after_reading.errors)
    after_run = allocate.allocation(after_reading)
    comparison = effects.compare(base_run, after_run)

    catalogue = reading.catalogue
    planning_date = document["settings"]["planningDate"]
    names = Names(reading)
    part_name, reference = names.part, names.reference

    picked = collections.Counter()
    for record in after_run.orders:
        for pick in record["picks"]:
            picked[pick["lotId"]] += pick["quantity"]
    line_answers = []
    for line in lines:
        part_id = line["partId"]
        lot_id = checked["receiptId"] + "." + part_id
        lot = after_run.lots[lot_id]
        waiting = [record for record in base_run.orders
                   if any(blocker["partId"] == part_id for blocker in record["blockers"])]
        suited = [record for record in waiting
                  if rules.is_eligible(lot, record["boundary"], rules.last_day_too_soon(base_run.settings))]
        boundaries = sorted(record["boundary"] for record in waiting)
        line_answers.append({
            "partId": part_id,
            "partName": part_name(part_id),
            "quantity": line["quantity"],
            "shipped": line["shipped"],
            "expiryDate": line["expiryDate"],
            "unitsPicked": picked[lot_id],
            "waitingOrders": len(waiting),
            "waitingDueNow": sum(1 for record in waiting if record["dueGroup"] in _DUE_NOW),
            "suitedOrders": len(suited),
            "suitedDueNow": sum(1 for record in suited if record["dueGroup"] in _DUE_NOW),
            "gainedUsingLot": sum(1 for _, after in comparison.gained
                                  if any(pick["lotId"] == lot_id for pick in after["picks"])),
            "earliestBoundary": boundaries[0] if boundaries else None,
            "everyOrderFrom": boundaries[-1] if boundaries else None,
            "expiredOnArrival": line["expiryDate"] < planning_date,
        })

    gained = sorted(comparison.gained,
                    key=lambda pair: (0 if pair[0]["dueGroup"] in _DUE_NOW else 1, pair[0]["position"]))
    lost_by_part = [dict(entry, partName=part_name(entry["partId"]))
                    for entry in effects.lost_by_part(effects.lost_records(comparison))]
    other = collections.Counter((before["state"], after["state"]) for before, after in comparison.other)
    short_before, short_after = _short_parts(base_run), _short_parts(after_run)
    limit = checked["listLimit"]
    change = effects.counts(comparison)
    change.update({
        "gainedByDueGroup": _group_counts([before for before, _ in comparison.gained]),
        "lostByDueGroup": _group_counts([before for before, _ in comparison.lost]),
        "gainedDueNow": sum(1 for before, _ in comparison.gained if before["dueGroup"] in _DUE_NOW),
        "lostByPart": lost_by_part,
        "otherChanges": {"shortToNoLastingStock": other[("short", "no_lasting_stock")],
                         "noLastingStockToShort": other[("no_lasting_stock", "short")]},
        "gained": _order_list(gained, limit, reference),
        "lost": _order_list(comparison.lost, limit, reference),
        "after": _after(after_run),
        "shortages": {
            "continuing": [{"partId": part_id, "partName": part_name(part_id),
                            "ordersBlocked": short_after[part_id][0], "dueNowBlocked": short_after[part_id][1]}
                           for part_id in short_after if part_id in short_before],
            "opened": [{"partId": part_id, "partName": part_name(part_id),
                        "ordersBlocked": short_after[part_id][0], "dueNowBlocked": short_after[part_id][1]}
                       for part_id in short_after if part_id not in short_before],
            "closed": [{"partId": part_id, "partName": part_name(part_id)}
                       for part_id in short_before if part_id not in short_after],
        },
    })
    shipment = _shipment(document, checked["shipmentId"])
    return {
        "shipment": {"shipmentId": shipment["shipmentId"],
                     "supplierName": _name(catalogue, "suppliers", shipment["supplierId"]),
                     "committed": _date_time(shipment["committedDelivery"]), "eta": _date_time(shipment["eta"])},
        "lines": line_answers,
        "change": change,
    }
