"""How long plan_json and effect_json take on F3, the Friday snapshot.

These measurements are kept apart from the correctness tests: the two measuring tests exist only
when the harness asks, with CONTRAST_TIMING=1 (no test of the suite is ever skipped, so without
it they are not defined at all), and each prints one line per limit, read with pytest -s:

    engine timing <name> <seconds>

<name> is the limit's name in the check table (plan_json, effect_json) and <seconds> has three
decimal places. The harness records each line with the hardware it ran on and compares it with
the limit; a line from any machine but the one the check names is not counted. plan_json is the
slowest of five runs; effect_json is the slowest over every undelivered shipment, each once.
"""

import json
import os
import time

from conftest import FRIDAY, build_input

# The measurements are defined only when the harness asks; the test of the line's form always runs.
ASKED = os.environ.get("CONTRAST_TIMING") == "1"

PLAN_RUNS = 5
NANOSECONDS_PER_MILLISECOND = 1000000


def seconds_text(nanoseconds):
    """Nanoseconds as seconds with three decimal places, rounded to the nearest millisecond."""
    milliseconds = (nanoseconds + NANOSECONDS_PER_MILLISECOND // 2) // NANOSECONDS_PER_MILLISECOND
    return str(milliseconds // 1000) + "." + str(milliseconds % 1000).zfill(3)


def timed(function, *texts):
    start = time.perf_counter_ns()
    answer = function(*texts)
    elapsed = time.perf_counter_ns() - start
    assert json.loads(answer)["ok"] is True, "a timed call did not answer ok: " + answer[:400]
    return elapsed


def report(name, nanoseconds):
    print("engine timing " + name + " " + seconds_text(nanoseconds), flush=True)


def test_the_seconds_are_written_with_three_places():
    assert [seconds_text(value) for value in (0, 499999, 500000, 312000000, 1000000000, 12345678901)] == [
        "0.000", "0.000", "0.001", "0.312", "1.000", "12.346"]


if ASKED:
    def test_plan_json_on_the_friday_snapshot():
        import contrast_engine

        text = json.dumps(build_input(FRIDAY))
        report("plan_json", max(timed(contrast_engine.plan_json, text) for _ in range(PLAN_RUNS)))

    def test_effect_json_on_every_undelivered_shipment(board):
        import contrast_engine

        text = json.dumps(build_input(FRIDAY))
        shipments = sorted(shipment["shipment"] for shipment in board["inbound"])
        assert shipments, "board.json lists no undelivered shipment"
        report("effect_json", max(timed(contrast_engine.effect_json, text, json.dumps({"shipmentId": shipment_id}))
                                  for shipment_id in shipments))
