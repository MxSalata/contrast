"""The facts check: every figure of README.md, the judges' guide and its route step by step, the install guide, the architecture page, the development guide and the
pictures' alt texts held to docs/facts.json.

The tree as committed passes. Each other test changes one figure of one kind in a copy of the README or of
docs/JUDGES.md (a figure read by key, one worked out from several keys, a date, a figure in words, a setting's
default, a figure of the replay or the build, a platform figure, an id, a figure in an alt text, Lakeview's sentence,
a figure with no fact) and shows that the check fails and names what it did not find. Two more change a reference
file in a copy of the tree: the stored values are then out of date, and once they are written again the README
no longer agrees with them.

Standard library only; run with pytest from the repository root.
"""

import importlib.util
import json
import re
import shutil
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts" / "readme-figures.py"
FILES = ("README.md", "docs/JUDGES.md", "docs/JUDGES-STEPS.md", "docs/INSTALL.md", "docs/ARCHITECTURE.md", "docs/DEVELOPING.md")


def load_script():
    spec = importlib.util.spec_from_file_location("readme_figures", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


figures = load_script()


def reference(name):
    return json.loads((ROOT / "tests" / "reference" / name).read_text(encoding="utf-8"))


def run(argv, capsys):
    code = figures.main(argv)
    return code, capsys.readouterr().out


def changed_copy(tmp_path, name, old, new, count=1):
    """A copy of the file `name` with the first `old` replaced by `new` (the first `count`, or every one for -1); `old`
    must be in the file."""
    text = (ROOT / name).read_text(encoding="utf-8")
    assert old in text, repr(old) + " is not in " + name + ", so this test changes nothing"
    copy = tmp_path / Path(name).name
    copy.write_text(text.replace(old, new, count), encoding="utf-8")
    return copy


def fails_on(tmp_path, capsys, name, old, new, expected, count=1):
    copy = changed_copy(tmp_path, name, old, new, count)
    code, out = run(["--check", str(copy), "--as", name, "--allow-waiting"], capsys)
    assert code == 1, out
    assert expected in out, out


def test_the_tree_passes_while_waiting_facts_are_allowed(capsys):
    code, out = run(["--check", *FILES, "--allow-waiting"], capsys)
    assert code == 0, out
    assert "every figure holds in " + ", ".join(FILES) in out


def test_the_tree_passes_with_nothing_waiting(capsys):
    code, out = run(["--check", *FILES], capsys)
    assert code == 0, out
    assert "every figure holds in " + ", ".join(FILES) in out
    assert "waiting to be measured" not in out


def make_waiting(tree, waits):
    """In the copy of the tree, each fact named in `waits` (its id and what it waits for) as it was before it was
    measured: its value kept, marked waiting, with no measurement."""
    facts_path = tree / "docs" / "facts.json"
    facts = json.loads(facts_path.read_text(encoding="utf-8"))
    for fact_id, by in waits.items():
        fact = dict(facts["facts"][fact_id])
        fact.pop("why", None)
        fact.update({"tie": "waiting", "by": by})
        facts["facts"][fact_id] = fact
    facts_path.write_text(json.dumps(facts), encoding="utf-8")


def test_a_statement_that_uses_a_waiting_fact_fails(tree_copy, capsys):
    make_waiting(tree_copy, {"compose_min": "J-5", "disk_gb": "J-5", "memory_gb": "AC-53.2"})
    code, out = run(["--root", str(tree_copy), "--check", *FILES], capsys)
    assert code == 1, out
    assert "README.md: uses compose_min, which is waiting to be measured (J-5)" in out
    assert "README.md: uses disk_gb, which is waiting to be measured (J-5)" in out
    assert "README.md: uses memory_gb, which is waiting to be measured (AC-53.2)" in out
    assert "docs/DEVELOPING.md: uses compose_min, which is waiting to be measured (J-5)" in out
    assert "docs/INSTALL.md: uses compose_min, which is waiting to be measured (J-5)" in out
    assert "docs/INSTALL.md: uses disk_gb, which is waiting to be measured (J-5)" in out
    assert "docs/INSTALL.md: uses memory_gb, which is waiting to be measured (AC-53.2)" in out
    assert "readme-figures: waiting to be measured: compose_min, disk_gb, memory_gb" in out
    problems = [line for line in out.splitlines() if line.startswith("readme-figures: ") and ": uses " not in line
                and "waiting to be measured: " not in line and "problem(s)" not in line]
    assert problems == [], out


def test_a_measured_fact_no_longer_fails(tree_copy, capsys):
    make_waiting(tree_copy, {"memory_gb": "AC-53.2"})
    code, out = run(["--root", str(tree_copy), "--check", "README.md"], capsys)
    assert code == 1, out
    assert "uses disk_gb" not in out
    assert "uses compose_min" not in out
    assert "README.md: uses memory_gb, which is waiting to be measured (AC-53.2)" in out


def test_allow_waiting_needs_check(capsys):
    try:
        figures.main(["--write", "--allow-waiting"])
    except SystemExit as stop:
        assert stop.code == 2
    else:
        raise AssertionError("--allow-waiting with --write was accepted")


def test_every_stored_value_equals_its_source():
    facts = json.loads((ROOT / "docs" / "facts.json").read_text(encoding="utf-8"))["facts"]
    fresh = figures.fresh_values(facts, figures.load_sources(ROOT))
    assert fresh, "no fact is read from a source"
    for fact_id, value in fresh.items():
        assert facts[fact_id]["value"] == value, fact_id


def test_every_fact_has_a_source_or_says_why_not():
    facts = json.loads((ROOT / "docs" / "facts.json").read_text(encoding="utf-8"))["facts"]
    for fact_id, fact in facts.items():
        tie = fact.get("tie", "key")
        assert tie in ("key", "setting", "stated", "waiting"), fact_id
        if tie == "key":
            refs = json.dumps(fact["from"])
            others = [name for name in facts if '"@' + name + '"' in refs]
            assert "board:" in refs or "extras:" in refs or all(
                facts[name].get("tie", "key") == "key" for name in others) and others, fact_id + " names no reference key"
        if tie == "setting":
            assert "settings:" in json.dumps(fact["from"]), fact_id
        if tie == "stated":
            assert fact.get("why") and "stated" in fact, fact_id
        if tie == "waiting":
            assert fact.get("by") and ("stated" in fact or fact.get("token", "").startswith("<")), fact_id


def test_lakeview_sentence_holds_the_evidence_words(capsys):
    lakeview = reference("extras.json")["demonstrationOrder"]
    run_out = reference("extras.json")["caneRunOut"]
    blocker = [row for row in lakeview["blockers"] if row["part"] == run_out["partId"]][0]
    # "none are left" stands for an availability of 0 at its turn, and "earlier orders took" for its cause.
    assert blocker["availableAtTurn"] == 0
    assert blocker["cause"] == "taken_by_earlier_orders"
    sentence = ("Needs {} packs of candy canes, and none are left at position {}: earlier orders took all {} usable packs by "
                "position {}.").format(blocker["needed"], lakeview["position"], run_out["usableUnits"],
                                       run_out["runOutPosition"])
    for name in ("README.md", "docs/JUDGES.md", "docs/JUDGES-STEPS.md"):
        assert sentence in (ROOT / name).read_text(encoding="utf-8"), name
    lots = [row for row in lakeview["parts"] if row["part"] == run_out["partId"]][0]["lots"]
    taken = [lot for lot in lots if lot["status"] == blocker["cause"]]
    assert len(taken) * taken[0]["quantity"] == run_out["usableUnits"]
    steps = (ROOT / "docs" / "JUDGES-STEPS.md").read_text(encoding="utf-8")
    assert "{} lots of {}".format(len(taken), taken[0]["quantity"]) in steps


def test_a_changed_figure_read_by_key_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "README.md", "four tiles: 94 orders, 116 baskets,", "four tiles: 94 orders, 117 baskets,",
             "not found word for word: \"four tiles: 94 orders, 116 baskets, 813 units to reserve, 23 lots,")


def test_a_changed_figure_worked_out_from_keys_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "README.md", "North Pole Confections, 44.4% after the date", "North Pole Confections, 44.5% after the date",
             "not found word for word: \"\"40.4% of deliveries arrived after the supplier's promised date. Most often "
             "late: North Pole Confections, 44.4% after the date it promised, 5.6% after the date we asked for.\"")


def test_a_changed_queue_position_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "README.md", "left at position 93:", "left at position 92:",
             "not found word for word: \"Needs 4 packs of candy canes, and none are left at position 93:")


def test_a_changed_total_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/JUDGES-STEPS.md", "813 units and 23 lots. \"Left", "812 units and 23 lots. \"Left",
             "not found word for word: \"ends with the total row: 813 units and 23 lots.")


def test_a_changed_thousands_figure_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/JUDGES.md", "(1,381), of 1,667", "(1,318), of 1,667",
             "by the date we asked (1,381), of 1,667 deliveries")


def test_a_changed_date_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "README.md", "snapshot for Friday 11 December 2026,",
             "snapshot for Friday 12 December 2026,",
             "not found word for word: \"The board uses the supplied snapshot for Friday 11 December 2026")


def test_a_changed_figure_in_words_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "README.md", "about two minutes to start on Linux:", "about three minutes to start on Linux:",
             "then about two minutes to start on Linux:")


def test_a_changed_setting_default_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "README.md", "Port 8080 taken?", "Port 8081 taken?",
             "not found word for word: \"Port 8080 taken?\"")


def test_a_changed_setting_in_a_rule_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/JUDGES-STEPS.md", "This preview holds for 15 minutes",
             "This preview holds for 20 minutes", "This preview holds for 15 minutes and reserves nothing")


def test_a_changed_replay_figure_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/JUDGES.md", "11 hours, peak 86.", "11 hours, peak 87.",
             "not found word for word: \"the episode `ex-fixture-2026121103`, 11 hours, peak 86.\"")


def test_a_changed_build_figure_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/INSTALL.md", "contest data loaded: 31 of 31", "contest data loaded: 30 of 31",
             "`contest data loaded: 31 of 31 checks passed` | 17 s |")


def test_a_changed_platform_figure_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "README.md", " 4 GB of memory and ", " 3 GB of memory and ",
             "2.24+; 4 GB of memory and 12 GB of disk are recommended")


def test_a_token_replaced_without_its_fact_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/INSTALL.md", "| An install by name from the community package registry | A fresh container of "
             "the product's image, IPM from the package registry with `enable -community`, then `zpm \"install contrast -Dload=1\"`: "
             "the install, `Verify`, the page, the board and `zpm \"test contrast -only\"` |",
             "| An install by name from the community package registry | 2.24 |",
             "the figure 2.24 belongs to no statement")


def test_a_changed_id_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/JUDGES.md", "the lot `7c6c1fec-05e8", "the lot `7c6c1fed-05e8",
             "and the lot `7c6c1fec-05e8-4c04-864c-c1be8d6d942e` (gingerbread cookies")


def test_a_changed_figure_in_an_alt_text_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "README.md", "the 440 packs that are 2 days late would make 104 more ready and 9 ready",
             "the 440 packs that are 2 days late would make 105 more ready and 9 ready",
             "would make 104 more ready and 9 ready orders would become short of gingerbread cookies.")


def test_a_changed_word_of_lakeviews_sentence_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/JUDGES.md", "earlier orders took all 70 usable packs by position 89",
             "earlier orders used all 70 usable packs by position 89",
             "not found word for word: \"Needs 4 packs of candy canes, and none are left at position 93: earlier orders took all",
             count=-1)


def test_a_figure_with_no_fact_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "README.md", "## Limits\n", "## Limits\n\nSam packs 40 baskets an hour.\n",
             "the figure 40 belongs to no statement")


def test_a_file_with_no_statements_is_refused(tmp_path, capsys):
    copy = changed_copy(tmp_path, "README.md", "# ", "# ")
    code, out = run(["--check", str(copy), "--as", "docs/LISTING.md"], capsys)
    assert code == 1, out
    assert "docs/LISTING.md: facts.json lists no statement for this file" in out


@pytest.fixture
def tree_copy(tmp_path):
    """The files the check reads, copied into a tree of its own so a reference file can change."""
    for name in (*FILES, "docs/SETTINGS.md", "docs/facts.json", "tests/reference/board.json",
                 "tests/reference/extras.json"):
        (tmp_path / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / name, tmp_path / name)
    return tmp_path


def test_a_changed_reference_value_makes_facts_out_of_date(tree_copy, capsys):
    extras_path = tree_copy / "tests" / "reference" / "extras.json"
    extras = json.loads(extras_path.read_text(encoding="utf-8"))
    extras["afterReleaseOfDueNow"]["releasedBaskets"] += 1
    extras_path.write_text(json.dumps(extras), encoding="utf-8")
    code, out = run(["--root", str(tree_copy), "--check", "README.md"], capsys)
    assert code == 1, out
    assert "fact released_baskets is stored as 116 but its source gives 117" in out
    code, out = run(["--root", str(tree_copy), "--write"], capsys)
    assert code == 0, out
    code, out = run(["--root", str(tree_copy), "--check", "README.md", "docs/JUDGES.md"], capsys)
    assert code == 1, out
    assert "README.md: not found word for word: \"four tiles: 94 orders, 117 baskets, 813 units to reserve, 23 lots, under \"NOTHING IS RESERVED YET\"" in out
    assert "docs/JUDGES.md: not found word for word: \"four tiles: 94 orders, 117 baskets, 813 units to reserve, 23 lots\"" in out


def test_a_changed_setting_default_makes_facts_out_of_date(tree_copy, capsys):
    settings_path = tree_copy / "docs" / "SETTINGS.md"
    text = settings_path.read_text(encoding="utf-8")
    assert "| `CONTRAST_PREVIEW_TTL_SECONDS` | `900` |" in text
    settings_path.write_text(text.replace("| `CONTRAST_PREVIEW_TTL_SECONDS` | `900` |",
                                          "| `CONTRAST_PREVIEW_TTL_SECONDS` | `600` |"), encoding="utf-8")
    code, out = run(["--root", str(tree_copy), "--check", "README.md"], capsys)
    assert code == 1, out
    assert "fact preview_minutes is stored as 15 but its source gives 10" in out


def opening(tree, statement_id):
    """The README's opening statement of that id as the copy's facts render it."""
    facts = json.loads((tree / "docs" / "facts.json").read_text(encoding="utf-8"))
    statement = next(s for s in facts["statements"] if s.get("id") == statement_id)
    return figures.normalise(figures.Render(facts["facts"]).format(statement["say"]))


def test_the_late_deliverys_cost_follows_the_engines_count(tree_copy, capsys):
    extras_path = tree_copy / "tests" / "reference" / "extras.json"
    extras = json.loads(extras_path.read_text(encoding="utf-8"))
    late = next(e for e in extras["effects"] if e["shipmentId"] == "d9882c88-e199-4d8b-a7c6-42243814230c")
    assert late["ordersLost"] == 9
    late["ordersLost"] = 2
    extras_path.write_text(json.dumps(extras), encoding="utf-8")
    code, out = run(["--root", str(tree_copy), "--write"], capsys)
    assert code == 0, out
    code, out = run(["--root", str(tree_copy), "--check", "README.md"], capsys)
    assert code == 1, out
    late = opening(tree_copy, "first_cost")
    assert re.search(r"(?<![\d,.])2(?![\d,.])", late) and not re.search(r"(?<![\d,.])9(?![\d,.])", late), late
    assert "not found word for word: \"" + late + "\"" in out, out
    assert "**Why this order?**, under the 2, opens one of them" in out, out


def test_the_two_shipments_no_ready_order_short_follows_the_engines_count(tree_copy, capsys):
    """The picture's alt text says of the 117 packs that no ready order would become short: the word "no" is the
    engine's count of 0, so it stops being found once that count is not 0."""
    extras_path = tree_copy / "tests" / "reference" / "extras.json"
    extras = json.loads(extras_path.read_text(encoding="utf-8"))
    early = next(e for e in extras["effects"] if e["shipmentId"] == "a91f55ee-528e-43a5-9dfc-97b445ea05e6")
    assert early["ordersLost"] == 0
    code, out = run(["--root", str(tree_copy), "--check", "README.md", "--allow-waiting"], capsys)
    assert code == 0, out
    early["ordersLost"] = 2
    extras_path.write_text(json.dumps(extras), encoding="utf-8")
    code, out = run(["--root", str(tree_copy), "--write"], capsys)
    assert code == 0, out
    code, out = run(["--root", str(tree_copy), "--check", "README.md", "--allow-waiting"], capsys)
    assert code == 1, out
    assert ("the 117 packs expected today would make 56 more orders ready and 2 ready order would become short, while "
            "the 440 packs") in out, out


def test_write_leaves_the_committed_file_as_it_is(tree_copy, capsys):
    before = (tree_copy / "docs" / "facts.json").read_bytes()
    code, out = run(["--root", str(tree_copy), "--write"], capsys)
    assert code == 0, out
    assert (tree_copy / "docs" / "facts.json").read_bytes() == before


def test_a_changed_count_in_words_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "README.md", "Seven steps on the board.", "Eight steps on the board.",
             "not found word for word: \"Seven steps on the board.\"")


def test_a_number_word_with_no_statement_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "README.md", "## For judges: the route",
             "It has seven tabs.\n\n## For judges: the route",
             "the figure seven belongs to no statement")


def test_a_changed_count_in_words_in_the_judges_guide_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/JUDGES.md", "use the three lines of", "use the four lines of",
             "not found word for word: \"To install, use the three lines of the README's\"")


def test_a_changed_number_word_held_by_a_fact_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "README.md", "On the board, four tiles in", "On the board, five tiles in",
             "not found word for word: \"On the board, four tiles")




def test_a_changed_figure_in_the_install_guide_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/INSTALL.md", "one password of 24 letters", "one password of 25 letters",
             "not found word for word: \"generates one password of 24 letters and digits\"")


def test_a_changed_stage_time_in_the_install_guide_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/INSTALL.md", "contrast stage ipm done 47s", "contrast stage ipm done 71s",
             "not found word for word: \"contrast stage ipm done 47s package manager 0.10.10 installed from vendor/ipm\"")


def test_a_changed_count_in_words_in_the_install_guide_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/INSTALL.md", "Creates three web applications", "Creates four web applications",
             "the figure four belongs to no statement")


def test_a_changed_figure_in_the_architecture_page_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/ARCHITECTURE.md", "holds 48 hourly readings", "holds 47 hourly readings",
             "not found word for word: \"`data/weather/fixture.json` holds 48 hourly readings\"")


def test_a_figure_with_no_fact_in_the_architecture_page_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/ARCHITECTURE.md", "## How one request travels",
             "It reads nine tables.\n\n## How one request travels", "the figure nine belongs to no statement")


def test_a_changed_figure_in_the_development_guide_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/DEVELOPING.md", "tries up to 8 times", "tries up to 9 times",
             "not found word for word: \"the worker tries up to 8 times\"")


def test_a_changed_figure_in_the_development_guides_api_answer_fails(tmp_path, capsys):
    fails_on(tmp_path, capsys, "docs/DEVELOPING.md", '"freeEligibleUnits": 233', '"freeEligibleUnits": 234',
             "the figure 234 belongs to no statement")


def test_the_package_registry_line_installs_the_version_the_start_installs():
    """The README's and the install guide's IPM line names the same version as the installer the Docker start loads
    from vendor/ipm, so a reader meets one version of IPM everywhere."""
    facts = json.loads((ROOT / "docs" / "facts.json").read_text(encoding="utf-8"))["facts"]
    vendored = sorted(p.name[len("zpm-"):-len(".xml")] for p in (ROOT / "vendor" / "ipm").glob("zpm-*.xml"))
    assert vendored == [facts["ipm_registry_version"]["stated"]], vendored


def test_every_figure_of_the_scenario_analysis_run_equals_contrasts_own():
    """The run's figures, read from Supply Chain Orchestrator's record on a real start, are each held to Contrast's
    figure for the same delivery, which the reference gives."""
    facts = json.loads((ROOT / "docs" / "facts.json").read_text(encoding="utf-8"))["facts"]
    pairs = {fact_id: fact["equals"] for fact_id, fact in facts.items() if "equals" in fact}
    assert pairs == {"run_early_gained": "@early_gained", "run_early_lost": "@early_lost",
                     "run_late_gained": "@gained", "run_late_lost": "@lost"}, pairs
    assert figures.unequal(facts, figures.load_sources(ROOT)) == []


def test_a_run_figure_that_differs_from_contrasts_own_fails(tree_copy, capsys):
    facts_path = tree_copy / "docs" / "facts.json"
    facts = json.loads(facts_path.read_text(encoding="utf-8"))
    facts["facts"]["run_late_lost"]["stated"] = 8
    facts_path.write_text(json.dumps(facts), encoding="utf-8")
    code, out = run(["--root", str(tree_copy), "--check", "docs/ARCHITECTURE.md"], capsys)
    assert code == 1, out
    assert "docs/facts.json: fact run_late_lost is 8 but fact lost, which it must equal, is 9" in out


def test_equals_that_names_no_fact_is_refused(tree_copy, capsys):
    facts_path = tree_copy / "docs" / "facts.json"
    facts = json.loads(facts_path.read_text(encoding="utf-8"))
    facts["facts"]["run_late_lost"]["equals"] = "@lost_orders_late"
    facts_path.write_text(json.dumps(facts), encoding="utf-8")
    code, out = run(["--root", str(tree_copy), "--check", "docs/ARCHITECTURE.md"], capsys)
    assert code == 2, out
    assert "fact run_late_lost: equals names no fact: '@lost_orders_late'" in out
