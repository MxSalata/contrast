"""Lots, shelf life, free quantity, causes, the order of blockers, the stock picture, inbound and suppliers."""

import json

import pytest

from contrast_engine import lots, model, rules

P = "2026-12-11"


def _lot(lot_id, expiry, quantity=10, part_id="P1"):
    return {"lotId": lot_id, "partId": part_id, "quantity": quantity, "expiry": expiry, "lotKind": "supplied",
            "receiptId": None, "simulated": False}


def _document(blank, **tables):
    document = blank()
    document.update(tables)
    reading = model.read(json.dumps(document))
    assert reading.errors == []
    return reading.document


def test_expired_means_before_the_planning_date():
    assert rules.is_expired(_lot("L1", "2026-12-10 23:59:59"), P)
    assert not rules.is_expired(_lot("L1", "2026-12-11 00:00:00"), P)
    assert not rules.is_expired(_lot("L1", None), P)
    assert not rules.is_expired(lots.hypothetical_lot("S1", "P1", 5), P)


def test_eligible_on_the_boundary_day_whatever_the_time():
    boundary = "2027-01-01"
    assert rules.is_eligible(_lot("L1", "2027-01-01 00:00:00"), boundary)
    assert rules.is_eligible(_lot("L1", "2027-01-01 23:59:59"), boundary)
    assert not rules.is_eligible(_lot("L1", "2026-12-31 23:59:59"), boundary)
    assert not rules.is_eligible(_lot("L1", None), boundary)
    assert rules.is_eligible(lots.hypothetical_lot("S1", "P1", 5), boundary)


def test_the_exclusive_switch_moves_only_the_boundary_day():
    boundary = "2027-01-01"
    assert not rules.is_eligible(_lot("L1", "2027-01-01 11:05:00"), boundary, exclusive=True)
    assert rules.is_eligible(_lot("L1", "2027-01-02 00:00:00"), boundary, exclusive=True)
    assert rules.is_eligible(lots.hypothetical_lot("S1", "P1", 5), boundary, exclusive=True)


def test_usable_means_not_expired_with_an_expiry_date():
    assert rules.is_usable(_lot("L1", "2026-12-11 08:00:00"), P)
    assert not rules.is_usable(_lot("L1", "2026-12-10 08:00:00"), P)
    assert not rules.is_usable(_lot("L1", None), P)
    assert rules.is_usable(lots.hypothetical_lot("S1", "P1", 5), P)


def test_bands_against_the_planning_date():
    # The planning date plus 21 days is 2027-01-01.
    assert rules.band(_lot("L1", "2026-12-10 10:00:00"), P, 21) == "expired"
    assert rules.band(_lot("L1", "2026-12-11 10:00:00"), P, 21) == "inside_window"
    assert rules.band(_lot("L1", "2026-12-31 23:00:00"), P, 21) == "inside_window"
    assert rules.band(_lot("L1", "2027-01-01 00:00:00"), P, 21) == "eligible"
    assert rules.band(_lot("L1", "2027-01-01 00:00:00"), P, 21, exclusive=True) == "inside_window"
    assert rules.band(_lot("L1", None), P, 21) == "no_expiry"
    assert rules.band(lots.hypothetical_lot("S1", "P1", 5), P, 21) is None
    assert rules.stock_window(P, 21) == {"from": P, "to": "2026-12-31", "boundaryDate": "2027-01-01"}


def test_the_stock_window_bounds_the_inside_window_band():
    window = rules.stock_window(P, 21)

    def band_on(day):
        return rules.band(_lot("L1", day + " 12:00:00"), P, 21)

    assert [band_on(rules.add_days(window["from"], -1)), band_on(window["from"]), band_on(window["to"]),
            band_on(rules.add_days(window["to"], 1))] == ["expired", "inside_window", "inside_window", "eligible"]
    assert rules.add_days(window["to"], 1) == window["boundaryDate"]


def test_the_bands_and_the_stock_picture_take_their_boundary_from_the_stock_window(monkeypatch):
    # The window the strip shows is the one the bands are cut by: move its boundary a day later
    # and a lot expiring on the old boundary day leaves the eligible band, in every function.
    real = rules.stock_window

    def a_day_later(planning_date, shelf_life_days):
        window = real(planning_date, shelf_life_days)
        return {"from": window["from"], "to": window["boundaryDate"],
                "boundaryDate": rules.add_days(window["boundaryDate"], 1)}

    lot = _lot("L1", "2027-01-01 00:00:00", 7)
    assert rules.band(lot, P, 21) == "eligible"
    monkeypatch.setattr(rules, "stock_window", a_day_later)
    assert rules.band(lot, P, 21) == "inside_window"
    assert [member["lotId"] for member in rules.lots_by_band([lot], P, 21)["inside_window"]] == ["L1"]
    picture = rules.stock_picture([lot], {}, P, 21)
    assert (picture["insideWindow"], picture["eligible"], picture["boundaryDate"]) == (7, 0, "2027-01-02")
    # Two days after the old boundary day is one day after the moved one.
    later = _lot("L2", "2027-01-03 00:00:00")
    assert [near["lotId"] for near in rules.lots_within_one_day_of_boundary([lot, later], P, 21)] == ["L1", "L2"]


def test_receipt_lots_expire_at_midnight_and_carry_their_receipt(blank):
    document = _document(blank, receipts=[
        {"receiptId": "rc-1-2", "shipmentId": "S2", "kind": "simulated", "receivedOn": "2026-12-14",
         "lines": [{"partId": "P2", "quantity": "370", "expiryDate": "2027-03-31"},
                   {"partId": "P1", "quantity": 440, "expiryDate": "2028-12-31"}]},
        {"receiptId": "rc-1-1", "shipmentId": None, "kind": "dock", "receivedOn": "2026-12-11",
         "lines": [{"partId": "P1", "quantity": 5, "expiryDate": "2027-01-05"}]},
    ])
    assert rules.receipt_lots(document) == [
        {"lotId": "rc-1-1.P1", "partId": "P1", "quantity": 5, "expiry": "2027-01-05 00:00:00", "lotKind": "receipt",
         "receiptId": "rc-1-1", "simulated": False},
        {"lotId": "rc-1-2.P1", "partId": "P1", "quantity": 440, "expiry": "2028-12-31 00:00:00",
         "lotKind": "receipt", "receiptId": "rc-1-2", "simulated": True},
        {"lotId": "rc-1-2.P2", "partId": "P2", "quantity": 370, "expiry": "2027-03-31 00:00:00",
         "lotKind": "receipt", "receiptId": "rc-1-2", "simulated": True},
    ]
    assert rules.received_shipments(document) == {"S2": ["rc-1-2"]}


def test_free_quantity_is_the_lot_less_its_reservations(blank):
    document = _document(
        blank,
        lots=[{"lotId": "L1", "partId": "P1", "quantity": 10, "expiry": "2027-02-01"},
              {"lotId": "L2", "partId": "P1", "quantity": 4, "expiry": "2027-02-01"}],
        releases=[{"releaseId": "rel-1-1", "orderIds": ["O1", "O2"]}],
        reservations=[{"releaseId": "rel-1-1", "orderId": "O1", "lotId": "L1", "quantity": 3},
                      {"releaseId": "rel-1-1", "orderId": "O2", "lotId": "L1", "quantity": "7"}],
    )
    reserved = rules.reserved_by_lot(document)
    assert reserved == {"L1": 10}
    assert rules.free_quantities(rules.stock_lots(document), reserved) == {"L1": 0, "L2": 4}


def test_usable_and_eligible_free_quantities():
    part_lots = [_lot("A", "2026-12-01 10:00:00", 100), _lot("B", "2026-12-20 10:00:00", 20),
                 _lot("C", "2027-01-05 10:00:00", 3), _lot("D", None, 50), lots.hypothetical_lot("S1", "P1", 9)]
    free = {"A": 100, "B": 20, "C": 3, "D": 50, "hypo.S1.P1": 9}
    assert rules.usable_free(part_lots, free, P) == 32
    assert rules.eligible_free(part_lots, free, "2027-01-01") == 12
    assert rules.eligible_free(part_lots, free, "2027-01-05", exclusive=True) == 9


def test_causes_in_their_order():
    assert rules.cause(4, 3, 3) == "no_free_stock"
    assert rules.cause(4, 4, 3) == "shelf_life"
    assert rules.cause(4, 10, 4) == "taken_by_earlier_orders"
    assert rules.state_of([{"partId": "P1", "cause": "taken_by_earlier_orders"},
                           {"partId": "P2", "cause": "shelf_life"}]) == "no_lasting_stock"
    assert rules.state_of([{"partId": "P1", "cause": "no_free_stock"}]) == "short"


def _blocker(part_id, needed, shortfall, cause):
    return {"partId": part_id, "needed": needed, "availableAtTurn": needed - shortfall, "shortfall": shortfall,
            "cause": cause}


def test_blockers_whose_cause_gives_the_state_come_first():
    blockers = [_blocker("P1", 4, 4, "taken_by_earlier_orders"), _blocker("P2", 10, 1, "shelf_life"),
                _blocker("P3", 10, 5, "shelf_life")]
    assert [b["partId"] for b in rules.blocker_order(blockers, "no_lasting_stock")] == ["P3", "P2", "P1"]
    blockers = [_blocker("P2", 10, 1, "no_free_stock"), _blocker("P1", 2, 1, "taken_by_earlier_orders")]
    assert [b["partId"] for b in rules.blocker_order(blockers, "short")] == ["P1", "P2"]


def test_equal_shares_fall_back_to_the_part_id():
    blockers = [_blocker("P2", 6, 3, "shelf_life"), _blocker("P1", 2, 1, "shelf_life")]
    assert [b["partId"] for b in rules.blocker_order(blockers, "no_lasting_stock")] == ["P1", "P2"]


def test_shares_are_compared_exactly_where_binary_fractions_would_tie():
    # 1 of 3 against 10**18 of 3 * 10**18 + 1: the first share is larger, by less than any
    # binary fraction of this size can show, so the first blocker leads despite its larger part id.
    small = _blocker("P1", 3 * 10 ** 18 + 1, 10 ** 18, "shelf_life")
    large = _blocker("P9", 3, 1, "shelf_life")
    assert [b["partId"] for b in rules.blocker_order([small, large], "no_lasting_stock")] == ["P9", "P1"]


def test_the_stock_picture_counts_lot_quantities_and_shows_reservations_beside_them():
    stock = [_lot("A", "2026-12-01 10:00:00", 5), _lot("B", "2026-12-11 00:00:00", 7),
             _lot("C", "2027-01-01 23:00:00", 11), _lot("D", None, 13), _lot("E", "2027-03-01 00:00:00", 0),
             dict(_lot("rc-1-1.P1", "2027-02-01 00:00:00", 17), lotKind="receipt", receiptId="rc-1-1"),
             lots.hypothetical_lot("S1", "P1", 1000)]
    reserved = {"C": 4, "rc-1-1.P1": 2}
    assert rules.stock_picture(stock, reserved, P, 21) == {
        "onHand": 53, "reserved": 6, "expired": 5, "insideWindow": 7, "eligible": 28, "noExpiry": 13,
        "boundaryDate": "2027-01-01", "lots": 6}
    assert rules.stock_picture(stock, reserved, P, 21, exclusive=True)["eligible"] == 17
    bands = rules.lots_by_band(stock, P, 21)
    assert {name: [lot["lotId"] for lot in members] for name, members in bands.items()} == {
        "expired": ["A"], "inside_window": ["B"], "eligible": ["C", "E", "rc-1-1.P1"], "no_expiry": ["D"]}


def test_lots_within_one_day_of_the_boundary_day():
    stock = [_lot("A", "2026-12-30 23:59:00"), _lot("B", "2026-12-31 00:00:00"), _lot("C", "2027-01-02 23:00:00"),
             _lot("D", "2027-01-03 00:00:00"), _lot("E", "2027-01-01 08:00:00"), _lot("F", None),
             _lot("G", "2027-01-01 08:00:00")]
    near = rules.lots_within_one_day_of_boundary(stock, P, 21)
    assert [lot["lotId"] for lot in near] == ["B", "E", "G", "C"]


def _shipment(shipment_id, status="Shipped", eta="2026-12-12 09:00:00", committed="2026-12-13 09:00:00", lines=()):
    return {"shipmentId": shipment_id, "supplierId": "SUP-0001", "status": status, "shipDate": "2026-12-08 09:00:00",
            "eta": eta, "requestedDelivery": "2026-12-12 09:00:00", "committedDelivery": committed,
            "lines": list(lines)}


def test_inbound_is_every_shipped_shipment_not_received(blank):
    document = _document(
        blank,
        inbound=[
            _shipment("S4", eta=None, committed=None),
            _shipment("S3", status="Received"),
            _shipment("S2", eta="2026-12-10 23:00:00", committed="2026-12-11 00:00:00",
                      lines=[{"partId": "P2", "quantity": 5}, {"partId": "P1", "quantity": "7"},
                             {"partId": "P1", "quantity": 3}]),
            _shipment("S1", committed="2026-12-10 09:00:00"),
            _shipment("S5", status="shipped"),
            _shipment("S6"),
        ],
        receipts=[{"receiptId": "rc-1-1", "shipmentId": "S6", "kind": "dock", "receivedOn": "2026-12-11",
                   "lines": [{"partId": "P1", "quantity": 1, "expiryDate": "2027-02-01"}]}],
    )
    records = rules.inbound_records(document)
    assert [record["shipmentId"] for record in records] == ["S1", "S2", "S4"]
    s1, s2, s4 = records
    assert (s1["pastCommitted"], s1["pastEta"], s1["overdue"]) == (True, False, True)
    assert (s2["pastCommitted"], s2["pastEta"], s2["overdue"]) == (False, True, False)
    assert (s4["pastCommitted"], s4["pastEta"], s4["overdue"]) == (False, False, False)
    assert (s4["eta"], s4["committedDelivery"]) == (None, None)
    assert s2["lines"] == [{"partId": "P1", "quantity": 3}, {"partId": "P1", "quantity": 7},
                           {"partId": "P2", "quantity": 5}]
    assert sorted(s1) == ["committedDelivery", "eta", "lines", "overdue", "pastCommitted", "pastEta",
                          "requestedDelivery", "shipDate", "shipmentId", "status", "supplierId"]


def test_overdue_follows_the_overdue_basis(blank):
    document = blank()
    document["settings"]["overdueBasis"] = "past_eta"
    document["inbound"] = [_shipment("S1", eta="2026-12-10 09:00:00", committed="2026-12-20 09:00:00")]
    (record,) = rules.inbound_records(model.read(json.dumps(document)).document)
    assert (record["pastCommitted"], record["pastEta"], record["overdue"]) == (False, True, True)


def _delivery(shipment_id, supplier_id, delivered, requested, committed):
    return {"shipmentId": shipment_id, "supplierId": supplier_id, "deliveredAt": delivered,
            "requestedDelivery": requested, "committedDelivery": committed}


def test_suppliers_count_deliveries_on_time_against_both_targets(blank):
    document = _document(blank, deliveries=[
        _delivery("DLV-1", "SUP-2", "2026-12-05 18:00:00", "2026-12-05 09:00:00", "2026-12-04 09:00:00"),
        _delivery("DLV-2", "SUP-2", "2026-12-06 09:00:00", "2026-12-05 09:00:00", "2026-12-07 09:00:00"),
        _delivery("DLV-3", "SUP-1", "2026-12-11 23:00:00", "2026-12-12 09:00:00", "2026-12-12 09:00:00"),
        _delivery("DLV-4", "SUP-1", "2026-12-12 09:00:00", "2026-12-12 09:00:00", "2026-12-12 09:00:00"),
        _delivery("DLV-5", "SUP-1", "2026-12-01 09:00:00", None, "2026-12-12 09:00:00"),
        _delivery("DLV-6", "SUP-3", None, "2026-12-01 09:00:00", "2026-12-01 09:00:00"),
    ])
    records = rules.supplier_records(document)
    assert records["all"] == {"supplierId": None, "delivered": 3, "onTimeRequested": 2, "onTimeCommitted": 2,
                              "firstDelivery": "2026-12-05", "lastDelivery": "2026-12-11"}
    assert records["suppliers"] == [
        {"supplierId": "SUP-1", "delivered": 1, "onTimeRequested": 1, "onTimeCommitted": 1,
         "firstDelivery": "2026-12-11", "lastDelivery": "2026-12-11"},
        {"supplierId": "SUP-2", "delivered": 2, "onTimeRequested": 1, "onTimeCommitted": 1,
         "firstDelivery": "2026-12-05", "lastDelivery": "2026-12-06"},
    ]
    assert rules.supplier_records(_document(blank))["all"] == {
        "supplierId": None, "delivered": 0, "onTimeRequested": 0, "onTimeCommitted": 0,
        "firstDelivery": None, "lastDelivery": None}


@pytest.mark.parametrize("no_supplier", ["null", "absent"])
def test_a_delivery_with_no_supplier_id_counts_in_the_total_and_in_no_supplier_record(blank, no_supplier):
    # The input's schema asks for a supplier id on every delivery, so this delivery is added to a read document.
    # It is late against its requested date and on time against its committed date.
    document = _document(blank, deliveries=[
        _delivery("DLV-1", "SUP-1", "2026-12-05 09:00:00", "2026-12-05 09:00:00", "2026-12-05 09:00:00")])
    unnamed = _delivery("DLV-0", None, "2026-12-06 09:00:00", "2026-12-05 09:00:00", "2026-12-07 09:00:00")
    if no_supplier == "absent":
        del unnamed["supplierId"]
    document["deliveries"] = [unnamed] + document["deliveries"]
    records = rules.supplier_records(document)
    assert records["all"] == {"supplierId": None, "delivered": 2, "onTimeRequested": 1, "onTimeCommitted": 2,
                              "firstDelivery": "2026-12-05", "lastDelivery": "2026-12-06"}
    assert records["suppliers"] == [
        {"supplierId": "SUP-1", "delivered": 1, "onTimeRequested": 1, "onTimeCommitted": 1,
         "firstDelivery": "2026-12-05", "lastDelivery": "2026-12-05"}]
