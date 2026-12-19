"""Shared helpers for the tests of the static checks of the README and the guides (each test module imports the fixtures it uses; the folder has no conftest.py, since python/tests imports its own conftest by name).

`tree` is a copy of the files the checks read, as committed. `complete_tree` is the same copy with what is still
open filled in the way it will be filled: each visible token replaced, the judges' guide's hidden notes taken out,
the board's two pictures present, the workflow the badge names, the sentences still owed, the mark's PNG copies
stamped with the drawing they were rendered from, and the tour's titles file. A test plants one fault in a copy
and runs the check as job `readme` does, from the copy's root.
"""

import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent

COPIED = (
    "README.md",
    "LICENSE",
    "docs",
    "scripts/preflight.sh",
    "scripts/checks/lib/profiles.tsv",
    "web/src/brand/brand.json",
    "python/tests/test_reference.py",
    "tests/reference/allocation.py",
    "tests/instance/cls/Contrast/Test/Release.cls",
    "tests/instance/cls/Contrast/Test/ReleaseRoutes.cls",
    "tests/instance/cls/Contrast/Test/Receipts.cls",
    "tests/instance/cls/Contrast/Test/ReceiptCases.cls",
    ".github/workflows",
    "docker-compose.yml",
    "Dockerfile",
    "src/Contrast/Engine.cls",
    "python/contrast_engine",
    "data/weather/fixture.json",
    "data/weather/DATASET.md",
    "scripts/data/humidity.py",
    "src/Contrast/BS/WeatherService.cls",
    "src/Contrast/Data/WeatherObservation.cls",
    "src/Contrast/Weather/Episodes.cls",
    "src/Contrast/Product/Attributes.cls",
    "late/Contrast/Cube/HumidityLocation.cls",
    "src/Contrast/Data/Receipt.cls",
    "src/Contrast/Data/ReceiptLine.cls",
    "web/scripts/delivery-notes.mjs",
    "src/Contrast/REST/ApiPage.cls",
    "src/Contrast/API/Discovered.cls",
    "module.xml",
    "python/tests/test_effects.py",
    "python/tests/test_last_day.py",
    "python/tests/test_order_first.py",
    "python/tests/test_packs_stops.py",
    "python/tests/test_verify.py",
    "tests/core",
    "src/Contrast/API/Dispatch.cls",
    "src/Contrast/BP/ShortageAnalysis.cls",
    "src/Contrast/Release.cls",
)

OWED_SENTENCES = (
    "Contrast releases whole orders only. Packing completion and stock use are not recorded.",
    "Priority is committed ship date, then date placed. The start can set it to requested ship date, then date placed, instead",
    "The tour and the judges' route are written for the default rule; under the requested ship date the order they follow, Lakeview Supermarket's, is ready, and the board's date column still shows the committed ship date.",
    "One inspection task is recorded per damp spell; findings and follow-up are not.",
)

TOUR = ["The board", "What Lakeview Supermarket's order needs", "The shortage and its options",
        "Choose Ask the dock, then Decide",
        "Review today's release", "Release these 94 orders", "Record the 117 packs and release the last 3"]

MARKERS = ("<!-- readme:first-screen-end -->", "<!-- readme:fold -->")


def run(script, *args, cwd):
    """Run one of the checks in tests/readme/ from `cwd`: (exit code, standard output and error)."""
    done = subprocess.run([sys.executable, str(HERE / script), *map(str, args)], cwd=cwd, capture_output=True,
                          text=True, timeout=60)
    return done.returncode, done.stdout + done.stderr


def edit(path, old, new, count=1):
    """Replace `old` with `new` in the file; `old` must be there, so a test never plants nothing."""
    text = path.read_text(encoding="utf-8")
    assert old in text, "%r is not in %s, so this test changes nothing" % (old, path)
    path.write_text(text.replace(old, new, count), encoding="utf-8")


def line_of(root, rel, text, after=0):
    """The number of the first line of the file that holds `text` (plus `after`), as a check names it: a test reads
    the line a fault sits on from the file itself, so its line pin stays exact when the text above it moves."""
    for number, line in enumerate((root / rel).read_text(encoding="utf-8").splitlines(), 1):
        if text in line:
            return number + after
    raise AssertionError("%r is on no line of %s" % (text, rel))


def fault_lines(output):
    """The fault lines of a check's output: every line but the closing summary and the skip notes."""
    return [l for l in output.splitlines() if l and not l.startswith(("checked ", "skipped: "))]


@pytest.fixture
def tree(tmp_path):
    root = tmp_path / "tree"
    for rel in COPIED:
        source, target = ROOT / rel, root / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        if source.is_dir():
            shutil.copytree(source, target)
        else:
            shutil.copy2(source, target)
    return root


def fill(root):
    for rel in ("README.md", "docs/JUDGES.md", "docs/JUDGES-STEPS.md", "docs/INSTALL.md", "docs/ARCHITECTURE.md", "docs/DEVELOPING.md"):
        path = root / rel
        text = path.read_text(encoding="utf-8")
        text = text.replace("<DEMO_URL>", "https://demo.example.org/contrast/")
        text = text.replace("<WATCH_IT_LINK>", "https://video.example.org/contrast")
        text = re.sub(r"<[A-Z][A-Z0-9_]+>", "filled", text)
        text = re.sub(r"<!--.*?-->", lambda m: m.group(0) if m.group(0) in MARKERS else "", text, flags=re.S)
        path.write_text(text, encoding="utf-8")
    readme = root / "README.md"
    text = readme.read_text(encoding="utf-8")
    owed = [s for s in OWED_SENTENCES if s not in text]
    readme.write_text(text + "\n" + " ".join(owed) + "\n", encoding="utf-8")
    for theme in ("dark", "light"):
        shutil.copy2(root / "docs/images/architecture-light.png", root / ("docs/images/board-%s.png" % theme))
    workflows = root / ".github/workflows"
    workflows.mkdir(parents=True, exist_ok=True)
    (workflows / "instance.yml").write_text("name: Install and checks\non: push\n", encoding="utf-8")
    (root / "web/src/tour-titles.json").write_text(json.dumps(TOUR) + "\n", encoding="utf-8")
    code, out = run("check-marks.py", "--stamp", "docs/images/contrast-mark-dark.png",
                    "docs/images/contrast-mark-light.png", cwd=root)
    assert code == 0, out
    return root


@pytest.fixture
def complete_tree(tree):
    return fill(tree)
