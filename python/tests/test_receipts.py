"""What a dock receipt would change, through receipt_preview_json, held to the reference figures.

Every expected figure of the contest's data is read at run time from tests/reference/receipts.json,
which python/scripts/receipt_reference.py writes from the reference calculation's figures for
receipts. Each scenario there is one preview: the receipt it previews (its id, the shipment and
the lines with their expiry dates), the receipts already recorded under it, and whether the orders
due now were released first, as the release of the conftest fixture released_due_now releases
them. The refusals, the order of lots and the names are shown on small hand-made inputs.
"""

import json
import time

import pytest

from conftest import FRIDAY, REFERENCE, allocation_of, build_input, clean_reading
from contrast_engine import allocate, canonical, effects, receipts
from test_evidence import ok_result, refusal

ENTRY = "receipt_preview_json"
DUE_NOW = ("overdue", "today")
DUE_GROUPS = ("overdue", "today", "next_7_days", "later")
ORDER_REF_FIELDS = {"orderId", "position", "customerName", "committedShipDate", "dueGroup", "remainingBaskets",
                    "shortOf"}
LINE_FIELDS = {"partId", "partName", "quantity", "shipped", "expiryDate", "unitsPicked", "waitingOrders",
               "waitingDueNow", "suitedOrders", "suitedDueNow", "gainedUsingLot", "earliestBoundary",
               "everyOrderFrom", "expiredOnArrival"}
CHANGE_FIELDS = {"ordersGained", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets",
                 "gainedDueNow", "gainedByDueGroup", "lostByDueGroup", "lostByPart", "otherChanges", "gained", "lost",
                 "after", "shortages"}
RESULT_FIELDS = {"shipment", "lines", "change"}
COUNTS = ("ordersGained", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets", "gainedDueNow")
STATES = ("ready", "short", "noLastingStock", "released")
# The most orders a list names, and the bound on one preview of the contest's data, in seconds. The bound is
# generous on purpose: the check runs on a machine others share, and one preview measured from 0.3 s to 0.9 s
# there. The measured time is printed past the output capture, so every run's log holds it.
LIST_LIMIT = 50
PREVIEW_SECONDS_BOUND = 5


def _load_reference():
    with open(REFERENCE / "receipts.json", encoding="utf-8") as handle:
        return json.load(handle)


FIGURES = _load_reference()
SCENARIOS = sorted(FIGURES["scenarios"])


def shipment_id(key):
    return FIGURES["shipments"][key]["id"]


def receipt_row(receipt, shipment_key):
    """A receipt already recorded, as the engine's input holds it."""
    return {"receiptId": receipt["receiptId"], "shipmentId": shipment_id(shipment_key), "kind": "dock",
            "receivedOn": FRIDAY, "lines": [dict(line) for line in receipt["lines"]]}


def scenario_input(scenario, released_due_now):
    """The input a scenario's receipt is previewed on, as JSON text."""
    receipts_in = [receipt_row(receipt, receipt["shipment"]) for receipt in scenario["recorded"]]
    if scenario["released"]:
        document = build_input(FRIDAY, releases=released_due_now["releases"],
                               reservations=released_due_now["reservations"], receipts=receipts_in)
    else:
        document = build_input(FRIDAY, receipts=receipts_in)
    return json.dumps(document)


def preview_request(receipt, shipment_key, list_limit=LIST_LIMIT, **changes):
    request = {"receiptId": receipt["receiptId"], "shipmentId": shipment_id(shipment_key), "receivedOn": FRIDAY,
               "lines": [dict(line) for line in receipt["lines"]], "listLimit": list_limit}
    request.update(changes)
    return json.dumps(request)


def preview(input_text, request_text):
    answer = ok_result(ENTRY, input_text, request_text)
    assert set(answer) == RESULT_FIELDS, sorted(answer)
    assert set(answer["change"]) == CHANGE_FIELDS, sorted(answer["change"])
    return answer


@pytest.fixture(scope="module")
def friday_text():
    return json.dumps(build_input(FRIDAY))


@pytest.fixture(scope="module")
def answers(released_due_now):
    """Each scenario's preview, computed once."""
    out = {}
    for key in SCENARIOS:
        scenario = FIGURES["scenarios"][key]
        out[key] = preview(scenario_input(scenario, released_due_now),
                           preview_request(scenario["preview"], scenario["shipment"]))
    return out


def gained_in_order(rows):
    """The reference's gained orders as the preview lists them: due now first, then by queue position."""
    return sorted(rows, key=lambda row: (0 if row["dueGroup"] in DUE_NOW else 1, row["position"]))


def short_ids(rows):
    return {row["partId"]: (row["ordersBlocked"], row["dueNowBlocked"]) for row in rows}


def by_due_group(rows):
    """The reference's orders counted by due group, with their total, as the preview counts them."""
    return dict({group: sum(1 for row in rows if row["dueGroup"] == group) for group in DUE_GROUPS}, total=len(rows))


def lot_id(receipt, part_id):
    """The id of the lot a receipt's line becomes: the receipt's id, a dot, the part's id."""
    return receipt["receiptId"] + "." + part_id


# The bases: the plan each scenario is previewed on is the reference's.

def test_the_two_bases_are_the_references(friday_text, released_due_now):
    """The plan each scenario is previewed on has the reference's counts, and the parts short in it.

    A receipt with a date before the planning date changes nothing, so its preview's board after
    is the base's own.
    """
    after_release = json.dumps(build_input(FRIDAY, releases=released_due_now["releases"],
                                           reservations=released_due_now["reservations"]))
    assert len(released_due_now["orderIds"]) == FIGURES["afterReleaseOfDueNow"]["released"]
    receipt = {"receiptId": "rc-1-1", "lines": [{"partId": part_id, "quantity": quantity, "expiryDate": "2026-12-10"}
                                                for part_id, quantity in FIGURES["shipments"]["a91f55ee"]["lines"].items()]}
    for text, stored in ((friday_text, FIGURES["friday"]), (after_release, FIGURES["afterReleaseOfDueNow"])):
        change = preview(text, preview_request(receipt, "a91f55ee"))["change"]
        assert (change["ordersGained"], change["ordersLost"], sum(change["otherChanges"].values())) == (0, 0, 0)
        after = change["after"]
        assert {name: after[name] for name in STATES} == {name: stored["after"][name] for name in STATES}
        assert {name: after["dueNow"][name] for name in ("orders", "ready", "released")} == stored["after"]["dueNow"]
        assert short_ids(change["shortages"]["continuing"]) == short_ids(stored["shortAfter"])
        assert change["shortages"]["opened"] == change["shortages"]["closed"] == []


# Every scenario of the reference.

@pytest.mark.parametrize("key", SCENARIOS)
def test_the_change_is_the_references(answers, key):
    stored = FIGURES["scenarios"][key]["change"]
    change = answers[key]["change"]
    assert {name: change[name] for name in COUNTS} == {name: stored[name] for name in COUNTS}
    assert change["gainedByDueGroup"] == dict(stored["gainedByDueGroup"], total=stored["ordersGained"])
    assert change["gainedByDueGroup"] == by_due_group(stored["gained"])
    assert change["lostByDueGroup"] == by_due_group(stored["lost"])
    assert change["lostByDueGroup"]["total"] == stored["ordersLost"]
    assert {entry["partId"]: entry["orders"] for entry in change["lostByPart"]} == stored["lostByPart"]
    moves = {"shortToNoLastingStock": ("short", "no_lasting_stock"),
             "noLastingStockToShort": ("no_lasting_stock", "short")}
    assert change["otherChanges"] == {name: sum(1 for row in stored["other"] if (row["from"], row["to"]) == pair)
                                      for name, pair in moves.items()}
    assert sum(change["otherChanges"].values()) == stored["otherStateChanges"]


@pytest.mark.parametrize("key", SCENARIOS)
def test_the_lists_are_the_references(answers, key):
    stored = FIGURES["scenarios"][key]["change"]
    change = answers[key]["change"]
    for name, rows in (("gained", gained_in_order(stored["gained"])), ("lost", stored["lost"])):
        listed = change[name]
        assert (listed["total"], listed["more"]) == (len(rows), max(len(rows) - LIST_LIMIT, 0)), name
        assert [set(order) for order in listed["orders"]] == [ORDER_REF_FIELDS] * min(len(rows), LIST_LIMIT), name
        assert ([(order["orderId"], order["position"], order["dueGroup"], order["remainingBaskets"])
                 for order in listed["orders"]]
                == [(row["orderId"], row["position"], row["dueGroup"], row["remainingBaskets"])
                    for row in rows[:LIST_LIMIT]]), name
    assert all(order["shortOf"] == [] for order in change["gained"]["orders"])
    assert ([[part["partId"] for part in order["shortOf"]] for order in change["lost"]["orders"]]
            == [row["blockingParts"] for row in stored["lost"][:LIST_LIMIT]])


@pytest.mark.parametrize("key", SCENARIOS)
def test_the_board_after_is_the_references(answers, key):
    stored = FIGURES["scenarios"][key]
    after = answers[key]["change"]["after"]
    assert {name: after[name] for name in STATES} == {name: stored["after"][name] for name in STATES}
    assert all(set(after[name]) == {"orders", "baskets"} for name in STATES)
    due_now = after["dueNow"]
    assert {name: due_now[name] for name in ("orders", "ready", "released")} == stored["after"]["dueNow"]
    assert due_now["short"] + due_now["noLastingStock"] == due_now["orders"] - due_now["ready"] - due_now["released"]


@pytest.mark.parametrize("key", SCENARIOS)
def test_the_shortages_are_the_references(answers, key):
    stored = FIGURES["scenarios"][key]
    shortages = answers[key]["change"]["shortages"]
    before, after = short_ids(stored["shortBefore"]), short_ids(stored["shortAfter"])
    assert short_ids(shortages["continuing"]) == {part_id: after[part_id] for part_id in after if part_id in before}
    assert short_ids(shortages["opened"]) == {part_id: after[part_id] for part_id in after if part_id not in before}
    assert [row["partId"] for row in shortages["closed"]] == sorted(set(before) - set(after))


@pytest.mark.parametrize("key", [key for key in SCENARIOS if FIGURES["scenarios"][key]["lines"] is not None])
def test_each_line_is_the_references(answers, key):
    stored = FIGURES["scenarios"][key]
    lines = answers[key]["lines"]
    assert [set(line) for line in lines] == [LINE_FIELDS] * len(stored["lines"])
    shipped = FIGURES["shipments"][stored["shipment"]]["lines"]
    entered = {line["partId"]: line["quantity"] for line in stored["preview"]["lines"]}
    for line, expected in zip(lines, stored["lines"]):
        assert {name: line[name] for name in expected} == expected, line["partId"]
        assert (line["quantity"], line["shipped"]) == (entered[line["partId"]], shipped[line["partId"]])
        assert line["unitsPicked"] == stored["unitsPicked"].get(lot_id(stored["preview"], line["partId"]), 0), (
            line["partId"])


# The acceptance checks' own figures, named.

def test_preview_117(answers):
    """AC-75: the 117 packs with a date that suits every order."""
    stored = FIGURES["scenarios"]["a91_suits_every_order"]
    answer = answers["a91_suits_every_order"]
    due_now = [row["position"] for row in gained_in_order(stored["change"]["gained"]) if row["dueGroup"] in DUE_NOW]
    assert [order["position"] for order in answer["change"]["gained"]["orders"][:len(due_now)]] == due_now
    assert answer["change"]["gainedDueNow"] == len(due_now) > 0
    assert answer["lines"][0]["suitedOrders"] == answer["lines"][0]["waitingOrders"]
    assert answer["change"]["ordersLost"] == 0
    assert answer["lines"][0]["unitsPicked"] == stored["unitsPicked"][lot_id(stored["preview"], "PART001")]


def test_a_date_that_suits_few_gains_more_than_it_suits(answers):
    """AC-77: suited and gained are counted apart, and the orders that do not take the packs are said."""
    stored = FIGURES["scenarios"]["a91_due_now_only"]
    line = answers["a91_due_now_only"]["lines"][0]
    change = answers["a91_due_now_only"]["change"]
    assert (line["suitedOrders"], change["ordersGained"]) == (stored["lines"][0]["suitedOrders"],
                                                              stored["change"]["ordersGained"])
    assert line["gainedUsingLot"] == stored["lines"][0]["gainedUsingLot"] < change["ordersGained"]
    assert line["unitsPicked"] < line["quantity"]


def test_a_date_too_short_after_the_release_moves_orders_and_closes_the_shortage(answers):
    """AC-78's preview: nothing gained, short orders become no lasting stock, the shortage closes."""
    stored = FIGURES["scenarios"]["after_release_a91_too_short"]
    change = answers["after_release_a91_too_short"]["change"]
    assert change["ordersGained"] == 0
    assert change["otherChanges"]["shortToNoLastingStock"] == len(stored["change"]["other"]) > 0
    assert [row["partId"] for row in change["shortages"]["closed"]] == [row["partId"] for row in stored["shortBefore"]]


def test_the_late_shipment_after_the_117_packs_is_the_second_receipt(answers, released_due_now):
    """The late shipment previewed on the plan that holds the 117 packs, as rc-1-2.

    Its lines are the previewed ones, and the first receipt's id is taken: the same preview under it is refused.
    """
    scenario = FIGURES["scenarios"]["second_after_first"]
    answer = answers["second_after_first"]
    assert [line["partId"] for line in answer["lines"]] == [line["partId"] for line in scenario["preview"]["lines"]]
    first = scenario["recorded"][0]["receiptId"]
    assert first != scenario["preview"]["receiptId"]
    error = refusal(ENTRY, scenario_input(scenario, released_due_now),
                    preview_request(dict(scenario["preview"], receiptId=first), scenario["shipment"]))
    assert [(item["code"], item["table"], item["id"]) for item in error["errors"]] == [
        ("duplicate_id", "receipts", first)]


def test_a_date_later_than_every_lot_gives_the_conditional_effects_counts(friday_text):
    """With packs that keep longer than every lot, the receipt frees what the expected shipment would."""
    for key in ("a91_suits_every_order", "d988_three_lines"):
        scenario = FIGURES["scenarios"][key]
        change = preview(friday_text, preview_request(scenario["preview"], scenario["shipment"]))["change"]
        effect = ok_result("effect_json", friday_text, json.dumps({"shipmentId": shipment_id(scenario["shipment"])}))
        for name in ("ordersGained", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets"):
            assert change[name] == effect[name], (key, name)
        # The effect names the third group next7Days and gives no total; the preview answers the API's form.
        for name, total in (("gainedByDueGroup", "ordersGained"), ("lostByDueGroup", "ordersLost")):
            groups = {group: effect[name]["next7Days" if group == "next_7_days" else group] for group in DUE_GROUPS}
            assert change[name] == dict(groups, total=effect[total]), (key, name)
        assert [entry["partId"] for entry in change["lostByPart"]] == [entry["partId"] for entry in effect["lostByPart"]]


# The two scans of the 117 packs over every boundary date, through the preview itself.

@pytest.fixture(scope="module")
def scan_bases(released_due_now):
    out = {}
    for name, document in (("friday", build_input(FRIDAY)),
                           ("afterRelease", build_input(FRIDAY, releases=released_due_now["releases"],
                                                        reservations=released_due_now["reservations"]))):
        reading = clean_reading(document)
        out[name] = (reading, allocate.allocation(reading))
    return out


SCAN_CASES = [(name, index) for name in sorted(FIGURES["scans"]) for index in range(len(FIGURES["scans"][name]))]


@pytest.mark.parametrize("name, index", SCAN_CASES)
def test_the_scan_of_the_117_packs(scan_bases, name, index):
    row = FIGURES["scans"][name][index]
    receipt = {"receiptId": FIGURES["scenarios"]["a91_suits_every_order"]["preview"]["receiptId"],
               "lines": [{"partId": part_id, "quantity": quantity, "expiryDate": row["expiryDate"]}
                         for part_id, quantity in FIGURES["shipments"]["a91f55ee"]["lines"].items()]}
    reading, run = scan_bases[name]
    answer = receipts.preview(reading, run, receipts.read_request(preview_request(receipt, "a91f55ee")))
    change, line = answer["change"], answer["lines"][0]
    engine = {"ordersGained": change["ordersGained"], "gainedDueNow": change["gainedDueNow"],
              "basketsGained": change["basketsGained"], "ordersLost": change["ordersLost"],
              "otherStateChanges": sum(change["otherChanges"].values()), "waitingOrders": line["waitingOrders"],
              "suitedOrders": line["suitedOrders"], "suitedDueNow": line["suitedDueNow"],
              "unitsPicked": line["unitsPicked"],
              "shortAfter": {entry["partId"]: entry["ordersBlocked"]
                             for entry in change["shortages"]["continuing"] + change["shortages"]["opened"]}}
    assert {key: engine[key] for key in row if key != "expiryDate"} == {
        key: value for key, value in row.items() if key != "expiryDate"}, row["expiryDate"]


# Determinism, nothing stored, and the time of one preview.

def test_the_same_input_twice_gives_the_same_bytes(friday_text):
    import contrast_engine

    scenario = FIGURES["scenarios"]["d988_three_lines"]
    request = preview_request(scenario["preview"], scenario["shipment"])
    first = contrast_engine.receipt_preview_json(friday_text, request)
    assert contrast_engine.receipt_preview_json(friday_text, request) == first
    assert first == canonical.canonical_text(json.loads(first))
    # The lines in another order, and the input's arrays reversed, give the same bytes.
    reordered = json.loads(request)
    reordered["lines"].reverse()
    document = build_input(FRIDAY)
    for table in ("orders", "orderLines", "lots", "inbound"):
        document[table].reverse()
    assert contrast_engine.receipt_preview_json(json.dumps(document), json.dumps(reordered)) == first


def test_a_preview_stores_nothing(friday_text):
    import contrast_engine

    plan = contrast_engine.plan_json(friday_text)
    scenario = FIGURES["scenarios"]["a91_suits_every_order"]
    preview(friday_text, preview_request(scenario["preview"], scenario["shipment"]))
    assert contrast_engine.plan_json(friday_text) == plan
    # The same receipt id previewed again is still free: the first preview recorded nothing.
    preview(friday_text, preview_request(scenario["preview"], scenario["shipment"]))


def test_the_time_of_one_preview_on_the_contest_data(friday_text, capsys):
    import contrast_engine

    scenario = FIGURES["scenarios"]["d988_three_lines"]
    request = preview_request(scenario["preview"], scenario["shipment"])
    start = time.perf_counter_ns()
    answer = contrast_engine.receipt_preview_json(friday_text, request)
    elapsed = time.perf_counter_ns() - start
    assert json.loads(answer)["ok"] is True
    with capsys.disabled():
        print("\nreceipt preview seconds " + str(elapsed // 1000000 // 1000) + "."
              + str(elapsed // 1000000 % 1000).zfill(3) + " (bound " + str(PREVIEW_SECONDS_BOUND) + ")", flush=True)
    assert elapsed < PREVIEW_SECONDS_BOUND * 1000000000


# Refusals and the rules of the request, on a small hand-made input.
#
# Two open orders of one basket each, every basket one unit of PART001, O1 committed on the
# planning date and O2 later. L1 holds 1 unit that keeps long enough for both, so O1 is ready
# and O2 is short. S1 is on its way with 2 units of PART001 and 3 of PART002 over three lines;
# S3 has been delivered and S4 is received already, by RC1.

P = "2026-12-11"
FAR = "2027-06-01 00:00:00"


def _order(order_id, committed):
    return {"orderId": order_id, "customerId": "C-" + order_id, "status": "Open", "placedDate": "2026-12-01",
            "requestedShipDate": committed, "committedShipDate": committed}


def _shipment(shipment_id_, lines, status="Shipped"):
    return {"shipmentId": shipment_id_, "supplierId": "SUP-1", "status": status, "shipDate": "2026-12-01 09:00:00",
            "eta": "2026-12-13 08:00:00", "requestedDelivery": "2026-12-13 00:00:00",
            "committedDelivery": "2026-12-14 00:00:00",
            "lines": [{"partId": part, "quantity": quantity} for part, quantity in lines]}


@pytest.fixture
def world(blank):
    document = blank(P)
    document["orders"] = [_order("O1", P), _order("O2", "2026-12-20")]
    document["orderLines"] = [{"lineId": order["orderId"] + "-10", "orderId": order["orderId"], "lineNumber": 10,
                               "basketId": "PROD001", "quantity": "1"} for order in document["orders"]]
    document["bom"] = [{"basketId": "PROD001", "partId": "PART001", "quantity": "1"}]
    document["lots"] = [{"lotId": "L1", "partId": "PART001", "quantity": "1", "expiry": FAR}]
    document["inbound"] = [_shipment("S1", [("PART001", "1"), ("PART001", "1"), ("PART002", "3")]),
                           _shipment("S3", [("PART001", "4")], status="Delivered"),
                           _shipment("S4", [("PART001", "3")])]
    document["receipts"] = [{"receiptId": "RC1", "shipmentId": "S4", "kind": "dock", "receivedOn": P,
                             "lines": [{"partId": "PART001", "quantity": "3", "expiryDate": "2026-12-12"}]}]
    return document


def _request(lines, shipment="S1", receipt_id="rc-1-2", **more):
    request = {"receiptId": receipt_id, "shipmentId": shipment, "receivedOn": P,
               "lines": [{"partId": part, "quantity": quantity, "expiryDate": expiry}
                         for part, quantity, expiry in lines]}
    request.update(more)
    return json.dumps(request)


def _answer(document, request):
    import contrast_engine

    text = contrast_engine.receipt_preview_json(json.dumps(document), request)
    assert text == canonical.canonical_text(json.loads(text))
    return json.loads(text)


def test_a_line_that_does_not_match_the_shipment_is_a_data_error_naming_every_fault(world):
    answer = _answer(world, _request([("PART001", 3, "2027-05-01"), ("PART009", 1, "2027-05-01"),
                                      ("PART001", 1, "2027-05-01"), ("PART002", 1, "2027-02-30")]))
    assert answer == {"ok": False, "error": {
        "code": "data_error", "message": "The receipt's lines do not match the shipment.",
        "errors": [
            {"code": "bad_receipt_quantity", "table": "receiptLines", "id": "S1/PART001", "field": "quantity",
             "value": 3},
            {"code": "unknown_reference", "table": "receiptLines", "id": "S1/PART009", "field": "partId",
             "value": "PART009"},
            {"code": "duplicate_id", "table": "receiptLines", "id": "S1/PART001", "field": "partId",
             "value": "PART001"},
            {"code": "invalid_date", "table": "receiptLines", "id": "S1/PART002", "field": "expiryDate",
             "value": "2027-02-30"}]}}


def test_a_quantity_up_to_the_shipments_over_its_lines_is_taken(world):
    answer = _answer(world, _request([("PART001", 2, "2027-05-01")]))
    assert answer["ok"] is True, answer
    assert (answer["result"]["lines"][0]["quantity"], answer["result"]["lines"][0]["shipped"]) == (2, 2)


def test_a_quantity_above_the_shipments_is_refused_on_the_contest_data(friday_text):
    scenario = FIGURES["scenarios"]["a91_suits_every_order"]
    receipt = json.loads(json.dumps(scenario["preview"]))
    shipped = FIGURES["shipments"]["a91f55ee"]["lines"]["PART001"]
    receipt["lines"][0]["quantity"] = shipped + 1
    error = refusal(ENTRY, friday_text, preview_request(receipt, "a91f55ee"))
    assert error["code"] == "data_error"
    assert error["errors"] == [{"code": "bad_receipt_quantity", "table": "receiptLines",
                                "id": shipment_id("a91f55ee") + "/PART001", "field": "quantity", "value": shipped + 1}]


def test_an_unknown_part_is_refused_on_the_contest_data(friday_text):
    scenario = FIGURES["scenarios"]["a91_suits_every_order"]
    receipt = json.loads(json.dumps(scenario["preview"]))
    other = sorted(set(FIGURES["shipments"]["d9882c88"]["lines"]) - set(FIGURES["shipments"]["a91f55ee"]["lines"]))
    receipt["lines"][0]["partId"] = other[0]
    error = refusal(ENTRY, friday_text, preview_request(receipt, "a91f55ee"))
    assert [(item["code"], item["field"], item["value"]) for item in error["errors"]] == [
        ("unknown_reference", "partId", other[0])]


def test_a_date_before_the_planning_date_is_previewed_as_expired(world, friday_text):
    answer = _answer(world, _request([("PART001", 2, "2026-12-10")]))
    assert answer["ok"] is True, answer
    line = answer["result"]["lines"][0]
    assert (line["expiredOnArrival"], line["unitsPicked"], line["suitedOrders"]) == (True, 0, 0)
    assert answer["result"]["change"]["ordersGained"] == 0
    # On the contest's data too: nothing gained, nothing lost, nothing picked.
    scenario = FIGURES["scenarios"]["a91_suits_every_order"]
    receipt = json.loads(json.dumps(scenario["preview"]))
    receipt["lines"][0]["expiryDate"] = "2026-12-10"
    result = preview(friday_text, preview_request(receipt, "a91f55ee"))
    assert (result["lines"][0]["expiredOnArrival"], result["lines"][0]["unitsPicked"]) == (True, 0)
    assert (result["change"]["ordersGained"], result["change"]["ordersLost"]) == (0, 0)
    # The planning date itself is not before it.
    assert _answer(world, _request([("PART001", 2, P)]))["result"]["lines"][0]["expiredOnArrival"] is False


def test_the_receipt_lot_is_taken_in_the_engines_order_of_lots(world):
    # The receipt's lot expires before L1, so O1, first in the queue, takes it, and O2, gained, takes L1:
    # unlike the expected shipment's lot of the conditional effect, which is taken after every other lot.
    answer = _answer(world, _request([("PART001", 1, "2027-02-01")]))["result"]
    line = answer["lines"][0]
    assert (line["unitsPicked"], line["gainedUsingLot"]) == (1, 0)
    assert [order["orderId"] for order in answer["change"]["gained"]["orders"]] == ["O2"]
    reading = clean_reading(world)
    effect = effects.effect(reading, allocation_of(world), "S1")
    assert [order["orderId"] for order in effect["gained"]] == ["O2"]
    # A lot that keeps longer than L1 is taken after it: O2 takes the receipt's lot.
    later = _answer(world, _request([("PART001", 1, "2027-12-01")]))["result"]["lines"][0]
    assert (later["unitsPicked"], later["gainedUsingLot"]) == (1, 1)


def test_the_lists_are_cut_at_the_limit(friday_text):
    scenario = FIGURES["scenarios"]["d988_three_lines"]
    stored = scenario["change"]
    full = preview(friday_text, preview_request(scenario["preview"], scenario["shipment"]))["change"]
    for limit in (0, 2):
        cut = preview(friday_text, preview_request(scenario["preview"], scenario["shipment"], list_limit=limit))
        for name in ("gained", "lost"):
            assert cut["change"][name] == {"total": len(stored[name]), "more": len(stored[name]) - limit,
                                           "orders": full[name]["orders"][:limit]}, (name, limit)
    # Left out, the limit is the largest.
    request = json.loads(preview_request(scenario["preview"], scenario["shipment"]))
    del request["listLimit"]
    assert preview(friday_text, json.dumps(request))["change"] == full


def test_the_gained_orders_due_now_come_first(world):
    # Queued by requested date, O1 (requested first, committed later) is ahead of O2, which is due today.
    world["settings"]["priorityRule"] = "requested_placed_id"
    world["orders"] = [dict(_order("O1", "2026-12-20"), requestedShipDate="2026-12-12"),
                       dict(_order("O2", P), requestedShipDate="2026-12-15")]
    world["lots"] = []
    answer = _answer(world, _request([("PART001", 2, "2027-05-01")]))["result"]
    assert [(order["orderId"], order["position"], order["dueGroup"])
            for order in answer["change"]["gained"]["orders"]] == [("O2", 2, "today"), ("O1", 1, "later")]
    assert answer["change"]["gainedDueNow"] == 1


def test_names_come_from_the_catalogue(world):
    world["catalogue"] = {"customers": {"C-O2": "Main Street Market"}, "baskets": {"PROD001": "Basket"},
                          "parts": {"PART001": "Candy Canes (12 ct)"}, "suppliers": {"SUP-1": "North Pole Sweets"}}
    answer = _answer(world, _request([("PART001", 1, "2027-05-01")]))["result"]
    assert answer["shipment"] == {"shipmentId": "S1", "supplierName": "North Pole Sweets",
                                  "committed": "2026-12-14T00:00:00", "eta": "2026-12-13T08:00:00"}
    assert answer["lines"][0]["partName"] == "Candy Canes (12 ct)"
    assert answer["change"]["gained"]["orders"] == [{
        "orderId": "O2", "position": 2, "customerName": "Main Street Market", "committedShipDate": "2026-12-20",
        "dueGroup": "later", "remainingBaskets": 1, "shortOf": []}]
    assert answer["change"]["shortages"] == {"continuing": [], "opened": [],
                                             "closed": [{"partId": "PART001", "partName": "Candy Canes (12 ct)"}]}
    # With a catalogue that names everything, every name of the answer is given.
    names = names_in(answer)
    assert len(names) == 4 and all(isinstance(name, str) and name for name in names), names
    # Without a catalogue every name is null.
    del world["catalogue"]
    bare = _answer(world, _request([("PART001", 1, "2027-05-01")]))["result"]
    assert (bare["shipment"]["supplierName"], bare["lines"][0]["partName"],
            bare["change"]["gained"]["orders"][0]["customerName"]) == (None, None, None)


def names_in(value):
    """Every value of the answer under a key that ends in Name, in the order met."""
    if isinstance(value, dict):
        return [found for key in sorted(value)
                for found in ([value[key]] if key.endswith("Name") else names_in(value[key]))]
    if isinstance(value, list):
        return [found for item in value for found in names_in(item)]
    return []


def test_a_shipment_not_on_its_way_is_refused_as_the_effect_refuses_it(world):
    line = [("PART001", 1, "2027-05-01")]
    assert _answer(world, _request(line, shipment="S9")) == {
        "ok": False, "error": {"code": "not_found", "message": "shipment S9 is not in the input"}}
    assert _answer(world, _request(line, shipment="S3")) == {
        "ok": False, "error": {"code": "bad_request", "message": "shipmentId names a delivered shipment"}}
    assert _answer(world, _request(line, shipment="S4")) == {
        "ok": False, "error": {"code": "bad_request", "message": "shipmentId names a received shipment"}}


def test_a_receipt_id_already_used_is_a_data_error(world):
    answer = _answer(world, _request([("PART001", 1, "2027-05-01")], receipt_id="RC1"))
    assert answer["ok"] is False and answer["error"]["code"] == "data_error", answer
    assert [(item["code"], item["table"], item["id"]) for item in answer["error"]["errors"]] == [
        ("duplicate_id", "receipts", "RC1")]


def test_a_data_error_of_the_input_is_answered_before_the_shipment_is_looked_up(world):
    world["reservations"] = [{"releaseId": "R9", "orderId": "O1", "lotId": "L1", "quantity": "1"}]
    answer = _answer(world, _request([("PART001", 1, "2027-05-01")], shipment="S9"))
    assert answer["ok"] is False and answer["error"]["code"] == "data_error", answer


def _line(**changes):
    line = {"partId": "PART001", "quantity": 1, "expiryDate": "2027-05-01"}
    line.update(changes)
    return line


def _bad(**changes):
    request = {"receiptId": "rc-1-2", "shipmentId": "S1", "receivedOn": P, "lines": [_line()]}
    request.update(changes)
    return json.dumps(request)


@pytest.mark.parametrize("text, start", [
    ("not json", "request is not JSON"),
    ('{"receiptId": "a", "receiptId": "b"}', "request is not JSON"),
    (None, "request must be JSON text"),
    ("[]", "request must be a JSON object"),
    ("{}", "request must hold exactly the keys"),
    (json.dumps({"receiptId": "rc-1-2", "shipmentId": "S1", "receivedOn": P}), "request must hold exactly the keys"),
    (_bad(basedOnPlanId="pl-1-1"), "request must hold exactly the keys"),
    (_bad(receiptId=""), "receiptId must be a non-empty string"),
    (_bad(shipmentId=7), "shipmentId must be a non-empty string"),
    (_bad(receivedOn="2026-02-30"), "receivedOn must be a calendar date"),
    (_bad(receivedOn=None), "receivedOn must be a calendar date"),
    (_bad(lines=[]), "lines must be an array of 1 to 20 lines"),
    (_bad(lines=[_line(partId="PART" + str(index)) for index in range(receipts.LINES_MAX + 1)]),
     "lines must be an array of 1 to 20 lines"),
    (_bad(lines="PART001"), "lines must be an array"),
    (_bad(lines=["PART001"]), "lines.0 must be a JSON object"),
    (_bad(lines=[_line(), {"partId": "PART002", "quantity": 1}]), "lines.1 must hold exactly the keys"),
    (_bad(lines=[_line(note="x")]), "lines.0 must hold exactly the keys"),
    (_bad(lines=[_line(partId="")]), "lines.0.partId must be a non-empty string"),
    (_bad(lines=[_line(quantity=0)]), "lines.0.quantity must be an integer of 1 or more"),
    (_bad(lines=[_line(quantity=-1)]), "lines.0.quantity must be an integer of 1 or more"),
    (_bad(lines=[_line(quantity="1")]), "lines.0.quantity must be an integer of 1 or more"),
    (_bad(lines=[_line(quantity=True)]), "lines.0.quantity must be an integer of 1 or more"),
    (_bad(lines=[_line(quantity=None)]), "lines.0.quantity must be an integer of 1 or more"),
    ('{"receiptId": "rc-1-2", "shipmentId": "S1", "receivedOn": "' + P + '", "lines": [{"partId": "PART001",'
     ' "quantity": 1.0, "expiryDate": "2027-05-01"}]}', "lines.0.quantity must be an integer of 1 or more"),
    ('{"receiptId": "rc-1-2", "shipmentId": "S1", "receivedOn": "' + P + '", "lines": [{"partId": "PART001",'
     ' "quantity": 1e2, "expiryDate": "2027-05-01"}]}', "lines.0.quantity must be an integer of 1 or more"),
    (_bad(lines=[_line(expiryDate="2027-5-1")]), "lines.0.expiryDate must be a date written YYYY-MM-DD"),
    (_bad(lines=[_line(expiryDate="2027-05-01 00:00:00")]), "lines.0.expiryDate must be a date written YYYY-MM-DD"),
    (_bad(lines=[_line(expiryDate=None)]), "lines.0.expiryDate must be a date written YYYY-MM-DD"),
    (_bad(listLimit=receipts.LIST_LIMIT_MAX + 1), "listLimit must be an integer from 0 to 50"),
    (_bad(listLimit=-1), "listLimit must be an integer from 0 to 50"),
    (_bad(listLimit="5"), "listLimit must be an integer from 0 to 50"),
])
def test_a_malformed_request_is_a_bad_request(world, text, start):
    answer = _answer(world, text)
    assert answer["ok"] is False and answer["error"]["code"] == "bad_request", answer
    assert answer["error"]["message"].startswith(start), answer
    # The request is checked before the input is read.
    assert _answer({"not": "an input"}, text)["error"]["code"] == "bad_request"


def test_a_well_formed_request_on_an_input_that_is_not_one_is_a_server_error():
    assert _answer({"not": "an input"}, _request([("PART001", 1, "2027-05-01")]))["error"]["code"] == "server_error"
