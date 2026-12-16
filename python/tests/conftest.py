"""Shared fixtures of the engine's tests, and the import path.

The loader builds the engine's input document from the 17 supplied files in
data/dataset/, as the wrapper builds it from SQL, and the reference answers
in tests/reference/ are read by key.
No dataset file is ever written.
"""

import copy
import csv
import functools
import json
import pathlib
import sys

PYTHON_DIR = pathlib.Path(__file__).resolve().parent.parent
if sys.path[:1] != [str(PYTHON_DIR)]:
    sys.path.insert(0, str(PYTHON_DIR))

import pytest  # noqa: E402

ROOT = PYTHON_DIR.parent
DATASET = ROOT / "data" / "dataset"
REFERENCE = ROOT / "tests" / "reference"

SCHEMA_ID = "contrast-engine-input/1"
FRIDAY = "2026-12-11"
MONDAY = "2026-12-14"

# The defaults of the rule settings that the input carries.
DEFAULT_SETTINGS = {
    "shelfLifeDays": 21,
    "priorityRule": "committed_placed_id",
    "overdueBasis": "past_committed",
    "timeZone": "America/New_York",
}

# The reading of the shelf life's last day a start takes by default (CONTRAST_SHELF_LIFE_LAST_DAY), which the
# reference in tests/reference follows: the input of the supplied data carries it, as the instance's does. A hand-written
# input (blank_input) leaves it out and so reads as "counts".
START_LAST_DAY = "too_soon"

# The line that downloads the supplied files, from the repository's root.
FETCH = "python3 -I python/contrast_dataset/fetch.py data/dataset --route hand"


def missing_dataset_files(dataset=DATASET):
    """The supplied files that the folder's SHA256SUMS lists and the folder does not hold, in the list's order."""
    lines = (dataset / "SHA256SUMS").read_text(encoding="utf-8").splitlines()
    names = [line.split()[-1].lstrip("*") for line in lines if line.strip()]
    return [name for name in names if not (dataset / name).is_file()]


def pytest_configure(config):
    """Stops the run with one line when the supplied files are not there yet, in place of a failure in every test."""
    missing = missing_dataset_files()
    if missing:
        raise pytest.UsageError(
            "the contest's data files are not in data/dataset/ ("
            + str(len(missing)) + " missing, first " + missing[0]
            + "): run this from the repository's root, then the tests again: " + FETCH
        )


@functools.lru_cache(maxsize=None)
def read_file(name):
    """The rows of one supplied file as dicts of text, read as UTF-8 with CRLF or LF."""
    with open(DATASET / name, newline="", encoding="utf-8") as handle:
        return tuple(dict(row) for row in csv.DictReader(handle))


def cell(row, column):
    """A file value as its text, unconverted; an empty cell is None."""
    value = row[column]
    return None if value == "" else value


def _bom_row_passes(row):
    flag = row["Is Alternate"]
    if flag not in ("NO", "YES"):
        raise ValueError("BOM.csv: Is Alternate is neither NO nor YES: " + repr(flag))
    return flag == "NO" and row["SubstituteFor"] == ""


@functools.lru_cache(maxsize=None)
def _snapshot_tables():
    orders = [
        {
            "orderId": cell(row, "ID"),
            "customerId": cell(row, "CustomerId"),
            "status": cell(row, "Status"),
            "placedDate": cell(row, "PlacedDate"),
            "requestedShipDate": cell(row, "RequestShipDate"),
            "committedShipDate": cell(row, "CommittedShipDate"),
        }
        for row in read_file("salesOrders.csv")
        if row["Status"] in ("Open", "PartialShip")
    ]
    order_ids = {order["orderId"] for order in orders}
    order_lines = [
        {
            "lineId": cell(row, "ID"),
            "orderId": cell(row, "OrderId"),
            "lineNumber": int(row["lineNumber"]),
            "basketId": cell(row, "ProductId"),
            "quantity": cell(row, "Quantity"),
        }
        for row in read_file("salesOrderLines.csv")
        if row["OrderId"] in order_ids
    ]
    line_ids = {line["lineId"] for line in order_lines}
    shipment_lines = [
        {
            "shipmentLineId": cell(row, "ID"),
            "orderLineId": cell(row, "OrderLineId"),
            "quantity": cell(row, "Quantity"),
        }
        for row in read_file("salesShipmentLines.csv")
        if row["OrderLineId"] in line_ids
    ]
    bom = [
        {"basketId": cell(row, "ProductId"), "partId": cell(row, "ItemId"), "quantity": cell(row, "Quantity")}
        for row in read_file("BOM.csv")
        if _bom_row_passes(row)
    ]
    lots = [
        {
            "lotId": cell(row, "id"),
            "partId": cell(row, "ProductId"),
            "quantity": cell(row, "Quantity"),
            "expiry": cell(row, "ExpirationDate"),
        }
        for row in read_file("productInventory.csv")
    ]
    lines_by_shipment = {}
    for row in read_file("supplyShipmentLines.csv"):
        lines_by_shipment.setdefault(row["ShipmentId"], []).append(
            {"partId": cell(row, "ProductId"), "quantity": cell(row, "Quantity")}
        )
    inbound = []
    deliveries = []
    for row in read_file("supplyShipments.csv"):
        if row["Status"] == "Delivered":
            deliveries.append({
                "shipmentId": cell(row, "ID"),
                "supplierId": cell(row, "SupplierId"),
                "deliveredAt": cell(row, "DeliveryDate"),
                "requestedDelivery": cell(row, "RequestedDeliveryDate"),
                "committedDelivery": cell(row, "CommittedDeliveryDate"),
            })
        else:
            inbound.append({
                "shipmentId": cell(row, "ID"),
                "supplierId": cell(row, "SupplierId"),
                "status": cell(row, "Status"),
                "shipDate": cell(row, "ShipDate"),
                "eta": cell(row, "ETA"),
                "requestedDelivery": cell(row, "RequestedDeliveryDate"),
                "committedDelivery": cell(row, "CommittedDeliveryDate"),
                "lines": lines_by_shipment.get(row["ID"], []),
            })
    return {
        "orders": orders,
        "orderLines": order_lines,
        "shipmentLines": shipment_lines,
        "bom": bom,
        "lots": lots,
        "inbound": inbound,
        "deliveries": deliveries,
    }


def build_input(planning_date=FRIDAY, releases=None, reservations=None, receipts=None):
    """The engine's input document from the 17 files, with no catalogue.

    The planning date is an argument (Friday 2026-12-11, Monday 2026-12-14). The
    releases, reservations and receipts default to none.
    Returns a new dict each call; the caller may change it.
    """
    document = {"schemaVersion": SCHEMA_ID,
                "settings": dict(DEFAULT_SETTINGS, planningDate=planning_date, shelfLifeLastDay=START_LAST_DAY)}
    document.update(copy.deepcopy(_snapshot_tables()))
    document["releases"] = copy.deepcopy(releases or [])
    document["reservations"] = copy.deepcopy(reservations or [])
    document["receipts"] = copy.deepcopy(receipts or [])
    return document


def blank_input(planning_date=FRIDAY):
    """An input document with every array empty, for small hand-made inputs."""
    document = {"schemaVersion": SCHEMA_ID, "settings": dict(DEFAULT_SETTINGS, planningDate=planning_date)}
    for table in ("orders", "orderLines", "shipmentLines", "bom", "lots", "inbound", "deliveries",
                  "releases", "reservations", "receipts"):
        document[table] = []
    return document


def by_key(document, path):
    """Read one value by a key path: dotted keys, "[n]" for an index, "[field=value]" for a list entry.

    by_key(board, "summary.stock.onHand"); by_key(board, "suppliers[supplierId=ALL].delivered").
    """
    value = document
    for part in path.replace("[", ".[").split("."):
        if part == "":
            continue
        if part.startswith("["):
            inner = part[1:-1]
            if "=" in inner:
                field, wanted = inner.split("=", 1)
                matches = [entry for entry in value if str(entry.get(field)) == wanted]
                if len(matches) != 1:
                    raise KeyError(path + ": " + str(len(matches)) + " entries match " + inner)
                value = matches[0]
            else:
                value = value[int(inner)]
        else:
            value = value[part]
    return value


@functools.lru_cache(maxsize=None)
def _reference(name):
    with open(REFERENCE / name, encoding="utf-8") as handle:
        return json.load(handle)


@pytest.fixture(scope="session")
def board():
    """tests/reference/board.json, read only."""
    return _reference("board.json")


@pytest.fixture(scope="session")
def extras():
    """tests/reference/extras.json, read only."""
    return _reference("extras.json")


# The id the first release of a workspace gets, under which the orders due now are released.
DUE_NOW_RELEASE_ID = "rel-1-1"


@pytest.fixture(scope="session")
def released_due_now(board, extras):
    """The release of the orders due now on Friday, as the engine's input takes it, read only.

    {"releaseId", "orderIds", "releases", "reservations"}: the orders are the reference's
    transitions from ready to released against Friday, sorted; the reservations are their
    Friday picks in board.json, one per order and lot with the quantities summed, sorted by
    order and lot. Pass the lists to build_input, which copies them.
    """
    after = extras["afterReleaseOfDueNow"]
    rows = after["againstFriday"]["orders"]
    assert rows, "afterReleaseOfDueNow.againstFriday lists no order"
    order_ids = sorted(row["orderId"] for row in rows if (row["from"], row["to"]) == ("ready", "released"))
    assert order_ids, "afterReleaseOfDueNow releases no order"
    assert len(order_ids) == len(set(order_ids)), "an order is released twice"
    assert len(order_ids) == after["releasedOrders"], (len(order_ids), after["releasedOrders"])
    orders = {}
    for order in board["orders"]:
        assert order["id"] not in orders, "board.json lists " + order["id"] + " twice"
        orders[order["id"]] = order
    quantities = {}
    for order_id in order_ids:
        assert order_id in orders, "board.json does not list the released order " + order_id
        picks = orders[order_id]["picks"]
        assert picks, "the released order " + order_id + " has no picks in board.json"
        for pick in picks:
            assert pick["hypothetical"] is False, "a hypothetical pick of " + order_id + ": " + pick["lot"]
            key = (order_id, pick["lot"])
            quantities[key] = quantities.get(key, 0) + pick["qty"]
    reservations = [{"releaseId": DUE_NOW_RELEASE_ID, "orderId": order_id, "lotId": lot_id, "quantity": quantity}
                    for (order_id, lot_id), quantity in sorted(quantities.items())]
    return {
        "releaseId": DUE_NOW_RELEASE_ID,
        "orderIds": order_ids,
        "releases": [{"releaseId": DUE_NOW_RELEASE_ID, "orderIds": list(order_ids)}],
        "reservations": reservations,
    }


@pytest.fixture
def f3():
    """The 17 files on Friday, planning date 2026-12-11, no reservations, no receipts. A fresh copy."""
    return build_input(FRIDAY)


@pytest.fixture
def f4():
    """The same input on Monday, planning date 2026-12-14. A fresh copy."""
    return build_input(MONDAY)


@pytest.fixture
def make_input():
    """The snapshot builder: make_input(planning_date, releases=..., reservations=..., receipts=...)."""
    return build_input


@pytest.fixture
def blank():
    """A factory of small hand-made inputs: blank() gives every array empty."""
    return blank_input


# The engine's plans of the two snapshots, shared by the tests that compare them with the
# reference answers. Each is computed once per test run and is read only: a test that
# changes one works on its own copy.

def plan_answer(document):
    """plan_json's whole answer for an input document, parsed: {"ok": ..., "result" or "error": ...}."""
    import contrast_engine

    return json.loads(contrast_engine.plan_json(json.dumps(document)))


def answer_result(answer):
    """The plan of an answer that is ok; otherwise the test fails with the answer's error code and message."""
    if answer.get("ok") is not True:
        error = answer.get("error") or {}
        raise AssertionError("plan_json did not answer ok: " + str(error.get("code")) + ": "
                             + str(error.get("message")) + " " + json.dumps(error.get("errors", []))[:800])
    return answer["result"]


def plan_of(document):
    """The plan document of an input, through plan_json; fails unless the answer is ok."""
    return answer_result(plan_answer(document))


def clean_reading(document):
    """The engine's reading of an input document, which must hold no data error."""
    from contrast_engine import model

    reading = model.read(json.dumps(document))
    assert reading.errors == [], "the input has data errors: " + json.dumps(reading.errors)[:800]
    return reading


def too_soon(document):
    """A copy of an input document whose setting shelfLifeLastDay makes the boundary day itself too soon to ship."""
    out = json.loads(json.dumps(document))
    out["settings"]["shelfLifeLastDay"] = "too_soon"
    return out


def counts(document):
    """A copy of an input document whose setting shelfLifeLastDay lets a lot that expires on the boundary day ship."""
    out = json.loads(json.dumps(document))
    out["settings"]["shelfLifeLastDay"] = "counts"
    return out


def counts_plan_of(document):
    """The plan under the other reading of the last day: plan_json's answer for the input with shelfLifeLastDay
    "counts", where a lot expiring on the boundary day itself may ship."""
    return plan_of(counts(document))


def allocation_of(document):
    """The allocation run itself, for the figures the plan document does not hold."""
    from contrast_engine import allocate

    return allocate.allocation(clean_reading(document))


@pytest.fixture(scope="session")
def reading_f3():
    """The engine's reading of F3; its document is what the rules functions take."""
    return clean_reading(build_input(FRIDAY))


@pytest.fixture(scope="session")
def reading_f4():
    """The engine's reading of F4."""
    return clean_reading(build_input(MONDAY))


@pytest.fixture(scope="session")
def plan_f3_text():
    """plan_json's answer for F3, as the canonical text it returns."""
    import contrast_engine

    return contrast_engine.plan_json(json.dumps(build_input(FRIDAY)))


@pytest.fixture(scope="session")
def plan_f4_text():
    """plan_json's answer for F4, as the canonical text it returns."""
    import contrast_engine

    return contrast_engine.plan_json(json.dumps(build_input(MONDAY)))


@pytest.fixture(scope="session")
def plan_f3(plan_f3_text):
    """The plan document of F3, read from plan_json's answer."""
    return answer_result(json.loads(plan_f3_text))


@pytest.fixture(scope="session")
def plan_f4(plan_f4_text):
    """The plan document of F4, read from plan_json's answer."""
    return answer_result(json.loads(plan_f4_text))


@pytest.fixture(scope="session")
def counts_plan_f3():
    """The plan of F3 under the other reading of the last day, counts: the boundary day itself may ship."""
    return counts_plan_of(build_input(FRIDAY))


@pytest.fixture(scope="session")
def allocation_f3():
    """The allocation run of F3."""
    return allocation_of(build_input(FRIDAY))


@pytest.fixture(scope="session")
def allocation_f4():
    """The allocation run of F4."""
    return allocation_of(build_input(MONDAY))
