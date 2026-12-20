"""The conditional effect of one expected shipment.

The whole allocation runs a second time on the same input with one
hypothetical lot per part of the shipment (its lines of one part summed), and
the two runs are compared order by order. An order that was short or had no
lasting stock and is ready in the second run is gained; one that was ready and
is not any more is lost. The effect is conditional: it holds only after a
verified receipt with an expiry date, and an expected shipment is never stock.
effect() takes one shipment; effect_together() takes several received
together, the lots of every one of them added to one second run.
"""

import collections

from . import allocate, lots, model, rules

LABEL = "conditional"
EFFECT_LABEL = "Conditional: after a verified receipt with an expiry date. Expected shipments are not stock."

_NOT_READY = ("short", "no_lasting_stock")
_DUE_GROUP_KEYS = (("overdue", "overdue"), ("today", "today"), ("next_7_days", "next7Days"), ("later", "later"))
_COUNTS = ("ordersGained", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets",
           "stateChangedOther")


class EffectRequestError(ValueError):
    """The request of an effect is malformed, or names a shipment that is not on its way; the text says which."""


class ShipmentNotFound(LookupError):
    """The shipment the request names is not in the input at all."""


def read_request(text):
    """The checked shipment id of an effect request {"shipmentId": "..."}.

    Raises EffectRequestError, its message beginning with the field's name,
    when the text is not JSON, holds a key twice, or is not an object with
    exactly that one key holding a non-empty string.
    """
    try:
        request = model.parse(text)
    except model.InputNotJSON as error:
        raise EffectRequestError("request is " + str(error)) from None
    except TypeError:
        raise EffectRequestError("request must be JSON text") from None
    if not isinstance(request, dict):
        raise EffectRequestError("request must be a JSON object")
    if sorted(request) != ["shipmentId"]:
        raise EffectRequestError("request must hold exactly one key, shipmentId")
    shipment_id = request["shipmentId"]
    if not isinstance(shipment_id, str) or not shipment_id:
        raise EffectRequestError("shipmentId must be a non-empty string")
    return shipment_id


def check_shipment(document, shipment_id):
    """Return when the shipment is undelivered and not received; raise otherwise.

    ShipmentNotFound when no inbound shipment and no delivery of the input has
    the id. EffectRequestError when it is known but not on its way: received
    when a receipt of the input names it, else delivered.
    """
    known = {shipment["shipmentId"] for shipment in document["inbound"]}
    known.update(delivery["shipmentId"] for delivery in document["deliveries"])
    if shipment_id not in known:
        raise ShipmentNotFound("shipment " + shipment_id + " is not in the input")
    if any(record["shipmentId"] == shipment_id for record in rules.inbound_records(document)):
        return
    if shipment_id in rules.received_shipments(document):
        raise EffectRequestError("shipmentId names a received shipment")
    raise EffectRequestError("shipmentId names a delivered shipment")


def _shipment(document, shipment_id):
    """The undelivered shipment's record; KeyError when it is not an undelivered shipment of the input."""
    for record in rules.inbound_records(document):
        if record["shipmentId"] == shipment_id:
            return record
    raise KeyError(shipment_id)


def shipment_units(document, shipment_id):
    """{partId: units} of the undelivered shipment, its lines of one part summed; KeyError when it is not one."""
    totals = collections.Counter()
    for line in _shipment(document, shipment_id)["lines"]:
        totals[line["partId"]] += line["quantity"]
    return {part_id: totals[part_id] for part_id in sorted(totals)}


def hypothetical_lots(document, shipment_id, received=None):
    """One hypothetical lot per part of the shipment, its lines of that part summed, by lot id.

    received: {partId: units} for the parts received in another quantity than the shipment's own, each from 0 to
    the shipment's units; a part received as 0 units makes no lot. None receives the whole shipment.
    """
    totals = dict(shipment_units(document, shipment_id))
    totals.update(received or {})
    made = [lots.hypothetical_lot(shipment_id, part_id, totals[part_id]) for part_id in sorted(totals)
            if totals[part_id] > 0]
    return sorted(made, key=lambda lot: lot["lotId"])



def _lot_list(made):
    return [{"lotId": lot["lotId"], "partId": lot["partId"], "quantity": lot["quantity"]} for lot in made]


def _by_due_group(records):
    counts = collections.Counter(record["dueGroup"] for record in records)
    return {key: counts[group] for group, key in _DUE_GROUP_KEYS}


def lost_by_part(lost):
    """What the lost orders become short of: one entry per part that blocks at least one of them.

    Each entry is {"partId", "orders", "baskets"}: the lost orders that part
    blocks in the second run and their remaining baskets. An order blocked by
    two parts counts under each, so the entries can add up to more than the
    orders lost. Sorted by orders, most first, then by part id. Part ids only:
    the names belong to whoever shows them.
    """
    orders, baskets = collections.Counter(), collections.Counter()
    for record in lost:
        for part_id in set(record["blockingParts"]):
            orders[part_id] += 1
            baskets[part_id] += record["remainingBaskets"]
    ranked = sorted(orders, key=lambda part_id: (-orders[part_id], part_id))
    return [{"partId": part_id, "orders": orders[part_id], "baskets": baskets[part_id]} for part_id in ranked]


Comparison = collections.namedtuple("Comparison", ["gained", "lost", "other"])
Comparison.__doc__ = """Two runs of the allocation compared order by order, each list in the first run's queue order.

gained: (before, after) for each order that was short or had no lasting stock
and is ready in the second run. lost: (before, after) for each order that was
ready and is short or has no lasting stock in the second run. other: (before,
after) for each order that was not ready in either run and changed between
short and no lasting stock. A released order is in none of them.
"""


def compare(base_run, after_run):
    """The Comparison of two runs of the allocation over the same open orders.

    base_run: the Allocation of the plan as it stands; after_run: the Allocation
    of the same input with lots added. Every order of base_run is looked up in
    after_run by its id.
    """
    gained, lost, other = [], [], []
    for before in base_run.orders:
        after = after_run.by_order[before["orderId"]]
        if before["state"] in _NOT_READY and after["state"] == "ready":
            gained.append((before, after))
        elif before["state"] == "ready" and after["state"] in _NOT_READY:
            lost.append((before, after))
        elif before["state"] in _NOT_READY and after["state"] in _NOT_READY and before["state"] != after["state"]:
            other.append((before, after))
    return Comparison(gained, lost, other)


def lost_records(comparison):
    """Each lost order with its due group, its remaining baskets and the part ids of its blockers in the second run."""
    return [{"orderId": before["orderId"], "dueGroup": before["dueGroup"],
             "remainingBaskets": before["remainingBaskets"],
             "blockingParts": [blocker["partId"] for blocker in after["blockers"]]}
            for before, after in comparison.lost]


def counts(comparison):
    """The counts of a Comparison: orders and baskets gained and lost, the nets, and the splits by due group."""
    gained = [before for before, _ in comparison.gained]
    lost = [before for before, _ in comparison.lost]
    baskets_gained = sum(record["remainingBaskets"] for record in gained)
    baskets_lost = sum(record["remainingBaskets"] for record in lost)
    return {
        "ordersGained": len(gained),
        "basketsGained": baskets_gained,
        "ordersLost": len(lost),
        "basketsLost": baskets_lost,
        "netOrders": len(gained) - len(lost),
        "netBaskets": baskets_gained - baskets_lost,
        "gainedByDueGroup": _by_due_group(gained),
        "lostByDueGroup": _by_due_group(lost),
    }


def effect(reading, base_run, shipment_id):
    """The conditional effect of one undelivered shipment.

    reading: the model's reading of a clean input; base_run: the Allocation of
    that reading with no hypothetical lot. Returns {"shipmentId", "label",
    "labelText", "hypotheticalLots", "computed", "ordersGained", "basketsGained",
    "ordersLost", "basketsLost", "netOrders", "netBaskets", "stateChangedOther",
    "gainedByDueGroup", "lostByDueGroup", "lostByPart", "gained", "lost"}: gained
    and lost by queue position, each lost order with the part ids of its
    blockers in the second run, in their primary-blocker order; lostByPart
    counts the lost orders under each of those parts (an empty list when no
    order is lost). KeyError for a shipment that is not an undelivered shipment
    of the input.
    """
    made = hypothetical_lots(reading.document, shipment_id)
    comparison = compare(base_run, allocate.allocation(reading, hypothetical_lots=made))
    return _result({"shipmentId": shipment_id}, made, comparison)


def effect_together(reading, base_run, shipment_ids):
    """The conditional effect of several undelivered shipments received together.

    The allocation runs a second time with the hypothetical lots of every
    shipment at once, one lot per part of each shipment (lot ids name the
    shipment, so two shipments of one part make two lots). The lots are put in
    lot id order before the allocation, so the order in which the shipments are
    named never reaches it. The order of their receipt changes no order's state
    either: a hypothetical lot has no expiry and joins its part after every lot
    with a known one (the reference, which keeps the order named, holds this
    for both orders). Returns effect()'s fields with "shipmentIds"
    (as given) in place of "shipmentId". ValueError when the list is empty or
    names a shipment twice; KeyError for a shipment that is not an undelivered
    shipment of the input.
    """
    shipment_ids = list(shipment_ids)
    if not shipment_ids or len(set(shipment_ids)) != len(shipment_ids):
        raise ValueError("shipment_ids must name at least one shipment, each once: " + repr(shipment_ids))
    made = sorted((lot for shipment_id in shipment_ids for lot in hypothetical_lots(reading.document, shipment_id)),
                  key=lambda lot: lot["lotId"])
    comparison = compare(base_run, allocate.allocation(reading, hypothetical_lots=made))
    return _result({"shipmentIds": shipment_ids}, made, comparison)


def _result(head, made, comparison):
    """An effect's fields after its head (the shipment id, or the ids): the lots, the lists and the counts."""
    lost = lost_records(comparison)
    result = dict(head)
    result.update({
        "label": LABEL,
        "labelText": EFFECT_LABEL,
        "hypotheticalLots": _lot_list(made),
        "computed": True,
        "stateChangedOther": len(comparison.other),
        "lostByPart": lost_by_part(lost),
        "gained": [{"orderId": before["orderId"], "dueGroup": before["dueGroup"],
                    "remainingBaskets": before["remainingBaskets"]} for before, _ in comparison.gained],
        "lost": lost,
    })
    result.update(counts(comparison))
    return result


def effect_fact(result):
    """The fields of an effect fact: the effect without its lists of gained and lost orders."""
    return {key: value for key, value in result.items() if key not in ("gained", "lost")}


def uncomputed_fact(document, shipment_id):
    """The fields of an effect fact for a shipment whose effect was not computed.

    Every count and split is null, and so are the hypothetical lots and the
    lost orders by part: nothing was run with them, so the fact names none. The key stays, so a computed and
    an uncomputed fact have the same fields. KeyError for a shipment that is not
    an undelivered shipment of the input.
    """
    _shipment(document, shipment_id)
    fact = {
        "shipmentId": shipment_id,
        "label": LABEL,
        "labelText": EFFECT_LABEL,
        "hypotheticalLots": None,
        "computed": False,
        "gainedByDueGroup": None,
        "lostByDueGroup": None,
        "lostByPart": None,
    }
    for key in _COUNTS:
        fact[key] = None
    return fact
