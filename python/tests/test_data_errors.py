"""Data errors and notices of the rules, each on a small hand-made input, through plan_json.

Each input breaks one rule and nothing else, so the answer names exactly the row
that breaks it. An item's value is the text exactly as written in the input: a
string as given, a JSON number as its token, null when the value is missing.
"""

import json
import re

import pytest

import contrast_engine
from contrast_engine import canonical

P = "2026-12-11"
FAR = "2027-03-01 10:00:00"  # an expiry eligible for every order in these inputs
_RAW = re.compile(r'"<<([-0-9.eE+]+)>>"')


def _number(token):
    """A JSON number written exactly as token (0.0, -0, 10) where a quantity goes."""
    return "<<" + token + ">>"


def _text(document):
    return _RAW.sub(r"\1", json.dumps(document))


def _answer(document):
    text = contrast_engine.plan_json(_text(document))
    assert text == canonical.canonical_text(json.loads(text))
    return json.loads(text)


def _errors(document):
    answer = _answer(document)
    assert answer["ok"] is False and "result" not in answer, answer
    assert answer["error"]["code"] == "data_error", answer
    return answer["error"]["errors"]


def _plan(document):
    answer = _answer(document)
    assert answer["ok"] is True, answer
    return answer["result"]


def _notices(plan):
    """The notices that name a row. Whether a code with no row is listed with count 0 is not tested here."""
    return [notice for notice in plan["notices"] if notice["count"] != 0]


def _item(code, table, row_id, field, value):
    return {"code": code, "table": table, "id": row_id, "field": field, "value": value}


def _order(order_id, **changes):
    order = {"orderId": order_id, "customerId": "CUST001", "status": "Open", "placedDate": "2026-12-01",
             "requestedShipDate": P, "committedShipDate": P}
    order.update(changes)
    return order


def _line(line_id, order_id, basket, quantity, number=10):
    return {"lineId": line_id, "orderId": order_id, "lineNumber": number, "basketId": basket, "quantity": quantity}


def _shipped(shipment_line_id, line_id, quantity):
    return {"shipmentLineId": shipment_line_id, "orderLineId": line_id, "quantity": quantity}


def _bom(basket, part, quantity="1"):
    return {"basketId": basket, "partId": part, "quantity": quantity}


def _lot(lot_id, quantity="10", part="PART001", expiry=FAR):
    return {"lotId": lot_id, "partId": part, "quantity": quantity, "expiry": expiry}


def _release(release_id, *order_ids):
    return {"releaseId": release_id, "orderIds": list(order_ids)}


def _reservation(release_id, order_id, lot_id, quantity="1"):
    return {"releaseId": release_id, "orderId": order_id, "lotId": lot_id, "quantity": quantity}


def _receipt_line(part, quantity="5", expiry_date="2027-02-01"):
    return {"partId": part, "quantity": quantity, "expiryDate": expiry_date}


def _receipt(receipt_id, *lines):
    return {"receiptId": receipt_id, "shipmentId": None, "kind": "simulated", "receivedOn": P, "lines": list(lines)}


def _delivery(shipment_id, **changes):
    delivery = {"shipmentId": shipment_id, "supplierId": "SUP-0001", "deliveredAt": "2026-12-01 10:00:00",
                "requestedDelivery": "2026-12-02 00:00:00", "committedDelivery": "2026-12-02 00:00:00"}
    delivery.update(changes)
    return delivery


def _one_open_order(blank):
    """Order O1, open, wants 2 baskets of PROD001 (one PART001 each); lot L1 holds 10 PART001."""
    document = blank(P)
    document["orders"] = [_order("O1")]
    document["orderLines"] = [_line("O1-10", "O1", "PROD001", "2")]
    document["bom"] = [_bom("PROD001", "PART001")]
    document["lots"] = [_lot("L1")]
    return document


def _outcome(plan):
    return [(order["orderId"], order["position"], order["state"], order["remainingBaskets"])
            for order in plan["orders"]]


def test_the_starting_input_is_clean(blank):
    # O1 needs 2 PART001; L1 has 10 free and expires long after the boundary of 1 Jan 2027, so O1 is ready.
    plan = _plan(_one_open_order(blank))
    assert _outcome(plan) == [("O1", 1, "ready", 2)]
    assert [(pick["partId"], pick["lotId"], pick["quantity"]) for pick in plan["orders"][0]["picks"]] == [
        ("PART001", "L1", 2)]
    assert _notices(plan) == []


# A missing date.

@pytest.mark.parametrize("field", ["committedShipDate", "placedDate"])
def test_missing_committed_or_placed_date_on_an_open_order(blank, field):
    document = _one_open_order(blank)
    document["orders"][0][field] = None
    assert _errors(document) == [_item("missing_date", "orders", "O1", field, None)]


def test_both_dates_missing_give_one_item_each(blank):
    document = _one_open_order(blank)
    document["orders"][0].update(committedShipDate=None, placedDate=None)
    assert _errors(document) == [
        _item("missing_date", "orders", "O1", "committedShipDate", None),
        _item("missing_date", "orders", "O1", "placedDate", None),
    ]


def test_missing_requested_date_under_the_requested_rule(blank):
    document = _one_open_order(blank)
    document["settings"]["priorityRule"] = "requested_placed_id"
    document["orders"][0]["requestedShipDate"] = None
    assert _errors(document) == [_item("missing_date", "orders", "O1", "requestedShipDate", None)]


def test_missing_requested_date_under_the_committed_rule_is_no_error(blank):
    document = _one_open_order(blank)
    document["orders"][0]["requestedShipDate"] = None
    assert _outcome(_plan(document)) == [("O1", 1, "ready", 2)]


@pytest.mark.parametrize("status, shipped, notices", [
    # A closed order is never open, whatever remains on it.
    ("Closed", [], []),
    # An open order whose one line is fully shipped has nothing left, so it is not open.
    ("Open", [_shipped("S1", "O2-10", "2")], [{"code": "nothing_remaining", "count": 1, "examples": ["O2"]}]),
])
def test_missing_dates_on_an_order_that_is_not_open_are_no_error(blank, status, shipped, notices):
    document = blank(P)
    document["orders"] = [_order("O2", status=status, committedShipDate=None, placedDate=None, requestedShipDate=None)]
    document["orderLines"] = [_line("O2-10", "O2", "PROD001", "2")]
    document["shipmentLines"] = shipped
    document["bom"] = [_bom("PROD001", "PART001")]
    plan = _plan(document)
    assert plan["orders"] == []
    assert _notices(plan) == notices


def test_receipt_line_without_expiry_date(blank):
    document = blank(P)
    document["receipts"] = [_receipt("R1", _receipt_line("PART001", "5", None))]
    assert _errors(document) == [_item("missing_date", "receipts", "R1", "lines.PART001.expiryDate", None)]


# A basket with no recipe.

def test_missing_bom(blank):
    document = blank(P)
    document["orders"] = [_order("O1")]
    document["orderLines"] = [_line("O1-10", "O1", "PROD009", "2")]
    assert _errors(document) == [_item("missing_bom", "orderLines", "O1-10", "basketId", "PROD009")]


def test_missing_bom_on_a_line_with_nothing_remaining_is_ignored(blank):
    # O1-20 asks for a basket with no recipe, but its 1 basket has been shipped, so it is ignored.
    document = _one_open_order(blank)
    document["orderLines"].append(_line("O1-20", "O1", "PROD009", "1", 20))
    document["shipmentLines"] = [_shipped("S1", "O1-20", "1")]
    assert _outcome(_plan(document)) == [("O1", 1, "ready", 2)]


# The recipe rows.

@pytest.mark.parametrize("quantity, value", [
    ("0", "0"), ("0.00", "0.00"), ("-0", "-0"),
    (_number("0"), "0"), (_number("0.0"), "0.0"), (_number("-0"), "-0"),
])
def test_bom_row_of_quantity_zero(blank, quantity, value):
    document = blank(P)
    document["bom"] = [_bom("PROD001", "PART001", quantity)]
    assert _errors(document) == [_item("bad_bom_quantity", "bom", "PROD001/PART001", "quantity", value)]


@pytest.mark.parametrize("copies", [2, 3])
def test_bom_row_given_more_than_once(blank, copies):
    # One item for the basket and part, however many rows repeat them.
    document = blank(P)
    document["bom"] = [_bom("PROD001", "PART001", str(n + 1)) for n in range(copies)] + [_bom("PROD001", "PART002")]
    assert _errors(document) == [_item("duplicate_bom_row", "bom", "PROD001/PART001", "partId", "PART001")]


def test_bom_keys_are_pairs_not_joined_text(blank):
    # Basket "A/B" with part "C" and basket "A" with part "B/C" print alike but are two different rows.
    document = blank(P)
    document["bom"] = [_bom("A/B", "C"), _bom("A", "B/C")]
    plan = _plan(document)
    assert [part["partId"] for part in plan["parts"]] == ["B/C", "C"]


# Shipped against ordered.

@pytest.mark.parametrize("quantity, value", [("3", "3"), ("3.00", "3.00"), (_number("3"), "3")])
def test_shipped_more_than_ordered(blank, quantity, value):
    # O1-10 orders 3 and two shipment lines of 2 ship 4. O1-20 keeps the order open with 1 basket left.
    # The item names the order line once, with its ordered quantity as written, never the shipment lines.
    document = _one_open_order(blank)
    document["orderLines"] = [_line("O1-10", "O1", "PROD001", quantity), _line("O1-20", "O1", "PROD001", "1", 20)]
    document["shipmentLines"] = [_shipped("S1", "O1-10", "2"), _shipped("S2", "O1-10", "2")]
    assert _errors(document) == [_item("over_shipped", "orderLines", "O1-10", "quantity", value)]


def test_shipped_exactly_what_was_ordered_is_no_error(blank):
    # 2 and 1 ship all 3 of O1-10, which has 0 left; O1-20 has 1 left, so O1 is open with 1 basket.
    document = _one_open_order(blank)
    document["orderLines"] = [_line("O1-10", "O1", "PROD001", "3"), _line("O1-20", "O1", "PROD001", "1", 20)]
    document["shipmentLines"] = [_shipped("S1", "O1-10", "2"), _shipped("S2", "O1-10", "1")]
    assert _outcome(_plan(document)) == [("O1", 1, "ready", 1)]


# References to rows the input lacks.

def test_shipment_line_naming_an_unknown_order_line(blank):
    document = blank(P)
    document["shipmentLines"] = [_shipped("S1", "O1-99", "1")]
    assert _errors(document) == [_item("unknown_reference", "shipmentLines", "S1", "orderLineId", "O1-99")]


def test_reservation_on_an_unknown_lot(blank):
    document = _one_open_order(blank)
    document["releases"] = [_release("REL1", "O1")]
    document["reservations"] = [_reservation("REL1", "O1", "L9")]
    assert _errors(document) == [_item("unknown_reference", "reservations", "REL1/O1/L9", "lotId", "L9")]


def test_reservation_of_an_unknown_release(blank):
    document = _one_open_order(blank)
    document["reservations"] = [_reservation("REL9", "O1", "L1")]
    assert _errors(document) == [_item("unknown_reference", "reservations", "REL9/O1/L1", "releaseId", "REL9")]


def test_reservation_on_a_receipt_lot_is_known(blank):
    # Receipt R1's line of PART001 is the lot "R1.PART001", so a reservation may name it.
    document = _one_open_order(blank)
    document["receipts"] = [_receipt("R1", _receipt_line("PART001", "5"))]
    document["releases"] = [_release("REL1", "O1")]
    document["reservations"] = [_reservation("REL1", "O1", "R1.PART001", "2")]
    plan = _plan(document)
    assert [(order["orderId"], order["state"], order["releaseId"]) for order in plan["orders"]] == [
        ("O1", "released", "REL1")]
    assert plan["summary"]["stock"]["reserved"] == 2


def test_supplied_lot_with_the_id_of_a_receipt_lot(blank):
    # Receipt R1's line of PART001 is the lot "R1.PART001", so a supplied lot of that id would be a second lot
    # answering to one id. The supplied lot is named, once.
    document = _one_open_order(blank)
    document["lots"].append(_lot("R1.PART001", "3"))
    document["receipts"] = [_receipt("R1", _receipt_line("PART001", "5"))]
    assert _errors(document) == [_item("duplicate_id", "lots", "R1.PART001", "lotId", "R1.PART001")]


def test_supplied_lots_with_receipt_lot_ids_give_one_item_each(blank):
    # Two clashes, listed by lot id whatever the input order; a supplied lot named like the receipt itself is no clash.
    document = _one_open_order(blank)
    document["lots"] += [_lot("R2.PART002", part="PART002"), _lot("R1"), _lot("R1.PART001")]
    document["receipts"] = [_receipt("R2", _receipt_line("PART002")), _receipt("R1", _receipt_line("PART001"))]
    assert _errors(document) == [_item("duplicate_id", "lots", "R1.PART001", "lotId", "R1.PART001"),
                                 _item("duplicate_id", "lots", "R2.PART002", "lotId", "R2.PART002")]


@pytest.mark.parametrize("first, second, field", [
    ("R.1", "R", "lines.PART001.partId"),
    ("R", "R.1", "lines.1.PART001.partId"),
])
def test_two_receipts_whose_lots_come_to_one_id(blank, first, second, field):
    # Receipt "R.1" with a line of PART001 and receipt "R" with a line of "1.PART001" both make the lot
    # "R.1.PART001". The first receipt in the input's order is named, whatever the order of the ids.
    lines = {"R.1": _receipt_line("PART001"), "R": _receipt_line("1.PART001")}
    document = blank(P)
    document["receipts"] = [_receipt(first, lines[first]), _receipt(second, lines[second])]
    assert _errors(document) == [_item("duplicate_id", "receipts", first, field, "R.1.PART001")]


def test_three_receipts_whose_lots_come_to_one_id_give_one_item(blank):
    # "A.B.C" with "D", "A" with "B.C.D" and "A.B" with "C.D" all make the lot "A.B.C.D": one item, for the
    # first receipt in the input's order. Two lines of one part in one receipt are that receipt's own error.
    document = blank(P)
    document["receipts"] = [_receipt("A.B", _receipt_line("C.D")), _receipt("A.B.C", _receipt_line("D")),
                            _receipt("A", _receipt_line("B.C.D")),
                            _receipt("R1", _receipt_line("PART001"), _receipt_line("PART001"))]
    assert _errors(document) == [_item("duplicate_id", "receipts", "A.B", "lines.C.D.partId", "A.B.C.D"),
                                 _item("duplicate_receipt_part", "receipts", "R1", "lines.PART001.partId", "PART001")]


def _expected_shipment(shipment_id="SH1", status="Shipped", part="PART001"):
    return {"shipmentId": shipment_id, "supplierId": "SUP-0001", "status": status, "shipDate": None, "eta": None,
            "requestedDelivery": None, "committedDelivery": "2026-12-20 00:00:00",
            "lines": [{"partId": part, "quantity": "5"}]}


def _hypothetical_clash(blank, holder):
    """O1 as in the starting input, an expected shipment SH1 of PART001, and a lot that takes the id its lot would."""
    document = _one_open_order(blank)
    document["inbound"] = [_expected_shipment()]
    if holder == "supplied":
        document["lots"].append(_lot("hypo.SH1.PART001", "3"))
    else:
        document["receipts"] = [_receipt("hypo.SH1", _receipt_line("PART001"))]
    return document


@pytest.mark.parametrize("holder, expected", [
    ("supplied", _item("duplicate_id", "lots", "hypo.SH1.PART001", "lotId", "hypo.SH1.PART001")),
    ("receipt", _item("duplicate_id", "receipts", "hypo.SH1", "lines.PART001.partId", "hypo.SH1.PART001")),
])
def test_a_lot_with_the_id_an_expected_shipments_lot_would_take(blank, holder, expected):
    # Working out SH1's effect adds the lot "hypo.SH1.PART001", so a supplied or receipt lot of that id would be
    # replaced by it. Once the shipment is delivered it makes no lot, and the same id is no clash.
    document = _hypothetical_clash(blank, holder)
    assert _errors(document) == [expected]
    document["inbound"] = [_expected_shipment(status="Delivered")]
    assert _outcome(_plan(document)) == [("O1", 1, "ready", 2)]


def _receipts_clash(blank):
    document = _one_open_order(blank)
    document["receipts"] = [_receipt("R.1", _receipt_line("PART001")), _receipt("R", _receipt_line("1.PART001"))]
    return document


@pytest.mark.parametrize("make", [
    _receipts_clash,
    lambda blank: _hypothetical_clash(blank, "supplied"),
    lambda blank: _hypothetical_clash(blank, "receipt"),
], ids=["two receipts", "supplied lot", "receipt lot"])
def test_the_bundle_and_the_figures_answer_a_lot_id_clash_as_a_data_error(blank, make):
    # The same items as the plan's, never a server error.
    document = make(blank)
    assert _errors(document) != []
    expected = _answer(document)
    text = _text(document)
    request = json.dumps({"kind": "shortage_decision", "subjectId": "PART001",
                          "context": {"episodeId": "se-1-PART001-1", "episodeState": "decision_required"},
                          "effects": []})
    for answer in (contrast_engine.bundle_json(text, request), contrast_engine.figures_json(text)):
        assert json.loads(answer) == expected


# Reservations against a lot's quantity.

def _two_reserved_orders(blank, lot_quantity):
    document = _one_open_order(blank)
    document["orders"].append(_order("O2"))
    document["orderLines"].append(_line("O2-10", "O2", "PROD001", "1"))
    document["lots"] = [_lot("L1", lot_quantity)]
    document["releases"] = [_release("REL1", "O1", "O2")]
    return document


@pytest.mark.parametrize("quantity, value", [("10", "10"), ("10.00", "10.00"), (_number("10"), "10")])
def test_reservations_above_a_lot_quantity(blank, quantity, value):
    # 6 and 5 reserved on a lot of 10: each fits, their sum of 11 does not. The lot is named once.
    document = _two_reserved_orders(blank, quantity)
    document["reservations"] = [_reservation("REL1", "O1", "L1", "6"), _reservation("REL1", "O2", "L1", "5")]
    assert _errors(document) == [_item("over_reserved", "lots", "L1", "quantity", value)]


def test_reservations_equal_to_a_lot_quantity_are_no_error(blank):
    # 6 and 4 reserved on a lot of 10 leave it 0 free: allowed.
    document = _two_reserved_orders(blank, "10")
    document["reservations"] = [_reservation("REL1", "O1", "L1", "6"), _reservation("REL1", "O2", "L1", "4")]
    plan = _plan(document)
    assert plan["summary"]["stock"]["reserved"] == 10
    assert [order["state"] for order in plan["orders"]] == ["released", "released"]


def test_reservations_above_a_receipt_line_quantity(blank):
    # 3 and 2 reserved on the receipt lot R1.PART001 of 4. The receipt line is named once.
    document = _two_reserved_orders(blank, "10")
    document["receipts"] = [_receipt("R1", _receipt_line("PART001", "4.0"))]
    document["reservations"] = [
        _reservation("REL1", "O1", "R1.PART001", "3"), _reservation("REL1", "O2", "R1.PART001", "2")]
    assert _errors(document) == [_item("over_reserved", "receipts", "R1", "lines.PART001.quantity", "4.0")]


@pytest.mark.parametrize("quantity, value", [("0", "0"), ("0.0", "0.0"), (_number("0"), "0")])
def test_reservation_of_quantity_zero(blank, quantity, value):
    document = _one_open_order(blank)
    document["releases"] = [_release("REL1", "O1")]
    document["reservations"] = [_reservation("REL1", "O1", "L1", quantity)]
    assert _errors(document) == [_item("bad_reservation_quantity", "reservations", "REL1/O1/L1", "quantity", value)]


# Releases.

def test_order_named_by_two_releases(blank):
    # Each release that names the order gives one item.
    document = _one_open_order(blank)
    document["releases"] = [_release("REL2", "O1"), _release("REL1", "O1")]
    assert _errors(document) == [
        _item("duplicate_release", "releases", "REL1", "orderIds", "O1"),
        _item("duplicate_release", "releases", "REL2", "orderIds", "O1"),
    ]


def test_orders_named_by_two_releases_are_listed_by_release_then_order(blank):
    # Both releases name O1 and O2: four items, by release id, then by the order id they echo.
    document = _one_open_order(blank)
    document["orders"].append(_order("O2"))
    document["orderLines"].append(_line("O2-10", "O2", "PROD001", "1"))
    document["releases"] = [_release("REL2", "O2", "O1"), _release("REL1", "O2", "O1")]
    assert _errors(document) == [
        _item("duplicate_release", "releases", "REL1", "orderIds", "O1"),
        _item("duplicate_release", "releases", "REL1", "orderIds", "O2"),
        _item("duplicate_release", "releases", "REL2", "orderIds", "O1"),
        _item("duplicate_release", "releases", "REL2", "orderIds", "O2"),
    ]


# Receipt lines.

@pytest.mark.parametrize("quantity, value", [("0", "0"), ("0.00", "0.00"), (_number("0"), "0")])
def test_receipt_line_of_quantity_zero(blank, quantity, value):
    document = blank(P)
    document["receipts"] = [_receipt("R1", _receipt_line("PART001", quantity))]
    assert _errors(document) == [_item("bad_receipt_quantity", "receipts", "R1", "lines.PART001.quantity", value)]


def test_two_receipt_lines_for_one_part(blank):
    # One item for the receipt and part.
    document = blank(P)
    document["receipts"] = [_receipt("R1", _receipt_line("PART001", "2"), _receipt_line("PART002", "1"),
                                     _receipt_line("PART001", "3"))]
    assert _errors(document) == [_item("duplicate_receipt_part", "receipts", "R1", "lines.PART001.partId", "PART001")]


# Every breach at once.

def _many_breaches(blank):
    document = blank(P)
    document["orders"] = [
        _order("O3", committedShipDate=None),  # open, with no committed ship date
        _order("O1", placedDate=None),  # open and released, with no placed date
        _order("O2"),
    ]
    document["orderLines"] = [
        _line("O3-10", "O3", "PROD001", "1"),
        _line("O1-10", "O1", "PROD001", "2"),
        _line("O2-10", "O2", "PROD009", "1"),  # a basket with no recipe
        _line("O2-20", "O2", "PROD001", "3", 20),  # ordered 3, shipped 4
        _line("O2-30", "O2", "PROD001", "1", 30),
    ]
    document["shipmentLines"] = [
        _shipped("S1", "O2-20", "4"),
        _shipped("S0", "O9-10", "1"),  # no such order line
    ]
    document["bom"] = [
        _bom("PROD001", "PART001"),
        _bom("PROD002", "PART001", "0"),  # a recipe row of 0
        _bom("PROD003", "PART002", "1"),
        _bom("PROD003", "PART002", "2"),  # the same basket and part again
    ]
    document["lots"] = [_lot("L1", "5"), _lot("L2", "2.0")]
    document["releases"] = [_release("REL1", "O1")]
    document["reservations"] = [
        _reservation("REL1", "O1", "L2", "3"),  # 3 reserved on a lot of 2
        _reservation("REL1", "O1", "L1", "0"),  # a reservation of 0
        _reservation("REL1", "O1", "L7", "1"),  # no such lot
        _reservation("REL8", "O1", "L1", "1"),  # no such release; L1 has 1 of 5 reserved, which fits
    ]
    document["receipts"] = [_receipt("R1", _receipt_line("PART001", "0"), _receipt_line("PART002", "2", None))]
    return document


# By table in the input's order (orders, orderLines, shipmentLines, bom, lots, releases, reservations,
# receipts), then by id, then by field, each compared by code point.
MANY_BREACHES = [
    _item("missing_date", "orders", "O1", "placedDate", None),
    _item("missing_date", "orders", "O3", "committedShipDate", None),
    _item("missing_bom", "orderLines", "O2-10", "basketId", "PROD009"),
    _item("over_shipped", "orderLines", "O2-20", "quantity", "3"),
    _item("unknown_reference", "shipmentLines", "S0", "orderLineId", "O9-10"),
    _item("bad_bom_quantity", "bom", "PROD002/PART001", "quantity", "0"),
    _item("duplicate_bom_row", "bom", "PROD003/PART002", "partId", "PART002"),
    _item("over_reserved", "lots", "L2", "quantity", "2.0"),
    _item("bad_reservation_quantity", "reservations", "REL1/O1/L1", "quantity", "0"),
    _item("unknown_reference", "reservations", "REL1/O1/L7", "lotId", "L7"),
    _item("unknown_reference", "reservations", "REL8/O1/L1", "releaseId", "REL8"),
    _item("bad_receipt_quantity", "receipts", "R1", "lines.PART001.quantity", "0"),
    _item("missing_date", "receipts", "R1", "lines.PART002.expiryDate", None),
]


def test_every_breach_listed_in_order(blank):
    assert _errors(_many_breaches(blank)) == MANY_BREACHES


def test_every_breach_listed_in_order_whatever_the_input_order(blank):
    document = _many_breaches(blank)
    for table in ("orders", "orderLines", "shipmentLines", "bom", "lots", "releases", "reservations", "receipts"):
        document[table].reverse()
    document["receipts"][0]["lines"].reverse()
    assert _errors(document) == MANY_BREACHES


# The input reader's checks come first.

def test_a_breach_the_input_reader_finds_stops_the_rules(blank):
    # O1-20's basket has no recipe, but lot L2's quantity of 1.5 is not a whole number: only that is answered.
    document = _one_open_order(blank)
    document["orderLines"].append(_line("O1-20", "O1", "PROD009", "1", 20))
    document["lots"].append(_lot("L2", "1.5"))
    assert _errors(document) == [_item("fractional_quantity", "lots", "L2", "quantity", "1.5")]


@pytest.mark.parametrize("copies", [2, 3])
def test_reservation_given_more_than_once_is_a_duplicate_id(blank, copies):
    # The same release, order and lot more than once is one duplicate id, found before the rules run:
    # O2's basket with no recipe is not reported.
    document = _one_open_order(blank)
    document["orders"].append(_order("O2"))
    document["orderLines"].append(_line("O2-10", "O2", "PROD009", "1"))
    document["releases"] = [_release("REL1", "O1")]
    document["reservations"] = [_reservation("REL1", "O1", "L1", str(n + 1)) for n in range(copies)]
    assert _errors(document) == [_item("duplicate_id", "reservations", "REL1/O1/L1", "lotId", "L1")]


def test_reservation_keys_are_triples_not_joined_text(blank):
    # ("R/1", "O1", "L1") and ("R", "1/O1", "L1") both print as R/1/O1/L1 but are different reservations.
    # "1/O1" sorts before "O1" by code point, so it is first in the queue.
    document = blank(P)
    document["orders"] = [_order("O1"), _order("1/O1")]
    document["orderLines"] = [_line("O1-10", "O1", "PROD001", "1"), _line("1/O1-10", "1/O1", "PROD001", "1")]
    document["bom"] = [_bom("PROD001", "PART001")]
    document["lots"] = [_lot("L1")]
    document["releases"] = [_release("R/1", "O1"), _release("R", "1/O1")]
    document["reservations"] = [_reservation("R/1", "O1", "L1"), _reservation("R", "1/O1", "L1")]
    plan = _plan(document)
    assert [(order["orderId"], order["position"], order["state"], order["releaseId"]) for order in plan["orders"]] == [
        ("1/O1", 1, "released", "R"), ("O1", 2, "released", "R/1")]
    assert plan["summary"]["stock"]["reserved"] == 2


# The edge cases of open orders.

def test_partial_ship_with_nothing_shipped_is_open_in_full(blank):
    # O1 has only a shipment line of 0, O2 none: both are open with every basket left (3 and 2).
    document = blank(P)
    document["orders"] = [_order("O2", status="PartialShip"), _order("O1", status="PartialShip")]
    document["orderLines"] = [_line("O1-10", "O1", "PROD001", "3"), _line("O2-10", "O2", "PROD001", "2")]
    document["shipmentLines"] = [_shipped("S1", "O1-10", "0")]
    document["bom"] = [_bom("PROD001", "PART001")]
    document["lots"] = [_lot("L1")]
    plan = _plan(document)
    assert _outcome(plan) == [("O1", 1, "ready", 3), ("O2", 2, "ready", 2)]
    assert _notices(plan) == []


def test_order_with_nothing_remaining_is_not_open(blank):
    # O1 (Open) and O2 (PartialShip) have shipped every basket. Their basket has no recipe, which is
    # ignored on lines with nothing remaining.
    document = blank(P)
    document["orders"] = [_order("O2", status="PartialShip"), _order("O1")]
    document["orderLines"] = [_line("O1-10", "O1", "PROD009", "2"), _line("O2-10", "O2", "PROD009", "1")]
    document["shipmentLines"] = [
        _shipped("S1", "O1-10", "1"), _shipped("S2", "O1-10", "1"), _shipped("S3", "O2-10", "1")]
    plan = _plan(document)
    assert plan["orders"] == []
    assert plan["summary"]["openOrders"] == 0
    assert _notices(plan) == [{"code": "nothing_remaining", "count": 2, "examples": ["O1", "O2"]}]


def test_order_with_no_lines_is_not_open(blank):
    document = blank(P)
    document["orders"] = [_order("O1")]
    plan = _plan(document)
    assert plan["orders"] == []
    assert _notices(plan) == [{"code": "no_lines", "count": 1, "examples": ["O1"]}]


def test_other_statuses_are_not_open(blank):
    # Only the exact strings Open and PartialShip are open; nothing is trimmed or case-folded.
    statuses = ["Closed", "FullShip", "open", "Open ", "PARTIALSHIP", "Partialship", None]
    document = blank(P)
    document["orders"] = [_order("S" + str(n), status=status) for n, status in enumerate(statuses)]
    document["orderLines"] = [_line("S" + str(n) + "-10", "S" + str(n), "PROD001", "1") for n in range(len(statuses))]
    document["bom"] = [_bom("PROD001", "PART001")]
    document["lots"] = [_lot("L1")]
    plan = _plan(document)
    assert plan["orders"] == []
    assert (plan["summary"]["openOrders"], plan["summary"]["remainingBaskets"]) == (0, 0)
    assert _notices(plan) == []


def test_line_of_quantity_zero(blank):
    # O1-10 orders 0 and has 0 left; O1-20 keeps O1 open with 2 baskets.
    document = _one_open_order(blank)
    document["orderLines"] = [_line("O1-20", "O1", "PROD001", "2", 20), _line("O1-10", "O1", "PROD001", "0")]
    plan = _plan(document)
    assert _outcome(plan) == [("O1", 1, "ready", 2)]
    assert _notices(plan) == [{"code": "zero_quantity_line", "count": 1, "examples": ["O1-10"]}]


# The other notices.

def test_empty_lot(blank):
    document = blank(P)
    document["lots"] = [_lot("L1", "0"), _lot("L2", "4")]
    assert _notices(_plan(document)) == [{"code": "empty_lot", "count": 1, "examples": ["L1"]}]


def test_lot_without_expiry(blank):
    document = blank(P)
    document["lots"] = [_lot("L2", "4"), _lot("L1", "5", expiry=None)]
    assert _notices(_plan(document)) == [{"code": "lot_without_expiry", "count": 1, "examples": ["L1"]}]


@pytest.mark.parametrize("field", ["deliveredAt", "requestedDelivery", "committedDelivery"])
def test_delivery_without_date(blank, field):
    document = blank(P)
    document["deliveries"] = [_delivery("SH2"), _delivery("SH1", **{field: None})]
    assert _notices(_plan(document)) == [{"code": "delivery_without_date", "count": 1, "examples": ["SH1"]}]


def test_delivery_with_every_date_gives_no_notice(blank):
    document = blank(P)
    document["deliveries"] = [_delivery("SH1")]
    assert _notices(_plan(document)) == []


def test_release_naming_an_order_that_is_not_open(blank):
    # REL1 names a closed order. The release is kept and its reservation of 4 on L1 still counts.
    document = blank(P)
    document["orders"] = [_order("O1", status="Closed")]
    document["orderLines"] = [_line("O1-10", "O1", "PROD001", "4")]
    document["bom"] = [_bom("PROD001", "PART001")]
    document["lots"] = [_lot("L1")]
    document["releases"] = [_release("REL1", "O1")]
    document["reservations"] = [_reservation("REL1", "O1", "L1", "4")]
    plan = _plan(document)
    assert plan["orders"] == []
    assert plan["summary"]["stock"]["reserved"] == 4
    assert _notices(plan) == [{"code": "released_order_not_open", "count": 1, "examples": ["REL1"]}]


def test_missing_inbound_dates_are_no_error(blank):
    document = blank(P)
    document["inbound"] = [{
        "shipmentId": "SH1", "supplierId": None, "status": "Shipped", "shipDate": None, "eta": None,
        "requestedDelivery": None, "committedDelivery": None, "lines": [{"partId": "PART001", "quantity": "5"}],
    }]
    plan = _plan(document)
    assert _notices(plan) == []
    assert [part["partId"] for part in plan["parts"]] == ["PART001"]


def _every_notice(blank):
    document = blank(P)
    # 26 empty lots: K1 to K25 and k0. By code point the first 20 are K1, K10 to K19, K2, K20 to K25, K3, K4;
    # k0 comes after every K.
    names = ["K" + str(n) for n in range(25, 0, -1)] + ["k0"]
    document["lots"] = [_lot(name, "0") for name in names] + [_lot("N1", "3", expiry=None)]
    document["orders"] = [
        _order("Z"),  # one line of 0 and one of 1
        _order("Ob"), _order("OB"),  # every basket shipped
        _order("X"),  # no lines
    ]
    document["orderLines"] = [
        _line("Z-10", "Z", "PROD001", "0"), _line("Z-20", "Z", "PROD001", "1", 20),
        _line("Ob-10", "Ob", "PROD001", "1"), _line("OB-10", "OB", "PROD001", "1"),
    ]
    document["shipmentLines"] = [_shipped("S2", "Ob-10", "1"), _shipped("S1", "OB-10", "1")]
    document["bom"] = [_bom("PROD001", "PART001")]
    document["deliveries"] = [_delivery("SH1", deliveredAt=None)]
    return document


EVERY_NOTICE = [
    {"code": "delivery_without_date", "count": 1, "examples": ["SH1"]},
    {"code": "empty_lot", "count": 26, "examples": [
        "K1", "K10", "K11", "K12", "K13", "K14", "K15", "K16", "K17", "K18", "K19",
        "K2", "K20", "K21", "K22", "K23", "K24", "K25", "K3", "K4"]},
    {"code": "lot_without_expiry", "count": 1, "examples": ["N1"]},
    {"code": "no_lines", "count": 1, "examples": ["X"]},
    {"code": "nothing_remaining", "count": 2, "examples": ["OB", "Ob"]},
    {"code": "zero_quantity_line", "count": 1, "examples": ["Z-10"]},
]


def test_notices_by_code_with_at_most_twenty_examples(blank):
    assert _notices(_plan(_every_notice(blank))) == EVERY_NOTICE


def test_notices_do_not_depend_on_the_input_order(blank):
    document = _every_notice(blank)
    for table in ("lots", "orders", "orderLines", "shipmentLines"):
        document[table].reverse()
    assert _notices(_plan(document)) == EVERY_NOTICE
