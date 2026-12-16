"""Evidence bundles, and the figures the plan document does not hold.

A bundle is every fact the screen and the question buttons may cite about one
decision, each with a fact id "<type>:<key>". Every figure in it is
read from the reading, the allocation and the rules' own functions, never
computed a second way. A bundle holds no timestamp, plan id, revision or
person, and its bundleHash is the digest of the bundle without that field, so
one input and one request give the same bytes every time.

The figures are the board's: each lot's band and free quantity, the lots per
band, and the supplier and inbound records, all from one input document.
"""

from datetime import date as _date

from . import ENGINE_VERSION, allocate, canonical, effects, lots, model, rules

BUNDLE_SCHEMA = "contrast-evidence/1"
EFFECT_LIMIT = 12
OPTIONS = (("ask_dock", "A"), ("chase_supplier", "B"), ("hold_review", "C"))
SECTION_KEYS = ("effects", "inbound", "lines", "lots", "options", "order", "parts", "rules", "shortage", "suppliers")
SHORTAGE_SECTION_ORDER = ("shortage", "parts", "lots", "order", "inbound", "suppliers", "options", "effects", "rules")
# The order the evidence panel shows the sections of an order's bundle in: the order, its baskets, each
# ingredient at its turn, the lots, the shipments on the way and what each would change, the suppliers' records.
ORDER_SECTION_ORDER = ("order", "lines", "parts", "lots", "inbound", "effects", "suppliers", "rules")
# The same for a part's bundle.
PART_SECTION_ORDER = ("parts", "lots", "inbound", "effects", "suppliers", "rules")

_KINDS = ("order", "part", "shortage_decision")
_REQUEST_KEYS = ("context", "effects", "kind", "subjectId")
_CONTEXT_KEYS = ("episodeId", "episodeState")
_EFFECT_KEYS = ("basketsGained", "basketsLost", "computed", "gained", "gainedByDueGroup", "hypotheticalLots", "label",
               "labelText", "lost", "lostByDueGroup", "lostByPart", "netBaskets", "netOrders", "ordersGained",
               "ordersLost", "shipmentId", "stateChangedOther")
# The keys of an effect cached before effects said what their lost orders become short of.
_EFFECT_KEYS_WITHOUT_LOST_BY_PART = tuple(key for key in _EFFECT_KEYS if key != "lostByPart")
_EFFECT_COUNTS = ("basketsGained", "basketsLost", "netBaskets", "netOrders", "ordersGained", "ordersLost",
                  "stateChangedOther")
_BLOCKED_DUE_GROUPS = ("overdue", "today", "next_7_days")
# The due groups of an order due now, as the board counts them.
_DUE_NOW_GROUPS = ("overdue", "today")
_ORDER_FIELDS = ("orderId", "placedDate", "committedShipDate", "dueGroup", "position", "state",
                 "shipDateForPlanning", "boundary", "remainingBaskets", "primaryBlocker")


class BundleRequestError(ValueError):
    """The request of a bundle is malformed; the message names the field."""


class SubjectNotFound(LookupError):
    """The bundle's subject is not in the input, or is not what the kind needs."""


# The request.

def _plain(value, path):
    """value with every JSON number turned into its int; a number with a fraction or an exponent is refused."""
    if isinstance(value, model.JSONNumber):
        if not isinstance(value.value, int) or "e" in value.text.lower() or "." in value.text:
            raise BundleRequestError(path + " must be a whole number")
        return value.value
    if isinstance(value, dict):
        return {key: _plain(item, path + "." + key) for key, item in value.items()}
    if isinstance(value, list):
        return [_plain(item, path + "[" + str(index) + "]") for index, item in enumerate(value)]
    return value


def _keys(value, keys, path):
    if not isinstance(value, dict):
        raise BundleRequestError(path + " must be an object")
    missing = [key for key in keys if key not in value]
    if missing:
        raise BundleRequestError(path + " lacks " + ", ".join(missing))
    extra = sorted(key for key in value if key not in keys)
    if extra:
        raise BundleRequestError(path + " has unknown keys " + ", ".join(extra))


def _whole(value):
    return isinstance(value, int) and not isinstance(value, bool)


def _check_lost_orders(lost, path):
    """BundleRequestError unless each lost order holds the blocking parts and baskets its parts are counted from."""
    for index, record in enumerate(lost):
        where = path + ".lost[" + str(index) + "]"
        if not isinstance(record, dict):
            raise BundleRequestError(where + " must be an object")
        blocking = record.get("blockingParts")
        if not isinstance(blocking, list) or not all(isinstance(part, str) and part for part in blocking):
            raise BundleRequestError(where + ".blockingParts must be an array of non-empty strings")
        if not _whole(record.get("remainingBaskets")):
            raise BundleRequestError(where + ".remainingBaskets must be a whole number")


def _check_effect(entry, path):
    """Check one given effect, and fill in its lostByPart when it has none.

    lostByPart is the one key a given effect may lack: an effect cached before
    effects carried it has every other key, so its lostByPart is derived from
    its own lost list exactly as a computed effect's is. A given lostByPart is
    checked as it stands.
    """
    derive = isinstance(entry, dict) and "lostByPart" not in entry
    _keys(entry, _EFFECT_KEYS_WITHOUT_LOST_BY_PART if derive else _EFFECT_KEYS, path)
    if not isinstance(entry["shipmentId"], str) or not entry["shipmentId"]:
        raise BundleRequestError(path + ".shipmentId must be a non-empty string")
    if entry["computed"] is not True:
        raise BundleRequestError(path + ".computed must be true")
    for key in _EFFECT_COUNTS:
        if not _whole(entry[key]):
            raise BundleRequestError(path + "." + key + " must be a whole number")
    for key in ("gainedByDueGroup", "lostByDueGroup"):
        if not isinstance(entry[key], dict) or not all(_whole(count) for count in entry[key].values()):
            raise BundleRequestError(path + "." + key + " must be an object of whole numbers")
    for key in ("hypotheticalLots", "gained", "lost"):
        if not isinstance(entry[key], list):
            raise BundleRequestError(path + "." + key + " must be an array")
    if derive:
        _check_lost_orders(entry["lost"], path)
        entry["lostByPart"] = effects.lost_by_part(entry["lost"])
    if not isinstance(entry["lostByPart"], list):
        raise BundleRequestError(path + ".lostByPart must be an array")
    for index, part in enumerate(entry["lostByPart"]):
        where = path + ".lostByPart[" + str(index) + "]"
        _keys(part, ("baskets", "orders", "partId"), where)
        if not isinstance(part["partId"], str) or not part["partId"]:
            raise BundleRequestError(where + ".partId must be a non-empty string")
        if not _whole(part["orders"]) or not _whole(part["baskets"]):
            raise BundleRequestError(where + " must hold whole numbers of orders and baskets")


def read_request(text):
    """The checked request of a bundle: {"kind", "subjectId", "context", "effects"}, numbers as int.

    Raises BundleRequestError, naming the field, when the text is not JSON,
    holds a key twice, or breaks the request's shape. A given effect without
    lostByPart comes back with it, derived from the effect's own lost list.
    """
    try:
        request = model.parse(text)
    except model.InputNotJSON as error:
        raise BundleRequestError("the request is " + str(error)) from None
    except TypeError:
        raise BundleRequestError("the request must be JSON text") from None
    _keys(request, _REQUEST_KEYS, "request")
    kind = request["kind"]
    if kind not in _KINDS:
        raise BundleRequestError("kind must be one of " + ", ".join(_KINDS))
    if not isinstance(request["subjectId"], str) or not request["subjectId"]:
        raise BundleRequestError("subjectId must be a non-empty string")
    context = request["context"]
    _keys(context, _CONTEXT_KEYS, "context")
    for key in _CONTEXT_KEYS:
        if context[key] is not None and not isinstance(context[key], str):
            raise BundleRequestError("context." + key + " must be a string or null")
    if kind == "shortage_decision" and not context["episodeId"]:
        raise BundleRequestError("context.episodeId must be a non-empty string")
    if not isinstance(request["effects"], list):
        raise BundleRequestError("effects must be an array")
    entries = _plain(request["effects"], "effects")
    seen = set()
    for index, entry in enumerate(entries):
        path = "effects[" + str(index) + "]"
        _check_effect(entry, path)
        if entry["shipmentId"] in seen:
            raise BundleRequestError(path + ".shipmentId is given twice")
        seen.add(entry["shipmentId"])
    return {"kind": kind, "subjectId": request["subjectId"], "context": dict(context), "effects": entries}


# Facts that bundles and figures share.

def lot_records(document):
    """Each stock lot's facts, by lot id.

    {"lotId", "partId", "lotKind", "quantity", "freeQuantity", "expiry", "band",
    "receiptId", "simulated"}: the supplied and receipt lots, quantity 0
    included, the free quantity after the reservations, and the stock band
    against the planning date.
    """
    settings = document["settings"]
    stock = rules.stock_lots(document)
    free = rules.free_quantities(stock, rules.reserved_by_lot(document))
    return [{
        "lotId": lot["lotId"],
        "partId": lot["partId"],
        "lotKind": lot["lotKind"],
        "quantity": lot["quantity"],
        "freeQuantity": free[lot["lotId"]],
        "expiry": lot["expiry"],
        "band": rules.band(lot, settings["planningDate"], settings["shelfLifeDays"],
                           rules.last_day_too_soon(settings)),
        "receiptId": lot["receiptId"],
        "simulated": lot["simulated"],
    } for lot in stock]


def _committed_date(shipment):
    """A sort key: the committed delivery date, a missing date after every date."""
    committed = shipment["committedDelivery"]
    return (1, "") if committed is None else (0, committed[:10])


def _part_shipments(document, part_ids):
    return [shipment for shipment in rules.inbound_records(document)
            if any(line["partId"] in part_ids for line in shipment["lines"])]


def effect_set(document, part_ids):
    """The ids of the undelivered shipments with a line of any of part_ids, in the order effects are computed.

    Overdue shipments first, then by committed delivery date (a missing date
    after every date), then by shipment id.
    """
    shipments = _part_shipments(document, set(part_ids))
    ordered = sorted(shipments, key=lambda shipment: (not shipment["overdue"], _committed_date(shipment),
                                                      shipment["shipmentId"]))
    return [shipment["shipmentId"] for shipment in ordered]


def _part_quantity(shipment, part_id):
    return sum(line["quantity"] for line in shipment["lines"] if line["partId"] == part_id)


def _eta_date(shipment):
    """A sort key: the expected arrival's date, a missing date after every date."""
    eta = shipment["eta"]
    return (1, "") if eta is None else (0, eta[:10])


def _gained_due_now(effect):
    """The orders due now (overdue or due today) that the effect makes ready."""
    return sum(effect["gainedByDueGroup"][group] for group in _DUE_NOW_GROUPS)


def _frees_due_now(shipments, effects):
    """The shipment to ask the dock about first, or None: one whose receipt harms no order.

    Of shipments, those whose effect in effects ({shipmentId: effect fields}) is
    computed, makes at least one order due now ready and makes no ready order
    short. Of those, the one that makes the most orders due now ready, then the
    one expected first (a missing date after every date), then the lowest id.
    """
    found = []
    for shipment in shipments:
        effect = effects.get(shipment["shipmentId"])
        if not effect or not effect["computed"] or effect["ordersLost"] != 0:
            continue
        gained = _gained_due_now(effect)
        if gained > 0:
            found.append((-gained, _eta_date(shipment), shipment["shipmentId"], shipment))
    return min(found, key=lambda entry: entry[:3])[3] if found else None


def options(document, part_id, effects=None):
    """The three options of a shortage of the part, in table order.

    Each {"optionId", "letter", "legal", "shipmentId", "rulesPick"}. effects is
    {shipmentId: effect fields} for the part's undelivered shipments, as the
    bundle's effect facts hold them; None when no effect is at hand.

    chase_supplier is legal when there is an undelivered shipment of the part.
    It names the overdue one with the most units of the part, then the lowest
    id; with none overdue, the one with the earliest committed delivery date,
    then the lowest id.

    ask_dock names the shipment whose receipt would make orders due now ready
    and no ready order short, by its computed effect: the one that makes the
    most orders due now ready, then the one expected first, then the lowest
    id. Only when there is none does it name the overdue shipment that
    chase_supplier names. It is legal when it names a shipment.

    hold_review is always legal. The rules' pick is the first legal option.
    """
    shipments = _part_shipments(document, {part_id})
    overdue = [shipment for shipment in shipments if shipment["overdue"]]
    chased = None
    if overdue:
        chased = min(overdue, key=lambda shipment: (-_part_quantity(shipment, part_id), shipment["shipmentId"]))
    elif shipments:
        chased = min(shipments, key=lambda shipment: (_committed_date(shipment), shipment["shipmentId"]))
    asked = _frees_due_now(shipments, effects or {})
    if asked is None and overdue:
        asked = chased
    named = {"ask_dock": asked, "chase_supplier": chased, "hold_review": None}
    legal = {"ask_dock": asked is not None, "chase_supplier": bool(shipments), "hold_review": True}
    pick = next(option_id for option_id, _ in OPTIONS if legal[option_id])
    out = []
    for option_id, letter in OPTIONS:
        shipment = named[option_id] if legal[option_id] else None
        out.append({"optionId": option_id, "letter": letter, "legal": legal[option_id],
                    "shipmentId": shipment["shipmentId"] if shipment else None, "rulesPick": option_id == pick})
    return out


# The shortage decision bundle.

def _name(catalogue, group, key):
    """The display name of key in the catalogue's group, or None when there is none."""
    if not catalogue or key is None:
        return None
    return (catalogue.get(group) or {}).get(key)


def _fact(fact_type, key, fields):
    fact = {"factId": fact_type + ":" + key, "type": fact_type}
    fact.update(fields)
    return fact


def _days_past(planning_date, value, past):
    if not past:
        return None
    return (_date.fromisoformat(planning_date) - _date.fromisoformat(value[:10])).days


def _shipment_fields(shipment, planning_date, catalogue):
    return {
        "shipmentId": shipment["shipmentId"],
        "supplierId": shipment["supplierId"],
        "name": _name(catalogue, "suppliers", shipment["supplierId"]),
        "status": shipment["status"],
        "shipDate": shipment["shipDate"],
        "eta": shipment["eta"],
        "requestedDelivery": shipment["requestedDelivery"],
        "committedDelivery": shipment["committedDelivery"],
        "lines": [dict(line) for line in shipment["lines"]],
        "pastCommitted": shipment["pastCommitted"],
        "pastEta": shipment["pastEta"],
        "overdue": shipment["overdue"],
        "daysPastCommitted": _days_past(planning_date, shipment["committedDelivery"], shipment["pastCommitted"]),
        "daysPastEta": _days_past(planning_date, shipment["eta"], shipment["pastEta"]),
        "received": False,
        "receiptId": None,
        "stock": False,
    }


def _supplier_facts(supplier_ids, document, catalogue):
    records = {record["supplierId"]: record for record in rules.supplier_records(document)["suppliers"]}
    facts = []
    for supplier_id in sorted(supplier_ids):
        record = records.get(supplier_id)
        for target, on_time in (("requested", "onTimeRequested"), ("committed", "onTimeCommitted")):
            facts.append(_fact("supplier", supplier_id + "/" + target, {
                "supplierId": supplier_id,
                "name": _name(catalogue, "suppliers", supplier_id),
                "target": target,
                "onTime": record[on_time] if record else 0,
                "delivered": record["delivered"] if record else 0,
                "firstDelivery": record["firstDelivery"] if record else None,
                "lastDelivery": record["lastDelivery"] if record else None,
                "convention": "on_or_before",
            }))
    return facts


def _lot_and_receipt_facts(document, part_id):
    records = {record["lotId"]: record for record in lot_records(document)}
    part_lots = [lot for lot in rules.stock_lots(document) if lot["partId"] == part_id]
    facts = [_fact("lot", lot["lotId"], records[lot["lotId"]]) for lot in lots.first_to_expire(part_lots)]
    receipts = sorted((receipt for receipt in document["receipts"]
                       if any(line["partId"] == part_id for line in receipt["lines"])),
                      key=lambda receipt: receipt["receiptId"])
    for receipt in receipts:
        facts.append(_fact("receipt", receipt["receiptId"], {
            "receiptId": receipt["receiptId"],
            "shipmentId": receipt["shipmentId"],
            "kind": receipt["kind"],
            "receivedOn": receipt["receivedOn"],
            "lines": [dict(line) for line in receipt["lines"]],
            "simulated": receipt["kind"] == "simulated",
        }))
    return facts


def _order_facts(plan, document, part_id, catalogue):
    open_orders = {order["orderId"]: order for order in rules.open_orders(document)}
    facts = []
    for order in sorted(plan["orders"], key=lambda order: order["position"]):
        if order["dueGroup"] not in _BLOCKED_DUE_GROUPS:
            continue
        blockers = [blocker for blocker in order["blockers"]
                    if blocker["partId"] == part_id and blocker["cause"] in rules.SHORTAGE_CAUSES]
        if not blockers:
            continue
        source = open_orders[order["orderId"]]
        fields = {field: order[field] for field in _ORDER_FIELDS}
        fields.update({
            "customerId": source["customerId"],
            "name": _name(catalogue, "customers", source["customerId"]),
            "status": source["status"],
            "requestedShipDate": source["requestedShipDate"],
            "needed": blockers[0]["needed"],
            "shortfall": blockers[0]["shortfall"],
            "cause": blockers[0]["cause"],
        })
        facts.append(_fact("order", order["orderId"], fields))
    return facts


def _effect_facts(reading, run, shipment_ids, given):
    """The effect facts of the set, and the effects this call computed, both in the set's order."""
    facts, computed = [], []
    for index, shipment_id in enumerate(shipment_ids):
        if index >= EFFECT_LIMIT:
            fields = effects.uncomputed_fact(reading.document, shipment_id)
        elif shipment_id in given:
            fields = effects.effect_fact(given[shipment_id])
        else:
            result = effects.effect(reading, run, shipment_id)
            computed.append(result)
            fields = effects.effect_fact(result)
        facts.append(_fact("effect", shipment_id, fields))
    return facts, computed


def _ids(facts):
    return [fact["factId"] for fact in facts]


def shortage_bundle(reading, request, run):
    """The shortage decision bundle of the request's part, and the effects it computed.

    reading: the model's reading of a clean input; request: read_request()'s
    checked request of kind shortage_decision; run: the Allocation of that
    reading. Returns {"bundle", "computedEffects"}. Raises SubjectNotFound when
    the part is not in the plan or is not short, and BundleRequestError when
    the request's effects name a shipment outside the bundle's effect set.
    """
    document = reading.document
    settings = document["settings"]
    planning_date = settings["planningDate"]
    catalogue = reading.catalogue
    part_id = request["subjectId"]
    context = request["context"]

    plan = allocate.plan_document(run)
    rows = [row for row in plan["parts"] if row["partId"] == part_id]
    if not rows:
        raise SubjectNotFound("part " + part_id + " is not in the input")
    row = rows[0]
    if not row["short"]:
        raise SubjectNotFound("part " + part_id + " is not short")

    shipment_ids = effect_set(document, [part_id])
    in_set = set(shipment_ids)
    given = {}
    for entry in request["effects"]:
        if entry["shipmentId"] not in in_set:
            raise BundleRequestError("effects names shipment " + entry["shipmentId"]
                                     + ", which is not an undelivered shipment of part " + part_id)
        given[entry["shipmentId"]] = entry

    # The effects come first: the option to ask the dock names its shipment by them.
    effect_facts, computed = _effect_facts(reading, run, shipment_ids, given)
    option_records = options(document, part_id, {fact["shipmentId"]: fact for fact in effect_facts})
    pick = next(option["optionId"] for option in option_records if option["rulesPick"])
    shortage = [_fact("shortage", context["episodeId"], {
        "episodeId": context["episodeId"],
        "partId": part_id,
        "episodeState": context["episodeState"],
        "ordersBlocked": row["ordersBlockedShortage"],
        "shortageByDueGroup": dict(row["shortageByDueGroup"]),
        "unitsShort": row["unitsShort"],
        "decisionDigest": row["decisionDigest"],
        "rulesPick": pick,
    })]
    part_fields = dict(row)
    part_fields["name"] = _name(catalogue, "parts", part_id)
    parts = [_fact("part", part_id, part_fields)]
    lot_facts = _lot_and_receipt_facts(document, part_id)
    order_facts = _order_facts(plan, document, part_id, catalogue)
    shipments = {shipment["shipmentId"]: shipment for shipment in rules.inbound_records(document)}
    inbound = [_fact("shipment", shipment_id, _shipment_fields(shipments[shipment_id], planning_date, catalogue))
               for shipment_id in shipment_ids]
    supplier_ids = {fact["supplierId"] for fact in inbound if fact["supplierId"] is not None}
    suppliers = _supplier_facts(supplier_ids, document, catalogue)
    option_facts = [_fact("option", option["optionId"], option) for option in option_records]
    rule_facts = [_fact("rule", name, {"name": name, "value": settings[name]})
                  for name in canonical.rule_names(settings)]

    sections = {key: [] for key in SECTION_KEYS}
    sections.update({
        "shortage": _ids(shortage), "parts": _ids(parts), "lots": _ids(lot_facts), "order": _ids(order_facts),
        "inbound": _ids(inbound), "suppliers": _ids(suppliers), "options": _ids(option_facts),
        "effects": _ids(effect_facts), "rules": _ids(rule_facts),
    })
    facts = shortage + parts + lot_facts + order_facts + inbound + suppliers + option_facts + effect_facts + rule_facts
    if len(set(_ids(facts))) != len(facts):
        raise ValueError("a fact id is given twice in the bundle of part " + part_id)

    bundle = {
        "bundleSchema": BUNDLE_SCHEMA,
        "kind": "shortage_decision",
        "subjectId": part_id,
        "planningDate": planning_date,
        "rulesHash": canonical.rules_hash(settings, ENGINE_VERSION),
        "engineVersion": ENGINE_VERSION,
        "facts": sorted(facts, key=lambda fact: fact["factId"]),
        "sections": sections,
    }
    bundle["bundleHash"] = canonical.digest(bundle)
    return {"bundle": bundle, "computedEffects": computed}


# What the order and part bundles share.

def _given_effects(request, shipment_ids, subject):
    """The request's effects by shipment id; BundleRequestError for one outside the bundle's effect set."""
    in_set = set(shipment_ids)
    given = {}
    for entry in request["effects"]:
        if entry["shipmentId"] not in in_set:
            raise BundleRequestError("effects names shipment " + entry["shipmentId"]
                                     + ", which is not an undelivered shipment the bundle of " + subject + " covers")
        given[entry["shipmentId"]] = entry
    return given


def _shipment_and_effect_facts(reading, run, shipment_ids, given):
    """The shipment, supplier and effect facts of an effect set, and the effects this call computed."""
    document = reading.document
    planning_date = document["settings"]["planningDate"]
    catalogue = reading.catalogue
    shipments = {shipment["shipmentId"]: shipment for shipment in rules.inbound_records(document)}
    inbound = [_fact("shipment", shipment_id, _shipment_fields(shipments[shipment_id], planning_date, catalogue))
               for shipment_id in shipment_ids]
    supplier_ids = {fact["supplierId"] for fact in inbound if fact["supplierId"] is not None}
    suppliers = _supplier_facts(supplier_ids, document, catalogue)
    effect_facts, computed = _effect_facts(reading, run, shipment_ids, given)
    return inbound, suppliers, effect_facts, computed


def _receipt_facts(document, part_ids):
    """The receipt facts of every receipt with a line of any of part_ids, by receipt id."""
    receipts = sorted((receipt for receipt in document["receipts"]
                       if any(line["partId"] in part_ids for line in receipt["lines"])),
                      key=lambda receipt: receipt["receiptId"])
    return [_fact("receipt", receipt["receiptId"], {
        "receiptId": receipt["receiptId"],
        "shipmentId": receipt["shipmentId"],
        "kind": receipt["kind"],
        "receivedOn": receipt["receivedOn"],
        "lines": [dict(line) for line in receipt["lines"]],
        "simulated": receipt["kind"] == "simulated",
    }) for receipt in receipts]


def _rule_facts(settings):
    return [_fact("rule", name, {"name": name, "value": settings[name]}) for name in canonical.rule_names(settings)]


def _assemble(kind, subject_id, settings, sections):
    """The bundle of the given sections, each a list of facts in display order, with its hash."""
    facts = [fact for name in sections for fact in sections[name]]
    if len(set(_ids(facts))) != len(facts):
        raise ValueError("a fact id is given twice in the " + kind + " bundle of " + subject_id)
    listed = {key: [] for key in SECTION_KEYS}
    for name, section in sections.items():
        listed[name] = _ids(section)
    bundle = {
        "bundleSchema": BUNDLE_SCHEMA,
        "kind": kind,
        "subjectId": subject_id,
        "planningDate": settings["planningDate"],
        "rulesHash": canonical.rules_hash(settings, ENGINE_VERSION),
        "engineVersion": ENGINE_VERSION,
        "facts": sorted(facts, key=lambda fact: fact["factId"]),
        "sections": listed,
    }
    bundle["bundleHash"] = canonical.digest(bundle)
    return bundle


def _pick_list(entries):
    return [{"partId": entry["partId"], "lotId": entry["lotId"], "quantity": entry["quantity"],
             "lotKind": entry["lotKind"]} for entry in entries]


# The order bundle.

def _would_pick(statuses, part_id, needed):
    """The lots first-to-expire would take at the order's turn for a part that is met: nothing is reserved."""
    out = []
    left = needed
    for entry in statuses:
        if left == 0:
            break
        if entry["status"] != "candidate":
            continue
        take = min(left, entry["freeQuantityAtTurn"])
        out.append({"partId": part_id, "lotId": entry["lot"]["lotId"], "quantity": take,
                    "lotKind": entry["lot"]["lotKind"]})
        left -= take
    return out


def _open_order_parts(run, order, plan_order):
    """The part facts of an open order, in display order, and each part's lots and skips behind them.

    Returns (part facts, {partId: (lots in first-to-expire order with a lot fact, {lotId: skip fact})}).
    """
    order_id = order["orderId"]
    turns = allocate.order_turn(run, order_id)
    blockers = {blocker["partId"]: blocker for blocker in order["blockers"]}
    parts, behind = {}, {}
    for part_id, needed in order["need"].items():
        turn = turns[part_id]
        statuses = allocate.lot_statuses_at_turn(run, order_id, part_id)
        blocker = blockers.get(part_id)
        picks = None
        would_pick = None
        if order["state"] == "ready":
            picks = _pick_list(pick for pick in plan_order["picks"] if pick["partId"] == part_id)
        elif blocker is None:
            would_pick = _would_pick(statuses, part_id, needed)
        parts[part_id] = {
            "partId": part_id,
            "needed": turn["needed"],
            "eligibleFreeAtStart": turn["eligible"],
            "takenByEarlierOrders": turn["eligible"] - turn["availableAtTurn"],
            "availableAtTurn": turn["availableAtTurn"],
            "shortfall": blocker["shortfall"] if blocker else 0,
            "cause": blocker["cause"] if blocker else None,
            "picks": picks,
            "wouldPick": would_pick,
        }
        taken = {entry["lotId"] for entry in (picks or would_pick or [])}
        skips = {}
        shown = []
        for entry in statuses:
            lot_id = entry["lot"]["lotId"]
            if entry["status"] != "candidate":
                skips[lot_id] = _fact("skip", order_id + "/" + lot_id, {
                    "orderId": order_id,
                    "lotId": lot_id,
                    "reason": entry["status"],
                    "freeQuantityAtStart": entry["freeQuantityAtStart"],
                    "freeQuantityAtTurn": entry["freeQuantityAtTurn"],
                })
            if lot_id in skips or lot_id in taken:
                shown.append(lot_id)
        behind[part_id] = (shown, skips)
    ordered = [blocker["partId"] for blocker in order["blockers"]]
    ordered += [part_id for part_id in sorted(parts) if part_id not in blockers]
    return [(part_id, parts[part_id]) for part_id in ordered], behind


def _released_order_parts(document, order_id):
    """The part facts of a released order, from its reservations, by part id, and the lots behind them."""
    stock = {lot["lotId"]: lot for lot in rules.stock_lots(document)}
    rows = {}
    for row in document["reservations"]:
        if row["orderId"] != order_id:
            continue
        lot = stock[row["lotId"]]
        rows.setdefault(lot["partId"], []).append(
            {"partId": lot["partId"], "lotId": lot["lotId"], "quantity": row["quantity"], "lotKind": lot["lotKind"]})
    parts, behind = [], {}
    for part_id in sorted(rows):
        rank = {lot["lotId"]: index for index, lot in
                enumerate(lots.first_to_expire([stock[entry["lotId"]] for entry in rows[part_id]]))}
        picks = sorted(rows[part_id], key=lambda entry: rank[entry["lotId"]])
        parts.append((part_id, {
            "partId": part_id,
            "needed": sum(entry["quantity"] for entry in picks),
            "eligibleFreeAtStart": None,
            "takenByEarlierOrders": None,
            "availableAtTurn": None,
            "shortfall": 0,
            "cause": None,
            "picks": picks,
            "wouldPick": None,
        }))
        shown = []
        for entry in picks:
            if entry["lotId"] not in shown:
                shown.append(entry["lotId"])
        behind[part_id] = (shown, {})
    return parts, behind


def _line_facts(document, source, catalogue):
    recipes = rules.recipes(document)
    lines = sorted(source["lines"], key=lambda line: (line["lineNumber"], line["lineId"]))
    return [_fact("line", line["lineId"], {
        "lineId": line["lineId"],
        "orderId": source["orderId"],
        "lineNumber": line["lineNumber"],
        "basketId": line["basketId"],
        "name": _name(catalogue, "baskets", line["basketId"]),
        "ordered": line["ordered"],
        "shipped": line["shipped"],
        "remaining": line["remaining"],
        "recipe": [{"partId": part_id, "perBasket": per_basket}
                   for part_id, per_basket in sorted(recipes.get(line["basketId"], {}).items())],
    }) for line in lines]


def order_bundle(reading, request, run):
    """The bundle of one open order, and the effects it computed.

    reading: the model's reading of a clean input; request: read_request()'s
    checked request of kind order; run: the Allocation of that reading. Every
    figure of a part is what the run saw at the order's turn. Returns
    {"bundle", "computedEffects"}. Raises SubjectNotFound when the order is not
    an open order of the input, and BundleRequestError when the request's
    effects name a shipment outside the bundle's effect set.
    """
    document = reading.document
    settings = document["settings"]
    catalogue = reading.catalogue
    order_id = request["subjectId"]
    if order_id not in run.by_order:
        raise SubjectNotFound("order " + order_id + " is not an open order of the input")
    order = run.by_order[order_id]
    plan = allocate.plan_document(run)
    plan_order = next(entry for entry in plan["orders"] if entry["orderId"] == order_id)

    blocker_parts = [blocker["partId"] for blocker in order["blockers"]]
    shipment_ids = effect_set(document, blocker_parts)
    given = _given_effects(request, shipment_ids, "order " + order_id)

    source = next(entry for entry in rules.open_orders(document) if entry["orderId"] == order_id)
    fields = {field: plan_order[field] for field in _ORDER_FIELDS}
    fields.update({
        "customerId": source["customerId"],
        "name": _name(catalogue, "customers", source["customerId"]),
        "status": source["status"],
        "requestedShipDate": source["requestedShipDate"],
    })
    order_facts = [_fact("order", order_id, fields)]
    line_facts = _line_facts(document, source, catalogue)

    if order["state"] == "released":
        part_items, behind = _released_order_parts(document, order_id)
    else:
        part_items, behind = _open_order_parts(run, order, plan_order)
    part_facts = []
    for part_id, part_fields in part_items:
        part_fields["name"] = _name(catalogue, "parts", part_id)
        part_facts.append(_fact("part", part_id, part_fields))

    records = {record["lotId"]: record for record in lot_records(document)}
    lot_facts = []
    for part_id, _ in part_items:
        shown, skips = behind[part_id]
        part_lots = [records[lot_id] for lot_id in shown]
        for lot in lots.first_to_expire(part_lots):
            lot_facts.append(_fact("lot", lot["lotId"], lot))
            if lot["lotId"] in skips:
                lot_facts.append(skips[lot["lotId"]])
    lot_facts += _receipt_facts(document, {part_id for part_id, _ in part_items})

    inbound, suppliers, effect_facts, computed = _shipment_and_effect_facts(reading, run, shipment_ids, given)
    bundle = _assemble("order", order_id, settings, {
        "order": order_facts, "lines": line_facts, "parts": part_facts, "lots": lot_facts, "inbound": inbound,
        "effects": effect_facts, "suppliers": suppliers, "rules": _rule_facts(settings),
    })
    return {"bundle": bundle, "computedEffects": computed}


# The part bundle.

def part_bundle(reading, request, run):
    """The bundle of one part, short or not, and the effects it computed.

    reading: the model's reading of a clean input; request: read_request()'s
    checked request of kind part; run: the Allocation of that reading.
    Returns {"bundle", "computedEffects"}. Raises SubjectNotFound when the
    part is not in the plan, and BundleRequestError when the request's effects
    name a shipment outside the bundle's effect set.
    """
    document = reading.document
    settings = document["settings"]
    part_id = request["subjectId"]
    plan = allocate.plan_document(run)
    rows = [row for row in plan["parts"] if row["partId"] == part_id]
    if not rows:
        raise SubjectNotFound("part " + part_id + " is not in the input")
    shipment_ids = effect_set(document, [part_id])
    given = _given_effects(request, shipment_ids, "part " + part_id)

    part_fields = dict(rows[0])
    part_fields["name"] = _name(reading.catalogue, "parts", part_id)
    inbound, suppliers, effect_facts, computed = _shipment_and_effect_facts(reading, run, shipment_ids, given)
    bundle = _assemble("part", part_id, settings, {
        "parts": [_fact("part", part_id, part_fields)], "lots": _lot_and_receipt_facts(document, part_id),
        "inbound": inbound, "effects": effect_facts, "suppliers": suppliers, "rules": _rule_facts(settings),
    })
    return {"bundle": bundle, "computedEffects": computed}


# The figures.

def run_out(run):
    """Where each short part's usable stock runs out in the queue, by part id.

    run: an Allocation made with no hypothetical lot. Each entry is {"partId",
    "runOutPosition", "runOutOrderId", "usableUnits"}: the queue position and
    id of the last order of the plan whose picks hold the part (both None when
    no order picks it), and the part's free units at the start in lots that
    are not expired and have an expiry date. Released orders hold
    reservations, not picks, so they never set the position.
    """
    plan = allocate.plan_document(run)
    document = run.document
    planning_date = run.settings["planningDate"]
    stock = rules.stock_lots(document)
    reserved = rules.reserved_by_lot(document)
    out = []
    for row in plan["parts"]:
        if not row["short"]:
            continue
        part_id = row["partId"]
        takers = [order for order in plan["orders"] if any(pick["partId"] == part_id for pick in order["picks"])]
        last = max(takers, key=lambda order: order["position"]) if takers else None
        part_lots = [lot for lot in stock if lot["partId"] == part_id]
        out.append({
            "partId": part_id,
            "runOutPosition": last["position"] if last else None,
            "runOutOrderId": last["orderId"] if last else None,
            "usableUnits": rules.usable_free(part_lots, rules.free_quantities(part_lots, reserved), planning_date),
        })
    return out


def figures(reading):
    """The board's figures that the plan document does not hold, for a reading that passed the rules' check.

    {"planningDate", "engineVersion", "rulesHash", "inputsHash", "stockWindow",
    "lots", "lotsByBand", "suppliers", "inbound"}: inputsHash and rulesHash are
    the plan's for the same input, so a caller can show that figures and plan
    came from one input.
    """
    document = reading.document
    settings = document["settings"]
    planning_date = settings["planningDate"]
    shelf_life_days = settings["shelfLifeDays"]
    exclusive = rules.last_day_too_soon(settings)
    bands = rules.lots_by_band(rules.stock_lots(document), planning_date, shelf_life_days, exclusive)
    return {
        "planningDate": planning_date,
        "engineVersion": ENGINE_VERSION,
        "rulesHash": canonical.rules_hash(settings, ENGINE_VERSION),
        "inputsHash": canonical.inputs_hash(document),
        "stockWindow": rules.stock_window(planning_date, shelf_life_days, exclusive),
        "lots": lot_records(document),
        "lotsByBand": {"expired": len(bands["expired"]), "insideWindow": len(bands["inside_window"]),
                       "eligible": len(bands["eligible"]), "noExpiry": len(bands["no_expiry"])},
        "suppliers": rules.supplier_records(document),
        "inbound": rules.inbound_records(document),
    }
