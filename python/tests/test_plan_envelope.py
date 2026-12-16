"""How plan_json answers when the rules find the data broken, and the allocation's entry signature."""

import inspect
import json

import contrast_engine
from contrast_engine import allocate, canonical, rules

# Two breaches as the rules report them; a quantity's value is echoed as it was written.
BREACHES = [
    {"code": "missing_bom", "table": "orderLines", "id": "O1-10", "field": "basketId", "value": "PROD001"},
    {"code": "over_reserved", "table": "lots", "id": "L1", "field": "quantity", "value": "480.00"},
]


def _answer(document):
    text = contrast_engine.plan_json(json.dumps(document))
    assert isinstance(text, str)
    assert text == canonical.canonical_text(json.loads(text))
    return json.loads(text)


def _lot(lot_id, quantity):
    return {"lotId": lot_id, "partId": "PART001", "quantity": quantity, "expiry": "2027-01-20 10:00:00"}


def test_a_breach_found_by_the_rules_is_a_data_error(blank, monkeypatch):
    monkeypatch.setattr(rules, "check", lambda reading: [dict(item) for item in BREACHES])
    answer = _answer(blank())
    assert answer["ok"] is False and "result" not in answer
    assert sorted(answer["error"]) == ["code", "errors", "message"]
    assert answer["error"]["code"] == "data_error"
    assert answer["error"]["message"] == "The input breaks 2 rule(s) of the data."
    assert answer["error"]["errors"] == BREACHES


def test_the_rules_check_the_clean_reading_once(blank, monkeypatch):
    seen = []

    def check(reading):
        seen.append(reading)
        return [dict(BREACHES[1])]

    monkeypatch.setattr(rules, "check", check)
    document = blank()
    document["lots"] = [_lot("L2", "480.00"), _lot("L1", 7)]
    answer = _answer(document)
    assert answer["error"]["errors"] == [BREACHES[1]]
    assert len(seen) == 1
    assert seen[0].errors == []
    assert [(lot["lotId"], lot["quantity"]) for lot in seen[0].document["lots"]] == [("L1", 7), ("L2", 480)]


def test_a_breach_found_by_the_model_stops_before_the_rules_run(blank, monkeypatch):
    seen = []
    monkeypatch.setattr(rules, "check", lambda reading: seen.append(reading) or [dict(BREACHES[0])])
    document = blank()
    document["lots"] = [_lot("L1", "1.5")]
    answer = _answer(document)
    assert answer["ok"] is False and "result" not in answer
    assert answer["error"]["errors"] == [
        {"code": "fractional_quantity", "table": "lots", "id": "L1", "field": "quantity", "value": "1.5"}]
    assert seen == []


def test_any_other_exception_stays_a_server_error(blank, monkeypatch):
    def check(reading):
        raise KeyError("lotId")

    monkeypatch.setattr(rules, "check", check)
    assert _answer(blank()) == {"ok": False, "error": {"code": "server_error", "message": "KeyError"}}


def test_the_error_keeps_its_own_copy_of_the_items():
    items = [dict(item) for item in BREACHES]
    error = allocate.RulesDataError(items)
    items[0]["value"] = "changed"
    assert isinstance(error, Exception)
    assert error.errors == BREACHES
    assert str(error) == "2 breach(es) of the data found by the rules"


def test_the_planning_calls_take_no_boundary_switch():
    # Whether the boundary day itself may ship is the input's setting shelfLifeLastDay, never an argument.
    parameters = inspect.signature(allocate.plan).parameters
    assert list(parameters) == ["reading"]
    parameters = inspect.signature(allocate.allocation).parameters
    assert list(parameters) == ["reading", "hypothetical_lots"]
    assert parameters["hypothetical_lots"].kind is inspect.Parameter.KEYWORD_ONLY
    assert parameters["hypothetical_lots"].default == ()
