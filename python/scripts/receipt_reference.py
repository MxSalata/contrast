"""Write tests/reference/receipts.json, the reference figures of the receipt preview, from a figures file.

Usage: python3 -I python/scripts/receipt_reference.py FIGURES [OUT]

FIGURES is the JSON file the reference calculation wrote for dock receipts on the Friday snapshot: each scenario's
receipt lots, the plan's counts after them, the change against the plan they were added to, the parts short and each
line's figures, and the two scans of the 117 packs over every boundary date. OUT defaults to tests/reference/
receipts.json in this repository. Only figures, ids and dates are copied, never a scenario's prose, and each scenario
is put in the form of one preview: the receipt it previews, the receipts already recorded under it, whether the
orders due now were released first, and what the engine must answer. The output is the same bytes for the same
FIGURES.
"""

import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
DEFAULT_OUT = ROOT / "tests" / "reference" / "receipts.json"

# Which supply shipment each scenario receives, by the start of its key: the 117 packs, or the late three lines.
SHIPMENT_OF = (("a91_", "a91f55ee"), ("after_release_a91", "a91f55ee"), ("d988_", "d9882c88"),
               ("after_release_d988", "d9882c88"), ("second_after_first", "d9882c88"))
# The scenario whose two receipts are previewed as the second after the first was recorded.
BOTH = "both"
SECOND = "second_after_first"
COUNT_KEYS = ("ordersGained", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets",
              "gainedDueNow", "gainedByDueGroup", "lostByPart", "otherStateChanges")
LINE_KEYS = ("partId", "expiryDate", "waitingOrders", "waitingDueNow", "suitedOrders", "suitedDueNow",
             "earliestBoundary", "everyOrderFrom", "expiredOnArrival", "gainedUsingLot")
SCAN_KEYS = ("expiryDate", "ordersGained", "gainedDueNow", "basketsGained", "ordersLost", "otherStateChanges",
             "waitingOrders", "suitedOrders", "suitedDueNow", "unitsPicked", "shortAfter")


def shipment_of(key):
    for start, shipment in SHIPMENT_OF:
        if key.startswith(start):
            return shipment
    raise SystemExit("no shipment is known for the scenario " + key)


def short_parts(rows):
    return [{"partId": row["partId"], "ordersBlocked": row["ordersBlocked"],
             "dueNowBlocked": row["ordersByDueGroup"]["overdue"] + row["ordersByDueGroup"]["today"]} for row in rows]


def counts(stored):
    """The plan's counts as the preview answers them: each state's orders and baskets, and the orders due now."""
    return {"ready": dict(stored["ready"]), "short": dict(stored["short"]),
            "noLastingStock": dict(stored["no_lasting_stock"]), "released": dict(stored["released"]),
            "dueNow": dict(stored["dueNow"])}


def order_rows(rows, *extra):
    return [dict({"orderId": row["orderId"], "position": row["position"], "dueGroup": row["dueGroup"],
                  "remainingBaskets": row["remainingBaskets"]}, **{key: row[key] for key in extra}) for row in rows]


def receipt(lots):
    """{"receiptId", "lines"} of lots that all belong to one receipt, the lines by part id."""
    ids = sorted({lot["lotId"].split(".", 1)[0] for lot in lots})
    if len(ids) != 1:
        raise SystemExit("the lots do not belong to one receipt: " + ", ".join(ids))
    lines = [{"partId": lot["partId"], "quantity": lot["quantity"], "expiryDate": lot["expiryDate"]}
             for lot in sorted(lots, key=lambda lot: lot["partId"])]
    return {"receiptId": ids[0], "lines": lines}


def scenario(key, stored, figures):
    scenarios = figures["scenarios"]
    against = stored["against"]
    out = {"shipment": shipment_of(key), "released": against == "afterReleaseOfDueNow", "recorded": []}
    if key == SECOND:
        # The late shipment previewed on the plan that already holds the 117 packs: the two receipts' lots are
        # the combined scenario's, the first one recorded and the second one previewed.
        lots = scenarios[BOTH]["receiptLots"]
        first = scenarios[against]["receiptLots"]
        first_ids = {lot["lotId"] for lot in first}
        out["recorded"] = [dict(receipt(first), shipment=shipment_of(against))]
        out["preview"] = receipt([lot for lot in lots if lot["lotId"] not in first_ids])
        out["shortBefore"] = short_parts(scenarios[against]["shortParts"])
        out["shortAfter"] = short_parts(scenarios[BOTH]["shortParts"])
        out["lines"] = None
        out["unitsPicked"] = None
    else:
        out["preview"] = receipt(stored["receiptLots"])
        base = figures["friday"] if against == "friday" else figures[against]
        out["shortBefore"] = short_parts(base["shortParts"])
        out["shortAfter"] = short_parts(stored["shortParts"])
        out["lines"] = [{name: line[name] for name in LINE_KEYS} for line in stored["lines"]]
        out["unitsPicked"] = dict(stored["receiptUnitsPicked"])
    change = stored["change"]
    out["after"] = counts(stored["counts"])
    out["change"] = {name: change[name] for name in COUNT_KEYS}
    out["change"]["gained"] = order_rows(change["gained"])
    out["change"]["lost"] = order_rows(change["lost"], "state", "blockingParts")
    out["change"]["other"] = [{"orderId": row["orderId"], "position": row["position"], "from": row["from"],
                               "to": row["to"]} for row in change["other"]]
    return out


def build(figures):
    scenarios = {key: scenario(key, stored, figures) for key, stored in sorted(figures["scenarios"].items())
                 if key != BOTH}
    return {
        "boundaries": {name: figures["boundaries"][name] for name in ("earliest", "latest", "dueNow")},
        "shipments": {key: {"id": value["id"], "lines": dict(value["lines"])}
                      for key, value in sorted(figures["shipments"].items())},
        "friday": {"after": counts(figures["friday"]["counts"]),
                   "shortAfter": short_parts(figures["friday"]["shortParts"])},
        "afterReleaseOfDueNow": {"released": figures["afterReleaseOfDueNow"]["released"],
                                 "after": counts(figures["afterReleaseOfDueNow"]["counts"]),
                                 "shortAfter": short_parts(figures["afterReleaseOfDueNow"]["shortParts"])},
        "scenarios": scenarios,
        "scans": {
            "friday": [{name: row[name] for name in SCAN_KEYS if name in row} for row in figures["a91ExpiryScan"]],
            "afterRelease": [{name: row[name] for name in SCAN_KEYS if name in row}
                             for row in figures["a91ExpiryScanAfterRelease"]],
        },
    }


def main(argv):
    if len(argv) not in (2, 3):
        raise SystemExit(__doc__.split("\n\n")[1])
    with open(argv[1], encoding="utf-8") as handle:
        figures = json.load(handle)
    out = pathlib.Path(argv[2]) if len(argv) == 3 else DEFAULT_OUT
    text = json.dumps(build(figures), indent=1, sort_keys=True, ensure_ascii=True) + "\n"
    out.write_text(text, encoding="utf-8", newline="\n")
    print("wrote " + str(out) + ": " + str(len(text.encode("utf-8"))) + " bytes")


if __name__ == "__main__":
    main(sys.argv)
