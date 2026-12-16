"""The developer guide's first commands, held to the files they depend on.

A newcomer types the guide's commands in the order it prints them, on a fresh copy. These tests hold the guide to
what makes those commands work: the data files are downloaded before any test command, the versions it names are
the ones the repository pins, the by-hand copies can be run again and the load lines print a compile error, and the
image of the by-hand browser spec is the one the checks runner uses.
"""

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GUIDE = (ROOT / "docs" / "DEVELOPING.md").read_text(encoding="utf-8")
FETCH = "python3 -I python/contrast_dataset/fetch.py data/dataset --route hand"


def section(heading):
    """The guide's text under one heading, up to the next heading of the same or a higher level."""
    level = len(heading) - len(heading.lstrip("#"))
    start = GUIDE.index("\n" + heading + "\n")
    following = re.search(r"\n#{1,%d} " % level, GUIDE[start + len(heading) + 1:])
    end = start + len(heading) + 1 + following.start() if following else len(GUIDE)
    return GUIDE[start:end]


def fenced(text):
    """The lines of every fenced block of a text, in order."""
    return [line for block in re.findall(r"```[a-z]*\n(.*?)```", text, re.S) for line in block.splitlines()]


def test_before_you_start_is_the_first_section_and_fetches_first():
    first = re.search(r"^## .*$", GUIDE, re.M).group(0)
    assert first == "## Before you start"
    lines = fenced(section("## Before you start"))
    assert lines[0] == FETCH, lines


def test_no_test_command_comes_before_the_fetch_line():
    fetch = GUIDE.index("```shell\n" + FETCH)
    for command in ("pytest -p no:cacheprovider", "pytest -q", "npm ci", "npm test", "./scripts/checks/run.sh"):
        assert GUIDE.index(command) > fetch, command


def test_the_pytest_the_guide_installs_is_the_one_the_checks_image_installs():
    dockerfile = (ROOT / "scripts" / "checks" / "lib" / "pytest" / "Dockerfile").read_text(encoding="utf-8")
    pinned = re.search(r"\bpytest==([0-9.]+)", dockerfile).group(1)
    assert "pip install pytest==" + pinned in fenced(section("## Before you start"))
    stated = json.loads((ROOT / "docs" / "facts.json").read_text(encoding="utf-8"))["facts"]["pytest_version"]["stated"]
    assert stated == pinned


def test_the_node_and_npm_the_guide_names_are_the_ones_the_page_asks_for():
    engines = json.loads((ROOT / "web" / "package.json").read_text(encoding="utf-8"))["engines"]
    node = engines["node"].split(".")[0]
    npm = ".".join(engines["npm"].split(".")[:2])
    text = section("## Before you start")
    assert "Node %s with npm %s" % (node, npm) in text, text
    assert "npx -y npm@%s ci --no-audit --no-fund" % npm in text, text
    facts = json.loads((ROOT / "docs" / "facts.json").read_text(encoding="utf-8"))["facts"]
    assert str(facts["node_major"]["stated"]) == node
    assert facts["npm_version"]["stated"] == npm


def test_the_guide_says_git_ignores_the_venv_folder_only_when_the_ignore_list_names_it():
    text = section("## Before you start")
    assert "python3 -m venv .venv" in fenced(text)
    ignored = (ROOT / ".gitignore").read_text(encoding="utf-8").splitlines()
    if "/.venv/" not in ignored:
        assert "git ignores" not in text.lower(), "the guide says git ignores .venv/, and .gitignore does not name it"


def test_the_by_hand_copies_can_be_run_again():
    copies = [line for line in fenced(GUIDE) if line.startswith("docker compose cp ")]
    assert len(copies) >= 3, copies
    for line in copies:
        source, target = line.split()[3:5]
        assert source.endswith("/."), line
        assert target.startswith("contrast:/tmp/") and target.endswith("/"), line


def test_the_reference_figures_are_copied_where_the_instance_tests_read_them():
    tests = (ROOT / "tests" / "instance" / "cls" / "Contrast" / "Test" / "Evidence.cls").read_text(encoding="utf-8")
    folder = re.search(r'Parameter REFERENCE = "([^"]+)"', tests).group(1)
    assert "docker compose cp tests/reference/. contrast:" + folder in fenced(GUIDE)


def test_every_load_line_prints_the_compile_error():
    loads = [line for line in fenced(GUIDE) if "$system.OBJ.LoadDir(" in line]
    assert len(loads) >= 2, loads
    for line in loads:
        assert "if 'sc { do $system.Status.DisplayError(sc) }" in line, line
    folders = {re.search(r'LoadDir\("([^"]+)"', line).group(1) for line in loads}
    copied = {line.split()[4].split(":", 1)[1] for line in fenced(GUIDE) if line.startswith("docker compose cp ")}
    assert folders <= copied, (folders, copied)


def test_the_by_hand_browser_spec_runs_in_the_runners_image():
    route = (ROOT / "scripts" / "checks" / "lib" / "route.sh").read_text(encoding="utf-8")
    image = re.search(r"^ROUTE_IMAGE=([^@\s]+)", route, re.M).group(1)
    lines = [line for line in fenced(section("### One browser spec by hand")) if line.startswith("docker run ")]
    assert len(lines) == 1, lines
    assert " " + image + " " in lines[0], lines[0]
    spec = re.search(r"npx playwright test (\S+\.spec\.ts)", lines[0]).group(1)
    assert (ROOT / "tests" / "route" / spec).is_file()


def test_the_runners_ids_are_said_to_be_rows_of_the_id_table():
    text = section("### The checks runner")
    assert "`scripts/checks/ids.tsv`" in text
    rows = (ROOT / "scripts" / "checks" / "ids.tsv").read_text(encoding="utf-8")
    examples = re.findall(r"run\.sh (?!-)(\S+)", text)
    assert examples, "the runner's section gives no example of an id"
    for example in examples:
        assert re.search(r"^(id|part)\t%s\t" % re.escape(example), rows, re.M), example


def test_the_page_bullet_names_the_development_server_before_the_build():
    start = GUIDE.index("- **The page.**")
    bullet = GUIDE[start:GUIDE.index("\n- **The engine.**")]
    assert bullet.index("CONTRAST_URL=http://localhost:8080 npm run dev") < bullet.index("npm run build")
    assert "`http://localhost:5173/contrast/`" in bullet
    port = re.search(r"\bport: (\d+),", (ROOT / "web" / "vite.config.ts").read_text(encoding="utf-8")).group(1)
    assert port == "5173"


def test_the_guide_says_how_long_the_dated_checks_take_where_node_comes_from_and_how_a_second_copy_starts():
    runner = GUIDE[GUIDE.index("### The checks runner"):GUIDE.index("### One instance test by hand")]
    assert re.search(r"takes far longer, since it runs every id due by that date, \d+ of them, many on stacks of their "
                     r"own: \d+ minutes in one run and \d+ in another, both on \d+ cores", runner)
    before = GUIDE[GUIDE.index("## Before you start"):GUIDE.index("## Where things are")]
    assert "Node 22 comes from <https://nodejs.org/>." in before
    image = re.search(r"image: (node:[^@\s]+)@sha256", (ROOT / ".github" / "workflows" / "web.yml").read_text(encoding="utf-8")).group(1)
    assert any(line.strip().endswith("-w /src/web %s npm ci --no-audit --no-fund" % image) for line in fenced(before))
    assert "`nvm install` in `web/` takes the same version, from `web/.nvmrc`." in before
    assert (ROOT / "web" / ".nvmrc").read_text(encoding="utf-8") == image.split(":")[1].split(".")[0] + "\n"
    assert "COMPOSE_PROJECT_NAME=contrast2\nCONTRAST_WEB_PORT=8090" in before
    assert "name: contrast\n" in (ROOT / "docker-compose.yml").read_text(encoding="utf-8")
