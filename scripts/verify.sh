#!/usr/bin/env bash
# Verifies a running Contrast against the reference: reads the headline figures of the contest's Friday from the API
# and sets each beside the figure the separate implementation in tests/reference/allocation.py (standard-library
# Python) works out from the same 17 data files. Run it from anywhere, with the address when it is not the default:
#   ./scripts/verify.sh
#   ./scripts/verify.sh http://localhost:8090
# It prints one line for each figure, with PASS or FAIL, what was expected and what the installation answered, then
# one last line, PASS or FAIL, and exits 1 when a figure differs or cannot be read. It changes nothing: every request
# is a GET. The figures follow the reading of the shelf life's last day the installation started with
# (CONTRAST_SHELF_LIFE_LAST_DAY), which the script reads from the API, so it holds under both settings.
#
# The figures: the orders due now that are ready and short; the orders the late delivery and the recommended delivery
# of candy canes would make ready and the ready orders each would leave short; the last pack of the late delivery
# that costs no ready order and the first that does; the next lot of gingerbread cookies under both readings.
#
# It needs python3 (3.10 or later) and the contest's data files in data/dataset/, which it downloads when they are
# missing, as the build does. The figures are those of a workspace as the start leaves it: after a release or a
# receipt, press "Reset this workspace" on the page first.

set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
ADDRESS=${1:-http://localhost:${CONTRAST_WEB_PORT:-8080}}

command -v python3 >/dev/null 2>&1 || { echo "verify: python3 was not found: install Python 3.10 or later, then run this again"; echo FAIL; exit 1; }
# The figures are worked out by Python 3.10 or later: an older python3 is named before any of it runs.
if ! version=$(python3 -I -c 'import sys; print("%d.%d.%d" % tuple(sys.version_info[:3])); sys.exit(sys.version_info < (3, 10))' 2>/dev/null); then
  echo "verify: python3 is ${version:-of a version it would not say}; this needs Python 3.10 or later: install it, then run this again"
  echo FAIL
  exit 1
fi
if ! ls "$ROOT"/data/dataset/*.csv >/dev/null 2>&1; then
  python3 -I "$ROOT/python/contrast_dataset/fetch.py" "$ROOT/data/dataset" --route hand >/dev/null || {
    echo "verify: the contest's data files could not be downloaded into data/dataset: run python3 -I python/contrast_dataset/fetch.py data/dataset --route hand, then this again"
    echo FAIL
    exit 1
  }
fi

exec python3 -I - "$ROOT" "${ADDRESS%/}" <<'PYTHON'
import json
import sys
import time
import urllib.error
import urllib.request

ROOT, ADDRESS = sys.argv[1], sys.argv[2]
API = ADDRESS + "/contrast/api/v1"
CANES, GINGERBREAD = "PART001", "PART004"
READINGS = {"too_soon": "the last day does not count", "counts": "the last day counts"}


class Unread(Exception):
    """The installation did not give an answer the figures can be read from."""


def get(path, timeout=120):
    try:
        with urllib.request.urlopen(API + path, timeout=timeout) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        raise Unread("GET %s answered %d" % (path, error.code))
    except (OSError, ValueError) as error:
        raise Unread("GET %s gave no answer (%s)" % (path, error))


def shortage():
    """The candy canes' shortage with the effect of both deliveries worked out; the analysis of a start that has just
    returned takes up to about a minute, so this waits for it, three minutes at most."""
    until = time.monotonic() + 180
    while True:
        found = [item for item in get("/shortages")["items"] if item["partId"] == CANES]
        if found:
            answer = get("/shortages/" + found[0]["episodeId"])
            options = {o["optionId"]: o for o in answer["shortage"]["decisionIssue"]["options"] if o.get("shipmentId")}
            pick = answer["evidence"].get("rulesPick")
            if pick in options and len(options) > 1 and all((o.get("effect") or {}).get("computed") for o in options.values()):
                return found[0]["episodeId"], options, pick
        if time.monotonic() > until:
            raise Unread("the candy canes' shortage has no worked-out options yet")
        time.sleep(5)


def actual():
    """The installation's figures, each read from the answer the page itself reads."""
    lot = get("/lots/next?part=%s&quantity=1" % GINGERBREAD)
    reading = lot["shelfLifeLastDay"]
    if reading not in READINGS or not lot.get("lot") or not (lot.get("otherReading") or {}).get("lot"):
        raise Unread("GET /lots/next does not name the gingerbread cookies' lot under both readings")
    other = "counts" if reading == "too_soon" else "too_soon"
    board = get("/board")
    due = board["summary"]["dueNow"]
    episode, options, pick = shortage()
    late = [o for name, o in options.items() if name != pick][0]
    packs = get("/shortages/%s/packs?shipmentId=%s" % (episode, late["shipmentId"]), timeout=300)["packs"]
    last, first = None, None
    for step in packs["steps"]:
        if step["ordersLost"] > 0:
            first = step["from"]
            break
        last = step["to"]
    return {"reading": reading, "revision": board["context"]["revision"],
            "ready": due["ready"]["orders"], "short": due["short"]["orders"],
            "late": late["shipmentId"], "lateFull": packs["fullQuantity"],
            "lateFreed": late["effect"]["ordersGained"], "lateLost": late["effect"]["ordersLost"],
            "recommended": options[pick]["shipmentId"],
            "recommendedFreed": options[pick]["effect"]["ordersGained"], "recommendedLost": options[pick]["effect"]["ordersLost"],
            "lastWithout": last, "firstWith": first,
            "lot": {reading: lot["lot"]["lotId"], other: lot["otherReading"]["lot"]["lotId"]}}


def expected(reading, late, recommended):
    """The reference's own figures for the same data, under the same reading, for the same two deliveries."""
    sys.path.insert(0, ROOT + "/tests/reference")
    import allocation as ref
    ref.LAST_DAY_COUNTS = reading == "counts"
    day, lots = ref.PLANNING_DATE, ref.supplied_lots()
    base, _, _ = ref.plan(day, lots)
    now = [row for row in base.values() if row["dueGroup"] in ("overdue", "today")]

    def lost(rows):
        return sum(1 for order, row in rows.items() if base[order]["state"] == "ready" and row["state"] != "ready")

    # The late delivery pack by pack, its other lines received in full: the first quantity that costs a ready order.
    whole = ref.hypo_for(late)
    full = sum(lot["qty"] for lot in whole if lot["part"] == CANES)
    first = None
    for quantity in range(1, full + 1):
        some = [dict(lot, qty=quantity) if lot["part"] == CANES else lot for lot in whole]
        if lost(ref.plan(day, lots + some)[0]):
            first = quantity
            break
    late_effect, recommended_effect = ref.effect(day, base, late)[0], ref.effect(day, base, recommended)[0]
    return {"ready": sum(1 for row in now if row["state"] == "ready"), "short": sum(1 for row in now if row["state"] == "short"),
            "lateFull": full, "lateFreed": late_effect["ordersGained"], "lateLost": late_effect["ordersLost"],
            "recommendedFull": sum(lot["qty"] for lot in ref.hypo_for(recommended) if lot["part"] == CANES),
            "recommendedFreed": recommended_effect["ordersGained"], "recommendedLost": recommended_effect["ordersLost"],
            "lastWithout": None if first is None else first - 1, "firstWith": first,
            "lot": {name: ref.next_lots(day, lots, GINGERBREAD, 1, inclusive=name == "counts")["lot"]["lotId"] for name in READINGS}}


def main():
    try:
        return compare()
    except Unread as error:
        print("verify: %s at %s: check the address and that Contrast is ready, then run this again" % (error, ADDRESS))
    except (KeyError, TypeError, IndexError, ValueError) as error:
        # An answer of another shape than the one this script reads: a script and an installation of two versions.
        print("verify: an answer at %s does not hold what this script reads (%s: %s): run the script from the same "
              "version of Contrast as the running one" % (ADDRESS, type(error).__name__, error))
    print("FAIL")
    return 1


def compare():
    a = actual()
    e = expected(a["reading"], a["late"], a["recommended"])
    print("Contrast at %s, shelf life's last day: %s (%s); reference: tests/reference/allocation.py over data/dataset"
          % (ADDRESS, a["reading"], READINGS[a["reading"]]))
    late = "the late delivery (%s, %s packs of candy canes)" % (a["late"][:8], e["lateFull"])
    recommended = "the recommended delivery (%s, %s packs)" % (a["recommended"][:8], e["recommendedFull"])
    rows = [("orders due now, ready to pack", e["ready"], a["ready"]),
            ("orders due now, short", e["short"], a["short"]),
            (late + ", orders it makes ready", e["lateFreed"], a["lateFreed"]),
            (late + ", ready orders it leaves short", e["lateLost"], a["lateLost"]),
            (recommended + ", orders it makes ready", e["recommendedFreed"], a["recommendedFreed"]),
            (recommended + ", ready orders it leaves short", e["recommendedLost"], a["recommendedLost"]),
            ("the late delivery's packs in full", e["lateFull"], a["lateFull"]),
            ("the last pack of the late delivery that costs no ready order", e["lastWithout"], a["lastWithout"]),
            ("the first pack that costs one", e["firstWith"], a["firstWith"])]
    rows += [("next lot of gingerbread cookies when %s" % READINGS[name], e["lot"][name][:8], a["lot"][name][:8])
             for name in READINGS]
    failed = 0
    for name, want, got in rows:
        ok = want is not None and want == got
        failed += not ok
        print("%s  %s: expected %s, actual %s" % ("PASS" if ok else "FAIL", name, want, got))
    if failed and a["revision"] != 0:
        print("The workspace has changed since the start (revision %s): press Reset this workspace on the page, then run this again."
              % a["revision"])
    print("FAIL" if failed else "PASS")
    return 1 if failed else 0


sys.exit(main())
PYTHON
