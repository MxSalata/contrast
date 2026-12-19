"""The receipt preview's answer held to the shapes of the API's own description, docs/api/openapi.yaml.

The file is read here by a small reader of the part of YAML it is written in (block mappings and
sequences, flow mappings and sequences, quoted and plain scalars, literal blocks and whole-line
comments); anything else in it stops the reader with the line, so nothing is misread quietly. The
engine answers the shipment, the lines and the change of ReceiptPreview; each is checked against
the shape the description gives it, with every shape it refers to: the required fields, the types,
null only where a shape allows it, no field a shape does not name, and the enums, patterns, date
formats and bounds. A checker that meets a rule it does not know fails rather than skip it. So when
the engine's answer or the description changes, this file fails until the two agree again.
"""

import datetime
import json
import re

import pytest

from conftest import FRIDAY, ROOT, blank_input
from test_evidence import catalogue_from_files, ok_result
from test_receipts import ENTRY, FIGURES, names_in, preview_request, scenario_input

DESCRIPTION = ROOT / "docs" / "api" / "openapi.yaml"
SCHEMAS = "#/components/schemas/"
# The parts of ReceiptPreview the caller adds around the engine's answer.
ADDED_BY_THE_CALLER = {"context", "basis", "conditionalEffect", "productWrite"}
# Three previews of the contest's data: gains and a shortage opened; a release first, then gains, losses and
# a shortage closed; a release first, then a date too short, with nothing gained and orders moved.
SCENARIOS = ("a91_suits_every_order", "after_release_d988", "after_release_a91_too_short")


# A reader of the YAML the description is written in.

_FLOW_END = ",]}"
_INT = re.compile(r"[-+]?[0-9]+")
_FLOAT = re.compile(r"[-+]?(\.[0-9]+|[0-9]+\.[0-9]*)([eE][-+]?[0-9]+)?|[-+]?[0-9]+[eE][-+]?[0-9]+")
_ESCAPES = {'"': '"', "\\": "\\", "/": "/", "n": "\n", "t": "\t", "r": "\r", "b": "\b", "f": "\f", "0": "\0",
            " ": " "}


def _plain(text):
    """A plain scalar as the core schema reads it: null, a boolean, a number, or the text."""
    if text in ("", "~", "null", "Null", "NULL"):
        return None
    if text in ("true", "True", "TRUE", "false", "False", "FALSE"):
        return text.lower() == "true"
    if _INT.fullmatch(text):
        return int(text)
    if _FLOAT.fullmatch(text):
        return float(text)
    return text


class _Reader:
    def __init__(self, text):
        self.lines = text.split("\n")
        self.at = 0

    def fail(self, why, index=None):
        raise ValueError("line " + str((self.at if index is None else index) + 1) + ": " + why)

    def content(self):
        """The index of the next line that holds content, skipping blank lines and whole-line comments."""
        while self.at < len(self.lines):
            stripped = self.lines[self.at].strip()
            if stripped and not stripped.startswith("#"):
                if "\t" in self.lines[self.at][:len(self.lines[self.at]) - len(self.lines[self.at].lstrip())]:
                    self.fail("a tab in the indentation")
                return self.at
            self.at += 1
        return None

    def indent(self, index):
        line = self.lines[index]
        return len(line) - len(line.lstrip(" "))

    def node(self, least):
        """The block node that starts on the next content line, indented at least least; None when there is none."""
        index = self.content()
        if index is None or self.indent(index) < least:
            return None
        column = self.indent(index)
        text = self.lines[index][column:]
        if text == "-" or text.startswith("- "):
            return self.sequence(column)
        if self.key(text) is not None:
            return self.mapping(column)
        self.at += 1
        return self.inline(text, column)

    def key(self, text):
        """(key, the rest of the line) when text is a mapping entry, else None."""
        if text[0] in "[{":
            return None
        if text[0] in "\"'":
            value, end = self.quoted(text, 0)
            rest = text[end:].lstrip(" ")
            if rest == ":" or rest.startswith(": "):
                return value, rest[1:].strip()
            return None
        match = re.match(r"(.*?):(?: +|$)(.*)", text)
        if not match or match.group(1).endswith(" "):
            return None
        return match.group(1), match.group(2)

    def mapping(self, column):
        out = {}
        while True:
            index = self.content()
            if index is None or self.indent(index) < column:
                return out
            if self.indent(index) > column:
                self.fail("a line indented more than its mapping")
            text = self.lines[index][column:]
            if text == "-" or text.startswith("- "):
                return out
            entry = self.key(text)
            if entry is None:
                self.fail("a line that is not a key of its mapping")
            key, rest = entry
            if key in out:
                self.fail("the key " + key + " twice")
            self.at += 1
            out[key] = self.value(rest, column)

    def sequence(self, column):
        out = []
        while True:
            index = self.content()
            if index is None or self.indent(index) != column:
                return out
            line = self.lines[index]
            if not (line[column:] == "-" or line[column:].startswith("- ")):
                return out
            # The item is read as if its dash were a space, so a mapping that starts on the dash's line
            # continues on the lines indented as its first key.
            self.lines[index] = line[:column] + " " + line[column + 1:]
            out.append(self.node(column + 1))

    def value(self, rest, column):
        """The value of a key whose line is read, given the rest of that line."""
        if rest.startswith("#"):
            rest = ""
        if rest == "":
            index = self.content()
            if index is None:
                return None
            if self.indent(index) > column:
                return self.node(column + 1)
            text = self.lines[index][column:]
            if self.indent(index) == column and (text == "-" or text.startswith("- ")):
                return self.sequence(column)
            return None
        if rest in ("|", "|-", "|+"):
            return self.literal(rest, column)
        return self.inline(rest, column)

    def literal(self, mark, column):
        lines, depth = [], None
        while self.at < len(self.lines):
            line = self.lines[self.at]
            if line.strip():
                if self.indent(self.at) <= column:
                    break
                depth = self.indent(self.at) if depth is None else depth
                if self.indent(self.at) < depth:
                    self.fail("a literal block line indented less than its first line")
                lines.append(line[depth:])
            else:
                lines.append("")
            self.at += 1
        kept = len(lines)
        while kept and lines[kept - 1] == "":
            kept -= 1
        text = "\n".join(lines[:kept])
        if mark == "|+":
            return text + "\n" * (len(lines) - kept + 1) if kept else "\n" * len(lines)
        return text + "\n" if mark == "|" and kept else text

    def inline(self, text, column):
        """A value written on one line, or a flow collection that may run over the lines after it."""
        if text[0] in "&*!>|%@`":
            self.fail("a YAML form this reader does not read: " + text[:20], self.at - 1)
        if text[0] in "[{":
            source = text
            while True:
                try:
                    value, end = self.flow(source, 0)
                    break
                except IndexError:
                    if self.at >= len(self.lines):
                        self.fail("a flow collection that does not end")
                    source += " " + self.lines[self.at].strip()
                    self.at += 1
            if source[end:].strip() and not source[end:].strip().startswith("#"):
                self.fail("text after a flow collection", self.at - 1)
            return value
        if text[0] in "\"'":
            value, end = self.quoted(text, 0)
            if text[end:].strip() and not text[end:].strip().startswith("#"):
                self.fail("text after a quoted scalar", self.at - 1)
            return value
        plain = re.split(r" #", text, maxsplit=1)[0].strip()
        index = self.content()
        if index is not None and self.indent(index) > column and self.key(self.lines[index].strip()) is None \
                and not self.lines[index].strip().startswith("- "):
            self.fail("a plain scalar over more than one line")
        return _plain(plain)

    def quoted(self, text, start):
        """(the scalar, the index after its closing quote) of the quoted scalar at text[start]."""
        quote, out, at = text[start], [], start + 1
        while True:
            char = text[at]
            if char == quote:
                if quote == "'" and text[at + 1:at + 2] == "'":
                    out.append("'")
                    at += 2
                    continue
                return "".join(out), at + 1
            if char == "\\" and quote == '"':
                code = text[at + 1]
                if code == "u":
                    out.append(chr(int(text[at + 2:at + 6], 16)))
                    at += 6
                    continue
                if code == "x":
                    out.append(chr(int(text[at + 2:at + 4], 16)))
                    at += 4
                    continue
                if code not in _ESCAPES:
                    raise ValueError("an escape this reader does not read: \\" + code)
                out.append(_ESCAPES[code])
                at += 2
                continue
            out.append(char)
            at += 1

    def flow(self, text, at):
        """(the node, the index after it) of the flow node at text[at]; IndexError when the text ends first."""
        while text[at] == " ":
            at += 1
        if text[at] == "{":
            out, at = {}, at + 1
            while True:
                while text[at] == " ":
                    at += 1
                if text[at] == "}":
                    return out, at + 1
                key, at = self.flow_scalar(text, at, key=True)
                while text[at] == " ":
                    at += 1
                if text[at] != ":":
                    raise ValueError("a flow mapping entry without a colon: " + text[:60])
                value, at = self.flow(text, at + 1)
                out[key] = value
                while text[at] == " ":
                    at += 1
                if text[at] == ",":
                    at += 1
                elif text[at] != "}":
                    raise ValueError("a flow mapping that is not closed: " + text[:60])
        if text[at] == "[":
            out, at = [], at + 1
            while True:
                while text[at] == " ":
                    at += 1
                if text[at] == "]":
                    return out, at + 1
                value, at = self.flow(text, at)
                out.append(value)
                while text[at] == " ":
                    at += 1
                if text[at] == ",":
                    at += 1
                elif text[at] != "]":
                    raise ValueError("a flow sequence that is not closed: " + text[:60])
        return self.flow_scalar(text, at)

    def flow_scalar(self, text, at, key=False):
        if text[at] in "\"'":
            return self.quoted(text, at)
        start = at
        while True:
            char = text[at]
            if char in _FLOW_END and not key:
                break
            if char == ":" and (key or at + 1 == len(text) or text[at + 1] in " " + _FLOW_END):
                break
            if char in "{}[]" and key:
                raise ValueError("a flow key this reader does not read: " + text[start:at + 1])
            at += 1
        return _plain(text[start:at].strip()), at


def read_yaml(text):
    """The document of a YAML text written in the forms this module reads."""
    reader = _Reader(text)
    document = reader.node(0)
    if reader.content() is not None:
        reader.fail("content after the document")
    return document


# A checker of a value against a shape of the description.

_KNOWN = {"$ref", "type", "properties", "required", "additionalProperties", "items", "oneOf", "enum", "const",
          "minimum", "maximum", "minItems", "maxItems", "pattern", "format", "description", "example", "examples"}
_TYPES = {
    "null": lambda value: value is None,
    "boolean": lambda value: isinstance(value, bool),
    "integer": lambda value: isinstance(value, int) and not isinstance(value, bool),
    "number": lambda value: isinstance(value, (int, float)) and not isinstance(value, bool),
    "string": lambda value: isinstance(value, str),
    "object": lambda value: isinstance(value, dict),
    "array": lambda value: isinstance(value, list),
}


def resolve(document, reference):
    if not reference.startswith("#/"):
        raise ValueError("a reference outside the file: " + reference)
    node = document
    for part in reference[2:].split("/"):
        part = part.replace("~1", "/").replace("~0", "~")
        if not isinstance(node, dict) or part not in node:
            raise KeyError(reference)
        node = node[part]
    return node


def faults(document, value, shape, where):
    """Every way value breaks shape, each a line naming where; empty when it keeps it."""
    unknown = sorted(set(shape) - _KNOWN)
    if unknown:
        return [where + ": the checker does not know " + ", ".join(unknown)]
    found = []
    if "$ref" in shape:
        found += faults(document, value, resolve(document, shape["$ref"]), where)
    if "oneOf" in shape:
        kept = [index for index, choice in enumerate(shape["oneOf"]) if not faults(document, value, choice, where)]
        if len(kept) != 1:
            found.append(where + ": " + json.dumps(value)[:80] + " matches " + str(len(kept)) + " of oneOf's "
                         + str(len(shape["oneOf"])) + " shapes")
    if "type" in shape:
        types = shape["type"] if isinstance(shape["type"], list) else [shape["type"]]
        if not any(_TYPES[name](value) for name in types):
            return found + [where + ": " + json.dumps(value)[:80] + " is not " + " or ".join(types)]
    if "enum" in shape and not any(value == item and type(value) is type(item) for item in shape["enum"]):
        found.append(where + ": " + json.dumps(value) + " is not one of " + json.dumps(shape["enum"]))
    if "const" in shape and value != shape["const"]:
        found.append(where + ": " + json.dumps(value) + " is not " + json.dumps(shape["const"]))
    if isinstance(value, dict):
        properties = shape.get("properties", {})
        found += [where + ": no " + name for name in shape.get("required", []) if name not in value]
        if shape.get("additionalProperties") is False:
            found += [where + ": " + name + " is not in the shape" for name in sorted(value) if name not in properties]
        elif isinstance(shape.get("additionalProperties"), dict):
            for name in sorted(set(value) - set(properties)):
                found += faults(document, value[name], shape["additionalProperties"], where + "." + name)
        for name in sorted(set(value) & set(properties)):
            found += faults(document, value[name], properties[name], where + "." + name)
    if isinstance(value, list):
        if len(value) < shape.get("minItems", 0) or len(value) > shape.get("maxItems", len(value)):
            found.append(where + ": " + str(len(value)) + " items")
        if "items" in shape:
            for index, item in enumerate(value):
                found += faults(document, item, shape["items"], where + "." + str(index))
    if _TYPES["number"](value):
        if value < shape.get("minimum", value) or value > shape.get("maximum", value):
            found.append(where + ": " + str(value) + " is out of bounds")
    if isinstance(value, str):
        if "pattern" in shape and not re.search(shape["pattern"], value):
            found.append(where + ": " + json.dumps(value) + " does not match " + shape["pattern"])
        if shape.get("format") == "date":
            try:
                ok = re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", value) and datetime.date.fromisoformat(value)
            except ValueError:
                ok = False
            if not ok:
                found.append(where + ": " + json.dumps(value) + " is not a date")
    return found


# The tests.

@pytest.fixture(scope="module")
def description():
    return read_yaml(DESCRIPTION.read_text(encoding="utf-8"))


@pytest.fixture(scope="module")
def preview_shape(description):
    return description["components"]["schemas"]["ReceiptPreview"]


def test_the_reader_reads_each_form_it_claims():
    text = "\n".join([
        "# a comment",
        "plain: Candy Canes (12 ct)",
        "numbers: {count: 3, negative: -2, ratio: 0.5, version: 1.0.0}",
        'quoted: "a \\"quote\\", a colon: and a hash # inside"',
        "single: 'it''s'",
        "empty:",
        "nulls: [null, ~, Null]",
        "flags: [true, false]",
        "flow: {a: [x, 'y', {b: c}], \"200\": {$ref: \"#/x\"}, time: 2026-12-11T13:00:00Z}",
        "nested:",
        "  inner:",
        "    - one",
        "    - key: value",
        "      other: [1, 2]",
        "    -",
        "      deep: true",
        "  compact:",
        "  - a",
        "  - {b: 1}",
        "block: |",
        "  first line",
        "",
        "    kept indent",
        "next: after the block",
        "/path/{id}: {type: [string, \"null\"], enum: [Simulated event, null]}",
    ])
    assert read_yaml(text) == {
        "plain": "Candy Canes (12 ct)",
        "numbers": {"count": 3, "negative": -2, "ratio": 0.5, "version": "1.0.0"},
        "quoted": 'a "quote", a colon: and a hash # inside',
        "single": "it's",
        "empty": None,
        "nulls": [None, None, None],
        "flags": [True, False],
        "flow": {"a": ["x", "y", {"b": "c"}], "200": {"$ref": "#/x"}, "time": "2026-12-11T13:00:00Z"},
        "nested": {"inner": ["one", {"key": "value", "other": [1, 2]}, {"deep": True}], "compact": ["a", {"b": 1}]},
        "block": "first line\n\n  kept indent\n",
        "next": "after the block",
        "/path/{id}": {"type": ["string", "null"], "enum": ["Simulated event", None]},
    }
    for text in ("a: &anchor 1", "a: >\n  folded", "a: b\n  c", "a: 1\na: 2", "a: {b: [1, 2}"):
        with pytest.raises(ValueError):
            read_yaml(text)


def test_the_description_is_read_whole_and_every_reference_resolves(description):
    references = []

    def walk(node):
        if isinstance(node, dict):
            if isinstance(node.get("$ref"), str):
                references.append(node["$ref"])
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)

    walk(description)
    assert description["paths"] and description["components"]["schemas"] and references
    for reference in references:
        resolve(description, reference)


def test_the_checker_finds_each_fault_it_claims(description):
    shape = {"$ref": SCHEMAS + "OrderRef"}
    order = {"orderId": "de9a5575-66ce-4c5f-ba9e-02d317e45ac9", "position": 92, "customerName": "Main Street Market",
             "committedShipDate": "2026-12-11", "dueGroup": "today", "remainingBaskets": 1,
             "shortOf": [{"partId": "PART008", "partName": "Dark Chocolate Santas"}]}
    assert faults(description, order, shape, "order") == []
    for change, fault in (
            ({"customerName": None}, "order.customerName: null is not string"),
            ({"position": True}, "order.position: true is not integer"),
            ({"position": 0}, "order.position: 0 is out of bounds"),
            ({"dueGroup": "next7Days"}, 'order.dueGroup: "next7Days" is not one of'),
            ({"orderId": "O1"}, 'order.orderId: "O1" does not match'),
            ({"committedShipDate": "2026-02-30"}, 'order.committedShipDate: "2026-02-30" is not a date'),
            ({"lotId": "rc-1-1.PART001"}, "order: lotId is not in the shape"),
            ({"shortOf": [{"partId": "PART008"}]}, "order.shortOf.0: no partName")):
        found = faults(description, dict(order, **change), shape, "order")
        assert len(found) == 1 and found[0].startswith(fault), (change, found)
    found = faults(description, {key: value for key, value in order.items() if key != "shortOf"}, shape, "order")
    assert found == ["order: no shortOf"]
    assert faults(description, None, {"oneOf": [{"type": "null"}, {"$ref": SCHEMAS + "Date"}]}, "date") == []
    assert faults(description, 1, {"type": "integer", "allOf": []}, "x") == ["x: the checker does not know allOf"]


def test_the_engine_answers_the_parts_of_the_preview_it_computes(description, preview_shape):
    """The caller adds the context, the basis and the cached effect; the engine answers the rest, and only it.

    The recording call answers the same change, so it is held to the same shape.
    """
    scenario = FIGURES["scenarios"][SCENARIOS[0]]
    answer = ok_result(ENTRY, json.dumps(dict(json.loads(scenario_input(scenario, None)),
                                              catalogue=catalogue_from_files())),
                       preview_request(scenario["preview"], scenario["shipment"]))
    assert set(answer) <= set(preview_shape["properties"])
    assert set(preview_shape["required"]) - set(answer) == ADDED_BY_THE_CALLER
    assert set(answer) | ADDED_BY_THE_CALLER == set(preview_shape["properties"])
    envelope = description["components"]["schemas"]["ReceiptEnvelope"]
    assert envelope["properties"]["change"] == preview_shape["properties"]["change"]


def named_input(scenario, released_due_now):
    """A scenario's input with the catalogue of names from the supplied files, as the caller builds it."""
    document = json.loads(scenario_input(scenario, released_due_now))
    document["catalogue"] = catalogue_from_files()
    return json.dumps(document)


def held_to_the_shapes(description, preview_shape, answer):
    found = []
    for part in sorted(answer):
        found += faults(description, answer[part], preview_shape["properties"][part], part)
    assert found == [], "\n".join(found[:40])
    names = names_in(answer)
    assert names and all(isinstance(name, str) and name for name in names), names


@pytest.mark.parametrize("key", SCENARIOS)
def test_the_preview_of_the_contest_data_keeps_the_descriptions_shapes(description, preview_shape,
                                                                       released_due_now, key):
    scenario = FIGURES["scenarios"][key]
    answer = ok_result(ENTRY, named_input(scenario, released_due_now),
                       preview_request(scenario["preview"], scenario["shipment"]))
    held_to_the_shapes(description, preview_shape, answer)
    # Each scenario holds what it was chosen for, so the shapes of its lists and nulls are checked on data.
    change = answer["change"]
    if key == "a91_suits_every_order":
        assert change["gained"]["orders"] and change["shortages"]["continuing"]
    if key == "after_release_d988":
        assert change["lost"]["orders"] and change["lostByPart"] and change["shortages"]["closed"]
        assert change["shortages"]["opened"]
        assert all(order["shortOf"] for order in change["lost"]["orders"])
        assert change["after"]["released"]["orders"] > 0 and change["gained"]["more"] > 0
    if key == "after_release_a91_too_short":
        assert change["gained"]["orders"] == [] and change["otherChanges"]["shortToNoLastingStock"] > 0


# A hand-made input in the contest's id forms, whose second line is of a part no order waits for, so the
# line's boundaries are null.

def _uuid(number):
    return "00000000-0000-4000-8000-" + str(number).zfill(12)


def test_a_line_no_order_waits_for_keeps_the_descriptions_shapes(description, preview_shape):
    document = blank_input(FRIDAY)
    document["orders"] = [{"orderId": _uuid(order), "customerId": "CUST00" + str(order), "status": "Open",
                           "placedDate": "2026-12-01", "requestedShipDate": committed, "committedShipDate": committed}
                          for order, committed in ((1, FRIDAY), (2, "2026-12-20"))]
    document["orderLines"] = [{"lineId": order["orderId"] + "-10", "orderId": order["orderId"], "lineNumber": 10,
                               "basketId": "PROD001", "quantity": "1"} for order in document["orders"]]
    document["bom"] = [{"basketId": "PROD001", "partId": "PART001", "quantity": "1"}]
    document["lots"] = [{"lotId": "L1", "partId": "PART001", "quantity": "1", "expiry": "2027-06-01 00:00:00"}]
    document["inbound"] = [{"shipmentId": _uuid(9), "supplierId": "SUP-0001", "status": "Shipped",
                            "shipDate": "2026-12-01 09:00:00", "eta": "2026-12-13 08:00:00",
                            "requestedDelivery": "2026-12-13 00:00:00", "committedDelivery": "2026-12-14 00:00:00",
                            "lines": [{"partId": "PART001", "quantity": "2"}, {"partId": "PART002", "quantity": "3"}]}]
    document["catalogue"] = {"customers": {"CUST001": "Corner Shop", "CUST002": "Main Street Market"},
                             "baskets": {"PROD001": "Winter Basket"},
                             "parts": {"PART001": "Candy Canes (12 ct)", "PART002": "Gingerbread Men"},
                             "suppliers": {"SUP-0001": "North Pole Sweets"}}
    request = {"receiptId": "rc-1-1", "shipmentId": _uuid(9), "receivedOn": FRIDAY,
               "lines": [{"partId": "PART001", "quantity": 1, "expiryDate": "2027-05-01"},
                         {"partId": "PART002", "quantity": 3, "expiryDate": "2027-05-01"}]}
    answer = ok_result(ENTRY, json.dumps(document), json.dumps(request))
    held_to_the_shapes(description, preview_shape, answer)
    quiet = answer["lines"][1]
    assert (quiet["partId"], quiet["waitingOrders"], quiet["earliestBoundary"], quiet["everyOrderFrom"]) == (
        "PART002", 0, None, None)
    assert [order["orderId"] for order in answer["change"]["gained"]["orders"]] == [_uuid(2)]
