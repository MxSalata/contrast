"""Contrast's planning engine: rows in, a document out.

The package uses the standard library only. It reads no file, network, clock,
environment or random source, and keeps no state between calls. Importing it
only defines names.

Every entry point but version() takes JSON text and returns the envelope,
{"ok": true, "result": ...} or {"ok": false, "error": ...}, as canonical
JSON text, and never raises.
"""

from . import canonical, model

ENGINE_VERSION = "1.0.0"


def version():
    """Return ENGINE_VERSION as a plain string, with no envelope."""
    return ENGINE_VERSION


def _failure(code, message, errors=None):
    error = {"code": code, "message": message}
    if errors is not None:
        error["errors"] = errors
    return {"ok": False, "error": error}


def _data_error(errors):
    count = str(len(errors))
    return _failure("data_error", "The input breaks " + count + " rule(s) of the data.", errors)


def _answer(work, *args):
    """Run work and return its envelope as canonical JSON text; any exception is server_error."""
    try:
        return canonical.canonical_text(work(*args))
    except Exception as error:
        return _server_error(error)


_LAST_RESORT = '{"error":{"code":"server_error","message":"server_error"},"ok":false}'


def _server_error(error):
    """The server_error envelope for error; this function cannot raise."""
    try:
        message = type(error).__name__
        if isinstance(error, (model.InputNotJSON, model.SchemaError)):
            detail = str(error).encode("ascii", "backslashreplace").decode("ascii")
            message = message + ": " + detail
        return canonical.canonical_text(_failure("server_error", message))
    except Exception:
        return _LAST_RESORT


def _plan(input):
    reading = model.read(input)
    if reading.errors:
        return _data_error(reading.errors)
    from .allocate import RulesDataError, plan
    try:
        result = plan(reading)
    except RulesDataError as error:
        return _data_error(error.errors)
    return {"ok": True, "result": result}


def plan_json(input):
    """The plan document for the input document, in the envelope."""
    return _answer(_plan, input)


def _bundle(input, request):
    from . import evidence
    try:
        checked = evidence.read_request(request)
    except evidence.BundleRequestError as error:
        return _failure("bad_request", str(error))
    makers = {"order": evidence.order_bundle, "part": evidence.part_bundle,
              "shortage_decision": evidence.shortage_bundle}
    reading = model.read(input)
    if reading.errors:
        return _data_error(reading.errors)
    from .allocate import RulesDataError, allocation
    try:
        run = allocation(reading)
    except RulesDataError as error:
        return _data_error(error.errors)
    try:
        result = makers[checked["kind"]](reading, checked, run)
    except evidence.SubjectNotFound as error:
        return _failure("not_found", str(error))
    except evidence.BundleRequestError as error:
        return _failure("bad_request", str(error))
    return {"ok": True, "result": result}


def bundle_json(input, request):
    """The evidence bundle the request asks for, and the effects it computed, in the envelope."""
    return _answer(_bundle, input, request)


def _effect(input, request):
    from . import effects
    try:
        shipment_id = effects.read_request(request)
    except effects.EffectRequestError as error:
        return _failure("bad_request", str(error))
    reading = model.read(input)
    if reading.errors:
        return _data_error(reading.errors)
    from .allocate import RulesDataError, allocation
    try:
        run = allocation(reading)
    except RulesDataError as error:
        return _data_error(error.errors)
    try:
        effects.check_shipment(reading.document, shipment_id)
    except effects.ShipmentNotFound as error:
        return _failure("not_found", str(error))
    except effects.EffectRequestError as error:
        return _failure("bad_request", str(error))
    return {"ok": True, "result": effects.effect(reading, run, shipment_id)}


def effect_json(input, request):
    """The conditional effect of one undelivered shipment on the plan, in the envelope.

    request is {"shipmentId": "..."}. The whole allocation runs again with one
    hypothetical lot per part of the shipment, and the orders gained and lost
    are counted against the plan. The request is checked before the input is
    read; a delivered or received shipment is a bad_request.
    """
    return _answer(_effect, input, request)


def _receipt_preview(input, request):
    from . import effects, receipts
    try:
        checked = receipts.read_request(request)
    except receipts.ReceiptRequestError as error:
        return _failure("bad_request", str(error))
    reading = model.read(input)
    if reading.errors:
        return _data_error(reading.errors)
    from .allocate import RulesDataError, allocation
    try:
        run = allocation(reading)
    except RulesDataError as error:
        return _data_error(error.errors)
    try:
        result = receipts.preview(reading, run, checked)
    except effects.ShipmentNotFound as error:
        return _failure("not_found", str(error))
    except effects.EffectRequestError as error:
        return _failure("bad_request", str(error))
    except receipts.ReceiptLinesError as error:
        return _failure("data_error", "The receipt's lines do not match the shipment.", error.errors)
    except RulesDataError as error:
        return _data_error(error.errors)
    return {"ok": True, "result": result}


def receipt_preview_json(input, request):
    """What recording a dock receipt would change, without recording it, in the envelope.

    request is {"receiptId", "shipmentId", "receivedOn", "lines": [{"partId",
    "quantity", "expiryDate"}], "listLimit"}: receiptId is the id the record
    would give the receipt, and listLimit (0 to 50, 50 when left out) the most
    orders each list names. The allocation runs again with each line as a real
    receipt lot "<receiptId>.<partId>" holding the quantity and the expiry date
    entered, and the two runs are compared order by order. The result is
    {"shipment", "lines", "change"} in the shapes of the API's receipt preview;
    the caller adds the rest of that answer. The request is checked before the
    input is read; a shipment that is not in the input is not_found, one that
    is delivered or received a bad_request, and lines that do not match the
    shipment a data_error naming every fault.
    """
    return _answer(_receipt_preview, input, request)


def _packs(input, request, reader, work):
    from . import effects, packs
    try:
        checked = reader(request)
    except packs.PacksRequestError as error:
        return _failure("bad_request", str(error))
    reading = model.read(input)
    if reading.errors:
        return _data_error(reading.errors)
    from .allocate import RulesDataError, allocation
    try:
        run = allocation(reading)
        result = work(reading, run, checked)
    except RulesDataError as error:
        return _data_error(error.errors)
    except effects.ShipmentNotFound as error:
        return _failure("not_found", str(error))
    except (effects.EffectRequestError, packs.PacksRequestError) as error:
        return _failure("bad_request", str(error))
    return {"ok": True, "result": result}


def _sweep(reading, run, checked):
    from . import packs
    return packs.sweep(reading, run, checked["shipmentId"], checked["partId"])


def packs_json(input, request):
    """The effect of one undelivered shipment at every whole quantity of one of its parts, in the envelope.

    request is {"shipmentId", "partId"}. For every quantity of the part from 0 to the shipment's units of it, the
    shipment's other lines received in full, the allocation runs again with the shipment's hypothetical lots and the
    orders gained and lost are counted against the plan, as the conditional effect counts them. The request is
    checked before the input is read; a shipment that is not in the input is not_found, one that is delivered or
    received, or that carries none of the part, a bad_request.
    """
    from . import packs
    return _answer(_packs, input, request, packs.read_request, _sweep)


def packs_at_json(input, request):
    """The effect of one undelivered shipment at one quantity of one of its parts, with the orders, in the envelope.

    request is {"shipmentId", "partId", "quantity", "listLimit"}, listLimit optional (50 when left out): the orders
    made ready and short at that quantity, each short one with the orders earlier in the queue that the receipt
    makes ready and that take what it is short of. A quantity above the shipment's units of the part is a
    bad_request; the other refusals are packs_json's.
    """
    from . import packs
    return _answer(_packs, input, request, packs.read_at_request, packs.at)


def _figures(input):
    reading = model.read(input)
    if reading.errors:
        return _data_error(reading.errors)
    from . import evidence, rules
    errors = rules.check(reading)
    if errors:
        return _data_error(errors)
    from .allocate import RulesDataError, allocation
    try:
        run = allocation(reading)
    except RulesDataError as error:
        return _data_error(error.errors)
    result = evidence.figures(reading)
    result["runOut"] = evidence.run_out(run)
    result["nextLots"] = _first_lots(reading.document)
    return {"ok": True, "result": result}


def figures_json(input):
    """The board's figures that the plan does not hold, in the envelope.

    The lots and their bands, the suppliers, the inbound shipments, where each
    short part runs out in the queue, and nextLots: for every part of the input,
    {"lotId", "expiry"} of the lot next_lots_json names first for one unit on the
    planning date under the input's reading of the shelf life's last day, or null
    where no lot of it may ship. All from the one input document.
    """
    return _answer(_figures, input)


# The next lot to expire: which lots of a part would serve a quantity now.

_NEXT_LOTS_KEYS = ["partId", "quantity", "shipDate"]


class _NextLotsRequestError(ValueError):
    """The next-lot request is malformed; the text begins with the field's name."""


def _calendar_date(text):
    """Whether text is a real calendar date written YYYY-MM-DD."""
    if len(text) != 10 or text[4] != "-" or text[7] != "-":
        return False
    digits = text[:4] + text[5:7] + text[8:]
    if not (digits.isascii() and digits.isdigit()):
        return False
    from datetime import date
    try:
        date(int(text[:4]), int(text[5:7]), int(text[8:]))
    except ValueError:
        return False
    return True


def _next_lots_request(text):
    """The checked request: {"partId", "quantity" (an int of 1 or more), "shipDate" (a date or None)}.

    Raises _NextLotsRequestError when the text is not JSON, holds a key twice,
    is not an object with exactly the keys partId, quantity and shipDate, or
    breaks a field's rule.
    """
    try:
        request = model.parse(text)
    except model.InputNotJSON as error:
        raise _NextLotsRequestError("request is " + str(error)) from None
    except TypeError:
        raise _NextLotsRequestError("request must be JSON text") from None
    if not isinstance(request, dict):
        raise _NextLotsRequestError("request must be a JSON object")
    if sorted(request) != _NEXT_LOTS_KEYS:
        raise _NextLotsRequestError("request must hold exactly the keys partId, quantity and shipDate")
    part_id = request["partId"]
    if not isinstance(part_id, str) or not part_id:
        raise _NextLotsRequestError("partId must be a non-empty string")
    quantity = request["quantity"]
    if (not isinstance(quantity, model.JSONNumber) or not isinstance(quantity.value, int)
            or isinstance(quantity.value, bool) or "e" in quantity.text.lower() or "." in quantity.text
            or quantity.value < 1):
        raise _NextLotsRequestError("quantity must be an integer of 1 or more")
    ship_date = request["shipDate"]
    if ship_date is not None and not (isinstance(ship_date, str) and _calendar_date(ship_date)):
        raise _NextLotsRequestError("shipDate must be null or a calendar date written YYYY-MM-DD")
    return {"partId": part_id, "quantity": quantity.value, "shipDate": ship_date}


def _next_lots(input, request):
    try:
        checked = _next_lots_request(request)
    except _NextLotsRequestError as error:
        return _failure("bad_request", str(error))
    reading = model.read(input)
    if reading.errors:
        return _data_error(reading.errors)
    from . import rules
    errors = rules.check(reading)
    if errors:
        return _data_error(errors)
    document = reading.document
    part_id = checked["partId"]
    if part_id not in rules.part_ids(document):
        return _failure("not_found", "part " + part_id + " is not in the input")
    return {"ok": True, "result": _next_lots_of(document, part_id, checked["quantity"], checked["shipDate"])}


def _next_lots_of(document, part_id, quantity, ship_date):
    """The next-lot result for quantity units of part_id shipped on ship_date (None: the planning date), from a read
    and checked document: the request's part, quantity, planning date, ship date for planning and boundary, then
    lots.next_lots on the free quantities at the start, under the document's reading of the shelf life's last day."""
    from . import lots, rules
    settings = document["settings"]
    planning_date = settings["planningDate"]
    ship_date = rules.ship_date_for_planning(ship_date or planning_date, planning_date)
    boundary = rules.boundary(ship_date, settings["shelfLifeDays"])
    part_lots = [lot for lot in rules.stock_lots(document) if lot["partId"] == part_id]
    free = rules.free_quantities(part_lots, rules.reserved_by_lot(document))
    result = {"partId": part_id, "quantity": quantity, "planningDate": planning_date,
              "shipDateForPlanning": ship_date, "boundary": boundary}
    result.update(lots.next_lots(part_lots, boundary, planning_date, free, quantity,
                                 rules.last_day_too_soon(settings)))
    return result


def _first_lots(document):
    """For every part of a read and checked document, the lot next_lots_json names first for one unit on the planning
    date, {"lotId", "expiry"}, or None where no lot of the part may ship. The plan stores them, so the board can name
    the next lot of an ingredient without computing it."""
    from . import rules
    out = {}
    for part_id in rules.part_ids(document):
        lot = _next_lots_of(document, part_id, 1, None)["lot"]
        out[part_id] = None if lot is None else {"lotId": lot["lotId"], "expiry": lot["expiry"]}
    return out


def next_lots_json(input, request):
    """Which lots of a part would serve a quantity now, the next to expire first, in the envelope.

    request is {"partId", "quantity", "shipDate"}: shipDate null plans for the
    planning date, and a date before it is raised to it. The answer works on
    the free quantities at the start, never on what the queue leaves, so no
    lot is ever passed over as taken by earlier orders. The request is
    checked before the input is read.
    """
    return _answer(_next_lots, input, request)


# The release check: which orders of a selection the plan lets us pack now, with their picks.

_SELECTION_DUE_NOW = "due_now"
# The due groups the selection due_now takes: committed before the planning date, or on it.
_DUE_NOW_GROUPS = ("overdue", "today")
# An explicit selection names 1 to this many orders: every open order of the largest workspace.
_ORDER_IDS_MAX = 504
_ORDER_ID_MAX_LENGTH = 200


class _ReleaseRequestError(ValueError):
    """The release check's request is malformed; the text says how."""


def _release_request(text):
    """The checked request: ("due_now", None) or (None, [order ids as given]).

    Raises _ReleaseRequestError when the text is not JSON, holds a key twice,
    is not an object, or does not hold exactly one of the two selections in
    its allowed form.
    """
    try:
        request = model.parse(text)
    except model.InputNotJSON as error:
        raise _ReleaseRequestError("The request is " + str(error) + ".") from None
    except TypeError:
        raise _ReleaseRequestError("The request must be JSON text.") from None
    if not isinstance(request, dict):
        raise _ReleaseRequestError("The request must be a JSON object.")
    keys = sorted(request)
    if keys == ["selection"]:
        if not isinstance(request["selection"], str) or request["selection"] != _SELECTION_DUE_NOW:
            raise _ReleaseRequestError("selection must be the string due_now.")
        return _SELECTION_DUE_NOW, None
    if keys != ["orderIds"]:
        raise _ReleaseRequestError("The request must hold exactly one of selection or orderIds.")
    order_ids = request["orderIds"]
    if not isinstance(order_ids, list):
        raise _ReleaseRequestError("orderIds must be an array.")
    if not order_ids or len(order_ids) > _ORDER_IDS_MAX:
        raise _ReleaseRequestError("orderIds must hold 1 to " + str(_ORDER_IDS_MAX) + " order ids.")
    given = set()
    for index, order_id in enumerate(order_ids):
        if not isinstance(order_id, str) or not 1 <= len(order_id) <= _ORDER_ID_MAX_LENGTH:
            raise _ReleaseRequestError("orderIds[" + str(index) + "] must be a string of 1 to "
                                       + str(_ORDER_ID_MAX_LENGTH) + " characters.")
        if order_id in given:
            raise _ReleaseRequestError("orderIds[" + str(index) + "] names an order already given.")
        given.add(order_id)
    return None, list(order_ids)


def _primary_blocker(order):
    """The order's blocker for its primary blocker part, the first of its blockers; None when it has none."""
    if order["primaryBlocker"] is None:
        return None
    first = order["blockers"][0] if order["blockers"] else None
    if first is None or first["partId"] != order["primaryBlocker"]:
        from .allocate import InvariantError
        raise InvariantError("order " + order["orderId"] + ": the primary blocker is not its first blocker")
    return dict(first)


def _left_out(order):
    """An order of the selection that is not packed now: where it is in the queue, its state and its blocker."""
    return {"orderId": order["orderId"], "position": order["position"], "state": order["state"],
            "primaryBlocker": order["primaryBlocker"], "blocker": _primary_blocker(order)}


def _accepted(order):
    return {"orderId": order["orderId"], "position": order["position"],
            "remainingBaskets": order["remainingBaskets"], "picks": [dict(pick) for pick in order["picks"]]}


def _release_digest(rules_hash, accepted):
    """The digest of what would be released: the rules, the accepted orders and their picks, each sorted."""
    if not accepted:
        return None
    picks = [{"orderId": item["orderId"], "partId": pick["partId"], "lotId": pick["lotId"], "quantity": pick["quantity"]}
             for item in accepted for pick in item["picks"]]
    picks.sort(key=lambda pick: (pick["orderId"], pick["partId"], pick["lotId"], pick["quantity"]))
    return canonical.digest({"rulesHash": rules_hash, "orderIds": sorted(item["orderId"] for item in accepted),
                             "picks": picks})


def _release_totals(accepted):
    lots = set()
    units = 0
    for item in accepted:
        for pick in item["picks"]:
            units += pick["quantity"]
            lots.add(pick["lotId"])
    return {"orders": len(accepted), "baskets": sum(item["remainingBaskets"] for item in accepted),
            "units": units, "lots": len(lots)}


def _resolve_due_now(orders):
    """(selected, accepted, excluded) of the selection due_now: the open orders not released that are due by today."""
    selection = [order for order in orders
                 if order["state"] != "released" and order["dueGroup"] in _DUE_NOW_GROUPS]
    accepted = [_accepted(order) for order in selection if order["state"] == "ready"]
    excluded = [_left_out(order) for order in selection if order["state"] != "ready"]
    return len(selection), accepted, excluded


def _resolve_order_ids(order_ids, document, orders):
    """(selected, accepted, refused) of an explicit list of order ids, each judged against the plan."""
    in_input = set(row["orderId"] for row in document["orders"])
    planned = {order["orderId"]: order for order in orders}
    accepted, refused = [], []
    for order_id in order_ids:
        order = planned.get(order_id)
        if order_id not in in_input:
            refused.append({"orderId": order_id, "reason": "unknown"})
        elif order is None:
            refused.append({"orderId": order_id, "reason": "not_open"})
        elif order["state"] == "released":
            refused.append({"orderId": order_id, "reason": "already_released", "releaseId": order["releaseId"]})
        elif order["state"] != "ready":
            item = _left_out(order)
            item["reason"] = "not_ready"
            refused.append(item)
        else:
            accepted.append(_accepted(order))
    accepted.sort(key=lambda item: item["position"])
    refused.sort(key=lambda item: item["orderId"])
    return len(order_ids), accepted, refused


def _release_check(input, request):
    try:
        selection, order_ids = _release_request(request)
    except _ReleaseRequestError as error:
        return _failure("bad_request", str(error))
    reading = model.read(input)
    if reading.errors:
        return _data_error(reading.errors)
    from .allocate import RulesDataError, plan
    try:
        planned = plan(reading)
    except RulesDataError as error:
        return _data_error(error.errors)
    orders = planned["orders"]
    if selection == _SELECTION_DUE_NOW:
        selected, accepted, excluded = _resolve_due_now(orders)
        refused = []
    else:
        selected, accepted, refused = _resolve_order_ids(order_ids, reading.document, orders)
        excluded = []
    return {"ok": True, "result": {
        "releaseDigest": _release_digest(planned["rulesHash"], accepted),
        "rulesHash": planned["rulesHash"],
        "planDigest": planned["planDigest"],
        "selection": selection,
        "selected": selected,
        "accepted": accepted,
        "excluded": excluded,
        "refused": refused,
        "totals": _release_totals(accepted),
    }}


def release_check_json(input, request):
    """The orders of a selection that can be released on the current plan, with their picks, in the envelope.

    request is {"selection": "due_now"} (every open order not yet released that
    is overdue or due today) or {"orderIds": [...]} (1 to 504 ids, none twice).
    The whole plan is run on the input; each accepted order carries its picks
    from that plan, and releaseDigest covers exactly the accepted orders and
    their picks, so an approval can check that nothing moved since the preview.
    The request is checked before the input is read.
    """
    return _answer(_release_check, input, request)


# What if an order went first: a look at the plan with chosen orders ahead of every other order.

def _order_first(input, request):
    from . import first
    try:
        checked = first.read_request(request)
    except first.FirstRequestError as error:
        return _failure("bad_request", str(error))
    reading = model.read(input)
    if reading.errors:
        return _data_error(reading.errors)
    from .allocate import RulesDataError, allocation_without_turns
    try:
        run = allocation_without_turns(reading)
        result = first.look(reading, run, checked)
    except RulesDataError as error:
        return _data_error(error.errors)
    except first.OrderNotFound as error:
        return _failure("not_found", str(error))
    except first.FirstRequestError as error:
        return _failure("bad_request", str(error))
    return {"ok": True, "result": result}


def order_first_json(input, request):
    """What putting chosen orders first in the queue would change, against the plan, in the envelope.

    request is {"orderIds", "listLimit"}, listLimit optional (50 when left out): 1 to 504 open order ids, none
    twice and none released, put ahead of every other order, overdue ones included. Each keeps its ship date for the
    shelf-life check. The answer names each chosen order as it is and as it would be, the orders gained and lost
    with gained, lost and net counted together, and the ready orders of both runs. Nothing is recorded and no plan
    changes. The request is checked before the input is read; an order that is not in the input is not_found, one
    that is not open or is released a bad_request.
    """
    return _answer(_order_first, input, request)
