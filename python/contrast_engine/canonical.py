"""Canonical JSON and the digests that need no plan.

canonical() is the one serialisation of a document. Every digest and every
result of the engine goes through it, and so does every caller outside the
engine. No other module calls hashlib or json.dumps on a document.

This module imports nothing of the package.
"""

import hashlib
import json


class CanonicalError(ValueError):
    """A value that canonical JSON refuses: a float, NaN, infinity or a non-JSON type."""


RULES_FIELDS = ("overdueBasis", "planningDate", "priorityRule", "shelfLifeDays", "timeZone")


def _check(value, path):
    if value is None or isinstance(value, (str, int)):
        return
    if isinstance(value, float):
        raise CanonicalError("float at " + path)
    if isinstance(value, dict):
        for key, item in value.items():
            if not isinstance(key, str):
                raise CanonicalError("key that is not a string at " + path)
            _check(item, path + "." + key)
        return
    if isinstance(value, (list, tuple)):
        for index, item in enumerate(value):
            _check(item, path + "[" + str(index) + "]")
        return
    raise CanonicalError(type(value).__name__ + " at " + path)


def canonical(obj):
    """Return the canonical JSON of obj as UTF-8 bytes.

    Keys sorted by code point, no white space, integers as integers, strings
    as given. A float (1.5 as much as NaN) anywhere in obj is refused with
    CanonicalError, as is any value that is not JSON.
    """
    _check(obj, "$")
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False, allow_nan=False).encode("utf-8")


def canonical_text(obj):
    """Return the canonical JSON of obj as a str: the form every entry point returns."""
    return canonical(obj).decode("utf-8")


def _refuse_number(text):
    raise CanonicalError("number with a fraction or an exponent: " + text)


def _refuse_constant(text):
    raise CanonicalError("not JSON: " + text)


def canonical_json(text):
    """Parse a JSON text and return its canonical JSON as a str.

    A number written with a fraction or an exponent, NaN and Infinity are
    refused with CanonicalError, and so is a text that is not JSON, an
    integer too long to write, a lone surrogate or nesting too deep.
    """
    try:
        obj = json.loads(text, parse_float=_refuse_number, parse_constant=_refuse_constant)
        return canonical_text(obj)
    except CanonicalError:
        raise
    except (ValueError, RecursionError) as error:
        raise CanonicalError("not canonical JSON: " + type(error).__name__) from None


def digest(obj):
    """SHA-256, lower-case hex, of the canonical JSON of obj."""
    return hashlib.sha256(canonical(obj)).hexdigest()


def digest_json(text):
    """SHA-256, lower-case hex, of the canonical JSON of a JSON text (refusals as canonical_json)."""
    return hashlib.sha256(canonical_json(text).encode("utf-8")).hexdigest()


def inputs_hash(document):
    """inputsHash: the digest of the normalised engine input without its catalogue.

    document is the normalised input the model returns: dates as YYYY-MM-DD,
    date-times as YYYY-MM-DD hh:mm:ss, quantities and schema integers as int.
    """
    return digest({key: value for key, value in document.items() if key != "catalogue"})


def rule_names(settings):
    """The names of the rule settings in force, sorted: RULES_FIELDS, and shelfLifeLastDay when it is "too_soon".

    The reading "counts" is never named, so that what is made with it is what was made before that setting
    existed.
    """
    names = RULES_FIELDS
    if settings.get("shelfLifeLastDay", "counts") != "counts":
        names = names + ("shelfLifeLastDay",)
    return tuple(sorted(names))


def rules_hash(settings, engine_version):
    """rulesHash: the digest of the five rule settings and the engine's version.

    shelfLifeLastDay joins them only when it is "too_soon": with "counts" the digest is the one plans had before
    the setting existed, so a stored plan keeps its rules hash.
    """
    rules = {name: settings[name] for name in rule_names(settings)}
    rules["engineVersion"] = engine_version
    return digest(rules)
