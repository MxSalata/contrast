"""The conditional effect of one shipment through effect_json, on a small hand-made input.

Three open orders of one basket each, every basket one unit of PART001,
committed overdue (O1), within seven days (O2) and later (O3). Lot L1 holds
1 unit, so O1 is ready and O2 and O3 are short of PART001. S1 is on its way
with 1 unit, S2 with 5 units and a line of PART002; S3 has been delivered,
S4 is named by a receipt, and S5 has a status that is not Shipped.
"""

import json

import pytest

import contrast_engine
from contrast_engine import canonical

P = "2026-12-11"
FAR = "2027-03-01 10:00:00"


def _order(order_id, committed):
    return {"orderId": order_id, "customerId": "CUST001", "status": "Open", "placedDate": "2026-12-01",
            "requestedShipDate": committed, "committedShipDate": committed}


def _shipment(shipment_id, lines, status="Shipped"):
    return {"shipmentId": shipment_id, "supplierId": "SUP-1", "status": status, "shipDate": "2026-12-01 09:00:00",
            "eta": "2026-12-13 08:00:00", "requestedDelivery": "2026-12-13 00:00:00",
            "committedDelivery": "2026-12-13 00:00:00",
            "lines": [{"partId": part, "quantity": quantity} for part, quantity in lines]}


@pytest.fixture
def world(blank):
    document = blank(P)
    document["orders"] = [_order("O1", "2026-12-10"), _order("O2", "2026-12-15"), _order("O3", "2026-12-30")]
    document["orderLines"] = [{"lineId": order["orderId"] + "-10", "orderId": order["orderId"], "lineNumber": 10,
                               "basketId": "PROD001", "quantity": "1"} for order in document["orders"]]
    document["bom"] = [{"basketId": "PROD001", "partId": "PART001", "quantity": "1"}]
    document["lots"] = [{"lotId": "L1", "partId": "PART001", "quantity": "1", "expiry": FAR}]
    document["inbound"] = [_shipment("S1", [("PART001", "1")]), _shipment("S2", [("PART001", "5"), ("PART002", "2")]),
                           _shipment("S3", [("PART001", "4")], status="Delivered"),
                           _shipment("S4", [("PART001", "3")]), _shipment("S5", [("PART001", "2")], status="Cancelled")]
    document["deliveries"] = [{"shipmentId": "S6", "supplierId": "SUP-1", "deliveredAt": "2026-12-04 10:00:00",
                               "requestedDelivery": "2026-12-05 00:00:00", "committedDelivery": "2026-12-05 00:00:00"}]
    document["receipts"] = [{"receiptId": "RC1", "shipmentId": "S4", "kind": "dock", "receivedOn": "2026-12-10",
                             "lines": [{"partId": "PART001", "quantity": "3", "expiryDate": "2026-12-12"}]}]
    return document


def _answer(document, request):
    text = contrast_engine.effect_json(json.dumps(document), request)
    assert text == canonical.canonical_text(json.loads(text))
    return json.loads(text)


def _request(shipment_id):
    return json.dumps({"shipmentId": shipment_id})


def test_an_unknown_shipment_is_not_found(world):
    assert _answer(world, _request("S9")) == {
        "ok": False, "error": {"code": "not_found", "message": "shipment S9 is not in the input"}}


def test_a_delivered_shipment_is_a_bad_request_saying_so(world):
    # Delivered by its status, known only from a delivery, or with another status that is not Shipped.
    for shipment_id in ("S3", "S6", "S5"):
        assert _answer(world, _request(shipment_id)) == {
            "ok": False, "error": {"code": "bad_request", "message": "shipmentId names a delivered shipment"}}


def test_a_received_shipment_is_a_bad_request_saying_so(world):
    assert _answer(world, _request("S4")) == {
        "ok": False, "error": {"code": "bad_request", "message": "shipmentId names a received shipment"}}
    # Received is said first, also for a shipment whose status is no longer Shipped.
    world["inbound"][2]["shipmentId"] = "S7"
    world["receipts"][0]["shipmentId"] = "S7"
    assert _answer(world, _request("S7"))["error"]["message"] == "shipmentId names a received shipment"


@pytest.mark.parametrize("text, start", [
    ("not json", "request is not JSON"),
    ('{"shipmentId": "S1", "shipmentId": "S2"}', "request is not JSON"),
    ("[]", "request must be a JSON object"),
    ("{}", "request must hold exactly one key"),
    (json.dumps({"shipmentId": "S1", "partId": "PART001"}), "request must hold exactly one key"),
    (json.dumps({"shipmentId": ""}), "shipmentId must be a non-empty string"),
    (json.dumps({"shipmentId": 7}), "shipmentId must be a non-empty string"),
    (None, "request must be JSON text"),
])
def test_a_malformed_effect_request_is_a_bad_request(world, text, start):
    answer = _answer(world, text)
    assert answer["ok"] is False and answer["error"]["code"] == "bad_request", answer
    assert answer["error"]["message"].startswith(start), answer
    # The request is checked before the input is read.
    assert _answer({"not": "an input"}, text)["error"]["code"] == "bad_request"


def test_the_effect_answer_is_the_one_a_bundle_computes(world):
    answer = _answer(world, _request("S2"))
    assert answer["ok"] is True, answer
    effect = answer["result"]
    assert (effect["computed"], effect["ordersGained"], effect["basketsGained"], effect["ordersLost"]) == (True, 2, 2, 0)
    assert [order["orderId"] for order in effect["gained"]] == ["O2", "O3"]
    assert effect["gainedByDueGroup"] == {"overdue": 0, "today": 0, "next7Days": 1, "later": 1}
    assert effect["hypotheticalLots"] == [{"lotId": "hypo.S2.PART001", "partId": "PART001", "quantity": 5},
                                          {"lotId": "hypo.S2.PART002", "partId": "PART002", "quantity": 2}]
    bundle = json.loads(contrast_engine.bundle_json(json.dumps(world), json.dumps({
        "kind": "order", "subjectId": "O2", "context": {"episodeId": None, "episodeState": None}, "effects": []})))
    computed = {entry["shipmentId"]: entry for entry in bundle["result"]["computedEffects"]}
    assert sorted(computed) == ["S1", "S2"]
    assert computed["S2"] == effect
    assert _answer(world, _request("S1"))["result"] == computed["S1"]
    facts = {fact["factId"]: fact for fact in bundle["result"]["bundle"]["facts"]}
    assert facts["effect:S2"] == dict({key: value for key, value in effect.items() if key not in ("gained", "lost")},
                                      factId="effect:S2", type="effect")


def test_a_data_error_is_answered_before_the_shipment_is_looked_up(world):
    world["reservations"] = [{"releaseId": "R9", "orderId": "O1", "lotId": "L1", "quantity": "1"}]
    answer = _answer(world, _request("S9"))
    assert answer["ok"] is False and answer["error"]["code"] == "data_error", answer
    assert _answer({"not": "an input"}, _request("S1"))["error"]["code"] == "server_error"
