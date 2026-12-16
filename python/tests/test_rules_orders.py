"""Open orders, remaining quantities, need, the queue, dates and due groups, on small hand-made inputs."""

import json

import pytest

from contrast_engine import model, rules


def _order(order_id, committed="2026-12-11", placed="2026-12-01", status="Open", requested="2026-12-10"):
    return {"orderId": order_id, "customerId": "CUST001", "status": status, "placedDate": placed,
            "requestedShipDate": requested, "committedShipDate": committed}


def _line(order_id, number, basket, quantity):
    return {"lineId": order_id + "-" + str(number), "orderId": order_id, "lineNumber": number, "basketId": basket,
            "quantity": quantity}


def _shipped(shipment_line_id, line_id, quantity):
    return {"shipmentLineId": shipment_line_id, "orderLineId": line_id, "quantity": quantity}


def _document(blank, **tables):
    document = blank()
    document.update(tables)
    reading = model.read(json.dumps(document))
    assert reading.errors == []
    return reading.document


def test_remaining_counts_every_shipment_line_and_ignores_zero_ones(blank):
    document = _document(
        blank,
        orders=[_order("O1")],
        orderLines=[_line("O1", 10, "B1", "5"), _line("O1", 20, "B2", 3)],
        shipmentLines=[_shipped("S1", "O1-10", 2), _shipped("S2", "O1-10", "1.0"), _shipped("S3", "O1-20", 0)],
    )
    assert rules.line_remaining(document) == {"O1-10": 2, "O1-20": 3}


def test_open_orders_need_an_open_status_and_something_remaining(blank):
    document = _document(
        blank,
        orders=[
            _order("O1", status="PartialShip"),
            _order("O2", status="Closed"),
            _order("O3", status="open"),
            _order("O4", status="PartialShip"),
            _order("O5"),
            _order("O6", status=None),
        ],
        orderLines=[
            _line("O1", 10, "B1", 2),
            _line("O2", 10, "B1", 2),
            _line("O3", 10, "B1", 2),
            _line("O4", 10, "B1", 1),
            _line("O6", 10, "B1", 1),
        ],
        shipmentLines=[_shipped("S1", "O4-10", 1)],
    )
    opened = rules.open_orders(document)
    # O1 is PartialShip with nothing shipped: open with its full quantity.
    # O2's status is not open, O3's differs in case, O4 has nothing left, O5 has no lines, O6 has no status.
    assert [order["orderId"] for order in opened] == ["O1"]
    assert opened[0]["status"] == "PartialShip"
    assert opened[0]["remainingBaskets"] == 2


def test_an_open_order_keeps_every_line_and_sums_what_remains(blank):
    document = _document(
        blank,
        orders=[_order("O1")],
        orderLines=[_line("O1", 20, "B2", 1), _line("O1", 10, "B1", 4), _line("O1", 30, "B1", 2)],
        shipmentLines=[_shipped("S1", "O1-30", 2), _shipped("S2", "O1-10", 1)],
    )
    (order,) = rules.open_orders(document)
    assert order == {
        "orderId": "O1", "customerId": "CUST001", "status": "Open", "placedDate": "2026-12-01",
        "requestedShipDate": "2026-12-10", "committedShipDate": "2026-12-11", "remainingBaskets": 4,
        "lines": [
            {"lineId": "O1-10", "lineNumber": 10, "basketId": "B1", "ordered": 4, "shipped": 1, "remaining": 3},
            {"lineId": "O1-20", "lineNumber": 20, "basketId": "B2", "ordered": 1, "shipped": 0, "remaining": 1},
            {"lineId": "O1-30", "lineNumber": 30, "basketId": "B1", "ordered": 2, "shipped": 2, "remaining": 0},
        ],
    }


def test_need_multiplies_what_remains_through_the_recipe(blank):
    document = _document(
        blank,
        orders=[_order("O1")],
        orderLines=[_line("O1", 10, "B1", 3), _line("O1", 20, "B2", 1), _line("O1", 30, "B3", 5)],
        shipmentLines=[_shipped("S1", "O1-30", 5)],
        bom=[
            {"basketId": "B1", "partId": "P2", "quantity": 2},
            {"basketId": "B1", "partId": "P1", "quantity": "1"},
            {"basketId": "B2", "partId": "P2", "quantity": 4},
            {"basketId": "B3", "partId": "P9", "quantity": 7},
        ],
    )
    recipes = rules.recipes(document)
    assert recipes == {"B1": {"P1": 1, "P2": 2}, "B2": {"P2": 4}, "B3": {"P9": 7}}
    assert list(recipes["B1"]) == ["P1", "P2"]
    (order,) = rules.open_orders(document)
    # The line of B3 has nothing left, so P9 is not needed.
    need = rules.need(order, recipes)
    assert need == {"P1": 3, "P2": 10}
    assert list(need) == ["P1", "P2"]


def test_need_is_exact_on_large_quantities(blank):
    big = 10 ** 30 + 7
    document = _document(
        blank,
        orders=[_order("O1")],
        orderLines=[_line("O1", 10, "B1", str(big))],
        bom=[{"basketId": "B1", "partId": "P1", "quantity": str(10 ** 12 + 1)}],
    )
    (order,) = rules.open_orders(document)
    assert rules.need(order, rules.recipes(document)) == {"P1": big * (10 ** 12 + 1)}


def test_queue_by_committed_then_placed_then_id():
    orders = [
        _order("b", committed="2026-12-11", placed="2026-12-01"),
        _order("a", committed="2026-12-11", placed="2026-12-01"),
        _order("c", committed="2026-12-11", placed="2026-11-30"),
        _order("d", committed="2026-12-10", placed="2026-12-05"),
        _order("B", committed="2026-12-11", placed="2026-12-01"),
    ]
    queued = rules.queue(orders, "committed_placed_id")
    # Upper-case letters come before lower-case ones by code point.
    assert [order["orderId"] for order in queued] == ["d", "c", "B", "a", "b"]
    assert rules.queue_key(orders[0], "committed_placed_id") == ("2026-12-11", "2026-12-01", "b")


def test_queue_by_requested_date_under_the_other_rule():
    orders = [
        _order("a", committed="2026-12-01", requested="2026-12-20"),
        _order("b", committed="2026-12-20", requested="2026-12-02"),
    ]
    assert [order["orderId"] for order in rules.queue(orders, "requested_placed_id")] == ["b", "a"]
    assert [order["orderId"] for order in rules.queue(orders, "committed_placed_id")] == ["a", "b"]
    with pytest.raises(ValueError):
        rules.queue_key(orders[0], "by_value")


def test_dates_move_by_calendar_days():
    assert rules.add_days("2026-12-11", 21) == "2027-01-01"
    assert rules.add_days("2028-02-28", 1) == "2028-02-29"
    assert rules.add_days("2027-02-28", 1) == "2027-03-01"
    assert rules.add_days("2027-01-01", -1) == "2026-12-31"
    assert rules.add_days("2026-12-11", 0) == "2026-12-11"


def test_ship_date_for_planning_is_never_before_the_planning_date():
    assert rules.ship_date_for_planning("2026-12-01", "2026-12-11") == "2026-12-11"
    assert rules.ship_date_for_planning("2026-12-11", "2026-12-11") == "2026-12-11"
    assert rules.ship_date_for_planning("2027-01-20", "2026-12-11") == "2027-01-20"


def test_due_groups_against_the_planning_date():
    planning_date = "2026-12-11"
    assert rules.due_group("2026-12-10", planning_date) == "overdue"
    assert rules.due_group("2026-12-11", planning_date) == "today"
    assert rules.due_group("2026-12-12", planning_date) == "next_7_days"
    assert rules.due_group("2026-12-18", planning_date) == "next_7_days"
    assert rules.due_group("2026-12-19", planning_date) == "later"


def test_the_boundary_is_the_ship_date_plus_the_shelf_life():
    assert rules.boundary("2026-12-11", 21) == "2027-01-01"
    assert rules.boundary("2026-12-11", 0) == "2026-12-11"


def test_releases_name_their_orders(blank):
    document = _document(
        blank,
        releases=[{"releaseId": "rel-1-2", "orderIds": ["O3"]}, {"releaseId": "rel-1-1", "orderIds": ["O2", "O1"]}],
    )
    assert rules.releases_by_order(document) == {"O1": "rel-1-1", "O2": "rel-1-1", "O3": "rel-1-2"}
    assert list(rules.releases_by_order(document)) == ["O1", "O2", "O3"]


def test_parts_come_from_lots_recipes_inbound_and_receipts(blank):
    document = _document(
        blank,
        lots=[{"lotId": "L1", "partId": "P3", "quantity": 1, "expiry": None}],
        bom=[{"basketId": "B1", "partId": "P1", "quantity": 1}],
        inbound=[{"shipmentId": "S1", "supplierId": "SUP1", "status": "Shipped", "shipDate": None, "eta": None,
                  "requestedDelivery": None, "committedDelivery": None,
                  "lines": [{"partId": "P4", "quantity": 1}]}],
        receipts=[{"receiptId": "rc-1-1", "shipmentId": None, "kind": "dock", "receivedOn": "2026-12-11",
                   "lines": [{"partId": "P2", "quantity": 1, "expiryDate": "2027-02-01"}]}],
    )
    assert rules.part_ids(document) == ["P1", "P2", "P3", "P4"]
