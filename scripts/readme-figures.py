#!/usr/bin/env python3
"""Holds every figure the README, docs/JUDGES.md, docs/INSTALL.md and the pictures' alt texts state to one list, docs/facts.json.
A picture written as a light and dark pair is one picture: its alt text is read once, from the light img.

Usage:
  scripts/readme-figures.py --write
  scripts/readme-figures.py --check [--as NAME] [--allow-waiting] FILE...

Each fact in docs/facts.json says where its value comes from: a key in tests/reference/board.json or
tests/reference/extras.json (sometimes through a small calculation over several keys), a setting's default in
docs/SETTINGS.md, or, for a figure with neither, the value as stated, marked "stated" (a fact of the build or of
the replayed humidity) or "waiting" (a platform figure not yet measured, with the visible token that stands for
it in the text). A stated fact may also name, under "equals", the fact it must equal: a figure Supply Chain
Orchestrator's Scenario Analysis stored for a run on a real start equals Contrast's own figure for the same delivery,
worked out from the reference, and the check fails when they differ.

--write reads those sources and stores each fact's value in docs/facts.json. It changes nothing else in the file.

--check reads each FILE, renders every statement that facts.json lists for it with the stored values, and fails
when a statement is not found word for word (a figure that differs, or a sentence that has gone), when a number
in the file belongs to no statement and to no entry of the file's "notFigures" list (a figure with no fact), or
when a stored value no longer equals its source (facts.json is out of date: run --write). A number is a figure in
digits or a number word from one to twenty, so "three options" needs a statement as "3 options" does. A statement
that uses a waiting fact also fails, since its figure is not yet measured, unless --allow-waiting is given for a
check of the text as it stands (job `readme` never passes it). A FILE is known by its
path from the repository root; --as NAME checks a copy, such as the listing text or a test's copy, as if it were
NAME. Exit 0 when everything holds, 1 when something does not, 2 on a usage error.

Standard library only.
"""

import argparse
import datetime
import html
import json
import re
import string
import sys
from decimal import ROUND_HALF_UP, Decimal
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FACTS = "docs/facts.json"
SOURCES = {
    "board": "tests/reference/board.json",
    "extras": "tests/reference/extras.json",
    "settings": "docs/SETTINGS.md",
}
NUMBER = re.compile(r"\d+(?:[.,:]\d+)*")
WORDS = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven",
         "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty"]
NUMBER_WORD = re.compile(r"\b(?:" + "|".join(WORDS[1:]) + r")\b", re.I)


class FactsError(Exception):
    """A fact that cannot be worked out, or a statement that names a fact that is not there."""


# ---------------------------------------------------------------- sources


def settings_defaults(text):
    """The defaults of docs/SETTINGS.md's table, by variable name.

    A row may name several variables ("`A`, `B`") with as many defaults ("`80`, `3`"); each pairs by position.
    """
    defaults = {}
    for line in text.splitlines():
        if not line.startswith("| `"):
            continue
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        names = re.findall(r"`([A-Z0-9_]+)`", cells[0])
        values = re.findall(r"`([^`]*)`", cells[1])
        if len(values) == len(names):
            for name, value in zip(names, values):
                defaults[name] = value
        elif len(names) == 1:
            defaults[names[0]] = cells[1]
    return defaults


def load_sources(root):
    loaded = {}
    for name, path in SOURCES.items():
        text = (root / path).read_text(encoding="utf-8")
        loaded[name] = settings_defaults(text) if name == "settings" else json.loads(text)
    return loaded


def step(node, part, where):
    """One step of a key path: a dictionary key, a list index, or a list item chosen by [field=value]."""
    match = re.fullmatch(r"([^\[\]]*)((?:\[[^\]]+\])*)", part)
    name, selectors = match.group(1), match.group(2)
    if name:
        if not isinstance(node, dict) or name not in node:
            raise FactsError(where + ": no key " + repr(name))
        node = node[name]
    for selector in re.findall(r"\[([^\]]+)\]", selectors):
        if not isinstance(node, list):
            raise FactsError(where + ": [" + selector + "] applied to something that is not a list")
        if "=" in selector:
            field, value = selector.split("=", 1)
            found = [item for item in node if isinstance(item, dict) and str(item.get(field)) == value]
            if len(found) != 1:
                raise FactsError(where + ": [" + selector + "] matches " + str(len(found)) + " items, not 1")
            node = found[0]
        else:
            index = int(selector)
            if index >= len(node):
                raise FactsError(where + ": index " + selector + " is past the end")
            node = node[index]
    return node


def lookup(sources, ref):
    """Reads "board:a.b[k=v].c", "extras:...", or "settings:NAME" from the loaded sources."""
    source, _, path = ref.partition(":")
    if source not in sources:
        raise FactsError(ref + ": the source is not one of " + ", ".join(SOURCES))
    if source == "settings":
        if path not in sources["settings"]:
            raise FactsError(ref + ": docs/SETTINGS.md has no default for " + path)
        return sources["settings"][path]
    node = sources[source]
    for part in re.findall(r"(?:[^.\[]|\[[^\]]*\])+", path):
        node = step(node, part, ref)
    return node


# ---------------------------------------------------------------- facts


def number(value, where):
    if isinstance(value, bool):
        raise FactsError(where + ": a true or false value is not a number")
    if isinstance(value, (int, float)):
        return value
    if isinstance(value, str) and re.fullmatch(r"-?\d+(?:\.\d+)?", value):
        return float(value) if "." in value else int(value)
    raise FactsError(where + ": " + repr(value) + " is not a number")


def as_date(value, where):
    """A date, or a date and time when the value carries one ("2027-01-01 11:05:00")."""
    if isinstance(value, str) and re.fullmatch(r"\d{4}-\d{2}-\d{2}", value):
        return datetime.date.fromisoformat(value)
    if isinstance(value, str) and re.fullmatch(r"\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}:\d{2}", value):
        return datetime.datetime.fromisoformat(value.replace(" ", "T"))
    raise FactsError(where + ": " + repr(value) + " is not a date")


def whole(value):
    """A float with no fraction becomes an int, so 3.0 reads as 3."""
    if isinstance(value, float) and value.is_integer():
        return int(value)
    return value


def count(node, where_equal, where_not):
    items = list(node.values()) if isinstance(node, dict) else list(node)
    if not where_equal and not where_not:
        return len(items)
    kept = 0
    for item in items:
        if not isinstance(item, dict):
            raise FactsError("a counted item is not an object, so it has no fields to match")
        if all(str(item.get(k)) == str(v) for k, v in (where_equal or {}).items()) and not any(
                str(item.get(k)) == str(v) for k, v in (where_not or {}).items()):
            kept += 1
    return kept


def half_up(value, places):
    quantum = Decimal(1).scaleb(-places)
    return Decimal(str(value)).quantize(quantum, rounding=ROUND_HALF_UP)


def work_out(fact_id, fact, sources, facts, done, busy):
    """The value of one fact from its sources. Operands are keys ("board:..."), other facts ("@id") or numbers."""
    if fact_id in done:
        return done[fact_id]
    if fact_id in busy:
        raise FactsError(fact_id + ": its operands refer back to it")
    busy.add(fact_id)
    where = "fact " + fact_id

    def operand(item):
        if isinstance(item, str) and item.startswith("@"):
            other = item[1:]
            if other not in facts:
                raise FactsError(where + ": no fact " + other)
            return value_of(other, facts[other], sources, facts, done, busy)
        if isinstance(item, str):
            return lookup(sources, item)
        return item

    op = fact.get("op", "key")
    args = fact.get("from")
    if op == "key":
        value = operand(args)
    elif op == "sum":
        value = sum(number(operand(a), where) for a in args)
    elif op == "total":
        node = operand(args)
        items = list(node.values()) if isinstance(node, dict) else list(node)
        field = fact.get("field")
        value = sum(number(item[field] if field else item, where) for item in items)
    elif op == "difference":
        value = number(operand(args[0]), where) - number(operand(args[1]), where)
    elif op == "quotient":
        value = whole(number(operand(args[0]), where) / number(operand(args[1]), where))
    elif op == "count":
        value = count(operand(args), fact.get("where"), fact.get("whereNot"))
    elif op == "percent":
        value = str(half_up(100 * Decimal(number(operand(args[0]), where)) / Decimal(number(operand(args[1]), where)), 1))
    elif op == "tenths":
        value = int(half_up(10 * Decimal(number(operand(args[0]), where)) / Decimal(number(operand(args[1]), where)), 0))
    elif op == "days":
        first, second = (as_date(operand(item), where) for item in args)
        first = first.date() if isinstance(first, datetime.datetime) else first
        second = second.date() if isinstance(second, datetime.datetime) else second
        value = (first - second).days
    elif op == "words":
        text = operand(args)
        if not isinstance(text, str):
            raise FactsError(where + ": " + repr(text) + " is not a name")
        value = text.replace("_", " ")
    elif op == "rank":
        items = [item for item in operand(args["list"]) if str(item.get(args["skipField"])) != args["skipValue"]]
        share = {str(item[args["idField"]]): Decimal(item[args["late"][0]] - item[args["late"][1]]) / item[args["late"][0]]
                 for item in items}
        ordered = sorted(share, key=lambda key: (-share[key], key))
        if args["id"] not in ordered:
            raise FactsError(where + ": " + args["id"] + " is not in the ranked list")
        value = ordered.index(args["id"]) + 1
    elif op == "same":
        values = {json.dumps(item.get(args["field"])) for item in operand(args["list"])}
        if len(values) != 1:
            raise FactsError(where + ": the items' " + args["field"] + " values differ: " + ", ".join(sorted(values)))
        value = json.loads(values.pop())
    else:
        raise FactsError(where + ": unknown op " + repr(op))
    if isinstance(value, (dict, list)):
        raise FactsError(where + ": the key gives a " + type(value).__name__ + ", not one value")
    busy.discard(fact_id)
    done[fact_id] = value
    return value


def tied(fact):
    return fact.get("tie", "key") in ("key", "setting")


def value_of(fact_id, fact, sources, facts, done, busy):
    if tied(fact):
        return work_out(fact_id, fact, sources, facts, done, busy)
    if "stated" not in fact:
        raise FactsError("fact " + fact_id + ": a fact with no source needs a stated value")
    return fact["stated"]


def fresh_values(facts, sources):
    done = {}
    return {fact_id: value_of(fact_id, fact, sources, facts, done, set()) for fact_id, fact in facts.items() if tied(fact)}


def unequal(facts, sources):
    """The facts whose value differs from the fact they name under "equals", each as a sentence."""
    done, problems = {}, []
    for fact_id, fact in facts.items():
        other = fact.get("equals")
        if other is None:
            continue
        if not isinstance(other, str) or not other.startswith("@") or other[1:] not in facts:
            raise FactsError("fact " + fact_id + ": equals names no fact: " + repr(other))
        mine = value_of(fact_id, fact, sources, facts, done, set())
        theirs = value_of(other[1:], facts[other[1:]], sources, facts, done, set())
        if mine != theirs:
            problems.append(FACTS + ": fact " + fact_id + " is " + json.dumps(mine) + " but fact " + other[1:]
                            + ", which it must equal, is " + json.dumps(theirs))
    return problems


# ---------------------------------------------------------------- statements


class Render(string.Formatter):
    """Fills a statement's {fact} fields. Format specs: "," for thousands; "w" or "W" for a number in words;
    a date spec of strftime codes ("%a %-d %b %Y"), where %-d is the day with no leading zero; ".8" for the first
    eight characters of an id; "token" for a waiting fact's visible token; "no" for a count the text says as "no"
    ("leave no ready order short"): 0 gives "no" and any other count its digits, so the words stop being found once
    the count is not 0."""

    def __init__(self, facts):
        super().__init__()
        self.facts = facts

    def get_value(self, key, args, kwargs):
        if key not in self.facts:
            raise FactsError("a statement names " + repr(key) + ", which is no fact")
        fact = self.facts[key]
        if fact.get("tie") == "waiting" and "stated" not in fact:
            return fact["token"]
        if "value" not in fact and "stated" not in fact:
            raise FactsError("fact " + key + " has no stored value: run --write")
        return fact["value"] if tied(fact) else fact["stated"]

    def get_field(self, field_name, args, kwargs):
        return self.get_value(field_name, args, kwargs), field_name

    def format_field(self, value, spec):
        if spec == "token":
            return str(value)
        if spec == "no":
            value = number(value, "a count said as no")
            return "no" if value == 0 else str(value)
        if spec in ("w", "W"):
            value = number(value, "a number in words")
            if not isinstance(value, int) or not 0 <= value < len(WORDS):
                raise FactsError(repr(value) + " has no word form here")
            word = WORDS[value]
            return word.capitalize() if spec == "W" else word
        if "%" in spec:
            date = as_date(value, "a date field")
            return date.strftime(spec.replace("%-d", str(date.day)))
        if spec == ",":
            return format(number(value, "a number field"), ",")
        return format(value, spec)


# The dark twin of a picture written as a light and dark pair: an img whose address ends #gh-dark-mode-only. A pair is
# one picture, so its alt text is read once, from the light img; tests/readme/check-readme-links.py holds the twin's
# alt text to the light one's.
DARK_TWIN = re.compile(r"""<img\b(?:"[^"]*"|'[^']*'|[^'">])*?\ssrc\s*=\s*"[^"]*#gh-dark-mode-only"(?:"[^"]*"|'[^']*'|[^'">])*>""",
                       re.I)


def normalise(text):
    """The text as a reader meets it: HTML comments left out, entities decoded, every run of white space one space."""
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<!--.*?-->", " ", text, flags=re.S)))


def boundary_ok(text, start, end, said):
    before = text[start - 1] if start > 0 else " "
    after = text[end] if end < len(text) else " "
    if said[:1].isalnum() and before.isalnum():
        return False
    if said[-1:].isalnum() and after.isalnum():
        return False
    return True


def find_all(text, said):
    spans, start = [], 0
    while True:
        at = text.find(said, start)
        if at < 0:
            return spans
        if boundary_ok(text, at, at + len(said), said):
            spans.append((at, at + len(said)))
        start = at + 1


def check_text(name, raw, facts_file):
    """The problems of one file's text, checked as `name`. Returns a list of sentences."""
    problems = []
    text = normalise(DARK_TWIN.sub(" ", raw))
    render = Render(facts_file["facts"])
    statements = [s for s in facts_file["statements"] if name in s["in"]]
    if not statements:
        return [name + ": facts.json lists no statement for this file"]
    covered = []
    for statement in statements:
        said = normalise(render.format(statement["say"]))
        spans = find_all(text, said)
        if not spans:
            problems.append(name + ": not found word for word: \"" + said + "\"")
        covered.extend(spans)
    for pattern in facts_file.get("notFigures", {}).get(name, []):
        covered.extend(m.span() for m in re.finditer(pattern["pattern"], text))
    for match in sorted(list(NUMBER.finditer(text)) + list(NUMBER_WORD.finditer(text)), key=lambda m: m.start()):
        if not any(start <= match.start() and match.end() <= end for start, end in covered):
            context = text[max(0, match.start() - 40):match.end() + 40]
            problems.append(name + ": the figure " + match.group() + " belongs to no statement: \"..." + context + "...\"")
    return problems


def waiting_used(name, facts_file):
    """The waiting facts the statements of one file use, each with what it waits for."""
    facts = facts_file["facts"]
    used = set()
    for statement in facts_file["statements"]:
        if name in statement["in"]:
            used.update(field.split(".")[0].split("[")[0] for _, field, _, _ in string.Formatter().parse(statement["say"])
                        if field)
    return sorted((fact_id, facts[fact_id].get("by", "")) for fact_id in used
                  if fact_id in facts and facts[fact_id].get("tie") == "waiting")


# ---------------------------------------------------------------- commands


def read_facts(root):
    return json.loads((root / FACTS).read_text(encoding="utf-8"))


def write(root):
    facts_file = read_facts(root)
    values = fresh_values(facts_file["facts"], load_sources(root))
    for fact_id, value in values.items():
        facts_file["facts"][fact_id]["value"] = value
    text = json.dumps(facts_file, indent=2, ensure_ascii=False) + "\n"
    (root / FACTS).write_text(text, encoding="utf-8")
    print("readme-figures: wrote " + FACTS + ": " + str(len(values)) + " facts from their sources, "
          + str(len(facts_file["facts"]) - len(values)) + " stated")
    return 0


def check(root, files, as_name, allow_waiting=False):
    facts_file = read_facts(root)
    problems = []
    values = fresh_values(facts_file["facts"], load_sources(root))
    for fact_id, value in values.items():
        stored = facts_file["facts"][fact_id].get("value")
        if stored != value or type(stored) is not type(value):
            problems.append(FACTS + ": fact " + fact_id + " is stored as " + json.dumps(stored) + " but its source gives "
                            + json.dumps(value) + " (run scripts/readme-figures.py --write)")
    problems.extend(unequal(facts_file["facts"], load_sources(root)))
    for path in files:
        file_path = Path(path)
        if not file_path.is_absolute():
            file_path = root / path if (root / path).exists() else Path.cwd() / path
        name = as_name or file_path.resolve().relative_to(root).as_posix()
        problems.extend(check_text(name, file_path.read_text(encoding="utf-8"), facts_file))
        if not allow_waiting:
            problems.extend(name + ": uses " + fact_id + ", which is waiting to be measured (" + by + ")"
                            for fact_id, by in waiting_used(name, facts_file))
    for problem in problems:
        print("readme-figures: " + problem)
    waiting = sorted(fact_id for fact_id, fact in facts_file["facts"].items() if fact.get("tie") == "waiting")
    if waiting:
        print("readme-figures: waiting to be measured: " + ", ".join(waiting))
    if problems:
        print("readme-figures: " + str(len(problems)) + " problem(s)")
        return 1
    print("readme-figures: every figure holds in " + ", ".join(files))
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--write", action="store_true", help="store each fact's value from its source in " + FACTS)
    mode.add_argument("--check", nargs="+", metavar="FILE", help="hold each FILE to " + FACTS)
    parser.add_argument("--as", dest="as_name", metavar="NAME", help="check the FILE as if it were NAME")
    parser.add_argument("--allow-waiting", action="store_true", help="let statements use facts not yet measured")
    parser.add_argument("--root", type=Path, default=ROOT, help=argparse.SUPPRESS)
    args = parser.parse_args(argv)
    root = args.root.resolve()
    if args.write and (args.as_name or args.allow_waiting):
        parser.error("--as and --allow-waiting go with --check")
    try:
        if args.write:
            return write(root)
        return check(root, args.check, args.as_name, args.allow_waiting)
    except (FactsError, OSError, ValueError, KeyError, TypeError) as error:
        print("readme-figures: " + type(error).__name__ + ": " + str(error))
        return 2


if __name__ == "__main__":
    sys.exit(main())
