"""Quantities: the reader, the data error codes, the bound on a quantity and the no-float test."""

import decimal

import pytest

from contrast_engine.model import read_quantity


@pytest.mark.parametrize(
    "text, value",
    [("0", 0), ("10", 10), ("480", 480), ("480.0", 480), ("480.00", 480), ("-0", 0), ("0.0", 0), ("-0.0", 0), ("007", 7)],
)
def test_reader_whole_strings(text, value):
    reading = read_quantity(text)
    assert reading == (value, None)
    assert type(reading.value) is int


@pytest.mark.parametrize("text", ["12.5", ".5", "0.5", "480.01", "1.000001"])
def test_reader_fraction(text):
    assert read_quantity(text) == (None, "fractional_quantity")


@pytest.mark.parametrize("text", ["-1", "-1.5", "-.5", "-480.0"])
def test_reader_negative(text):
    assert read_quantity(text) == (None, "negative_quantity")


@pytest.mark.parametrize(
    "text",
    ["", " ", " 1", "1 ", "+1", "1e3", "1E3", "1,000", "1_000", "NaN", "nan", "Infinity", "-", ".", "1.", "--1", "10\n",
     "١٢", "0x10", "12.5.1"],
)
def test_reader_not_a_number(text):
    assert read_quantity(text) == (None, "not_a_number")


def test_reader_null_is_missing():
    assert read_quantity(None) == (None, "missing_quantity")


def test_reader_integers_and_decimals():
    assert read_quantity(480) == (480, None)
    assert read_quantity(0) == (0, None)
    assert read_quantity(-3) == (None, "negative_quantity")
    assert read_quantity(decimal.Decimal("480.0")) == (480, None)
    assert read_quantity(decimal.Decimal("12.5")) == (None, "fractional_quantity")
    assert read_quantity(decimal.Decimal("-2")) == (None, "negative_quantity")
    assert read_quantity(decimal.Decimal("NaN")) == (None, "not_a_number")


def test_reader_fields_by_name():
    reading = read_quantity("480.0")
    assert reading.value == 480 and reading.code is None


@pytest.mark.parametrize("value", [True, False, [1], {"q": 1}])
def test_reader_refuses_other_types(value):
    with pytest.raises(TypeError):
        read_quantity(value)


# The model's data error codes through plan_json, a changed snapshot lot, and the no-float test.

import ast  # noqa: E402
import json  # noqa: E402
import pathlib  # noqa: E402
import tokenize  # noqa: E402

import contrast_engine  # noqa: E402
from contrast_engine import model  # noqa: E402

ENGINE_DIR = pathlib.Path(contrast_engine.__file__).resolve().parent
KEPT_DECIMAL_LOT = "aa0ef143"  # the lot whose quantity productInventory.csv writes as 480.0


def _plan(document):
    return json.loads(contrast_engine.plan_json(json.dumps(document)))


def _lot(lot_id, quantity, part="PART001", expiry="2027-01-20 10:00:00"):
    return {"lotId": lot_id, "partId": part, "quantity": quantity, "expiry": expiry}


def test_fraction_is_data_error(f3):
    kept = [lot for lot in f3["lots"] if lot["lotId"].startswith(KEPT_DECIMAL_LOT)]
    assert len(kept) == 1 and kept[0]["quantity"] == "480.0"
    changed = next(lot for lot in f3["lots"] if not lot["lotId"].startswith(KEPT_DECIMAL_LOT))
    changed["quantity"] = "12.5"

    answer = _plan(f3)
    assert answer["ok"] is False
    assert "result" not in answer
    assert answer["error"]["code"] == "data_error"
    assert answer["error"]["errors"] == [
        {"code": "fractional_quantity", "table": "lots", "id": changed["lotId"], "field": "quantity", "value": "12.5"}
    ]

    reading = model.read(json.dumps(f3))
    read_lot = next(lot for lot in reading.document["lots"] if lot["lotId"] == kept[0]["lotId"])
    assert read_lot["quantity"] == 480 and type(read_lot["quantity"]) is int
    assert model.read_quantity(kept[0]["quantity"]) == (480, None)


def _errors(document):
    answer = _plan(document)
    assert answer["ok"] is False and "result" not in answer
    assert answer["error"]["code"] == "data_error"
    return answer["error"]["errors"]


@pytest.mark.parametrize("text", ["12.5", ".5"])
def test_fractional_quantity(blank, text):
    document = blank()
    document["lots"] = [_lot("L1", text)]
    assert _errors(document) == [
        {"code": "fractional_quantity", "table": "lots", "id": "L1", "field": "quantity", "value": text}
    ]


@pytest.mark.parametrize("value, text", [("-1", "-1"), ("-1.5", "-1.5"), (-4, "-4")])
def test_negative_quantity(blank, value, text):
    document = blank()
    document["bom"] = [{"basketId": "PROD001", "partId": "PART003", "quantity": value}]
    assert _errors(document) == [
        {"code": "negative_quantity", "table": "bom", "id": "PROD001/PART003", "field": "quantity", "value": text}
    ]


@pytest.mark.parametrize("text", ["", " 1", "+1", "1e3"])
def test_not_a_number(blank, text):
    document = blank()
    document["shipmentLines"] = [{"shipmentLineId": "S1", "orderLineId": "OL1", "quantity": text}]
    assert _errors(document) == [
        {"code": "not_a_number", "table": "shipmentLines", "id": "S1", "field": "quantity", "value": text}
    ]


def test_missing_quantity(blank):
    document = blank()
    document["orderLines"] = [{"lineId": "OL1", "orderId": "O1", "lineNumber": 10, "basketId": "PROD001", "quantity": None}]
    assert _errors(document) == [
        {"code": "missing_quantity", "table": "orderLines", "id": "OL1", "field": "quantity", "value": None}
    ]


def test_missing_quantity_in_nested_lines(blank):
    document = blank()
    document["inbound"] = [{
        "shipmentId": "SH1", "supplierId": "SUP-0001", "status": "Shipped", "shipDate": None, "eta": None,
        "requestedDelivery": None, "committedDelivery": None,
        "lines": [{"partId": "PART001", "quantity": "5"}, {"partId": "PART002", "quantity": None}],
    }]
    document["receipts"] = [{
        "receiptId": "R1", "shipmentId": "SH1", "kind": "dock", "receivedOn": "2026-12-11",
        "lines": [{"partId": "PART007", "quantity": None, "expiryDate": "2027-02-01"}],
    }]
    assert _errors(document) == [
        {"code": "missing_quantity", "table": "inbound", "id": "SH1", "field": "lines.PART002.quantity", "value": None},
        {"code": "missing_quantity", "table": "receipts", "id": "R1", "field": "lines.PART007.quantity", "value": None},
    ]


def test_duplicate_id(blank):
    document = blank()
    document["lots"] = [_lot("L2", "1"), _lot("L1", "1"), _lot("L2", "2"), _lot("L2", "3")]
    assert _errors(document) == [
        {"code": "duplicate_id", "table": "lots", "id": "L2", "field": "lotId", "value": "L2"}
    ]


def _reservation(release_id, order_id, lot_id, quantity="1"):
    return {"releaseId": release_id, "orderId": order_id, "lotId": lot_id, "quantity": quantity}


def test_duplicate_reservation(blank):
    # A reservation is keyed by its release, order and lot together: R1/O1/L1 is given three times, R1/O1/L2 once.
    document = blank()
    document["reservations"] = [_reservation("R1", "O1", "L1", "1"), _reservation("R1", "O1", "L2", "1"),
                                _reservation("R1", "O1", "L1", "2"), _reservation("R1", "O1", "L1", "3")]
    assert _errors(document) == [
        {"code": "duplicate_id", "table": "reservations", "id": "R1/O1/L1", "field": "lotId", "value": "L1"}
    ]


def test_reservation_keys_are_compared_as_three_values(blank):
    # ("R/1", "O1", "L1") and ("R", "1/O1", "L1") both print as R/1/O1/L1, yet they are two different keys.
    document = blank()
    document["reservations"] = [_reservation("R/1", "O1", "L1"), _reservation("R", "1/O1", "L1")]
    assert model.read(json.dumps(document)).errors == []


def test_invalid_date(blank):
    document = blank()
    document["lots"] = [_lot("L1", "1", expiry="2027-02-30 10:00:00")]
    assert _errors(document) == [
        {"code": "invalid_date", "table": "lots", "id": "L1", "field": "expiry", "value": "2027-02-30 10:00:00"}
    ]


def test_every_breach_listed_in_order(blank):
    document = blank()
    document["settings"]["planningDate"] = "2026-02-30"
    document["orders"] = [{
        "orderId": "O2", "customerId": "C1", "status": "Open", "placedDate": "2026-12-07",
        "requestedShipDate": "2026-12-11 9:00", "committedShipDate": "2026-12-11",
    }]
    document["lots"] = [_lot("L9", "x"), _lot("L1", "-2"), _lot("L1", "0.5", expiry="2026-13-01")]
    document["bom"] = [{"basketId": "PROD002", "partId": "PART001", "quantity": "1.5"}]
    document["receipts"] = [{
        "receiptId": "R1", "shipmentId": None, "kind": "simulated", "receivedOn": "2026-12-11",
        "lines": [{"partId": "PART002", "quantity": "2.5", "expiryDate": "2027-01-01Z"},
                  {"partId": "PART001", "quantity": "3", "expiryDate": "2027-01-01"}],
    }]
    assert _errors(document) == [
        {"code": "invalid_date", "table": "settings", "id": None, "field": "planningDate", "value": "2026-02-30"},
        {"code": "invalid_date", "table": "orders", "id": "O2", "field": "requestedShipDate",
         "value": "2026-12-11 9:00"},
        {"code": "fractional_quantity", "table": "bom", "id": "PROD002/PART001", "field": "quantity", "value": "1.5"},
        {"code": "invalid_date", "table": "lots", "id": "L1", "field": "expiry", "value": "2026-13-01"},
        {"code": "duplicate_id", "table": "lots", "id": "L1", "field": "lotId", "value": "L1"},
        {"code": "fractional_quantity", "table": "lots", "id": "L1", "field": "quantity", "value": "0.5"},
        {"code": "negative_quantity", "table": "lots", "id": "L1", "field": "quantity", "value": "-2"},
        {"code": "not_a_number", "table": "lots", "id": "L9", "field": "quantity", "value": "x"},
        {"code": "invalid_date", "table": "receipts", "id": "R1", "field": "lines.PART002.expiryDate",
         "value": "2027-01-01Z"},
        {"code": "fractional_quantity", "table": "receipts", "id": "R1", "field": "lines.PART002.quantity",
         "value": "2.5"},
    ]


def test_errors_do_not_depend_on_input_order(blank):
    document = blank()
    document["lots"] = [_lot("L3", "x"), _lot("L1", "-1"), _lot("L2", "2.5"), _lot("L1", "1")]
    forward = _errors(document)
    document["lots"].reverse()
    assert _errors(document) == forward


def test_zero_lot_kept_as_zero(blank):
    document = blank()
    document["lots"] = [_lot("L1", "0"), _lot("L2", "0.0")]
    reading = model.read(json.dumps(document))
    assert reading.errors == []
    assert [(lot["lotId"], lot["quantity"]) for lot in reading.document["lots"]] == [("L1", 0), ("L2", 0)]


def test_json_number_with_fraction_is_server_error(blank):
    document = blank()
    document["lots"] = [_lot("L1", 1)]
    text = json.dumps(document).replace('"quantity": 1', '"quantity": 12.5')
    assert '"quantity": 12.5' in text
    answer = json.loads(contrast_engine.plan_json(text))
    assert answer["ok"] is False and "result" not in answer
    assert answer["error"]["code"] == "server_error"
    assert answer["error"]["message"].startswith("SchemaError")


def test_whole_json_numbers_are_integers(blank):
    document = blank()
    document["lots"] = [_lot("L1", 1)]
    text = json.dumps(document).replace('"quantity": 1', '"quantity": 480.0').replace(
        '"shelfLifeDays": 21', '"shelfLifeDays": 21.0')
    reading = model.read(text)
    assert reading.errors == []
    assert reading.document["lots"][0]["quantity"] == 480 and type(reading.document["lots"][0]["quantity"]) is int
    assert type(reading.document["settings"]["shelfLifeDays"]) is int


def _float_findings(path):
    findings = []
    with open(path, "rb") as handle:
        for token in tokenize.tokenize(handle.readline):
            where = path.name + ":" + str(token.start[0])
            if token.type == tokenize.NAME and token.string == "float" and path.name != "canonical.py":
                findings.append(where + " the name float")
            elif token.type == tokenize.OP and token.string in ("/", "/="):
                findings.append(where + " the operator " + token.string)
            elif token.type == tokenize.NUMBER and isinstance(ast.literal_eval(token.string), (float, complex)):
                findings.append(where + " the float literal " + token.string)
    return findings


def test_no_float():
    # No allow-list: every module of contrast_engine is read.
    modules = sorted(ENGINE_DIR.rglob("*.py"))
    assert ENGINE_DIR / "__init__.py" in modules and ENGINE_DIR / "model.py" in modules
    findings = [finding for path in modules for finding in _float_findings(path)]
    assert findings == []


def test_no_float_finds_what_it_must(tmp_path):
    sample = tmp_path / "sample.py"
    sample.write_text('x = float("1")\ny = 3 / 2\ny /= 2\nz = 1.5\nw = 1e3\nok = 7 // 2\ns = "a/b"\n# 2.5 / 3\n')
    assert _float_findings(sample) == [
        "sample.py:1 the name float",
        "sample.py:2 the operator /",
        "sample.py:3 the operator /=",
        "sample.py:4 the float literal 1.5",
        "sample.py:5 the float literal 1e3",
    ]


# The bound on a quantity: a string or a JSON number token longer than 40 characters, or a
# token whose exponent is above 40 in absolute value, is not_a_number before it is read.

import time  # noqa: E402

FORTY = "1" + "0" * 39


def _quantity_text(blank, token):
    """An input text with one lot whose quantity is token written as a raw JSON number."""
    document = blank()
    document["lots"] = [_lot("L1", 7)]
    text = json.dumps(document)
    assert text.count('"quantity": 7') == 1
    return text.replace('"quantity": 7', '"quantity": ' + token)


def _lot_errors(text):
    answer = json.loads(contrast_engine.plan_json(text))
    assert answer["ok"] is False and "result" not in answer
    assert answer["error"]["code"] == "data_error"
    return answer["error"]["errors"]


def _not_a_number(value):
    return [{"code": "not_a_number", "table": "lots", "id": "L1", "field": "quantity", "value": value}]


def test_bound_on_strings():
    assert len(FORTY) == 40
    assert read_quantity(FORTY) == (10 ** 39, None)
    assert read_quantity("-" + "0" * 39) == (0, None)
    assert read_quantity("0." + "0" * 38) == (0, None)
    for text in (FORTY + "0", "-" + FORTY, "0." + "0" * 39, "0" * 41, "x" * 41):
        assert len(text) == 41
        assert read_quantity(text) == (None, "not_a_number"), text


def test_bound_on_strings_in_the_input(blank):
    document = blank()
    document["lots"] = [_lot("L1", FORTY + "0"), _lot("L2", FORTY)]
    assert _errors(document) == [
        {"code": "not_a_number", "table": "lots", "id": "L1", "field": "quantity", "value": FORTY + "0"}
    ]


def test_forty_character_token_is_read(blank):
    reading = model.read(_quantity_text(blank, FORTY))
    assert reading.errors == []
    assert reading.document["lots"][0]["quantity"] == 10 ** 39


@pytest.mark.parametrize("token", [FORTY + "0", "-" + FORTY, "1." + "0" * 39, "1" + "0" * 37 + ".00"])
def test_forty_one_character_token_is_not_a_number(blank, token):
    assert len(token) == 41
    assert _lot_errors(_quantity_text(blank, token)) == _not_a_number(token)


@pytest.mark.parametrize("token, value", [("1e40", 10 ** 40), ("1E+40", 10 ** 40), ("1e040", 10 ** 40),
                                          ("0e-40", 0), ("100e-2", 1)])
def test_exponent_of_forty_is_read(blank, token, value):
    reading = model.read(_quantity_text(blank, token))
    assert reading.errors == []
    assert reading.document["lots"][0]["quantity"] == value
    assert type(reading.document["lots"][0]["quantity"]) is int


def test_exponent_of_minus_forty_is_a_fraction(blank):
    # Inside the bound, a JSON number with a non-zero fraction breaks the schema.
    answer = json.loads(contrast_engine.plan_json(_quantity_text(blank, "1e-40")))
    assert answer["ok"] is False and answer["error"]["code"] == "server_error"
    assert answer["error"]["message"].startswith("SchemaError")


@pytest.mark.parametrize("token", ["1e41", "1E+41", "1e-41", "-1e41", "0e41", "0e-41", "5.5e-41"])
def test_exponent_of_forty_one_is_not_a_number(blank, token):
    assert _lot_errors(_quantity_text(blank, token)) == _not_a_number(token)


def test_huge_exponent_answers_at_once(blank):
    text = _quantity_text(blank, "1e1000000")
    start = time.monotonic()
    out = contrast_engine.plan_json(text)
    elapsed = time.monotonic() - start
    assert json.loads(out)["error"]["errors"] == _not_a_number("1e1000000")
    assert elapsed < 1


def test_huge_exponent_through_the_reader(blank):
    start = time.monotonic()
    token = model.parse("1e1000000")
    assert read_quantity(token) == (None, "not_a_number")
    assert read_quantity(decimal.Decimal("1e1000000")) == (None, "not_a_number")
    assert read_quantity(10 ** 40) == (None, "not_a_number")
    assert read_quantity(10 ** 40 - 1) == (10 ** 40 - 1, None)
    assert time.monotonic() - start < 1


def test_long_token_outside_a_quantity_breaks_the_schema(blank):
    text = json.dumps(blank()).replace('"shelfLifeDays": 21', '"shelfLifeDays": 1e1000000')
    assert "1e1000000" in text
    answer = json.loads(contrast_engine.plan_json(text))
    assert answer["ok"] is False and answer["error"]["code"] == "server_error"
    assert answer["error"]["message"].startswith("SchemaError")


# The value an error item echoes for a JSON number is its token text exactly as received.

@pytest.mark.parametrize("token, code", [
    ("-1e3", "negative_quantity"),
    ("-1E2", "negative_quantity"),
    ("-1E+2", "negative_quantity"),
    ("-480.0", "negative_quantity"),
    ("-0.5e1", "negative_quantity"),
    ("-7", "negative_quantity"),
    ("1e41", "not_a_number"),
])
def test_error_echoes_the_token_text(blank, token, code):
    assert _lot_errors(_quantity_text(blank, token)) == [
        {"code": code, "table": "lots", "id": "L1", "field": "quantity", "value": token}
    ]


@pytest.mark.parametrize("token, value", [("-1e3", -1000), ("480.0", 480), ("1E2", 100), ("-0", 0), ("12", 12)])
def test_parse_keeps_the_token_text(token, value):
    number = model.parse("[" + token + "]")[0]
    assert isinstance(number, model.JSONNumber)
    assert number.text == token
    assert number.value == value


@pytest.mark.parametrize("token, value", [("480.0", 480), ("1E2", 100), ("-0", 0)])
def test_whole_tokens_are_read_as_integers(blank, token, value):
    reading = model.read(_quantity_text(blank, token))
    assert reading.errors == []
    quantity = reading.document["lots"][0]["quantity"]
    assert quantity == value and type(quantity) is int


# The bound is decided on the token as written: a token within it is read whatever its value's normalised exponent.

@pytest.mark.parametrize("token, reading", [
    ("1.5e-40", (None, "fractional_quantity")),
    ("1e-40", (None, "fractional_quantity")),
    ("15e-1", (None, "fractional_quantity")),
    ("10e-1", (1, None)),
    ("1e40", (10 ** 40, None)),
    ("1e41", (None, "not_a_number")),
    ("1e-41", (None, "not_a_number")),
])
def test_bound_on_the_written_token(token, reading):
    number = model.parse(token)
    assert isinstance(number, model.JSONNumber) and number.text == token
    assert read_quantity(number) == reading


@pytest.mark.parametrize("token", ["1e41", "1e-41", "1.5e-41", "1e+041"])
def test_token_outside_the_bound_is_never_built(token):
    number = model.parse(token)
    assert number.value is None
    assert read_quantity(number) == (None, "not_a_number")


def test_ten_tenths_in_the_input_is_the_whole_number_one(blank):
    reading = model.read(_quantity_text(blank, "10e-1"))
    assert reading.errors == []
    assert reading.document["lots"][0]["quantity"] == 1 and type(reading.document["lots"][0]["quantity"]) is int
