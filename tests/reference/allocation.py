#!/usr/bin/env python3
"""Independent reference calculation of material readiness for the CrunchCo dataset.

Run from the repository root:  python3 tests/reference/allocation.py [DATASET_FOLDER] [--out OUTPUT_FOLDER]
The dataset folder defaults to data/dataset and the output folder to this script's folder.
Writes board.json and extras.json (the readiness states, causes, releases, receipts, the lot function and every
conditional effect; the MD5 of each is pinned), and prints a short summary. --last-day counts writes the other reading
of the shelf life's last day. Standard library
only. Deterministic: every iteration is over sorted keys or over lists sorted with full tie-breaks; extras.json is written
with sorted keys.

Column map (verified by reading the headers):
  salesOrders.csv        ID, CustomerId, Status, PlacedDate, OrderValue, ValueCurrency, RequestShipDate, CommittedShipDate
  salesOrderLines.csv    ID (= OrderId-lineNumber), OrderId, lineNumber, ProductId, Quantity
  salesShipmentLines.csv OrderLineId (-> salesOrderLines.ID), Quantity (shipped), ShipmentId
  BOM.csv                ProductId, ItemId (component part), Quantity (per unit), Is Alternate, SubstituteFor
  productInventory.csv   id (lot), LocationId, ProductId (part), Quantity, ExpirationDate
  supplyShipments.csv    ID, SupplierId, Status, ShipDate, ETA, DeliveryDate, RequestedDeliveryDate,
                         CommittedDeliveryDate
  supplyShipmentLines.csv ShipmentId, ProductId (part), Quantity, OrderId (purchase order)
"""
import csv
import json
import os
from collections import Counter, defaultdict
from datetime import date, datetime, timedelta

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(os.path.dirname(HERE))
DEFAULT_DATA = os.path.join(PROJECT, "data", "dataset")
SCRIPT_VERSION = "2.2.0"


def _args():
    """Only when run as a script: an imported module keeps the defaults."""
    import argparse
    ap = argparse.ArgumentParser(description="Reference calculation. Writes board.json and extras.json.")
    ap.add_argument("data", nargs="?", default=DEFAULT_DATA, help="dataset folder (default: data/dataset)")
    ap.add_argument("--out", default=HERE, help="output folder (default: this script's folder)")
    ap.add_argument("--last-day", choices=("too_soon", "counts"), default="too_soon",
                    help="the reading of the shelf life's last day (default: too_soon, as the start's default)")
    return ap.parse_args()


ARGS = _args() if __name__ == "__main__" else None
DATA = os.path.abspath(ARGS.data) if ARGS else DEFAULT_DATA
OUT = os.path.abspath(ARGS.out) if ARGS else HERE

PLANNING_DATE = date(2026, 12, 11)   # P, a setting
MONDAY = date(2026, 12, 14)
SHELF_DAYS = 21
# The reading of the shelf life's last day, the setting CONTRAST_SHELF_LIFE_LAST_DAY: False is too_soon, the start's
# default (a lot that expires exactly SHELF_DAYS days after the ship date is too close to expiry to ship), True is counts
# (that lot may ship). Every boundary is the same date under both readings; only whether a lot expiring on it may ship
# differs (lasts()).
LAST_DAY_COUNTS = bool(ARGS) and ARGS.last_day == "counts"
DEMO_ORDER = "60ac70d4-06ad-4fbb-b718-0bac13b3db72"
HYPO_EXPIRY = date(9999, 12, 31)     # hypothetical inbound stock: expiry unknown, treated as never limiting


def read(name):
    with open(os.path.join(DATA, name), newline="") as f:
        return list(csv.DictReader(f))


def qty(s):
    """Quantities appear as '10' and '480.0'. Parse as float and insist on a whole number."""
    v = float(s)
    if v != int(v):
        raise ValueError("fractional quantity %r" % s)
    return int(v)


def d(s):
    """Date part of 'YYYY-MM-DD' or 'YYYY-MM-DD HH:MM:SS'."""
    return date.fromisoformat(s[:10])


def dt(s):
    return datetime.fromisoformat(s) if len(s) > 10 else datetime.fromisoformat(s + " 00:00:00")


# ---------------------------------------------------------------------------------------------
# Load
# ---------------------------------------------------------------------------------------------
SO = read("salesOrders.csv")
SOL = read("salesOrderLines.csv")
SSL = read("salesShipmentLines.csv")
SS = read("salesShipments.csv")
BOM = read("BOM.csv")
INV = read("productInventory.csv")
SUP = read("supplyShipments.csv")
SUPL = read("supplyShipmentLines.csv")
SUPPLIERS = {r["ID"]: r["Name"] for r in read("suppliers.csv")}
CUSTOMERS = {r["ID"]: r["Name"] for r in read("customers.csv")}
PRODUCTS = {r["ID"]: r["Name"] for r in read("products.csv")}
POL = read("purchaseOrderLines.csv")

so_by_id = {o["ID"]: o for o in SO}
lines_by_order = defaultdict(list)
for l in SOL:
    lines_by_order[l["OrderId"]].append(l)
for k in lines_by_order:
    lines_by_order[k].sort(key=lambda l: int(l["lineNumber"]))

shipped = Counter()
for r in SSL:
    shipped[r["OrderLineId"]] += qty(r["Quantity"])

bom = defaultdict(list)
alt_rows = 0
for r in BOM:
    if r["Is Alternate"].strip().upper() != "NO" or r["SubstituteFor"].strip() or r["Parent Item Id"].strip():
        alt_rows += 1
    bom[r["ProductId"]].append((r["ItemId"], qty(r["Quantity"])))

LOTS = []
for r in INV:
    LOTS.append({"lot": r["id"], "part": r["ProductId"], "qty": qty(r["Quantity"]),
                 "expiry": r["ExpirationDate"], "expiryDate": d(r["ExpirationDate"]),
                 "location": r["LocationId"]})
LOTS.sort(key=lambda x: (x["part"], x["expiry"], x["lot"]))  # FEFO order, lot id breaks ties

# ---------------------------------------------------------------------------------------------
# Open orders
# ---------------------------------------------------------------------------------------------
excluded = Counter()
status_counts = Counter(o["Status"] for o in SO)


def build_open_orders():
    out = []
    for o in SO:
        if o["Status"] not in ("Open", "PartialShip"):
            continue
        rem_lines = []
        for l in lines_by_order[o["ID"]]:
            rem = qty(l["Quantity"]) - shipped[l["ID"]]
            if rem < 0:
                raise ValueError("over-shipped line " + l["ID"])
            if rem > 0:
                rem_lines.append({"lineId": l["ID"], "lineNumber": int(l["lineNumber"]),
                                  "product": l["ProductId"], "ordered": qty(l["Quantity"]),
                                  "shipped": shipped[l["ID"]], "remaining": rem})
        if not rem_lines:
            excluded[o["Status"]] += 1
            continue
        need = Counter()
        for rl in rem_lines:
            for part, per in bom[rl["product"]]:
                need[part] += per * rl["remaining"]
        out.append({"id": o["ID"], "customer": o["CustomerId"], "customerName": CUSTOMERS.get(o["CustomerId"]),
                    "status": o["Status"], "placed": o["PlacedDate"], "requested": o["RequestShipDate"],
                    "committed": o["CommittedShipDate"], "lines": rem_lines,
                    "baskets": sum(rl["remaining"] for rl in rem_lines), "need": dict(sorted(need.items()))})
    return out


OPEN = build_open_orders()


def sort_committed(o):
    return (o["committed"], o["placed"], o["id"])


def sort_requested(o):
    return (o["requested"], o["placed"], o["id"])


def sort_clamped(P):
    """The earlier team's key (dive/03 appendix): max(committed, P), placed, id. Used only to explain differences."""
    return lambda o: (max(o["committed"], P.isoformat()), o["placed"], o["id"])


def sort_first(first, base=sort_committed):
    """The key that puts the orders of first ahead of every other order, overdue ones too, base's order kept among
    themselves and among the rest. Used to check the look "what if this order went first"."""
    return lambda o: (o["id"] not in first,) + base(o)


def boundary(ship_date):
    """The boundary of an order shipping on ship_date: ship_date + 21 days. A lot may serve the order if its expiry DATE
    is after it, or on it when the last day counts (lasts())."""
    return ship_date + timedelta(days=SHELF_DAYS)


def lasts(expiry_date, bnd, inclusive=None):
    """Whether a lot expiring on expiry_date may serve an order with boundary bnd: expiry_date > bnd, or >= bnd when the
    last day counts. inclusive None is the reading in force (LAST_DAY_COUNTS); True or False names one."""
    if inclusive is None:
        inclusive = LAST_DAY_COUNTS
    return expiry_date >= bnd if inclusive else expiry_date > bnd


def ship_date_for(o, P, variant):
    if variant == "V1":
        return P
    return max(P, date.fromisoformat(o["committed"]))


# ---------------------------------------------------------------------------------------------
# Allocation
# ---------------------------------------------------------------------------------------------
def allocate(P, variant="V2", priority=sort_committed, extra_lots=(), trace=False, inclusive=None):
    pool = {x["lot"]: x["qty"] for x in LOTS}
    lots = list(LOTS)
    for x in extra_lots:
        pool[x["lot"]] = x["qty"]
        lots.append(x)
    lots.sort(key=lambda x: (x["part"], x["expiryDate"], x["expiry"], x["lot"]))
    by_part = defaultdict(list)
    for x in lots:
        by_part[x["part"]].append(x)
    results = {}
    for pos, o in enumerate(sorted(OPEN, key=priority), start=1):
        sd = ship_date_for(o, P, variant)
        bnd = boundary(sd)
        picks, short, comps = [], [], []
        for part, needq in o["need"].items():
            elig = [x for x in by_part[part] if lasts(x["expiryDate"], bnd, inclusive) and pool[x["lot"]] > 0]
            avail = sum(pool[x["lot"]] for x in elig)
            comp = {"part": part, "needed": needq, "availableAtTurn": avail}
            if avail < needq:
                ever = sum(x["qty"] for x in by_part[part] if lasts(x["expiryDate"], bnd, inclusive))
                short.append({"part": part, "needed": needq, "availableAtTurn": avail,
                              "shortfall": needq - avail, "ratio": (needq - avail) / needq,
                              "cause": "shelfLife" if ever < needq else "takenByEarlierOrders"})
            else:
                left = needq
                for x in elig:
                    if left == 0:
                        break
                    take = min(left, pool[x["lot"]])
                    picks.append({"part": part, "lot": x["lot"], "qty": take, "expiry": x["expiry"],
                                  "hypothetical": x.get("hypothetical", False)})
                    left -= take
            comps.append(comp)
        if short:
            short.sort(key=lambda s: (-s["ratio"], s["part"]))
            state = "blocked"
            picks_out = []
        else:
            state = "ready"
            for p in picks:
                pool[p["lot"]] -= p["qty"]
                assert pool[p["lot"]] >= 0
            picks_out = picks
        results[o["id"]] = {"position": pos, "state": state, "shipDate": sd.isoformat(),
                            "boundary": bnd.isoformat(), "short": short, "picks": picks_out,
                            "components": comps if trace else None}
    return results, pool


def summary(res):
    c = Counter(r["state"] for r in res.values())
    bask = Counter()
    for o in OPEN:
        bask[res[o["id"]]["state"]] += o["baskets"]
    causes = Counter()
    for r in res.values():
        if r["state"] == "blocked":
            cs = {x["cause"] for x in r["short"]}
            causes["onlyShelfLife" if cs == {"shelfLife"} else ("onlyTakenByEarlierOrders" if cs == {"takenByEarlierOrders"} else "both")] += 1
    prim = Counter(r["short"][0]["part"] for r in res.values() if r["state"] == "blocked")
    return {"open": len(res), "ready": c["ready"], "blocked": c["blocked"],
            "readyBaskets": bask["ready"], "blockedBaskets": bask["blocked"],
            "blockedByCause": dict(sorted(causes.items())), "primaryBlockerCounts": dict(sorted(prim.items()))}


# ---------------------------------------------------------------------------------------------
# Stock picture
# ---------------------------------------------------------------------------------------------
def stock_picture(P):
    bnd = boundary(P)
    tot = sum(x["qty"] for x in LOTS)
    expired = sum(x["qty"] for x in LOTS if x["expiryDate"] < P)
    window = sum(x["qty"] for x in LOTS if P <= x["expiryDate"] and not lasts(x["expiryDate"], bnd))
    elig = sum(x["qty"] for x in LOTS if lasts(x["expiryDate"], bnd))
    near = [x for x in LOTS if abs((x["expiryDate"] - bnd).days) <= 1]
    # datetime alternatives for the boundary sensitivity
    alt_0900 = sum(x["qty"] for x in LOTS if dt(x["expiry"]) >= datetime.combine(bnd, datetime.min.time()) + timedelta(hours=9))
    alt_other = sum(x["qty"] for x in LOTS if lasts(x["expiryDate"], bnd, not LAST_DAY_COUNTS))
    return {"onHand": tot, "expired": expired, "insideWindow": window, "eligible": elig,
            "boundaryDate": bnd.isoformat(),
            "lotsWithinOneDayOfBoundary": [{"lot": x["lot"], "part": x["part"], "qty": x["qty"], "expiry": x["expiry"]} for x in near],
            "eligibleIfBoundaryIs0900OnBoundaryDate": alt_0900,
            "eligibleUnderTheOtherReading": alt_other,
            "zeroQtyLots": sum(1 for x in LOTS if x["qty"] == 0)}


def eligible_by_part(P):
    bnd = boundary(P)
    e = Counter()
    for x in LOTS:
        if lasts(x["expiryDate"], bnd):
            e[x["part"]] += x["qty"]
    return e


def parts_table(P, res):
    elig = eligible_by_part(P)
    demand, demand_due = Counter(), Counter()
    blk, only = Counter(), Counter()
    for o in OPEN:
        for part, n in o["need"].items():
            demand[part] += n
            if date.fromisoformat(o["committed"]) <= P:
                demand_due[part] += n
        r = res[o["id"]]
        if r["state"] == "blocked":
            for s in r["short"]:
                blk[s["part"]] += 1
            if len(r["short"]) == 1:
                only[r["short"][0]["part"]] += 1
    parts = sorted(set(demand) | set(x["part"] for x in LOTS))
    return [{"part": p, "name": PRODUCTS.get(p), "eligibleUnitsV1": elig[p], "onHand": sum(x["qty"] for x in LOTS if x["part"] == p),
             "demandAllOpen": demand[p], "demandCommittedOnOrBeforeP": demand_due[p],
             "blockedOrdersWhereBlocker": blk[p], "blockedOrdersWhereOnlyBlocker": only[p]} for p in parts]


def order_rows(P, res_main, res_v1):
    rows = []
    for o in sorted(OPEN, key=sort_committed):
        r = res_main[o["id"]]
        rows.append({"id": o["id"], "customerId": o["customer"], "customerName": o["customerName"],
                     "status": o["status"], "placed": o["placed"], "requested": o["requested"],
                     "committed": o["committed"], "remainingBaskets": o["baskets"],
                     "state": r["state"], "stateV1": res_v1[o["id"]]["state"], "position": r["position"],
                     "proposedShipDate": r["shipDate"], "expiryBoundary": r["boundary"],
                     "blockers": [{k: (round(v, 4) if k == "ratio" else v) for k, v in s.items()} for s in r["short"]],
                     "primaryBlocker": r["short"][0]["part"] if r["short"] else None,
                     "picks": r["picks"]})
    return rows


# ---------------------------------------------------------------------------------------------
# Inbound and suppliers
# ---------------------------------------------------------------------------------------------
sup_lines = defaultdict(list)
for l in SUPL:
    sup_lines[l["ShipmentId"]].append(l)
for k in sup_lines:
    sup_lines[k].sort(key=lambda l: int(l["lineNumber"]))


def inbound(P):
    out = []
    for s in sorted(SUP, key=lambda s: (s["CommittedDeliveryDate"], s["ID"])):
        if s["Status"] == "Delivered":
            continue
        out.append({"shipment": s["ID"], "supplierId": s["SupplierId"], "supplier": SUPPLIERS[s["SupplierId"]],
                    "status": s["Status"], "shipDate": s["ShipDate"], "eta": s["ETA"],
                    "requested": s["RequestedDeliveryDate"], "committed": s["CommittedDeliveryDate"],
                    "lines": [{"part": l["ProductId"], "qty": qty(l["Quantity"]), "purchaseOrder": l["OrderId"]} for l in sup_lines[s["ID"]]],
                    "pastCommitted": d(s["CommittedDeliveryDate"]) < P,
                    "pastCommittedInclToday": d(s["CommittedDeliveryDate"]) <= P,
                    "pastEta": d(s["ETA"]) < P,
                    "pastEtaInclToday": d(s["ETA"]) <= P})
    return out


def hypo_lots(items, tag):
    return [{"lot": "HYPO-%s-%d" % (tag, i), "part": part, "qty": q, "expiry": "unknown",
             "expiryDate": HYPO_EXPIRY, "hypothetical": True, "location": "inbound"} for i, (part, q) in enumerate(items)]


def frees(P, base, items, tag, variant="V2"):
    res, _ = allocate(P, variant, sort_committed, hypo_lots(items, tag))
    gained = [k for k in res if res[k]["state"] == "ready" and base[k]["state"] == "blocked"]
    lost = [k for k in res if res[k]["state"] == "blocked" and base[k]["state"] == "ready"]
    bk = {o["id"]: o["baskets"] for o in OPEN}
    return {"ordersGained": len(gained), "basketsGained": sum(bk[k] for k in gained),
            "ordersLost": len(lost), "basketsLost": sum(bk[k] for k in lost),
            "netOrders": len(gained) - len(lost), "netBaskets": sum(bk[k] for k in gained) - sum(bk[k] for k in lost)}


def suppliers():
    agg = defaultdict(lambda: Counter())
    lo, hi = None, None
    for s in SUP:
        if s["Status"] != "Delivered":
            continue
        dd = d(s["DeliveryDate"])
        lo = dd if lo is None or dd < lo else lo
        hi = dd if hi is None or dd > hi else hi
        for key in (s["SupplierId"], "ALL"):
            a = agg[key]
            a["n"] += 1
            a["onTimeReq"] += dd <= d(s["RequestedDeliveryDate"])
            a["onTimeCom"] += dd <= d(s["CommittedDeliveryDate"])
            a["tieReq"] += dd == d(s["RequestedDeliveryDate"])
            a["tieCom"] += dd == d(s["CommittedDeliveryDate"])
            a["lateDaysReq"] += max(0, (dd - d(s["RequestedDeliveryDate"])).days)
    out = []
    for key in sorted(agg):
        a = agg[key]
        out.append({"supplierId": key, "supplier": SUPPLIERS.get(key, "All suppliers"), "delivered": a["n"],
                    "onTimeVsRequested": a["onTimeReq"], "pctVsRequested": round(100 * a["onTimeReq"] / a["n"], 1),
                    "onTimeVsCommitted": a["onTimeCom"], "pctVsCommitted": round(100 * a["onTimeCom"] / a["n"], 1),
                    "tiesVsRequested": a["tieReq"], "tiesVsCommitted": a["tieCom"],
                    "pctVsRequestedIfTiesLate": round(100 * (a["onTimeReq"] - a["tieReq"]) / a["n"], 1),
                    "pctVsCommittedIfTiesLate": round(100 * (a["onTimeCom"] - a["tieCom"]) / a["n"], 1)})
    return out, (lo.isoformat(), hi.isoformat())


# ---------------------------------------------------------------------------------------------
# Traces
# ---------------------------------------------------------------------------------------------
def trace(oid, P, res_trace, inbound_rows, sup_rows, priority=sort_committed, label="main rule: committed, placed, id"):
    o = next(x for x in OPEN if x["id"] == oid)
    r = res_trace[oid]
    queue = sorted(OPEN, key=priority)
    before = queue[:r["position"] - 1]
    comps = []
    for c in r["components"]:
        part = c["part"]
        bnd = date.fromisoformat(r["boundary"])
        elig_lots = [{"lot": x["lot"], "qty": x["qty"], "expiry": x["expiry"]} for x in LOTS
                     if x["part"] == part and lasts(x["expiryDate"], bnd) and x["qty"] > 0]
        prior = []
        for q in before:
            rq = res_trace[q["id"]]
            if rq["state"] == "ready":
                took = sum(p["qty"] for p in rq["picks"] if p["part"] == part and p["expiry"] != "unknown"
                           and lasts(date.fromisoformat(p["expiry"][:10]), bnd))
                if took:
                    prior.append({"order": q["id"], "position": rq["position"], "took": took})
        comps.append({**c, "eligibleLotsForThisOrder": elig_lots,
                      "eligibleTotal": sum(x["qty"] for x in elig_lots),
                      "takenByEarlierReadyOrders": sum(p["took"] for p in prior),
                      "earlierReadyOrdersTaking": prior})
    blockers = [s["part"] for s in r["short"]]
    inb = [i for i in inbound_rows if any(l["part"] in blockers for l in i["lines"])]
    sids = sorted({i["supplierId"] for i in inb})
    return {"priorityUsed": label, "order": so_by_id[oid], "lines": lines_by_order[oid],
            "shippedPerLine": {l["ID"]: shipped[l["ID"]] for l in lines_by_order[oid]},
            "remainingLines": o["lines"], "bomExplosion": [{"product": rl["product"], "remaining": rl["remaining"], "bom": bom[rl["product"]]} for rl in o["lines"]],
            "need": o["need"], "position": r["position"], "state": r["state"], "shipDate": r["shipDate"],
            "boundary": r["boundary"], "components": comps, "short": r["short"], "picks": r["picks"],
            "inboundForBlockers": inb, "suppliersOfBlockers": [s for s in sup_rows if s["supplierId"] in sids]}


# ---------------------------------------------------------------------------------------------
# Data oddities
# ---------------------------------------------------------------------------------------------
def oddities():
    od = {}
    def dup(rows, key):
        c = Counter(r[key] for r in rows)
        return sum(v - 1 for v in c.values() if v > 1)
    od["duplicateIds"] = {"salesOrders": dup(SO, "ID"), "salesOrderLines": dup(SOL, "ID"), "salesShipmentLines": dup(SSL, "ID"),
                          "productInventory": dup(INV, "id"), "supplyShipments": dup(SUP, "ID"), "supplyShipmentLines": dup(SUPL, "ID")}
    sol_ids = {l["ID"] for l in SOL}
    od["salesShipLinesOrphanOrderLine"] = sum(1 for r in SSL if r["OrderLineId"] not in sol_ids)
    zero = [r for r in SSL if qty(r["Quantity"]) == 0]
    od["salesShipLinesQtyZero"] = {"count": len(zero), "example": zero[0]["ID"] if zero else None}
    od["inventoryQtyWrittenWithDecimal"] = sum(1 for r in INV if "." in r["Quantity"])
    z = [r["id"] for r in INV if qty(r["Quantity"]) == 0]
    od["inventoryZeroQtyLots"] = {"count": len(z), "example": z[:1]}
    od["salesOrderLinesQtyNot1"] = sum(1 for l in SOL if qty(l["Quantity"]) != 1)
    bad = [o["ID"] for o in SO if o["RequestedDeliveryDate"] < o["RequestShipDate"]]
    od["salesOrdersRequestedDeliveryBeforeRequestedShip"] = {"count": len(bad), "example": bad[:1]}
    od["partialShipWithNothingRemaining"] = excluded["PartialShip"]
    od["bomAlternateOrSubstituteRows"] = alt_rows
    od["productsImageUrlHoldsCurrency"] = sum(1 for r in read("products.csv") if r["ImageUrl"] == "USD")
    c2 = [s["ID"] for s in SUP if s["CommittedDeliveryDate"] < s["RequestedDeliveryDate"]]
    od["supplyCommittedBeforeRequested"] = {"count": len(c2), "example": c2[:1]}
    etapast = [s["ID"] for s in SUP if s["Status"] != "Delivered" and d(s["ETA"]) < PLANNING_DATE]
    od["undeliveredWithEtaBeforeP"] = {"count": len(etapast), "example": etapast[:1]}
    # supply received vs ordered per purchase-order line
    got = Counter()
    for l in SUPL:
        got[l["OrderLineId"]] += qty(l["Quantity"])
    over = [p["ID"] for p in POL if got[p["ID"]] > qty(p["Quantity"])]
    od["purchaseOrderLinesOverShipped"] = {"count": len(over), "example": over[:1]}
    times = Counter(s[c][11:] for s in SUP + SS for c in ("ShipDate", "ETA", "DeliveryDate") if s[c])
    od["supplyAndSalesShipmentTimesOfDay"] = dict(times)
    od["shippedSalesShipmentsWithPastEta"] = sum(1 for s in SS if s["Status"] == "Shipped" and d(s["ETA"]) < PLANNING_DATE)
    return od


# ---------------------------------------------------------------------------------------------
# Extension (extras.json): the readiness states and causes, free quantity,
# releases, receipt lots, the lot function, conditional effects. Nothing here feeds board.json.
# ---------------------------------------------------------------------------------------------
from fractions import Fraction  # noqa: E402
from decimal import Decimal, ROUND_HALF_UP  # noqa: E402

DUE_KEYS = ("overdue", "today", "next7Days", "later")
DUE_ENUM = {"overdue": "overdue", "today": "today", "next7Days": "next_7_days", "later": "later"}
STATES = ("ready", "short", "no_lasting_stock", "released")
OPEN_BY_ID = {o["id"]: o for o in OPEN}
QUEUE = sorted(OPEN, key=sort_committed)
POSITION = {o["id"]: i for i, o in enumerate(QUEUE, start=1)}
RECEIPT_ID = "rc-1-1"
MONDAY_RECEIPT_SHIPMENT = "d9882c88-e199-4d8b-a7c6-42243814230c"
# The 117 packs of candy canes expected on the planning date, and the late 440 (the shipment received on Monday).
TODAYS_CANES = "a91f55ee-528e-43a5-9dfc-97b445ea05e6"
LATE_CANES = MONDAY_RECEIPT_SHIPMENT
MONDAY_RECEIPT_EXPIRY = {"PART001": "2028-12-31", "PART002": "2027-03-31", "PART015": "2027-03-31"}  # expiry of each Monday receipt lot


def due_key(o, P):
    c = date.fromisoformat(o["committed"])
    if c < P:
        return "overdue"
    if c == P:
        return "today"
    if c <= P + timedelta(days=7):
        return "next7Days"
    return "later"


def supplied_lots():
    return [dict(x, kind="supplied", simulated=False) for x in LOTS]


def lot_sort_key(x):
    return (x["expiryDate"], x["expiry"], x["lot"])


def plan(P, lots, reserved=None, released=(), snap_for=None, inclusive=None):
    """One plan under the readiness rules. lots: list of lot dicts. reserved: {lotId: units} held by releases.
    released: order ids whose whole remaining quantity is released (they take nothing). Returns {orderId: row}.
    inclusive None follows the reading in force (LAST_DAY_COUNTS); True or False names the other one, to compare."""
    reserved = reserved or {}
    released = set(released)
    by_part = defaultdict(list)
    for x in sorted(lots, key=lambda x: (x["part"],) + lot_sort_key(x)):
        by_part[x["part"]].append(x)
    free0 = {x["lot"]: x["qty"] - reserved.get(x["lot"], 0) for x in lots}
    assert all(v >= 0 for v in free0.values())
    pool = dict(free0)
    U = {p: sum(free0[x["lot"]] for x in xs if x["expiryDate"] >= P) for p, xs in by_part.items()}
    rows, snap = {}, None
    for o in QUEUE:
        oid = o["id"]
        sd = max(P, date.fromisoformat(o["committed"]))
        bnd = boundary(sd)
        if oid == snap_for:
            snap = dict(pool)
        if oid in released:
            rows[oid] = {"position": POSITION[oid], "state": "released", "dueGroup": due_key(o, P),
                         "shipDate": sd.isoformat(), "boundary": bnd.isoformat(), "blockers": [], "picks": []}
            continue
        picks, blockers = [], []
        for part, needq in o["need"].items():
            elig = [x for x in by_part[part] if lasts(x["expiryDate"], bnd, inclusive)]
            E = sum(free0[x["lot"]] for x in elig)
            avail = sum(pool[x["lot"]] for x in elig)
            if avail < needq:
                u = U.get(part, 0)
                cause = "no_free_stock" if u < needq else ("shelf_life" if E < needq else "taken_by_earlier_orders")
                blockers.append({"part": part, "needed": needq, "availableAtTurn": avail, "shortfall": needq - avail,
                                 "cause": cause, "U": u, "E": E})
            else:
                left = needq
                for x in elig:
                    if left == 0:
                        break
                    if pool[x["lot"]] <= 0:
                        continue
                    take = min(left, pool[x["lot"]])
                    picks.append({"part": part, "lot": x["lot"], "qty": take, "expiry": x["expiry"], "kind": x["kind"]})
                    left -= take
        if blockers:
            state = "no_lasting_stock" if any(b["cause"] == "shelf_life" for b in blockers) else "short"
            first = (lambda b: b["cause"] == "shelf_life") if state == "no_lasting_stock" else (lambda b: b["cause"] != "shelf_life")
            blockers.sort(key=lambda b: (0 if first(b) else 1, -Fraction(b["shortfall"], b["needed"]), b["part"]))
            picks = []
        else:
            state = "ready"
            for p in picks:
                pool[p["lot"]] -= p["qty"]
                assert pool[p["lot"]] >= 0
        rows[oid] = {"position": POSITION[oid], "state": state, "dueGroup": due_key(o, P), "shipDate": sd.isoformat(),
                     "boundary": bnd.isoformat(), "blockers": blockers, "picks": picks}
    if snap_for:
        return rows, pool, free0, snap
    return rows, pool, free0


def state_table(rows):
    t = {g: {s: {"orders": 0, "baskets": 0} for s in STATES} for g in DUE_KEYS + ("all",)}
    for oid, r in rows.items():
        b = OPEN_BY_ID[oid]["baskets"]
        for g in (r["dueGroup"], "all"):
            t[g][r["state"]]["orders"] += 1
            t[g][r["state"]]["baskets"] += b
    return t


def shortage_parts(P, rows, lots, reserved=None):
    """Per part short in the plan (a blocker with a shortage cause), as the shortage state reports it."""
    reserved = reserved or {}
    bnd = boundary(P)
    out = {}
    for oid in sorted(rows, key=lambda k: rows[k]["position"]):
        r = rows[oid]
        for b in r["blockers"]:
            if b["cause"] == "shelf_life":
                continue
            s = out.setdefault(b["part"], {"part": b["part"], "name": PRODUCTS.get(b["part"]),
                                           "ordersByDueGroup": {g: 0 for g in DUE_KEYS}, "basketsByDueGroup": {g: 0 for g in DUE_KEYS},
                                           "ordersBlocked": 0, "ordersOnlyBlocker": 0, "unitsShort": 0,
                                           "causes": {"no_free_stock": 0, "taken_by_earlier_orders": 0}, "orderIds": []})
            s["ordersByDueGroup"][r["dueGroup"]] += 1
            s["basketsByDueGroup"][r["dueGroup"]] += OPEN_BY_ID[oid]["baskets"]
            s["ordersBlocked"] += 1
            s["ordersOnlyBlocker"] += len(r["blockers"]) == 1
            s["unitsShort"] += b["shortfall"]
            s["causes"][b["cause"]] += 1
            s["orderIds"].append(oid)
    for p, s in out.items():
        s["eligibleFreeUnitsAtPlanningBoundary"] = sum(x["qty"] - reserved.get(x["lot"], 0) for x in lots
                                                       if x["part"] == p and lasts(x["expiryDate"], bnd))
    return [out[p] for p in sorted(out)]


def cause_counts(rows):
    c = defaultdict(Counter)
    for r in rows.values():
        for b in r["blockers"]:
            c[b["part"]][b["cause"]] += 1
    return {p: dict(sorted(c[p].items())) for p in sorted(c)}


def compare(a, b):
    """Transitions from plan a to plan b, by (from, to) and by due group of plan b."""
    tr = Counter()
    orders = []
    for oid in sorted(a, key=lambda k: a[k]["position"]):
        if a[oid]["state"] != b[oid]["state"]:
            tr["%s->%s" % (a[oid]["state"], b[oid]["state"])] += 1
            orders.append({"orderId": oid, "from": a[oid]["state"], "to": b[oid]["state"], "dueGroup": b[oid]["dueGroup"],
                           "remainingBaskets": OPEN_BY_ID[oid]["baskets"],
                           "blockingParts": [x["part"] for x in b[oid]["blockers"]]})
    return {"transitions": dict(sorted(tr.items())), "ordersChanged": len(orders), "orders": orders}


def hypo_for(shipment):
    tot = Counter()
    for l in sup_lines[shipment]:
        tot[l["ProductId"]] += qty(l["Quantity"])
    return [{"lot": "hypo.%s.%s" % (shipment, p), "part": p, "qty": q, "expiry": None, "expiryDate": HYPO_EXPIRY,
             "kind": "hypothetical", "simulated": False, "location": "inbound"} for p, q in sorted(tot.items())]


def effect(P, base, shipment):
    e, res = effect_together(P, base, [shipment])
    del e["shipmentIds"]
    return dict(e, shipmentId=shipment), res


def effect_together(P, base, shipments, inclusive=None):
    """The conditional effect of several undelivered shipments received together: every line of each one added as one
    lot per part of that shipment, and the plan run once with all of them. base is the plan with no hypothetical lot under
    the same reading. inclusive None follows the reading in force (LAST_DAY_COUNTS); True or False names one. A
    hypothetical lot has no expiry, so the lots join each part after every known lot and the order in which the
    shipments are named, which is the order of their receipt, changes nothing."""
    assert len(set(shipments)) == len(shipments), shipments
    hypo = [x for s in shipments for x in hypo_for(s)]
    lots = supplied_lots() + hypo
    res, _, _ = plan(P, lots, inclusive=inclusive)
    gained, lost, other = [], [], 0
    for oid in sorted(res, key=lambda k: res[k]["position"]):
        b, e = base[oid]["state"], res[oid]["state"]
        if b in ("short", "no_lasting_stock") and e == "ready":
            gained.append(oid)
        elif b == "ready" and e in ("short", "no_lasting_stock"):
            lost.append(oid)
        elif b != e:
            other += 1
    bk = lambda ids: sum(OPEN_BY_ID[k]["baskets"] for k in ids)
    by = lambda ids: {g: sum(1 for k in ids if res[k]["dueGroup"] == g) for g in DUE_KEYS}
    byb = lambda ids: {g: sum(OPEN_BY_ID[k]["baskets"] for k in ids if res[k]["dueGroup"] == g) for g in DUE_KEYS}
    return {"shipmentIds": list(shipments),
            "hypotheticalLots": [{"lotId": x["lot"], "partId": x["part"], "quantity": x["qty"]} for x in sorted(hypo, key=lambda x: x["lot"])],
            "ordersGained": len(gained), "basketsGained": bk(gained), "ordersLost": len(lost), "basketsLost": bk(lost),
            "netOrders": len(gained) - len(lost), "netBaskets": bk(gained) - bk(lost), "stateChangedOther": other,
            "gainedByDueGroup": by(gained), "lostByDueGroup": by(lost),
            "basketsGainedByDueGroup": byb(gained), "basketsLostByDueGroup": byb(lost),
            "gained": [{"orderId": k, "dueGroup": DUE_ENUM[res[k]["dueGroup"]], "remainingBaskets": OPEN_BY_ID[k]["baskets"]} for k in gained],
            "lost": [{"orderId": k, "dueGroup": DUE_ENUM[res[k]["dueGroup"]], "remainingBaskets": OPEN_BY_ID[k]["baskets"],
                      "blockingParts": [x["part"] for x in res[k]["blockers"]]} for k in lost]}, res


COUNT_KEYS = ("ordersGained", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets", "stateChangedOther")


def order_value(ids):
    """The order value of the orders ids, as Contrast sums it: each order's OrderValue in salesOrders.csv rounded to two
    places half up, then added, with its ValueCurrency; "whole" is the sum in whole units, rounded half up, as the page
    writes it. An order is packed whole, so this is the value of those orders. complete is False, and amount, whole and
    currency None, when an order has no value or no currency, or two currencies meet; a value of 0 is a value. None
    for no order."""
    if not ids:
        return None
    by_id = {o["ID"]: o for o in SO}
    total, currency, complete = Decimal("0"), None, True
    for k in ids:
        row = by_id.get(k, {})
        value, each = (row.get("OrderValue") or "").strip(), (row.get("ValueCurrency") or "").strip()
        if not value or not each or (currency is not None and each != currency):
            complete = False
            break
        currency = each
        total += Decimal(value).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
    if not complete:
        return {"orders": len(ids), "amount": None, "whole": None, "currency": None, "complete": False}
    return {"orders": len(ids), "amount": str(total), "whole": int(total.quantize(Decimal("1"), rounding=ROUND_HALF_UP)),
            "currency": currency, "complete": True}


def together_canes(P, base, late_alone, inclusive):
    """The effect of today's 117 packs and the late 440 received together under one reading (inclusive as plan() takes
    it), with whether naming them in the reverse order gives the same effect and whether it makes ready and costs
    exactly the orders the late 440 alone does (late_alone: the 440's effect under the same reading)."""
    both, _ = effect_together(P, base, [TODAYS_CANES, LATE_CANES], inclusive)
    rev, _ = effect_together(P, base, [LATE_CANES, TODAYS_CANES], inclusive)
    ids = lambda e, key: sorted(x["orderId"] for x in e[key])
    both["receivedInEitherOrder"] = {k: v for k, v in rev.items() if k != "shipmentIds"} == \
        {k: v for k, v in both.items() if k != "shipmentIds"}
    both["sameGainedAsLateAlone"] = ids(both, "gained") == ids(late_alone, "gained")
    both["sameLostAsLateAlone"] = ids(both, "lost") == ids(late_alone, "lost")
    return both


def lot_view(x, free, status, picked=None):
    return {"lotId": x["lot"], "partId": x["part"], "expiry": x["expiry"], "quantity": x["qty"], "freeQuantity": free,
            "lotKind": x["kind"], "simulated": x["simulated"], "status": status, "pickedQuantity": picked}


def next_lots(P, lots, part, quantity, ship_date=None, reserved=None, inclusive=None):
    """The lot function on free quantities at the start of a plan.

    inclusive None follows the reading in force (LAST_DAY_COUNTS): with too_soon a lot expiring on the boundary day
    itself is too close to expiry. The boundary given in the answer is the same date under both readings."""
    reserved = reserved or {}
    sd = max(P, date.fromisoformat(ship_date)) if ship_date else P
    bnd = boundary(sd)
    if inclusive is None:
        inclusive = LAST_DAY_COUNTS
    lasts_from = bnd if inclusive else bnd + timedelta(days=1)
    mine = sorted([x for x in lots if x["part"] == part], key=lot_sort_key)
    cands, skipped = [], []
    for x in mine:
        free = x["qty"] - reserved.get(x["lot"], 0)
        if x["expiryDate"] < P:
            skipped.append(lot_view(x, free, "expired"))
        elif x["expiry"] is None and x["kind"] == "supplied":
            skipped.append(lot_view(x, free, "no_expiry"))
        elif x["expiryDate"] < lasts_from:
            skipped.append(lot_view(x, free, "shelf_life_too_short"))
        elif x["qty"] == 0:
            skipped.append(lot_view(x, free, "empty"))
        elif free == 0:
            skipped.append(lot_view(x, free, "fully_reserved"))
        else:
            cands.append((x, free))
    fe = sum(f for _, f in cands)
    result = "covered" if fe >= quantity else ("not_enough" if fe > 0 else "none_free")
    picks, left, picked = [], quantity, {}
    if result == "covered":
        for x, f in cands:
            if left == 0:
                break
            t = min(left, f)
            picks.append({"partId": part, "lotId": x["lot"], "quantity": t, "expiry": x["expiry"], "lotKind": x["kind"]})
            picked[x["lot"]] = t
            left -= t
    cv = [lot_view(x, f, "picked" if x["lot"] in picked else "candidate", picked.get(x["lot"])) for x, f in cands]
    return {"partId": part, "quantity": quantity, "planningDate": P.isoformat(), "requestedShipDate": ship_date,
            "shipDateForPlanning": sd.isoformat(), "boundary": bnd.isoformat(), "result": result,
            "shortfall": max(0, quantity - fe), "freeEligibleUnits": fe, "lot": cv[0] if cv else None,
            "picks": picks, "candidates": cv, "skipped": skipped}


def reservations_of(rows, ids):
    r = Counter()
    for oid in ids:
        for p in rows[oid]["picks"]:
            r[p["lot"]] += p["qty"]
    return dict(sorted(r.items()))


def demonstration(P, rows, lots, inb_rows, eff_rows, release_rows):
    oid = "ee05a91c-f442-4a86-847b-0d0cd7c277d9"
    o = OPEN_BY_ID[oid]
    _, _, free0, snap = plan(P, lots, snap_for=oid)
    r = rows[oid]
    c = date.fromisoformat(o["committed"])
    before = QUEUE[:r["position"] - 1]
    queue_break = {"committedBefore": sum(1 for q in before if q["committed"] < o["committed"]),
                   "sameCommittedPlacedBefore": sum(1 for q in before if q["committed"] == o["committed"] and q["placed"] < o["placed"]),
                   "sameCommittedSamePlacedSmallerId": sum(1 for q in before if q["committed"] == o["committed"] and q["placed"] == o["placed"])}
    bnd = date.fromisoformat(r["boundary"])
    parts = []
    for part, needq in o["need"].items():
        lv = []
        for x in sorted([x for x in lots if x["part"] == part], key=lot_sort_key):
            f0, ft = free0[x["lot"]], snap[x["lot"]]
            if x["expiryDate"] < P:
                st = "expired"
            elif not lasts(x["expiryDate"], bnd):
                st = "shelf_life_too_short"
            elif x["qty"] == 0:
                st = "empty"
            elif f0 == 0:
                st = "fully_reserved"
            elif ft == 0:
                st = "taken_by_earlier_orders"
            else:
                st = "candidate"
            lv.append({"lotId": x["lot"], "expiry": x["expiry"], "quantity": x["qty"], "freeAtStart": f0, "freeAtTurn": ft, "status": st})
        e = sum(l["freeAtStart"] for l in lv if l["status"] in ("candidate", "taken_by_earlier_orders"))
        a = sum(l["freeAtTurn"] for l in lv if l["status"] in ("candidate", "taken_by_earlier_orders"))
        first = next((l["lotId"] for l in lv if l["status"] == "candidate"), None)
        parts.append({"part": part, "needed": needq, "eligibleFreeAtStart": e, "takenByEarlierOrders": e - a,
                      "availableAtTurn": a, "firstLotFirstToExpireWouldTake": first, "lots": lv})
    blockers = {b["part"] for b in r["blockers"]}
    return {"orderId": oid, "customerId": o["customer"], "customerName": o["customerName"], "status": o["status"],
            "placed": o["placed"], "requested": o["requested"], "committed": o["committed"],
            "lines": [{"lineNumber": l["lineNumber"], "product": l["product"], "productName": PRODUCTS.get(l["product"]),
                       "ordered": l["ordered"], "shipped": l["shipped"], "remaining": l["remaining"],
                       "bom": [{"part": p, "perUnit": n} for p, n in bom[l["product"]]]} for l in o["lines"]],
            "remainingBaskets": o["baskets"], "need": o["need"], "position": r["position"], "openOrders": len(OPEN),
            "positionBreakdown": queue_break, "dueGroup": DUE_ENUM[r["dueGroup"]], "shipDate": r["shipDate"],
            "boundary": r["boundary"], "state": r["state"], "blockers": r["blockers"],
            "primaryBlocker": r["blockers"][0]["part"] if r["blockers"] else None, "picks": r["picks"], "parts": parts,
            "inboundForBlockers": [{"shipment": i["shipment"], "supplierId": i["supplierId"], "eta": i["eta"], "committed": i["committed"],
                                    "pastCommitted": i["pastCommitted"], "pastEta": i["pastEta"],
                                    "lines": [l for l in i["lines"] if l["part"] in blockers]}
                                   for i in inb_rows if any(l["part"] in blockers for l in i["lines"])],
            "underEffectOfD9882c88": {"state": eff_rows[oid]["state"], "picks": eff_rows[oid]["picks"]},
            "afterReleaseOfDueNow": {"state": release_rows[oid]["state"], "blockers": release_rows[oid]["blockers"]}}


def md5(path):
    import hashlib
    with open(path, "rb") as f:
        return hashlib.md5(f.read()).hexdigest()


def extras(resV2, board_path, board):
    P = PLANNING_DATE
    lots = supplied_lots()
    fri, _, _ = plan(P, lots)
    checks = {}
    # Friday cross-checks against board.json (resV2 is the board's main run)
    bad = [k for k in fri if (fri[k]["state"] == "ready") != (resV2[k]["state"] == "ready")
           or [(b["part"], b["needed"], b["availableAtTurn"]) for b in sorted(fri[k]["blockers"], key=lambda b: b["part"])]
           != [(b["part"], b["needed"], b["availableAtTurn"]) for b in sorted(resV2[k]["short"], key=lambda b: b["part"])]
           or fri[k]["picks"] and [(p["lot"], p["qty"]) for p in fri[k]["picks"]] != [(p["lot"], p["qty"]) for p in resV2[k]["picks"]]]
    old_state = lambda r: "ready" if r["state"] == "ready" else ("no_lasting_stock" if any(s["cause"] == "shelfLife" for s in r["short"]) else "short")
    checks["fridayOrdersDifferingFromBoard"] = bad
    checks["fridayStateDifferingFromBoardMapping"] = [k for k in fri if fri[k]["state"] != old_state(resV2[k])]
    fst = state_table(fri)
    pblk = [k for k in fri if any(b["part"] == "PART001" for b in fri[k]["blockers"])]
    checks["fridayTotals"] = {s: fst["all"][s] for s in ("ready", "short", "no_lasting_stock")}
    checks["fridayPart001BlockedOrders"] = len(pblk)
    checks["fridayReadyDueNow"] = {"orders": fst["overdue"]["ready"]["orders"] + fst["today"]["ready"]["orders"],
                                   "baskets": fst["overdue"]["ready"]["baskets"] + fst["today"]["ready"]["baskets"]}
    checks["fridayAgreesWithBoard"] = (not bad and not checks["fridayStateDifferingFromBoardMapping"]
                                       and checks["fridayTotals"]["ready"]["orders"] == board["summary"]["V2"]["ready"]
                                       and len(pblk) == board["parts"][0]["blockedOrdersWhereBlocker"])

    # release of the ready due-now orders
    due_now = [k for k in sorted(fri, key=lambda k: fri[k]["position"]) if fri[k]["dueGroup"] in ("overdue", "today")]
    rel_ids = [k for k in due_now if fri[k]["state"] == "ready"]
    resv = reservations_of(fri, rel_ids)
    aft, _, _ = plan(P, lots, resv, rel_ids)
    p1 = lambda rows, k: next(b for b in rows[k]["blockers"] if b["part"] == "PART001")
    unchanged = [k for k in pblk if aft[k]["state"] != "released" and any(b["part"] == "PART001" for b in aft[k]["blockers"])
                 and (p1(aft, k)["needed"], p1(aft, k)["shortfall"]) == (p1(fri, k)["needed"], p1(fri, k)["shortfall"])]
    after = {"planningDate": P.isoformat(), "dueNowSelected": len(due_now), "releasedOrders": len(rel_ids),
             "releasedBaskets": sum(OPEN_BY_ID[k]["baskets"] for k in rel_ids),
             "excluded": [{"orderId": k, "state": fri[k]["state"], "primaryBlocker": fri[k]["blockers"][0]["part"]}
                          for k in due_now if fri[k]["state"] != "ready"],
             "reservedUnitsByPart": dict(sorted(Counter(p["part"] for k in rel_ids for p in fri[k]["picks"]
                                                        for _ in range(p["qty"])).items())),
             "reservedLots": len(resv),
             "statesByDueGroup": state_table(aft), "blockerCausesByPart": cause_counts(aft),
             "blockerCausesByPartFriday": cause_counts(fri), "shortParts": shortage_parts(P, aft, lots, resv),
             "againstFriday": compare(fri, aft),
             "part001Blockers": {"friday": len(pblk), "after": sum(1 for k in aft if any(b["part"] == "PART001" for b in aft[k]["blockers"])),
                                 "neededAndShortfallUnchanged": len(unchanged), "allUnchanged": len(unchanged) == len(pblk),
                                 "unitsShortFriday": sum(p1(fri, k)["shortfall"] for k in pblk),
                                 "unitsShortAfter": sum(p1(aft, k)["shortfall"] for k in pblk if any(b["part"] == "PART001" for b in aft[k]["blockers"]))}}

    # effects of every undelivered shipment, Friday base
    inb_rows = board["inbound"]
    effs, d988 = [], None
    for i in inb_rows:
        e, rows = effect(P, fri, i["shipment"])
        e.update({"supplierId": i["supplierId"], "committed": i["committed"], "eta": i["eta"],
                  "pastCommitted": i["pastCommitted"], "pastEta": i["pastEta"]})
        old = i["whatItFrees"]
        if old is not None:
            e["agreesWithBoardWhatItFrees"] = all(old[k] == e[k] for k in old)
        effs.append(e)
        if i["shipment"] == MONDAY_RECEIPT_SHIPMENT:
            d988 = rows
    checks["effectsDisagreeingWithBoard"] = [e["shipmentId"] for e in effs if e.get("agreesWithBoardWhatItFrees") is False]

    # today's 117 packs and the late 440 received together, named in both orders, under both readings of the last day
    both = together_canes(P, fri, next(e for e in effs if e["shipmentId"] == LATE_CANES), None)
    other_base, _, _ = plan(P, lots, inclusive=not LAST_DAY_COUNTS)
    other_late, _ = effect_together(P, other_base, [LATE_CANES], inclusive=not LAST_DAY_COUNTS)
    other = together_canes(P, other_base, other_late, not LAST_DAY_COUNTS)
    both["otherReading"] = dict({k: other[k] for k in COUNT_KEYS + ("receivedInEitherOrder", "sameGainedAsLateAlone",
                                                                   "sameLostAsLateAlone")},
                                reading="counts" if not LAST_DAY_COUNTS else "too_soon",
                                lateAlone={k: other_late[k] for k in COUNT_KEYS})

    # lot function
    ex_list = [("PART001", 1, None), ("PART001", 4, None), ("PART001", 70, None), ("PART001", 71, None),
               ("PART001", 4, "2027-01-20"), ("PART004", 1, None), ("PART004", 4, None), ("PART004", 10, None),
               ("PART004", 100, None), ("PART016", 1, None), ("PART004", 1, "2026-12-01"), ("PART002", 1, "2027-01-20")]
    lot_ex = [{"label": "friday", "example": next_lots(P, lots, p, q, s)} for p, q, s in ex_list]
    lot_ex += [{"label": "afterReleaseOfDueNow", "example": next_lots(P, lots, p, q, None, resv)}
               for p, q in (("PART001", 4), ("PART004", 100))]
    # second extension: the day after the boundary of d205327a, a ship date before P for PART001, a partial reservation
    lot_ex += [{"label": "friday", "example": next_lots(P, lots, p, q, s)}
               for p, q, s in (("PART004", 1, "2026-12-12"), ("PART001", 1, "2026-12-01"))]
    one_res = {"179458b8-4e8d-4c9a-9d5d-e45fe68c8012": 10}
    lot_ex.append({"label": "fridayWithReservation", "reservations": [{"lotId": k, "quantity": v} for k, v in one_res.items()],
                   "example": next_lots(P, lots, "PART001", 1, None, one_res)})

    # Monday
    mon_none, _, _ = plan(MONDAY, lots)
    rc_lots = [{"lot": "%s.%s" % (RECEIPT_ID, l["ProductId"]), "part": l["ProductId"], "qty": qty(l["Quantity"]),
                "expiry": MONDAY_RECEIPT_EXPIRY[l["ProductId"]], "expiryDate": date.fromisoformat(MONDAY_RECEIPT_EXPIRY[l["ProductId"]]),
                "kind": "receipt", "simulated": True, "location": "LOC-WARE-001"} for l in sup_lines[MONDAY_RECEIPT_SHIPMENT]]
    mon_rc, _, _ = plan(MONDAY, lots + rc_lots)
    used_rc = Counter()
    for r in mon_rc.values():
        for p in r["picks"]:
            if p["kind"] == "receipt":
                used_rc[p["lot"]] += p["qty"]

    def monday_block(rows):
        return {"planningDate": MONDAY.isoformat(), "statesByDueGroup": state_table(rows), "shortParts": shortage_parts(MONDAY, rows, lots + (rc_lots if rows is mon_rc else [])),
                "blockerCausesByPart": cause_counts(rows),
                "primaryBlockerCounts": dict(sorted(Counter(r["blockers"][0]["part"] for r in rows.values() if r["blockers"]).items()))}
    mnr = monday_block(mon_none)
    mnr["againstFriday"] = compare(fri, mon_none)
    for x in mnr["againstFriday"]["orders"]:
        x["position"] = mon_none[x["orderId"]]["position"]
    mwr = monday_block(mon_rc)
    mwr.update({"receipt": {"receiptId": RECEIPT_ID, "kind": "simulated", "shipmentId": MONDAY_RECEIPT_SHIPMENT, "receivedOn": "2026-12-12",
                            "lots": [{"lotId": x["lot"], "partId": x["part"], "quantity": x["qty"], "expiry": x["expiry"],
                                      "pickedInPlan": used_rc[x["lot"]]} for x in rc_lots]},
                "againstFriday": compare(fri, mon_rc), "againstMondayNothingReceived": compare(mon_none, mon_rc),
                "againstFridayEffectOfD9882c88": compare(d988, mon_rc)})

    # the order value beside the counts: the short orders due now, and the orders each delivery of candy canes makes
    # ready and the ready orders it makes short, alone and together
    def effect_values(e):
        return {"gained": order_value([x["orderId"] for x in e["gained"]]),
                "lost": order_value([x["orderId"] for x in e["lost"]])}
    order_values = {"shortDueNow": order_value([k for k in due_now if fri[k]["state"] == "short"]),
                    "todaysCanes": effect_values(next(e for e in effs if e["shipmentId"] == TODAYS_CANES)),
                    "lateCanes": effect_values(next(e for e in effs if e["shipmentId"] == LATE_CANES)),
                    "bothCanes": effect_values(both)}

    # demonstration order
    demo = demonstration(P, fri, lots, inb_rows, d988, aft)
    raw = next(o for o in SO if o["ID"] == demo["orderId"])
    demo["value"] = str(Decimal(raw["OrderValue"]).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP))
    demo["valueCurrency"] = raw["ValueCurrency"]

    # ---- second extension ----
    sup_all = next(s for s in suppliers()[0] if s["supplierId"] == "ALL")

    def tenths(n, dn):
        t = (2000 * n + dn) // (2 * dn)
        return "%d.%d" % (t // 10, t % 10)

    def strip(PD, plan_lots, rows):
        win = [x for x in plan_lots if PD <= x["expiryDate"] and not lasts(x["expiryDate"], boundary(PD))]
        return {"planningDate": PD.isoformat(),
                "supplier_on_time": {"formulaId": "supplier_on_time_v1", "numerator": sup_all["onTimeVsRequested"],
                                     "secondNumerator": sup_all["onTimeVsCommitted"], "denominator": sup_all["delivered"],
                                     "percentVsRequested": tenths(sup_all["onTimeVsRequested"], sup_all["delivered"]),
                                     "percentVsCommitted": tenths(sup_all["onTimeVsCommitted"], sup_all["delivered"])},
                "stock_inside_window": {"formulaId": "stock_inside_window_v1", "value": sum(x["qty"] for x in win),
                                        "lots": len(win), "from": PD.isoformat(),
                                        "to": (boundary(PD) - timedelta(days=1 if LAST_DAY_COUNTS else 0)).isoformat()},
                "orders_past_committed": {"formulaId": "orders_past_committed_v1",
                                          "value": sum(1 for k in rows if date.fromisoformat(OPEN_BY_ID[k]["committed"]) < PD)},
                "humidity": "not computed by the reference"}
    fri_strip = strip(P, lots, fri)
    mnr["strip"] = strip(MONDAY, lots, mon_none)
    mwr["strip"] = strip(MONDAY, lots + rc_lots, mon_rc)

    # release of queue positions 1 to 3
    first3 = [o["id"] for o in QUEUE[:3]]
    assert all(fri[k]["state"] == "ready" for k in first3)
    resv3 = reservations_of(fri, first3)
    aft3, _, _ = plan(P, lots, resv3, first3)
    st3 = state_table(aft3)
    rel3 = {"planningDate": P.isoformat(),
            "orders": [{"position": fri[k]["position"], "orderId": k, "dueGroup": DUE_ENUM[fri[k]["dueGroup"]],
                        "remainingBaskets": OPEN_BY_ID[k]["baskets"], "picks": fri[k]["picks"]} for k in first3],
            "reservations": [{"lotId": k, "quantity": v} for k, v in resv3.items()],
            "reservedUnitsByPart": dict(sorted(Counter(p["part"] for k in first3 for p in fri[k]["picks"]
                                                       for _ in range(p["qty"])).items())),
            "statesByDueGroup": st3,
            "counts": {s: st3["all"][s] for s in STATES},
            "blockerCausesByPart": cause_counts(aft3), "shortParts": shortage_parts(P, aft3, lots, resv3),
            "againstFriday": compare(fri, aft3)}

    # two cane receipts: only the PART001 line of each shipment, at its line quantity
    a38 = [("rc-1-1", "d9882c88-e199-4d8b-a7c6-42243814230c"), ("rc-1-2", "a4d7b9fc")]
    rc2 = []
    for rid, sid in a38:
        sid = next(s for s in sup_lines if s.startswith(sid))
        q = sum(qty(l["Quantity"]) for l in sup_lines[sid] if l["ProductId"] == "PART001")
        rc2.append({"lot": "%s.PART001" % rid, "part": "PART001", "qty": q, "expiry": "2028-12-31",
                    "expiryDate": date(2028, 12, 31), "kind": "receipt", "simulated": False, "location": "LOC-WARE-001",
                    "receiptId": rid, "shipmentId": sid,
                    "linesNotReceived": [{"part": l["ProductId"], "qty": qty(l["Quantity"])} for l in sup_lines[sid] if l["ProductId"] != "PART001"]})
    two, _, _ = plan(P, lots + rc2)
    used2 = Counter(p["lot"] for r in two.values() for p in r["picks"] for _ in range(p["qty"]) if p["kind"] == "receipt")
    sp_fri = shortage_parts(P, fri, lots)
    sp_two = shortage_parts(P, two, lots + rc2)
    short_fri, short_two = [s["part"] for s in sp_fri], [s["part"] for s in sp_two]
    st2 = state_table(two)
    canes = {"planningDate": P.isoformat(),
             "receipts": [{"receiptId": x["receiptId"], "shipmentId": x["shipmentId"], "lotId": x["lot"], "partId": x["part"],
                           "quantity": x["qty"], "expiry": x["expiry"], "pickedInPlan": used2[x["lot"]],
                           "linesNotReceived": x["linesNotReceived"]} for x in rc2],
             "part001": {"eligibleFreeUnitsAtPlanningBoundary": sum(x["qty"] for x in lots + rc2 if x["part"] == "PART001" and lasts(x["expiryDate"], boundary(P))),
                         "openDemand": sum(o["need"].get("PART001", 0) for o in OPEN),
                         "unitsPicked": sum(p["qty"] for r in two.values() for p in r["picks"] if p["part"] == "PART001")},
             "statesByDueGroup": st2, "counts": {s: st2["all"][s] for s in ("ready", "short", "no_lasting_stock")},
             "shortParts": sp_two, "blockerCausesByPart": cause_counts(two),
             "primaryBlockerCounts": dict(sorted(Counter(r["blockers"][0]["part"] for r in two.values() if r["blockers"]).items())),
             "episodes": {"resolved": [{"episodeId": "se-1-%s-1" % p, "partId": p} for p in short_fri if p not in short_two],
                          "opened": [{"episodeId": "se-1-%s-1" % p, "partId": p} for p in short_two if p not in short_fri],
                          "continuing": [{"episodeId": "se-1-%s-1" % p, "partId": p} for p in short_two if p in short_fri]},
             "againstFriday": compare(fri, two)}

    # the order ids that change state under the other reading of the shelf life's last day
    excl, _, _ = plan(P, lots, inclusive=not LAST_DAY_COUNTS)
    cx = compare(fri, excl)
    for x in cx["orders"]:
        x["position"] = fri[x["orderId"]]["position"]
    cx["readyOrders"] = state_table(excl)["all"]["ready"]["orders"]
    cx["leavingReady"] = [{"position": x["position"], "orderId": x["orderId"]} for x in cx["orders"] if "ready" in (x["from"], x["to"])]
    checks["otherReadingChangesAgreeWithBoard"] = (len(cx["leavingReady"]) == board["crossChecks"]["otherReadingChangesV2"]
                                                        and [x["orderId"] for x in cx["leavingReady"]]
                                                        == [k for k in sorted(resV2, key=lambda k: resV2[k]["position"])
                                                            if (excl[k]["state"] == "ready") != (resV2[k]["state"] == "ready")]
                                                        and cx["readyOrders"] == board["crossChecks"]["otherReadingV2"]["ready"])

    # where the 70 usable canes run out, and what the release of due_now takes per part
    cum, last, first_short, takers = 0, None, None, 0
    for o in QUEUE:
        r = fri[o["id"]]
        t = sum(p["qty"] for p in r["picks"] if p["part"] == "PART001")
        if t:
            cum += t
            takers += 1
            last = (r["position"], o["id"], cum)
        if first_short is None and any(b["part"] == "PART001" for b in r["blockers"]):
            first_short = (r["position"], o["id"])
    run_out = {"partId": "PART001", "usableUnits": shortage_parts(P, fri, lots)[0]["eligibleFreeUnitsAtPlanningBoundary"],
               "ordersTaking": takers, "unitsTaken": cum,
               "runOutPosition": last[0], "runOutOrderId": last[1],
               "firstShortPosition": first_short[0], "firstShortOrderId": first_short[1]}
    takes = defaultdict(Counter)
    for k in rel_ids:
        for p in fri[k]["picks"]:
            takes[p["part"]][p["lot"]] += p["qty"]
    lot_order = {x["lot"]: lot_sort_key(x) for x in lots}
    due_takes = {p: {"units": sum(c.values()), "lotCount": len(c),
                     "lots": [{"lotId": l, "quantity": c[l]} for l in sorted(c, key=lambda l: lot_order[l])]}
                 for p, c in sorted(takes.items())}

    meta = {"scriptVersion": SCRIPT_VERSION, "boardJsonMd5": md5(board_path),
            "datasetMd5": {n: md5(os.path.join(DATA, n)) for n in sorted(os.listdir(DATA)) if n.endswith(".csv")},
            "planningDate": P.isoformat(), "mondayPlanningDate": MONDAY.isoformat(), "shelfLifeDays": SHELF_DAYS,
            "priorityRule": "committed_placed_id",
            "rules": {"states": "ready; otherwise no_lasting_stock when a blocker has cause shelf_life; otherwise short; released orders take nothing",
                      "causes": "no_free_stock if U < needed; else shelf_life if E < needed; else taken_by_earlier_orders. U = free units at plan start in lots not expired; E = free units at plan start in lots eligible for the order",
                      "primaryBlocker": "blockers giving the state first, then shortfall/needed descending, then part id",
                      "dueGroups": "overdue: committed before P; today: equal; next7Days: P+1 to P+7; later: after P+7",
                      "effect": "every line of the shipment added as one lot per part, unknown expiry, eligible for every order, picked last",
                      "orderValues": "orderValues: the sum of each order's OrderValue, rounded to two places half up, over the short orders due now and over the orders each delivery of candy canes makes ready and makes short; incomplete (no amount) where an order has no value or no currency, or two currencies meet; null for no order",
                      "effectTogether": "todayAndLateCanesTogether: the lots of both shipments added at once, each shipment's lines one lot per part; the shipments named in both orders give the same plan",
                      "release": "afterReleaseOfDueNow reserves exactly the Friday picks of the ready orders due now and marks them released; releaseOfFirstThree does the same for queue positions 1 to 3",
                      "receipts": "fridayAfterTwoCaneReceipts: two receipt lots of PART001 only (AC-38), expiry 2028-12-31, taken first to expire like any lot",
                      "strip": "supplier_on_time over delivered shipments; stock_inside_window = units in lots with expiry from P to P+%d; orders_past_committed = open orders committed before P, released included" % (SHELF_DAYS if not LAST_DAY_COUNTS else SHELF_DAYS - 1)},
            "crossChecks": checks}
    fri_primary = dict(sorted(Counter(r["blockers"][0]["part"] for r in fri.values() if r["blockers"]).items()))
    return {"meta": meta, "demonstrationOrder": demo, "shortageFriday": shortage_parts(P, fri, lots),
            "fridayPrimaryBlockerCounts": fri_primary,
            "fridayStatesByDueGroup": fst, "afterReleaseOfDueNow": after, "effects": effs, "lotExamples": lot_ex,
            "mondayNothingReceived": mnr, "mondayWithReceipt": mwr,
            "fridayStrip": fri_strip, "releaseOfFirstThree": rel3, "fridayAfterTwoCaneReceipts": canes,
            "otherReadingChanges": cx, "caneRunOut": run_out, "dueNowReleaseTakes": due_takes,
            "todayAndLateCanesTogether": both, "orderValues": order_values}


# ---------------------------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------------------------
def main():
    P = PLANNING_DATE
    resV2, poolV2 = allocate(P, "V2", sort_committed, trace=True)
    resV1, poolV1 = allocate(P, "V1", sort_committed)
    resReq, _ = allocate(P, "V2", sort_requested)
    resReqV1, _ = allocate(P, "V1", sort_requested)

    # integrity checks
    for res, pool in ((resV2, poolV2), (resV1, poolV1)):
        s = summary(res)
        assert s["ready"] + s["blocked"] == s["open"] == len(OPEN)
        assert all(v >= 0 for v in pool.values())
        used = Counter()
        lot_by = {x["lot"]: x for x in LOTS}
        for oid, r in res.items():
            for p in r["picks"]:
                used[p["lot"]] += p["qty"]
                assert lot_by[p["lot"]]["expiryDate"] >= date.fromisoformat(r["boundary"])
        assert all(used[k] <= lot_by[k]["qty"] for k in used)
    assert sum(o["baskets"] for o in OPEN) == sum(rl["remaining"] for o in OPEN for rl in o["lines"])

    changed = sorted([o for o in OPEN if resReq[o["id"]]["state"] != resV2[o["id"]]["state"]], key=sort_committed)
    changedV1 = [o for o in OPEN if resReqV1[o["id"]]["state"] != resV1[o["id"]]["state"]]
    v1v2 = sorted([o for o in OPEN if resV1[o["id"]]["state"] != resV2[o["id"]]["state"]], key=sort_committed)

    inb = inbound(P)
    overdue = [i for i in inb if i["pastCommitted"] or i["pastEta"] or i["pastCommittedInclToday"]]
    for i in inb:
        i["whatItFrees"] = None
    for i in overdue:
        i["whatItFrees"] = frees(P, resV2, [(l["part"], l["qty"]) for l in i["lines"]], i["shipment"][:8])
    groups = {}
    for basis in ("pastEta", "pastCommitted", "pastCommittedInclToday"):
        parts = sorted({l["part"] for i in inb if i[basis] for l in i["lines"]})
        for part in parts:
            ships = [i for i in inb if i[basis] and any(l["part"] == part for l in i["lines"])]
            only_part = [(part, l["qty"]) for i in ships for l in i["lines"] if l["part"] == part]
            whole = [(l["part"], l["qty"]) for i in ships for l in i["lines"]]
            groups["%s|%s" % (basis, part)] = {
                "basis": basis, "part": part, "shipments": [i["shipment"] for i in ships],
                "partQty": sum(q for _, q in only_part),
                "freesPartOnly": frees(P, resV2, only_part, "G" + part),
                "freesWholeShipments": frees(P, resV2, whole, "W" + part)}

    sup_rows, sup_range = suppliers()
    canes4 = ["d9882c88", "5b2b1e26", "cbe56f78", "190f9f52"]
    canes_items = [("PART001", l["qty"]) for i in inb if i["shipment"][:8] in canes4 for l in i["lines"] if l["part"] == "PART001"]
    canesV1 = {"shipments": canes4, "partQty": sum(q for _, q in canes_items),
               "freesPartOnlyV1": frees(P, resV1, canes_items, "V1C", "V1"),
               "eachAloneV1": {sid: frees(P, resV1, [(l["part"], l["qty"]) for i in inb if i["shipment"][:8] == sid for l in i["lines"]], "V1" + sid, "V1") for sid in canes4}}

    # sensitivity and cross-checks
    resExcl, _ = allocate(P, "V2", sort_committed, inclusive=not LAST_DAY_COUNTS)
    resExclV1, _ = allocate(P, "V1", sort_committed, inclusive=not LAST_DAY_COUNTS)
    resClamp, _ = allocate(P, "V2", sort_clamped(P), trace=True)
    resClampMon, _ = allocate(MONDAY, "V2", sort_clamped(MONDAY))
    clamp_diff = sorted([o for o in OPEN if resClamp[o["id"]]["state"] != resV2[o["id"]]["state"]], key=sort_committed)
    crosscheck = {
        "otherReading": "counts" if not LAST_DAY_COUNTS else "too_soon",
        "otherReadingV2": summary(resExcl), "otherReadingV1": summary(resExclV1),
        "otherReadingChangesV2": sum(1 for k in resV2 if resExcl[k]["state"] != resV2[k]["state"]),
        "otherReadingChangesV1": sum(1 for k in resV1 if resExclV1[k]["state"] != resV1[k]["state"]),
        "earlierTeamKeyFriday": summary(resClamp), "earlierTeamKeyMonday": summary(resClampMon),
        "earlierTeamKeyDiffersFromOurs": [{"id": o["id"], "committed": o["committed"], "placed": o["placed"], "baskets": o["baskets"],
                                          "ours": resV2[o["id"]]["state"], "theirs": resClamp[o["id"]]["state"],
                                          "oursPosition": resV2[o["id"]]["position"], "theirsPosition": resClamp[o["id"]]["position"]} for o in clamp_diff],
    }

    # Monday
    resMon, _ = allocate(MONDAY, "V2", sort_committed)
    resMonV1, _ = allocate(MONDAY, "V1", sort_committed)
    eF, eM = eligible_by_part(P), eligible_by_part(MONDAY)
    mon_changes = sorted([o for o in OPEN if resMon[o["id"]]["state"] != resV2[o["id"]]["state"]], key=sort_committed)
    monday = {
        "planningDate": MONDAY.isoformat(),
        "stock": stock_picture(MONDAY),
        "unitsLeavingEligibilityByPart": {p: eF[p] - eM[p] for p in sorted(eF) if eF[p] != eM[p]},
        "summaryV2": summary(resMon), "summaryV1": summary(resMonV1),
        "ordersChangingStateV2": [{"id": o["id"], "friday": resV2[o["id"]]["state"], "monday": resMon[o["id"]]["state"],
                                   "committed": o["committed"], "mondayBlockers": [s["part"] for s in resMon[o["id"]]["short"]]} for o in mon_changes],
        "ordersChangingStateV1": sum(1 for o in OPEN if resMonV1[o["id"]]["state"] != resV1[o["id"]]["state"]),
        "pastCommittedFriday": sum(1 for o in OPEN if date.fromisoformat(o["committed"]) < P),
        "pastCommittedMonday": sum(1 for o in OPEN if date.fromisoformat(o["committed"]) < MONDAY),
        "newlyPastCommitted": [o["id"] for o in sorted(OPEN, key=sort_committed) if P <= date.fromisoformat(o["committed"]) < MONDAY],
        "partsMonday": parts_table(MONDAY, resMon),
    }

    sample_ready = next(o["id"] for o in sorted(OPEN, key=sort_committed)
                        if resV2[o["id"]]["state"] == "ready" and len(o["lines"]) >= 2 and o["id"] != DEMO_ORDER)

    board = {
        "planningDate": P.isoformat(),
        "rules": {
            "openOrder": "salesOrders.Status in (Open, PartialShip) and some line has Quantity minus sum(salesShipmentLines.Quantity by OrderLineId) > 0",
            "shippedQuantityLink": "salesShipmentLines.OrderLineId = salesOrderLines.ID; every shipment line counted whatever the shipment's Status (Shipped or Delivered)",
            "bom": "BOM.ProductId -> ItemId x Quantity; no alternate or substitute rows exist",
            "shelfLife": ("lot eligible for an order if expiry DATE (time ignored) >= proposed ship date + 21 days, inclusive"
                          if LAST_DAY_COUNTS else
                          "lot eligible for an order if expiry DATE (time ignored) > proposed ship date + 21 days: the 21st day is too soon"),
            "V1": "proposed ship date = P for every order", "V2": "proposed ship date = max(P, CommittedShipDate)",
            "priority": "CommittedShipDate, PlacedDate, order ID; preview: RequestShipDate, PlacedDate, order ID",
            "allocation": "one pass, all-or-nothing per order, FEFO by expiry date-time then lot id among lots eligible for that order",
            "primaryBlocker": "largest shortfall/needed; ties by part id",
            "overdue": "undelivered supply shipment with date(CommittedDeliveryDate) < P (pastCommitted) or date(ETA) < P (pastEta); <= P also reported",
            "hypotheticalInbound": "inbound quantity added as a lot with unknown expiry, treated as eligible for every order and picked last (FEFO puts unknown expiry after all known)",
            "onTime": "delivered supply shipments; on time if date(DeliveryDate) <= date(target); ties on time",
        },
        "summary": {"V2": summary(resV2), "V1": summary(resV1),
                    "requestedPriorityV2": summary(resReq), "requestedPriorityV1": summary(resReqV1),
                    "openByStatus": dict(Counter(o["status"] for o in OPEN)),
                    "excludedNothingRemaining": dict(excluded), "salesOrderStatusCounts": dict(status_counts),
                    "remainingBaskets": sum(o["baskets"] for o in OPEN),
                    "stock": stock_picture(P),
                    "v1v2Differ": [{"id": o["id"], "V1": resV1[o["id"]]["state"], "V2": resV2[o["id"]]["state"], "committed": o["committed"]} for o in v1v2],
                    "priorityPreviewChangesV2": len(changed), "priorityPreviewChangesV1": len(changedV1),
                    "priorityPreviewExamples": [{"id": o["id"], "committed": o["committed"], "requested": o["requested"],
                                                 "committedPriority": resV2[o["id"]]["state"], "requestedPriority": resReq[o["id"]]["state"]} for o in changed[:5]],
                    "pastCommittedAtP": sum(1 for o in OPEN if date.fromisoformat(o["committed"]) < P)},
        "parts": parts_table(P, resV2),
        "partsV1": parts_table(P, resV1),
        "orders": order_rows(P, resV2, resV1),
        "inbound": inb,
        "inboundGroups": [groups[k] for k in sorted(groups)],
        "candyCanesV1": canesV1,
        "crossChecks": crosscheck,
        "suppliers": sup_rows, "suppliersDateRange": sup_range,
        "monday": monday,
        "demoOrder": trace(DEMO_ORDER, P, resV2, inb, sup_rows),
        "demoOrderUnderEarlierTeamKey": trace(DEMO_ORDER, P, resClamp, inb, sup_rows, sort_clamped(P),
                                              "earlier team's key: max(committed, P), placed, id"),
        "sampleReadyOrder": trace(sample_ready, P, resV2, inb, sup_rows),
        "oddities": oddities(),
    }
    os.makedirs(OUT, exist_ok=True)
    board_path = os.path.join(OUT, "board.json")
    with open(board_path, "w") as f:
        json.dump(board, f, indent=1, sort_keys=False)
        f.write("\n")
    ex = extras(resV2, board_path, board)
    with open(os.path.join(OUT, "extras.json"), "w") as f:
        json.dump(ex, f, indent=1, sort_keys=True)
        f.write("\n")
    print(json.dumps({"V2": board["summary"]["V2"], "V1": board["summary"]["V1"], "stock": {k: v for k, v in board["summary"]["stock"].items() if k != "lotsWithinOneDayOfBoundary"}}, indent=1))


if __name__ == "__main__":
    main()
