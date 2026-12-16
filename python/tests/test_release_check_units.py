"""The release check through release_check_json, on small hand-made inputs worked out by hand.

The planning date is 11 Dec 2026 and the shelf life 21 days. Basket PROD001 is
one PART001 and PROD002 one PART002. The queue of the main input, by committed
ship date, then placed date, then order id:

    1 O-A  committed 9 Dec  (overdue)      2 x PROD001
    2 O-B  committed 10 Dec (overdue)      3 x PROD001
    3 O-C  committed 11 Dec (today)        1 x PROD002
    4 O-D  committed 11 Dec (today)        5 x PROD001
    5 O-E  committed 15 Dec (next 7 days)  1 x PROD001
    6 O-F  committed 30 Dec (later)        1 x PROD001

O-X is Closed, so it is not open and has no position. Stock: LA 4 x PART001
expiring 1 Feb 2027, LB 3 x PART001 expiring 1 Mar 2027, LC 1 x PART002
expiring 1 Mar 2027; every lot is eligible for every order.

First to expire, all or nothing: O-A takes 2 from LA (LA 2 left); O-B takes 2
from LA and 1 from LB (LB 2 left); O-C takes 1 from LC; O-D needs 5 and finds
2, so it is short of PART001 by 3, the stock having gone to earlier orders;
O-E and O-F take 1 each from LB.
"""

import hashlib
import json

import pytest

import contrast_engine
from contrast_engine import allocate, canonical

P = "2026-12-11"
FAR = "2027-03-01 00:00:00"


def _order(order_id, committed, status="Open", placed="2026-12-01"):
    return {"orderId": order_id, "customerId": "CUST001", "status": status, "placedDate": placed,
            "requestedShipDate": committed, "committedShipDate": committed}


def _line(order_id, basket, quantity):
    return {"lineId": order_id + "-10", "orderId": order_id, "lineNumber": 10, "basketId": basket,
            "quantity": quantity}


def _lot(lot_id, quantity, part="PART001", expiry=FAR):
    return {"lotId": lot_id, "partId": part, "quantity": quantity, "expiry": expiry}


def _add(document, order_id, committed, basket, quantity, status="Open"):
    document["orders"].append(_order(order_id, committed, status))
    document["orderLines"].append(_line(order_id, basket, quantity))


@pytest.fixture
def queue(blank):
    document = blank(P)
    document["bom"] = [{"basketId": "PROD001", "partId": "PART001", "quantity": "1"},
                       {"basketId": "PROD002", "partId": "PART002", "quantity": "1"}]
    _add(document, "O-A", "2026-12-09", "PROD001", "2")
    _add(document, "O-B", "2026-12-10", "PROD001", "3")
    _add(document, "O-C", "2026-12-11", "PROD002", "1")
    _add(document, "O-D", "2026-12-11", "PROD001", "5")
    _add(document, "O-E", "2026-12-15", "PROD001", "1")
    _add(document, "O-F", "2026-12-30", "PROD001", "1")
    _add(document, "O-X", "2026-12-09", "PROD001", "1", status="Closed")
    document["lots"] = [_lot("LA", "4", expiry="2027-02-01 00:00:00"), _lot("LB", "3"),
                        _lot("LC", "1", part="PART002")]
    return document


def _text(document, request):
    return contrast_engine.release_check_json(json.dumps(document), json.dumps(request))


def _answer(document, request):
    text = _text(document, request)
    assert text == canonical.canonical_text(json.loads(text))
    return json.loads(text)


def _result(document, request):
    answer = _answer(document, request)
    assert answer["ok"] is True, answer
    return answer["result"]


def _plan(document):
    answer = json.loads(contrast_engine.plan_json(json.dumps(document)))
    assert answer["ok"] is True, answer
    return answer["result"]


def _pick(lot_id, quantity, part="PART001", kind="supplied"):
    return {"partId": part, "lotId": lot_id, "quantity": quantity, "lotKind": kind}


def _hand_digest(rules_hash, order_ids, picks):
    """The release digest worked out here: SHA-256 of the sorted-key, space-free JSON of the three fields."""
    body = {"rulesHash": rules_hash, "orderIds": order_ids,
            "picks": [{"orderId": o, "partId": p, "lotId": lot, "quantity": q} for o, p, lot, q in picks]}
    text = json.dumps(body, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


D_BLOCKER = {"partId": "PART001", "needed": 5, "availableAtTurn": 2, "shortfall": 3,
             "cause": "taken_by_earlier_orders"}


# The selection due_now.

def test_due_now_takes_the_ready_orders_due_by_today(queue):
    result = _result(queue, {"selection": "due_now"})
    plan = _plan(queue)
    assert result["selection"] == "due_now"
    # O-A, O-B, O-C and O-D are overdue or due today; O-E and O-F are ready but not due yet.
    assert result["selected"] == 4
    assert result["accepted"] == [
        {"orderId": "O-A", "position": 1, "remainingBaskets": 2, "picks": [_pick("LA", 2)]},
        {"orderId": "O-B", "position": 2, "remainingBaskets": 3, "picks": [_pick("LA", 2), _pick("LB", 1)]},
        {"orderId": "O-C", "position": 3, "remainingBaskets": 1, "picks": [_pick("LC", 1, part="PART002")]},
    ]
    assert result["excluded"] == [
        {"orderId": "O-D", "position": 4, "state": "short", "primaryBlocker": "PART001", "blocker": D_BLOCKER},
    ]
    assert result["refused"] == []
    assert result["totals"] == {"orders": 3, "baskets": 6, "units": 6, "lots": 3}
    assert result["rulesHash"] == plan["rulesHash"] and result["planDigest"] == plan["planDigest"]
    assert result["releaseDigest"] == _hand_digest(plan["rulesHash"], ["O-A", "O-B", "O-C"], [
        ("O-A", "PART001", "LA", 2), ("O-B", "PART001", "LA", 2), ("O-B", "PART001", "LB", 1),
        ("O-C", "PART002", "LC", 1)])
    assert set(result) == {"releaseDigest", "rulesHash", "planDigest", "selection", "selected", "accepted",
                           "excluded", "refused", "totals"}


def test_due_now_leaves_out_released_orders(queue):
    # O-A was released with its 2 units of LA reserved, so 2 of LA stay free and the
    # rest of the queue plans as before.
    queue["releases"] = [{"releaseId": "REL1", "orderIds": ["O-A"]}]
    queue["reservations"] = [{"releaseId": "REL1", "orderId": "O-A", "lotId": "LA", "quantity": "2"}]
    result = _result(queue, {"selection": "due_now"})
    assert result["selected"] == 3
    assert [item["orderId"] for item in result["accepted"]] == ["O-B", "O-C"]
    assert [item["orderId"] for item in result["excluded"]] == ["O-D"]
    assert result["excluded"][0]["blocker"] == D_BLOCKER
    assert result["totals"] == {"orders": 2, "baskets": 4, "units": 4, "lots": 3}


def test_due_now_with_nothing_ready_is_still_ok(blank):
    document = blank(P)
    document["bom"] = [{"basketId": "PROD001", "partId": "PART001", "quantity": "1"}]
    _add(document, "O-1", P, "PROD001", "1")
    _add(document, "O-2", "2026-12-20", "PROD001", "1")
    answer = _answer(document, {"selection": "due_now"})
    assert answer["ok"] is True
    result = answer["result"]
    assert result["selected"] == 1
    assert result["accepted"] == []
    assert result["releaseDigest"] is None
    assert result["totals"] == {"orders": 0, "baskets": 0, "units": 0, "lots": 0}
    assert result["excluded"] == [{"orderId": "O-1", "position": 1, "state": "short", "primaryBlocker": "PART001",
                                   "blocker": {"partId": "PART001", "needed": 1, "availableAtTurn": 0,
                                               "shortfall": 1, "cause": "no_free_stock"}}]


def test_excluded_orders_carry_their_primary_blocker(blank):
    # O-M needs 2 x PART001 and 1 x PART003 and finds 1 and 0: PART003 is short by all
    # of its need and PART001 by half, so PART003 is the primary blocker though its id is
    # the higher. O-S needs 1 x PART002 and the only lot of it expires before its boundary
    # of 1 Jan 2027, so it has no lasting stock.
    document = blank(P)
    document["bom"] = [{"basketId": "PROD002", "partId": "PART002", "quantity": "1"},
                       {"basketId": "PROD003", "partId": "PART001", "quantity": "2"},
                       {"basketId": "PROD003", "partId": "PART003", "quantity": "1"}]
    _add(document, "O-M", P, "PROD003", "1")
    _add(document, "O-S", P, "PROD002", "1")
    document["lots"] = [_lot("LM", "1"), _lot("LS", "1", part="PART002", expiry="2026-12-20 00:00:00")]
    result = _result(document, {"selection": "due_now"})
    plan = {order["orderId"]: order for order in _plan(document)["orders"]}
    assert result["accepted"] == [] and result["selected"] == 2
    assert result["excluded"] == [
        {"orderId": "O-M", "position": 1, "state": "short", "primaryBlocker": "PART003",
         "blocker": {"partId": "PART003", "needed": 1, "availableAtTurn": 0, "shortfall": 1,
                     "cause": "no_free_stock"}},
        {"orderId": "O-S", "position": 2, "state": "no_lasting_stock", "primaryBlocker": "PART002",
         "blocker": {"partId": "PART002", "needed": 1, "availableAtTurn": 0, "shortfall": 1,
                     "cause": "shelf_life"}},
    ]
    assert [blocker["partId"] for blocker in plan["O-M"]["blockers"]] == ["PART003", "PART001"]
    for item in result["excluded"]:
        assert item["blocker"] == plan[item["orderId"]]["blockers"][0]


# An explicit list of orders.

def test_order_ids_are_judged_one_by_one(queue):
    result = _result(queue, {"orderIds": ["O-D", "ZZZ", "O-E", "O-X", "O-A"]})
    plan = _plan(queue)
    assert result["selection"] is None
    assert result["selected"] == 5
    # Accepted in queue order, whatever the order of the request.
    assert result["accepted"] == [
        {"orderId": "O-A", "position": 1, "remainingBaskets": 2, "picks": [_pick("LA", 2)]},
        {"orderId": "O-E", "position": 5, "remainingBaskets": 1, "picks": [_pick("LB", 1)]},
    ]
    # Refused by order id: O-D is open but short, O-X is in the input but not open, ZZZ is not in it.
    assert result["refused"] == [
        {"orderId": "O-D", "reason": "not_ready", "position": 4, "state": "short", "primaryBlocker": "PART001",
         "blocker": D_BLOCKER},
        {"orderId": "O-X", "reason": "not_open"},
        {"orderId": "ZZZ", "reason": "unknown"},
    ]
    assert result["excluded"] == []
    assert result["totals"] == {"orders": 2, "baskets": 3, "units": 3, "lots": 2}
    assert result["releaseDigest"] == _hand_digest(plan["rulesHash"], ["O-A", "O-E"], [
        ("O-A", "PART001", "LA", 2), ("O-E", "PART001", "LB", 1)])


def test_released_order_is_refused_with_its_release(queue):
    queue["releases"] = [{"releaseId": "REL1", "orderIds": ["O-A"]}]
    queue["reservations"] = [{"releaseId": "REL1", "orderId": "O-A", "lotId": "LA", "quantity": "2"}]
    result = _result(queue, {"orderIds": ["O-A", "O-B"]})
    assert result["refused"] == [{"orderId": "O-A", "reason": "already_released", "releaseId": "REL1"}]
    assert [item["orderId"] for item in result["accepted"]] == ["O-B"]


def test_only_refusals_give_no_digest(queue):
    result = _result(queue, {"orderIds": ["O-D"]})
    assert result["accepted"] == [] and result["releaseDigest"] is None
    assert result["totals"] == {"orders": 0, "baskets": 0, "units": 0, "lots": 0}
    assert [item["reason"] for item in result["refused"]] == ["not_ready"]


def test_accepted_orders_are_the_plans_own(queue):
    plan = {order["orderId"]: order for order in _plan(queue)["orders"]}
    for request in ({"selection": "due_now"}, {"orderIds": ["O-F", "O-E", "O-C", "O-B", "O-A"]}):
        result = _result(queue, request)
        assert len(result["accepted"]) >= 3
        for item in result["accepted"]:
            order = plan[item["orderId"]]
            assert order["state"] == "ready"
            assert (item["position"], item["remainingBaskets"], item["picks"]) == (
                order["position"], order["remainingBaskets"], order["picks"])


def test_receipt_lots_keep_their_kind_and_stay_out_of_the_digest_fields(queue):
    # The receipt's PART002 expires before LC, so O-C takes it.
    queue["receipts"] = [{"receiptId": "RC1", "shipmentId": None, "kind": "simulated", "receivedOn": P,
                          "lines": [{"partId": "PART002", "quantity": "1", "expiryDate": "2027-02-01"}]}]
    result = _result(queue, {"orderIds": ["O-C"]})
    assert result["accepted"][0]["picks"] == [_pick("RC1.PART002", 1, part="PART002", kind="receipt")]
    assert result["releaseDigest"] == _hand_digest(result["rulesHash"], ["O-C"], [("O-C", "PART002", "RC1.PART002", 1)])


def test_most_order_ids_allowed(blank):
    ids = ["U" + str(n).zfill(3) for n in range(504, 0, -1)]
    result = _result(blank(P), {"orderIds": ids})
    assert result["selected"] == 504
    assert [item["orderId"] for item in result["refused"]] == sorted(ids)
    assert {item["reason"] for item in result["refused"]} == {"unknown"}


def test_longest_order_id_allowed(blank):
    result = _result(blank(P), {"orderIds": ["x" * 200]})
    assert result["refused"] == [{"orderId": "x" * 200, "reason": "unknown"}]


# The digest.

def test_digest_ignores_the_order_of_order_ids(queue):
    forward = _text(queue, {"orderIds": ["O-A", "O-B", "O-E"]})
    backward = _text(queue, {"orderIds": ["O-E", "O-B", "O-A"]})
    assert forward == backward


def test_digest_changes_with_the_rules(queue):
    before = _result(queue, {"selection": "due_now"})
    queue["settings"]["shelfLifeDays"] = 20
    after = _result(queue, {"selection": "due_now"})
    assert after["accepted"] == before["accepted"]
    assert after["rulesHash"] != before["rulesHash"]
    assert after["releaseDigest"] != before["releaseDigest"]
    assert after["releaseDigest"] == _hand_digest(after["rulesHash"], ["O-A", "O-B", "O-C"], [
        ("O-A", "PART001", "LA", 2), ("O-B", "PART001", "LA", 2), ("O-B", "PART001", "LB", 1),
        ("O-C", "PART002", "LC", 1)])


def test_digest_is_the_same_for_the_same_orders_either_way(queue):
    due_now = _result(queue, {"selection": "due_now"})
    listed = _result(queue, {"orderIds": ["O-C", "O-A", "O-B"]})
    assert listed["accepted"] == due_now["accepted"]
    assert listed["releaseDigest"] == due_now["releaseDigest"]


def test_same_input_gives_equal_bytes(queue):
    assert _text(queue, {"selection": "due_now"}) == _text(queue, {"selection": "due_now"})


# Requests that are refused before the input is read.

BAD_REQUESTS = [
    ("not_json", "due_now"),
    ("key_twice", '{"selection": "due_now", "selection": "due_now"}'),
    ("key_twice_inside", '{"orderIds": [{"a": 1, "a": 2}]}'),
    ("not_an_object", '["due_now"]'),
    ("a_string", '"due_now"'),
    ("null", "null"),
    ("both_keys", '{"selection": "due_now", "orderIds": ["O-A"]}'),
    ("neither_key", "{}"),
    ("another_key", '{"selection": "due_now", "limit": 3}'),
    ("only_another_key", '{"orders": ["O-A"]}'),
    ("selection_other", '{"selection": "today"}'),
    ("selection_not_a_string", '{"selection": 1}'),
    ("selection_null", '{"selection": null}'),
    ("order_ids_not_an_array", '{"orderIds": "O-A"}'),
    ("order_ids_empty", '{"orderIds": []}'),
    ("order_ids_over_504", json.dumps({"orderIds": ["U" + str(n) for n in range(505)]})),
    ("order_id_twice", '{"orderIds": ["O-A", "O-B", "O-A"]}'),
    ("order_id_a_number", '{"orderIds": [1]}'),
    ("order_id_null", '{"orderIds": [null]}'),
    ("order_id_empty", '{"orderIds": [""]}'),
    ("order_id_too_long", json.dumps({"orderIds": ["x" * 201]})),
    ("not_a_number", '{"orderIds": [NaN]}'),
]


@pytest.mark.parametrize("name,request_text", BAD_REQUESTS, ids=[name for name, _ in BAD_REQUESTS])
def test_bad_request(queue, name, request_text):
    text = contrast_engine.release_check_json(json.dumps(queue), request_text)
    answer = json.loads(text)
    assert answer["ok"] is False and "result" not in answer
    assert answer["error"]["code"] == "bad_request"
    assert "errors" not in answer["error"]
    assert answer["error"]["message"]


def test_request_that_is_not_text(queue):
    answer = json.loads(contrast_engine.release_check_json(json.dumps(queue), None))
    assert answer["error"]["code"] == "bad_request" and "errors" not in answer["error"]


def test_request_is_checked_before_the_input():
    answer = json.loads(contrast_engine.release_check_json("not json", "{}"))
    assert answer["error"]["code"] == "bad_request"


# The input.

def test_input_that_is_not_json_is_a_server_error():
    answer = json.loads(contrast_engine.release_check_json("not json", '{"selection": "due_now"}'))
    assert answer["ok"] is False
    assert answer["error"]["code"] == "server_error"
    assert answer["error"]["message"].startswith("InputNotJSON")


def test_input_that_breaks_the_schema_is_a_server_error(blank):
    document = blank(P)
    del document["lots"]
    answer = _answer(document, {"selection": "due_now"})
    assert answer["error"]["code"] == "server_error"
    assert answer["error"]["message"].startswith("SchemaError")


def test_input_that_breaks_the_model_is_a_data_error(queue):
    queue["lots"][0]["quantity"] = "-3"
    answer = _answer(queue, {"selection": "due_now"})
    planned = json.loads(contrast_engine.plan_json(json.dumps(queue)))
    assert answer["error"]["code"] == "data_error"
    assert answer["error"]["errors"] and answer["error"] == planned["error"]


def test_input_that_breaks_the_rules_is_a_data_error(queue):
    queue["orderLines"][0]["basketId"] = "PROD009"
    answer = _answer(queue, {"orderIds": ["O-A"]})
    planned = json.loads(contrast_engine.plan_json(json.dumps(queue)))
    assert answer["error"]["code"] == "data_error"
    assert "missing_bom" in [item["code"] for item in answer["error"]["errors"]]
    assert answer["error"] == planned["error"]


def test_a_failing_plan_is_a_server_error(queue, monkeypatch):
    def broken(reading, **switches):
        raise allocate.InvariantError("broken")

    monkeypatch.setattr(allocate, "plan", broken)
    answer = _answer(queue, {"selection": "due_now"})
    assert answer == {"ok": False, "error": {"code": "server_error", "message": "InvariantError"}}


def test_a_primary_blocker_that_is_not_the_first_blocker_is_a_server_error(blank, monkeypatch):
    real = allocate.plan

    def swapped(reading, **switches):
        planned = real(reading, **switches)
        for order in planned["orders"]:
            order["blockers"].reverse()
        return planned

    document = blank(P)
    document["bom"] = [{"basketId": "PROD003", "partId": "PART001", "quantity": "2"},
                       {"basketId": "PROD003", "partId": "PART003", "quantity": "1"}]
    _add(document, "O-M", P, "PROD003", "1")
    document["lots"] = [_lot("LS", "1")]
    monkeypatch.setattr(allocate, "plan", swapped)
    answer = _answer(document, {"selection": "due_now"})
    assert answer == {"ok": False, "error": {"code": "server_error", "message": "InvariantError"}}
