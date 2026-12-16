"""The same input always gives the same plan, byte for byte, whatever the clock says.

The plan of the Friday snapshot is computed in fresh child processes: two with the clock as it
is and two with the process clock set to another day, each with its own hash seed, and one
started with an empty environment. Reversed and shuffled input arrays give the same bytes, and
the package's syntax tree shows no clock read and no import of iris.

The engine reads no file either: its syntax tree holds no way to open one or to find its own
place on disk, and a copy of the package alone, run from an empty folder outside the
repository, gives the same plan.
"""

import ast
import json
import random
import shutil
import subprocess
import sys

import pytest

from conftest import FRIDAY, PYTHON_DIR, build_input

PACKAGE = PYTHON_DIR / "contrast_engine"
# The two other days the acceptance checks set the process clock to.
CLOCK_DAYS = ("2026-11-27", "2027-03-01")
AS_IS = "as-is"
REFUSED_IMPORTS = ("time", "iris")
REFUSED_CALLS = ("now", "today", "utcnow", "monotonic", "perf_counter")
# Modules that read files, the environment, the command line or other processes, or load code
# from a path. The engine needs none of them.
REFUSED_FILE_IMPORTS = ("io", "os", "pathlib", "shutil", "importlib", "sys", "glob", "tempfile", "subprocess",
                        "codecs", "fileinput", "linecache", "pkgutil", "runpy", "builtins", "zipfile", "zipimport",
                        "tarfile", "socket", "urllib", "http")
# Names that open a file, give the package's own place on disk, or run code given as text.
REFUSED_FILE_NAMES = ("open", "__file__", "__import__", "__builtins__", "__loader__", "__spec__", "__path__",
                      "eval", "exec", "compile")
# Methods that open or read a file through a path object.
REFUSED_FILE_ATTRIBUTES = ("open", "read_text", "read_bytes")
CHILD_TIMEOUT_SECONDS = 300

# The child: set the clock first when asked and prove it took, then import the engine, plan the
# input read from stdin, and write one header line and plan_json's answer to stdout. It writes no
# file. Its arguments: the folder that holds contrast_engine, and a day or "as-is".
CHILD = r'''
import json
import sys

sys.dont_write_bytecode = True
python_dir, day = sys.argv[1], sys.argv[2]
assert "contrast_engine" not in sys.modules
header = {"day": day, "hash": hash("contrast-plan")}
if day != "as-is":
    import calendar
    import datetime
    import time

    year, month, date_of_month = (int(part) for part in day.split("-"))
    real_date, real_datetime = datetime.date, datetime.datetime
    seconds = calendar.timegm(real_datetime(year, month, date_of_month, 12, 0, 0).timetuple())
    real_localtime, real_gmtime = time.localtime, time.gmtime

    class FixedDate(real_date):
        @classmethod
        def today(cls):
            return cls(year, month, date_of_month)

    class FixedDateTime(real_datetime):
        @classmethod
        def now(cls, tz=None):
            return cls(year, month, date_of_month, 12, 0, 0, tzinfo=tz)

        @classmethod
        def today(cls):
            return cls(year, month, date_of_month, 12, 0, 0)

        @classmethod
        def utcnow(cls):
            return cls(year, month, date_of_month, 12, 0, 0)

    datetime.date = FixedDate
    datetime.datetime = FixedDateTime
    time.time = lambda: seconds
    time.time_ns = lambda: seconds * 1000000000
    time.localtime = lambda secs=None: real_localtime(seconds if secs is None else secs)
    time.gmtime = lambda secs=None: real_gmtime(seconds if secs is None else secs)

    def clock_reads():
        return {
            "date.today": datetime.date.today().isoformat(),
            "datetime.now": datetime.datetime.now().date().isoformat(),
            "datetime.today": datetime.datetime.today().date().isoformat(),
            "datetime.utcnow": datetime.datetime.utcnow().date().isoformat(),
            "time.time": time.time() == seconds,
            "time.time_ns": time.time_ns() == seconds * 1000000000,
            "time.localtime": "%04d-%02d-%02d" % time.localtime()[:3],
            "time.gmtime": "%04d-%02d-%02d" % time.gmtime()[:3],
        }

    before = clock_reads()
    assert set(before.values()) == {day, True}, before

sys.path.insert(0, python_dir)
import contrast_engine

answer = contrast_engine.plan_json(sys.stdin.buffer.read().decode("utf-8"))
if day != "as-is":
    header["clock before"], header["clock after"] = before, clock_reads()
sys.stdout.buffer.write((json.dumps(header, sort_keys=True) + "\n" + answer).encode("utf-8"))
'''


def run_child(command, input_text, cwd=None):
    """(the child's header, plan_json's answer as bytes)."""
    done = subprocess.run(command, input=input_text.encode("utf-8"), capture_output=True,
                          timeout=CHILD_TIMEOUT_SECONDS, cwd=cwd)
    assert done.returncode == 0, "the child failed: " + done.stderr.decode("utf-8", "replace")[-2000:]
    header, _, answer = done.stdout.partition(b"\n")
    return json.loads(header), answer


def clock_command(seed, day):
    """A fresh interpreter with only its hash seed in the environment; no script folder, no user site."""
    return ["env", "-i", "PYTHONHASHSEED=" + str(seed), sys.executable, "-P", "-s", "-c", CHILD,
            str(PYTHON_DIR), day]


def ok_answer(answer_bytes):
    answer = json.loads(answer_bytes)
    error = answer.get("error") or {}
    assert answer.get("ok") is True, ("plan_json did not answer ok: " + str(error.get("code")) + ": "
                                      + str(error.get("message")))
    return answer


def clock_and_iris_uses(tree, name):
    """Every import of time or iris, and every use of now, today, utcnow, monotonic or perf_counter.

    Refused: a call by one of those names; an attribute of that name, read or called, so an
    alias such as clock = datetime.datetime.now is found; getattr with that name; and an import
    by a name known only when the code runs. A local variable that shares a name is allowed.
    """
    found = []
    for node in ast.walk(tree):
        where = name + ":" + str(getattr(node, "lineno", "?")) + ": "
        if isinstance(node, ast.Import):
            found += [where + "import " + alias.name
                      for alias in node.names if alias.name.split(".")[0] in REFUSED_IMPORTS]
        elif isinstance(node, ast.ImportFrom):
            if node.level == 0 and node.module and node.module.split(".")[0] in REFUSED_IMPORTS:
                found.append(where + "from " + node.module + " import")
        elif isinstance(node, ast.Attribute) and node.attr in REFUSED_CALLS:
            found.append(where + "a use of ." + node.attr)
        elif isinstance(node, ast.Call):
            function = node.func
            called = (function.id if isinstance(function, ast.Name)
                      else function.attr if isinstance(function, ast.Attribute) else None)
            if isinstance(function, ast.Name) and called in REFUSED_CALLS:
                found.append(where + "a call of " + called)
            if called in ("__import__", "import_module"):
                first = node.args[0] if node.args else None
                if not isinstance(first, ast.Constant):
                    found.append(where + called + " of a name known only when the code runs")
                elif str(first.value).split(".")[0] in REFUSED_IMPORTS:
                    found.append(where + called + " of " + str(first.value))
            if (called == "getattr" and len(node.args) > 1 and isinstance(node.args[1], ast.Constant)
                    and node.args[1].value in REFUSED_CALLS):
                found.append(where + "getattr of " + str(node.args[1].value))
    return found


def file_reads(tree, name):
    """Every import of a module that reads files or loads code, and every name or method that opens a file."""
    found = []
    for node in ast.walk(tree):
        where = name + ":" + str(getattr(node, "lineno", "?")) + ": "
        if isinstance(node, ast.Import):
            found += [where + "import " + alias.name
                      for alias in node.names if alias.name.split(".")[0] in REFUSED_FILE_IMPORTS]
        elif isinstance(node, ast.ImportFrom):
            if node.level == 0 and node.module and node.module.split(".")[0] in REFUSED_FILE_IMPORTS:
                found.append(where + "from " + node.module + " import")
        elif isinstance(node, ast.Name) and node.id in REFUSED_FILE_NAMES:
            found.append(where + node.id)
        elif isinstance(node, ast.Attribute) and node.attr in REFUSED_FILE_ATTRIBUTES:
            found.append(where + "." + node.attr)
    return found


def package_trees():
    """(the package's syntax trees with their file names); the six modules must be there."""
    files = sorted(PACKAGE.rglob("*.py"))
    names = {path.name for path in files}
    assert {"__init__.py", "allocate.py", "rules.py", "lots.py", "model.py", "canonical.py"} <= names, names
    return [(ast.parse(path.read_text(encoding="utf-8"), str(path)), path.relative_to(PACKAGE).as_posix())
            for path in files]


def package_clock_and_iris_uses():
    found = []
    for tree, name in package_trees():
        found += clock_and_iris_uses(tree, name)
    return found


def test_no_clock(plan_f3_text):
    assert package_clock_and_iris_uses() == []
    text = json.dumps(build_input(FRIDAY))
    runs = [(AS_IS, 11), (AS_IS, 22), (CLOCK_DAYS[0], 33), (CLOCK_DAYS[1], 44)]
    results = [run_child(clock_command(seed, day), text) for day, seed in runs]
    for (day, _), (header, _) in zip(runs, results):
        assert header["day"] == day
        if day != AS_IS:
            # The clock read the other day before the engine was imported and still did after it planned.
            for moment in ("clock before", "clock after"):
                assert set(header[moment].values()) == {day, True}, header
    hashes = [header["hash"] for header, _ in results]
    assert len(set(hashes)) == len(hashes), "the children did not run with different hash seeds"
    answers = [answer for _, answer in results]
    digests = [ok_answer(answer)["result"]["planDigest"] for answer in answers]
    assert len(set(digests)) == 1, digests
    assert all(answer == answers[0] for answer in answers), "the four plans differ"
    assert answers[0] == plan_f3_text.encode("utf-8"), "the children's plan differs from this process's"


@pytest.mark.parametrize("source, refused", [
    ("import time", True),
    ("import time as clock", True),
    ("from time import monotonic", True),
    ("import iris", True),
    ("from iris import cls", True),
    ("import datetime\nstamp = datetime.datetime.now()", True),
    ("from datetime import date\nday = date.today()", True),
    ("import datetime\nstamp = datetime.datetime.utcnow()", True),
    ("from somewhere import perf_counter\nstart = perf_counter()", True),
    ("tick = clock.monotonic()", True),
    ("module = __import__('time')", True),
    ("import importlib\nmodule = importlib.import_module('iris')", True),
    ("import datetime\nclock = datetime.datetime.now", True),
    ("_clock = __import__('datetime').datetime.now\nstamp = _clock()", True),
    ("from datetime import date\nday = getattr(date, 'today')()", True),
    ("module = __import__(name)", True),
    ("import importlib\nmodule = importlib.import_module(name)", True),
    ("import datetime\nday = datetime.date(2026, 12, 11) + datetime.timedelta(days=21)", False),
    ("today = '2026-12-11'\nnow = today", False),
    ("DUE_GROUPS = ('overdue', 'today', 'next_7_days', 'later')", False),
    ("from . import time", False),
    ("module = __import__('datetime')", False),
])
def test_the_package_check_finds_a_clock_or_iris(source, refused):
    assert bool(clock_and_iris_uses(ast.parse(source), "sample.py")) is refused


def test_the_package_reads_no_file():
    found = []
    for tree, name in package_trees():
        found += file_reads(tree, name)
    assert found == []


@pytest.mark.parametrize("source, refused", [
    ("data = open('tests/reference/board.json').read()", True),
    ("import os\nhome = os.environ['HOME']", True),
    ("from pathlib import Path", True),
    ("import importlib.resources", True),
    ("from io import StringIO", True),
    ("import sys\ntext = sys.stdin.read()", True),
    ("here = __file__", True),
    ("board = __import__('pathlib').Path('board.json').read_bytes()", True),
    ("text = folder.read_text()", True),
    ("value = eval('1')", True),
    ("import json\nvalue = json.loads(text)", False),
    ("import re\npattern = re.compile('[0-9]+')", False),
    ("from . import canonical, model", False),
    ("def plan_json(input):\n    return input", False),
])
def test_the_file_check_finds_a_file_read(source, refused):
    assert bool(file_reads(ast.parse(source), "sample.py")) is refused


# The engine copied by itself, imported from that copy, planning the input read from stdin. It
# writes one empty header line and plan_json's answer to stdout, and no file.
ALONE_CHILD = r'''
import sys

sys.dont_write_bytecode = True
folder = sys.argv[1]
sys.path.insert(0, folder)
import contrast_engine

assert contrast_engine.__file__.startswith(folder), contrast_engine.__file__
answer = contrast_engine.plan_json(sys.stdin.buffer.read().decode("utf-8"))
sys.stdout.buffer.write(("{}\n" + answer).encode("utf-8"))
'''


def test_a_copy_of_the_package_alone_gives_the_same_plan(plan_f3_text, tmp_path):
    # The package alone in a folder outside the repository, run from that folder with an empty
    # environment: any read of a file of the repository, such as the reference answers, fails
    # there or gives another answer.
    alone = tmp_path / "alone"
    shutil.copytree(PACKAGE, alone / "contrast_engine", ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
    assert (sorted(path.name for path in (alone / "contrast_engine").rglob("*"))
            == sorted(path.name for path in PACKAGE.rglob("*.py")))
    text = json.dumps(build_input(FRIDAY))
    _, answer = run_child(["env", "-i", sys.executable, "-I", "-c", ALONE_CHILD, str(alone)], text, cwd=str(alone))
    ok_answer(answer)
    assert answer == plan_f3_text.encode("utf-8"), "the package alone gives another plan"


def turned(value):
    """The same document with every array and the keys of every object in reverse order."""
    if isinstance(value, dict):
        return {key: turned(value[key]) for key in reversed(list(value))}
    if isinstance(value, list):
        return [turned(item) for item in reversed(value)]
    return value


def shuffled(value, chance):
    """The same document with every array and the keys of every object in a shuffled order."""
    if isinstance(value, dict):
        keys = list(value)
        chance.shuffle(keys)
        return {key: shuffled(value[key], chance) for key in keys}
    if isinstance(value, list):
        items = [shuffled(item, chance) for item in value]
        chance.shuffle(items)
        return items
    return value


def test_reversed_input_gives_equal_bytes(plan_f3_text):
    import contrast_engine

    document = build_input(FRIDAY)
    changed = turned(document)
    assert changed["orders"][0] != document["orders"][0] and list(changed) != list(document)
    ok_answer(plan_f3_text)
    assert contrast_engine.plan_json(json.dumps(changed)) == plan_f3_text


@pytest.mark.parametrize("seed", [5, 29])
def test_shuffled_input_gives_equal_bytes(plan_f3_text, seed):
    import contrast_engine

    document = build_input(FRIDAY)
    changed = shuffled(document, random.Random(seed))
    assert [order["orderId"] for order in changed["orders"]] != [order["orderId"] for order in document["orders"]]
    ok_answer(plan_f3_text)
    assert contrast_engine.plan_json(json.dumps(changed)) == plan_f3_text


def test_two_runs_and_a_clean_child_give_equal_bytes(plan_f3_text):
    import contrast_engine

    text = json.dumps(build_input(FRIDAY))
    first, second = contrast_engine.plan_json(text), contrast_engine.plan_json(text)
    ok_answer(first)
    assert first == second == plan_f3_text
    # An interpreter with an empty environment, isolated from the script folder and user site.
    header, answer = run_child(["env", "-i", sys.executable, "-I", "-c", CHILD, str(PYTHON_DIR), AS_IS], text)
    assert header["day"] == AS_IS
    assert answer == plan_f3_text.encode("utf-8")
