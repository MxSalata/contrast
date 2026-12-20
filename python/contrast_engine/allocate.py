"""The allocation: one pass over the open orders in queue order, and the plan document.

plan() is what plan_json answers with. allocation() is the calculation itself,
kept apart from the document so that the conditional effect of an expected
shipment is the same calculation with hypothetical lots added, and so that the
order evidence can read what the run saw at each order's turn.

The rules are checked first. A breach of the data stops the calculation with
RulesDataError, which carries every breach found: no plan and no partial result.
"""

import collections
import copy

from . import ENGINE_VERSION, canonical, lots, rules


class RulesDataError(Exception):
    """The rules found the input's data broken, so there is no plan.

    errors: every breach found, as data error items {"code", "table", "id",
    "field", "value"}, sorted as the model sorts its own errors.
    """

    def __init__(self, errors):
        self.errors = [dict(item) for item in errors]
        super().__init__(str(len(self.errors)) + " breach(es) of the data found by the rules")


class InvariantError(Exception):
    """A plan failed one of the checks every plan must pass before it is answered."""


class Allocation:
    """What one run of the allocation computed and saw.

    document: the normalised input document the run read.
    settings: its settings.
    lots: every lot the run could take, by lot id: the supplied lots, the
        receipt lots and any hypothetical lots.
    free_at_start: the free quantity of each of those lots at the start, by lot id.
    pool_after: what was left of each lot after the last order, by lot id.
    orders: one record per open order, in queue order: the fields of an order of
        the plan document ("orderId", "position", "dueGroup", "state",
        "committedShipDate", "placedDate", "shipDateForPlanning", "boundary",
        "remainingBaskets", "picks", "blockers", "primaryBlocker", "releaseId"),
        with "lotKind" on each pick, plus "status" (the order's product status)
        and "need" ({partId: units}, by part id; {} for a released order).
    by_order: the same records by order id.
    hypothetical: the ids of the hypothetical lots of the run, ascending.
    boundary_exclusive: whether the run made the boundary day itself ineligible,
        as the input's setting of the last day says (rules.last_day_too_soon).
    notices: the notices of the input, as the plan document lists them.
    turns: what the run saw at each order's turn; read it through order_turn().
    """

    __slots__ = ("document", "settings", "lots", "free_at_start", "pool_after", "orders", "by_order",
                 "hypothetical", "boundary_exclusive", "notices", "turns")

    def __init__(self, **values):
        for name in self.__slots__:
            setattr(self, name, values[name])


def plan(reading):
    """The plan document for a clean reading of the input.

    reading: what the model's read() returned, with no errors. Its setting of
        the last day decides whether a lot expiring on an order's boundary day
        may serve it.
    Raises RulesDataError when the rules find a breach of the data, and
    InvariantError when the plan fails a check of its own.
    """
    return plan_document(allocation(reading))


def _run_lots(document, hypothetical_lots):
    """The lots of a run by lot id, and the hypothetical ones checked and copied."""
    by_id = {}
    for lot in rules.stock_lots(document):
        by_id[lot["lotId"]] = lot
    hypothetical = []
    for lot in hypothetical_lots:
        lot = dict(lot)
        if lot.get("lotKind") != "hypothetical":
            raise ValueError("not a hypothetical lot: " + str(lot.get("lotId")))
        if lot["lotId"] in by_id:
            raise ValueError("lot id given twice: " + lot["lotId"])
        by_id[lot["lotId"]] = lot
        hypothetical.append(lot)
    return {lot_id: by_id[lot_id] for lot_id in sorted(by_id)}, hypothetical


def allocation(reading, *, hypothetical_lots=()):
    """Check the rules, then allocate: one pass over the open orders in queue order.

    reading: what the model's read() returned, with no errors.
    hypothetical_lots: lots made by lots.hypothetical_lot() for the lines of one or
        more expected shipments. Each joins its part's lots after every lot with a
        known expiry; none is stock.
    The setting of the last day is read here, once, for the whole run.
    Returns an Allocation. Raises RulesDataError when the rules find a breach.
    """
    return _allocation(reading, hypothetical_lots, True)


def allocation_without_turns(reading, *, hypothetical_lots=()):
    """allocation() with no record of what each turn saw: its turns are empty.

    A part's usable and eligible quantities are worked out only for a blocker,
    which needs them for its cause; the orders, their states, picks and
    blockers, and what is left of each lot, are the same as allocation()'s. A
    sweep over many runs that reads only the orders calls this.
    """
    return _allocation(reading, hypothetical_lots, False)


def allocation_with_first(reading, first):
    """allocation_without_turns() with the orders of first ahead of every other order in the queue.

    first: a set of open order ids. Each keeps its ship date, so its shelf-life boundary is the one the plan gives
    it; only the order in which the orders take stock changes, and positions are counted in that queue.
    """
    return _allocation(reading, (), False, frozenset(first))


def _allocation(reading, hypothetical_lots, record_turns, first=frozenset()):
    errors = rules.check(reading)
    if errors:
        raise RulesDataError(errors)
    document = reading.document
    settings = document["settings"]
    planning_date = settings["planningDate"]
    shelf_life_days = settings["shelfLifeDays"]
    boundary_exclusive = rules.last_day_too_soon(settings)

    run_lots, hypothetical = _run_lots(document, hypothetical_lots)
    free_at_start = rules.free_quantities(
        [lot for lot in run_lots.values() if lot["lotKind"] != "hypothetical"], rules.reserved_by_lot(document))
    for lot in hypothetical:
        free_at_start[lot["lotId"]] = lot["quantity"]
    free_at_start = {lot_id: free_at_start[lot_id] for lot_id in sorted(free_at_start)}

    lots_of_part = collections.defaultdict(list)
    for lot in lots.first_to_expire(run_lots.values()):
        lots_of_part[lot["partId"]].append(lot)

    recipes = rules.recipes(document)
    releases = rules.releases_by_order(document)
    pool = dict(free_at_start)
    records = []
    turns = {}

    for position, order in enumerate(rules.queue(rules.open_orders(document), settings["priorityRule"], first),
                                     start=1):
        committed = order["committedShipDate"]
        ship_date = rules.ship_date_for_planning(committed, planning_date)
        order_boundary = rules.boundary(ship_date, shelf_life_days)
        record = {
            "orderId": order["orderId"],
            "position": position,
            "dueGroup": rules.due_group(committed, planning_date),
            "state": None,
            "committedShipDate": committed,
            "placedDate": order["placedDate"],
            "shipDateForPlanning": ship_date,
            "boundary": order_boundary,
            "remainingBaskets": order["remainingBaskets"],
            "picks": [],
            "blockers": [],
            "primaryBlocker": None,
            "releaseId": releases.get(order["orderId"]),
            "status": order["status"],
            "need": {},
        }
        records.append(record)
        turn = {}
        if record_turns:
            turns[order["orderId"]] = turn
        if record["releaseId"] is not None:
            # A released order is covered already: it takes nothing and keeps its place.
            record["state"] = "released"
            continue

        record["need"] = rules.need(order, recipes)
        picks = []
        blockers = []
        for part_id, needed in record["need"].items():
            part_lots = lots_of_part.get(part_id, [])
            if record_turns:
                turn[part_id] = {
                    "needed": needed,
                    "usable": rules.usable_free(part_lots, free_at_start, planning_date),
                    "eligible": rules.eligible_free(part_lots, free_at_start, order_boundary, boundary_exclusive),
                    "availableAtTurn": 0,
                    "pool": {lot["lotId"]: pool[lot["lotId"]]
                             for lot in sorted(part_lots, key=lambda lot: lot["lotId"])},
                }
            candidates = [entry for entry in lots.examine(part_lots, order_boundary, planning_date, pool,
                                                          boundary_exclusive)
                          if entry["reason"] is None]
            available = sum(entry["free"] for entry in candidates)
            if record_turns:
                turn[part_id]["availableAtTurn"] = available
            if available < needed:
                info = turn[part_id] if record_turns else {
                    "usable": rules.usable_free(part_lots, free_at_start, planning_date),
                    "eligible": rules.eligible_free(part_lots, free_at_start, order_boundary, boundary_exclusive)}
                blockers.append({"partId": part_id, "needed": needed, "availableAtTurn": available,
                                 "shortfall": needed - available,
                                 "cause": rules.cause(needed, info["usable"], info["eligible"])})
                continue
            left = needed
            for entry in candidates:
                if left == 0:
                    break
                take = min(left, entry["free"])
                picks.append({"partId": part_id, "lotId": entry["lot"]["lotId"], "quantity": take,
                              "lotKind": entry["lot"]["lotKind"]})
                left -= take

        if blockers:
            # All or nothing: an order with a blocker takes nothing.
            record["state"] = rules.state_of(blockers)
            record["blockers"] = rules.blocker_order(blockers, record["state"])
            record["primaryBlocker"] = record["blockers"][0]["partId"]
        else:
            record["state"] = "ready"
            record["picks"] = picks
            for pick in picks:
                pool[pick["lotId"]] -= pick["quantity"]

    return Allocation(
        document=document,
        settings=settings,
        lots=run_lots,
        free_at_start=free_at_start,
        pool_after=pool,
        orders=records,
        by_order={record["orderId"]: record for record in records},
        hypothetical=sorted(lot["lotId"] for lot in hypothetical),
        boundary_exclusive=boundary_exclusive,
        notices=rules.notices(document),
        turns=turns,
    )


_PLAN_ORDER_FIELDS = ("orderId", "position", "dueGroup", "state", "committedShipDate", "placedDate",
                      "shipDateForPlanning", "boundary", "remainingBaskets", "picks", "blockers", "primaryBlocker",
                      "releaseId")
_DUE_GROUP_KEYS = {"overdue": "overdue", "today": "today", "next_7_days": "next7Days", "later": "later"}


def _state_counts(records):
    return [{"state": state,
             "orders": sum(1 for record in records if record["state"] == state),
             "baskets": sum(record["remainingBaskets"] for record in records if record["state"] == state)}
            for state in rules.STATES]


def _shortage_blockers(record, part_id):
    return [blocker for blocker in record["blockers"]
            if blocker["partId"] == part_id and blocker["cause"] in rules.SHORTAGE_CAUSES]


def _date_or_none(value):
    return None if value is None else value[:10]


def _part_row(run, part_id, part_lots, reserved, inbound, receipt_ids, rules_hash):
    settings = run.settings
    planning_date = settings["planningDate"]
    unreleased = [record for record in run.orders if record["state"] != "released"]
    with_blocker = [record for record in run.orders
                    if any(blocker["partId"] == part_id for blocker in record["blockers"])]
    shortage = [record for record in run.orders if _shortage_blockers(record, part_id)]
    by_due_group = {key: 0 for key in _DUE_GROUP_KEYS.values()}
    for record in shortage:
        by_due_group[_DUE_GROUP_KEYS[record["dueGroup"]]] += 1
    short = bool(shortage)
    digest = None
    if short:
        blocked = []
        for record in sorted(shortage, key=lambda record: record["orderId"]):
            for blocker in _shortage_blockers(record, part_id):
                blocked.append({"orderId": record["orderId"], "needed": blocker["needed"],
                                "shortfall": blocker["shortfall"], "causeClass": "shortage"})
        digest = canonical.digest({
            "partId": part_id,
            "rulesHash": rules_hash,
            "blockedOrders": blocked,
            "inbound": inbound,
            "receipts": receipt_ids,
        })
    return {
        "partId": part_id,
        "stock": rules.stock_picture(part_lots, reserved, planning_date, settings["shelfLifeDays"],
                                     run.boundary_exclusive),
        "demandOpen": sum(record["need"].get(part_id, 0) for record in unreleased),
        "demandDueNow": sum(record["need"].get(part_id, 0) for record in unreleased
                            if record["committedShipDate"] <= planning_date),
        "ordersBlocked": len(with_blocker),
        "ordersOnlyBlocker": sum(1 for record in with_blocker if len(record["blockers"]) == 1),
        "ordersBlockedShelfLife": sum(1 for record in with_blocker
                                      if any(blocker["partId"] == part_id and blocker["cause"] == "shelf_life"
                                             for blocker in record["blockers"])),
        "ordersBlockedShortage": len(shortage),
        "shortageByDueGroup": by_due_group,
        "unitsShort": sum(blocker["shortfall"] for record in shortage
                          for blocker in _shortage_blockers(record, part_id)),
        "short": short,
        "decisionDigest": digest,
    }


def _plan_digest(rules_hash, orders):
    return canonical.digest({
        "rulesHash": rules_hash,
        "orders": [
            {
                "orderId": order["orderId"],
                "position": order["position"],
                "state": order["state"],
                "picks": sorted(({"partId": pick["partId"], "lotId": pick["lotId"], "quantity": pick["quantity"]}
                                 for pick in order["picks"]),
                                key=lambda pick: (pick["partId"], pick["lotId"])),
                "blockers": sorted((dict(blocker) for blocker in order["blockers"]),
                                   key=lambda blocker: blocker["partId"]),
            }
            for order in sorted(orders, key=lambda order: order["orderId"])
        ],
    })


def _check_invariants(run, summary):
    """Raise InvariantError when the plan breaks a check every plan must pass."""
    if sum(row["orders"] for row in summary["byState"]) != summary["openOrders"]:
        raise InvariantError("the orders by state do not add up to the open orders")
    if sum(row["baskets"] for row in summary["byState"]) != summary["remainingBaskets"]:
        raise InvariantError("the baskets by state do not add up to the remaining baskets")
    taken = collections.Counter()
    for record in run.orders:
        for pick in record["picks"]:
            lot = run.lots.get(pick["lotId"])
            if lot is None or lot["partId"] != pick["partId"] or pick["quantity"] < 1:
                raise InvariantError("a pick names a lot of another part, or no lot: " + pick["lotId"])
            if not rules.is_eligible(lot, record["boundary"], run.boundary_exclusive):
                raise InvariantError("a pick's lot is not eligible for its order: " + pick["lotId"])
            taken[pick["lotId"]] += pick["quantity"]
    for lot_id, units in sorted(taken.items()):
        if units > run.free_at_start[lot_id]:
            raise InvariantError("a lot gives more than its free quantity: " + lot_id)
    remaining = rules.line_remaining(run.document)
    open_ids = set(run.by_order)
    line_total = sum(remaining[line["lineId"]] for line in run.document["orderLines"]
                     if line["orderId"] in open_ids)
    if line_total != summary["remainingBaskets"]:
        raise InvariantError("the line remainders do not add up to the remaining baskets")


def plan_document(run):
    """The plan document of an Allocation made with no hypothetical lot.

    Holds the hashes of the input and the rules, planDigest and each short
    part's decisionDigest, and passes the plan's own checks first (InvariantError).
    """
    if run.hypothetical:
        raise ValueError("a plan of record never holds a hypothetical lot")
    document = run.document
    settings = run.settings
    planning_date = settings["planningDate"]
    shelf_life_days = settings["shelfLifeDays"]
    rules_hash = canonical.rules_hash(settings, ENGINE_VERSION)
    reserved = rules.reserved_by_lot(document)
    stock = rules.stock_lots(document)

    orders = []
    for record in run.orders:
        order = {field: copy.deepcopy(record[field]) for field in _PLAN_ORDER_FIELDS}
        orders.append(order)

    by_due_group = []
    for group in rules.DUE_GROUPS:
        members = [record for record in run.orders if record["dueGroup"] == group]
        by_due_group.append({"dueGroup": group, "orders": len(members),
                             "baskets": sum(record["remainingBaskets"] for record in members),
                             "byState": _state_counts(members)})

    inbound = rules.inbound_records(document)
    lots_of_part = collections.defaultdict(list)
    for lot in stock:
        lots_of_part[lot["partId"]].append(lot)
    parts = []
    for part_id in rules.part_ids(document):
        part_inbound = sorted(
            ({"shipmentId": shipment["shipmentId"], "quantity": line["quantity"],
              "committedDelivery": _date_or_none(shipment["committedDelivery"]),
              "eta": _date_or_none(shipment["eta"])}
             for shipment in inbound for line in shipment["lines"] if line["partId"] == part_id),
            key=lambda line: (line["shipmentId"], line["quantity"]))
        receipt_ids = sorted({receipt["receiptId"] for receipt in document["receipts"]
                              if any(line["partId"] == part_id for line in receipt["lines"])})
        parts.append(_part_row(run, part_id, lots_of_part.get(part_id, []), reserved, part_inbound, receipt_ids,
                               rules_hash))

    summary = {
        "openOrders": len(run.orders),
        "remainingBaskets": sum(record["remainingBaskets"] for record in run.orders),
        "byState": _state_counts(run.orders),
        "byDueGroup": by_due_group,
        "pastCommittedOrders": sum(1 for record in run.orders if record["dueGroup"] == "overdue"),
        "stock": rules.stock_picture(stock, reserved, planning_date, shelf_life_days, run.boundary_exclusive),
        "partsShort": [part["partId"] for part in parts if part["short"]],
    }
    _check_invariants(run, summary)

    return {
        "schemaVersion": "contrast-engine-plan/1",
        "engineVersion": ENGINE_VERSION,
        "inputsHash": canonical.inputs_hash(document),
        "rulesHash": rules_hash,
        "planDigest": _plan_digest(rules_hash, orders),
        "settings": dict(settings),
        "summary": summary,
        "orders": orders,
        "parts": parts,
        "notices": copy.deepcopy(run.notices),
    }


def order_turn(run, order_id):
    """What the run saw at one open order's turn, for each part of its need.

    Returns {partId: {"needed", "usable", "eligible", "availableAtTurn", "pool"}}
    by part id: usable is the free quantity at the start in the part's lots that
    are not expired and have an expiry date (hypothetical lots count); eligible
    the free quantity at the start in its lots eligible for this order;
    availableAtTurn the eligible pool at the order's turn; pool what each lot of
    the part held at the order's turn, by lot id, before the order took anything.
    A released order has no need and gives {}. KeyError for an order that is not open.
    """
    return copy.deepcopy(run.turns[order_id])


def lot_statuses_at_turn(run, order_id, part_id):
    """Each lot of one needed part with its status at one order's turn.

    lots.lot_statuses() on the free quantities at the start and the pool the
    run recorded at the order's turn.
    """
    record = run.by_order[order_id]
    part_lots = [lot for lot in run.lots.values() if lot["partId"] == part_id]
    return lots.lot_statuses(part_lots, record["boundary"], run.settings["planningDate"], run.free_at_start,
                             order_turn(run, order_id)[part_id]["pool"], exclusive=run.boundary_exclusive)
