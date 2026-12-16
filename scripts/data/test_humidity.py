"""Tests of scripts/data/humidity.py, with the standard library only and no network.

Run from the repository root: python3 -I -m unittest discover -s scripts/data -p "test_*.py"
"""
import contextlib
import copy
import io
import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import humidity  # noqa: E402

with open(humidity.DATASET, encoding="utf-8") as f:
    COMMITTED = json.load(f)


def outcomes(document, locations):
    return {name: (outcome, sentence) for name, outcome, sentence in humidity.check(document, locations)}


class CheckTest(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.mkdtemp()
        self.locations = os.path.join(self.folder, "locations.csv")
        lat, lon = COMMITTED["requestedCoordinates"]["latitude"], COMMITTED["requestedCoordinates"]["longitude"]
        with open(self.locations, "w", encoding="utf-8") as f:
            f.write('ID,Name,Type,Status,Street,City,State,Country,Zip,Coordinates\n')
            f.write('LOC-WARE-001,Warehouse,Warehouse,Active,Street,City,PA,USA,17111,"%.6f, %.6f"\n' % (lat, lon))

    def tearDown(self):
        os.remove(self.locations)
        os.rmdir(self.folder)

    def changed(self, change):
        document = copy.deepcopy(COMMITTED)
        change(document)
        return outcomes(document, self.locations)

    def test_committed_file_holds(self):
        got = outcomes(COMMITTED, self.locations)
        self.assertEqual(list(got), ["keys", "hours", "shift", "windows", "values", "coordinates", "expected"])
        self.assertTrue(all(outcome == "holds" for outcome, _ in got.values()), got)

    def test_main_on_committed_file(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = humidity.main(["--check"])
        self.assertEqual(code, 0)
        self.assertIn("humidity dataset: 7 checks, all hold", out.getvalue())

    def test_an_hour_removed(self):
        got = self.changed(lambda d: d["readings"].pop(10))
        self.assertEqual(got["hours"][0], "fails")
        self.assertIn("there are 47 readings, not 48", got["hours"][1])

    def test_a_value_of_101(self):
        def change(d):
            d["readings"][5]["relativeHumidityPct"] = 101
        got = self.changed(change)
        self.assertEqual(got["values"], ("fails", "reading 6's relativeHumidityPct is not a whole number from 0 to 100"))

    def test_an_hour_moved(self):
        def change(d):
            d["readings"][7]["observedAt"] = d["readings"][8]["observedAt"]
        got = self.changed(change)
        self.assertEqual(got["hours"][0], "fails")
        self.assertIn("reading 8", got["hours"][1])

    def test_a_shown_hour_not_shifted(self):
        def change(d):
            d["readings"][3]["recordedAt"] = d["readings"][4]["recordedAt"]
        got = self.changed(change)
        self.assertEqual(got["shift"], ("fails", "reading 4 is not shown 26 days after its recorded hour"))

    def test_a_coordinate_changed(self):
        def change(d):
            d["requestedCoordinates"]["latitude"] = 40.5
        got = self.changed(change)
        self.assertEqual(got["coordinates"][0], "fails")

    def test_coordinates_skipped_without_locations(self):
        got = outcomes(COMMITTED, os.path.join(self.folder, "absent.csv"))
        self.assertEqual(got["coordinates"], ("skipped", "skipped: locations.csv not here"))

    def test_expected_hours_changed(self):
        def change(d):
            d["expected"]["exposureEpisodes"][0]["hours"] = 10
        got = self.changed(change)
        self.assertEqual(got["expected"][0], "fails")

    def test_a_key_missing(self):
        got = self.changed(lambda d: d.pop("credit"))
        self.assertEqual(got["keys"], ("fails", "the key credit is missing"))

    def test_another_location(self):
        def change(d):
            d["locationId"] = "LOC-WARE-999"
        got = self.changed(change)
        self.assertEqual(got["keys"], ("fails", "locationId is LOC-WARE-999, not LOC-WARE-001"))

    def test_a_shown_window_a_day_late(self):
        late = COMMITTED["shownAsUtc"]["last"].replace("-11T", "-12T")
        self.assertNotEqual(late, COMMITTED["shownAsUtc"]["last"])

        def change(d):
            d["shownAsUtc"]["last"] = late
        got = self.changed(change)
        self.assertEqual(got["windows"], ("fails", "shownAsUtc is not the first and last reading's observedAt"))

    def test_a_recorded_window_changed(self):
        def change(d):
            d["recordedWindowUtc"]["first"] = d["readings"][1]["recordedAt"]
        got = self.changed(change)
        self.assertEqual(got["windows"], ("fails", "recordedWindowUtc is not the first and last reading's recordedAt"))

    def test_main_on_a_failing_file(self):
        document = copy.deepcopy(COMMITTED)
        document["expected"]["exposureEpisodes"][0]["hours"] = 10
        path = os.path.join(self.folder, "fixture.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(document, f)
        out = io.StringIO()
        try:
            with contextlib.redirect_stdout(out):
                code = humidity.main(["--check", path])
        finally:
            os.remove(path)
        self.assertEqual(code, 1)
        self.assertIn("FAIL  expected: ", out.getvalue())
        self.assertEqual(out.getvalue().strip().splitlines()[-1], "humidity dataset: 7 checks, 1 do not hold")

    def test_the_rule_gives_one_spell(self):
        self.assertEqual(humidity.spells(COMMITTED["readings"], 80, 3), [{
            "id": "ex-fixture-2026121103", "firstHourAt": "2026-12-11T03:00:00Z", "lastHourAt": "2026-12-11T13:00:00Z",
            "hours": 11, "peakPct": 86, "state": "active"}])

    def test_a_spell_that_ends(self):
        readings = [{"observedAt": "2026-12-01T%02d:00:00Z" % h, "relativeHumidityPct": v}
                    for h, v in enumerate([70, 85, 90, 88, 60, 81, 82])]
        self.assertEqual(humidity.spells(readings, 80, 3), [{
            "id": "ex-fixture-2026120101", "firstHourAt": "2026-12-01T01:00:00Z", "lastHourAt": "2026-12-01T03:00:00Z",
            "hours": 3, "peakPct": 90, "state": "ended"}])


class FetchTest(unittest.TestCase):
    def answer(self):
        times, values = [], []
        for r in COMMITTED["readings"]:
            times.append(r["recordedAt"][:16])
            values.append(r["relativeHumidityPct"])
        return {"latitude": COMMITTED["gridCoordinates"]["latitude"], "longitude": COMMITTED["gridCoordinates"]["longitude"],
                "hourly": {"time": times, "relative_humidity_2m": values}}

    def test_rebuild_of_the_same_answer_is_the_committed_file(self):
        candidate = humidity.rebuild(COMMITTED, self.answer(), COMMITTED["fetchedOn"])
        self.assertEqual(candidate, COMMITTED)
        self.assertEqual(humidity.differences(COMMITTED, candidate), [])

    def test_a_revised_value_is_reported(self):
        answer = self.answer()
        answer["hourly"]["relative_humidity_2m"][47] = 79
        candidate = humidity.rebuild(COMMITTED, answer, "2026-12-01")
        lines = humidity.differences(COMMITTED, candidate)
        self.assertIn("reading 2026-11-15T13:00:00Z: 80 committed, 79 fetched", lines)
        self.assertEqual(candidate["fetchedOn"], "2026-12-01")

    def test_candidate_written_only_to_out(self):
        candidate = humidity.rebuild(COMMITTED, self.answer(), COMMITTED["fetchedOn"])
        with self.assertRaises(ValueError):
            humidity.write_candidate(candidate, os.path.dirname(humidity.DATASET))
        with tempfile.TemporaryDirectory() as out:
            humidity.write_candidate(candidate, out)
            with open(os.path.join(out, "fixture.json"), "rb") as f, open(humidity.DATASET, "rb") as g:
                self.assertEqual(f.read(), g.read())
            with open(os.path.join(out, "SHA256SUMS"), encoding="utf-8") as f, \
                    open(os.path.join(os.path.dirname(humidity.DATASET), "SHA256SUMS"), encoding="utf-8") as g:
                self.assertEqual(f.read(), g.read())

    def test_no_network_says_so_and_exits_3(self):
        saved = humidity.fetch

        def refuse(document):
            raise OSError("no route to host")
        humidity.fetch = refuse
        try:
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = humidity.main(["--fetch"])
        finally:
            humidity.fetch = saved
        self.assertEqual(code, 3)
        self.assertEqual(out.getvalue().strip(), "Could not reach archive-api.open-meteo.com (no route to host): the committed file is unchanged and Contrast does not need this step.")

    def test_out_without_fetch_is_refused(self):
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            humidity.main(["--out", "somewhere"])


if __name__ == "__main__":
    unittest.main()
