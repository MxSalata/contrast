"""Where each short part runs out in the queue, from figures_json, held to the reference's caneRunOut.

figures_json gives runOut: one entry per short part, by part id, with the largest queue position
among the plan's orders whose picks hold the part (null when none does), that order's id, and the
part's usable units at the start of the plan. On F3 the one short part is the candy canes, and
extras.json caneRunOut holds the expected figures by key.
"""

import json

from conftest import FRIDAY, build_input
from test_evidence import CANES, compare, friday_text, index, nonempty, ok_result

RUN_OUT_KEYS = {"partId", "runOutPosition", "runOutOrderId", "usableUnits"}


def run_out_of(text):
    figures = ok_result("figures_json", text)
    assert "runOut" in figures, "figures_json gives no runOut; its keys are " + repr(sorted(figures))
    entries = figures["runOut"]
    assert isinstance(entries, list), "runOut is " + type(entries).__name__ + ", not a list"
    for entry in entries:
        assert set(entry) == RUN_OUT_KEYS, "a runOut entry's keys are " + repr(sorted(entry))
    assert [entry["partId"] for entry in entries] == sorted({entry["partId"] for entry in entries})
    return entries


def short_parts(plan):
    return [row["partId"] for row in plan["parts"] if row["short"] is True]


def test_the_canes_run_out_where_the_reference_says(extras):
    entries = run_out_of(friday_text())
    stored = extras["caneRunOut"]
    assert stored["partId"] == CANES
    entry = index(entries, "partId", "runOut")[CANES]
    compare({"partId": stored["partId"], "runOutPosition": stored["runOutPosition"],
             "runOutOrderId": stored["runOutOrderId"], "usableUnits": stored["usableUnits"]},
            entry, "the canes' runOut against caneRunOut")
    # Where the canes run out comes before the first order short of them.
    assert entry["runOutPosition"] < stored["firstShortPosition"]


def test_run_out_lists_exactly_the_short_parts_of_the_plan(extras):
    entries = run_out_of(friday_text())
    plan = ok_result("plan_json", friday_text())
    # The reference holds a shortage for the canes alone on Friday.
    assert set(index(extras["shortageFriday"], "part", "extras.json shortageFriday")) == {CANES}
    assert [entry["partId"] for entry in entries] == short_parts(plan) == [CANES]


def test_the_run_out_order_is_the_last_ready_order_that_picks_the_part(extras):
    entry = index(run_out_of(friday_text()), "partId", "runOut")[CANES]
    plan = ok_result("plan_json", friday_text())
    taking = nonempty([order for order in plan["orders"] if any(pick["partId"] == CANES for pick in order["picks"])],
                      "the orders whose picks hold canes")
    last = max(taking, key=lambda order: order["position"])
    assert (last["orderId"], last["position"]) == (entry["runOutOrderId"], entry["runOutPosition"])
    assert len(taking) == extras["caneRunOut"]["ordersTaking"]
    assert sum(pick["quantity"] for order in taking for pick in order["picks"]
               if pick["partId"] == CANES) == extras["caneRunOut"]["unitsTaken"]


def test_after_the_due_now_release_no_ready_order_picks_canes_and_the_position_is_null(extras, released_due_now):
    text = json.dumps(build_input(FRIDAY, releases=released_due_now["releases"],
                                  reservations=released_due_now["reservations"]))
    entry = index(run_out_of(text), "partId", "runOut")[CANES]
    # The release reserves every usable cane, so none is left at the start for the orders still in the queue.
    reserved = extras["afterReleaseOfDueNow"]["reservedUnitsByPart"][CANES]
    assert reserved == extras["caneRunOut"]["usableUnits"]
    compare({"partId": CANES, "runOutPosition": None, "runOutOrderId": None,
             "usableUnits": extras["caneRunOut"]["usableUnits"] - reserved},
            entry, "the canes' runOut after the release")
