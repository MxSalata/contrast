"""How many packs of an expected shipment are enough: its effect at every whole quantity of one part.

The conditional effect of a shipment (effects.effect) assumes the shipment is received in full. Here the lines of one
part are received as N units, for every N from 0 to the shipment's units of that part, and the shipment's other lines
in full. Each N is the same calculation as the conditional effect: the whole allocation run again with the shipment's
hypothetical lots, compared order by order with the plan as it stands. The last quantity is the shipment in full, so
its figures are the conditional effect's own.

A sweep runs the allocation once for each quantity up to the units of the part that the full receipt actually gives
out. Above that number every quantity gives the same orders ready as the full receipt: the hypothetical lot is taken
after every other lot of its part, so each order that takes from it in the full run still finds what it takes, and an
order short in the full run is no less short with fewer units. Those quantities take the full receipt's figures.

The effect is conditional, as the effect's own: it holds only after a verified receipt with an expiry date that suits
every order. Nothing is stored and no plan changes.
"""

import collections

from . import allocate, effects, model, receipts, rules

# The most orders each list of the answer at one quantity names; the rest are counted.
LIST_LIMIT_MAX = 50
_DUE_NOW = ("overdue", "today")
_SWEEP_KEYS = ["partId", "shipmentId"]
_AT_KEYS = ("partId", "quantity", "shipmentId")
_AT_OPTIONAL = ("listLimit",)
# The figures of one quantity, in the API's order: gained, lost and net, never one without the others.
FIGURES = ("ordersGained", "gainedDueNow", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets")


class PacksRequestError(ValueError):
    """The request is malformed, or names a part the shipment does not carry; the text begins with the field's name."""


def _parse(text):
    try:
        request = model.parse(text)
    except model.InputNotJSON as error:
        raise PacksRequestError("request is " + str(error)) from None
    except TypeError:
        raise PacksRequestError("request must be JSON text") from None
    if not isinstance(request, dict):
        raise PacksRequestError("request must be a JSON object")
    return request


def _non_empty_string(request, key):
    value = request[key]
    if not isinstance(value, str) or not value:
        raise PacksRequestError(key + " must be a non-empty string")
    return value


def _whole_number(value):
    """The int of a JSON number token written as a whole number with no fraction or exponent, else None."""
    if (not isinstance(value, model.JSONNumber) or not isinstance(value.value, int)
            or "e" in value.text.lower() or "." in value.text):
        return None
    return value.value


def read_request(text):
    """The checked request of a sweep, {"shipmentId", "partId"}, both non-empty strings and nothing else.

    Raises PacksRequestError, its text beginning with the field's name, otherwise.
    """
    request = _parse(text)
    if sorted(request) != _SWEEP_KEYS:
        raise PacksRequestError("request must hold exactly the keys shipmentId and partId")
    return {"shipmentId": _non_empty_string(request, "shipmentId"), "partId": _non_empty_string(request, "partId")}


def read_at_request(text):
    """The checked request of one quantity, {"shipmentId", "partId", "quantity", "listLimit"}.

    quantity is a whole number of 0 or more (whether it is within the shipment is judged against the input), and
    listLimit, optional, a whole number from 0 to 50 (50 when it is left out). Raises PacksRequestError, its text
    beginning with the field's name, otherwise.
    """
    request = _parse(text)
    keys = set(request)
    if not set(_AT_KEYS) <= keys or not keys <= set(_AT_KEYS + _AT_OPTIONAL):
        raise PacksRequestError("request must hold exactly the keys shipmentId, partId and quantity,"
                                " and may hold listLimit")
    checked = {"shipmentId": _non_empty_string(request, "shipmentId"), "partId": _non_empty_string(request, "partId")}
    quantity = _whole_number(request["quantity"])
    if quantity is None or quantity < 0:
        raise PacksRequestError("quantity must be an integer of 0 or more")
    checked["quantity"] = quantity
    checked["listLimit"] = LIST_LIMIT_MAX
    if "listLimit" in request:
        limit = _whole_number(request["listLimit"])
        if limit is None or not 0 <= limit <= LIST_LIMIT_MAX:
            raise PacksRequestError("listLimit must be an integer from 0 to " + str(LIST_LIMIT_MAX))
        checked["listLimit"] = limit
    return checked


def full_units(document, shipment_id, part_id):
    """The shipment's units of the part, its lines of the part summed.

    Raises ShipmentNotFound or EffectRequestError of the effects module for a shipment that is not on its way, and
    PacksRequestError when the shipment carries none of the part.
    """
    effects.check_shipment(document, shipment_id)
    units = effects.shipment_units(document, shipment_id)
    if part_id not in units:
        raise PacksRequestError("partId names a part the shipment does not carry")
    return units[part_id]


def run_at(reading, shipment_id, part_id, quantity):
    """The allocation with the shipment received, its part received as quantity units and its other lines in full."""
    made = effects.hypothetical_lots(reading.document, shipment_id, {part_id: quantity})
    return allocate.allocation_without_turns(reading, hypothetical_lots=made)


def figures(comparison):
    """The seven figures of a Comparison: orders gained and of them due now, lost, net, and their baskets."""
    counts = effects.counts(comparison)
    out = {key: counts[key] for key in FIGURES if key in counts}
    out["gainedDueNow"] = sum(1 for before, _ in comparison.gained if before["dueGroup"] in _DUE_NOW)
    return {key: out[key] for key in FIGURES}


def _steps(per_quantity):
    """The figures of each quantity as runs of quantities with the same figures: [{"from", "to", <figures>}], in quantity order."""
    steps = []
    for quantity, values in enumerate(per_quantity):
        if steps and all(steps[-1][key] == values[key] for key in FIGURES):
            steps[-1]["to"] = quantity
        else:
            steps.append(dict({"from": quantity, "to": quantity}, **values))
    return steps


def _every_from(flags):
    """The smallest index from which every flag to the end is true; None when the last is false."""
    if not flags or not flags[-1]:
        return None
    index = len(flags) - 1
    while index > 0 and flags[index - 1]:
        index -= 1
    return index


def _each_alone(reading, base_run, part_id, picked_id, picked_comparison):
    """The orders each shipment of the part on its way would make ready and short alone, each order counted once.

    One conditional effect per undelivered shipment that carries the part, the picked one included. Returns
    {"shipments", "ordersGained", "ordersGainedSum", "ordersLost", "ordersLostSum"}: the orders made ready by at
    least one of them alone, counted once, and the sum of their counts, which counts an order once per shipment;
    the same for the orders made short.
    """
    gained, lost = set(), set()
    gained_sum = lost_sum = shipments = 0
    for record in rules.inbound_records(reading.document):
        if not any(line["partId"] == part_id for line in record["lines"]):
            continue
        shipments += 1
        if record["shipmentId"] == picked_id:
            comparison = picked_comparison
        else:
            made = effects.hypothetical_lots(reading.document, record["shipmentId"])
            run = allocate.allocation_without_turns(reading, hypothetical_lots=made)
            comparison = effects.compare(base_run, run)
        gained.update(before["orderId"] for before, _ in comparison.gained)
        lost.update(before["orderId"] for before, _ in comparison.lost)
        gained_sum += len(comparison.gained)
        lost_sum += len(comparison.lost)
    return {"shipments": shipments, "ordersGained": len(gained), "ordersGainedSum": gained_sum,
            "ordersLost": len(lost), "ordersLostSum": lost_sum}


def sweep(reading, base_run, shipment_id, part_id):
    """The effect of the shipment at every whole quantity of the part, from 0 to the shipment's units of it.

    reading: the model's reading of a clean input; base_run: the Allocation of that reading. Returns
    {"shipmentId", "partId", "partName", "fullQuantity", "otherLines", "label", "labelText", "computedTo", "steps",
    "firstLoss", "lossAtEveryQuantityFrom", "orders", "eachAlone"}:
    otherLines are the shipment's other parts, received in full, [{"partId", "partName", "quantity"}]; computedTo
    the highest quantity the allocation ran for (every quantity above it takes the full receipt's figures); steps
    the quantities as runs with the same seven figures (gained, of them due now, lost, net, and their baskets), each
    {"from", "to", ...}; firstLoss the smallest quantity at which a ready order becomes short (None when none does),
    and lossAtEveryQuantityFrom the smallest from which every larger quantity makes one short (None when the full
    receipt makes none short); orders, in queue order, each order that some quantity makes ready, {"orderId",
    "position", "customerName", "fewest", "readyFrom"}: the fewest units that make it ready, and the smallest number
    from which every larger quantity does (None when the full receipt does not); eachAlone the orders counted once
    over the part's shipments on their way (_each_alone). Names are the input's catalogue's, None when it has none.
    Raises as full_units() does.
    """
    full = full_units(reading.document, shipment_id, part_id)
    full_run = run_at(reading, shipment_id, part_id, full)
    lot_id = rules.hypothetical_lot_id(shipment_id, part_id)
    given_out = sum(pick["quantity"] for record in full_run.orders for pick in record["picks"]
                    if pick["lotId"] == lot_id)
    full_comparison = effects.compare(base_run, full_run)
    per_quantity, ready_at = [], collections.defaultdict(list)
    for quantity in range(0, given_out + 1):
        run = full_run if quantity == full else run_at(reading, shipment_id, part_id, quantity)
        comparison = effects.compare(base_run, run)
        per_quantity.append(figures(comparison))
        for before, _ in comparison.gained:
            ready_at[before["orderId"]].append(quantity)
    full_figures = figures(full_comparison)
    per_quantity.extend(dict(full_figures) for _ in range(given_out + 1, full + 1))
    full_gained = {before["orderId"] for before, _ in full_comparison.gained}
    names = receipts.Names(reading)
    orders = []
    for record in base_run.orders:
        quantities = ready_at.get(record["orderId"])
        if not quantities:
            continue
        ready_from = None
        if record["orderId"] in full_gained:
            flags = [False] * (given_out + 1)
            for quantity in quantities:
                flags[quantity] = True
            ready_from = _every_from(flags)
        orders.append({"orderId": record["orderId"], "position": record["position"],
                       "customerName": names.customer(record["orderId"]), "fewest": quantities[0],
                       "readyFrom": ready_from})
    losing = [values["ordersLost"] > 0 for values in per_quantity]
    other_lines = [{"partId": other, "partName": names.part(other), "quantity": units}
                   for other, units in effects.shipment_units(reading.document, shipment_id).items()
                   if other != part_id]
    return {
        "shipmentId": shipment_id,
        "partId": part_id,
        "partName": names.part(part_id),
        "fullQuantity": full,
        "otherLines": other_lines,
        "label": effects.LABEL,
        "labelText": effects.EFFECT_LABEL,
        "computedTo": given_out,
        "steps": _steps(per_quantity),
        "firstLoss": losing.index(True) if any(losing) else None,
        "lossAtEveryQuantityFrom": _every_from(losing),
        "orders": orders,
        "eachAlone": _each_alone(reading, base_run, part_id, shipment_id, full_comparison),
    }


def _takers(lost_before, lost_after, gained, limit, reference):
    """For each part the lost order is short of: the orders the receipt makes ready that come before it and take it.

    Each entry is {"partId", "takenBy": {"total", "orders", "more"}}, the orders nearest the lost one first, each
    {"orderId", "position", "customerName"}.
    """
    out = []
    for blocker in lost_after["blockers"]:
        part_id = blocker["partId"]
        takers = [(before, after) for before, after in gained
                  if before["position"] < lost_before["position"]
                  and any(pick["partId"] == part_id for pick in after["picks"])]
        takers.sort(key=lambda pair: -pair[0]["position"])
        out.append({"partId": part_id, "takenBy": {
            "total": len(takers),
            "orders": [reference(before) for before, _ in takers[:limit]],
            "more": max(len(takers) - limit, 0)}})
    return out


def at(reading, base_run, checked):
    """The effect of the shipment at one quantity of the part, with the orders it makes ready and short.

    checked: the request as read_at_request() gives it. Returns {"shipmentId", "partId", "quantity", "fullQuantity",
    "label", "labelText", <the seven figures>, "lostByPart", "gained", "lost"}: lostByPart as the receipt preview's,
    with part names; gained the orders made ready (due now first, then by queue position) and lost those made short
    (by queue position), each list {"total", "orders", "more"} cut at listLimit, each order as the receipt preview
    names it; each lost order also has, per part it is short of, what it needs of the part ("needed"), what is left of
    it at its turn ("availableAtTurn") and what it misses ("shortfall"), the blocker of the run with the units received,
    and "takenBy" (_takers), the orders this quantity makes ready earlier in the queue that take that part. Raises as full_units() does, and PacksRequestError for a
    quantity above the shipment's units of the part.
    """
    shipment_id, part_id, quantity = checked["shipmentId"], checked["partId"], checked["quantity"]
    full = full_units(reading.document, shipment_id, part_id)
    if quantity > full:
        raise PacksRequestError("quantity must be at most " + str(full) + ", the shipment's units of the part")
    comparison = effects.compare(base_run, run_at(reading, shipment_id, part_id, quantity))
    names = receipts.Names(reading)
    limit = checked["listLimit"]
    gained = sorted(comparison.gained,
                    key=lambda pair: (0 if pair[0]["dueGroup"] in _DUE_NOW else 1, pair[0]["position"]))

    def taker(before):
        return {"orderId": before["orderId"], "position": before["position"],
                "customerName": names.customer(before["orderId"])}

    lost_orders = []
    for before, after in comparison.lost[:limit]:
        entry = names.reference(before, after)
        takers = _takers(before, after, comparison.gained, limit, taker)
        # shortOf, the takers and the blockers are all in the order of the run's blockers.
        for item, short, blocker in zip(takers, entry["shortOf"], after["blockers"]):
            short.update(needed=blocker["needed"], availableAtTurn=blocker["availableAtTurn"],
                         shortfall=blocker["shortfall"])
            short["takenBy"] = item["takenBy"]
        lost_orders.append(entry)
    result = {"shipmentId": shipment_id, "partId": part_id, "quantity": quantity, "fullQuantity": full,
              "label": effects.LABEL, "labelText": effects.EFFECT_LABEL}
    result.update(figures(comparison))
    result["lostByPart"] = [dict(entry, partName=names.part(entry["partId"]))
                            for entry in effects.lost_by_part(effects.lost_records(comparison))]
    result["gained"] = {"total": len(gained), "orders": [names.reference(before, after) for before, after
                                                         in gained[:limit]],
                        "more": max(len(gained) - limit, 0)}
    result["lost"] = {"total": len(comparison.lost), "orders": lost_orders,
                      "more": max(len(comparison.lost) - limit, 0)}
    return result
