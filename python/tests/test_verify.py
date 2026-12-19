"""scripts/verify.sh, the one command that sets a running Contrast beside the reference.

A stand-in for the API serves the five answers the script reads, with the Friday's figures under one reading of the
shelf life's last day. With the right figures the script passes on every line; with any one figure changed it fails
on that line alone, ends on FAIL and exits 1; with no installation at the address, an answer of another shape or a
python3 older than 3.10 it fails with one line that says so, never a traceback. The expected side is the reference calculation over data/dataset/, which the script runs itself.
"""

import http.server
import json
import os
import pathlib
import subprocess
import sys
import threading

import pytest

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
SCRIPT = ROOT / "scripts" / "verify.sh"
EPISODE = "se-1-PART001-1"
TODAY = "a91f55ee-528e-43a5-9dfc-97b445ea05e6"
LATE = "d9882c88-e199-4d8b-a7c6-42243814230c"
LOTS = {"too_soon": "7c6c1fec-05e8-4c04-864c-c1be8d6d942e", "counts": "d205327a-20e4-4eb7-a7a7-1fb601614e7a"}
# The Friday's figures under each reading, as the reviewed answers and the page give them.
FRIDAY = {
    "too_soon": {"ready": 94, "short": 3, "lateFreed": 104, "lateLost": 9, "recommendedFreed": 56,
                 "recommendedLost": 0, "lateFull": 440, "lastWithout": 119, "firstWith": 120},
    "counts": {"ready": 94, "short": 3, "lateFreed": 113, "lateLost": 10, "recommendedFreed": 56,
               "recommendedLost": 0, "lateFull": 440, "lastWithout": 119, "firstWith": 120},
}
# The start of the line each figure is printed on.
LINE = {
    "ready": "orders due now, ready to pack",
    "short": "orders due now, short",
    "lateFreed": "the late delivery (d9882c88, 440 packs of candy canes), orders it makes ready",
    "lateLost": "the late delivery (d9882c88, 440 packs of candy canes), ready orders it leaves short",
    "recommendedFreed": "the recommended delivery (a91f55ee, 117 packs), orders it makes ready",
    "recommendedLost": "the recommended delivery (a91f55ee, 117 packs), ready orders it leaves short",
    "lateFull": "the late delivery's packs in full",
    "lastWithout": "the last pack of the late delivery that costs no ready order",
    "firstWith": "the first pack that costs one",
    "lotTooSoon": "next lot of gingerbread cookies when the last day does not count",
    "lotCounts": "next lot of gingerbread cookies when the last day counts",
}


def answers(reading, figures, lots, revision=0):
    """The five answers of the API the script reads, cut to the fields it reads."""
    other = "counts" if reading == "too_soon" else "too_soon"
    effect = lambda gained, lost: {"computed": True, "ordersGained": gained, "ordersLost": lost}
    return {
        "/lots/next": {"shelfLifeLastDay": reading, "lot": {"lotId": lots[reading]},
                       "otherReading": {"shelfLifeLastDay": other, "lot": {"lotId": lots[other]}}},
        "/board": {"context": {"revision": revision},
                   "summary": {"dueNow": {"ready": {"orders": figures["ready"]}, "short": {"orders": figures["short"]}}}},
        "/shortages": {"items": [{"partId": "PART015", "episodeId": "se-1-PART015-1"},
                                 {"partId": "PART001", "episodeId": EPISODE}]},
        "/shortages/" + EPISODE: {
            "shortage": {"decisionIssue": {"options": [
                {"optionId": "ask_dock", "shipmentId": TODAY,
                 "effect": effect(figures["recommendedFreed"], figures["recommendedLost"])},
                {"optionId": "chase_supplier", "shipmentId": LATE, "effect": effect(figures["lateFreed"], figures["lateLost"])},
                {"optionId": "hold_review", "shipmentId": None, "effect": None}]}},
            "evidence": {"rulesPick": "ask_dock"}},
        "/shortages/" + EPISODE + "/packs": {"packs": {"shipmentId": LATE, "fullQuantity": figures["lateFull"], "steps": [
            {"from": 0, "to": 0, "ordersLost": 0},
            {"from": 1, "to": figures["lastWithout"], "ordersLost": 0},
            {"from": figures["firstWith"], "to": figures["firstWith"], "ordersLost": 1},
            {"from": figures["firstWith"] + 1, "to": figures["lateFull"], "ordersLost": figures["lateLost"]}]}},
    }


class StandIn:
    """A web server on a free local port that answers the API's GET paths from a table."""

    def __init__(self, table):
        requests = self.requests = []

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                requests.append(self.path)
                path = self.path.split("?")[0]
                body = table.get(path.removeprefix("/contrast/api/v1")) if path.startswith("/contrast/api/v1/") else None
                self.send_response(200 if body is not None else 404)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(json.dumps(body if body is not None else {"code": "not_found"}).encode())

            def log_message(self, *args):
                pass

        self.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.address = "http://127.0.0.1:%d" % self.server.server_address[1]
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def close(self):
        self.server.shutdown()
        self.server.server_close()


def verify(table, address=None):
    """Runs the script against a stand-in that serves table; returns its exit status, its lines and the requests."""
    stand_in = StandIn(table)
    try:
        run = subprocess.run(["bash", str(SCRIPT), address or stand_in.address], capture_output=True, text=True,
                             timeout=300, check=False)
    finally:
        stand_in.close()
    assert run.stderr == "", run.stderr
    return run.returncode, run.stdout.splitlines(), stand_in.requests


def figure_lines(lines):
    return [line for line in lines if line.startswith(("PASS  ", "FAIL  "))]


@pytest.mark.parametrize("reading", sorted(FRIDAY))
def test_the_friday_figures_pass_under_each_reading(reading):
    status, lines, requests = verify(answers(reading, FRIDAY[reading], LOTS))
    assert status == 0, lines
    assert lines[-1] == "PASS"
    assert "shelf life's last day: %s" % reading in lines[0] and "tests/reference/allocation.py" in lines[0]
    rows = figure_lines(lines)
    want = dict(FRIDAY[reading], lotTooSoon="7c6c1fec", lotCounts="d205327a")
    assert rows == ["PASS  %s: expected %s, actual %s" % (LINE[key], want[key], want[key]) for key in LINE]
    # Nothing but reads, and the packs asked of the late delivery.
    assert "/contrast/api/v1/shortages/%s/packs?shipmentId=%s" % (EPISODE, LATE) in requests


@pytest.mark.parametrize("key", sorted(FRIDAY["too_soon"]))
def test_one_wrong_figure_fails_on_its_own_line(key):
    wrong = dict(FRIDAY["too_soon"])
    wrong[key] += 1
    status, lines, _ = verify(answers("too_soon", wrong, LOTS))
    assert status == 1, lines
    assert lines[-1] == "FAIL"
    failed = [line for line in figure_lines(lines) if line.startswith("FAIL")]
    assert failed == ["FAIL  %s: expected %s, actual %s" % (LINE[key], FRIDAY["too_soon"][key], wrong[key])]
    assert len(figure_lines(lines)) == len(LINE)


@pytest.mark.parametrize("reading", sorted(LOTS))
def test_a_wrong_next_lot_fails_under_the_reading_it_was_given_for(reading):
    lots = dict(LOTS)
    lots[reading] = "00000000-0000-4000-8000-000000000000"
    status, lines, _ = verify(answers("too_soon", FRIDAY["too_soon"], lots))
    assert status == 1 and lines[-1] == "FAIL", lines
    failed = [line for line in figure_lines(lines) if line.startswith("FAIL")]
    key = "lotTooSoon" if reading == "too_soon" else "lotCounts"
    assert failed == ["FAIL  %s: expected %s, actual 00000000" % (LINE[key], LOTS[reading][:8])]


def test_the_other_readings_figures_fail_and_a_changed_workspace_is_named():
    # The figures of the reading that counts the last day, served by an installation that says it does not, in a
    # workspace that has moved on: the late delivery's two lines fail and the last lines say what to do.
    status, lines, _ = verify(answers("too_soon", FRIDAY["counts"], LOTS, revision=4))
    assert status == 1, lines
    assert [line.split(":")[0] for line in figure_lines(lines) if line.startswith("FAIL")] == [
        "FAIL  " + LINE["lateFreed"], "FAIL  " + LINE["lateLost"]]
    assert lines[-2].startswith("The workspace has changed since the start (revision 4): press Reset this workspace")
    assert lines[-1] == "FAIL"


def test_no_installation_at_the_address_fails_with_one_line():
    stand_in = StandIn({})
    stand_in.close()
    run = subprocess.run(["bash", str(SCRIPT), stand_in.address], capture_output=True, text=True, timeout=120, check=False)
    lines = run.stdout.splitlines()
    assert run.returncode == 1 and lines[-1] == "FAIL", (run.returncode, lines)
    assert len(lines) == 2 and lines[0].startswith("verify: GET /lots/next?part=PART004&quantity=1 gave no answer")
    assert lines[0].endswith("at %s: check the address and that Contrast is ready, then run this again" % stand_in.address)


def ends_on_one_fail_line(run):
    """The script's end when it cannot read the figures: exit 1, one line that says why, the last line FAIL, and no
    traceback anywhere."""
    lines = run.stdout.splitlines()
    assert run.returncode == 1, (run.returncode, lines, run.stderr)
    assert lines[-1] == "FAIL", lines
    said = [line for line in lines if line.startswith("verify:")]
    assert len(said) == 1, lines
    assert "Traceback" not in run.stdout and "Traceback" not in run.stderr, run.stderr
    return said[0]


def verify_run(table, env=None):
    stand_in = StandIn(table)
    try:
        return subprocess.run(["bash", str(SCRIPT), stand_in.address], capture_output=True, text=True, timeout=300,
                              check=False, env=env), stand_in.address
    finally:
        stand_in.close()


def test_a_board_without_its_summary_fails_on_one_line_that_names_the_answer():
    table = answers("too_soon", FRIDAY["too_soon"], LOTS)
    del table["/board"]["summary"]
    run, address = verify_run(table)
    said = ends_on_one_fail_line(run)
    assert said == ("verify: an answer at %s does not hold what this script reads (KeyError: 'summary'): run the script "
                    "from the same version of Contrast as the running one" % address)


def test_packs_with_no_steps_listed_fail_on_one_line_that_names_the_answer():
    table = answers("too_soon", FRIDAY["too_soon"], LOTS)
    table["/shortages/" + EPISODE + "/packs"]["packs"]["steps"] = None
    run, address = verify_run(table)
    said = ends_on_one_fail_line(run)
    assert said.startswith("verify: an answer at %s does not hold what this script reads (TypeError: " % address)
    assert said.endswith("): run the script from the same version of Contrast as the running one")


def test_a_python_older_than_3_10_is_named_before_anything_runs(tmp_path):
    # A python3 on the path that answers as 3.9.18 would: the real interpreter with its version made to read 3.9.18,
    # for the one command the script asks its version with. Anything else it is asked to run fails, so a script that
    # went on to its figures would show it.
    stand_in_python = tmp_path / "python3"
    stand_in_python.write_text(
        "#!%s\n"
        "import sys\n"
        "args = [arg for arg in sys.argv[1:] if arg != '-I']\n"
        "if args[:1] != ['-c']:\n"
        "    raise SystemExit('Traceback (most recent call last): this python3 runs only -c')\n"
        "sys.version_info = (3, 9, 18, 'final', 0)\n"
        "sys.argv = ['-c'] + args[2:]\n"
        "exec(compile(args[1], '<string>', 'exec'))\n" % sys.executable)
    stand_in_python.chmod(0o755)
    env = dict(os.environ, PATH="%s:%s" % (tmp_path, os.environ.get("PATH", "")))
    run, _ = verify_run(answers("too_soon", FRIDAY["too_soon"], LOTS), env=env)
    said = ends_on_one_fail_line(run)
    assert said == ("verify: python3 is 3.9.18; this needs Python 3.10 or later: install it, then run this again")
