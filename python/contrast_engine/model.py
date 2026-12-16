"""The engine's input: quantities, dates, duplicate ids and normalisation.

Every quantity is read by read_quantity(), here and in every other module,
and by every caller outside the engine. No step uses a binary float: a JSON
number is kept as its token text and read with int or decimal.Decimal.
"""

import collections
import datetime
import decimal
import json
import re

from . import canonical

MISSING_QUANTITY = "missing_quantity"
NOT_A_NUMBER = "not_a_number"
NEGATIVE_QUANTITY = "negative_quantity"
FRACTIONAL_QUANTITY = "fractional_quantity"

QUANTITY_PATTERN = re.compile(r"-?(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)")

# The bound on a quantity, decided on the text as written, before any pattern
# match, int() or Decimal call, so that a short token such as 1e1000000 cannot
# make the reader build a huge number: a string or a JSON number token longer
# than 40 characters, or a JSON number whose written exponent is above 40 in
# absolute value, is not_a_number. A token within the bound is read whatever
# its value's normalised exponent: 1.5e-40 is fractional_quantity.
QUANTITY_MAX_LENGTH = 40
QUANTITY_MAX_EXPONENT = 40

QuantityReading = collections.namedtuple("QuantityReading", ["value", "code"])
QuantityReading.__doc__ = """The reading of one quantity.

value is the quantity as an int, or None when the value breaks a rule.
code is None for a quantity, else the data error code it raises.
"""


class JSONNumber:
    """A number token of the input text: its text exactly as received and its value.

    value is an int (a token with no fraction and no exponent), a
    decimal.Decimal, or None when the token is outside the bound on a quantity.
    """

    __slots__ = ("text", "value")

    def __init__(self, text):
        self.text = text
        self.value = _token_value(text)

    def __repr__(self):
        return "JSONNumber(" + repr(self.text) + ")"


def _exponent_too_large(exponent):
    """Whether a written exponent (its digits, with any sign) is above the bound, from its text alone."""
    digits = exponent.lstrip("+-").lstrip("0")
    limit = str(QUANTITY_MAX_EXPONENT)
    return len(digits) > len(limit) or (len(digits) == len(limit) and digits > limit)


def _token_value(text):
    if len(text) > QUANTITY_MAX_LENGTH:
        return None
    mantissa, _, exponent = text.lower().partition("e")
    if exponent and _exponent_too_large(exponent):
        return None
    if exponent or "." in mantissa:
        return decimal.Decimal(text)
    return int(text)


def _int_too_long(value):
    sign = 1 if value < 0 else 0
    return abs(value) >= 10 ** (QUANTITY_MAX_LENGTH - sign)


def _decimal_too_long(number):
    if not number.is_finite():
        return False
    sign, digits, exponent = number.as_tuple()
    return len(digits) + sign > QUANTITY_MAX_LENGTH or abs(exponent) > QUANTITY_MAX_EXPONENT


def _from_decimal(number, within_bound=False):
    """within_bound: the number was read from text already inside the bound, so only its value is judged."""
    if not number.is_finite() or (not within_bound and _decimal_too_long(number)):
        return QuantityReading(None, NOT_A_NUMBER)
    if number < 0:
        return QuantityReading(None, NEGATIVE_QUANTITY)
    if number != number.to_integral_value():
        return QuantityReading(None, FRACTIONAL_QUANTITY)
    return QuantityReading(int(number), None)


def read_quantity(value):
    """Read one quantity: a whole number, not negative, written in one of the accepted forms.

    value is a str (a file or SQL value), a JSONNumber (a number token of the
    input), an int, a decimal.Decimal or None. Returns a QuantityReading:
    "480.0" gives (480, None), "12.5" (None, "fractional_quantity"),
    "-1.5" (None, "negative_quantity"), "+1" or "" (None, "not_a_number"),
    None (None, "missing_quantity"). Nothing is trimmed. A string or token
    longer than 40 characters, or a token with a written exponent above 40 in
    absolute value, is (None, "not_a_number") before it is read at all; the
    bound is decided on the text as written only. Any
    other type (bool among them) raises TypeError: it is a caller's fault,
    not data.
    """
    if value is None:
        return QuantityReading(None, MISSING_QUANTITY)
    if isinstance(value, bool):
        raise TypeError("a quantity cannot be a bool")
    if isinstance(value, JSONNumber):
        if value.value is None:
            return QuantityReading(None, NOT_A_NUMBER)
        if isinstance(value.value, decimal.Decimal):
            return _from_decimal(value.value, within_bound=True)
        return read_quantity(value.value)
    if isinstance(value, int):
        if _int_too_long(value):
            return QuantityReading(None, NOT_A_NUMBER)
        if value < 0:
            return QuantityReading(None, NEGATIVE_QUANTITY)
        return QuantityReading(value, None)
    if isinstance(value, decimal.Decimal):
        return _from_decimal(value)
    if isinstance(value, str):
        if len(value) > QUANTITY_MAX_LENGTH or QUANTITY_PATTERN.fullmatch(value) is None:
            return QuantityReading(None, NOT_A_NUMBER)
        return _from_decimal(decimal.Decimal(value), within_bound=True)
    raise TypeError("a quantity cannot be a " + type(value).__name__)


# The input document: parse, schema, read and check, normalise.

SCHEMA_ID = "contrast-engine-input/1"

INVALID_DATE = "invalid_date"
DUPLICATE_ID = "duplicate_id"

# The top-level required keys in the schema's order, which is also the order of the tables in errors.
TABLES = ("schemaVersion", "settings", "orders", "orderLines", "shipmentLines", "bom", "lots",
          "inbound", "deliveries", "releases", "reservations", "receipts")
ERROR_TABLES = TABLES[1:]

DATE_PATTERN = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}")
DATEISH_PATTERN = re.compile(
    r"([0-9]{4})-([0-9]{2})-([0-9]{2})(?:[ T]([0-9]{2}):([0-9]{2}):([0-9]{2})(?:\.[0-9]{1,9})?Z?)?"
)


class InputNotJSON(ValueError):
    """The input is not JSON (NaN and Infinity included), or an object in it holds one key twice."""


class SchemaError(ValueError):
    """The input breaks the input schema: a wrapper fault, answered as server_error."""


ModelResult = collections.namedtuple("ModelResult", ["errors", "document", "catalogue", "received"],
                                     defaults=(None,))
ModelResult.__doc__ = """What read() returns.

errors: the list of data error items, sorted by table, id, field, code and
value; empty when the input breaks no rule of the model.
document: the input without its catalogue, every quantity and schema integer
an int and every date read. With no errors it is normalised (every array
sorted by its key); with errors, a value that broke a rule keeps its received
form (a JSON number as its JSONNumber) and nothing is sorted.
catalogue: the catalogue object, or None when the input has none.
received: the parsed document as it was received, before any value was read
(a JSON number as its JSONNumber, strings as given), so that a later check can
echo a value exactly as it was written; None when the result was made without it.
"""


# Schema nodes of the input document. Each node is a dict of the keywords it uses.

_ID = {"type": ("string",), "minLength": 1, "maxLength": 200}
_ID_OR_NULL = {"type": ("string", "null"), "maxLength": 200}
_DATE = {"type": ("string",), "pattern": DATE_PATTERN}
_DATEISH = {"type": ("string", "null")}
_DATETIMEISH = {"type": ("string", "null")}
# A number token outside the bound passes as a quantity here, so that the reader answers not_a_number.
_QTY = {"oneOf": ({"type": ("integer",)}, {"type": ("string",)}, {"type": ("null",)}, {"type": ("long number",)})}
_NAMES = {"type": ("object",), "additionalProperties": {"type": ("string",)}}
_STRING_OR_NULL = {"type": ("string", "null")}


def _object(required, properties):
    return {"type": ("object",), "additionalProperties": False, "required": required, "properties": properties}


def _array(items, min_items=None):
    node = {"type": ("array",), "items": items}
    if min_items is not None:
        node["minItems"] = min_items
    return node


SCHEMA = _object(
    TABLES,
    {
        "schemaVersion": {"const": SCHEMA_ID},
        "settings": _object(
            ("planningDate", "shelfLifeDays", "priorityRule", "overdueBasis", "timeZone"),
            {
                "planningDate": _DATE,
                "shelfLifeDays": {"type": ("integer",), "minimum": 0, "maximum": 365},
                "priorityRule": {"enum": ("committed_placed_id", "requested_placed_id")},
                "overdueBasis": {"enum": ("past_committed", "past_eta")},
                "timeZone": {"type": ("string",), "minLength": 1},
                "shelfLifeLastDay": {"enum": ("counts", "too_soon")},
            },
        ),
        "orders": _array(_object(
            ("orderId", "customerId", "status", "placedDate", "requestedShipDate", "committedShipDate"),
            {"orderId": _ID, "customerId": _ID_OR_NULL, "status": _STRING_OR_NULL, "placedDate": _DATEISH,
             "requestedShipDate": _DATEISH, "committedShipDate": _DATEISH},
        )),
        "orderLines": _array(_object(
            ("lineId", "orderId", "lineNumber", "basketId", "quantity"),
            {"lineId": _ID, "orderId": _ID, "lineNumber": {"type": ("integer",)}, "basketId": _ID, "quantity": _QTY},
        )),
        "shipmentLines": _array(_object(
            ("shipmentLineId", "orderLineId", "quantity"),
            {"shipmentLineId": _ID, "orderLineId": _ID, "quantity": _QTY},
        )),
        "bom": _array(_object(
            ("basketId", "partId", "quantity"),
            {"basketId": _ID, "partId": _ID, "quantity": _QTY},
        )),
        "lots": _array(_object(
            ("lotId", "partId", "quantity", "expiry"),
            {"lotId": _ID, "partId": _ID, "quantity": _QTY, "expiry": _DATETIMEISH},
        )),
        "inbound": _array(_object(
            ("shipmentId", "supplierId", "status", "shipDate", "eta", "requestedDelivery", "committedDelivery", "lines"),
            {"shipmentId": _ID, "supplierId": _ID_OR_NULL, "status": _STRING_OR_NULL, "shipDate": _DATETIMEISH,
             "eta": _DATETIMEISH, "requestedDelivery": _DATETIMEISH, "committedDelivery": _DATETIMEISH,
             "lines": _array(_object(("partId", "quantity"), {"partId": _ID, "quantity": _QTY}))},
        )),
        "deliveries": _array(_object(
            ("shipmentId", "supplierId", "deliveredAt", "requestedDelivery", "committedDelivery"),
            {"shipmentId": _ID, "supplierId": _ID, "deliveredAt": _DATETIMEISH, "requestedDelivery": _DATETIMEISH,
             "committedDelivery": _DATETIMEISH},
        )),
        "releases": _array(_object(
            ("releaseId", "orderIds"),
            {"releaseId": _ID, "orderIds": _array(_ID, min_items=1)},
        )),
        "reservations": _array(_object(
            ("releaseId", "orderId", "lotId", "quantity"),
            {"releaseId": _ID, "orderId": _ID, "lotId": _ID, "quantity": _QTY},
        )),
        "receipts": _array(_object(
            ("receiptId", "shipmentId", "kind", "receivedOn", "lines"),
            {"receiptId": _ID, "shipmentId": _ID_OR_NULL, "kind": {"enum": ("dock", "simulated")},
             "receivedOn": _DATE,
             "lines": _array(_object(
                 ("partId", "quantity", "expiryDate"),
                 {"partId": _ID, "quantity": _QTY, "expiryDate": _DATEISH},
             ), min_items=1)},
        )),
        "catalogue": {
            "type": ("object",),
            "additionalProperties": False,
            "properties": {"customers": _NAMES, "baskets": _NAMES, "parts": _NAMES, "suppliers": _NAMES},
        },
    },
)


def _number(value):
    """The numeric value of value: a JSONNumber's value, else value itself."""
    return value.value if isinstance(value, JSONNumber) else value


def _is_integer(value):
    value = _number(value)
    if isinstance(value, bool):
        return False
    if isinstance(value, int):
        return True
    return isinstance(value, decimal.Decimal) and value.is_finite() and value == value.to_integral_value()


def _integer(value):
    """A schema integer that passed the schema, as an int."""
    return int(_number(value))


def _has_type(value, name):
    if name == "null":
        return value is None
    if name == "string":
        return isinstance(value, str)
    if name == "integer":
        return _is_integer(value)
    if name == "object":
        return isinstance(value, dict)
    if name == "array":
        return isinstance(value, list)
    if name == "long number":
        return isinstance(value, JSONNumber) and value.value is None
    raise ValueError("unknown schema type " + name)


def _safe_key(name):
    """A key from the input as path text that always encodes: non-ASCII escaped."""
    return name.encode("ascii", "backslashreplace").decode("ascii")


def _check(value, node, path):
    """Raise SchemaError at the first keyword of node that value breaks."""
    if "oneOf" in node:
        matched = 0
        for branch in node["oneOf"]:
            try:
                _check(value, branch, path)
            except SchemaError:
                continue
            matched += 1
        if matched != 1:
            raise SchemaError(path + ": matches " + str(matched) + " branches of oneOf")
    if "const" in node and not (isinstance(value, str) and value == node["const"]):
        raise SchemaError(path + ": not the constant")
    if "enum" in node and not (isinstance(value, str) and value in node["enum"]):
        raise SchemaError(path + ": not one of the enumerated values")
    if "type" in node and not any(_has_type(value, name) for name in node["type"]):
        raise SchemaError(path + ": not of type " + "/".join(node["type"]))
    if isinstance(value, str):
        if len(value) < node.get("minLength", 0):
            raise SchemaError(path + ": shorter than minLength")
        if "maxLength" in node and len(value) > node["maxLength"]:
            raise SchemaError(path + ": longer than maxLength")
        if "pattern" in node and node["pattern"].fullmatch(value) is None:
            raise SchemaError(path + ": does not match the pattern")
    if _is_integer(value):
        if "minimum" in node and _number(value) < node["minimum"]:
            raise SchemaError(path + ": below the minimum")
        if "maximum" in node and _number(value) > node["maximum"]:
            raise SchemaError(path + ": above the maximum")
    if isinstance(value, list):
        if len(value) < node.get("minItems", 0):
            raise SchemaError(path + ": fewer items than minItems")
        if "items" in node:
            for index, item in enumerate(value):
                _check(item, node["items"], path + "[" + str(index) + "]")
    if isinstance(value, dict):
        properties = node.get("properties", {})
        for name in node.get("required", ()):
            if name not in value:
                raise SchemaError(path + ": lacks " + name)
        extra = node.get("additionalProperties", True)
        for name in sorted(value):
            if name in properties:
                _check(value[name], properties[name], path + "." + name)
            elif extra is False:
                raise SchemaError(path + ": has a key that is not allowed")
            elif isinstance(extra, dict):
                _check(value[name], extra, path + "." + _safe_key(name))


def _refuse_constant(text):
    raise InputNotJSON("not JSON: " + text)


def _object_without_duplicates(pairs):
    # The wrapper builds the document, so a key given twice is our fault, never the data's:
    # refuse the document rather than let one of the two values win.
    out = {}
    for key, value in pairs:
        if key in out:
            raise InputNotJSON("not JSON: an object holds one key twice")
        out[key] = value
    return out


def parse(text):
    """Parse the input text with every number kept as a JSONNumber, and no float.

    NaN, Infinity, a text that is not JSON, nesting too deep for the parser
    and an object holding one key twice, at any depth, raise InputNotJSON.
    """
    try:
        return json.loads(text, parse_int=JSONNumber, parse_float=JSONNumber, parse_constant=_refuse_constant,
                          object_pairs_hook=_object_without_duplicates)
    except json.JSONDecodeError as error:
        raise InputNotJSON("not JSON at line " + str(error.lineno) + " column " + str(error.colno)) from None
    except RecursionError:
        raise InputNotJSON("not JSON: nested too deep") from None


def check_schema(document):
    """Raise SchemaError when document breaks the input schema."""
    _check(document, SCHEMA, "$")


# Dates: a date, or a date and a time of day, written as the grammar below allows.

def _real_date(year, month, day):
    try:
        datetime.date(int(year), int(month), int(day))
    except ValueError:
        return False
    return True


def read_date(value):
    """Read a dateish value: (YYYY-MM-DD, True), (None, True) for null, (None, False) when it is refused."""
    reading = read_datetime(value)
    if reading[0] is None:
        return reading
    return reading[0][:10], True


def read_datetime(value):
    """Read a datetimeish value: (YYYY-MM-DD hh:mm:ss, True), (None, True) for null, (None, False) when refused.

    A fraction of a second and a Z after a time are accepted and dropped; a
    date alone is 00:00:00 that day.
    """
    if value is None:
        return None, True
    match = DATEISH_PATTERN.fullmatch(value)
    if match is None:
        return None, False
    year, month, day, hour, minute, second = match.groups()
    if not _real_date(year, month, day):
        return None, False
    if hour is None:
        return value[:10] + " 00:00:00", True
    if int(hour) > 23 or int(minute) > 59 or int(second) > 59:
        return None, False
    return value[:10] + " " + hour + ":" + minute + ":" + second, True


def read_calendar_date(value):
    """Check a $defs.date value (already YYYY-MM-DD by the schema) as a real calendar date: (value, ok)."""
    if not _real_date(value[0:4], value[5:7], value[8:10]):
        return None, False
    return value, True


# Read and check every quantity, date and id of the input.

# For each table with one id field: that field. bom and reservations have compound keys:
# a repeated reservation key is a duplicate id (below), a repeated bom key is left to the rules.
ID_FIELDS = {
    "orders": "orderId",
    "orderLines": "lineId",
    "shipmentLines": "shipmentLineId",
    "lots": "lotId",
    "inbound": "shipmentId",
    "deliveries": "shipmentId",
    "releases": "releaseId",
    "receipts": "receiptId",
}
KEY_FIELDS = dict({table: (field,) for table, field in ID_FIELDS.items()},
                  bom=("basketId", "partId"), reservations=("releaseId", "orderId", "lotId"))

QUANTITY_FIELDS = {
    "orderLines": ("quantity",),
    "shipmentLines": ("quantity",),
    "bom": ("quantity",),
    "lots": ("quantity",),
    "reservations": ("quantity",),
}
DATE_FIELDS = {
    "orders": ("placedDate", "requestedShipDate", "committedShipDate"),
}
DATETIME_FIELDS = {
    "lots": ("expiry",),
    "inbound": ("shipDate", "eta", "requestedDelivery", "committedDelivery"),
    "deliveries": ("deliveredAt", "requestedDelivery", "committedDelivery"),
}
INTEGER_FIELDS = {
    "orderLines": ("lineNumber",),
}


def _as_text(value):
    """A received value as the text an error item echoes: a JSON number exactly as its token was written."""
    if value is None or isinstance(value, str):
        return value
    if isinstance(value, JSONNumber):
        return value.text
    return str(value)


def _row_key(table, row):
    return "/".join(row[field] for field in KEY_FIELDS[table])


class _Reader:
    def __init__(self):
        self.errors = []

    def breach(self, code, table, row_id, field, value):
        self.errors.append({"code": code, "table": table, "id": row_id, "field": field, "value": _as_text(value)})

    def quantity(self, table, row_id, field, value):
        reading = read_quantity(value)
        if reading.code is not None:
            self.breach(reading.code, table, row_id, field, value)
            return value
        return reading.value

    def dated(self, reader, table, row_id, field, value):
        text, ok = reader(value)
        if not ok:
            self.breach(INVALID_DATE, table, row_id, field, value)
            return value
        return text


def _error_order(item):
    def text(value):
        return (0, "") if value is None else (1, value)
    return (ERROR_TABLES.index(item["table"]), text(item["id"]), text(item["field"]), item["code"], text(item["value"]))


def _read_rows(reader, table, rows):
    out = []
    for row in rows:
        row = dict(row)
        row_id = _row_key(table, row)
        for field in QUANTITY_FIELDS.get(table, ()):
            row[field] = reader.quantity(table, row_id, field, row[field])
        for field in DATE_FIELDS.get(table, ()):
            row[field] = reader.dated(read_date, table, row_id, field, row[field])
        for field in DATETIME_FIELDS.get(table, ()):
            row[field] = reader.dated(read_datetime, table, row_id, field, row[field])
        for field in INTEGER_FIELDS.get(table, ()):
            row[field] = _integer(row[field])
        if table == "inbound":
            row["lines"] = [
                dict(line, quantity=reader.quantity(
                    table, row_id, "lines." + line["partId"] + ".quantity", line["quantity"]))
                for line in row["lines"]
            ]
        if table == "receipts":
            row["receivedOn"] = reader.dated(read_calendar_date, table, row_id, "receivedOn", row["receivedOn"])
            lines = []
            for line in row["lines"]:
                prefix = "lines." + line["partId"] + "."
                lines.append(dict(
                    line,
                    quantity=reader.quantity(table, row_id, prefix + "quantity", line["quantity"]),
                    expiryDate=reader.dated(read_date, table, row_id, prefix + "expiryDate", line["expiryDate"]),
                ))
            row["lines"] = lines
        if table == "releases":
            row["orderIds"] = list(row["orderIds"])
        out.append(row)
    if table in ID_FIELDS:
        field = ID_FIELDS[table]
        counts = collections.Counter(row[field] for row in rows)
        for row_id in sorted(row_id for row_id, count in counts.items() if count > 1):
            reader.breach(DUPLICATE_ID, table, row_id, field, row_id)
    if table == "reservations":
        # A reservation is keyed by its release, order and lot together. The key is
        # compared as the three values, never as the joined text an item prints.
        counts = collections.Counter(tuple(row[field] for field in KEY_FIELDS[table]) for row in rows)
        for key in sorted(key for key, count in counts.items() if count > 1):
            reader.breach(DUPLICATE_ID, table, "/".join(key), "lotId", key[-1])
    return out


def _read_settings(reader, settings):
    settings = dict(settings)
    settings["planningDate"] = reader.dated(read_calendar_date, "settings", None, "planningDate", settings["planningDate"])
    settings["shelfLifeDays"] = _integer(settings["shelfLifeDays"])
    # The reading "counts" is left out, so that an input which names it reads, and hashes, as one written before the
    # setting existed.
    if settings.get("shelfLifeLastDay") == "counts":
        del settings["shelfLifeLastDay"]
    return settings


# Normalisation: every array sorted by its key. After the key, a row's canonical
# form breaks any tie, so that the order of the input never shows in the result.

def _sorted(rows, key_fields):
    return sorted(rows, key=lambda row: (tuple(row[field] for field in key_fields), canonical.canonical(row)))


def normalise(document):
    """Sort every array of a read document by its key. Returns a new document."""
    out = dict(document)
    for table in ERROR_TABLES[1:]:
        rows = [dict(row) for row in document[table]]
        if table == "inbound":
            for row in rows:
                row["lines"] = _sorted(row["lines"], ("partId", "quantity"))
        if table == "receipts":
            for row in rows:
                row["lines"] = _sorted(row["lines"], ("partId",))
        if table == "releases":
            for row in rows:
                row["orderIds"] = sorted(row["orderIds"])
        out[table] = _sorted(rows, KEY_FIELDS[table])
    return out


def read_document(document):
    """Read and check a parsed document that passed the schema.

    Returns a ModelResult. Raises nothing for data: every bad quantity, bad
    date and duplicate id in the whole input is an item of errors.
    """
    reader = _Reader()
    catalogue = document.get("catalogue")
    out = {"schemaVersion": document["schemaVersion"], "settings": _read_settings(reader, document["settings"])}
    for table in ERROR_TABLES[1:]:
        out[table] = _read_rows(reader, table, document[table])
    errors = sorted(reader.errors, key=_error_order)
    if not errors:
        out = normalise(out)
    return ModelResult(errors, out, catalogue, document)


def read(text):
    """Parse, check the schema, read and check, then normalise the input text.

    Raises InputNotJSON or SchemaError (both answered as server_error);
    otherwise returns the ModelResult of read_document().
    """
    document = parse(text)
    check_schema(document)
    return read_document(document)
