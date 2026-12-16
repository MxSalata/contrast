#!/usr/bin/env python3
"""Checks the humidity dataset, data/weather/fixture.json, offline, and can fetch a candidate to compare it with.

Usage:
  python3 -I scripts/data/humidity.py [--check [FILE]]
  python3 -I scripts/data/humidity.py --fetch [--out DIR]

--check (the default) reads FILE (data/weather/fixture.json when not given) and checks, with no network: every key
with its type; 48 readings in hour order with no gap or repeat; each shown hour shiftDays after its recorded hour; the
two windows against the first and last readings; every value a whole number from 0 to 100; the coordinates against
LOC-WARE-001 in data/dataset/locations.csv (skipped when that file is not there); and the expected spells against the
damp-spell rule, computed here again from the readings. One line per check, exit 1 when any does not hold.

--fetch asks Open-Meteo's archive again for the recorded window at the warehouse's coordinates, rebuilds the file the
same way in memory, and prints the readings, the provenance and the derived outcome that differ from the committed
file. With --out DIR it writes the candidate, fixture.json and its SHA256SUMS, into DIR, never into data/weather/: the
committed file is what Contrast runs on, and replacing it is a reviewed change. No key and no account are needed. Exit
3 when the archive cannot be reached.
"""
import argparse
import csv
import datetime
import hashlib
import json
import os
import sys
import urllib.parse
import urllib.request

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DATASET = os.path.join(ROOT, "data", "weather", "fixture.json")
LOCATIONS = os.path.join(ROOT, "data", "dataset", "locations.csv")
LOCATION_ID = "LOC-WARE-001"
READINGS = 48
ARCHIVE = "https://archive-api.open-meteo.com/v1/archive"
TIMEOUT = 20

# Every key of the file with its type, in the file's order.
KEYS = [
    ("what", str), ("provider", str), ("requestedCoordinates", dict), ("gridCoordinates", dict),
    ("recordedWindowUtc", dict), ("shownAsUtc", dict), ("shiftDays", int), ("fetchedOn", str),
    ("locationId", str), ("licence", str), ("credit", str), ("readings", list), ("expected", dict),
]


def instant(text):
    """A UTC instant of the file ("2026-12-11T13:00:00Z") as a datetime, or None when it is not one."""
    try:
        return datetime.datetime.strptime(text, "%Y-%m-%dT%H:%M:%SZ")
    except (TypeError, ValueError):
        return None


def text(moment):
    return moment.strftime("%Y-%m-%dT%H:%M:%SZ")


def whole(value):
    return isinstance(value, int) and not isinstance(value, bool)


def spells(readings, threshold, min_hours):
    """The damp spells the rule gives: each run of at least min_hours hours in a row at or above threshold per cent,
    with its id from the first hour, first and last hour, hours, peak, and state active when the run reaches the last
    reading, else ended."""
    found, run = [], []
    for i, reading in enumerate(readings):
        if reading["relativeHumidityPct"] >= threshold:
            run.append(reading)
        if run and (reading["relativeHumidityPct"] < threshold or i == len(readings) - 1):
            if len(run) >= min_hours:
                first, last = instant(run[0]["observedAt"]), instant(run[-1]["observedAt"])
                found.append({
                    "id": "ex-fixture-" + first.strftime("%Y%m%d%H"),
                    "firstHourAt": text(first),
                    "lastHourAt": text(last),
                    "hours": len(run),
                    "peakPct": max(r["relativeHumidityPct"] for r in run),
                    "state": "active" if run[-1] is readings[-1] else "ended",
                })
            run = []
    return found


def coordinates(row_text):
    lat, _, lon = row_text.partition(",")
    return float(lat), float(lon)


def check(document, locations=LOCATIONS):
    """The checks of --check on a parsed document: a list of (name, outcome, sentence), outcome "holds", "fails" or
    "skipped"."""
    out = []

    def add(name, failures, skipped=""):
        if skipped:
            out.append((name, "skipped", skipped))
        elif failures:
            out.append((name, "fails", failures[0]))
        else:
            out.append((name, "holds", ""))

    bad = []
    if not isinstance(document, dict):
        bad.append("the file is not a JSON object")
    else:
        for key, kind in KEYS:
            if key not in document:
                bad.append("the key %s is missing" % key)
            elif not (whole(document[key]) if kind is int else isinstance(document[key], kind)):
                bad.append("the key %s is not %s" % (key, {str: "text", dict: "an object", list: "a list", int: "a whole number"}[kind]))
        if not bad and document["locationId"] != LOCATION_ID:
            bad.append("locationId is %s, not %s" % (document["locationId"], LOCATION_ID))
    add("keys", bad)
    if bad:
        return out

    readings = document["readings"]
    bad = []
    if len(readings) != READINGS:
        bad.append("there are %d readings, not %d" % (len(readings), READINGS))
    hours = []
    for i, reading in enumerate(readings):
        at = instant(reading.get("observedAt")) if isinstance(reading, dict) else None
        if at is None or at.minute or at.second:
            bad.append("reading %d has no whole UTC hour in observedAt" % (i + 1))
            break
        if hours and at - hours[-1] != datetime.timedelta(hours=1):
            bad.append("reading %d (%s) does not follow reading %d by one hour" % (i + 1, text(at), i))
            break
        hours.append(at)
    add("hours", bad)
    if bad:
        return out

    shift = datetime.timedelta(days=document["shiftDays"])
    bad = []
    for i, reading in enumerate(readings):
        recorded = instant(reading.get("recordedAt"))
        if recorded is None or recorded + shift != hours[i]:
            bad.append("reading %d is not shown %d days after its recorded hour" % (i + 1, document["shiftDays"]))
            break
    add("shift", bad)

    bad = []
    for key, field in (("recordedWindowUtc", "recordedAt"), ("shownAsUtc", "observedAt")):
        window = document[key]
        if window.get("first") != readings[0].get(field) or window.get("last") != readings[-1].get(field):
            bad.append("%s is not the first and last reading's %s" % (key, field))
    add("windows", bad)

    bad = ["reading %d's relativeHumidityPct is not a whole number from 0 to 100" % (i + 1)
           for i, r in enumerate(readings)
           if not (whole(r.get("relativeHumidityPct")) and 0 <= r["relativeHumidityPct"] <= 100)]
    add("values", bad)
    if bad:
        return out

    if not os.path.isfile(locations):
        add("coordinates", [], "skipped: locations.csv not here")
    else:
        bad = []
        with open(locations, encoding="utf-8", newline="") as f:
            rows = [row for row in csv.DictReader(f) if row.get("ID") == LOCATION_ID]
        if not rows:
            bad.append("locations.csv has no row %s" % LOCATION_ID)
        else:
            lat, lon = coordinates(rows[0]["Coordinates"])
            asked = document["requestedCoordinates"]
            if (asked.get("latitude"), asked.get("longitude")) != (lat, lon):
                bad.append("requestedCoordinates are not %s's in locations.csv (%s, %s)" % (LOCATION_ID, lat, lon))
        add("coordinates", bad)

    bad = []
    expected = document["expected"]
    with_ = expected.get("with", {})
    derived = spells(readings, with_.get("CONTRAST_HUMIDITY_THRESHOLD_PCT"), with_.get("CONTRAST_HUMIDITY_MIN_HOURS"))
    if derived != expected.get("exposureEpisodes"):
        bad.append("expected.exposureEpisodes is not what the rule gives: %s" % json.dumps(derived))
    add("expected", bad)
    return out


def run_check(path):
    try:
        with open(path, encoding="utf-8") as f:
            document = json.load(f)
    except (OSError, ValueError) as error:
        print("FAIL  %s could not be read as JSON (%s)" % (path, error))
        return 1
    results = check(document)
    failed = 0
    for name, outcome, sentence in results:
        if outcome == "holds":
            print("ok    %s" % name)
        elif outcome == "skipped":
            print("skip  %s: %s" % (name, sentence))
        else:
            failed += 1
            print("FAIL  %s: %s" % (name, sentence))
    if failed or len(results) != 7:
        print("humidity dataset: %d checks, %d do not hold" % (len(results), failed or 1))
        return 1
    print("humidity dataset: 7 checks, all hold")
    return 0


def fetch(document):
    """The archive's answer for the document's recorded window and requested coordinates, as JSON."""
    first = document["recordedWindowUtc"]["first"][:10]
    last = document["recordedWindowUtc"]["last"][:10]
    query = urllib.parse.urlencode({
        "latitude": document["requestedCoordinates"]["latitude"],
        "longitude": document["requestedCoordinates"]["longitude"],
        "start_date": first, "end_date": last, "hourly": "relative_humidity_2m", "timezone": "UTC",
    })
    with urllib.request.urlopen(ARCHIVE + "?" + query, timeout=TIMEOUT) as answer:
        return json.load(answer)


def rebuild(document, answer, today):
    """The candidate: the committed document with the archive's grid cell and values, the readings re-dated by
    shiftDays, expected recomputed and fetchedOn today. Keys keep their order."""
    shift = datetime.timedelta(days=document["shiftDays"])
    values = dict(zip(answer["hourly"]["time"], answer["hourly"]["relative_humidity_2m"]))
    first = instant(document["recordedWindowUtc"]["first"])
    readings = []
    for i in range(READINGS):
        recorded = first + datetime.timedelta(hours=i)
        value = values.get(recorded.strftime("%Y-%m-%dT%H:%M"))
        readings.append({"observedAt": text(recorded + shift), "recordedAt": text(recorded),
                         "relativeHumidityPct": None if value is None else round(value)})
    candidate = json.loads(json.dumps(document))
    candidate["gridCoordinates"]["latitude"] = answer.get("latitude")
    candidate["gridCoordinates"]["longitude"] = answer.get("longitude")
    candidate["fetchedOn"] = today
    candidate["readings"] = readings
    with_ = candidate["expected"]["with"]
    if all(r["relativeHumidityPct"] is not None for r in readings):
        candidate["expected"]["exposureEpisodes"] = spells(
            readings, with_["CONTRAST_HUMIDITY_THRESHOLD_PCT"], with_["CONTRAST_HUMIDITY_MIN_HOURS"])
    return candidate


def differences(committed, candidate):
    """Lines saying what differs: readings, then provenance, then the derived outcome."""
    lines = []
    for old, new in zip(committed["readings"], candidate["readings"]):
        if old["relativeHumidityPct"] != new["relativeHumidityPct"]:
            lines.append("reading %s: %s committed, %s fetched" % (old["recordedAt"], old["relativeHumidityPct"], new["relativeHumidityPct"]))
    for key in ("latitude", "longitude"):
        if committed["gridCoordinates"].get(key) != candidate["gridCoordinates"].get(key):
            lines.append("grid cell %s: %s committed, %s fetched" % (key, committed["gridCoordinates"].get(key), candidate["gridCoordinates"].get(key)))
    if committed["expected"]["exposureEpisodes"] != candidate["expected"]["exposureEpisodes"]:
        lines.append("derived spells differ: %s fetched" % json.dumps(candidate["expected"]["exposureEpisodes"]))
    return lines


def write_candidate(candidate, out):
    target = os.path.realpath(out)
    if target == os.path.realpath(os.path.dirname(DATASET)):
        raise ValueError("--out may not be data/weather/: the committed file is replaced only by a reviewed change")
    os.makedirs(target, exist_ok=True)
    data = (json.dumps(candidate, indent=1, ensure_ascii=False)).encode("utf-8")
    with open(os.path.join(target, "fixture.json"), "wb") as f:
        f.write(data)
    with open(os.path.join(target, "SHA256SUMS"), "w", encoding="utf-8", newline="\n") as f:
        f.write("%s  fixture.json\n" % hashlib.sha256(data).hexdigest())
    return target


def run_fetch(out):
    with open(DATASET, encoding="utf-8") as f:
        committed = json.load(f)
    try:
        answer = fetch(committed)
    except Exception as error:  # the network, the archive, or its answer
        print("Could not reach archive-api.open-meteo.com (%s): the committed file is unchanged and Contrast does not need this step." % error)
        return 3
    candidate = rebuild(committed, answer, datetime.date.today().isoformat())
    lines = differences(committed, candidate)
    for line in lines:
        print(line)
    print("fetched: %d difference%s from the committed file" % (len(lines), "" if len(lines) == 1 else "s"))
    if out:
        print("candidate written to %s" % write_candidate(candidate, out))
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description="Checks the humidity dataset offline, or fetches a candidate to compare.")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--check", nargs="?", const=DATASET, metavar="FILE")
    group.add_argument("--fetch", action="store_true")
    parser.add_argument("--out", metavar="DIR")
    args = parser.parse_args(argv)
    if args.out and not args.fetch:
        parser.error("--out goes with --fetch")
    if args.fetch:
        return run_fetch(args.out)
    return run_check(args.check or DATASET)


if __name__ == "__main__":
    sys.exit(main())
