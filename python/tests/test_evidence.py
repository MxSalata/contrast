"""The evidence bundles and the figures answer of the Friday snapshot, held to the reference.

Both are read only through the engine's entry points, bundle_json and figures_json, and every
answer is read through its envelope. Every expected figure is read at run time, by key, from
tests/reference/board.json or extras.json; a figure that neither file holds is written here only
when it is a fixed rule of the product, with a comment saying what it is. Where the reference
holds the data but not the derived value (the days a shipment is past a date, a lot's band), the
value is derived here from the reference's own fields by the planner's rule, and the comment
says what that rule is.

Three habits keep a comparison honest:
- before two keyed collections are compared value by value, their key sets are asserted equal;
- nothing passes over an empty list: every loop's list is checked to hold something first;
- each disagreement is reported with its key, the reference's value and the engine's value.

The shortage decision bundle asked for is the candy canes' on Friday, the one part short, with
the episode se-1-PART001-1 awaiting a decision. The order bundles are those of the demonstration
order (Lakeview Supermarket, short of canes), of an order waiting for lasting stock of one part
with more than twelve shipments of it on the way, and of a ready order; the part bundle is the
canes'. F3 is the Friday snapshot with no catalogue.
"""

import copy
import datetime
import functools
import json
import subprocess
import sys

import pytest

from conftest import FRIDAY, MONDAY, PYTHON_DIR, START_LAST_DAY, build_input, clean_reading, read_file
from contrast_engine import allocate, canonical
from contrast_engine import lots as engine_lots

CANES = "PART001"
# Gingerbread, the part the README says the overdue cane shipment leaves ten orders short of.
GINGERBREAD = "PART004"
# The late shipment of 440 candy canes on Friday.
OVERDUE_CANES = "d9882c88-e199-4d8b-a7c6-42243814230c"
# The 117 packs of canes expected on the planning date: alone, their receipt makes no ready order short.
TODAYS_CANES = "a91f55ee-528e-43a5-9dfc-97b445ea05e6"
# A quantity of canes that makes some of the orders due now ready, not all three.
SMALL_CANES = 4
SHORTAGE = "shortage_decision"
CONTEXT = {"episodeId": "se-1-PART001-1", "episodeState": "decision_required"}
PAST_COMMITTED, PAST_ETA = "past_committed", "past_eta"
# The reference's flag for each overdue basis.
BASIS_FLAG = {PAST_COMMITTED: "pastCommitted", PAST_ETA: "pastEta"}

BUNDLE_KEYS = {"bundleSchema", "kind", "subjectId", "planningDate", "rulesHash", "engineVersion", "facts",
               "sections", "bundleHash"}
SECTION_KEYS = {"shortage", "parts", "lots", "order", "lines", "inbound", "suppliers", "options", "effects",
                "rules"}
# The fact types each section of a shortage decision bundle lists.
SECTION_TYPES = {"shortage": {"shortage"}, "parts": {"part"}, "lots": {"lot", "receipt"}, "order": {"order"},
                 "lines": set(), "inbound": {"shipment"}, "suppliers": {"supplier"}, "options": {"option"},
                 "effects": {"effect"}, "rules": {"rule"}}
# The field that gives each fact type its key: a fact's id is "<type>:<key>".
FACT_KEY = {"rule": "name", "order": "orderId", "part": "partId", "lot": "lotId", "shipment": "shipmentId",
            "option": "optionId", "effect": "shipmentId", "receipt": "receiptId", "shortage": "episodeId"}
# The settings of the rules hash: the five, and the reading of the last day when it is too_soon, as the start's is.
RULE_NAMES = tuple(sorted(("overdueBasis", "planningDate", "priorityRule", "shelfLifeDays", "timeZone")
                          + (("shelfLifeLastDay",) if START_LAST_DAY == "too_soon" else ())))
LOT_FIELDS = {"lotId", "partId", "lotKind", "quantity", "freeQuantity", "expiry", "band", "receiptId", "simulated"}
SHIPMENT_FIELDS = {"shipmentId", "supplierId", "name", "status", "shipDate", "eta", "requestedDelivery",
                   "committedDelivery", "lines", "pastCommitted", "pastEta", "overdue", "daysPastCommitted",
                   "daysPastEta", "received", "receiptId", "stock"}
SUPPLIER_FIELDS = {"supplierId", "name", "target", "onTime", "delivered", "firstDelivery", "lastDelivery",
                   "convention"}
ORDER_FIELDS = {"orderId", "customerId", "name", "status", "placedDate", "requestedShipDate", "committedShipDate",
                "dueGroup", "position", "state", "shipDateForPlanning", "boundary", "remainingBaskets",
                "primaryBlocker", "needed", "shortfall", "cause"}
SHORTAGE_FIELDS = {"episodeId", "partId", "episodeState", "ordersBlocked", "shortageByDueGroup", "unitsShort",
                   "decisionDigest", "rulesPick"}
OPTION_FIELDS = {"optionId", "letter", "legal", "shipmentId", "rulesPick"}
EFFECT_COUNTS = ("ordersGained", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets",
                 "stateChangedOther")
EFFECT_FIELDS = {"shipmentId", "label", "labelText", "hypotheticalLots", "computed", "gainedByDueGroup",
                 "lostByDueGroup", "lostByPart"} | set(EFFECT_COUNTS)
# The keys of one entry of an effect's lostByPart.
LOST_BY_PART_FIELDS = {"partId", "orders", "baskets"}
FACT_FRAME = {"factId", "type"}
FIGURES_KEYS = {"planningDate", "engineVersion", "rulesHash", "inputsHash", "stockWindow", "lots", "lotsByBand",
                "suppliers", "inbound", "runOut", "nextLots"}
# The options of a shortage decision, in their fixed order, with the letter each keeps.
OPTIONS = (("ask_dock", "A"), ("chase_supplier", "B"), ("hold_review", "C"))
# The sentence every conditional effect carries, word for word.
LABEL_TEXT = "Conditional: after a verified receipt with an expiry date. Expected shipments are not stock."
# At most this many effects of a bundle are computed; the rest are listed with null figures.
EFFECT_LIMIT = 12
# The order of the candy canes' ten shipments in their effect set, by the first eight characters of
# each id: the one overdue by its committed date first, then by committed date, then by id.
CANES_SET_ORDER = ("d9882c88", "a4d7b9fc", "cbe56f78", "81b8b7b9", "a91f55ee", "313fe7b5", "b4983ee8", "5b2b1e26",
                   "822ba292", "190f9f52")
# Eight of the Friday lots are past their expiry date: a count no reference key holds.
EXPIRED_LOTS = 8
BOARD_CAUSES = {"shelfLife": "shelf_life", "takenByEarlierOrders": "taken_by_earlier_orders"}
SHORT_DUE_GROUPS = ("overdue", "today", "next_7_days")
DUE_GROUP_KEYS = {"overdue": "overdue", "today": "today", "next_7_days": "next7Days", "later": "later"}
CHILD_TIMEOUT_SECONDS = 300


# Calling the entry points. A missing entry point fails the test that calls it, with its name.

def entry(name):
    import contrast_engine

    function = getattr(contrast_engine, name, None)
    assert callable(function), "the engine has no entry point " + name
    return function


@functools.lru_cache(maxsize=None)
def call(name, *texts):
    """The entry point's answer as the text it returns; one call per distinct input in a run."""
    text = entry(name)(*texts)
    assert isinstance(text, str), name + " returned " + type(text).__name__ + ", not text"
    return text


def envelope(name, *texts):
    return json.loads(call(name, *texts))


def ok_result(name, *texts):
    answer = envelope(name, *texts)
    error = answer.get("error") or {}
    assert answer.get("ok") is True and set(answer) == {"ok", "result"}, (
        name + " did not answer ok: " + str(error.get("code")) + ": " + str(error.get("message")) + " "
        + json.dumps(error.get("errors", []))[:800])
    return answer["result"]


def refusal(name, *texts):
    answer = envelope(name, *texts)
    assert answer.get("ok") is False and set(answer) == {"ok", "error"}, (
        name + " did not refuse: " + json.dumps(answer)[:800])
    error = answer["error"]
    assert isinstance(error.get("message"), str) and error["message"], "a refusal without a message: " + repr(error)
    return error


# The inputs and requests.

def friday(basis=PAST_COMMITTED):
    document = build_input(FRIDAY)
    document["settings"]["overdueBasis"] = basis
    return document


@functools.lru_cache(maxsize=None)
def friday_text(basis=PAST_COMMITTED):
    return json.dumps(friday(basis))


def request(subject=CANES, effects=(), kind=SHORTAGE, context=None):
    return json.dumps({"kind": kind, "subjectId": subject, "context": dict(CONTEXT) if context is None else context,
                       "effects": list(effects)})


def bundle_result(input_text, request_text=None):
    return ok_result("bundle_json", input_text, request() if request_text is None else request_text)


def canes_result(basis=PAST_COMMITTED):
    """bundle_json's result for the canes' shortage decision on Friday under one overdue basis."""
    return bundle_result(friday_text(basis))


def plan_text(input_text):
    return call("plan_json", input_text)


def plan_result(input_text):
    return ok_result("plan_json", input_text)


# Reading and comparing.

def same(expected, engine):
    """Equal values of the same type, all the way down (True is not 1, a date is a string)."""
    if type(expected) is not type(engine):
        return False
    if isinstance(expected, dict):
        return expected.keys() == engine.keys() and all(same(expected[key], engine[key]) for key in expected)
    if isinstance(expected, (list, tuple)):
        return len(expected) == len(engine) and all(same(a, b) for a, b in zip(expected, engine))
    return expected == engine


def nonempty(rows, what):
    rows = list(rows)
    assert rows, what + ": the list is empty"
    return rows


def index(rows, field, what):
    """Rows by one field's value; fails on an empty list or a value that appears twice."""
    by_value = {}
    for row in nonempty(rows, what):
        value = row.get(field, "<missing>")
        assert value not in by_value, what + ": " + repr(value) + " appears twice"
        by_value[value] = row
    return by_value


def assert_same_keys(expected, engine, what):
    expected, engine = set(expected), set(engine)
    assert expected, what + ": the reference holds none"
    missing, extra = sorted(expected - engine), sorted(engine - expected)
    assert not missing and not extra, (
        what + ": the keys differ; missing from the engine " + repr(missing[:10]) + " (" + str(len(missing))
        + "), not expected " + repr(extra[:10]) + " (" + str(len(extra)) + ")")


def compare(expected, engine, what):
    """Two dicts with the same keys and the same value under each key; every difference is listed."""
    assert_same_keys(expected, engine, what)
    differences = [(key, expected[key], engine[key]) for key in sorted(expected, key=str)
                   if not same(expected[key], engine[key])]
    assert not differences, what + ": " + str(len(differences)) + " of " + str(len(expected)) + " differ\n" + "\n".join(
        "  " + str(key) + ": expected " + repr(want)[:300] + ", engine " + repr(got)[:300]
        for key, want, got in differences[:40])


def facts_of(bundle, fact_type):
    return [fact for fact in bundle["facts"] if fact["type"] == fact_type]


def fact_index(bundle, fact_type, field):
    return index(facts_of(bundle, fact_type), field, fact_type + " facts")


def section_keys(bundle, section, field):
    """The keys of a section's facts in the section's order."""
    facts = index(bundle["facts"], "factId", "facts")
    return [facts[fact_id][field] for fact_id in bundle["sections"][section]]


def without(record, *keys):
    return {key: value for key, value in record.items() if key not in keys}


def day(text):
    return datetime.date.fromisoformat(text[:10])


def band_of(expiry, planning_date, boundary_date, too_soon=START_LAST_DAY == "too_soon"):
    """A lot's stock band against the planning date and the boundary; the reference holds expiries, not bands. A lot
    expiring on the boundary day is inside the window when the last day is too soon."""
    if expiry is None:
        return "no_expiry"
    if day(expiry) < day(planning_date):
        return "expired"
    if day(expiry) < day(boundary_date) or (too_soon and day(expiry) == day(boundary_date)):
        return "inside_window"
    return "eligible"


def days_past(planning_date, date, past):
    """Whole days from a date to the planning date while the flag says it is past, else null."""
    return (day(planning_date) - day(date)).days if past else None


def board_state(order):
    """board.json writes blocked for both kinds of not ready; a shelf-life blocker makes it no_lasting_stock."""
    if order["state"] != "blocked":
        return order["state"]
    return "no_lasting_stock" if any(b["cause"] == "shelfLife" for b in order["blockers"]) else "short"


def canes_quantity(shipment):
    return sum(line["qty"] for line in shipment["lines"] if line["part"] == CANES)


def canes_shipments(board):
    """board.json's undelivered shipments with a candy cane line."""
    return nonempty([s for s in board["inbound"] if any(line["part"] == CANES for line in s["lines"])],
                    "the canes' shipments in board.json")


def set_order(shipments, flag):
    """Shipment ids by the effect set's rule: overdue first, then committed date with null last, then id."""
    def key(shipment):
        committed = shipment["committed"]
        return (not shipment[flag], committed is None, day(committed) if committed else None, shipment["shipment"])
    return [s["shipment"] for s in sorted(shipments, key=key)]


def expected_options(shipments, flag, effects=None):
    """The three option records from the reference's shipments and, when given, their effects by shipment id.

    The supplier is chased about the overdue shipment with the most canes, else the earliest promised. The dock is
    asked about the shipment whose receipt makes orders due now ready and no ready order short (the most such orders,
    then the one expected first, then the lowest id), else about the overdue shipment the supplier is chased about.
    """
    overdue = [s for s in shipments if s[flag]]
    if overdue:
        chased = min(overdue, key=lambda s: (-canes_quantity(s), s["shipment"]))["shipment"]
    elif shipments:
        chased = min(shipments, key=lambda s: (s["committed"] is None, day(s["committed"]) if s["committed"] else None,
                                               s["shipment"]))["shipment"]
    else:
        chased = None
    harmless = []
    for s in shipments:
        effect = (effects or {}).get(s["shipment"])
        if effect is None or effect["ordersLost"] != 0:
            continue
        due_now = effect["gainedByDueGroup"]["overdue"] + effect["gainedByDueGroup"]["today"]
        if due_now > 0:
            harmless.append((-due_now, s["eta"] is None, day(s["eta"]) if s["eta"] else None, s["shipment"]))
    asked = min(harmless)[3] if harmless else (chased if overdue else None)
    named = {"ask_dock": asked, "chase_supplier": chased, "hold_review": None}
    legal = {"ask_dock": asked is not None, "chase_supplier": bool(shipments), "hold_review": True}
    pick = [option for option, _ in OPTIONS if legal[option]][0]
    return {option: {"optionId": option, "letter": letter, "legal": legal[option],
                     "shipmentId": named[option] if legal[option] else None,
                     "rulesPick": option == pick}
            for option, letter in OPTIONS}


def canes_effects(board, extras):
    """The reference's effect of each undelivered shipment with canes, by shipment id."""
    return {s["shipment"]: reference_effect(board, extras, s["shipment"]) for s in canes_shipments(board)}


def option_records(bundle):
    return {fact["optionId"]: without(fact, "factId", "type") for fact in facts_of(bundle, "option")}


def reference_effect(board, extras, shipment_id):
    """The whole conditional effect of one shipment as the reference holds it, in the answer's shape."""
    stored = index(extras["effects"], "shipmentId", "extras.json effects")[shipment_id]
    position = {order["id"]: order["position"] for order in nonempty(board["orders"], "board.json orders")}
    effect = {"shipmentId": shipment_id, "label": "conditional", "labelText": LABEL_TEXT,
              "hypotheticalLots": stored["hypotheticalLots"], "computed": True,
              "gainedByDueGroup": stored["gainedByDueGroup"], "lostByDueGroup": stored["lostByDueGroup"],
              "gained": sorted(stored["gained"], key=lambda entry: position[entry["orderId"]]),
              "lost": sorted(stored["lost"], key=lambda entry: position[entry["orderId"]]),
              "lostByPart": lost_by_part(stored["lost"])}
    effect.update({count: stored[count] for count in EFFECT_COUNTS})
    return effect


def lost_by_part(lost):
    """What the orders an effect costs become short of, from the reference's own lost orders and their blockers.

    One entry per part that blocks at least one of those orders: the orders it blocks and their remaining
    baskets, most orders first, then by part id. An order blocked by two parts counts under each.
    """
    by_part = {}
    for entry in lost:
        parts = entry["blockingParts"]
        assert parts and len(set(parts)) == len(parts), entry["orderId"] + ": its blockers are " + repr(parts)
        for part_id in parts:
            orders, baskets = by_part.get(part_id, (0, 0))
            by_part[part_id] = (orders + 1, baskets + entry["remainingBaskets"])
    return [{"partId": part_id, "orders": orders, "baskets": baskets}
            for part_id, (orders, baskets) in sorted(by_part.items(), key=lambda item: (-item[1][0], item[0]))]


def catalogue_from_files():
    """Display names from the supplied files, as the wrapper gives them: customers, baskets, parts, suppliers."""
    products = nonempty(read_file("products.csv"), "products.csv")
    return {
        "customers": {row["ID"]: row["Name"] for row in nonempty(read_file("customers.csv"), "customers.csv")},
        "baskets": {row["ID"]: row["Name"] for row in products if row["Type"] != "Part"},
        "parts": {row["ID"]: row["Name"] for row in products if row["Type"] == "Part"},
        "suppliers": {row["ID"]: row["Name"] for row in nonempty(read_file("suppliers.csv"), "suppliers.csv")},
    }


def turned(value):
    """The same document with every array and the keys of every object in reverse order."""
    if isinstance(value, dict):
        return {key: turned(value[key]) for key in reversed(list(value))}
    if isinstance(value, list):
        return [turned(item) for item in reversed(value)]
    return value


# The bundle's frame.

def test_the_shortage_bundle_answers_with_the_bundle_and_the_effects_it_computed(board):
    import contrast_engine

    result = canes_result()
    assert set(result) == {"bundle", "computedEffects"}
    bundle = result["bundle"]
    assert set(bundle) == BUNDLE_KEYS
    plan = plan_result(friday_text())
    compare({"bundleSchema": "contrast-evidence/1", "kind": SHORTAGE, "subjectId": CANES,
             "planningDate": board["planningDate"], "rulesHash": plan["rulesHash"],
             "engineVersion": contrast_engine.version()},
            {key: bundle[key] for key in ("bundleSchema", "kind", "subjectId", "planningDate", "rulesHash",
                                          "engineVersion")},
            "the bundle's frame")
    assert bundle["rulesHash"] == canonical.rules_hash(friday()["settings"], contrast_engine.version())


def test_the_bundle_hash_is_the_digest_of_the_bundle_without_it():
    bundle = canes_result()["bundle"]
    assert len(bundle["bundleHash"]) == 64 and set(bundle["bundleHash"]) <= set("0123456789abcdef")
    assert bundle["bundleHash"] == canonical.digest(without(bundle, "bundleHash"))


def test_facts_are_sorted_by_id_and_each_is_listed_in_exactly_one_section():
    bundle = canes_result()["bundle"]
    facts = nonempty(bundle["facts"], "the bundle's facts")
    ids = [fact["factId"] for fact in facts]
    assert ids == sorted(set(ids)), "facts are not sorted by id, or an id appears twice"
    for fact in facts:
        assert fact["type"] in FACT_KEY or fact["type"] == "supplier", fact["factId"] + ": unknown type"
        if fact["type"] == "supplier":
            key = fact["supplierId"] + "/" + fact["target"]
        else:
            key = fact[FACT_KEY[fact["type"]]]
        assert fact["factId"] == fact["type"] + ":" + key, fact["factId"] + " does not name its own key " + repr(key)
    assert set(bundle["sections"]) == SECTION_KEYS
    listed = [fact_id for section in sorted(SECTION_KEYS) for fact_id in bundle["sections"][section]]
    assert sorted(listed) == ids, "the sections do not list every fact exactly once"
    assert bundle["sections"]["lines"] == []


def test_each_section_lists_the_facts_of_its_type():
    bundle = canes_result()["bundle"]
    facts = index(bundle["facts"], "factId", "facts")
    for section in sorted(SECTION_KEYS):
        types = {facts[fact_id]["type"] for fact_id in bundle["sections"][section]}
        assert types <= SECTION_TYPES[section], section + " lists " + repr(sorted(types))
    counts = {section: len(bundle["sections"][section]) for section in ("shortage", "parts", "options", "rules")}
    assert counts == {"shortage": 1, "parts": 1, "options": len(OPTIONS), "rules": len(RULE_NAMES)}


def test_the_rule_facts_are_the_settings_of_the_rules_hash(board):
    bundle = canes_result()["bundle"]
    settings = friday()["settings"]
    assert settings["planningDate"] == board["planningDate"]
    rules = fact_index(bundle, "rule", "name")
    compare({name: {"factId": "rule:" + name, "type": "rule", "name": name, "value": settings[name]}
             for name in RULE_NAMES}, rules, "the rule facts")
    assert section_keys(bundle, "rules", "name") == sorted(RULE_NAMES)


# The part, the shortage and the stock behind it.

def test_the_part_fact_is_the_plans_part_row_with_its_name(board):
    bundle = canes_result()["bundle"]
    row = index(plan_result(friday_text())["parts"], "partId", "the plan's parts")[CANES]
    part = fact_index(bundle, "part", "partId")
    assert_same_keys([CANES], part, "the part facts")
    compare(dict(row, factId="part:" + CANES, type="part", name=None), part[CANES], "the canes' part fact")
    want = index(board["parts"], "part", "board.json parts")[CANES]
    got = part[CANES]
    compare({"onHand": want["onHand"], "eligible": want["eligibleUnitsV1"], "demandOpen": want["demandAllOpen"],
             "demandDueNow": want["demandCommittedOnOrBeforeP"], "ordersBlocked": want["blockedOrdersWhereBlocker"],
             "ordersOnlyBlocker": want["blockedOrdersWhereOnlyBlocker"]},
            {"onHand": got["stock"]["onHand"], "eligible": got["stock"]["eligible"], "demandOpen": got["demandOpen"],
             "demandDueNow": got["demandDueNow"], "ordersBlocked": got["ordersBlocked"],
             "ordersOnlyBlocker": got["ordersOnlyBlocker"]},
            "the canes' part fact against board.json")


def test_the_shortage_fact_carries_the_episode_and_the_canes_shortage(extras):
    bundle = canes_result()["bundle"]
    stored = index(extras["shortageFriday"], "part", "extras.json shortageFriday")[CANES]
    row = index(plan_result(friday_text())["parts"], "partId", "the plan's parts")[CANES]
    shortage = fact_index(bundle, "shortage", "episodeId")
    assert_same_keys([CONTEXT["episodeId"]], shortage, "the shortage facts")
    fact = shortage[CONTEXT["episodeId"]]
    assert set(fact) == SHORTAGE_FIELDS | FACT_FRAME
    picked = [option for option in facts_of(bundle, "option") if option["rulesPick"] is True]
    assert len(picked) == 1, "options marked as the rules' pick: " + str(len(picked))
    compare({"factId": "shortage:" + CONTEXT["episodeId"], "type": "shortage", "episodeId": CONTEXT["episodeId"],
             "partId": CANES, "episodeState": CONTEXT["episodeState"], "ordersBlocked": stored["ordersBlocked"],
             "shortageByDueGroup": stored["ordersByDueGroup"], "unitsShort": stored["unitsShort"],
             "decisionDigest": row["decisionDigest"], "rulesPick": picked[0]["optionId"]},
            fact, "the shortage fact")
    assert bundle["sections"]["shortage"] == ["shortage:" + CONTEXT["episodeId"]]


def test_the_lot_facts_are_every_lot_of_the_canes_in_first_to_expire_order(board, extras):
    bundle = canes_result()["bundle"]
    stored = index(extras["demonstrationOrder"]["parts"], "part", "the demonstration order's parts")[CANES]
    want = index(stored["lots"], "lotId", "the canes' lots in extras.json")
    # The Friday input holds no receipt and no reservation, so every lot is supplied and its free
    # quantity at the start is all of it that is free.
    assert friday()["receipts"] == [] and friday()["reservations"] == []
    assert_same_keys([lot["lotId"] for lot in friday()["lots"] if lot["partId"] == CANES], want,
                     "the canes' lots of the input")
    planning, boundary = board["planningDate"], board["summary"]["stock"]["boundaryDate"]
    lots = fact_index(bundle, "lot", "lotId")
    assert_same_keys(want, lots, "the canes' lot facts")
    for fact in lots.values():
        assert set(fact) == LOT_FIELDS | FACT_FRAME, fact["factId"] + ": " + repr(sorted(fact))
    compare({lot_id: {"factId": "lot:" + lot_id, "type": "lot", "lotId": lot_id, "partId": CANES,
                      "lotKind": "supplied", "quantity": lot["quantity"], "freeQuantity": lot["freeAtStart"],
                      "expiry": lot["expiry"], "band": band_of(lot["expiry"], planning, boundary),
                      "receiptId": None, "simulated": False}
             for lot_id, lot in want.items()}, lots, "the canes' lot facts")
    # One lot of the canes is empty, and it is listed like the others.
    empty = [lot_id for lot_id, lot in want.items() if lot["quantity"] == 0]
    assert len(empty) == 1 and lots[empty[0]]["freeQuantity"] == 0
    first_to_expire = [lot["lotId"] for lot in sorted(want.values(), key=lambda lot: (lot["expiry"], lot["lotId"]))]
    assert section_keys(bundle, "lots", "lotId") == first_to_expire
    assert facts_of(bundle, "receipt") == []
    # The bundle and the figures read a lot's band and free quantity from one place.
    figures = index(ok_result("figures_json", friday_text())["lots"], "lotId", "the figures' lots")
    compare({lot_id: without(fact, "factId", "type") for lot_id, fact in lots.items()},
            {lot_id: figures.get(lot_id) for lot_id in lots}, "the lot facts against the figures' lots")


def test_the_order_facts_are_the_canes_shortage_orders_due_within_seven_days(board, extras):
    bundle = canes_result()["bundle"]
    stored = index(extras["shortageFriday"], "part", "extras.json shortageFriday")[CANES]
    plan_orders = index(plan_result(friday_text())["orders"], "orderId", "the plan's orders")
    board_orders = index(board["orders"], "id", "board.json orders")
    # The reference lists every order short of canes; the bundle lists those due within seven days
    # and counts the later ones in the shortage fact only.
    shortage_ids = nonempty(stored["orderIds"], "the canes' shortage orders")
    assert len(shortage_ids) == len(set(shortage_ids)) == stored["ordersBlocked"]
    assert set(shortage_ids) <= set(plan_orders)
    wanted = [order_id for order_id in shortage_ids if plan_orders[order_id]["dueGroup"] in SHORT_DUE_GROUPS]
    orders = fact_index(bundle, "order", "orderId")
    assert_same_keys(wanted, orders, "the order facts")
    by_group = {group: 0 for group in SHORT_DUE_GROUPS}
    for fact in orders.values():
        by_group[fact["dueGroup"]] += 1
    compare({group: stored["ordersByDueGroup"][DUE_GROUP_KEYS[group]] for group in SHORT_DUE_GROUPS}, by_group,
            "order facts by due group")
    expected = {}
    for order_id in wanted:
        order = board_orders[order_id]
        blockers = [b for b in order["blockers"] if b["part"] == CANES]
        assert len(blockers) == 1, order_id + ": canes blockers in board.json: " + str(len(blockers))
        blocker = blockers[0]
        expected[order_id] = {
            "factId": "order:" + order_id, "type": "order", "orderId": order_id, "customerId": order["customerId"],
            "name": None, "status": order["status"], "placedDate": order["placed"],
            "requestedShipDate": order["requested"], "committedShipDate": order["committed"],
            "dueGroup": plan_orders[order_id]["dueGroup"], "position": order["position"], "state": board_state(order),
            "shipDateForPlanning": order["proposedShipDate"], "boundary": order["expiryBoundary"],
            "remainingBaskets": order["remainingBaskets"],
            # board.json's primary blocker follows another rule, so the plan's is the one expected.
            "primaryBlocker": plan_orders[order_id]["primaryBlocker"],
            "needed": blocker["needed"], "shortfall": blocker["shortfall"], "cause": BOARD_CAUSES[blocker["cause"]]}
    compare(expected, orders, "the order facts")
    in_queue_order = sorted(wanted, key=lambda order_id: board_orders[order_id]["position"])
    assert section_keys(bundle, "order", "orderId") == in_queue_order


# What is expected, which is not stock.

def test_the_shipment_facts_are_the_canes_undelivered_shipments(board):
    bundle = canes_result()["bundle"]
    planning = board["planningDate"]
    want = index(canes_shipments(board), "shipment", "the canes' shipments")
    shipments = fact_index(bundle, "shipment", "shipmentId")
    assert_same_keys(want, shipments, "the shipment facts")
    expected = {}
    for shipment_id, shipment in want.items():
        expected[shipment_id] = {
            "factId": "shipment:" + shipment_id, "type": "shipment", "shipmentId": shipment_id,
            "supplierId": shipment["supplierId"], "name": None, "status": shipment["status"],
            "shipDate": shipment["shipDate"], "eta": shipment["eta"], "requestedDelivery": shipment["requested"],
            "committedDelivery": shipment["committed"],
            "lines": [{"partId": part, "quantity": qty}
                      for part, qty in sorted((line["part"], line["qty"]) for line in shipment["lines"])],
            "pastCommitted": shipment["pastCommitted"], "pastEta": shipment["pastEta"],
            "overdue": shipment["pastCommitted"],
            # The reference holds the dates and the flags; the days past are the planning date minus the date.
            "daysPastCommitted": days_past(planning, shipment["committed"], shipment["pastCommitted"]),
            "daysPastEta": days_past(planning, shipment["eta"], shipment["pastEta"]),
            "received": False, "receiptId": None, "stock": False}
    compare(expected, shipments, "the shipment facts")


@pytest.mark.parametrize("basis", [PAST_COMMITTED, PAST_ETA])
def test_the_inbound_and_effect_sections_follow_the_effect_set_order(board, basis):
    bundle = canes_result(basis)["bundle"]
    order = set_order(canes_shipments(board), BASIS_FLAG[basis])
    if basis == PAST_COMMITTED:
        assert [shipment_id[:8] for shipment_id in order] == list(CANES_SET_ORDER)
    assert section_keys(bundle, "inbound", "shipmentId") == order
    assert section_keys(bundle, "effects", "shipmentId") == order
    overdue = {s["shipmentId"]: s["overdue"] for s in facts_of(bundle, "shipment")}
    assert overdue == {s["shipment"]: s[BASIS_FLAG[basis]] for s in canes_shipments(board)}


def test_the_supplier_facts_are_both_records_of_each_shipments_supplier(board):
    bundle = canes_result()["bundle"]
    reference = index(board["suppliers"], "supplierId", "board.json suppliers")
    figures = index(ok_result("figures_json", friday_text())["suppliers"]["suppliers"], "supplierId",
                    "the figures' suppliers")
    supplier_ids = sorted({s["supplierId"] for s in canes_shipments(board) if s["supplierId"] is not None})
    nonempty(supplier_ids, "the suppliers of the canes' shipments")
    expected = {}
    for supplier_id in supplier_ids:
        for target, on_time in (("requested", "onTimeVsRequested"), ("committed", "onTimeVsCommitted")):
            expected[supplier_id + "/" + target] = {
                "factId": "supplier:" + supplier_id + "/" + target, "type": "supplier", "supplierId": supplier_id,
                "name": None, "target": target, "onTime": reference[supplier_id][on_time],
                "delivered": reference[supplier_id]["delivered"],
                # The reference holds one date range for all suppliers; each supplier's is the figures' record.
                "firstDelivery": figures[supplier_id]["firstDelivery"],
                "lastDelivery": figures[supplier_id]["lastDelivery"], "convention": "on_or_before"}
    suppliers = {fact["supplierId"] + "/" + fact["target"]: fact for fact in facts_of(bundle, "supplier")}
    for fact in nonempty(suppliers.values(), "the supplier facts"):
        assert set(fact) == SUPPLIER_FIELDS | FACT_FRAME, fact["factId"]
    compare(expected, suppliers, "the supplier facts")
    assert [fact_id.split(":", 1)[1] for fact_id in bundle["sections"]["suppliers"]] == [
        supplier_id + "/" + target for supplier_id in supplier_ids for target in ("requested", "committed")]


# The options.

@pytest.mark.parametrize("basis", [PAST_COMMITTED, PAST_ETA])
def test_the_dock_is_asked_about_todays_canes_and_the_supplier_chased_about_the_most_overdue(board, extras, basis):
    bundle = canes_result(basis)["bundle"]
    shipments = canes_shipments(board)
    effects = canes_effects(board, extras)
    expected = expected_options(shipments, BASIS_FLAG[basis], effects)
    # The 117 packs expected on the planning date make the 3 orders due now ready and no ready order short, the only
    # such shipment: the dock is asked about it. The supplier is chased, under either basis, about the 440 packs
    # overdue by both dates, whose receipt would make ready orders short (9 when the last day is too soon, 10 when it
    # counts: the reference's own figure).
    assert expected["ask_dock"]["legal"] is True
    assert expected["ask_dock"]["shipmentId"] == TODAYS_CANES
    assert expected["chase_supplier"]["shipmentId"] == OVERDUE_CANES
    todays, late = effects[TODAYS_CANES], effects[OVERDUE_CANES]
    assert (canes_quantity(index(shipments, "shipment", "the canes' shipments")[TODAYS_CANES]), todays["ordersLost"],
            todays["gainedByDueGroup"]["overdue"] + todays["gainedByDueGroup"]["today"]) == (117, 0, 3)
    assert late["ordersLost"] == next(row["whatItFrees"]["ordersLost"] for row in board["inbound"]
                                      if row["shipment"] == OVERDUE_CANES) > 0
    assert [shipment_id for shipment_id, effect in sorted(effects.items()) if effect["ordersLost"] == 0] == [TODAYS_CANES]
    options = fact_index(bundle, "option", "optionId")
    assert_same_keys(expected, options, "the option facts")
    for fact in options.values():
        assert set(fact) == OPTION_FIELDS | FACT_FRAME, fact["factId"]
    compare({option: dict(record, factId="option:" + option, type="option") for option, record in expected.items()},
            options, "the option facts")
    assert section_keys(bundle, "options", "optionId") == [option for option, _ in OPTIONS]
    shortage = facts_of(bundle, "shortage")
    assert len(shortage) == 1 and shortage[0]["rulesPick"] == "ask_dock"


def without_shipment(document, shipment_id):
    """document without one undelivered shipment; no other shipment's effect changes, since none of them is stock."""
    before = len(document["inbound"])
    document["inbound"] = [s for s in document["inbound"] if s["shipmentId"] != shipment_id]
    assert len(document["inbound"]) == before - 1, shipment_id
    return document


def test_with_no_shipment_that_harms_no_order_the_dock_is_asked_about_the_largest_overdue_one(board, extras):
    document = without_shipment(friday(), TODAYS_CANES)
    shipments = [s for s in canes_shipments(board) if s["shipment"] != TODAYS_CANES]
    effects = {shipment_id: effect for shipment_id, effect in canes_effects(board, extras).items()
               if shipment_id != TODAYS_CANES}
    # Every other receipt would make a ready order short.
    assert all(effect["ordersLost"] > 0 for effect in nonempty(list(effects.values()), "the other effects"))
    expected = expected_options(shipments, "pastCommitted", effects)
    assert expected["ask_dock"] == {"optionId": "ask_dock", "letter": "A", "legal": True,
                                    "shipmentId": OVERDUE_CANES, "rulesPick": True}
    assert expected["chase_supplier"]["shipmentId"] == OVERDUE_CANES
    bundle = bundle_result(json.dumps(document))["bundle"]
    compare(expected, option_records(bundle), "the options with no shipment that harms no order")
    # The engine's own effects say the same of every shipment left.
    assert all(fact["computed"] and fact["ordersLost"] > 0 for fact in facts_of(bundle, "effect"))


def canes_copy(document, shipment_id, eta, quantity=None):
    """A second shipment like today's canes in document, under another id, expected on eta."""
    original = index(document["inbound"], "shipmentId", "the input's inbound")[TODAYS_CANES]
    copy_ = copy.deepcopy(original)
    copy_["shipmentId"], copy_["eta"] = shipment_id, eta
    if quantity is not None:
        assert len(copy_["lines"]) == 1
        copy_["lines"][0]["quantity"] = type(copy_["lines"][0]["quantity"])(quantity)
    document["inbound"].append(copy_)
    return copy_


def due_now_gained(fact):
    return fact["gainedByDueGroup"]["overdue"] + fact["gainedByDueGroup"]["today"]


@pytest.mark.parametrize("other_id, eta, named", [
    # Expected a day before today's canes: the copy is asked about.
    ("ffffffff-0000-4000-8000-000000000001", "2026-12-10 09:00:00", "ffffffff-0000-4000-8000-000000000001"),
    # Expected a day after: today's canes are, though the copy's id is lower.
    ("00000000-0000-4000-8000-000000000001", "2026-12-12 09:00:00", TODAYS_CANES),
    # Expected on the same day, whatever the time of day: the lower id.
    ("00000000-0000-4000-8000-000000000001", "2026-12-11 18:00:00", "00000000-0000-4000-8000-000000000001"),
    ("ffffffff-0000-4000-8000-000000000001", "2026-12-11 06:00:00", TODAYS_CANES),
    # With no expected date the copy comes after every shipment that has one.
    ("00000000-0000-4000-8000-000000000001", None, TODAYS_CANES),
])
def test_of_two_shipments_that_free_as_many_orders_due_now_the_one_expected_first_is_asked_about(other_id, eta, named):
    document = friday()
    canes_copy(document, other_id, eta)
    bundle = bundle_result(json.dumps(document))["bundle"]
    effects = fact_index(bundle, "effect", "shipmentId")
    assert len(effects) <= EFFECT_LIMIT
    # Each alone makes the same orders due now ready and no ready order short.
    for shipment_id in (TODAYS_CANES, other_id):
        assert (effects[shipment_id]["computed"], effects[shipment_id]["ordersLost"]) == (True, 0), shipment_id
    assert due_now_gained(effects[TODAYS_CANES]) == due_now_gained(effects[other_id]) == 3
    options = option_records(bundle)
    assert options["ask_dock"] == {"optionId": "ask_dock", "letter": "A", "legal": True, "shipmentId": named,
                                   "rulesPick": True}
    assert options["chase_supplier"]["shipmentId"] == OVERDUE_CANES


def test_of_two_shipments_that_harm_no_order_the_one_that_frees_the_most_orders_due_now_is_asked_about():
    document = friday()
    # A smaller shipment expected a day earlier, with the lower id: enough for some of the orders due now, not all.
    small = "00000000-0000-4000-8000-000000000002"
    canes_copy(document, small, "2026-12-10 09:00:00", quantity=SMALL_CANES)
    bundle = bundle_result(json.dumps(document))["bundle"]
    effects = fact_index(bundle, "effect", "shipmentId")
    assert (effects[small]["computed"], effects[small]["ordersLost"]) == (True, 0)
    assert 0 < due_now_gained(effects[small]) < due_now_gained(effects[TODAYS_CANES]) == 3
    options = option_records(bundle)
    assert options["ask_dock"]["shipmentId"] == TODAYS_CANES and options["ask_dock"]["rulesPick"] is True


def test_with_no_overdue_shipment_the_dock_is_asked_only_about_a_shipment_that_harms_no_order(board, extras):
    document = friday()
    shipments = copy.deepcopy(canes_shipments(board))
    late = [s for s in shipments if s["pastCommitted"]]
    nonempty(late, "the canes' shipments past their committed date")
    # Each late shipment is given a committed date after the planning date, so none is overdue.
    moved = "2026-12-20 09:00:00"
    for shipment in late:
        shipment["committed"], shipment["pastCommitted"] = moved, False
    inbound = index(document["inbound"], "shipmentId", "the input's inbound")
    for shipment in late:
        inbound[shipment["shipment"]]["committedDelivery"] = moved
    effects = canes_effects(board, extras)
    # Today's canes harm no order, so the dock is still asked, about them; the chase names the earliest promised.
    expected = expected_options(shipments, "pastCommitted", effects)
    assert expected["ask_dock"]["legal"] is True and expected["ask_dock"]["shipmentId"] == TODAYS_CANES
    assert expected["chase_supplier"]["shipmentId"] not in (None, TODAYS_CANES)
    bundle = bundle_result(json.dumps(document))["bundle"]
    compare(expected, option_records(bundle), "the options with nothing overdue")
    assert facts_of(bundle, "shortage")[0]["rulesPick"] == "ask_dock"
    # Without today's canes no receipt is harmless and nothing is overdue: the dock is not an option.
    without_shipment(document, TODAYS_CANES)
    expected = expected_options([s for s in shipments if s["shipment"] != TODAYS_CANES], "pastCommitted",
                                {shipment_id: effect for shipment_id, effect in effects.items()
                                 if shipment_id != TODAYS_CANES})
    assert expected["ask_dock"]["legal"] is False and expected["chase_supplier"]["shipmentId"] is not None
    bundle = bundle_result(json.dumps(document))["bundle"]
    compare(expected, option_records(bundle), "the options with nothing overdue and no harmless receipt")
    assert facts_of(bundle, "shortage")[0]["rulesPick"] == "chase_supplier"


# The conditional effects.

def test_every_effect_of_the_canes_is_computed_with_the_reference_figures(board, extras):
    bundle = canes_result()["bundle"]
    board_inbound = index(board["inbound"], "shipment", "board.json inbound")
    want = {s["shipment"]: without(reference_effect(board, extras, s["shipment"]), "gained", "lost")
            for s in canes_shipments(board)}
    effects = fact_index(bundle, "effect", "shipmentId")
    assert_same_keys(want, effects, "the effect facts")
    assert len(effects) <= EFFECT_LIMIT
    for fact in effects.values():
        assert set(fact) == EFFECT_FIELDS | FACT_FRAME, fact["factId"] + ": " + repr(sorted(fact))
    compare({shipment_id: dict(effect, factId="effect:" + shipment_id, type="effect")
             for shipment_id, effect in want.items()}, effects, "the effect facts")
    # board.json writes the same six counts as what a shipment frees, for the shipments it gives them for.
    freeing = nonempty([shipment_id for shipment_id in sorted(want)
                        if board_inbound[shipment_id]["whatItFrees"] is not None], "shipments with what they free")
    compare({shipment_id: board_inbound[shipment_id]["whatItFrees"] for shipment_id in freeing},
            {shipment_id: {count: effects[shipment_id][count] for count in EFFECT_COUNTS[:6]}
             for shipment_id in freeing},
            "the effects' counts against board.json")


def test_the_computed_effects_carry_the_gained_and_lost_orders_in_queue_order(board, extras):
    result = canes_result()
    order = set_order(canes_shipments(board), "pastCommitted")
    computed = nonempty(result["computedEffects"], "the computed effects")
    assert [effect["shipmentId"] for effect in computed] == order
    compare({shipment_id: reference_effect(board, extras, shipment_id) for shipment_id in order},
            {effect["shipmentId"]: effect for effect in computed}, "the computed effects")
    # Each effect fact is its computed effect without the two order lists.
    facts = fact_index(result["bundle"], "effect", "shipmentId")
    compare({effect["shipmentId"]: dict(without(effect, "gained", "lost"), factId="effect:" + effect["shipmentId"],
                                        type="effect") for effect in computed},
            facts, "the effect facts against the computed effects")


def test_each_effect_fact_says_what_the_orders_it_costs_become_short_of(board, extras):
    bundle = canes_result()["bundle"]
    order = set_order(canes_shipments(board), "pastCommitted")
    facts = fact_index(bundle, "effect", "shipmentId")
    assert_same_keys(order, facts, "the effect facts")
    for fact in facts.values():
        assert set(fact) == EFFECT_FIELDS | FACT_FRAME, fact["factId"] + ": " + repr(sorted(fact))
    stored = index(extras["effects"], "shipmentId", "extras.json effects")
    want = {shipment_id: lost_by_part(stored[shipment_id]["lost"]) for shipment_id in order}
    compare(want, {shipment_id: facts[shipment_id]["lostByPart"] for shipment_id in order},
            "what the orders each effect costs become short of")
    # The overdue cane shipment costs orders, and the reference has every one of them short of gingerbread.
    assert stored[OVERDUE_CANES]["ordersLost"] > 0
    named = want[OVERDUE_CANES]
    assert [entry["partId"] for entry in named] == [GINGERBREAD], named
    lost = next(row["whatItFrees"]["ordersLost"] for row in board["inbound"] if row["shipment"] == OVERDUE_CANES)
    assert named[0]["orders"] == stored[OVERDUE_CANES]["ordersLost"] == lost, named
    assert named[0]["baskets"] == stored[OVERDUE_CANES]["basketsLost"], named


def test_effects_passed_in_are_used_and_only_the_others_are_computed():
    first = canes_result()
    computed = nonempty(first["computedEffects"], "the computed effects")
    again = bundle_result(friday_text(), request(effects=list(reversed(computed))))
    assert again["computedEffects"] == []
    assert canonical.canonical_text(again["bundle"]) == canonical.canonical_text(first["bundle"])
    given = computed[:3]
    partly = bundle_result(friday_text(), request(effects=given))
    assert partly["computedEffects"] == computed[3:]
    assert canonical.canonical_text(partly["bundle"]) == canonical.canonical_text(first["bundle"])


def test_an_effect_passed_in_is_taken_as_it_is():
    first = canes_result()
    computed = nonempty(first["computedEffects"], "the computed effects")
    changed = dict(computed[0], ordersGained=computed[0]["ordersGained"] + 1)
    result = bundle_result(friday_text(), request(effects=[changed]))
    assert result["computedEffects"] == computed[1:]
    fact = fact_index(result["bundle"], "effect", "shipmentId")[changed["shipmentId"]]
    assert fact["ordersGained"] == changed["ordersGained"]
    assert result["bundle"]["bundleHash"] != first["bundle"]["bundleHash"]


# Three more shipments of canes, committed after every other one, make the set thirteen long.
EXTRA_CANES = (("f0000000-0000-4000-8000-000000000001", "2027-02-01 09:00:00"),
               ("f0000000-0000-4000-8000-000000000002", "2027-02-02 09:00:00"),
               ("f0000000-0000-4000-8000-000000000003", "2027-02-03 09:00:00"))
EXTRA_QUANTITY = 10


def thirteen_shipments(board):
    document = friday()
    supplier = canes_shipments(board)[0]["supplierId"]
    for shipment_id, committed in EXTRA_CANES:
        document["inbound"].append({"shipmentId": shipment_id, "supplierId": supplier, "status": "Shipped",
                                    "shipDate": "2026-12-10 09:00:00", "eta": "2027-01-30 09:00:00",
                                    "requestedDelivery": committed, "committedDelivery": committed,
                                    "lines": [{"partId": CANES, "quantity": str(EXTRA_QUANTITY)}]})
    return json.dumps(document)


def test_more_than_twelve_shipments_leave_the_rest_listed_but_not_computed(board):
    result = bundle_result(thirteen_shipments(board))
    bundle = result["bundle"]
    order = set_order(canes_shipments(board), "pastCommitted") + [shipment_id for shipment_id, _ in EXTRA_CANES]
    assert len(order) == EFFECT_LIMIT + 1
    assert section_keys(bundle, "inbound", "shipmentId") == order
    assert section_keys(bundle, "effects", "shipmentId") == order
    assert [effect["shipmentId"] for effect in result["computedEffects"]] == order[:EFFECT_LIMIT]
    effects = fact_index(bundle, "effect", "shipmentId")
    for shipment_id in order[:EFFECT_LIMIT]:
        assert effects[shipment_id]["computed"] is True, shipment_id
        assert all(type(effects[shipment_id][count]) is int for count in EFFECT_COUNTS), shipment_id
    # A computed effect keeps its hypothetical lots: an added shipment's is its one line of canes.
    for shipment_id, _ in EXTRA_CANES[:-1]:
        assert shipment_id in order[:EFFECT_LIMIT], shipment_id
        assert effects[shipment_id]["hypotheticalLots"] == [
            {"lotId": "hypo." + shipment_id + "." + CANES, "partId": CANES, "quantity": EXTRA_QUANTITY}], shipment_id
    last = order[-1]
    # An effect that was not computed carries no hypothetical lots, as it carries no figures.
    compare({"factId": "effect:" + last, "type": "effect", "shipmentId": last, "label": "conditional",
             "labelText": LABEL_TEXT, "computed": False, "hypotheticalLots": None,
             "gainedByDueGroup": None, "lostByDueGroup": None, "lostByPart": None,
             **{count: None for count in EFFECT_COUNTS}},
            effects[last], "the effect past the twelfth")
    # Shipments are expected, never stock: the ten known effects are unchanged by the three added.
    known = fact_index(canes_result()["bundle"], "effect", "shipmentId")
    compare(known, {shipment_id: effects[shipment_id] for shipment_id in known}, "the ten known effects")


def test_an_effect_passed_in_for_a_shipment_past_the_twelfth_is_ignored(board):
    text = thirteen_shipments(board)
    plain = bundle_result(text)
    last = EXTRA_CANES[-1][0]
    groups = {"overdue": 0, "today": 0, "next7Days": 0, "later": 0}
    hypothetical = [{"lotId": "hypo." + last + "." + CANES, "partId": CANES, "quantity": EXTRA_QUANTITY}]
    effect = {"shipmentId": last, "label": "conditional", "labelText": LABEL_TEXT, "computed": True,
              "hypotheticalLots": hypothetical, "gainedByDueGroup": dict(groups), "lostByDueGroup": dict(groups),
              "gained": [], "lost": [], "lostByPart": [], **{count: 0 for count in EFFECT_COUNTS}}
    given = bundle_result(text, request(effects=[effect]))
    assert canonical.canonical_text(given) == canonical.canonical_text(plain)


def test_an_effect_for_a_shipment_outside_the_bundle_is_a_bad_request(board, extras):
    outside = sorted(s["shipment"] for s in board["inbound"] if all(line["part"] != CANES for line in s["lines"]))
    effect = reference_effect(board, extras, nonempty(outside, "shipments with no canes")[0])
    error = refusal("bundle_json", friday_text(), request(effects=[effect]))
    assert error["code"] == "bad_request", error


# Equal bytes.

CHILD = r'''
import json
import sys

sys.path.insert(0, sys.argv[1])
import contrast_engine

pair = json.loads(sys.stdin.buffer.read().decode("utf-8"))
sys.stdout.buffer.write(contrast_engine.bundle_json(pair["input"], pair["request"]).encode("utf-8"))
'''


def test_two_runs_and_a_clean_interpreter_give_equal_bytes():
    text, asked = friday_text(), request()
    first = entry("bundle_json")(text, asked)
    second = entry("bundle_json")(text, asked)
    assert json.loads(first)["ok"] is True
    assert first == second == call("bundle_json", text, asked)
    # An interpreter with an empty environment, isolated from the script folder and user site.
    done = subprocess.run(["env", "-i", sys.executable, "-I", "-c", CHILD, str(PYTHON_DIR)],
                          input=json.dumps({"input": text, "request": asked}).encode("utf-8"),
                          capture_output=True, timeout=CHILD_TIMEOUT_SECONDS)
    assert done.returncode == 0, "the child failed: " + done.stderr.decode("utf-8", "replace")[-2000:]
    assert done.stdout == first.encode("utf-8")


def test_reversed_input_gives_equal_bytes():
    document = friday()
    changed = turned(document)
    assert changed["inbound"][0] != document["inbound"][0] and list(changed) != list(document)
    assert call("bundle_json", json.dumps(changed), request()) == call("bundle_json", friday_text(), request())
    assert json.loads(call("bundle_json", friday_text(), request()))["ok"] is True


# Names.

def test_names_come_from_the_catalogue_and_a_missing_name_is_null(board):
    plain = canes_result()["bundle"]
    catalogue = catalogue_from_files()
    shipments = canes_shipments(board)
    suppliers = sorted({s["supplierId"] for s in shipments})
    assert len(suppliers) > 1
    left_out = suppliers[-1]
    del catalogue["suppliers"][left_out]
    document = friday()
    document["catalogue"] = catalogue
    bundle = bundle_result(json.dumps(document))["bundle"]
    part_names = index(board["parts"], "part", "board.json parts")
    customers = index(board["orders"], "id", "board.json orders")
    supplier_names = index(board["suppliers"], "supplierId", "board.json suppliers")
    inbound = index(board["inbound"], "shipment", "board.json inbound")
    expected, got = {}, {}
    for fact in nonempty([f for f in bundle["facts"] if "name" in f and f["type"] != "rule"], "facts with a name"):
        if fact["type"] == "part":
            want = part_names[fact["partId"]]["name"]
        elif fact["type"] == "order":
            want = customers[fact["orderId"]]["customerName"]
        elif fact["type"] == "shipment":
            want = None if fact["supplierId"] == left_out else inbound[fact["shipmentId"]]["supplier"]
        else:
            want = None if fact["supplierId"] == left_out else supplier_names[fact["supplierId"]]["supplier"]
        expected[fact["factId"]], got[fact["factId"]] = want, fact["name"]
    assert {fact_id.split(":", 1)[0] for fact_id in expected} == {"part", "order", "shipment", "supplier"}
    compare(expected, got, "names from the catalogue")
    # Names are all the catalogue changes: the same facts and sections, and a different hash.
    assert [without(fact, "name") for fact in bundle["facts"]] == [without(fact, "name") for fact in plain["facts"]]
    assert bundle["sections"] == plain["sections"]
    assert bundle["bundleHash"] != plain["bundleHash"]


# Refusals.

@pytest.mark.parametrize("subject", ["PART002", "PART999"])
def test_a_part_that_is_not_short_or_not_in_the_input_is_not_found(extras, subject):
    # The reference holds a shortage for the canes alone.
    assert set(index(extras["shortageFriday"], "part", "extras.json shortageFriday")) == {CANES}
    error = refusal("bundle_json", friday_text(), request(subject=subject))
    assert error["code"] == "not_found", error


def bad_request_text(case, board, extras):
    effect = reference_effect(board, extras, "d9882c88-e199-4d8b-a7c6-42243814230c")
    asked = json.loads(request())
    if case == "no episode":
        asked["context"]["episodeId"] = None
    elif case == "an empty episode":
        asked["context"]["episodeId"] = ""
    elif case == "a key missing":
        del asked["effects"]
    elif case == "a key too many":
        asked["revision"] = 1
    elif case == "an unknown kind":
        asked["kind"] = "pallet"
    elif case == "an empty subject":
        asked["subjectId"] = ""
    elif case == "a subject that is a number":
        asked["subjectId"] = 1
    elif case == "a context key too many":
        asked["context"]["planId"] = None
    elif case == "effects that are not a list":
        asked["effects"] = {}
    elif case == "an effect with a fraction":
        asked["effects"] = [dict(effect, ordersGained=113.5)]
    elif case == "an effect with an exponent":
        text = json.dumps(dict(asked, effects=[effect]))
        assert '"stateChangedOther": 0' in text
        return text.replace('"stateChangedOther": 0', '"stateChangedOther": 0e0', 1)
    elif case == "two effects for one shipment":
        asked["effects"] = [effect, effect]
    elif case == "an effect without its lost orders":
        asked["effects"] = [without(effect, "lost")]
    elif case == "an effect not computed":
        asked["effects"] = [dict(effect, computed=False)]
    elif case == "a request that is not JSON":
        return "{"
    elif case == "a key given twice":
        text = json.dumps(asked)
        first = '{"kind": "shortage_decision"'
        return text.replace(first, first + ', "kind": "shortage_decision"', 1)
    else:
        raise AssertionError("no such case: " + case)
    return json.dumps(asked)


@pytest.mark.parametrize("case", [
    "no episode", "an empty episode", "a key missing", "a key too many", "an unknown kind", "an empty subject",
    "a subject that is a number", "a context key too many", "effects that are not a list", "an effect with a fraction",
    "an effect with an exponent", "two effects for one shipment", "an effect without its lost orders",
    "an effect not computed", "a request that is not JSON", "a key given twice"])
def test_a_malformed_request_is_a_bad_request(board, extras, case):
    text = bad_request_text(case, board, extras)
    assert text != request()
    error = refusal("bundle_json", friday_text(), text)
    assert error["code"] == "bad_request", error


@pytest.mark.parametrize("kind, subject", [("order", "00000000-0000-4000-8000-000000000000"), ("part", "PROD007"),
                                           ("part", "PART999")])
def test_an_order_or_part_the_plan_lacks_is_not_found(kind, subject):
    # A basket id is not a part, and an id no order has is not an order of the plan.
    error = refusal("bundle_json", friday_text(), request(subject=subject, kind=kind, context=dict(NULL_CONTEXT)))
    assert error["code"] == "not_found", error


# The order bundle of the demonstration order, Lakeview Supermarket's, and the other order and
# part bundles. Both kinds take the null pair as their context.

NULL_CONTEXT = {"episodeId": None, "episodeState": None}
DEMO = "ee05a91c-f442-4a86-847b-0d0cd7c277d9"
# An order far down the queue that waits for lasting stock of one part, with more than twelve
# shipments of that part on the way, and one of those shipments, which brings several parts.
LASTING = "63101d9c-87b8-4af1-828b-4295782b4bd2"
SEVERAL_PARTS = "b78908ef-5515-4f50-949d-a0eedda86a21"
ORDER_FACT_FIELDS = ORDER_FIELDS - {"needed", "shortfall", "cause"}
LINE_FIELDS = {"lineId", "orderId", "lineNumber", "basketId", "name", "ordered", "shipped", "remaining", "recipe"}
ORDER_PART_FIELDS = {"partId", "name", "needed", "eligibleFreeAtStart", "takenByEarlierOrders", "availableAtTurn",
                     "shortfall", "cause", "picks", "wouldPick"}
SKIP_FIELDS = {"orderId", "lotId", "reason", "freeQuantityAtStart", "freeQuantityAtTurn"}
ORDER_SECTIONS = ("order", "lines", "parts", "lots", "inbound", "effects", "suppliers", "rules")
PART_SECTIONS = ("parts", "lots", "inbound", "effects", "suppliers", "rules")
DECISION_TYPES = {"shortage", "order", "option"}


def kind_request(kind, subject, effects=()):
    return request(subject=subject, kind=kind, context=dict(NULL_CONTEXT), effects=effects)


def order_result(order_id=DEMO, effects=()):
    return bundle_result(friday_text(), kind_request("order", order_id, effects))


def fact_key(fact):
    if fact["type"] == "supplier":
        return fact["supplierId"] + "/" + fact["target"]
    if fact["type"] == "skip":
        return fact["orderId"] + "/" + fact["lotId"]
    if fact["type"] == "line":
        return fact["lineId"]
    return fact[FACT_KEY[fact["type"]]]


def check_frame(bundle, kind, subject, empty_sections):
    import contrast_engine

    assert set(bundle) == BUNDLE_KEYS
    compare({"bundleSchema": "contrast-evidence/1", "kind": kind, "subjectId": subject, "planningDate": FRIDAY,
             "rulesHash": plan_result(friday_text())["rulesHash"], "engineVersion": contrast_engine.version()},
            {key: bundle[key] for key in ("bundleSchema", "kind", "subjectId", "planningDate", "rulesHash",
                                          "engineVersion")}, "the " + kind + " bundle's frame")
    assert bundle["bundleHash"] == canonical.digest(without(bundle, "bundleHash"))
    facts = nonempty(bundle["facts"], "the bundle's facts")
    ids = [fact["factId"] for fact in facts]
    assert ids == sorted(set(ids)), "facts are not sorted by id, or an id appears twice"
    for fact in facts:
        assert fact["factId"] == fact["type"] + ":" + fact_key(fact), fact["factId"]
    assert set(bundle["sections"]) == SECTION_KEYS
    listed = [fact_id for section in sorted(SECTION_KEYS) for fact_id in bundle["sections"][section]]
    assert sorted(listed) == ids, "the sections do not list every fact exactly once"
    for section in empty_sections:
        assert bundle["sections"][section] == [], section
    rules = fact_index(bundle, "rule", "name")
    settings = friday()["settings"]
    compare({name: {"factId": "rule:" + name, "type": "rule", "name": name, "value": settings[name]}
             for name in RULE_NAMES}, rules, "the rule facts")
    assert section_keys(bundle, "rules", "name") == sorted(RULE_NAMES)


def demo_parts(extras):
    return index(extras["demonstrationOrder"]["parts"], "part", "the demonstration order's parts")


def first_to_expire(lots):
    return sorted(lots, key=lambda lot: (lot["expiry"] is None, lot["expiry"] or "", lot["lotId"]))


def would_pick(part_id, needed, lots):
    """What first-to-expire would take at the order's turn: the lots still free then, in order, until the need is met."""
    picks, left = [], needed
    for lot in first_to_expire(lots):
        if left == 0:
            break
        if lot["status"] == "candidate":
            take = min(left, lot["freeAtTurn"])
            picks.append({"partId": part_id, "lotId": lot["lotId"], "quantity": take, "lotKind": "supplied"})
            left -= take
    assert left == 0, part_id + ": the reference's candidates do not meet the need"
    return picks


def test_the_order_bundle_of_the_demonstration_order_has_the_frame_of_every_bundle():
    result = order_result()
    assert set(result) == {"bundle", "computedEffects"}
    check_frame(result["bundle"], "order", DEMO, ("shortage", "options"))
    types = {fact["type"] for fact in result["bundle"]["facts"]}
    assert types == {"rule", "order", "line", "part", "lot", "skip", "shipment", "supplier", "effect"}, types


def test_the_order_fact_is_the_order_in_the_queue_without_the_shortage_fields(board, extras):
    bundle = order_result()["bundle"]
    order = index(board["orders"], "id", "board.json orders")[DEMO]
    planned = index(plan_result(friday_text())["orders"], "orderId", "the plan's orders")[DEMO]
    stored = extras["demonstrationOrder"]
    facts = fact_index(bundle, "order", "orderId")
    assert_same_keys([DEMO], facts, "the order facts")
    assert set(facts[DEMO]) == ORDER_FACT_FIELDS | FACT_FRAME
    compare({"factId": "order:" + DEMO, "type": "order", "orderId": DEMO, "customerId": order["customerId"],
             "name": None, "status": order["status"], "placedDate": order["placed"],
             "requestedShipDate": order["requested"], "committedShipDate": order["committed"],
             "dueGroup": stored["dueGroup"], "position": stored["position"], "state": stored["state"],
             "shipDateForPlanning": stored["shipDate"], "boundary": stored["boundary"],
             "remainingBaskets": stored["remainingBaskets"], "primaryBlocker": planned["primaryBlocker"]},
            facts[DEMO], "the demonstration order's fact")
    assert planned["primaryBlocker"] == stored["primaryBlocker"]
    assert bundle["sections"]["order"] == ["order:" + DEMO]


def test_the_line_facts_are_the_orders_lines_with_their_recipes(extras):
    bundle = order_result()["bundle"]
    stored = nonempty(extras["demonstrationOrder"]["lines"], "the demonstration order's lines")
    line_ids = {line["lineNumber"]: line["lineId"] for line in friday()["orderLines"] if line["orderId"] == DEMO}
    assert sorted(line_ids) == sorted(line["lineNumber"] for line in stored)
    expected = {}
    for line in stored:
        line_id = line_ids[line["lineNumber"]]
        expected[line_id] = {
            "factId": "line:" + line_id, "type": "line", "lineId": line_id, "orderId": DEMO,
            "lineNumber": line["lineNumber"], "basketId": line["product"], "name": None, "ordered": line["ordered"],
            "shipped": line["shipped"], "remaining": line["remaining"],
            "recipe": [{"partId": row["part"], "perBasket": row["perUnit"]}
                       for row in sorted(nonempty(line["bom"], "a line's recipe"), key=lambda row: row["part"])]}
    lines = fact_index(bundle, "line", "lineId")
    for fact in lines.values():
        assert set(fact) == LINE_FIELDS | FACT_FRAME, fact["factId"]
    compare(expected, lines, "the line facts")
    assert section_keys(bundle, "lines", "lineId") == [line_ids[number] for number in sorted(line_ids)]


def test_each_part_fact_gives_the_part_at_the_orders_turn(extras):
    bundle = order_result()["bundle"]
    stored = demo_parts(extras)
    order = extras["demonstrationOrder"]
    assert order["state"] != "ready" and order["picks"] == []
    assert_same_keys(order["need"], stored, "the demonstration order's need and parts")
    blockers = index(order["blockers"], "part", "the demonstration order's blockers")
    assert friday()["receipts"] == []
    expected = {}
    for part_id, part in stored.items():
        blocker = blockers.get(part_id)
        expected[part_id] = {
            "factId": "part:" + part_id, "type": "part", "partId": part_id, "name": None,
            "needed": part["needed"], "eligibleFreeAtStart": part["eligibleFreeAtStart"],
            "takenByEarlierOrders": part["takenByEarlierOrders"], "availableAtTurn": part["availableAtTurn"],
            "shortfall": blocker["shortfall"] if blocker else 0, "cause": blocker["cause"] if blocker else None,
            "picks": None,
            # A blocker part has no list; a part that is met shows what first-to-expire would take.
            "wouldPick": None if blocker else would_pick(part_id, part["needed"], part["lots"])}
        assert part["eligibleFreeAtStart"] - part["availableAtTurn"] == part["takenByEarlierOrders"], part_id
    parts = fact_index(bundle, "part", "partId")
    for fact in parts.values():
        assert set(fact) == ORDER_PART_FIELDS | FACT_FRAME, fact["factId"]
    compare(expected, parts, "the part facts at the order's turn")
    for part_id, part in stored.items():
        first = parts[part_id]["wouldPick"][0]["lotId"] if parts[part_id]["wouldPick"] else None
        assert first == part["firstLotFirstToExpireWouldTake"], part_id
    # The blockers in the plan's order, the primary one first, then the parts that are met by id.
    planned = index(plan_result(friday_text())["orders"], "orderId", "the plan's orders")[DEMO]
    blocker_ids = [b["partId"] for b in nonempty(planned["blockers"], "the plan's blockers")]
    assert section_keys(bundle, "parts", "partId") == blocker_ids + sorted(set(stored) - set(blocker_ids))


def test_the_canes_skip_facts_are_the_lots_taken_by_earlier_orders_and_the_empty_lot(extras):
    bundle = order_result()["bundle"]
    canes = nonempty(demo_parts(extras)[CANES]["lots"], "the canes' lots at the order's turn")
    assert [lot for lot in canes if lot["status"] == "candidate"] == []
    reasons = {lot["status"] for lot in canes}
    assert reasons == {"taken_by_earlier_orders", "empty"}, reasons
    skips = {fact["lotId"]: fact for fact in facts_of(bundle, "skip") if fact["lotId"] in {lot["lotId"] for lot in canes}}
    for fact in skips.values():
        assert set(fact) == SKIP_FIELDS | FACT_FRAME, fact["factId"]
    compare({lot["lotId"]: {"factId": "skip:" + DEMO + "/" + lot["lotId"], "type": "skip", "orderId": DEMO,
                            "lotId": lot["lotId"], "reason": lot["status"], "freeQuantityAtStart": lot["freeAtStart"],
                            "freeQuantityAtTurn": lot["freeAtTurn"]} for lot in canes},
            skips, "the canes' skip facts")


def test_every_lot_passed_over_at_the_orders_turn_has_a_skip_fact(extras):
    bundle = order_result()["bundle"]
    expected = {lot["lotId"]: lot["status"] for part in demo_parts(extras).values()
                for lot in nonempty(part["lots"], part["part"] + "'s lots") if lot["status"] != "candidate"}
    compare(expected, {fact["lotId"]: fact["reason"] for fact in facts_of(bundle, "skip")},
            "the skip facts of every needed part")


def test_the_lot_facts_are_the_lots_behind_the_lists_and_the_skips_in_first_to_expire_order(extras):
    bundle = order_result()["bundle"]
    parts = fact_index(bundle, "part", "partId")
    skips = {fact["lotId"]: fact["factId"] for fact in facts_of(bundle, "skip")}
    listed = {pick["lotId"] for part in parts.values() for pick in (part["wouldPick"] or []) + (part["picks"] or [])}
    lots = fact_index(bundle, "lot", "lotId")
    assert_same_keys(listed | set(skips), lots, "the lot facts")
    figures = index(ok_result("figures_json", friday_text())["lots"], "lotId", "the figures' lots")
    compare({lot_id: without(fact, "factId", "type") for lot_id, fact in lots.items()},
            {lot_id: figures.get(lot_id) for lot_id in lots}, "the lot facts against the figures' lots")
    expected = []
    stored = demo_parts(extras)
    for part_id in section_keys(bundle, "parts", "partId"):
        for lot in first_to_expire(stored[part_id]["lots"]):
            if lot["lotId"] in lots:
                expected.append("lot:" + lot["lotId"])
                if lot["lotId"] in skips:
                    expected.append(skips[lot["lotId"]])
    assert bundle["sections"]["lots"] == expected
    assert facts_of(bundle, "receipt") == []


def test_the_order_bundle_holds_the_cane_shipments_and_their_suppliers_as_the_shortage_bundle_does(extras):
    bundle = order_result()["bundle"]
    decision = canes_result()["bundle"]
    want = [s["shipment"] for s in nonempty(extras["demonstrationOrder"]["inboundForBlockers"],
                                             "the demonstration order's inbound")]
    shipments = fact_index(bundle, "shipment", "shipmentId")
    assert_same_keys(want, shipments, "the order bundle's shipment facts")
    compare(fact_index(decision, "shipment", "shipmentId"), shipments, "the shipment facts against the shortage bundle")
    suppliers = sorted({s["supplierId"] for s in extras["demonstrationOrder"]["inboundForBlockers"]})
    got = {fact["supplierId"] + "/" + fact["target"]: fact for fact in facts_of(bundle, "supplier")}
    assert_same_keys([supplier + "/" + target for supplier in suppliers for target in ("requested", "committed")], got,
                     "the order bundle's supplier facts")
    compare({fact["supplierId"] + "/" + fact["target"]: fact for fact in facts_of(decision, "supplier")}, got,
            "the supplier facts against the shortage bundle")
    assert bundle["sections"]["inbound"] == decision["sections"]["inbound"]
    assert bundle["sections"]["suppliers"] == decision["sections"]["suppliers"]


def test_the_order_bundle_computes_the_ten_cane_effects_with_the_reference_figures(board, extras):
    result = order_result()
    order = set_order(canes_shipments(board), "pastCommitted")
    assert [shipment_id[:8] for shipment_id in order] == list(CANES_SET_ORDER)
    effects = fact_index(result["bundle"], "effect", "shipmentId")
    compare({shipment_id: dict(without(reference_effect(board, extras, shipment_id), "gained", "lost"),
                               factId="effect:" + shipment_id, type="effect") for shipment_id in order},
            effects, "the order bundle's effect facts")
    assert all(fact["computed"] is True for fact in effects.values())
    assert section_keys(result["bundle"], "effects", "shipmentId") == order
    compare({shipment_id: reference_effect(board, extras, shipment_id) for shipment_id in order},
            {effect["shipmentId"]: effect for effect in result["computedEffects"]}, "the computed effects")
    assert [effect["shipmentId"] for effect in result["computedEffects"]] == order


def test_the_demonstration_order_is_ready_under_the_effect_of_the_overdue_cane_shipment(extras):
    shipment_id = "d9882c88-e199-4d8b-a7c6-42243814230c"
    answer = ok_result("effect_json", friday_text(), json.dumps({"shipmentId": shipment_id}))
    # The effect's own lots, made as the allocation takes them: one per part of the shipment.
    made = [engine_lots.hypothetical_lot(shipment_id, lot["partId"], lot["quantity"])
            for lot in nonempty(answer["hypotheticalLots"], "the hypothetical lots")]
    run = allocate.allocation(clean_reading(friday()), hypothetical_lots=made)
    # A run with hypothetical lots is never a plan of record: the order's record is read as the run keeps it.
    planned = run.by_order[DEMO]
    stored = extras["demonstrationOrder"]["underEffectOfD9882c88"]
    assert planned["state"] == stored["state"] == "ready"
    compare({(pick["part"], pick["lot"]): {"quantity": pick["qty"], "lotKind": pick["kind"]}
             for pick in nonempty(stored["picks"], "the picks under the effect")},
            {(pick["partId"], pick["lotId"]): {"quantity": pick["quantity"], "lotKind": pick["lotKind"]}
             for pick in planned["picks"]}, "the demonstration order's picks under the effect")
    assert DEMO in {entry["orderId"] for entry in answer["gained"]}


# More than twelve shipments for an order's blocker.

def lasting_set(board):
    """The shipments of the order's one blocker part, in the effect set's order."""
    order = index(board["orders"], "id", "board.json orders")[LASTING]
    blockers = nonempty(order["blockers"], "the order's blockers")
    assert len(blockers) == 1 and blockers[0]["cause"] == "shelfLife"
    part_id = blockers[0]["part"]
    shipments = [s for s in board["inbound"] if any(line["part"] == part_id for line in s["lines"])]
    return set_order(nonempty(shipments, "the blocker's shipments"), "pastCommitted")


def test_an_order_with_more_than_twelve_shipments_computes_the_first_twelve_in_order(board, extras):
    result = order_result(LASTING)
    bundle = result["bundle"]
    check_frame(bundle, "order", LASTING, ("shortage", "options"))
    order = lasting_set(board)
    assert len(order) > EFFECT_LIMIT
    assert section_keys(bundle, "inbound", "shipmentId") == order
    assert section_keys(bundle, "effects", "shipmentId") == order
    assert [effect["shipmentId"] for effect in result["computedEffects"]] == order[:EFFECT_LIMIT]
    effects = fact_index(bundle, "effect", "shipmentId")
    expected = {}
    for shipment_id in order[:EFFECT_LIMIT]:
        expected[shipment_id] = dict(without(reference_effect(board, extras, shipment_id), "gained", "lost"),
                                     factId="effect:" + shipment_id, type="effect")
    for shipment_id in order[EFFECT_LIMIT:]:
        expected[shipment_id] = {"factId": "effect:" + shipment_id, "type": "effect", "shipmentId": shipment_id,
                                 "label": "conditional", "labelText": LABEL_TEXT, "computed": False,
                                 "hypotheticalLots": None,
                                 "gainedByDueGroup": None, "lostByDueGroup": None, "lostByPart": None,
                                 **{count: None for count in EFFECT_COUNTS}}
    compare(expected, effects, "the effect facts of an order with more than twelve shipments")


def test_the_twelve_effects_passed_back_give_the_same_bundle_byte_for_byte(board):
    first = order_result(LASTING)
    computed = nonempty(first["computedEffects"], "the computed effects")
    assert len(computed) == EFFECT_LIMIT
    again = order_result(LASTING, effects=computed)
    assert again["computedEffects"] == []
    assert canonical.canonical_text(again["bundle"]) == canonical.canonical_text(first["bundle"])
    assert again["bundle"]["bundleHash"] == first["bundle"]["bundleHash"]


def test_each_computed_effect_fact_is_the_effect_answer_without_its_order_lists(board, extras):
    result = order_result(LASTING)
    computed = [fact for fact in facts_of(result["bundle"], "effect") if fact["computed"] is True]
    assert len(computed) == EFFECT_LIMIT
    for fact in computed:
        answer = ok_result("effect_json", friday_text(), json.dumps({"shipmentId": fact["shipmentId"]}))
        compare(dict(without(answer, "gained", "lost"), factId=fact["factId"], type="effect"), fact,
                "the effect fact of " + fact["shipmentId"])
    # The shipment that brings several parts is among the twelve, with the reference's figures.
    assert SEVERAL_PARTS in {fact["shipmentId"] for fact in computed}
    stored = index(extras["effects"], "shipmentId", "extras.json effects")[SEVERAL_PARTS]
    assert len(stored["hypotheticalLots"]) > 1
    fact = fact_index(result["bundle"], "effect", "shipmentId")[SEVERAL_PARTS]
    compare({count: stored[count] for count in EFFECT_COUNTS}, {count: fact[count] for count in EFFECT_COUNTS},
            "the effect of the shipment that brings several parts")


@pytest.mark.parametrize("kind, subject", [("order", DEMO), ("part", CANES)])
def test_an_effect_for_a_shipment_outside_an_order_or_part_bundle_is_a_bad_request(board, extras, kind, subject):
    outside = sorted(s["shipment"] for s in board["inbound"] if all(line["part"] != CANES for line in s["lines"]))
    effect = reference_effect(board, extras, nonempty(outside, "shipments with no canes")[0])
    error = refusal("bundle_json", friday_text(), kind_request(kind, subject, effects=[effect]))
    assert error["code"] == "bad_request", error


def test_a_ready_order_shows_its_picks_and_has_no_shipments_or_effects(board):
    sample = board["sampleReadyOrder"]
    order_id = sample["order"]["ID"]
    assert sample["state"] == "ready"
    result = order_result(order_id)
    bundle = result["bundle"]
    check_frame(bundle, "order", order_id, ("shortage", "options", "inbound", "effects", "suppliers"))
    assert result["computedEffects"] == []
    picks = {}
    for pick in nonempty(sample["picks"], "the ready order's picks"):
        assert pick["hypothetical"] is False
        picks.setdefault(pick["part"], []).append({"partId": pick["part"], "lotId": pick["lot"], "quantity": pick["qty"],
                                                   "lotKind": "supplied"})
    parts = fact_index(bundle, "part", "partId")
    assert_same_keys(sample["need"], parts, "the ready order's part facts")
    compare({part_id: {"picks": picks.get(part_id), "wouldPick": None, "shortfall": 0, "cause": None,
                       "needed": sample["need"][part_id]} for part_id in sample["need"]},
            {part_id: {key: fact[key] for key in ("picks", "wouldPick", "shortfall", "cause", "needed")}
             for part_id, fact in parts.items()}, "the ready order's part facts")
    assert facts_of(bundle, "shipment") == facts_of(bundle, "effect") == facts_of(bundle, "supplier") == []
    assert section_keys(bundle, "parts", "partId") == sorted(sample["need"])


def test_the_part_bundle_of_the_canes_is_the_shortage_bundle_without_the_decision(board, extras):
    result = bundle_result(friday_text(), kind_request("part", CANES))
    bundle = result["bundle"]
    check_frame(bundle, "part", CANES, ("order", "lines", "shortage", "options"))
    decision_result = canes_result()
    decision = decision_result["bundle"]
    compare({fact["factId"]: fact for fact in decision["facts"] if fact["type"] not in DECISION_TYPES},
            {fact["factId"]: fact for fact in bundle["facts"]}, "the part bundle's facts against the shortage bundle")
    for section in PART_SECTIONS:
        assert bundle["sections"][section] == decision["sections"][section], section
    assert len(facts_of(bundle, "effect")) == len(CANES_SET_ORDER)
    assert result["computedEffects"] == decision_result["computedEffects"]


@pytest.mark.parametrize("name", ["bundle_json", "figures_json"])
def test_an_input_that_is_not_json_is_a_server_error(name):
    texts = ("not json", request()) if name == "bundle_json" else ("not json",)
    error = refusal(name, *texts)
    assert error["code"] == "server_error" and error["message"].startswith("InputNotJSON"), error


def broken_input(case):
    document = friday()
    if case == "a line whose basket has no recipe":
        lines = [line for line in document["orderLines"] if line["orderId"] == "ee05a91c-f442-4a86-847b-0d0cd7c277d9"]
        nonempty(lines, "the demonstration order's lines")[0]["basketId"] = "PROD999"
    else:
        document["lots"][0]["quantity"] = "ten"
    return json.dumps(document)


@pytest.mark.parametrize("name", ["bundle_json", "figures_json"])
@pytest.mark.parametrize("case", ["a line whose basket has no recipe", "a lot quantity that is not a number"])
def test_an_input_with_data_errors_answers_as_the_plan_does(name, case):
    text = broken_input(case)
    error = refusal(name, *((text, request()) if name == "bundle_json" else (text,)))
    plan_error = refusal("plan_json", text)
    assert plan_error["code"] == "data_error" and nonempty(plan_error["errors"], "the plan's data errors")
    assert error == plan_error


# The figures the plan does not hold.

def test_the_figures_answer_holds_its_figures_and_never_the_plan(board, extras):
    import contrast_engine

    figures = ok_result("figures_json", friday_text())
    assert set(figures) == FIGURES_KEYS
    strip = extras["fridayStrip"]["stock_inside_window"]
    compare({"planningDate": board["planningDate"], "engineVersion": contrast_engine.version(),
             "stockWindow": {"from": strip["from"], "to": strip["to"],
                             "boundaryDate": board["summary"]["stock"]["boundaryDate"]}},
            {key: figures[key] for key in ("planningDate", "engineVersion", "stockWindow")}, "the figures' frame")


def test_the_figures_and_the_plan_of_one_input_carry_the_same_hashes():
    friday_figures = ok_result("figures_json", friday_text())
    friday_plan = plan_result(friday_text())
    monday_text = json.dumps(build_input(MONDAY))
    monday_figures = ok_result("figures_json", monday_text)
    monday_plan = plan_result(monday_text)
    for figures, plan in ((friday_figures, friday_plan), (monday_figures, monday_plan)):
        assert (figures["inputsHash"], figures["rulesHash"]) == (plan["inputsHash"], plan["rulesHash"])
    # Another input gives other hashes, so equal hashes say the figures and the plan read one input.
    assert friday_figures["inputsHash"] != monday_plan["inputsHash"]
    assert friday_figures["rulesHash"] != monday_plan["rulesHash"]


def test_every_lot_has_its_band_and_free_quantity(board, extras):
    figures = ok_result("figures_json", friday_text())
    stock = board["summary"]["stock"]
    planning, boundary = board["planningDate"], stock["boundaryDate"]
    document = friday()
    # The Friday input holds no receipt and no reservation: every lot is supplied and all of it is free.
    assert document["receipts"] == [] and document["reservations"] == []
    lots = index(figures["lots"], "lotId", "the figures' lots")
    assert [lot["lotId"] for lot in figures["lots"]] == sorted(lots)
    assert_same_keys([lot["lotId"] for lot in document["lots"]], lots, "the lots of the input")
    units = {"expired": 0, "inside_window": 0, "eligible": 0, "no_expiry": 0}
    for lot in lots.values():
        assert set(lot) == LOT_FIELDS, lot["lotId"] + ": " + repr(sorted(lot))
        assert (lot["lotKind"], lot["receiptId"], lot["simulated"]) == ("supplied", None, False), lot["lotId"]
        assert lot["freeQuantity"] == lot["quantity"], lot["lotId"]
        units[lot["band"]] += lot["quantity"]
    no_expiry = stock["onHand"] - stock["expired"] - stock["insideWindow"] - stock["eligible"]
    compare({"onHand": stock["onHand"], "expired": stock["expired"], "inside_window": stock["insideWindow"],
             "eligible": stock["eligible"], "no_expiry": no_expiry},
            dict(units, onHand=sum(lot["quantity"] for lot in lots.values())), "units by band")
    zero = board["oddities"]["inventoryZeroQtyLots"]
    assert zero["count"] == stock["zeroQtyLots"]
    assert sorted(lot_id for lot_id, lot in lots.items() if lot["quantity"] == 0) == sorted(zero["example"])
    # The lots either side of the boundary, and the canes' lots, as the reference holds them.
    near = {entry["lot"]: (entry["part"], entry["qty"], entry["expiry"], band_of(entry["expiry"], planning, boundary))
            for entry in nonempty(stock["lotsWithinOneDayOfBoundary"], "lots near the boundary")}
    canes = index(extras["demonstrationOrder"]["parts"], "part", "the demonstration order's parts")[CANES]["lots"]
    near.update({lot["lotId"]: (CANES, lot["quantity"], lot["expiry"], band_of(lot["expiry"], planning, boundary))
                 for lot in nonempty(canes, "the canes' lots")})
    compare(near, {lot_id: (lots[lot_id]["partId"], lots[lot_id]["quantity"], lots[lot_id]["expiry"],
                            lots[lot_id]["band"]) for lot_id in near if lot_id in lots}, "lots held by the reference")


def test_lots_per_band(extras):
    figures = ok_result("figures_json", friday_text())
    lots = nonempty(figures["lots"], "the figures' lots")
    by_band = {"expired": 0, "inside_window": 0, "eligible": 0, "no_expiry": 0}
    for lot in lots:
        by_band[lot["band"]] += 1
    no_expiry = len([lot for lot in friday()["lots"] if lot["expiry"] is None])
    inside = extras["fridayStrip"]["stock_inside_window"]["lots"]
    expected = {"expired": EXPIRED_LOTS, "insideWindow": inside, "noExpiry": no_expiry,
                "eligible": len(lots) - EXPIRED_LOTS - inside - no_expiry}
    compare(expected, figures["lotsByBand"], "lots per band")
    compare(expected, {"expired": by_band["expired"], "insideWindow": by_band["inside_window"],
                       "eligible": by_band["eligible"], "noExpiry": by_band["no_expiry"]},
            "lots per band against the bands of the lots")


def test_the_supplier_records_give_the_on_time_integers_of_the_strip(board, extras):
    records = ok_result("figures_json", friday_text())["suppliers"]
    assert set(records) == {"all", "suppliers"}
    strip = extras["fridayStrip"]["supplier_on_time"]
    # The strip's numerator counts against the requested date and its second numerator against the committed.
    compare({"numerator": strip["numerator"], "secondNumerator": strip["secondNumerator"],
             "denominator": strip["denominator"]},
            {"numerator": records["all"]["onTimeRequested"], "secondNumerator": records["all"]["onTimeCommitted"],
             "denominator": records["all"]["delivered"]}, "the on-time figure's integers")
    reference = index(board["suppliers"], "supplierId", "board.json suppliers")
    engine = dict(index(records["suppliers"], "supplierId", "the figures' suppliers"), ALL=records["all"])
    assert [record["supplierId"] for record in records["suppliers"]] == sorted(set(engine) - {"ALL"})
    assert records["all"]["supplierId"] is None
    compare({supplier: (want["delivered"], want["onTimeVsRequested"], want["onTimeVsCommitted"])
             for supplier, want in reference.items()},
            {supplier: (got["delivered"], got["onTimeRequested"], got["onTimeCommitted"])
             for supplier, got in engine.items()}, "the supplier records")
    first, last = board["suppliersDateRange"]
    assert (records["all"]["firstDelivery"], records["all"]["lastDelivery"]) == (first, last)


@pytest.mark.parametrize("basis", [PAST_COMMITTED, PAST_ETA])
def test_the_inbound_records_are_every_undelivered_shipment(board, basis):
    records = ok_result("figures_json", friday_text(basis))["inbound"]
    want = index(board["inbound"], "shipment", "board.json inbound")
    got = index(records, "shipmentId", "the figures' inbound")
    assert [record["shipmentId"] for record in records] == sorted(got)
    compare({shipment_id: {"supplierId": s["supplierId"], "status": s["status"], "shipDate": s["shipDate"],
                           "eta": s["eta"], "requestedDelivery": s["requested"], "committedDelivery": s["committed"],
                           "lines": sorted((line["part"], line["qty"]) for line in s["lines"]),
                           "pastCommitted": s["pastCommitted"], "pastEta": s["pastEta"],
                           "overdue": s[BASIS_FLAG[basis]]}
             for shipment_id, s in want.items()},
            {shipment_id: {"supplierId": r.get("supplierId"), "status": r.get("status"), "shipDate": r.get("shipDate"),
                           "eta": r.get("eta"), "requestedDelivery": r.get("requestedDelivery"),
                           "committedDelivery": r.get("committedDelivery"),
                           "lines": [(line["partId"], line["quantity"]) for line in r.get("lines", [])],
                           "pastCommitted": r.get("pastCommitted"), "pastEta": r.get("pastEta"),
                           "overdue": r.get("overdue")}
             for shipment_id, r in got.items()}, "the figures' inbound")


def test_figures_give_equal_bytes_on_two_runs_and_on_reversed_input():
    text = friday_text()
    first = entry("figures_json")(text)
    assert json.loads(first)["ok"] is True
    assert entry("figures_json")(text) == first
    assert entry("figures_json")(json.dumps(turned(friday()))) == first
