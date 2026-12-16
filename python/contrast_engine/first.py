"""What if an order went first: the plan with chosen orders ahead of every other order, compared with the plan.

The allocation runs a second time on the same input with the chosen orders first in the queue, overdue orders
included, keeping the rule's order among themselves. Each order keeps its ship date, so its shelf-life boundary is
the one the plan gives it: only the order in which the orders take stock changes. The two runs are compared order by
order, as a shipment's effect is compared: an order that was short or had no lasting stock and is ready in the
second run is gained, one that was ready and is not any more is lost.

It is a look and nothing more. Nothing is recorded, no plan changes, and the published queue keeps its one rule.

Whether going first can help an order is known from the plan alone: an order is ready first in the queue exactly
when every part it is short of was taken by earlier orders (rules.cause), because first in the queue it finds every
free unit that lasts long enough for its ship date. An order short for want of free stock, or of stock that lasts,
is short first as well.
"""

from . import allocate, effects, model, receipts, rules

# The most orders each list of the answer names; the rest are counted.
LIST_LIMIT_MAX = 50
# The most orders one look puts first: every open order of the largest workspace.
ORDER_IDS_MAX = 504
_ORDER_ID_MAX_LENGTH = 200
_KEYS = ("orderIds",)
_OPTIONAL = ("listLimit",)
_DUE_NOW = ("overdue", "today")
_NOT_READY = ("short", "no_lasting_stock")
# The figures of a look, in the API's order: gained, lost and net, never one without the others.
FIGURES = ("ordersGained", "gainedDueNow", "basketsGained", "ordersLost", "lostDueNow", "basketsLost", "netOrders",
           "netBaskets")


class FirstRequestError(ValueError):
    """The request is malformed, or names an order that cannot go first; the text begins with the field's name."""


class OrderNotFound(LookupError):
    """The request names an order that is not in the input at all."""


def read_request(text):
    """The checked request, {"orderIds": [ids as given], "listLimit": int}.

    orderIds holds 1 to 504 order ids, none twice, each a string of 1 to 200 characters; listLimit, optional, a
    whole number from 0 to 50 (50 when it is left out). Raises FirstRequestError, its text beginning with the
    field's name, otherwise.
    """
    try:
        request = model.parse(text)
    except model.InputNotJSON as error:
        raise FirstRequestError("request is " + str(error)) from None
    except TypeError:
        raise FirstRequestError("request must be JSON text") from None
    if not isinstance(request, dict):
        raise FirstRequestError("request must be a JSON object")
    keys = set(request)
    if not set(_KEYS) <= keys or not keys <= set(_KEYS + _OPTIONAL):
        raise FirstRequestError("request must hold the key orderIds, and may hold listLimit")
    order_ids = request["orderIds"]
    if not isinstance(order_ids, list) or not 1 <= len(order_ids) <= ORDER_IDS_MAX:
        raise FirstRequestError("orderIds must be an array of 1 to " + str(ORDER_IDS_MAX) + " order ids")
    given = set()
    for index, order_id in enumerate(order_ids):
        if not isinstance(order_id, str) or not 1 <= len(order_id) <= _ORDER_ID_MAX_LENGTH:
            raise FirstRequestError("orderIds[" + str(index) + "] must be a string of 1 to "
                                    + str(_ORDER_ID_MAX_LENGTH) + " characters")
        if order_id in given:
            raise FirstRequestError("orderIds[" + str(index) + "] names an order already given")
        given.add(order_id)
    limit = LIST_LIMIT_MAX
    if "listLimit" in request:
        value = request["listLimit"]
        if (not isinstance(value, model.JSONNumber) or not isinstance(value.value, int)
                or "e" in value.text.lower() or "." in value.text or not 0 <= value.value <= LIST_LIMIT_MAX):
            raise FirstRequestError("listLimit must be an integer from 0 to " + str(LIST_LIMIT_MAX))
        limit = value.value
    return {"orderIds": list(order_ids), "listLimit": limit}


def check_orders(document, base_run, order_ids):
    """Return when every id names an open order of the plan that is not released; raise otherwise.

    OrderNotFound for an id no order of the input has; FirstRequestError for one that is not open, or released.
    """
    in_input = {row["orderId"] for row in document["orders"]}
    for index, order_id in enumerate(order_ids):
        if order_id not in in_input:
            raise OrderNotFound("order " + order_id + " is not in the input")
        record = base_run.by_order.get(order_id)
        if record is None:
            raise FirstRequestError("orderIds[" + str(index) + "] names an order that is not open")
        if record["state"] == "released":
            raise FirstRequestError("orderIds[" + str(index) + "] names an order already released")


def helps(record):
    """Whether going first makes the order of a plan's record ready: it is not ready, and every part it is short of
    was taken by earlier orders. False for a ready or released order."""
    return (record["state"] in _NOT_READY and bool(record["blockers"])
            and all(blocker["cause"] == "taken_by_earlier_orders" for blocker in record["blockers"]))


def figures(comparison):
    """The eight figures of a Comparison: orders gained and lost, of each those due now, their baskets, and the nets."""
    counts = effects.counts(comparison)
    out = {key: counts[key] for key in FIGURES if key in counts}
    out["gainedDueNow"] = sum(1 for before, _ in comparison.gained if before["dueGroup"] in _DUE_NOW)
    out["lostDueNow"] = sum(1 for before, _ in comparison.lost if before["dueGroup"] in _DUE_NOW)
    return {key: out[key] for key in FIGURES}


def _ready(run):
    """{"orders", "baskets", "dueNow", "dueNowReady"}: the ready orders and their baskets, the open orders due now
    that are not released, and of them the ready ones."""
    ready = [record for record in run.orders if record["state"] == "ready"]
    due_now = [record for record in run.orders if record["dueGroup"] in _DUE_NOW and record["state"] != "released"]
    return {"orders": len(ready), "baskets": sum(record["remainingBaskets"] for record in ready),
            "dueNow": len(due_now), "dueNowReady": sum(1 for record in due_now if record["state"] == "ready")}


def _list(pairs, limit, reference):
    return {"total": len(pairs), "orders": [reference(before, after) for before, after in pairs[:limit]],
            "more": max(len(pairs) - limit, 0)}


def look(reading, base_run, checked):
    """What putting the orders of the request first would change, against the plan as it stands.

    reading: the model's reading of a clean input; base_run: the Allocation of that reading; checked: the request as
    read_request() gives it. Returns {"orderIds", "planningDate", "priorityRule", "shelfLifeDays",
    "lastDayTooSoon", "first", <the eight figures>, "otherChanged", "readyBefore", "readyAfter", "gained",
    "lost"}: orderIds in the plan's queue order; first, for each of them, the order as the plan has it and as it
    would be: {"orderId", "customerName", "position", "positionFirst", "committedShipDate", "shipDateForPlanning",
    "boundary", "dueGroup", "remainingBaskets", "state", "stateFirst", "helps", "keepsShipDate", "shortOf"},
    keepsShipDate true when its ship date for planning is after the planning date (it keeps that date for the
    shelf-life check), shortOf the parts it would still be short of; otherChanged the orders that are not ready in
    either run and change between short and no lasting stock; readyBefore and readyAfter the two runs' ready orders
    (_ready); gained the orders made ready, the chosen ones included (due now first, then by queue position), and
    lost those made short (by queue position), each list {"total", "orders", "more"} cut at listLimit, each order as
    the receipt preview names it. lastDayTooSoon is the reading of the shelf life's last day the run used
    (rules.last_day_too_soon). Raises OrderNotFound and FirstRequestError as check_orders() does.
    """
    document = reading.document
    order_ids = checked["orderIds"]
    check_orders(document, base_run, order_ids)
    first_run = allocate.allocation_with_first(reading, set(order_ids))
    comparison = effects.compare(base_run, first_run)
    names = receipts.Names(reading)
    limit = checked["listLimit"]
    settings = document["settings"]
    chosen = sorted(order_ids, key=lambda order_id: base_run.by_order[order_id]["position"])
    first = []
    for order_id in chosen:
        before, after = base_run.by_order[order_id], first_run.by_order[order_id]
        first.append({
            "orderId": order_id,
            "customerName": names.customer(order_id),
            "position": before["position"],
            "positionFirst": after["position"],
            "committedShipDate": before["committedShipDate"],
            "shipDateForPlanning": before["shipDateForPlanning"],
            "boundary": before["boundary"],
            "dueGroup": before["dueGroup"],
            "remainingBaskets": before["remainingBaskets"],
            "state": before["state"],
            "stateFirst": after["state"],
            "helps": helps(before),
            "keepsShipDate": before["shipDateForPlanning"] > settings["planningDate"],
            "shortOf": names.reference(before, after)["shortOf"],
        })
    gained = sorted(comparison.gained,
                    key=lambda pair: (0 if pair[0]["dueGroup"] in _DUE_NOW else 1, pair[0]["position"]))
    result = {
        "orderIds": chosen,
        "planningDate": settings["planningDate"],
        "priorityRule": settings["priorityRule"],
        "shelfLifeDays": settings["shelfLifeDays"],
        "lastDayTooSoon": rules.last_day_too_soon(settings),
        "first": first,
    }
    result.update(figures(comparison))
    result["otherChanged"] = len(comparison.other)
    result["readyBefore"] = _ready(base_run)
    result["readyAfter"] = _ready(first_run)
    result["gained"] = _list(gained, limit, names.reference)
    result["lost"] = _list(comparison.lost, limit, names.reference)
    return result

