"""Tests for scripts/calibration_before_after.py (quick task 261213-2ex, Task 3).

Offline and synthetic except for the checks that read the committed files: the frozen files must still hash to
their pinned values, and the committed result must be byte-identical to a fresh run. The
pure functions (state-change counting, ladder agreement, band split, transitions) are tested on a few synthetic rows;
the night-state measure is tested on hand-built nights, one of which is built so that patching CHART_OFFSET_MAG to
0.0 moves the best window (the measure must be able to detect an effect).
"""

import json
import math
import re
import sys
import tempfile
import unittest
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE / "zone_ground"))

import astr_sky  # noqa: E402
import calibration_before_after as cba  # noqa: E402
import verdict_check as vc  # noqa: E402
import verdict_prereg as vp  # noqa: E402
from test_frozen_snapshot import assemble_uncalibrated_root  # noqa: E402

ROOT = HERE.parent
DECISIONS = json.loads((ROOT / "docs/data/verdict/calibration-decisions.json").read_text())
BASE = DECISIONS["uncalibratedModelCommit"]
RESULT = ROOT / cba.OUT_RELATIVE
# The original verdict preregistration commit, recorded in the acquisition receipts.
VERDICT_PREREGISTRATION_COMMIT = "df9fb5aef09664f7e467614828c3be11f90a7849"

FROZEN = (
    "docs/data/verdict/preregistration.json", "docs/data/verdict/offset-confirmation-prereg.json",
    "docs/data/verdict/acquisition-receipts.json", "docs/data/verdict/verdict-check.json",
    "docs/data/verdict/offset-confirmation-results.json", "docs/data/verdict/offset-confirmation-aerosol.json",
    "docs/data/verdict/verdict-inputs.csv", "docs/data/verdict/exclusions-acquisition.json",
    "scripts/verdict_check.py", "scripts/verdict_prereg.py", "scripts/verdict_bias_diagnostic.py",
    "scripts/astr_zone.py",
)
# SHA-256 of the frozen files at BASE, pinned here for copies with limited history.
FROZEN_SHA256 = {
    "docs/data/verdict/preregistration.json": "40e85fd2483e9e3f4fbe9262252038ec15700ffce120ae0dee947cbf850d94ac",
    "docs/data/verdict/offset-confirmation-prereg.json": "a0effd9ae75c0a57c1c163d2ba1220507db363c708ae1dc1ab4fb2b61a823f91",
    "docs/data/verdict/acquisition-receipts.json": "be78a7c6d58b28ee851b094517071f59e2783770a633e06f6465c1cfa18bc0dd",
    "docs/data/verdict/verdict-check.json": "94d104e9e1c77ce50e1feb2a6e1b8789404cbf5084ecb3b5e5ec7d399ae759a8",
    "docs/data/verdict/offset-confirmation-results.json": "4090325dccabc0d72a0558d03a8c6c717998182a01fbb498d6fc60c6ee5fdd34",
    "docs/data/verdict/offset-confirmation-aerosol.json": "b8d9a89d2d562ab09d4503b3ef85dba227f5b36a4d158b4fc1a7d2f686706f1a",
    "docs/data/verdict/verdict-inputs.csv": "87278534a9d216cdc7ddafb6242163849dcc813e3f8483da5d4f766cc05334b4",
    "docs/data/verdict/exclusions-acquisition.json": "0d185141aef62bd9263e5c46762e86f1b83910699c50773f56772da9b51dfbd9",
    "scripts/verdict_check.py": "7a57969c0d694254a765a2ee3fefe92ca73b69edda460141e2c3c4431c1f8a05",
    "scripts/verdict_prereg.py": "fb4e8f4cc7dc2e4151af0d6d7a0c64cb379c5c9aa732839aabd249f801a9300c",
    "scripts/verdict_bias_diagnostic.py": "f397e0925b9535ef073884521b1ddfb99e306dd4a393d9a6794d2808ad25219a",
    "scripts/astr_zone.py": "3893d3fb1b5d5ee5a64fa6ce1963fdcdb2841822fa08df26e5b92faec365ca94",
}


def make_row(**overrides):
    row = {
        "set": "A", "readingId": "t:1", "utc": "2024-03-01T22:00:00Z", "lat": 40.0, "lon": -100.0,
        "h3": "882a107a2bfffff", "chart": 5, "cloudClass": "clear", "sqm": 20.5, "sunAlt": -40.0,
        "moonAlt": -30.0, "moonIllumination": 0.5, "zoneR": 1.5, "rSource": "release-stored", "aod550": 0.1,
        "f30": 160.0, "cloudForecast": None, "cloudEra5": None, "elevation": 100.0, "zone": 5, "stratum": "",
        "elevationModel": None,
    }
    row.update(overrides)
    return row


def pair(set_name="A", band="1-3", observed="starrySkies", before="starrySkies", after="starrySkies",
         usable_before=True, usable_after=True, nelm_before=6.0, nelm_after=5.6, e_before=-1.0, e_after=-0.6):
    return {"set": set_name, "band": band, "observed": observed, "before": before, "after": after,
            "usableBefore": usable_before, "usableAfter": usable_after, "nelmBefore": nelm_before,
            "nelmAfter": nelm_after, "eBefore": e_before, "eAfter": e_after}


class StateChangeTests(unittest.TestCase):
    def test_counts_share_and_bands(self):
        pairs = [
            pair(band="1-3", before="milkyWayVisible", after="starrySkies"),
            pair(band="1-3"),
            pair(band="4-6", before="starrySkies", after="planetsVisible"),
            pair(set_name="B", band="7-9", before="planetsVisible", after="fewStars"),
            pair(set_name="B", band="7-9", before="planetsVisible", after="fewStars"),
            pair(set_name="B", band="7-9", before="fewStars", after="tooMuchLight"),
        ]
        changes = cba.state_changes(pairs, ("1-3", "4-6", "7-9"))
        self.assertEqual({"n": 6, "changed": 5, "share": 5 / 6}, changes["overall"])
        self.assertEqual({"n": 3, "changed": 2, "share": 2 / 3}, changes["sets"]["A"])
        self.assertEqual(3, changes["sets"]["B"]["n"])
        self.assertEqual(3, changes["sets"]["B"]["changed"])
        self.assertEqual({"n": 2, "changed": 1, "share": 0.5}, changes["bands"]["1-3"])
        self.assertEqual({"n": 1, "changed": 1, "share": 1.0}, changes["bands"]["4-6"])
        self.assertEqual({"n": 3, "changed": 3, "share": 1.0}, changes["bands"]["7-9"])

    def test_transitions_are_counted_from_before_to_after_and_ordered_by_count(self):
        pairs = [pair(before="planetsVisible", after="fewStars")] * 2 + [
            pair(before="milkyWayVisible", after="starrySkies"), pair()]
        transitions = cba.transitions(pairs)
        self.assertEqual([("planetsVisible to fewStars", 2), ("milkyWayVisible to starrySkies", 1)], transitions)

    def test_usable_flips_and_limiting_magnitude_change(self):
        pairs = [pair(usable_before=True, usable_after=False, nelm_before=3.6, nelm_after=3.39),
                 pair(nelm_before=6.0, nelm_after=5.6), pair(usable_before=False, usable_after=True)]
        flips = cba.usable_flips(pairs)
        self.assertEqual({"flips": 2, "lostUsable": 1, "gainedUsable": 1}, flips)
        change = cba.nelm_change(pairs)
        self.assertEqual(3, change["n"])
        self.assertAlmostEqual((3.39 - 3.6 + (5.6 - 6.0) + (5.6 - 6.0)) / 3, change["mean"], places=12)
        self.assertAlmostEqual(5.6 - 6.0, change["min"], places=12)
        self.assertAlmostEqual(3.39 - 3.6, change["max"], places=12)


class AgreementTests(unittest.TestCase):
    def test_the_five_state_ladder_ignores_cloudy_pairs_and_counts_within_one(self):
        pairs = [
            pair(observed="starrySkies", before="starrySkies", after="starrySkies"),
            pair(observed="starrySkies", before="milkyWayVisible", after="starrySkies"),
            pair(observed="milkyWayVisible", before="planetsVisible", after="starrySkies"),
            pair(observed="cloudy", before="cloudy", after="cloudy"),
            pair(observed="cloudy", before="starrySkies", after="starrySkies"),
        ]
        result = cba.ladder_agreement(pairs)
        self.assertEqual(3, result["nonCloudyPairs"])
        self.assertAlmostEqual(1 / 3, result["exactBefore"], places=12)
        self.assertAlmostEqual(2 / 3, result["exactAfter"], places=12)
        self.assertAlmostEqual(2 / 3, result["withinOneBefore"], places=12)
        self.assertAlmostEqual(1.0, result["withinOneAfter"], places=12)

    def test_the_error_statistics_use_the_preregistered_summary(self):
        pairs = [pair(e_before=-1.0, e_after=-0.5), pair(e_before=1.0, e_after=0.5)]
        stats = cba.error_statistics(pairs)
        self.assertEqual(vc.summarize([-1.0, 1.0]), stats["before"])
        self.assertEqual(vc.summarize([-0.5, 0.5]), stats["after"])


class NightMeasureTests(unittest.TestCase):
    def spec(self, **overrides):
        spec = {"zone_r": 0.0, "natural": 1.0, "sun_alt": -40.0, "moon_alt": -30.0, "illumination": 0.5,
                "aod550": 0.05, "elevation": 0.0, "cloud": 0.0}
        spec.update(overrides)
        return spec

    def test_an_hour_from_a_row_equals_the_model_hour_of_that_row(self):
        for row in (make_row(), make_row(set="B", cloudForecast=35.0, cloudClass="1/4 of sky", moonAlt=40.0,
                                         moonIllumination=0.9, zoneR=0.4, aod550=0.3),
                    make_row(zoneR=45.0, f30=240.0, chart=2)):
            natural = astr_sky.natural_term(row["f30"])
            hour = cba.hour_from_spec(cba.spec_of_row(row, row["sunAlt"], row["moonAlt"]))
            result = vc.model_hour(row)
            self.assertEqual(result["state"], astr_sky.instant_state(hour))
            self.assertEqual(result["r_eq"], hour["r_eq"])
            self.assertEqual(result["nelm"], hour["nelm"])
            self.assertEqual(result["sqm"], hour["sqm"])
            self.assertEqual(natural, hour["natural"])

    def test_a_constructed_night_has_24_hours_around_the_reports_whole_hour_and_holds_the_rest(self):
        row = make_row(utc="2024-03-01T22:40:00Z", set="B", cloudClass="1/4 of sky", cloudForecast=35.0,
                       moonIllumination=0.7)
        seen = []

        def altitudes(utc, lat, lon):
            seen.append(utc)
            return -40.0, -30.0

        specs = cba.night_specs_of_row(row, altitudes)
        self.assertEqual(24, len(specs))
        self.assertEqual(datetime(2024, 3, 1, 10, tzinfo=timezone.utc), seen[0])
        self.assertEqual(datetime(2024, 3, 2, 9, tzinfo=timezone.utc), seen[-1])
        self.assertEqual(datetime(2024, 3, 1, 22, tzinfo=timezone.utc), seen[12])
        for spec in specs:
            self.assertEqual(0.35, spec["cloud"])
            self.assertEqual(0.7, spec["illumination"])
            self.assertEqual(row["zoneR"], spec["zone_r"])
            self.assertEqual(row["aod550"], spec["aod550"])
            self.assertEqual(row["elevation"], spec["elevation"])
        hour = cba.hour_from_spec(specs[12])
        self.assertEqual(vc.model_hour(make_row(**{**row, "utc": "2024-03-01T22:00:00Z"}))["nelm"], hour["nelm"])

    def window_night(self):
        """Ten dark hours: six pristine ones and four whose reported limiting magnitude is just above the cutoff
        without the chart offset and just below it with the offset, so the offset removes them from the window."""
        low, high = 0.0, 200.0
        for _ in range(200):
            middle = (low + high) / 2.0
            nelm = cba.hour_from_spec(self.spec(zone_r=middle))["nelm"] - astr_sky.CHART_OFFSET_MAG
            low, high = (middle, high) if nelm > 3.6 else (low, middle)
        edge = (low + high) / 2.0
        return [self.spec(zone_r=0.0) for _ in range(6)] + [self.spec(zone_r=edge) for _ in range(4)]

    def test_the_measure_detects_a_window_that_moves_and_asserts_the_states_do_not(self):
        night = self.window_night()
        effect = cba.night_effect([night])
        self.assertEqual(1, effect["nightsBuilt"])
        self.assertEqual(1, effect["nightsMeasured"])
        self.assertEqual(1, effect["bestWindowMoved"])
        self.assertEqual(1, effect["usableCountChanged"])
        self.assertEqual(0, effect["instantStateChanged"])
        self.assertEqual(10, effect["hoursChecked"])

    def test_a_night_with_no_astronomical_night_is_counted_and_excluded(self):
        daylight = [self.spec(sun_alt=10.0) for _ in range(12)]
        effect = cba.night_effect([daylight, self.window_night()])
        self.assertEqual(2, effect["nightsBuilt"])
        self.assertEqual(1, effect["noAstronomicalNight"])
        self.assertEqual(1, effect["nightsMeasured"])

    def test_a_calm_night_does_not_move(self):
        effect = cba.night_effect([[self.spec() for _ in range(8)]])
        self.assertEqual(0, effect["bestWindowMoved"])
        self.assertEqual(0, effect["stateChanged"])
        self.assertEqual(0, effect["usableCountChanged"])

    def test_the_instant_state_invariance_raises_when_an_hour_differs(self):
        night = self.window_night()
        real = [cba.hour_from_spec(spec) for spec in night]
        zero = [dict(hour) for hour in real]
        cba.assert_instant_invariance(real, zero)
        zero[3]["r_eq"] = zero[3]["r_eq"] + 0.01
        with self.assertRaises(cba.MeasureError):
            cba.assert_instant_invariance(real, zero)
        zero[3]["r_eq"] = real[3]["r_eq"]
        zero[4]["r_art"] = real[4]["r_art"] * 1.5
        with self.assertRaises(cba.MeasureError):
            cba.assert_instant_invariance(real, zero)

    def test_the_synthetic_stress_set_is_documented_and_complete(self):
        nights = cba.synthetic_nights()
        self.assertEqual(9 * 2 * 2 * 2 * 2, len(nights))
        for night in nights:
            self.assertEqual(10, len(night))
            self.assertEqual([-10.0] * 4 + [30.0] * 6, [spec["moon_alt"] for spec in night])
            self.assertTrue(all(spec["sun_alt"] <= astr_sky.SUN_ALTITUDE_DARK for spec in night))
        self.assertEqual({1.0, 1.2}, {night[0]["natural"] for night in nights})
        self.assertEqual({1.0, 0.5}, {night[0]["illumination"] for night in nights})
        self.assertEqual({0.05, 0.3}, {night[0]["aod550"] for night in nights})
        self.assertEqual({0.0, 0.5}, {night[0]["cloud"] for night in nights})
        self.assertEqual(9, len({night[0]["zone_r"] for night in nights}))


class ResultFileTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.result = json.loads(RESULT.read_text()) if RESULT.is_file() else None

    def need(self):
        self.assertIsNotNone(self.result, f"{cba.OUT_RELATIVE} has not been written")
        return self.result

    def test_the_result_is_labelled_post_hoc_and_names_the_uncalibrated_commit_and_hashes(self):
        result = self.need()
        self.assertIn("post hoc", result["label"])
        self.assertEqual(BASE, result["provenance"]["uncalibratedModelCommit"])
        self.assertEqual(vp.file_sha256(ROOT / "docs/data/verdict/calibration-decisions.json"),
                         result["provenance"]["calibrationDecisionsSha256"])
        recorded = {entry["path"] for entry in DECISIONS["uncalibratedModelFiles"]}
        self.assertEqual(recorded, set(result["provenance"]["modelSha256"]))
        self.assertIn("Set A is in-sample", result["provenance"]["setA"])
        self.assertIn("Set B was not used", result["provenance"]["setB"])

    def test_the_committed_result_is_byte_identical_to_a_fresh_run(self):
        result = self.need()
        preregistration = ROOT / vp.PREREG_RELATIVE
        self.assertEqual(FROZEN_SHA256[vp.PREREG_RELATIVE], vp.file_sha256(preregistration))
        self.assertEqual(VERDICT_PREREGISTRATION_COMMIT, result["provenance"]["preregistrationCommit"])

        # Supply the historical Git lookup result while the guard checks the receipt and input hashes.
        with patch.object(vp, "require_committed", autospec=True, return_value=VERDICT_PREREGISTRATION_COMMIT) as lookup:
            code = cba.main(["--check"])
        lookup.assert_called_once_with(preregistration, ROOT)
        self.assertEqual(0, code)

    def test_the_acceptance_numbers(self):
        result = self.need()
        changes = result["stateChange"]
        self.assertEqual(3448, changes["overall"]["n"])
        self.assertEqual(573, changes["overall"]["changed"])
        self.assertEqual((208, 914), (changes["bands"]["1-3"]["changed"], changes["bands"]["1-3"]["n"]))
        self.assertEqual((132, 1360), (changes["bands"]["4-6"]["changed"], changes["bands"]["4-6"]["n"]))
        self.assertEqual((233, 1174), (changes["bands"]["7-9"]["changed"], changes["bands"]["7-9"]["n"]))
        transitions = dict(changes["transitions"])
        self.assertEqual(218, transitions["planetsVisible to fewStars"])
        self.assertEqual(192, transitions["milkyWayVisible to starrySkies"])
        self.assertEqual(118, transitions["starrySkies to planetsVisible"])
        self.assertEqual(45, transitions["fewStars to tooMuchLight"])
        self.assertEqual(130, result["usable"]["flips"])
        self.assertAlmostEqual(-0.425, result["limitingMagnitudeChange"]["mean"], places=3)
        a, b = result["agreement"]["A"], result["agreement"]["B"]
        self.assertEqual(1893, a["nonCloudyPairs"])
        self.assertEqual((0.434, 0.574, 0.924, 0.948),
                         tuple(round(a[k], 3) for k in ("exactBefore", "exactAfter", "withinOneBefore", "withinOneAfter")))
        self.assertEqual(792, b["nonCloudyPairs"])
        self.assertEqual((0.170, 0.217, 0.602, 0.684),
                         tuple(round(b[k], 3) for k in ("exactBefore", "exactAfter", "withinOneBefore", "withinOneAfter")))

    def test_the_night_state_measure_holds_the_hard_assertion(self):
        result = self.need()
        for name in ("N1", "N2"):
            effect = result["nightStateEffect"][name]
            self.assertEqual(0, effect["instantStateChanged"], name)
            self.assertGreater(effect["hoursChecked"], 0, name)
            self.assertEqual(effect["nightsBuilt"], effect["noAstronomicalNight"] + effect["nightsMeasured"], name)
        self.assertEqual(3448, result["nightStateEffect"]["N1"]["nightsBuilt"])
        self.assertEqual(144, result["nightStateEffect"]["N2"]["nightsBuilt"])


class FrozenFileTests(unittest.TestCase):
    def test_the_preregistered_model_files_are_reproduced_from_committed_files(self):
        document = json.loads((ROOT / vp.PREREG_RELATIVE).read_text(encoding="utf-8"))
        with tempfile.TemporaryDirectory() as directory:
            root = assemble_uncalibrated_root(directory, with_unchanged_live_files=True)
            try:
                vp.verify_model_unchanged(document, root)
            except vp.PreregError as error:
                self.fail(str(error))

    def test_every_frozen_file_still_hashes_to_its_pinned_value(self):
        self.assertEqual(set(FROZEN), set(FROZEN_SHA256))
        for path in FROZEN:
            with self.subTest(path=path):
                self.assertEqual(FROZEN_SHA256[path], vp.file_sha256(ROOT / path))


class SourceHygieneTests(unittest.TestCase):
    source = (HERE / "calibration_before_after.py").read_text()

    def test_no_network_module(self):
        for module in ("urllib", "requests", "http.client", "httpx", "socket", "aiohttp", "ftplib"):
            self.assertNotRegex(self.source, rf"^\s*(import|from)\s+{re.escape(module)}", module)

    def test_it_writes_only_the_new_result_file(self):
        writes = re.findall(r"(write_text|write_bytes|\.open\([^)]*[\"'][wax])", self.source)
        self.assertEqual(1, len(writes), writes)
        self.assertIn("OUT_RELATIVE", self.source)
        self.assertNotIn("verdict-check.json", re.sub(r"#.*", "", self.source).replace("RESULTS_RELATIVE", ""))

    def test_it_never_overwrites_a_differing_result(self):
        self.assertIn("never an overwrite", self.source)


if __name__ == "__main__":
    unittest.main()
