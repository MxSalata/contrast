"""The engine's plans of the Friday and Monday snapshots, compared with the reference answers.

Every expected figure is read at run time, by key, from tests/reference/board.json or
extras.json, so a test and the reference cannot drift apart. A figure that neither file holds
is written here only where the acceptance checks state it, with a comment naming its data.

Three habits keep a comparison honest:
- before two keyed collections are compared value by value, their key sets are asserted equal;
- nothing passes over an empty list: every loop's list is checked to hold something first;
- each disagreement is reported with its key, the reference's value and the engine's value.

board.json writes an order's state as ready or blocked and a blocker's cause in camelCase. A
blocked order with a shelf-life blocker is no_lasting_stock and any other blocked order is
short; shelfLife is shelf_life and takenByEarlierOrders is taken_by_earlier_orders. Its
primaryBlocker follows another rule and is never compared.
"""

import ast
import functools
import json
import os
import types

import pytest

from conftest import FRIDAY, PYTHON_DIR, ROOT, build_input, plan_of
from contrast_engine import allocate, canonical, rules

STATES = ("ready", "short", "no_lasting_stock", "released")
DUE_GROUPS = ("overdue", "today", "next_7_days", "later")
# The reference's key for each due group, as the plan's shortageByDueGroup also writes it.
DUE_GROUP_KEYS = {"overdue": "overdue", "today": "today", "next_7_days": "next7Days", "later": "later"}
SHORTAGE_CAUSES = ("no_free_stock", "taken_by_earlier_orders")
BOARD_CAUSES = {"shelfLife": "shelf_life", "takenByEarlierOrders": "taken_by_earlier_orders"}
BANDS = ("expired", "inside_window", "eligible", "no_expiry")
BLOCKER_FIELDS = ("partId", "needed", "availableAtTurn", "shortfall", "cause")
# The candy canes, the one part short on Friday.
CANES = "PART001"
# A notice lists at most this many example keys.
NOTICE_EXAMPLES = 20
MISSING = "<missing>"
# The allocation's own name for the reading that makes the boundary day itself ineligible.
SWITCH = "boundary_exclusive"
# Every entry point the engine may offer: the five calculations, the figures the plan does not hold, the preview of
# a dock receipt, a shipment's effect at every quantity of a part and at one, what putting orders first would change,
# and version().
ENTRY_POINTS = ("plan_json", "next_lots_json", "effect_json", "release_check_json", "bundle_json", "figures_json",
                "receipt_preview_json", "packs_json", "packs_at_json", "order_first_json", "version")
# The folders of the repository that hold code or what the install loads; documentation may name the switch.
CODE_FOLDERS = ("python", "src", "scripts", "web", "config", "preload", "late")


# How values are compared and differences reported.

def same(expected, engine):
    """Equal values of the same type, all the way down (True is not 1, a date is a string)."""
    if type(expected) is not type(engine):
        return False
    if isinstance(expected, dict):
        return expected.keys() == engine.keys() and all(same(expected[key], engine[key]) for key in expected)
    if isinstance(expected, (list, tuple)):
        return len(expected) == len(engine) and all(same(a, b) for a, b in zip(expected, engine))
    return expected == engine


class Differences:
    """Collects each disagreement as (key, the reference's value, the engine's value) and fails once."""

    def __init__(self, what):
        self.what = what
        self.items = []
        self.compared = 0

    def check(self, key, expected, engine):
        self.compared += 1
        if not same(expected, engine):
            self.items.append((key, expected, engine))

    def done(self):
        assert self.compared > 0, self.what + ": nothing was compared"
        if self.items:
            lines = ["  " + str(key) + ": reference " + repr(expected)[:300] + ", engine " + repr(engine)[:300]
                     for key, expected, engine in self.items[:40]]
            more = len(self.items) - 40
            if more > 0:
                lines.append("  ... and " + str(more) + " more")
            raise AssertionError(self.what + ": " + str(len(self.items)) + " of " + str(self.compared)
                                 + " values differ\n" + "\n".join(lines))


def assert_same_keys(expected, engine, what):
    """The reference and the engine hold the same keys, and the reference holds at least one."""
    expected, engine = set(expected), set(engine)
    assert expected, what + ": the reference holds none"
    missing = sorted(expected - engine)
    extra = sorted(engine - expected)
    assert not missing and not extra, (
        what + ": the keys differ; missing from the engine " + repr(missing[:10]) + " (" + str(len(missing))
        + "), not in the reference " + repr(extra[:10]) + " (" + str(len(extra)) + ")")


def compare_mapping(expected, engine, what):
    """Two dicts with the same keys and the same value under each key."""
    assert_same_keys(expected, engine, what)
    differences = Differences(what)
    for key in sorted(expected):
        differences.check(key, expected[key], engine[key])
    differences.done()


def index(rows, field, what):
    """Rows by one field's value; fails on an empty list or a value that appears twice."""
    rows = list(rows)
    assert rows, what + ": the list is empty"
    by_value = {}
    for row in rows:
        value = row.get(field, MISSING)
        assert value not in by_value, what + ": " + repr(value) + " appears twice"
        by_value[value] = row
    return by_value


def nonempty(rows, what):
    rows = list(rows)
    assert rows, what + ": the list is empty"
    return rows


def count_by(rows, key):
    counts = {}
    for row in rows:
        counts[key(row)] = counts.get(key(row), 0) + 1
    return counts


# The plan, and the reference written in the plan's terms.

def plan_orders(plan):
    return index(plan["orders"], "orderId", "the plan's orders")


def board_orders(board):
    return index(board["orders"], "id", "board.json orders")


def board_state(order):
    """board.json's state of an order as the plan names it."""
    if order["state"] == "ready":
        return "ready"
    assert order["state"] == "blocked", "board.json: unknown state " + repr(order["state"])
    return "no_lasting_stock" if "shelf_life" in {board_cause(b) for b in order["blockers"]} else "short"


def board_cause(blocker):
    assert blocker["cause"] in BOARD_CAUSES, "board.json: unknown cause " + repr(blocker["cause"])
    return BOARD_CAUSES[blocker["cause"]]


def board_picks(order):
    """The reference's picks of an order in the plan's order: by part, then first to expire."""
    picks = sorted(order["picks"], key=lambda pick: (pick["part"], pick["expiry"], pick["lot"]))
    return [(pick["part"], pick["lot"], pick["qty"]) for pick in picks]


def plan_picks(order):
    return [(pick.get("partId"), pick.get("lotId"), pick.get("quantity")) for pick in order["picks"]]


def board_blockers(order):
    return [{"partId": b["part"], "needed": b["needed"], "availableAtTurn": b["availableAtTurn"],
             "shortfall": b["shortfall"], "cause": board_cause(b)} for b in order["blockers"]]


def plan_blockers(order):
    return [{field: blocker.get(field, MISSING) for field in BLOCKER_FIELDS} for blocker in order["blockers"]]


def primary_blocker_order(blockers, state):
    """Blockers in the order the plan lists them.

    The blockers whose cause gives the order its state come first (shelf life for
    no_lasting_stock, the two shortage causes for short), then the rest. Within each, the
    largest shortfall against what is needed comes first, compared by cross-multiplying whole
    numbers, then the lowest part id.
    """
    giving = ("shelf_life",) if state == "no_lasting_stock" else SHORTAGE_CAUSES

    def compare(a, b):
        left, right = a["shortfall"] * b["needed"], b["shortfall"] * a["needed"]
        if left != right:
            return -1 if left > right else 1
        return (a["partId"] > b["partId"]) - (a["partId"] < b["partId"])

    key = functools.cmp_to_key(compare)
    return (sorted([b for b in blockers if b["cause"] in giving], key=key)
            + sorted([b for b in blockers if b["cause"] not in giving], key=key))


def state_counts(plan):
    """The plan's summary by state: {state: (orders, baskets)}; four rows in a fixed order."""
    rows = plan["summary"]["byState"]
    assert [row["state"] for row in rows] == list(STATES), "summary.byState: " + repr(rows)
    return {row["state"]: (row["orders"], row["baskets"]) for row in rows}


def due_group_table(plan):
    """The plan's summary by due group as {group key: {state: {"orders", "baskets"}}}, every state present.

    The four groups come in a fixed order. A group lists each state at most once, in the
    summary's order of states; a state it leaves out holds no order.
    """
    rows = plan["summary"]["byDueGroup"]
    assert [row["dueGroup"] for row in rows] == list(DUE_GROUPS), "summary.byDueGroup: " + repr(rows)[:400]
    table = {}
    for row in rows:
        names = [cell["state"] for cell in row["byState"]]
        assert names == [state for state in STATES if state in names], row["dueGroup"] + ": states " + repr(names)
        cells = {state: {"baskets": 0, "orders": 0} for state in STATES}
        for cell in row["byState"]:
            cells[cell["state"]] = {"baskets": cell["baskets"], "orders": cell["orders"]}
        assert row["orders"] == sum(cell["orders"] for cell in cells.values()), row["dueGroup"] + ": orders"
        assert row["baskets"] == sum(cell["baskets"] for cell in cells.values()), row["dueGroup"] + ": baskets"
        table[DUE_GROUP_KEYS[row["dueGroup"]]] = cells
    return table


def due_group_table_of_orders(plan):
    """The same table counted from the plan's orders."""
    table = {key: {state: {"baskets": 0, "orders": 0} for state in STATES} for key in DUE_GROUP_KEYS.values()}
    for order in nonempty(plan["orders"], "the plan's orders"):
        cell = table[DUE_GROUP_KEYS[order["dueGroup"]]][order["state"]]
        cell["orders"] += 1
        cell["baskets"] += order["remainingBaskets"]
    return table


def stored_due_group_table(stored):
    """extras.json's states by due group, without its "all" row."""
    assert_same_keys(list(DUE_GROUP_KEYS.values()) + ["all"], stored, "the reference's due groups")
    table = {}
    for key in DUE_GROUP_KEYS.values():
        assert_same_keys(STATES, stored[key], "the reference's states in " + key)
        table[key] = {state: {"baskets": stored[key][state]["baskets"], "orders": stored[key][state]["orders"]}
                      for state in STATES}
    return table


def compare_due_groups(plan, stored, what):
    """The plan's summary by state and by due group, and its orders grouped, against a stored table."""
    expected = stored_due_group_table(stored)
    compare_mapping(expected, due_group_table(plan), what + ", summary by due group")
    compare_mapping(expected, due_group_table_of_orders(plan), what + ", the plan's orders grouped")
    counts = state_counts(plan)
    compare_mapping({state: (stored["all"][state]["orders"], stored["all"][state]["baskets"]) for state in STATES},
                    counts, what + ", summary by state")


def blocked_by_cause(plan):
    """Blocked orders split as board.json splits them: shelf life only, shortage only, or both."""
    split = {"both": 0, "onlyShelfLife": 0, "onlyTakenByEarlierOrders": 0}
    for order in nonempty(plan["orders"], "the plan's orders"):
        causes = {blocker["cause"] for blocker in order["blockers"]}
        if not causes:
            continue
        shelf, shortage = "shelf_life" in causes, bool(causes & set(SHORTAGE_CAUSES))
        split["both" if shelf and shortage else "onlyShelfLife" if shelf else "onlyTakenByEarlierOrders"] += 1
    return split


def state_changes(before, after):
    """{orderId: "from->to"} for every order whose state differs; both plans must hold the same orders."""
    first, second = plan_orders(before), plan_orders(after)
    assert_same_keys(first, second, "the orders of the two plans")
    return {order_id: first[order_id]["state"] + "->" + second[order_id]["state"]
            for order_id in sorted(first) if first[order_id]["state"] != second[order_id]["state"]}


def compare_changes(changes, stored, positions, what):
    """State changes against a stored list of {orderId, from, to, position}, its count and transitions."""
    expected = {entry["orderId"]: entry["from"] + "->" + entry["to"] for entry in stored["orders"]}
    assert len(expected) == len(stored["orders"]), what + ": an order is listed twice"
    differences = Differences(what)
    differences.check("changed orders", expected, changes)
    differences.check("ordersChanged", stored["ordersChanged"], len(changes))
    differences.check("transitions", stored["transitions"], count_by(changes.values(), lambda change: change))
    for entry in stored["orders"]:
        differences.check(entry["orderId"] + ".position", entry["position"], positions.get(entry["orderId"]))
    differences.done()


def readiness(plan):
    """{orderId: "ready" or "blocked"}: the reference's two-state view of a plan."""
    return {order["orderId"]: "ready" if order["state"] == "ready" else "blocked"
            for order in nonempty(plan["orders"], "the plan's orders")}


def settings_of(reading):
    """The planning date, the shelf life in days and whether the last day is too soon, as the stock functions take them."""
    settings = reading.document["settings"]
    return settings["planningDate"], settings["shelfLifeDays"], rules.last_day_too_soon(settings)


def open_order(reading, order_id):
    return index(rules.open_orders(reading.document), "orderId", "the open orders of the rules")[order_id]


def open_orders_by_status(reading, plan):
    """Open orders counted by product status, from the rules' list, which must hold the plan's orders."""
    orders = index(rules.open_orders(reading.document), "orderId", "the open orders of the rules")
    assert_same_keys(plan_orders(plan), orders, "the rules' open orders against the plan's")
    return count_by(orders.values(), lambda order: order["status"])


def lot_rows(statuses):
    return [(row["lot"]["lotId"], row["lot"]["expiry"], row["lot"]["quantity"], row["status"],
             row["freeQuantityAtStart"], row["freeQuantityAtTurn"]) for row in statuses]


def stored_lot_rows(lots):
    return [(lot["lotId"], lot["expiry"], lot["quantity"], lot["status"], lot["freeAtStart"], lot["freeAtTurn"])
            for lot in lots]


def first_candidate(statuses):
    candidates = [row["lot"]["lotId"] for row in statuses if row["status"] == "candidate"]
    return candidates[0] if candidates else None


def compare_parts_at_turn(demo, run, differences, with_lots):
    """Each needed part of the demonstration order at its turn, from what the run recorded."""
    order_id = demo["orderId"]
    turn = allocate.order_turn(run, order_id)
    parts = index(demo["parts"], "part", "extras.json demonstrationOrder.parts")
    assert_same_keys(demo["need"], parts, "the demonstration order's need against its parts")
    assert_same_keys(parts, turn, "the demonstration order's parts at its turn")
    for part, want in sorted(parts.items()):
        got = turn[part]
        differences.check(part + ".needed", want["needed"], got["needed"])
        differences.check(part + ".eligible free at the start", want["eligibleFreeAtStart"], got["eligible"])
        differences.check(part + ".available at its turn", want["availableAtTurn"], got["availableAtTurn"])
        differences.check(part + ".taken by earlier orders", want["takenByEarlierOrders"],
                          got["eligible"] - got["availableAtTurn"])
        statuses = nonempty(allocate.lot_statuses_at_turn(run, order_id, part), part + ": lots at the turn")
        differences.check(part + ".first lot first to expire would take", want["firstLotFirstToExpireWouldTake"],
                          first_candidate(statuses))
        if with_lots:
            differences.check(part + ".lots", stored_lot_rows(nonempty(want["lots"], part + ": stored lots")),
                              lot_rows(statuses))
    return turn


def compare_cane_run_out(stored, plan, run, differences):
    """Where the usable candy canes run out along the queue, and the first order short of them."""
    part = stored["partId"]
    ordered = nonempty(sorted(plan["orders"], key=lambda order: order["position"]), "the plan's orders")
    taking = [order for order in ordered if any(pick["partId"] == part for pick in order["picks"])]
    usable = allocate.order_turn(run, stored["firstShortOrderId"])[part]["usable"]
    taken, run_out = 0, None
    for order in taking:
        taken += sum(pick["quantity"] for pick in order["picks"] if pick["partId"] == part)
        if run_out is None and taken >= usable:
            run_out = order
    short = [order for order in ordered
             if any(b["partId"] == part and b["cause"] in SHORTAGE_CAUSES for b in order["blockers"])]
    differences.check("caneRunOut.ordersTaking", stored["ordersTaking"], len(taking))
    differences.check("caneRunOut.unitsTaken", stored["unitsTaken"], taken)
    differences.check("caneRunOut.usableUnits", stored["usableUnits"], usable)
    differences.check("caneRunOut.runOutPosition", stored["runOutPosition"], run_out and run_out["position"])
    differences.check("caneRunOut.runOutOrderId", stored["runOutOrderId"], run_out and run_out["orderId"])
    differences.check("caneRunOut.firstShortPosition", stored["firstShortPosition"], short and short[0]["position"])
    differences.check("caneRunOut.firstShortOrderId", stored["firstShortOrderId"], short and short[0]["orderId"])


def today_short_ids(board):
    """The orders board.json shows committed on the planning date and blocked."""
    return sorted(order["id"] for order in board["orders"]
                  if order["committed"] == board["planningDate"] and order["state"] == "blocked")


def files_holding(top, token, leave_out=()):
    """(files read, the files under top whose bytes hold token), paths relative to top.

    Leaves out version control, test evidence and caches, and the relative paths in leave_out.
    """
    skipped = {".git", "evidence", "__pycache__", ".pytest_cache", "node_modules"}
    scanned, found = 0, []
    for folder, folders, files in os.walk(top):
        relative = os.path.relpath(folder, top)
        folders[:] = sorted(name for name in folders if name not in skipped
                            and os.path.normpath(os.path.join(relative, name)) not in leave_out)
        for name in sorted(files):
            if name in skipped:
                continue
            path = os.path.join(folder, name)
            scanned += 1
            with open(path, "rb") as handle:
                if token.encode() in handle.read():
                    found.append(os.path.normpath(os.path.relpath(path, top)))
    return scanned, found


# The functions that compare a lot's expiry with a boundary, each with the position of its argument exclusive.
EXCLUSIVE_AT = {"is_eligible": 2, "eligible_free": 3, "band": 3, "lots_by_band": 3, "stock_window": 2,
                "stock_picture": 4, "examine": 4, "lot_statuses": 5, "next_lots": 5, "_reason": 4}
# The modules of the engine that may name the setting: the input's schema and reading, the one function that reads
# it for the rules, and the rules digest.
SETTING = "shelfLifeLastDay"
SETTING_READERS = ("canonical.py", "model.py", "rules.py")


def is_reading(value):
    """Whether value is a call of the setting's reading, rules.last_day_too_soon."""
    if not isinstance(value, ast.Call):
        return False
    function = value.func
    name = function.attr if isinstance(function, ast.Attribute) else getattr(function, "id", None)
    return name == "last_day_too_soon"


def reading_names(tree):
    """{id(node): the names the node's innermost function may pass as exclusive}.

    They are its own parameter exclusive, and each name it assigns only from the setting's reading; a name it also
    assigns any other value is none of them.
    """
    names = {}
    for function in ast.walk(tree):
        if not isinstance(function, (ast.FunctionDef, ast.AsyncFunctionDef, ast.Lambda)):
            continue
        arguments = function.args
        own = {arg.arg for arg in arguments.posonlyargs + arguments.args + arguments.kwonlyargs} & {"exclusive"}
        read, other = set(), set()
        for node in ast.walk(function):
            if isinstance(node, ast.Assign):
                for target in node.targets:
                    if isinstance(target, ast.Name):
                        (read if is_reading(node.value) else other).add(target.id)
        allowed = (own | read) - other
        # ast.walk goes outward in, so a function inside another sets its own nodes last.
        for node in ast.walk(function):
            names[id(node)] = allowed
    return names


def from_reading(value, allowed):
    """Whether value, given as an argument exclusive, comes from the reading: a call of it, the switch
    boundary_exclusive (or run.boundary_exclusive), or a name of the calling function's allowed ones."""
    if is_reading(value):
        return True
    if isinstance(value, ast.Name):
        return value.id == SWITCH or value.id in allowed
    return isinstance(value, ast.Attribute) and value.attr == SWITCH


def setting_uses(tree):
    """(the files' calls of the comparisons, each use that does not take the value from the reading).

    Refused: a call of a function of EXCLUSIVE_AT that leaves out its argument exclusive or passes anything but the
    setting's reading (from_reading) (a stock window read only for its boundaryDate excepted);
    the switch boundary_exclusive given any value but the setting's reading (rules.last_day_too_soon) or itself;
    a parameter boundary_exclusive (no caller may pass it in).
    """
    calls, refused = 0, []
    allowed = reading_names(tree)
    # The stock window's boundaryDate is the same under either reading: a call read only for it needs no value.
    boundary_only = {id(node.value) for node in ast.walk(tree)
                     if isinstance(node, ast.Subscript) and isinstance(node.slice, ast.Constant)
                     and node.slice.value == "boundaryDate"}
    for node in ast.walk(tree):
        line = str(getattr(node, "lineno", "?")) + ": "
        if isinstance(node, ast.Call):
            name = node.func.attr if isinstance(node.func, ast.Attribute) else getattr(node.func, "id", None)
            if name == "stock_window" and id(node) in boundary_only:
                continue
            if name in EXCLUSIVE_AT:
                calls += 1
                given = [keyword.value for keyword in node.keywords if keyword.arg == "exclusive"]
                if len(node.args) > EXCLUSIVE_AT[name]:
                    given.append(node.args[EXCLUSIVE_AT[name]])
                if not given:
                    refused.append(line + name + " without exclusive")
                elif not from_reading(given[0], allowed.get(id(node), set())):
                    refused.append(line + name + " with an exclusive not from the reading")
        elif isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef, ast.Lambda)):
            arguments = node.args
            for arg in arguments.posonlyargs + arguments.args + arguments.kwonlyargs:
                if arg.arg == SWITCH:
                    refused.append(line + "a parameter " + SWITCH)
        elif isinstance(node, ast.Assign) and any(isinstance(target, ast.Name) and target.id == SWITCH
                                                  for target in node.targets):
            value = node.value
            if not (isinstance(value, ast.Call) and isinstance(value.func, ast.Attribute)
                    and value.func.attr == "last_day_too_soon"):
                refused.append(line + "assigned other than from the setting")
        elif isinstance(node, ast.keyword) and node.arg == SWITCH:
            if not (isinstance(node.value, ast.Name) and node.value.id == SWITCH):
                refused.append(line + "passed a value other than its own")
        elif isinstance(node, ast.Attribute) and node.attr == SWITCH and not isinstance(node.ctx, ast.Load):
            refused.append(line + "assigned as an attribute")
    return calls, refused


def package_setting_uses():
    """(the calls of the comparisons in the package, {file: refused uses}, the files that name the setting)."""
    calls, found, naming = 0, {}, []
    for path in sorted((PYTHON_DIR / "contrast_engine").rglob("*.py")):
        text = path.read_text(encoding="utf-8")
        counted, refused = setting_uses(ast.parse(text, str(path)))
        name = path.relative_to(PYTHON_DIR / "contrast_engine").as_posix()
        calls += counted
        if refused:
            found[name] = refused
        if SETTING in text:
            naming.append(name)
    return calls, found, naming


def unknown_entry_points(module):
    """The public callables of the engine's package that are not among its entry points."""
    return sorted(name for name, value in vars(module).items()
                  if not name.startswith("_") and callable(value) and name not in ENTRY_POINTS)


def code_files_holding(token):
    """(files read, the files of the code folders, tests and the engine left out, whose bytes hold token)."""
    scanned, found = 0, []
    for folder in CODE_FOLDERS:
        if not (ROOT / folder).is_dir():
            continue
        leave_out = ("contrast_engine", "tests") if folder == "python" else ()
        count, hits = files_holding(str(ROOT / folder), token, leave_out=leave_out)
        scanned += count
        found += [folder + "/" + hit for hit in hits]
    return scanned, found


# The six comparisons with the reference, one parameter each of test_reference.

CASES = {}


def case(name):
    def register(function):
        CASES[name] = function
        return function
    return register


@case("orders")
def compare_every_order(get):
    board, plan = get("board"), get("plan_f3")
    reference = board_orders(board)
    # The Friday snapshot has 504 open orders, and every one is compared.
    assert len(board["orders"]) == len(reference) == 504
    engine_ids = [order["orderId"] for order in plan["orders"]]
    assert len(set(engine_ids)) == len(engine_ids), "the plan lists an order twice"
    assert_same_keys(reference, engine_ids, "the open orders")
    in_queue = [order["id"] for order in sorted(board["orders"], key=lambda order: order["position"])]
    first = next((n for n, (a, b) in enumerate(zip(in_queue, engine_ids)) if a != b), None)
    assert first is None, ("the plan's orders are not in queue order: at index " + str(first) + " the reference has "
                           + repr(in_queue[first]) + ", the engine " + repr(engine_ids[first]))
    engine = plan_orders(plan)
    differences = Differences("orders")
    for order_id in in_queue:
        want, got = reference[order_id], engine[order_id]
        state = board_state(want)
        differences.check(order_id + ".position", want["position"], got["position"])
        differences.check(order_id + ".state", state, got["state"])
        differences.check(order_id + ".picks", board_picks(want), plan_picks(got))
        differences.check(order_id + ".blockers", primary_blocker_order(board_blockers(want), state),
                          plan_blockers(got))
    differences.done()
    # F3 holds no receipt and no hypothetical lot, so every pick is from a supplied lot.
    assert not any(pick["hypothetical"] for order in board["orders"] for pick in order["picks"])
    assert {pick["lotKind"] for order in plan["orders"] for pick in order["picks"]} == {"supplied"}


@case("headline")
def compare_headline(get):
    board, extras, plan, reading = get("board"), get("extras"), get("plan_f3"), get("reading_f3")
    v2, stored = board["summary"]["V2"], extras["fridayStatesByDueGroup"]["all"]
    counts = state_counts(plan)
    differences = Differences("headline")
    differences.check("summary.openOrders", v2["open"], plan["summary"]["openOrders"])
    differences.check("summary.remainingBaskets", board["summary"]["remainingBaskets"],
                      plan["summary"]["remainingBaskets"])
    differences.check("ready", (v2["ready"], v2["readyBaskets"]), counts["ready"])
    differences.check("not ready", (v2["blocked"], v2["blockedBaskets"]),
                      (counts["short"][0] + counts["no_lasting_stock"][0],
                       counts["short"][1] + counts["no_lasting_stock"][1]))
    for state in STATES:
        differences.check(state, (stored[state]["orders"], stored[state]["baskets"]), counts[state])
    differences.check("short orders", v2["blockedByCause"]["onlyTakenByEarlierOrders"], counts["short"][0])
    differences.check("no_lasting_stock orders", v2["blockedByCause"]["onlyShelfLife"] + v2["blockedByCause"]["both"],
                      counts["no_lasting_stock"][0])
    differences.done()
    compare_mapping(board["summary"]["openByStatus"], open_orders_by_status(reading, plan), "open orders by status")


@case("due_groups")
def compare_due_groups_on_friday(get):
    board, extras, plan = get("board"), get("extras"), get("plan_f3")
    stored = extras["fridayStatesByDueGroup"]
    compare_due_groups(plan, stored, "Friday")
    expected = today_short_ids(board)
    assert len(expected) == stored["today"]["short"]["orders"]
    assert all(board_state(board_orders(board)[order_id]) == "short" for order_id in expected)
    engine = sorted(order["orderId"] for order in plan["orders"]
                    if order["dueGroup"] == "today" and order["state"] == "short")
    assert engine == expected


@case("boundary")
def compare_boundary(get):
    # The boundary day's reading comes from the input's setting shelfLifeLastDay only: every comparison of
    # the package is given it, none a constant, and only the schema, the rules' reader and the digest name the
    # setting; the package offers no function beyond its entry points; and no other code of the repository
    # names the allocation's switch.
    import contrast_engine

    calls, refused, naming = package_setting_uses()
    assert calls > 0 and refused == {}, refused
    assert naming == list(SETTING_READERS)
    assert unknown_entry_points(contrast_engine) == []
    assert {"plan_json", "version"} <= set(vars(contrast_engine))
    scanned, elsewhere = code_files_holding(SWITCH)
    assert scanned > 0 and elsewhere == []
    board, extras, plan, other = get("board"), get("extras"), get("plan_f3"), get("counts_plan_f3")
    v2, sample = board["summary"]["V2"], board["sampleReadyOrder"]
    differences = Differences("boundary")
    # The reading in force, too_soon: a lot expiring on an order's boundary day does not serve it.
    differences.check("ready", (v2["ready"], v2["readyBaskets"]), state_counts(plan)["ready"])
    order = plan_orders(plan)[sample["order"]["ID"]]
    differences.check("sample order position", sample["position"], order["position"])
    differences.check("sample order state", sample["state"], order["state"])
    differences.check("sample order boundary", sample["boundary"], order["boundary"])
    differences.check("sample order picks", board_picks(sample), plan_picks(order))
    differences.check("picks expiring on the boundary day", [],
                      [pick for pick in sample["picks"] if pick["expiry"][:10] == sample["boundary"]])
    # The other reading, counts: the boundary day itself serves.
    assert board["crossChecks"]["otherReading"] == "counts"
    cross = board["crossChecks"]["otherReadingV2"]
    counts = state_counts(other)
    differences.check("counts ready", (cross["ready"], cross["readyBaskets"]), counts["ready"])
    differences.check("counts not ready", (cross["blocked"], cross["blockedBaskets"]),
                      (counts["short"][0] + counts["no_lasting_stock"][0],
                       counts["short"][1] + counts["no_lasting_stock"][1]))
    stored = extras["otherReadingChanges"]
    differences.check("counts readyOrders", stored["readyOrders"], counts["ready"][0])
    positions = {order["orderId"]: order["position"] for order in plan["orders"]}
    differences.check("the queue does not move", positions,
                      {order["orderId"]: order["position"] for order in other["orders"]})
    changes = state_changes(plan, other)
    leaving = {order_id: positions[order_id] for order_id, change in changes.items() if "ready" in change.split("->")}
    differences.check("leaving ready", {entry["orderId"]: entry["position"] for entry in stored["leavingReady"]},
                      leaving)
    differences.done()
    compare_changes(changes, stored, positions, "the other reading's changes")


@case("demonstration")
def compare_demonstration_order(get):
    board, extras, plan, run = get("board"), get("extras"), get("plan_f3"), get("allocation_f3")
    demo = extras["demonstrationOrder"]
    order = plan_orders(plan)[demo["orderId"]]
    differences = Differences("demonstration order")
    differences.check("position", demo["position"], order["position"])
    differences.check("dueGroup", demo["dueGroup"], order["dueGroup"])
    differences.check("state", demo["state"], order["state"])
    differences.check("picks", [(pick["part"], pick["lot"], pick["qty"]) for pick in demo["picks"]], plan_picks(order))
    expected_blockers = [{"partId": b["part"], "needed": b["needed"], "availableAtTurn": b["availableAtTurn"],
                          "shortfall": b["shortfall"], "cause": b["cause"]}
                         for b in nonempty(demo["blockers"], "the demonstration order's blockers")]
    differences.check("blockers", primary_blocker_order(expected_blockers, demo["state"]), plan_blockers(order))
    turn = compare_parts_at_turn(demo, run, differences, with_lots=True)
    for blocker in demo["blockers"]:
        differences.check(blocker["part"] + ".U", blocker["U"], turn[blocker["part"]]["usable"])
        differences.check(blocker["part"] + ".E", blocker["E"], turn[blocker["part"]]["eligible"])
    # Its neighbours in the queue that are short due today, and the ready order at 77.
    neighbours = [order_id for order_id in today_short_ids(board) if order_id != demo["orderId"]]
    # The acceptance checks name them: de9a5575 at 92 and f294c2d5 at 95.
    assert [order_id[:8] for order_id in neighbours] == ["de9a5575", "f294c2d5"]
    ready_one = board["demoOrder"]
    # ... and 60ac70d4, ready at 77.
    assert ready_one["order"]["ID"].startswith("60ac70d4")
    reference, engine = board_orders(board), plan_orders(plan)
    for order_id in neighbours:
        want, got = reference[order_id], engine[order_id]
        differences.check(order_id + ".position", want["position"], got["position"])
        differences.check(order_id + ".state", board_state(want), got["state"])
        differences.check(order_id + ".blockers", primary_blocker_order(board_blockers(want), board_state(want)),
                          plan_blockers(got))
    got = engine[ready_one["order"]["ID"]]
    differences.check("60ac70d4.position", ready_one["position"], got["position"])
    differences.check("60ac70d4.state", ready_one["state"], got["state"])
    differences.check("60ac70d4.picks", board_picks(ready_one), plan_picks(got))
    compare_cane_run_out(extras["caneRunOut"], plan, run, differences)
    differences.done()


@case("stock")
def compare_stock(get):
    board, extras, plan, reading = get("board"), get("extras"), get("plan_f3"), get("reading_f3")
    stock, want = plan["summary"]["stock"], board["summary"]["stock"]
    differences = Differences("stock")
    for key in ("onHand", "expired", "insideWindow", "eligible", "boundaryDate"):
        differences.check("summary.stock." + key, want[key], stock.get(key, MISSING))
    # productInventory.csv has 120 lots, and F3 adds no receipt lot.
    differences.check("summary.stock.lots", 120, stock.get("lots", MISSING))
    planning_date, shelf_life_days, too_soon = settings_of(reading)
    bands = rules.lots_by_band(rules.stock_lots(reading.document), planning_date, shelf_life_days, too_soon)
    assert_same_keys(BANDS, bands, "the bands of the stock picture")
    # Eight of those lots expire before Friday 11 Dec 2026.
    differences.check("lots expired", 8, len(bands["expired"]))
    differences.check("lots inside the window", extras["fridayStrip"]["stock_inside_window"]["lots"],
                      len(bands["inside_window"]))
    differences.check("lots in all bands", stock.get("lots", MISSING), sum(len(lots) for lots in bands.values()))
    for band, key in zip(BANDS, ("expired", "insideWindow", "eligible", "noExpiry")):
        differences.check("units of the " + band + " lots", stock.get(key, MISSING),
                          sum(lot["quantity"] for lot in bands[band]))
    differences.done()


@pytest.mark.parametrize("name", ["orders", "headline", "due_groups", "boundary", "demonstration", "stock"])
def test_reference(name, request):
    assert sorted(CASES) == sorted(["orders", "headline", "due_groups", "boundary", "demonstration", "stock"])
    CASES[name](request.getfixturevalue)


def test_monday_no_events(board, extras, plan_f3, plan_f4, reading_f4):
    stored = extras["mondayNothingReceived"]
    assert plan_f4["settings"]["planningDate"] == stored["planningDate"] == board["monday"]["planningDate"]
    positions = {order["orderId"]: order["position"] for order in plan_f4["orders"]}
    compare_changes(state_changes(plan_f3, plan_f4), stored["againstFriday"], positions, "Monday against Friday")
    compare_due_groups(plan_f4, stored["statesByDueGroup"], "Monday")
    monday = board["monday"]
    counts = state_counts(plan_f4)
    compare_mapping({"ready": (monday["summaryV2"]["ready"], monday["summaryV2"]["readyBaskets"]),
                     "not ready": (monday["summaryV2"]["blocked"], monday["summaryV2"]["blockedBaskets"])},
                    {"ready": counts["ready"],
                     "not ready": (counts["short"][0] + counts["no_lasting_stock"][0],
                                   counts["short"][1] + counts["no_lasting_stock"][1])},
                    "Monday ready and not ready")
    # The strip's whole numbers and dates, key by key, each with its own type. Its formula ids,
    # percentage strings and humidity are not the engine's and are left out.
    strip = stored["strip"]
    assert_same_keys({"planningDate", "orders_past_committed", "stock_inside_window", "supplier_on_time", "humidity"},
                     strip, "the stored strip")
    assert_same_keys({"value", "formulaId"}, strip["orders_past_committed"], "orders_past_committed")
    assert_same_keys({"value", "from", "to", "lots", "formulaId"}, strip["stock_inside_window"],
                     "stock_inside_window")
    assert_same_keys({"numerator", "secondNumerator", "denominator", "formulaId", "percentVsRequested",
                      "percentVsCommitted"}, strip["supplier_on_time"], "supplier_on_time")
    planning_date, shelf_life_days, too_soon = settings_of(reading_f4)
    window = rules.stock_window(planning_date, shelf_life_days, too_soon)
    bands = rules.lots_by_band(rules.stock_lots(reading_f4.document), planning_date, shelf_life_days, too_soon)
    suppliers = rules.supplier_records(reading_f4.document)["all"]
    engine = {
        "planningDate": plan_f4["settings"]["planningDate"],
        "orders_past_committed.value": plan_f4["summary"]["pastCommittedOrders"],
        "stock_inside_window.value": plan_f4["summary"]["stock"]["insideWindow"],
        "stock_inside_window.from": window["from"],
        "stock_inside_window.to": window["to"],
        "stock_inside_window.lots": len(bands["inside_window"]),
        # On time against the requested date, then against the committed date, of all delivered.
        "supplier_on_time.numerator": suppliers["onTimeRequested"],
        "supplier_on_time.secondNumerator": suppliers["onTimeCommitted"],
        "supplier_on_time.denominator": suppliers["delivered"],
    }
    expected = {key: strip[key.split(".")[0]][key.split(".")[1]] if "." in key else strip[key] for key in engine}
    for key in ("stock_inside_window.from", "stock_inside_window.to", "planningDate"):
        assert type(expected[key]) is str and len(expected[key]) == 10, key + ": " + repr(expected[key])
    for key in expected:
        if key.endswith(("value", "lots", "numerator", "Numerator", "denominator")):
            assert type(expected[key]) is int, key + ": " + repr(expected[key])
    compare_mapping(expected, engine, "Monday's strip")
    stock = plan_f4["summary"]["stock"]
    compare_mapping({key: monday["stock"][key] for key in ("onHand", "expired", "insideWindow", "eligible",
                                                           "boundaryDate")},
                    {key: stock.get(key, MISSING) for key in ("onHand", "expired", "insideWindow", "eligible",
                                                              "boundaryDate")},
                    "Monday's stock")


@pytest.mark.parametrize("source, refused", [
    ("def plan(reading):\n    boundary_exclusive = rules.last_day_too_soon(settings)", False),
    ("def check(run, lot, day):\n    return is_eligible(lot, day, run.boundary_exclusive)", False),
    ("def check(lot, day, settings):\n    return rules.band(lot, day, 21, exclusive=rules.last_day_too_soon(settings))",
     False),
    ("def check(lot, day):\n    return is_eligible(lot, day)", True),
    ("def check(lot, day):\n    return is_eligible(lot, day, True)", True),
    ("def check(lot, day, flag):\n    return is_eligible(lot, day, not flag)", True),
    ("def check(lot, day, flag):\n    return is_eligible(lot, day, flag)", True),
    ("def check(lot, day):\n    return is_eligible(lot, day, exclusive)", True),
    ("def check(lot, day, exclusive=False):\n    return is_eligible(lot, day, exclusive)", False),
    ("def check(lot, day, exclusive):\n    exclusive = True\n    return is_eligible(lot, day, exclusive)", True),
    ("def check(lot, day, settings):\n    exclusive = rules.last_day_too_soon(settings)\n"
     "    return is_eligible(lot, day, exclusive)", False),
    ("def check(lot, day, settings):\n    exclusive = settings['x']\n    return is_eligible(lot, day, exclusive)", True),
    ("def check(lot, boundary, day, free):\n    return _reason(lot, boundary, day, free, False)", True),
    ("def check(lot, boundary, day, free):\n    return _reason(lot, boundary, day, free)", True),
    ("def check(lots, day):\n    return rules.stock_window(day, 21, exclusive=False)", True),
    ("def check(lots, day):\n    return rules.stock_window(day, 21)", True),
    ("def check(lots, day):\n    return rules.stock_window(day, 21)['boundaryDate']", False),
    ("def plan(reading, *, boundary_exclusive=False):\n    pass", True),
    ("def plan(reading):\n    boundary_exclusive = True", True),
    ("def preview(run):\n    run.boundary_exclusive = True", True),
    ("def preview(reading):\n    return Allocation(boundary_exclusive=True)", True),
])
def test_the_setting_check_refuses_every_other_source_of_the_reading(source, refused):
    calls, found = setting_uses(ast.parse(source))
    assert bool(found) is refused


def test_the_entry_point_check_refuses_another_public_function():
    engine = types.ModuleType("engine")
    engine.plan_json = engine.version = engine._plan = len
    engine.ENGINE_VERSION = "1.0.0"
    assert unknown_entry_points(engine) == []
    engine.plan_preview_json = len
    assert unknown_entry_points(engine) == ["plan_preview_json"]


def test_the_recorded_runs_are_the_runs_behind_the_plans(plan_f3_text, plan_f4_text, allocation_f3, allocation_f4):
    # The figures read from the allocation runs (usable and eligible quantities, lot statuses,
    # need) belong to the very calculation plan_json answers with: its order records are the
    # plan's orders, and its plan document is the plan, byte for byte.
    for text, run in ((plan_f3_text, allocation_f3), (plan_f4_text, allocation_f4)):
        plan = json.loads(text)["result"]
        assert len(run.orders) == len(plan["orders"]) > 0
        cut = [{field: record[field] for field in order} for record, order in zip(run.orders, plan["orders"])]
        assert json.loads(canonical.canonical_text(cut)) == plan["orders"]
        assert canonical.canonical_text({"ok": True, "result": allocate.plan_document(run)}) == text


# One test for each figure of the expected results that the allocation owns, named for what it measures.

def test_open_orders_by_status(board, plan_f3, reading_f3):
    summary = board["summary"]
    assert plan_f3["summary"]["openOrders"] == summary["V2"]["open"]
    assert len(plan_f3["orders"]) == summary["V2"]["open"]
    compare_mapping(summary["openByStatus"], open_orders_by_status(reading_f3, plan_f3), "open orders by status")


def test_orders_with_nothing_remaining_are_not_open(board, plan_f3):
    listed = {order["id"] for order in board["orders"]}
    excluded = nonempty([order for order in build_input(FRIDAY)["orders"] if order["orderId"] not in listed],
                        "orders of status Open or PartialShip that board.json does not list")
    compare_mapping(board["summary"]["excludedNothingRemaining"], count_by(excluded, lambda order: order["status"]),
                    "orders with nothing remaining, by status")
    ids = sorted(order["orderId"] for order in excluded)
    codes = [notice["code"] for notice in plan_f3["notices"]]
    assert codes == sorted(set(codes)), "notices are sorted by code, each code once: " + repr(codes)
    notices = {notice["code"]: notice for notice in plan_f3["notices"]}
    assert "nothing_remaining" in notices, "no notice nothing_remaining: " + repr(codes)
    assert notices["nothing_remaining"]["count"] == len(ids)
    assert notices["nothing_remaining"]["examples"] == ids[:NOTICE_EXAMPLES]
    assert not set(ids) & set(plan_orders(plan_f3))


def test_remaining_baskets(board, plan_f3):
    expected = board["summary"]["remainingBaskets"]
    assert plan_f3["summary"]["remainingBaskets"] == expected
    assert sum(order["remainingBaskets"] for order in nonempty(plan_f3["orders"], "orders")) == expected


def test_ready_orders_and_baskets(board, plan_f3):
    v2 = board["summary"]["V2"]
    assert state_counts(plan_f3)["ready"] == (v2["ready"], v2["readyBaskets"])
    ready = [order for order in nonempty(plan_f3["orders"], "orders") if order["state"] == "ready"]
    assert (len(ready), sum(order["remainingBaskets"] for order in ready)) == (v2["ready"], v2["readyBaskets"])


def test_orders_not_ready(board, plan_f3):
    v2 = board["summary"]["V2"]
    counts = state_counts(plan_f3)
    assert (counts["short"][0] + counts["no_lasting_stock"][0], counts["short"][1] + counts["no_lasting_stock"][1]) \
        == (v2["blocked"], v2["blockedBaskets"])
    blocked = [order for order in nonempty(plan_f3["orders"], "orders") if order["state"] != "ready"]
    assert (len(blocked), sum(order["remainingBaskets"] for order in blocked)) == (v2["blocked"], v2["blockedBaskets"])


def test_short_and_no_lasting_stock(board, extras, plan_f3):
    stored = extras["fridayStatesByDueGroup"]["all"]
    counts = state_counts(plan_f3)
    for state in ("short", "no_lasting_stock"):
        assert counts[state] == (stored[state]["orders"], stored[state]["baskets"]), state
    compare_mapping(board["summary"]["V2"]["blockedByCause"], blocked_by_cause(plan_f3), "blocked orders by cause")


def test_states_by_due_group(extras, plan_f3):
    compare_due_groups(plan_f3, extras["fridayStatesByDueGroup"], "Friday")


def test_orders_due_now(extras, plan_f3):
    stored = extras["fridayStatesByDueGroup"]
    due_now = [order for order in nonempty(plan_f3["orders"], "orders") if order["dueGroup"] in ("overdue", "today")]
    ready = [order for order in due_now if order["state"] == "ready"]
    expected = {state: (sum(stored[group][state]["orders"] for group in ("overdue", "today")),
                        sum(stored[group][state]["baskets"] for group in ("overdue", "today"))) for state in STATES}
    engine = {state: (len([o for o in due_now if o["state"] == state]),
                      sum(o["remainingBaskets"] for o in due_now if o["state"] == state)) for state in STATES}
    compare_mapping(expected, engine, "orders due now by state")
    assert len(due_now) == extras["afterReleaseOfDueNow"]["dueNowSelected"]
    ready_due_now = extras["meta"]["crossChecks"]["fridayReadyDueNow"]
    assert (len(ready), sum(order["remainingBaskets"] for order in ready)) == (ready_due_now["orders"],
                                                                               ready_due_now["baskets"])


def test_three_short_orders_due_today(board, plan_f3):
    expected = nonempty(today_short_ids(board), "orders short due today")
    reference, engine = board_orders(board), plan_orders(plan_f3)
    compare_mapping({order_id: ("short", sorted(b["part"] for b in reference[order_id]["blockers"]))
                     for order_id in expected},
                    {order_id: (engine[order_id]["state"], sorted(b["partId"] for b in engine[order_id]["blockers"]))
                     for order_id in sorted(o["orderId"] for o in plan_f3["orders"]
                                            if o["dueGroup"] == "today" and o["state"] != "ready")},
                    "orders due today and not ready")


def test_orders_past_committed(board, extras, plan_f3):
    expected = board["summary"]["pastCommittedAtP"]
    assert extras["fridayStrip"]["orders_past_committed"]["value"] == expected
    assert plan_f3["summary"]["pastCommittedOrders"] == expected
    assert len([order for order in nonempty(plan_f3["orders"], "orders") if order["dueGroup"] == "overdue"]) == expected


def test_stock_against_the_planning_date(board, extras, plan_f3):
    stock, want = plan_f3["summary"]["stock"], board["summary"]["stock"]
    engine = {key: stock.get(key, MISSING) for key in ("onHand", "expired", "insideWindow", "eligible", "boundaryDate",
                                                       "noExpiry", "reserved", "lots")}
    expected = {key: want[key] for key in ("onHand", "expired", "insideWindow", "eligible", "boundaryDate")}
    # Every lot of productInventory.csv has an expiry date, F3 holds no reservation, and the file has 120 lots.
    expected.update(noExpiry=0, reserved=0, lots=120)
    compare_mapping(expected, engine, "summary.stock")
    assert extras["fridayStrip"]["stock_inside_window"]["value"] == stock["insideWindow"]
    zero = board["oddities"]["inventoryZeroQtyLots"]
    assert zero["count"] == want["zeroQtyLots"]
    notices = {notice["code"]: notice for notice in plan_f3["notices"]}
    assert "empty_lot" in notices, "no notice empty_lot: " + repr(sorted(notices))
    assert (notices["empty_lot"]["count"], notices["empty_lot"]["examples"]) == (
        zero["count"], sorted(nonempty(zero["example"], "lots of quantity 0"))[:NOTICE_EXAMPLES])


@pytest.mark.parametrize("day", ["friday", "monday"])
def test_lots_within_one_day_of_the_boundary(board, request, day):
    stored = (board["summary"] if day == "friday" else board["monday"])["stock"]["lotsWithinOneDayOfBoundary"]
    reading = request.getfixturevalue("reading_f3" if day == "friday" else "reading_f4")
    planning_date, shelf_life_days, _ = settings_of(reading)
    lots = rules.lots_within_one_day_of_boundary(rules.stock_lots(reading.document), planning_date, shelf_life_days)
    compare_mapping({entry["lot"]: (entry["part"], entry["qty"], entry["expiry"])
                     for entry in index(stored, "lot", "lots within one day of the boundary").values()},
                    {lot["lotId"]: (lot["partId"], lot["quantity"], lot["expiry"])
                     for lot in index(lots, "lotId", "the engine's lots within one day").values()},
                    "lots within one day of the boundary")
    assert [lot["lotId"] for lot in lots] == [lot["lotId"] for lot in sorted(lots, key=lambda lot: (lot["expiry"],
                                                                                                  lot["lotId"]))]


def test_part001_row(board, plan_f3):
    want = index(board["parts"], "part", "board.json parts")[CANES]
    got = index(plan_f3["parts"], "partId", "the plan's parts")[CANES]
    compare_mapping({"onHand": want["onHand"], "eligible": want["eligibleUnitsV1"], "demandOpen": want["demandAllOpen"],
                     "demandDueNow": want["demandCommittedOnOrBeforeP"],
                     "ordersBlocked": want["blockedOrdersWhereBlocker"],
                     "ordersOnlyBlocker": want["blockedOrdersWhereOnlyBlocker"]},
                    {"onHand": got["stock"]["onHand"], "eligible": got["stock"]["eligible"],
                     "demandOpen": got["demandOpen"], "demandDueNow": got["demandDueNow"],
                     "ordersBlocked": got["ordersBlocked"], "ordersOnlyBlocker": got["ordersOnlyBlocker"]},
                    "the candy canes' part row")


def test_parts_short_and_shelf_life_blockers(board, extras, plan_f3):
    stored = extras["afterReleaseOfDueNow"]["blockerCausesByPartFriday"]
    blockers = [b for order in nonempty(plan_f3["orders"], "orders") for b in order["blockers"]]
    engine = {}
    for blocker in nonempty(blockers, "blockers"):
        causes = engine.setdefault(blocker["partId"], {})
        causes[blocker["cause"]] = causes.get(blocker["cause"], 0) + 1
    compare_mapping(stored, engine, "blockers by part and cause")
    short = sorted(part for part, causes in stored.items() if any(causes.get(cause, 0) for cause in SHORTAGE_CAUSES))
    assert plan_f3["summary"]["partsShort"] == short
    parts = index(plan_f3["parts"], "partId", "the plan's parts")
    assert_same_keys(index(board["parts"], "part", "board.json parts"), parts, "parts")
    reference = index(board["parts"], "part", "board.json parts")
    differences = Differences("parts")
    for part, got in sorted(parts.items()):
        causes = stored.get(part, {})
        differences.check(part + ".ordersBlocked", reference[part]["blockedOrdersWhereBlocker"], got["ordersBlocked"])
        differences.check(part + ".ordersBlocked by cause", sum(causes.values()), got["ordersBlocked"])
        differences.check(part + ".ordersBlockedShelfLife", causes.get("shelf_life", 0), got["ordersBlockedShelfLife"])
        differences.check(part + ".ordersBlockedShortage", sum(causes.get(cause, 0) for cause in SHORTAGE_CAUSES),
                          got["ordersBlockedShortage"])
        differences.check(part + ".short", part in short, got["short"])
        differences.check(part + ".has a decisionDigest", part in short, got["decisionDigest"] is not None)
    differences.done()


def test_part001_shortage(extras, plan_f3):
    stored = index(extras["shortageFriday"], "part", "extras.json shortageFriday")[CANES]
    got = index(plan_f3["parts"], "partId", "the plan's parts")[CANES]
    blocked = [order for order in nonempty(plan_f3["orders"], "orders")
               if any(b["partId"] == CANES and b["cause"] in SHORTAGE_CAUSES for b in order["blockers"])]
    causes = count_by([b for order in plan_f3["orders"] for b in order["blockers"] if b["partId"] == CANES],
                      lambda b: b["cause"])
    assert set(causes) <= set(stored["causes"]), "causes of the canes' blockers: " + repr(causes)
    baskets = {key: 0 for key in DUE_GROUP_KEYS.values()}
    for order in blocked:
        baskets[DUE_GROUP_KEYS[order["dueGroup"]]] += order["remainingBaskets"]
    assert len(stored["orderIds"]) == len(set(stored["orderIds"]))
    compare_mapping({"ordersBlockedShortage": stored["ordersBlocked"], "ordersOnlyBlocker": stored["ordersOnlyBlocker"],
                     "shortageByDueGroup": stored["ordersByDueGroup"], "unitsShort": stored["unitsShort"],
                     "causes": stored["causes"], "orders": sorted(stored["orderIds"]),
                     "baskets by due group": stored["basketsByDueGroup"],
                     # With no reservation, the eligible units are the eligible free units.
                     "eligible": stored["eligibleFreeUnitsAtPlanningBoundary"]},
                    {"ordersBlockedShortage": got["ordersBlockedShortage"], "ordersOnlyBlocker": got["ordersOnlyBlocker"],
                     "shortageByDueGroup": got["shortageByDueGroup"], "unitsShort": got["unitsShort"],
                     "causes": {cause: causes.get(cause, 0) for cause in stored["causes"]},
                     "orders": sorted(order["orderId"] for order in blocked), "baskets by due group": baskets,
                     "eligible": got["stock"]["eligible"]},
                    "the candy canes' shortage")


def test_where_the_canes_run_out(extras, plan_f3, allocation_f3):
    differences = Differences("where the canes run out")
    compare_cane_run_out(extras["caneRunOut"], plan_f3, allocation_f3, differences)
    differences.done()


def test_no_free_stock_blockers(extras, plan_f3):
    stored = extras["afterReleaseOfDueNow"]["blockerCausesByPartFriday"]
    expected = sum(causes.get("no_free_stock", 0) for causes in nonempty(stored.values(), "stored causes"))
    assert expected == sum(entry["causes"]["no_free_stock"] for entry in extras["shortageFriday"])
    blockers = nonempty([b for order in plan_f3["orders"] for b in order["blockers"]], "blockers")
    assert len([b for b in blockers if b["cause"] == "no_free_stock"]) == expected


def test_primary_blocker_counts(board, extras, plan_f3):
    orders = nonempty(plan_f3["orders"], "orders")
    compare_mapping(extras["fridayPrimaryBlockerCounts"],
                    count_by([order for order in orders if order["primaryBlocker"] is not None],
                             lambda order: order["primaryBlocker"]), "primary blockers")
    assert len([order for order in orders if order["primaryBlocker"] is not None]) == board["summary"]["V2"]["blocked"]
    compare_mapping({order["orderId"]: order["blockers"][0]["partId"] if order["blockers"] else None for order in orders},
                    {order["orderId"]: order["primaryBlocker"] for order in orders},
                    "each primary blocker is the first blocker")


def test_undelivered_inbound(board, reading_f3):
    records = rules.inbound_records(reading_f3.document)
    expected, engine = index(board["inbound"], "shipment", "board.json inbound"), index(records, "shipmentId", "inbound")
    assert_same_keys(expected, engine, "undelivered shipments")
    assert [record["shipmentId"] for record in records] == sorted(engine)
    basis = {"past_committed": "pastCommitted", "past_eta": "pastEta"}[reading_f3.document["settings"]["overdueBasis"]]
    differences = Differences("undelivered inbound")
    for shipment_id, want in sorted(expected.items()):
        got = engine[shipment_id]
        for mine, theirs in (("supplierId", "supplierId"), ("status", "status"), ("shipDate", "shipDate"),
                             ("eta", "eta"), ("requestedDelivery", "requested"), ("committedDelivery", "committed"),
                             ("pastCommitted", "pastCommitted"), ("pastEta", "pastEta"), ("overdue", basis)):
            differences.check(shipment_id + "." + mine, want[theirs], got.get(mine, MISSING))
        differences.check(shipment_id + ".lines", sorted((line["part"], line["qty"]) for line in want["lines"]),
                          [(line["partId"], line["quantity"]) for line in got["lines"]])
    differences.check("past committed", len([w for w in expected.values() if w["pastCommitted"]]),
                      len([g for g in records if g.get("pastCommitted") is True]))
    differences.check("past ETA", len([w for w in expected.values() if w["pastEta"]]),
                      len([g for g in records if g.get("pastEta") is True]))
    differences.done()


def test_demonstration_order_lines(extras, reading_f3, plan_f3):
    demo = extras["demonstrationOrder"]
    order = open_order(reading_f3, demo["orderId"])
    compare_mapping({line["lineNumber"]: (line["product"], line["ordered"], line["shipped"], line["remaining"])
                     for line in index(demo["lines"], "lineNumber", "the stored lines").values()},
                    {line["lineNumber"]: (line["basketId"], line["ordered"], line["shipped"], line["remaining"])
                     for line in index(order["lines"], "lineNumber", "the order's lines").values()},
                    "the demonstration order's lines")
    compare_mapping({"status": demo["status"], "customerId": demo["customerId"], "placedDate": demo["placed"],
                     "requestedShipDate": demo["requested"], "committedShipDate": demo["committed"],
                     "remainingBaskets": demo["remainingBaskets"],
                     "plan's remainingBaskets": sum(line["remaining"] for line in demo["lines"])},
                    {"status": order["status"], "customerId": order["customerId"], "placedDate": order["placedDate"],
                     "requestedShipDate": order["requestedShipDate"], "committedShipDate": order["committedShipDate"],
                     "remainingBaskets": order["remainingBaskets"],
                     "plan's remainingBaskets": plan_orders(plan_f3)[demo["orderId"]]["remainingBaskets"]},
                    "the demonstration order")


def test_demonstration_order_recipes(extras, reading_f3):
    recipes = rules.recipes(reading_f3.document)
    lines = nonempty(extras["demonstrationOrder"]["lines"], "the stored lines")
    compare_mapping({line["product"]: {part: row["perUnit"]
                                       for part, row in index(line["bom"], "part", line["product"]).items()}
                     for line in lines},
                    {line["product"]: recipes.get(line["product"], MISSING) for line in lines},
                    "the demonstration order's recipes")


def test_demonstration_order_need(extras, reading_f3, allocation_f3):
    demo = extras["demonstrationOrder"]
    order = open_order(reading_f3, demo["orderId"])
    compare_mapping(demo["need"], rules.need(order, rules.recipes(reading_f3.document)), "need from the rules")
    compare_mapping(demo["need"], allocation_f3.by_order[demo["orderId"]]["need"], "need in the run")


def test_demonstration_order_position(extras, plan_f3):
    demo = extras["demonstrationOrder"]
    orders = plan_orders(plan_f3)
    me = orders[demo["orderId"]]
    others = [order for order_id, order in orders.items() if order_id != demo["orderId"]]
    compare_mapping(demo["positionBreakdown"], {
        "committedBefore": len([o for o in others if o["committedShipDate"] < me["committedShipDate"]]),
        "sameCommittedPlacedBefore": len([o for o in others if o["committedShipDate"] == me["committedShipDate"]
                                          and o["placedDate"] < me["placedDate"]]),
        "sameCommittedSamePlacedSmallerId": len([o for o in others if o["committedShipDate"] == me["committedShipDate"]
                                                 and o["placedDate"] == me["placedDate"]
                                                 and o["orderId"] < me["orderId"]]),
    }, "the orders ahead of the demonstration order")
    assert me["position"] == demo["position"] == sum(demo["positionBreakdown"].values()) + 1
    assert len(orders) == demo["openOrders"]


def test_demonstration_order_dates_and_due_group(extras, plan_f3):
    demo = extras["demonstrationOrder"]
    order = plan_orders(plan_f3)[demo["orderId"]]
    compare_mapping({"shipDateForPlanning": demo["shipDate"], "boundary": demo["boundary"], "dueGroup": demo["dueGroup"],
                     "committedShipDate": demo["committed"], "placedDate": demo["placed"]},
                    {key: order[key] for key in ("shipDateForPlanning", "boundary", "dueGroup", "committedShipDate",
                                                 "placedDate")},
                    "the demonstration order's dates")


def test_demonstration_order_parts_at_its_turn(extras, allocation_f3):
    differences = Differences("the demonstration order's parts at its turn")
    compare_parts_at_turn(extras["demonstrationOrder"], allocation_f3, differences, with_lots=False)
    differences.done()


def test_demonstration_order_state_and_blocker(extras, plan_f3, allocation_f3):
    demo = extras["demonstrationOrder"]
    order = plan_orders(plan_f3)[demo["orderId"]]
    turn = allocate.order_turn(allocation_f3, demo["orderId"])
    stored = nonempty(demo["blockers"], "the stored blockers")
    expected = primary_blocker_order([{"partId": b["part"], "needed": b["needed"], "availableAtTurn": b["availableAtTurn"],
                                       "shortfall": b["shortfall"], "cause": b["cause"]} for b in stored], demo["state"])
    compare_mapping({"state": demo["state"], "blockers": expected, "primaryBlocker": demo["primaryBlocker"],
                     "picks": [(pick["part"], pick["lot"], pick["qty"]) for pick in demo["picks"]],
                     "U and E": {b["part"]: (b["U"], b["E"]) for b in stored}},
                    {"state": order["state"], "blockers": plan_blockers(order), "primaryBlocker": order["primaryBlocker"],
                     "picks": plan_picks(order),
                     "U and E": {b["part"]: (turn[b["part"]]["usable"], turn[b["part"]]["eligible"]) for b in stored}},
                    "the demonstration order's state and blocker")


def test_demonstration_order_lot_statuses(extras, allocation_f3):
    demo = extras["demonstrationOrder"]
    parts = index(demo["parts"], "part", "the stored parts")
    differences = Differences("the lots of the demonstration order's blockers")
    for blocker in nonempty(demo["blockers"], "the stored blockers"):
        statuses = allocate.lot_statuses_at_turn(allocation_f3, demo["orderId"], blocker["part"])
        differences.check(blocker["part"], stored_lot_rows(nonempty(parts[blocker["part"]]["lots"], "stored lots")),
                          lot_rows(statuses))
    differences.done()


def test_demonstration_order_inbound(extras, reading_f3):
    demo = extras["demonstrationOrder"]
    parts = {b["part"] for b in nonempty(demo["blockers"], "the stored blockers")}
    stored = index(demo["inboundForBlockers"], "shipment", "the stored inbound")
    records = [record for record in rules.inbound_records(reading_f3.document)
               if any(line["partId"] in parts for line in record["lines"])]
    engine = index(records, "shipmentId", "the engine's inbound for the blockers")
    assert_same_keys(stored, engine, "inbound shipments of the blocker parts")
    differences = Differences("the demonstration order's inbound")
    for shipment_id, want in sorted(stored.items()):
        got = engine[shipment_id]
        for mine, theirs in (("supplierId", "supplierId"), ("eta", "eta"), ("committedDelivery", "committed"),
                             ("pastCommitted", "pastCommitted"), ("pastEta", "pastEta")):
            differences.check(shipment_id + "." + mine, want[theirs], got[mine])
        differences.check(shipment_id + ".lines", sorted((line["part"], line["qty"]) for line in want["lines"]),
                          sorted((line["partId"], line["quantity"]) for line in got["lines"] if line["partId"] in parts))
    differences.done()


def test_demonstration_order_suppliers(board, extras, reading_f3):
    suppliers = sorted({entry["supplierId"] for entry in nonempty(extras["demonstrationOrder"]["inboundForBlockers"],
                                                                  "the stored inbound")})
    reference = index(board["suppliers"], "supplierId", "board.json suppliers")
    engine = index(rules.supplier_records(reading_f3.document)["suppliers"], "supplierId", "the supplier records")
    compare_mapping({supplier: (reference[supplier]["delivered"], reference[supplier]["onTimeVsRequested"],
                                reference[supplier]["onTimeVsCommitted"]) for supplier in suppliers},
                    {supplier: (engine[supplier]["delivered"], engine[supplier]["onTimeRequested"],
                                engine[supplier]["onTimeCommitted"]) for supplier in suppliers if supplier in engine},
                    "the suppliers of the demonstration order's inbound")


def test_ready_order_lines(board, reading_f3):
    sample = board["sampleReadyOrder"]
    order = open_order(reading_f3, sample["order"]["ID"])
    compare_mapping({line["lineId"]: (line["lineNumber"], line["product"], line["ordered"], line["shipped"],
                                      line["remaining"])
                     for line in index(sample["remainingLines"], "lineId", "the stored lines").values()},
                    {line["lineId"]: (line["lineNumber"], line["basketId"], line["ordered"], line["shipped"],
                                      line["remaining"])
                     for line in index(order["lines"], "lineId", "the order's lines").values()},
                    "the ready order's lines")
    assert order["remainingBaskets"] == sum(line["remaining"] for line in sample["remainingLines"])


def test_ready_order_need(board, reading_f3, allocation_f3):
    sample = board["sampleReadyOrder"]
    order = open_order(reading_f3, sample["order"]["ID"])
    compare_mapping(sample["need"], rules.need(order, rules.recipes(reading_f3.document)), "need from the rules")
    compare_mapping(sample["need"], allocation_f3.by_order[sample["order"]["ID"]]["need"], "need in the run")


def test_ready_order_position_and_dates(board, plan_f3):
    sample = board["sampleReadyOrder"]
    orders = plan_orders(plan_f3)
    me = orders[sample["order"]["ID"]]
    compare_mapping({"position": sample["position"], "shipDateForPlanning": sample["shipDate"],
                     "boundary": sample["boundary"], "committedShipDate": sample["order"]["CommittedShipDate"][:10],
                     "placedDate": sample["order"]["PlacedDate"][:10]},
                    {key: me[key] for key in ("position", "shipDateForPlanning", "boundary", "committedShipDate",
                                              "placedDate")},
                    "the ready order's position and dates")
    ahead = [order for order in orders.values()
             if (order["committedShipDate"], order["placedDate"], order["orderId"])
             < (me["committedShipDate"], me["placedDate"], me["orderId"])]
    assert len(ahead) + 1 == me["position"]


def test_ready_order_picks(board, plan_f3):
    sample = board["sampleReadyOrder"]
    order = plan_orders(plan_f3)[sample["order"]["ID"]]
    assert plan_picks(order) == board_picks(sample) and board_picks(sample)
    assert {pick["lotKind"] for pick in order["picks"]} == {"supplied"}


def test_ready_order_state(board, plan_f3):
    sample = board["sampleReadyOrder"]
    order = plan_orders(plan_f3)[sample["order"]["ID"]]
    assert (order["state"], plan_blockers(order), order["primaryBlocker"]) == (sample["state"], sample["short"], None)


def test_monday_states_against_friday(board, plan_f3, plan_f4):
    monday = board["monday"]["summaryV2"]
    counts = state_counts(plan_f4)
    assert counts["ready"] == (monday["ready"], monday["readyBaskets"])
    assert (counts["short"][0] + counts["no_lasting_stock"][0], counts["short"][1] + counts["no_lasting_stock"][1]) \
        == (monday["blocked"], monday["blockedBaskets"])
    friday, after = readiness(plan_f3), readiness(plan_f4)
    assert_same_keys(friday, after, "Friday's and Monday's orders")
    changed = sorted(order_id for order_id in friday if friday[order_id] != after[order_id])
    stored = board["monday"]["ordersChangingStateV2"]
    assert changed == sorted(entry if isinstance(entry, str) else entry.get("id", entry.get("orderId"))
                             for entry in stored)


def test_monday_stock(board, extras, plan_f4):
    want, stock = board["monday"]["stock"], plan_f4["summary"]["stock"]
    compare_mapping({key: want[key] for key in ("onHand", "expired", "insideWindow", "eligible", "boundaryDate")},
                    {key: stock.get(key, MISSING) for key in ("onHand", "expired", "insideWindow", "eligible",
                                                              "boundaryDate")},
                    "Monday's stock")
    assert extras["mondayNothingReceived"]["strip"]["stock_inside_window"]["value"] == stock["insideWindow"]


def test_monday_units_leaving_eligibility(board, plan_f3, plan_f4, reading_f3, reading_f4):
    expected = board["monday"]["unitsLeavingEligibilityByPart"]
    friday = {lot["lotId"]: lot for lot in rules.lots_by_band(rules.stock_lots(reading_f3.document),
                                                              *settings_of(reading_f3))["eligible"]}
    monday = {lot["lotId"] for lot in rules.lots_by_band(rules.stock_lots(reading_f4.document),
                                                         *settings_of(reading_f4))["eligible"]}
    leaving = {}
    for lot_id, lot in nonempty(sorted(friday.items()), "lots eligible on Friday"):
        if lot_id not in monday:
            leaving[lot["partId"]] = leaving.get(lot["partId"], 0) + lot["quantity"]
    compare_mapping(expected, leaving, "units leaving eligibility, from the lots")
    first, second = index(plan_f3["parts"], "partId", "Friday's parts"), index(plan_f4["parts"], "partId", "Monday's")
    assert_same_keys(first, second, "Friday's and Monday's parts")
    compare_mapping({part: expected.get(part, 0) for part in first},
                    {part: first[part]["stock"]["eligible"] - second[part]["stock"]["eligible"] for part in first},
                    "units leaving eligibility, from the plans' parts")


def test_monday_orders_past_committed(board, extras, plan_f3, plan_f4):
    monday = board["monday"]
    assert plan_f3["summary"]["pastCommittedOrders"] == monday["pastCommittedFriday"]
    assert plan_f4["summary"]["pastCommittedOrders"] == monday["pastCommittedMonday"]
    assert extras["mondayNothingReceived"]["strip"]["orders_past_committed"]["value"] == monday["pastCommittedMonday"]
    friday = {order["orderId"] for order in nonempty(plan_f3["orders"], "orders") if order["dueGroup"] == "overdue"}
    after = {order["orderId"] for order in nonempty(plan_f4["orders"], "orders") if order["dueGroup"] == "overdue"}
    newly = nonempty(monday["newlyPastCommitted"], "orders newly past committed")
    assert len(newly) == len(set(newly))
    assert sorted(after - friday) == sorted(newly)
    assert not friday - after


def test_monday_states_by_due_group(extras, plan_f4):
    stored = extras["mondayNothingReceived"]
    compare_due_groups(plan_f4, stored["statesByDueGroup"], "Monday")
    short = index(stored["shortParts"], "part", "Monday's short parts")
    assert plan_f4["summary"]["partsShort"] == sorted(short)
    parts = index(plan_f4["parts"], "partId", "Monday's parts")
    compare_mapping({part: (entry["ordersByDueGroup"], entry["ordersBlocked"], entry["ordersOnlyBlocker"],
                            entry["unitsShort"]) for part, entry in short.items()},
                    {part: (parts[part]["shortageByDueGroup"], parts[part]["ordersBlockedShortage"],
                            parts[part]["ordersOnlyBlocker"], parts[part]["unitsShort"]) for part in short},
                    "Monday's short parts")


def test_the_other_readings_changes(board, extras, plan_f3, counts_plan_f3):
    cross = board["crossChecks"]["otherReadingV2"]
    counts = state_counts(counts_plan_f3)
    compare_mapping({"ready": (cross["ready"], cross["readyBaskets"]), "not ready": (cross["blocked"],
                                                                                     cross["blockedBaskets"]),
                     "eligible units": board["summary"]["stock"]["eligibleUnderTheOtherReading"]},
                    {"ready": counts["ready"],
                     "not ready": (counts["short"][0] + counts["no_lasting_stock"][0],
                                   counts["short"][1] + counts["no_lasting_stock"][1]),
                     "eligible units": counts_plan_f3["summary"]["stock"]["eligible"]},
                    "the plan under the other reading, counts")
    compare_mapping(cross["blockedByCause"], blocked_by_cause(counts_plan_f3), "blocked by cause, counts")
    positions = {order["orderId"]: order["position"] for order in plan_f3["orders"]}
    stored = extras["otherReadingChanges"]
    compare_changes(state_changes(plan_f3, counts_plan_f3), stored, positions, "the other reading's changes")
    engine = plan_orders(counts_plan_f3)
    compare_mapping({entry["orderId"]: sorted(entry["blockingParts"]) for entry in stored["orders"]},
                    {entry["orderId"]: sorted(b["partId"] for b in engine[entry["orderId"]]["blockers"])
                     for entry in stored["orders"]},
                    "the blockers of the orders that change")


def test_requested_priority_changes(board, plan_f3):
    document = build_input(FRIDAY)
    # The reserved priority rule: requested ship date, then placed date, then order id.
    document["settings"]["priorityRule"] = "requested_placed_id"
    requested = plan_of(document)
    want = board["summary"]["requestedPriorityV2"]
    counts = state_counts(requested)
    compare_mapping({"ready": (want["ready"], want["readyBaskets"]), "not ready": (want["blocked"], want["blockedBaskets"]),
                     "by cause": want["blockedByCause"]},
                    {"ready": counts["ready"],
                     "not ready": (counts["short"][0] + counts["no_lasting_stock"][0],
                                   counts["short"][1] + counts["no_lasting_stock"][1]),
                     "by cause": blocked_by_cause(requested)},
                    "the plan under the requested-date rule")
    before, after = readiness(plan_f3), readiness(requested)
    assert_same_keys(before, after, "the orders of the two plans")
    changed = {order_id for order_id in before if before[order_id] != after[order_id]}
    assert len(changed) == board["summary"]["priorityPreviewChangesV2"]
    examples = nonempty(board["summary"]["priorityPreviewExamples"], "stored examples")
    compare_mapping({entry["id"]: (entry["committedPriority"], entry["requestedPriority"], True) for entry in examples},
                    {entry["id"]: (before[entry["id"]], after[entry["id"]], entry["id"] in changed)
                     for entry in examples},
                    "the stored examples of the requested-date rule")


def test_inbound_is_not_stock(board, plan_f3):
    document = build_input(FRIDAY)
    assert document["inbound"], "the snapshot has undelivered inbound"
    document["inbound"] = []
    without = plan_of(document)
    assert state_counts(plan_f3)["ready"][0] == board["summary"]["V2"]["ready"]
    compare_mapping({"orders": plan_f3["orders"], "byState": plan_f3["summary"]["byState"],
                     "byDueGroup": plan_f3["summary"]["byDueGroup"], "stock": plan_f3["summary"]["stock"],
                     "planDigest": plan_f3["planDigest"]},
                    {"orders": without["orders"], "byState": without["summary"]["byState"],
                     "byDueGroup": without["summary"]["byDueGroup"], "stock": without["summary"]["stock"],
                     "planDigest": without["planDigest"]},
                    "the plan without its inbound")


# Further agreement with the reference, beyond the figures above.

def test_order_dates_agree_with_the_reference(board, plan_f3):
    reference, engine = board_orders(board), plan_orders(plan_f3)
    assert_same_keys(reference, engine, "the open orders")
    differences = Differences("order dates")
    for order_id, want in sorted(reference.items()):
        got = engine[order_id]
        for mine, theirs in (("committedShipDate", "committed"), ("placedDate", "placed"),
                             ("shipDateForPlanning", "proposedShipDate"), ("boundary", "expiryBoundary"),
                             ("remainingBaskets", "remainingBaskets")):
            differences.check(order_id + "." + mine, want[theirs], got.get(mine, MISSING))
    differences.done()


def test_supplier_records_for_every_supplier(board, reading_f3):
    reference = index(board["suppliers"], "supplierId", "board.json suppliers")
    records = rules.supplier_records(reading_f3.document)
    # board.json writes the record of all suppliers under the id ALL.
    engine = dict(index(records["suppliers"], "supplierId", "the supplier records"), ALL=records["all"])
    assert [record["supplierId"] for record in records["suppliers"]] == sorted(set(engine) - {"ALL"})
    compare_mapping({supplier: (want["delivered"], want["onTimeVsRequested"], want["onTimeVsCommitted"])
                     for supplier, want in reference.items()},
                    {supplier: (got["delivered"], got["onTimeRequested"], got["onTimeCommitted"])
                     for supplier, got in engine.items()},
                    "supplier records")
    first, last = board["suppliersDateRange"]
    assert (records["all"]["firstDelivery"], records["all"]["lastDelivery"]) == (first, last)


# Every key of the reference files that the tests above read. A "*" stands for every entry of a
# list or every value of an object, and each entry must hold the keys after it.
REFERENCE_KEYS = {
    "board": [
        "planningDate",
        "summary.V2.open", "summary.V2.ready", "summary.V2.blocked", "summary.V2.readyBaskets",
        "summary.V2.blockedBaskets", "summary.V2.blockedByCause.both", "summary.V2.blockedByCause.onlyShelfLife",
        "summary.V2.blockedByCause.onlyTakenByEarlierOrders",
        "summary.openByStatus", "summary.excludedNothingRemaining", "summary.remainingBaskets",
        "summary.pastCommittedAtP",
        "summary.stock.onHand", "summary.stock.expired", "summary.stock.insideWindow", "summary.stock.eligible",
        "summary.stock.boundaryDate", "summary.stock.eligibleUnderTheOtherReading", "summary.stock.zeroQtyLots",
        "summary.stock.lotsWithinOneDayOfBoundary.*.lot", "summary.stock.lotsWithinOneDayOfBoundary.*.part",
        "summary.stock.lotsWithinOneDayOfBoundary.*.qty", "summary.stock.lotsWithinOneDayOfBoundary.*.expiry",
        "summary.requestedPriorityV2.ready", "summary.requestedPriorityV2.readyBaskets",
        "summary.requestedPriorityV2.blocked", "summary.requestedPriorityV2.blockedBaskets",
        "summary.requestedPriorityV2.blockedByCause", "summary.priorityPreviewChangesV2",
        "summary.priorityPreviewExamples.*.id", "summary.priorityPreviewExamples.*.committedPriority",
        "summary.priorityPreviewExamples.*.requestedPriority",
        "orders.*.id", "orders.*.status", "orders.*.position", "orders.*.state", "orders.*.committed",
        "orders.*.placed", "orders.*.proposedShipDate", "orders.*.expiryBoundary", "orders.*.remainingBaskets",
        "orders.*.picks", "orders.*.blockers",
        "orders.*.picks.*.part", "orders.*.picks.*.lot", "orders.*.picks.*.qty", "orders.*.picks.*.expiry",
        "orders.*.picks.*.hypothetical",
        "orders.*.blockers.*.part", "orders.*.blockers.*.needed", "orders.*.blockers.*.availableAtTurn",
        "orders.*.blockers.*.shortfall", "orders.*.blockers.*.cause",
        "parts.*.part", "parts.*.onHand", "parts.*.eligibleUnitsV1", "parts.*.demandAllOpen",
        "parts.*.demandCommittedOnOrBeforeP", "parts.*.blockedOrdersWhereBlocker",
        "parts.*.blockedOrdersWhereOnlyBlocker",
        "inbound.*.shipment", "inbound.*.supplierId", "inbound.*.status", "inbound.*.shipDate", "inbound.*.eta",
        "inbound.*.requested", "inbound.*.committed", "inbound.*.pastCommitted", "inbound.*.pastEta",
        "inbound.*.lines.*.part", "inbound.*.lines.*.qty",
        "crossChecks.otherReadingV2.ready", "crossChecks.otherReadingV2.readyBaskets",
        "crossChecks.otherReadingV2.blocked", "crossChecks.otherReadingV2.blockedBaskets",
        "crossChecks.otherReadingV2.blockedByCause",
        "suppliers.*.supplierId", "suppliers.*.delivered", "suppliers.*.onTimeVsRequested",
        "suppliers.*.onTimeVsCommitted", "suppliersDateRange",
        "monday.planningDate", "monday.stock.onHand", "monday.stock.expired", "monday.stock.insideWindow",
        "monday.stock.eligible", "monday.stock.boundaryDate", "monday.stock.lotsWithinOneDayOfBoundary.*.lot",
        "monday.unitsLeavingEligibilityByPart", "monday.summaryV2.ready", "monday.summaryV2.readyBaskets",
        "monday.summaryV2.blocked", "monday.summaryV2.blockedBaskets", "monday.ordersChangingStateV2",
        "monday.pastCommittedFriday", "monday.pastCommittedMonday", "monday.newlyPastCommitted",
        "demoOrder.order.ID", "demoOrder.position", "demoOrder.state", "demoOrder.picks.*.expiry",
        "sampleReadyOrder.order.ID", "sampleReadyOrder.order.CommittedShipDate", "sampleReadyOrder.order.PlacedDate",
        "sampleReadyOrder.remainingLines.*.lineId", "sampleReadyOrder.remainingLines.*.lineNumber",
        "sampleReadyOrder.remainingLines.*.product", "sampleReadyOrder.remainingLines.*.ordered",
        "sampleReadyOrder.remainingLines.*.shipped", "sampleReadyOrder.remainingLines.*.remaining",
        "sampleReadyOrder.need", "sampleReadyOrder.position", "sampleReadyOrder.state", "sampleReadyOrder.shipDate",
        "sampleReadyOrder.boundary", "sampleReadyOrder.short", "sampleReadyOrder.picks.*.expiry",
        "oddities.inventoryZeroQtyLots.count", "oddities.inventoryZeroQtyLots.example",
    ],
    "extras": [
        "fridayStatesByDueGroup.*.*.orders", "fridayStatesByDueGroup.*.*.baskets",
        "afterReleaseOfDueNow.dueNowSelected", "afterReleaseOfDueNow.blockerCausesByPartFriday.*",
        "meta.crossChecks.fridayReadyDueNow.orders", "meta.crossChecks.fridayReadyDueNow.baskets",
        "otherReadingChanges.ordersChanged", "otherReadingChanges.readyOrders",
        "otherReadingChanges.transitions", "otherReadingChanges.orders.*.orderId",
        "otherReadingChanges.orders.*.from", "otherReadingChanges.orders.*.to",
        "otherReadingChanges.orders.*.position", "otherReadingChanges.orders.*.blockingParts",
        "otherReadingChanges.leavingReady.*.orderId", "otherReadingChanges.leavingReady.*.position",
        "caneRunOut.partId", "caneRunOut.ordersTaking", "caneRunOut.usableUnits", "caneRunOut.unitsTaken",
        "caneRunOut.runOutPosition", "caneRunOut.runOutOrderId", "caneRunOut.firstShortPosition",
        "caneRunOut.firstShortOrderId",
        "demonstrationOrder.orderId", "demonstrationOrder.position", "demonstrationOrder.dueGroup",
        "demonstrationOrder.state", "demonstrationOrder.picks", "demonstrationOrder.need",
        "demonstrationOrder.primaryBlocker", "demonstrationOrder.shipDate", "demonstrationOrder.boundary",
        "demonstrationOrder.committed", "demonstrationOrder.placed", "demonstrationOrder.requested",
        "demonstrationOrder.status", "demonstrationOrder.customerId", "demonstrationOrder.remainingBaskets",
        "demonstrationOrder.openOrders", "demonstrationOrder.positionBreakdown.committedBefore",
        "demonstrationOrder.positionBreakdown.sameCommittedPlacedBefore",
        "demonstrationOrder.positionBreakdown.sameCommittedSamePlacedSmallerId",
        "demonstrationOrder.blockers.*.part", "demonstrationOrder.blockers.*.needed",
        "demonstrationOrder.blockers.*.availableAtTurn", "demonstrationOrder.blockers.*.shortfall",
        "demonstrationOrder.blockers.*.cause", "demonstrationOrder.blockers.*.U", "demonstrationOrder.blockers.*.E",
        "demonstrationOrder.parts.*.part", "demonstrationOrder.parts.*.needed",
        "demonstrationOrder.parts.*.eligibleFreeAtStart", "demonstrationOrder.parts.*.takenByEarlierOrders",
        "demonstrationOrder.parts.*.availableAtTurn", "demonstrationOrder.parts.*.firstLotFirstToExpireWouldTake",
        "demonstrationOrder.parts.*.lots.*.lotId", "demonstrationOrder.parts.*.lots.*.expiry",
        "demonstrationOrder.parts.*.lots.*.quantity", "demonstrationOrder.parts.*.lots.*.status",
        "demonstrationOrder.parts.*.lots.*.freeAtStart", "demonstrationOrder.parts.*.lots.*.freeAtTurn",
        "demonstrationOrder.lines.*.lineNumber", "demonstrationOrder.lines.*.product",
        "demonstrationOrder.lines.*.ordered", "demonstrationOrder.lines.*.shipped",
        "demonstrationOrder.lines.*.remaining", "demonstrationOrder.lines.*.bom.*.part",
        "demonstrationOrder.lines.*.bom.*.perUnit",
        "demonstrationOrder.inboundForBlockers.*.shipment", "demonstrationOrder.inboundForBlockers.*.supplierId",
        "demonstrationOrder.inboundForBlockers.*.eta", "demonstrationOrder.inboundForBlockers.*.committed",
        "demonstrationOrder.inboundForBlockers.*.pastCommitted", "demonstrationOrder.inboundForBlockers.*.pastEta",
        "demonstrationOrder.inboundForBlockers.*.lines.*.part", "demonstrationOrder.inboundForBlockers.*.lines.*.qty",
        "fridayStrip.stock_inside_window.lots", "fridayStrip.stock_inside_window.value",
        "fridayStrip.orders_past_committed.value",
        "mondayNothingReceived.planningDate", "mondayNothingReceived.againstFriday.orders",
        "mondayNothingReceived.againstFriday.ordersChanged", "mondayNothingReceived.againstFriday.transitions",
        "mondayNothingReceived.statesByDueGroup.*.*.orders", "mondayNothingReceived.statesByDueGroup.*.*.baskets",
        "mondayNothingReceived.strip.planningDate", "mondayNothingReceived.strip.orders_past_committed.value",
        "mondayNothingReceived.strip.stock_inside_window.value", "mondayNothingReceived.strip.stock_inside_window.from",
        "mondayNothingReceived.strip.stock_inside_window.to", "mondayNothingReceived.strip.stock_inside_window.lots",
        "mondayNothingReceived.strip.supplier_on_time.numerator",
        "mondayNothingReceived.strip.supplier_on_time.secondNumerator",
        "mondayNothingReceived.strip.supplier_on_time.denominator",
        "mondayNothingReceived.primaryBlockerCounts.*", "mondayNothingReceived.shortParts.*.part",
        "mondayNothingReceived.shortParts.*.ordersByDueGroup", "mondayNothingReceived.shortParts.*.ordersBlocked",
        "mondayNothingReceived.shortParts.*.ordersOnlyBlocker", "mondayNothingReceived.shortParts.*.unitsShort",
        "shortageFriday.*.part", "shortageFriday.*.ordersBlocked", "shortageFriday.*.ordersOnlyBlocker",
        "shortageFriday.*.ordersByDueGroup", "shortageFriday.*.unitsShort", "shortageFriday.*.causes.no_free_stock",
        "shortageFriday.*.orderIds", "shortageFriday.*.basketsByDueGroup",
        "shortageFriday.*.eligibleFreeUnitsAtPlanningBoundary",
    ],
}


def values_at(document, path):
    """Every value a key path reaches; a missing key, or a step that reaches nothing, fails with the path so far."""
    values = [document]
    walked = []
    for part in path.split("."):
        walked.append(part)
        reached = []
        for value in values:
            if part == "*":
                assert isinstance(value, (list, dict)), ".".join(walked) + ": neither a list nor an object"
                reached += list(value.values()) if isinstance(value, dict) else list(value)
            else:
                assert isinstance(value, dict) and part in value, ".".join(walked) + ": no such key"
                reached.append(value[part])
        assert reached, ".".join(walked) + ": reaches nothing"
        values = reached
    return values


@pytest.mark.parametrize("name", sorted(REFERENCE_KEYS))
def test_the_reference_holds_every_key_read_here(request, name):
    document = request.getfixturevalue(name)
    paths = nonempty(REFERENCE_KEYS[name], name + ": key paths")
    for path in paths:
        values_at(document, path)


def test_after_release_of_due_now(released_due_now, board, extras, plan_f3):
    """Friday once the orders due now are released and their picks reserved, against afterReleaseOfDueNow.

    Only the released orders change state; every candy cane blocker keeps what it needs and
    what it lacks, its cause now no free stock; every other part's blockers stay as on Friday;
    the canes stay the only short part; the reserved units and lots are the release's picks.
    """
    from conftest import clean_reading

    stored = extras["afterReleaseOfDueNow"]
    document = build_input(FRIDAY, releases=released_due_now["releases"],
                           reservations=released_due_now["reservations"])
    plan = plan_of(document)
    friday, after = plan_orders(plan_f3), plan_orders(plan)

    # The plan holds the release, and only its orders are released.
    released = sorted(order_id for order_id, order in after.items() if order["state"] == "released")
    assert released == released_due_now["orderIds"], "the plan does not hold the release of the orders due now"
    assert {after[order_id]["releaseId"] for order_id in released} == {released_due_now["releaseId"]}

    # The states by due group and by state.
    compare_due_groups(plan, stored["statesByDueGroup"], "after the release of the orders due now")

    # Against Friday: the orders that change, their transitions, due groups, baskets and blocking parts.
    against = stored["againstFriday"]
    rows = index(against["orders"], "orderId", "afterReleaseOfDueNow.againstFriday.orders")
    changes = state_changes(plan_f3, plan)
    assert_same_keys(rows, changes, "the orders whose state changes")
    differences = Differences("after the release of the orders due now, against Friday")
    differences.check("ordersChanged", against["ordersChanged"], len(changes))
    differences.check("transitions", against["transitions"], count_by(changes.values(), lambda change: change))
    for order_id, row in sorted(rows.items()):
        got = after[order_id]
        differences.check(order_id + ".change", row["from"] + "->" + row["to"], changes[order_id])
        differences.check(order_id + ".dueGroup", row["dueGroup"], DUE_GROUP_KEYS[got["dueGroup"]])
        differences.check(order_id + ".remainingBaskets", row["remainingBaskets"], got["remainingBaskets"])
        differences.check(order_id + ".blockingParts", row["blockingParts"],
                          sorted(blocker["partId"] for blocker in got["blockers"]))
    differences.done()

    # The candy canes' blockers: the same orders, each keeping needed and shortfall.
    part001 = stored["part001Blockers"]

    def cane_blockers(orders):
        found = {}
        for order_id, order in orders.items():
            for blocker in order["blockers"]:
                if blocker["partId"] == CANES:
                    assert order_id not in found, order_id + " has two candy cane blockers"
                    found[order_id] = blocker
        return found

    before_blockers, after_blockers = cane_blockers(friday), cane_blockers(after)
    assert_same_keys(before_blockers, after_blockers, "the orders blocked by the candy canes")
    kept = [order_id for order_id in sorted(before_blockers)
            if (before_blockers[order_id]["needed"], before_blockers[order_id]["shortfall"])
            == (after_blockers[order_id]["needed"], after_blockers[order_id]["shortfall"])]
    parts_before = index(plan_f3["parts"], "partId", "Friday's parts")
    parts_after = index(plan["parts"], "partId", "the parts after the release")
    compare_mapping({"friday": part001["friday"], "after": part001["after"],
                     "neededAndShortfallUnchanged": part001["neededAndShortfallUnchanged"],
                     "allUnchanged": part001["allUnchanged"],
                     "unitsShortFriday": part001["unitsShortFriday"], "unitsShortAfter": part001["unitsShortAfter"],
                     "causes after": {"no_free_stock": part001["after"]}},
                    {"friday": len(before_blockers), "after": len(after_blockers),
                     "neededAndShortfallUnchanged": len(kept),
                     "allUnchanged": len(kept) == len(before_blockers) == len(after_blockers),
                     "unitsShortFriday": parts_before[CANES]["unitsShort"],
                     "unitsShortAfter": parts_after[CANES]["unitsShort"],
                     "causes after": count_by(after_blockers.values(), lambda blocker: blocker["cause"])},
                    "the candy canes' blockers")

    # Blockers by part and cause: as stored after the release, and every other part as on Friday.
    causes_after = {}
    for blocker in nonempty([b for order in plan["orders"] for b in order["blockers"]], "blockers after the release"):
        causes = causes_after.setdefault(blocker["partId"], {})
        causes[blocker["cause"]] = causes.get(blocker["cause"], 0) + 1
    compare_mapping(stored["blockerCausesByPart"], causes_after, "blockers by part and cause after the release")
    friday_causes = stored["blockerCausesByPartFriday"]
    assert_same_keys(friday_causes, causes_after, "the parts with blockers, Friday and after the release")
    others = nonempty([part for part in sorted(friday_causes) if part != CANES], "the other parts with blockers")
    compare_mapping({part: friday_causes[part] for part in others}, {part: causes_after[part] for part in others},
                    "every other part's blockers, Friday and after the release")

    # The short parts.
    short = index(stored["shortParts"], "part", "afterReleaseOfDueNow.shortParts")
    assert plan["summary"]["partsShort"] == sorted(short), plan["summary"]["partsShort"]
    reading = clean_reading(document)
    planning_date, shelf_life_days, too_soon = settings_of(reading)
    free = rules.free_quantities(rules.stock_lots(reading.document), rules.reserved_by_lot(reading.document))
    for part, want in sorted(short.items()):
        got = parts_after[part]
        blocked = [order for order in plan["orders"]
                   if any(b["partId"] == part and b["cause"] in SHORTAGE_CAUSES for b in order["blockers"])]
        assert blocked, part + ": no order is blocked by it"
        baskets = {key: 0 for key in DUE_GROUP_KEYS.values()}
        for order in blocked:
            baskets[DUE_GROUP_KEYS[order["dueGroup"]]] += order["remainingBaskets"]
        causes = count_by([b for order in plan["orders"] for b in order["blockers"] if b["partId"] == part],
                          lambda b: b["cause"])
        assert set(causes) <= set(want["causes"]), part + ": causes " + repr(causes)
        part_lots = [lot for lot in rules.stock_lots(reading.document) if lot["partId"] == part]
        eligible_lots = rules.lots_by_band(part_lots, planning_date, shelf_life_days, too_soon)["eligible"]
        assert len(want["orderIds"]) == len(set(want["orderIds"])), part + ": an order is listed twice"
        compare_mapping({"short": True, "ordersBlockedShortage": want["ordersBlocked"],
                         "ordersOnlyBlocker": want["ordersOnlyBlocker"], "shortageByDueGroup": want["ordersByDueGroup"],
                         "unitsShort": want["unitsShort"], "causes": want["causes"], "orders": sorted(want["orderIds"]),
                         "baskets by due group": want["basketsByDueGroup"],
                         "eligible free units": want["eligibleFreeUnitsAtPlanningBoundary"]},
                        {"short": got["short"], "ordersBlockedShortage": got["ordersBlockedShortage"],
                         "ordersOnlyBlocker": got["ordersOnlyBlocker"], "shortageByDueGroup": got["shortageByDueGroup"],
                         "unitsShort": got["unitsShort"],
                         "causes": {cause: causes.get(cause, 0) for cause in want["causes"]},
                         "orders": sorted(order["orderId"] for order in blocked), "baskets by due group": baskets,
                         "eligible free units": sum(free[lot["lotId"]] for lot in eligible_lots)},
                        part + " after the release")

    # The reserved units by part and the reserved lots: the release's picks, as the plan's stock shows them.
    reservations = nonempty(released_due_now["reservations"], "the release's reservations")
    lot_parts = {lot["lotId"]: lot["partId"] for lot in rules.stock_lots(reading.document)}
    by_part = {}
    for row in reservations:
        assert row["lotId"] in lot_parts, "a reservation on a lot the input does not hold: " + row["lotId"]
        by_part[lot_parts[row["lotId"]]] = by_part.get(lot_parts[row["lotId"]], 0) + row["quantity"]
    compare_mapping(stored["reservedUnitsByPart"], by_part, "the release's units by part")
    compare_mapping(stored["reservedUnitsByPart"],
                    {part: row["stock"]["reserved"] for part, row in parts_after.items() if row["stock"]["reserved"]},
                    "the plan's reserved units by part")
    assert plan["summary"]["stock"]["reserved"] == sum(stored["reservedUnitsByPart"].values())
    assert len({row["lotId"] for row in reservations}) == stored["reservedLots"]
