"""Canonical form, digests, the version and the import."""

import ast
import decimal
import hashlib
import json
import pathlib
import subprocess
import sys

import pytest

import contrast_engine
from contrast_engine import canonical, model

PYTHON_DIR = pathlib.Path(__file__).resolve().parent.parent

SETTINGS = {
    "planningDate": "2026-12-11",
    "shelfLifeDays": 21,
    "priorityRule": "committed_placed_id",
    "overdueBasis": "past_committed",
    "timeZone": "America/New_York",
}


def test_bytes_of_nested_keys_and_non_ascii_text():
    obj = {"b": {"z": 1, "a": "café"}, "a": [3, "über", None, True], "é": "x"}
    expected = b'{"a":[3,"\xc3\xbcber",null,true],"b":{"a":"caf\xc3\xa9","z":1},"\xc3\xa9":"x"}'
    assert canonical.canonical(obj) == expected
    assert canonical.canonical_text(obj) == expected.decode("utf-8")


def test_keys_sorted_by_code_point():
    assert canonical.canonical({"b": 1, "B": 2, "a": 3, "ä": 4}) == '{"B":2,"a":3,"b":1,"ä":4}'.encode("utf-8")


def test_float_refused_anywhere():
    half = 1 + 0.5
    for obj in (half, [1, half], {"a": {"b": [half]}}):
        with pytest.raises(canonical.CanonicalError):
            canonical.canonical(obj)


def test_nan_and_infinity_refused():
    for text in ("nan", "inf", "-inf"):
        with pytest.raises(canonical.CanonicalError):
            canonical.canonical({"x": float(text)})


def test_decimal_and_other_types_refused():
    for value in (decimal.Decimal("1"), {1: "a"}, {"a": {1, 2}}, b"x"):
        with pytest.raises(canonical.CanonicalError):
            canonical.canonical(value)


def test_canonical_json_refuses_fractions_and_constants():
    assert canonical.canonical_json('{"b": [1, "x"], "a": null}') == '{"a":null,"b":[1,"x"]}'
    for text in ('{"a": 1.5}', '{"a": 480.0}', '{"a": 1e3}', '{"a": NaN}', '[Infinity]', '[-Infinity]'):
        with pytest.raises(canonical.CanonicalError):
            canonical.canonical_json(text)


def test_digest_is_sha256_of_canonical_bytes():
    obj = {"b": 2, "a": "é"}
    assert canonical.digest(obj) == hashlib.sha256('{"a":"é","b":2}'.encode("utf-8")).hexdigest()
    assert canonical.digest_json('{ "b" : 2, "a" : "\\u00e9" }') == canonical.digest(obj)


def test_rules_hash_changes_with_each_field():
    base = canonical.rules_hash(SETTINGS, "1.0.0")
    changed = {
        "planningDate": "2026-12-14",
        "shelfLifeDays": 0,
        "priorityRule": "requested_placed_id",
        "overdueBasis": "past_eta",
        "timeZone": "Europe/London",
    }
    for name, value in changed.items():
        assert canonical.rules_hash(dict(SETTINGS, **{name: value}), "1.0.0") != base, name
    assert canonical.rules_hash(SETTINGS, "1.0.1") != base


def test_rules_hash_is_over_the_six_fields(blank):
    # The six fields written out by hand: the five rule settings and the engine version.
    six = {
        "engineVersion": "1.0.0",
        "overdueBasis": "past_committed",
        "planningDate": "2026-12-11",
        "priorityRule": "committed_placed_id",
        "shelfLifeDays": 21,
        "timeZone": "America/New_York",
    }
    expected = hashlib.sha256(json.dumps(six, sort_keys=True, separators=(",", ":")).encode("utf-8")).hexdigest()

    # The catalogue sits at the top level of the input document, beside settings, and the
    # input's other tables carry rows: neither reaches the rules hash.
    plain = blank()
    named = blank()
    named["catalogue"] = {"parts": {"PART001": "Flour"}, "customers": {"CUST001": "Corner Shop"}}
    named["lots"] = [{"lotId": "L1", "partId": "PART001", "quantity": "5", "expiry": None}]
    hashes = []
    for document in (plain, named):
        reading = model.read(json.dumps(document))
        assert reading.errors == []
        hashes.append(canonical.rules_hash(reading.document["settings"], "1.0.0"))
    assert reading.catalogue == named["catalogue"]
    assert hashes == [expected, expected]


def _normalised_input(expiry="2027-01-01 11:05:00", catalogue=None):
    document = {
        "schemaVersion": "contrast-engine-input/1",
        "settings": SETTINGS,
        "orders": [],
        "orderLines": [],
        "shipmentLines": [],
        "bom": [],
        "lots": [{"lotId": "L1", "partId": "PART004", "quantity": 70, "expiry": expiry}],
        "inbound": [],
        "deliveries": [],
        "releases": [],
        "reservations": [],
        "receipts": [],
    }
    if catalogue is not None:
        document["catalogue"] = catalogue
    return document


def test_inputs_hash_ignores_catalogue():
    plain = canonical.inputs_hash(_normalised_input())
    named = canonical.inputs_hash(_normalised_input(catalogue={"parts": {"PART004": "Sugar"}}))
    assert plain == named
    assert plain == canonical.digest(_normalised_input())


def test_inputs_hash_changes_with_time_of_day():
    assert canonical.inputs_hash(_normalised_input("2027-01-01 11:05:00")) != canonical.inputs_hash(
        _normalised_input("2027-01-01 11:06:00")
    )


def test_version_is_the_plain_string():
    # The engine version the product states: 1.0.0.
    assert contrast_engine.version() == "1.0.0"
    assert type(contrast_engine.version()) is str
    assert contrast_engine.version() == contrast_engine.ENGINE_VERSION


def test_isolated_import_uses_the_standard_library_only():
    code = (
        "import sys\n"
        "sys.path.insert(0, sys.argv[1])\n"
        "before = set(sys.modules)\n"
        "import contrast_engine, contrast_engine.canonical, contrast_engine.model\n"
        "new = {name.split('.')[0] for name in set(sys.modules) - before}\n"
        "outside = sorted(n for n in new if n != 'contrast_engine' and n not in sys.stdlib_module_names)\n"
        "print(contrast_engine.version(), outside)\n"
    )
    done = subprocess.run(
        [sys.executable, "-I", "-c", code, str(PYTHON_DIR)],
        capture_output=True,
        text=True,
        env={},
        timeout=60,
    )
    assert done.returncode == 0, done.stderr
    assert done.stdout.strip() == "1.0.0 []"


# The envelope of plan_json: always canonical JSON text, never an exception.

def _envelope(text):
    answer = contrast_engine.plan_json(text)
    assert isinstance(answer, str)
    assert answer == canonical.canonical_text(json.loads(answer))
    return json.loads(answer)


@pytest.mark.parametrize("text", ["", "{", "not json", '{"a": NaN}', "[Infinity]", "{'a': 1}", None, 42])
def test_not_json_is_server_error(text):
    answer = _envelope(text)
    assert answer["ok"] is False and "result" not in answer
    assert answer["error"]["code"] == "server_error"
    assert "errors" not in answer["error"]


def test_schema_breach_is_server_error(blank):
    document = blank()
    del document["settings"]
    answer = _envelope(json.dumps(document))
    assert answer["ok"] is False and "result" not in answer
    assert answer["error"]["code"] == "server_error"
    assert answer["error"]["message"].startswith("SchemaError")


@pytest.mark.parametrize("where", ["top", "settings"])
@pytest.mark.parametrize("escape", ["\\ud800", "\\udc00"])
def test_lone_surrogate_key_is_server_error(blank, where, escape):
    text = json.dumps(blank())
    if where == "top":
        text = text[:-1] + ', "' + escape + '": 1}'
    else:
        assert '"settings": {' in text
        text = text.replace('"settings": {', '"settings": {"' + escape + '": 1, ', 1)
    out = contrast_engine.plan_json(text)
    out.encode("utf-8")
    answer = json.loads(out)
    assert answer["ok"] is False and "result" not in answer
    assert answer["error"]["code"] == "server_error"
    assert answer["error"]["message"].startswith("SchemaError")


def test_server_error_fallback_cannot_raise(monkeypatch):
    def broken(obj):
        raise RuntimeError("canonical broke")

    monkeypatch.setattr(contrast_engine.canonical, "canonical_text", broken)
    answer = json.loads(contrast_engine.plan_json("{}"))
    assert answer == {"ok": False, "error": {"code": "server_error", "message": "server_error"}}


@pytest.mark.parametrize("text", ['["\\ud800"]', "[" + "9" * 5000 + "]", "[" * 100000 + "]" * 100000, "{"])
def test_canonical_json_refuses_with_canonical_error(text):
    with pytest.raises(canonical.CanonicalError):
        canonical.canonical_json(text)
    with pytest.raises(canonical.CanonicalError):
        canonical.digest_json(text)


def test_raised_exception_is_server_error(blank, monkeypatch):
    def broken(text):
        raise KeyError("x")

    monkeypatch.setattr(model, "read", broken)
    answer = _envelope(json.dumps(blank()))
    assert answer == {"ok": False, "error": {"code": "server_error", "message": "KeyError"}}


def test_data_error_envelope(blank):
    document = blank()
    document["lots"] = [{"lotId": "L1", "partId": "PART001", "quantity": "1.5", "expiry": None}]
    answer = _envelope(json.dumps(document))
    assert answer["ok"] is False and "result" not in answer
    assert sorted(answer["error"]) == ["code", "errors", "message"]
    assert answer["error"]["code"] == "data_error"
    assert len(answer["error"]["errors"]) == 1


def test_two_runs_give_equal_strings(blank):
    document = blank()
    document["lots"] = [{"lotId": "L1", "partId": "PART001", "quantity": "x", "expiry": None}]
    text = json.dumps(document)
    assert contrast_engine.plan_json(text) == contrast_engine.plan_json(text)


def test_clean_input_answers_with_a_plan(blank):
    answer = _envelope(json.dumps(blank()))
    assert answer["ok"] is True and "error" not in answer
    plan = answer["result"]
    assert plan["schemaVersion"] == "contrast-engine-plan/1"
    assert plan["engineVersion"] == contrast_engine.ENGINE_VERSION
    assert plan["orders"] == [] and plan["summary"]["openOrders"] == 0


# No test of the suite is skipped: each one runs and passes or fails.

SKIPPING = ("skip", "skipif", "importorskip")


def _skips(source):
    """The lines of source that skip a test: pytest's skip marks, its skip calls, or those names imported."""
    found = []
    for node in ast.walk(ast.parse(source)):
        if isinstance(node, ast.Attribute) and node.attr in SKIPPING:
            found.append(node.lineno)
        elif isinstance(node, ast.ImportFrom) and node.module and node.module.startswith("pytest"):
            found += [node.lineno for alias in node.names if alias.name in SKIPPING]
    return sorted(found)


def test_no_test_is_skipped():
    files = sorted(pathlib.Path(__file__).resolve().parent.glob("*.py"))
    assert pathlib.Path(__file__).resolve() in files
    assert {path.name: _skips(path.read_text(encoding="utf-8")) for path in files
            if _skips(path.read_text(encoding="utf-8"))} == {}


@pytest.mark.parametrize("source", [
    "import pytest\n@pytest.mark.skipif(True, reason='x')\ndef test_a():\n    pass\n",
    "import pytest\n@pytest.mark.skip\ndef test_a():\n    pass\n",
    "import pytest\ndef test_a():\n    pytest.skip('x')\n",
    "import pytest\nnp = pytest.importorskip('numpy')\n",
    "from pytest import skip\ndef test_a():\n    skip('x')\n",
])
def test_the_skip_check_finds_a_skip(source):
    assert _skips(source) != []


def test_raw_number_token_is_refused():
    with pytest.raises(canonical.CanonicalError):
        canonical.canonical({"quantity": model.parse("1e41")})
    with pytest.raises(canonical.CanonicalError):
        canonical.canonical([model.JSONNumber("7")])


def test_document_with_errors_is_never_canonicalised_or_hashed(blank):
    document = blank()
    document["lots"] = [{"lotId": "L1", "partId": "PART001", "quantity": 7, "expiry": "2027-01-20 10:00:00"}]
    text = json.dumps(document).replace('"quantity": 7', '"quantity": 1e41')
    reading = model.read(text)
    assert [error["code"] for error in reading.errors] == ["not_a_number"]
    assert isinstance(reading.document["lots"][0]["quantity"], model.JSONNumber)
    with pytest.raises(canonical.CanonicalError):
        canonical.canonical(reading.document)
    with pytest.raises(canonical.CanonicalError):
        canonical.inputs_hash(reading.document)
    answer = json.loads(contrast_engine.plan_json(text))
    assert answer["ok"] is False and answer["error"]["code"] == "data_error"
    assert "inputsHash" not in json.dumps(answer)
