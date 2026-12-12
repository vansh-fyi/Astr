"""Tests for scripts/verdict_check.py (plan 14.1-17, D-28, D-29, D-37, D-38).

Everything here is offline and synthetic. No test touches the network, the acquired inputs or a result file:
rows are built in memory or written into a throwaway git repository that holds a copy of the preregistration
adjusted to the throwaway files. The tests cover the model composition against hand computations with astr_sky,
the statistics, the band rule, the paired comparison boundary and switch-off identification, the confusion
matrix, the gates, the run-time exclusions, determinism and the guards that refuse to run.
"""

import contextlib
import copy
import csv
import io
import json
import math
import re
import shutil
import statistics
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE / "zone_ground"))

import astr_sky  # noqa: E402
import astr_zone  # noqa: E402
import natural_inputs  # noqa: E402
import verdict_check as vc  # noqa: E402
import verdict_inputs  # noqa: E402
import verdict_prereg as vp  # noqa: E402

ROOT = HERE.parent
REAL_PREREG = ROOT / vp.PREREG_RELATIVE
MARGIN = {"minMag": 0.05, "minFraction": 0.10}


def committed_document():
    return copy.deepcopy(json.loads(REAL_PREREG.read_text()))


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


def hand(row, cloud, natural):
    """The composition the preregistration describes, written out with the model's own functions."""
    dark = row["sunAlt"] <= astr_sky.SUN_ALTITUDE_DARK
    zenith = 90.0 - row["moonAlt"]
    k_v = astr_sky.extinction_k_v(row["aod550"], row["elevation"])
    phase = astr_sky.phase_angle_from_illumination(row["moonIllumination"])
    b_moon = astr_sky.moon_ratio(0.0, zenith, zenith, phase, k_v)
    loss = astr_sky.aerosol_loss_mag(row["aod550"])
    hour = astr_sky.hour_quality(dark, cloud, row["zoneR"], b_moon, loss, natural)
    state = astr_sky.instant_state(hour)
    cause = astr_sky.why(cloud, row["zoneR"], row["zoneR"] + b_moon, loss, hour["r_eq"], natural)["primary"]
    return hour, state, cause


def errors_with_rmse(rmse, n=20):
    """A list of errors, half plus and half minus, whose RMSE is exactly `rmse`."""
    return [rmse if i % 2 == 0 else -rmse for i in range(n)]


class ModelHourTests(unittest.TestCase):
    def five_rows(self):
        return [
            make_row(readingId="a:1", zoneR=0.0, moonAlt=-20.0, aod550=0.05, chart=6),
            make_row(readingId="a:2", zoneR=8.0, moonAlt=-5.0, aod550=0.30, chart=3, elevation=1500.0),
            make_row(readingId="b:1", set="B", zoneR=0.4, moonAlt=55.0, moonIllumination=0.9, aod550=0.12,
                     cloudClass="1/4 of sky", cloudForecast=35.0, cloudEra5=20.0, chart=5),
            make_row(readingId="b:2", set="B", zoneR=3.0, moonAlt=12.0, moonIllumination=0.2, aod550=0.9,
                     cloudClass="over 1/2 of sky", cloudForecast=90.0, cloudEra5=60.0, chart=2),
            make_row(readingId="b:3", set="B", zoneR=45.0, moonAlt=-2.0, aod550=0.02, cloudClass="clear",
                     cloudForecast=0.0, cloudEra5=0.0, chart=1, f30=240.0),
        ]

    def test_five_rows_match_a_hand_computation_with_the_model_functions(self):
        for row in self.five_rows():
            cloud = row["cloudForecast"] / 100.0 if row["set"] == "B" else 0.0
            natural = astr_sky.natural_term(row["f30"])
            hour, state, cause = hand(row, cloud, natural)
            result = vc.model_hour(row, vc.FULL)
            self.assertEqual(hour["nelm"], result["nelm"], row["readingId"])
            self.assertEqual(hour["sqm"], result["sqm"], row["readingId"])
            self.assertEqual(state, result["state"], row["readingId"])
            self.assertEqual(cause, result["cause"], row["readingId"])
            self.assertEqual(row["chart"] - hour["nelm"], result["e"], row["readingId"])

    def test_a_dark_clear_unpolluted_sky_gives_the_reference_limiting_magnitude(self):
        # The uncalibrated model (the switch pinned off through constants(), the way every research script runs it).
        row = make_row(zoneR=0.0, moonAlt=-30.0, aod550=0.05, f30=astr_sky.F_REF)
        with vc.constants({"CALIBRATION_ENABLED": False}):
            result = vc.model_hour(row, vc.FULL)
        expected = 7.93 - 5.0 * math.log10(10.0 ** (4.316 - 22.0 / 5.0) + 1.0)   # NELM of a 22.0 sky
        self.assertAlmostEqual(expected, result["nelm"], places=9)
        self.assertEqual("milkyWayVisible", result["state"])
        self.assertEqual("none", result["cause"])

    def test_a_dark_clear_unpolluted_sky_gives_the_calibrated_limiting_magnitude(self):
        # The calibrated twin: the SQM offset lowers the sky brightness once, the chart offset is added to the
        # reported limiting magnitude only, and the state is the one the calibrated ratio gives (zone 2, Milky Way).
        row = make_row(zoneR=0.0, moonAlt=-30.0, aod550=0.05, f30=astr_sky.F_REF)
        result = vc.model_hour(row, vc.FULL)
        sqm = 22.0 - astr_sky.SQM_OFFSET_MAG
        self.assertAlmostEqual(result["sqm"], sqm, places=9)
        self.assertAlmostEqual(astr_zone.nelm_from_sqm(sqm) + astr_sky.CHART_OFFSET_MAG, result["nelm"], places=9)
        self.assertAlmostEqual(result["nelm"], 6.268284214010202, places=9)
        self.assertEqual("milkyWayVisible", result["state"])
        self.assertEqual("none", result["cause"])

    def test_set_a_cloud_is_zero_and_set_b_uses_the_archived_forecast_fraction(self):
        a = vc.model_hour(make_row(), vc.FULL)
        self.assertEqual(0.0, a["cloud"])
        b = vc.model_hour(make_row(set="B", cloudForecast=35.0, cloudEra5=70.0), vc.FULL)
        self.assertEqual(0.35, b["cloud"])

    def test_the_era5_variant_reads_the_era5_column(self):
        era5 = vc.Variant("full-era5", None, (), "era5")
        row = make_row(set="B", cloudForecast=35.0, cloudEra5=80.0)
        self.assertEqual(0.8, vc.model_hour(row, era5)["cloud"])
        self.assertEqual("cloudy", vc.model_hour(row, era5)["state"])

    def test_a_moon_below_the_horizon_adds_no_light(self):
        down = vc.model_hour(make_row(moonAlt=-0.5), vc.FULL)
        self.assertEqual(0.0, down["b_moon"])
        up = vc.model_hour(make_row(moonAlt=60.0), vc.FULL)
        self.assertGreater(up["b_moon"], 0.0)
        self.assertLess(up["nelm"], down["nelm"])

    def test_the_baseline_uses_natural_one_and_the_full_model_the_natural_term(self):
        row = make_row(f30=250.0)
        full, base = vc.model_hour(row, vc.FULL), vc.model_hour(row, vc.BASELINE)
        self.assertEqual(1.0, base["natural"])
        self.assertEqual(astr_sky.natural_term(250.0), full["natural"])
        self.assertGreater(full["natural"], 1.0)
        self.assertLess(full["nelm"], base["nelm"])

    def test_the_airglow_ablation_equals_the_baseline_and_the_constants_come_back(self):
        rows = [make_row(readingId=f"r:{i}", f30=140.0 + 12 * i, zoneR=0.5 * i) for i in range(6)]
        before = astr_sky.NATURAL_ENABLE_AIRGLOW
        ablation = vc.Variant("ablation:airglow", None, ("NATURAL_ENABLE_AIRGLOW",), "forecast")
        off = vc.run_variant(rows, ablation)
        base = vc.run_variant(rows, vc.BASELINE)
        self.assertEqual([item["e"] for item in base], [item["e"] for item in off])
        self.assertEqual(before, astr_sky.NATURAL_ENABLE_AIRGLOW)

    def test_the_constants_context_restores_the_value_when_the_body_raises(self):
        before = astr_sky.NATURAL_ENABLE_AIRGLOW
        with self.assertRaises(RuntimeError):
            with vc.constants({"NATURAL_ENABLE_AIRGLOW": not before}):
                self.assertEqual(not before, astr_sky.NATURAL_ENABLE_AIRGLOW)
                raise RuntimeError("body failed")
        self.assertEqual(before, astr_sky.NATURAL_ENABLE_AIRGLOW)

    def test_the_constants_context_rejects_a_name_the_model_does_not_define(self):
        with self.assertRaises(vc.CheckError):
            with vc.constants({"NATURAL_ENABLE_NOT_A_TERM": False}):
                pass

    def test_the_observed_state_comes_from_the_chart_number_and_the_cloud_class(self):
        clear = vc.observed_state(make_row(chart=6, cloudClass="clear"))
        r_obs = max(0.0, astr_sky.ratio_from_sqm(astr_sky.sqm_from_nelm(6)))
        self.assertEqual(astr_sky.sky_state(0.0, r_obs, r_obs), clear)
        self.assertEqual("cloudy", vc.observed_state(make_row(set="B", chart=6, cloudClass="over 1/2 of sky")))
        half = vc.observed_state(make_row(set="B", chart=7, cloudClass="1/2 of sky"))
        r_seven = max(0.0, astr_sky.ratio_from_sqm(astr_sky.sqm_from_nelm(7)))
        self.assertEqual(astr_sky.sky_state(0.5, r_seven, r_seven), half)
        self.assertNotEqual("cloudy", half)


class ExclusionTests(unittest.TestCase):
    def test_a_missing_input_is_excluded_by_its_preregistered_code_never_defaulted(self):
        cases = {
            "aod-missing": make_row(aod550=None),
            "flux-missing": make_row(f30=None),
            "elevation-missing": make_row(elevation=float("nan")),
            "chart-missing": make_row(chart=None),
            "no-zone": make_row(zoneR=None),
            "sun-above-minus-18": make_row(sunAlt=-17.9),
            "weather-hour-missing": make_row(set="B", cloudForecast=None),
        }
        for code, row in cases.items():
            self.assertEqual(code, vc.runtime_exclusion(row), code)
        self.assertIsNone(vc.runtime_exclusion(make_row()))

    def test_the_sun_exactly_at_minus_18_is_retained(self):
        self.assertIsNone(vc.runtime_exclusion(make_row(sunAlt=-18.0)))

    def test_the_era5_run_excludes_a_blank_era5_cloud_only(self):
        row = make_row(set="B", cloudForecast=40.0, cloudEra5=None)
        self.assertIsNone(vc.runtime_exclusion(row, "forecast"))
        self.assertEqual("weather-hour-missing", vc.runtime_exclusion(row, "era5"))


class StatisticsTests(unittest.TestCase):
    def test_summarize_matches_a_plain_python_computation(self):
        errors = [0.1, -0.4, 0.7, -1.2, 0.0, 1.0, -0.5, 2.0, -0.25, 0.3]
        result = vc.summarize(errors)
        median = statistics.median(errors)
        self.assertEqual(10, result["n"])
        self.assertEqual(sum(1 for e in errors if abs(e) <= 0.5) / 10, result["within0.5"])
        self.assertEqual(sum(1 for e in errors if abs(e) <= 1.0) / 10, result["within1.0"])
        self.assertAlmostEqual(sum(errors) / 10, result["bias"], places=12)
        self.assertAlmostEqual(statistics.median(abs(e - median) for e in errors) * 1.4826,
                               result["robustScatter"], places=12)
        self.assertAlmostEqual(math.sqrt(sum(e * e for e in errors) / 10), result["rmse"], places=12)

    def test_an_empty_list_has_no_statistics_not_zeros(self):
        result = vc.summarize([])
        self.assertEqual(0, result["n"])
        for key in ("within0.5", "within1.0", "bias", "robustScatter", "rmse"):
            self.assertIsNone(result[key], key)

    def entries(self, stations, regions):
        names = ["north-america", "europe", "oceania", "east-asia"]
        return [{"e": 0.0, "h3": f"cell{i}", "region": names[i % regions]} for i in range(stations)]

    def test_a_band_under_20_stations_or_3_regions_is_not_validated(self):
        rule = committed_document()["bands"]["notValidatedRule"]
        for stations, regions, expected in ((19, 3, "not validated"), (20, 2, "not validated"),
                                            (20, 3, "validatable"), (40, 4, "validatable")):
            block = vc.stat_block(self.entries(stations, regions), rule)
            self.assertEqual(stations, block["stations"])
            self.assertEqual(regions, block["regions"])
            self.assertEqual(expected, block["status"], (stations, regions))

    def test_a_block_without_a_band_rule_carries_counts_and_no_status(self):
        block = vc.stat_block(self.entries(5, 2))
        self.assertEqual((5, 5, 2), (block["n"], block["stations"], block["regions"]))
        self.assertNotIn("status", block)


class PairedComparisonTests(unittest.TestCase):
    def test_the_failure_test_fires_at_006_over_a_baseline_rmse_of_03(self):
        result = vc.failure_test(0.36, 0.30, MARGIN)
        self.assertTrue(result["failed"])
        self.assertAlmostEqual(0.05, result["threshold"], places=12)

    def test_the_failure_test_does_not_fire_at_004(self):
        self.assertFalse(vc.failure_test(0.34, 0.30, MARGIN)["failed"])

    def test_the_fractional_margin_governs_when_the_baseline_is_large(self):
        self.assertFalse(vc.failure_test(2.19, 2.0, MARGIN)["failed"])
        self.assertTrue(vc.failure_test(2.21, 2.0, MARGIN)["failed"])
        self.assertAlmostEqual(0.2, vc.failure_test(2.21, 2.0, MARGIN)["threshold"], places=12)

    def test_a_better_full_model_never_fails(self):
        self.assertFalse(vc.failure_test(0.20, 0.30, MARGIN)["failed"])

    def terms(self):
        return [{"term": "airglow", "constant": "NATURAL_ENABLE_AIRGLOW"},
                {"term": "zodiacal", "constant": "NATURAL_ENABLE_ZODIACAL"}]

    def test_a_failure_names_the_ablation_that_lowers_rmse_most(self):
        errors = {"full": errors_with_rmse(0.36), "baseline": errors_with_rmse(0.30),
                  "ablations": {"airglow": errors_with_rmse(0.30), "zodiacal": errors_with_rmse(0.34)}}
        mask = [True] * 20
        result = vc.paired_comparison(errors, mask, MARGIN, self.terms())
        self.assertTrue(result["failed"])
        self.assertEqual(["overall", "causeNoneOrLight"], result["failedSlices"])
        self.assertEqual(["airglow", "zodiacal"], result["suggested"])

    def test_a_pass_suggests_nothing(self):
        errors = {"full": errors_with_rmse(0.34), "baseline": errors_with_rmse(0.30),
                  "ablations": {"airglow": errors_with_rmse(0.30), "zodiacal": errors_with_rmse(0.34)}}
        result = vc.paired_comparison(errors, [True] * 20, MARGIN, self.terms())
        self.assertFalse(result["failed"])
        self.assertEqual([], result["suggested"])
        self.assertEqual([], result["failedSlices"])

    def test_the_cause_slice_alone_can_fail(self):
        mask = [True] * 10 + [False] * 90
        base = errors_with_rmse(0.2, 10) + errors_with_rmse(1.0, 90)
        full = errors_with_rmse(0.5, 10) + errors_with_rmse(1.0, 90)
        errors = {"full": full, "baseline": base, "ablations": {"airglow": base, "zodiacal": full}}
        result = vc.paired_comparison(errors, mask, MARGIN, self.terms())
        self.assertEqual(["causeNoneOrLight"], result["failedSlices"])
        self.assertEqual(10, result["slices"]["causeNoneOrLight"]["n"])
        self.assertEqual(100, result["slices"]["overall"]["n"])
        self.assertEqual(["airglow"], result["suggested"])

    def test_a_further_term_is_switched_off_only_if_the_remaining_model_still_fails(self):
        table = {(): errors_with_rmse(0.50), ("NATURAL_ENABLE_AIRGLOW",): errors_with_rmse(0.40),
                 ("NATURAL_ENABLE_ZODIACAL",): errors_with_rmse(0.45),
                 ("NATURAL_ENABLE_AIRGLOW", "NATURAL_ENABLE_ZODIACAL"): errors_with_rmse(0.30)}

        def errors_for(disabled):
            return table[tuple(sorted(disabled))]

        disabled, steps = vc.identify_switch_off(errors_for, errors_with_rmse(0.30), [True] * 20, MARGIN, self.terms())
        self.assertEqual(["NATURAL_ENABLE_AIRGLOW", "NATURAL_ENABLE_ZODIACAL"], disabled)
        self.assertEqual(2, len(steps))

    def test_the_search_stops_once_the_remaining_model_passes(self):
        table = {(): errors_with_rmse(0.50), ("NATURAL_ENABLE_AIRGLOW",): errors_with_rmse(0.32),
                 ("NATURAL_ENABLE_ZODIACAL",): errors_with_rmse(0.45)}
        disabled, steps = vc.identify_switch_off(lambda d: table[tuple(sorted(d))], errors_with_rmse(0.30),
                                                 [True] * 20, MARGIN, self.terms())
        self.assertEqual(["NATURAL_ENABLE_AIRGLOW"], disabled)
        self.assertEqual(1, len(steps))

    def test_nothing_is_switched_off_when_no_ablation_lowers_rmse(self):
        table = {(): errors_with_rmse(0.50), ("NATURAL_ENABLE_AIRGLOW",): errors_with_rmse(0.55),
                 ("NATURAL_ENABLE_ZODIACAL",): errors_with_rmse(0.60)}
        disabled, steps = vc.identify_switch_off(lambda d: table[tuple(sorted(d))], errors_with_rmse(0.30),
                                                 [True] * 20, MARGIN, self.terms())
        self.assertEqual([], disabled)
        self.assertEqual([], steps)


class ConfusionTests(unittest.TestCase):
    def pairs(self):
        return ([("milkyWayVisible", "milkyWayVisible")] * 4 + [("milkyWayVisible", "starrySkies")] * 2
                + [("starrySkies", "fewStars")] * 1 + [("fewStars", "tooMuchLight")] * 1
                + [("tooMuchLight", "milkyWayVisible")] * 1
                + [("cloudy", "cloudy")] * 3 + [("cloudy", "starrySkies")] * 1 + [("starrySkies", "cloudy")] * 2)

    def test_the_matrix_counts_every_observed_and_predicted_pair(self):
        result = vc.confusion(self.pairs())
        states = list(astr_sky.STATES)
        self.assertEqual(states, result["states"])
        matrix = result["matrix"]
        self.assertEqual(6, len(matrix))
        self.assertTrue(all(len(line) == 6 for line in matrix))
        self.assertEqual(len(self.pairs()), sum(sum(line) for line in matrix))
        self.assertEqual(4, matrix[states.index("milkyWayVisible")][states.index("milkyWayVisible")])
        self.assertEqual(2, matrix[states.index("starrySkies")][states.index("cloudy")])

    def test_the_within_one_share_uses_only_non_cloudy_pairs(self):
        result = vc.confusion(self.pairs())
        # Nine non-cloudy pairs. With cloudy taken out of the order the positions are milkyWay 0, starry 1,
        # planets 2, fewStars 3, tooMuchLight 4: four exact, two one apart (milkyWay to starry), one two apart
        # (starry to fewStars), one one apart (fewStars to tooMuchLight), one four apart.
        self.assertEqual(9, result["nonCloudyPairs"])
        self.assertAlmostEqual(4 / 9, result["exact"], places=12)
        self.assertAlmostEqual((4 + 2 + 1) / 9, result["withinOne"], places=12)

    def test_the_cloudy_hit_and_miss_rates_come_from_the_observed_cloudy_pairs(self):
        result = vc.confusion(self.pairs())["cloudy"]
        self.assertEqual(4, result["observedCloudy"])
        self.assertEqual(3, result["hit"])
        self.assertAlmostEqual(0.75, result["hitRate"], places=12)
        self.assertAlmostEqual(0.25, result["missRate"], places=12)
        self.assertEqual(2, result["predictedCloudyNotObserved"])

    def test_no_observed_cloudy_pair_gives_no_rate_not_zero(self):
        result = vc.confusion([("milkyWayVisible", "milkyWayVisible")])["cloudy"]
        self.assertEqual(0, result["observedCloudy"])
        self.assertIsNone(result["hitRate"])
        self.assertIsNone(result["missRate"])

    def test_no_non_cloudy_pair_gives_no_share(self):
        result = vc.confusion([("cloudy", "cloudy")])
        self.assertEqual(0, result["nonCloudyPairs"])
        self.assertIsNone(result["exact"])
        self.assertIsNone(result["withinOne"])


class GateTests(unittest.TestCase):
    def paired(self, failed=False):
        slices = {"overall": {"failed": failed, "difference": 0.01, "threshold": 0.05, "n": 10, "evaluable": True},
                  "causeNoneOrLight": {"failed": False, "difference": 0.0, "threshold": 0.05, "n": 10,
                                       "evaluable": True}}
        return {"slices": slices, "failed": failed}

    def errors(self, inside, total=100, bias=0.0):
        """`inside` of `total` errors within 1.0 mag, all shifted so the mean is `bias`."""
        out = [0.5] * inside + [1.5] * (total - inside)
        shift = bias - sum(out) / len(out)
        return [e + shift for e in out]

    def test_the_thresholds_are_read_from_the_preregistration_and_are_inclusive(self):
        doc = committed_document()
        self.assertEqual(0.8, doc["gates"]["setA"]["minShareWithin1Mag"])
        self.assertEqual(0.3, doc["gates"]["setA"]["maxAbsBias"])
        exactly = vc.evaluate_gates(doc, [0.5] * 80 + [1.5] * 20, self.paired())
        self.assertTrue(exactly["verdicts"]["setA.minShareWithin1Mag"]["passed"])
        self.assertEqual(0.8, exactly["verdicts"]["setA.minShareWithin1Mag"]["threshold"])
        below = vc.evaluate_gates(doc, [0.5] * 79 + [1.5] * 21, self.paired())
        self.assertFalse(below["verdicts"]["setA.minShareWithin1Mag"]["passed"])

    def test_the_bias_gate_is_an_absolute_value_with_an_inclusive_limit(self):
        doc = committed_document()
        for bias, expected in ((0.30, True), (-0.30, True), (0.31, False), (-0.31, False)):
            errors = [bias] * 10
            verdicts = vc.evaluate_gates(doc, errors, self.paired())["verdicts"]
            self.assertEqual(expected, verdicts["setA.maxAbsBias"]["passed"], bias)

    def test_a_changed_preregistered_threshold_changes_the_verdict(self):
        doc = committed_document()
        doc["gates"]["setA"]["maxAbsBias"] = 0.10
        verdicts = vc.evaluate_gates(doc, [0.2] * 10, self.paired())["verdicts"]
        self.assertFalse(verdicts["setA.maxAbsBias"]["passed"])
        self.assertEqual(0.10, verdicts["setA.maxAbsBias"]["threshold"])

    def test_the_paired_comparison_verdicts_follow_the_failure_test(self):
        doc = committed_document()
        verdicts = vc.evaluate_gates(doc, [0.0] * 10, self.paired(failed=True))["verdicts"]
        self.assertFalse(verdicts["pairedComparison.overall"]["passed"])
        self.assertTrue(verdicts["pairedComparison.causeNoneOrLight"]["passed"])

    def test_no_rows_is_not_a_pass(self):
        verdicts = vc.evaluate_gates(committed_document(), [], self.paired())["verdicts"]
        self.assertFalse(verdicts["setA.minShareWithin1Mag"]["passed"])
        self.assertFalse(verdicts["setA.maxAbsBias"]["passed"])
        self.assertIsNone(verdicts["setA.minShareWithin1Mag"]["value"])

    def test_set_b_has_no_gate(self):
        gates = vc.evaluate_gates(committed_document(), [0.0] * 10, self.paired())
        self.assertEqual("none; reported only", gates["setB"])


REGIONS = json.loads((ROOT / "docs/data/zones/regions.json").read_text())
ACQUISITION = {"preregistrationCommit": "0" * 40, "requests": {"total": 1, "byApi": {}}, "overlap": {},
               "setA": {"reports": 9, "kept": 9, "excluded": 0, "byReason": {}},
               "setB": {"selected": 6, "kept": 6, "excluded": 0, "byReason": {}, "strata": {}, "targetUsed": 37},
               "sensitivity": {"era5Missing": 0}}


def synthetic_rows():
    rows = []
    for i in range(9):
        rows.append(make_row(readingId=f"A:{i}", h3=f"cellA{i % 5}", lat=40.0 + i, lon=-100.0 + 7 * i,
                             chart=3 + i % 4, sqm=19.0 + 0.4 * i, zoneR=0.3 * i * i, moonAlt=-10.0 - i,
                             aod550=0.05 + 0.04 * i, f30=140.0 + 9 * i, zone=1 + i,
                             utc=f"2024-03-{1 + i:02d}T22:00:00Z", elevation=50.0 * i))
    clouds = ["clear", "1/4 of sky", "1/2 of sky", "over 1/2 of sky"]
    for i in range(6):
        rows.append(make_row(readingId=f"B:{i}", set="B", h3=f"cellB{i}", lat=-30.0 + 10 * i, lon=20.0 + 25 * i,
                             chart=2 + i % 5, sqm=None, zoneR=0.5 + i, moonAlt=(-20.0 if i % 2 else 35.0),
                             moonIllumination=0.1 + 0.15 * i, aod550=0.1 + 0.05 * i, f30=150.0 + 11 * i,
                             cloudClass=clouds[i % 4], cloudForecast=15.0 * i,
                             cloudEra5=(None if i == 5 else 10.0 * i + 5), zone=2 + i, stratum=f"s{i}",
                             utc=f"2024-04-{1 + i:02d}T21:00:00Z", elevation=20.0 * i, elevationModel=10.0))
    return rows


GALACTIC_A = {f"A:{i}": 10.0 + 9 * i for i in range(9)}


def check(doc=None, rows=None, **kwargs):
    return vc.run_check(doc or committed_document(), rows if rows is not None else synthetic_rows(),
                        regions=REGIONS, galactic_a=GALACTIC_A, acquisition=ACQUISITION,
                        provenance={"preregistrationCommit": "a" * 40, "codeCommit": "b" * 40}, **kwargs)


class RunCheckTests(unittest.TestCase):
    def test_the_results_carry_every_preregistered_table_and_the_commit_hash(self):
        results = check()
        for key in ("preregistrationCommit", "statistics", "bands", "causes", "hemispheres", "regimes", "confusion",
                    "pairedComparison", "gates", "adoption", "exclusions", "observerScatter", "eraSensitivity",
                    "limits", "sets", "reports", "reportColumns"):
            self.assertIn(key, results, key)
        self.assertEqual("a" * 40, results["preregistrationCommit"])
        self.assertIsInstance(results["adoption"]["switchOff"], list)
        self.assertIn("verdicts", results["gates"])
        for key in ("A", "B"):
            for table in ("statistics", "bands", "causes", "hemispheres", "regimes", "confusion"):
                self.assertIn(key, results[table], (table, key))

    def test_every_set_a_figure_carries_its_count_stations_and_regions(self):
        results = check()
        block = results["statistics"]["A"]
        self.assertEqual(9, block["n"])
        self.assertEqual(5, block["stations"])
        self.assertGreaterEqual(block["regions"], 1)
        self.assertEqual("1-3", sorted(results["bands"]["A"]["release"])[0])
        self.assertEqual(committed_document()["bands"]["basis"]["primary"], results["bands"]["A"]["basis"]["release"])

    def test_the_output_is_byte_identical_whatever_the_input_order(self):
        rows = synthetic_rows()
        first = vc.dumps(check(rows=rows))
        second = vc.dumps(check(rows=list(reversed(rows))))
        self.assertEqual(first, second)
        self.assertEqual(first, vc.dumps(check(rows=copy.deepcopy(rows))))

    def test_keys_are_sorted_and_floats_have_six_significant_digits(self):
        text = vc.dumps(check())
        parsed = json.loads(text)

        def walk(value):
            if isinstance(value, dict):
                self.assertEqual(sorted(value), list(value), "keys are not sorted")
                for item in value.values():
                    walk(item)
            elif isinstance(value, list):
                for item in value:
                    walk(item)
            elif isinstance(value, float):
                self.assertEqual(value, float(f"{value:.6g}"), value)

        walk(parsed)
        self.assertTrue(text.endswith("\n"))
        self.assertNotIn("NaN", text)

    def test_a_row_missing_an_input_is_excluded_counted_and_not_in_the_statistics(self):
        rows = synthetic_rows()
        rows[0] = make_row(**{**rows[0], "aod550": None})
        rows[1] = make_row(**{**rows[1], "elevation": float("inf")})
        results = check(rows=rows)
        self.assertEqual(7, results["statistics"]["A"]["n"])
        runtime = results["exclusions"]["runTime"]["A"]
        self.assertEqual(1, runtime["aod-missing"])
        self.assertEqual(1, runtime["elevation-missing"])
        self.assertEqual(2, runtime["excluded"])

    def test_the_era5_run_drops_only_the_report_with_no_era5_value_and_says_so(self):
        results = check()
        era5 = results["eraSensitivity"]
        self.assertEqual(5, era5["n"])
        self.assertEqual(1, era5["excluded"]["weather-hour-missing"])
        self.assertEqual(results["statistics"]["B"]["n"], 6)
        for key in ("primary", "era5", "difference"):
            self.assertIn(key, era5)

    def test_the_limits_say_aurora_cannot_be_validated(self):
        limits = " ".join(check()["limits"]).lower()
        self.assertIn("aurora", limits)
        self.assertIn("cannot be validated", limits)

    def test_a_synthetic_failing_natural_term_is_switched_off_through_its_constant_only(self):
        # a flux far above the reference makes the full model darker than the chart numbers say, so the
        # baseline is better; the switch-off list names the documented constant and nothing else
        rows = [make_row(readingId=f"A:{i}", h3=f"c{i}", chart=7, zoneR=0.0, f30=3000.0 + i, zone=1,
                         utc=f"2024-03-{1 + i:02d}T22:00:00Z", moonAlt=-30.0, aod550=0.05) for i in range(12)]
        galactic = {f"A:{i}": 50.0 for i in range(12)}
        results = vc.run_check(committed_document(), rows, regions=REGIONS, galactic_a=galactic,
                               acquisition=ACQUISITION, provenance={"preregistrationCommit": "a" * 40,
                                                                    "codeCommit": "b" * 40})
        self.assertEqual(["NATURAL_ENABLE_AIRGLOW"], results["adoption"]["switchOff"])
        self.assertFalse(results["gates"]["verdicts"]["pairedComparison.overall"]["passed"])

    def test_a_passing_model_switches_nothing_off(self):
        rows = [make_row(readingId=f"A:{i}", h3=f"c{i}", chart=7, zoneR=0.0, f30=astr_sky.F_REF + i, zone=1,
                         utc=f"2024-03-{1 + i:02d}T22:00:00Z", moonAlt=-30.0, aod550=0.05) for i in range(12)]
        galactic = {f"A:{i}": 50.0 for i in range(12)}
        results = vc.run_check(committed_document(), rows, regions=REGIONS, galactic_a=galactic,
                               acquisition=ACQUISITION, provenance={"preregistrationCommit": "a" * 40,
                                                                    "codeCommit": "b" * 40})
        self.assertEqual([], results["adoption"]["switchOff"])

    def test_the_post_hoc_flag_labels_the_results(self):
        results = check(post_hoc={"preregisteredResultsSha256": "c" * 64})
        self.assertEqual("post-hoc", results["label"])
        self.assertEqual("preregistered", check()["label"])


class ObserverScatterTests(unittest.TestCase):
    def test_the_three_measures_are_reported_with_counts(self):
        scatter = check()["observerScatter"]
        self.assertAlmostEqual(0.289, scatter["integerRounding"]["value"], places=3)
        self.assertEqual(9, scatter["chartMinusNelmSqm"]["n"])
        self.assertIn("sd", scatter["chartMinusNelmSqm"])
        self.assertIn("pairs", scatter["samePairDifferences"])

    def test_same_cell_same_night_pairs_give_the_rms_difference_over_root_two(self):
        rows = [make_row(readingId="A:1", h3="cellX", chart=5, utc="2024-03-01T22:00:00Z"),
                make_row(readingId="A:2", h3="cellX", chart=3, utc="2024-03-01T23:10:00Z"),
                make_row(readingId="A:3", h3="cellY", chart=4, utc="2024-03-01T22:00:00Z"),
                make_row(readingId="A:4", h3="cellX", chart=4, utc="2024-03-02T22:00:00Z")]
        galactic = {row["readingId"]: 30.0 for row in rows}
        results = vc.run_check(committed_document(), rows, regions=REGIONS, galactic_a=galactic,
                               acquisition=ACQUISITION, provenance={"preregistrationCommit": "a" * 40,
                                                                    "codeCommit": "b" * 40})
        pairs = results["observerScatter"]["samePairDifferences"]
        self.assertEqual(1, pairs["pairs"])
        self.assertAlmostEqual(2.0 / math.sqrt(2.0), pairs["sd"], places=5)


# ----------------------------------------------------------------------------------------------- guards


def git(root, *args):
    return subprocess.run(["git", *args], cwd=root, check=True, capture_output=True, text=True).stdout.strip()


def csv_text(rows):
    out = io.StringIO()
    writer = csv.DictWriter(out, vc.COLUMNS, lineterminator="\n")
    writer.writeheader()
    for row in rows:
        values = {column: row["chart"] if column == "limitingMag" else row.get(column) for column in vc.COLUMNS}
        writer.writerow({column: ("" if value is None else value) for column, value in values.items()})
    return out.getvalue()


def build_root(directory):
    """A throwaway git repo holding the copies the check reads, with the preregistration committed first."""
    root = Path(directory)
    git(root, "init", "-q")
    git(root, "config", "user.email", "test@example.com")
    git(root, "config", "user.name", "Test")
    git(root, "config", "commit.gpgsign", "false")
    for sub in ("scripts", "test/fixtures", "docs/data/natural", "docs/data/verdict", "docs/data/zones"):
        (root / sub).mkdir(parents=True, exist_ok=True)
    shutil.copy(HERE / "astr_sky.py", root / "scripts/astr_sky.py")
    shutil.copy(HERE / "astr_zone.py", root / "scripts/astr_zone.py")
    (root / "test/fixtures/astr_sky_model.vectors.json").write_text("{}\n")
    (root / "docs/data/natural/natural-term-decisions.json").write_text("{}\n")
    shutil.copy(ROOT / "docs/data/zones/regions.json", root / "docs/data/zones/regions.json")
    rows = synthetic_rows()
    galactic = ["readingId,f107,galacticB,aod550,aodSource"]
    galactic += [f"{rid},150,{b},0.1,cams_global" for rid, b in GALACTIC_A.items()]
    (root / "docs/data/zones/ground-inputs.csv").write_text("\n".join(galactic) + "\n")

    doc = committed_document()
    doc["inputs"]["modelUnderTest"]["files"] = [
        {"path": path, "sha256": vp.file_sha256(root / path)}
        for path in ("scripts/astr_sky.py", "scripts/astr_zone.py", "test/fixtures/astr_sky_model.vectors.json",
                     "docs/data/natural/natural-term-decisions.json")]
    doc["inputs"]["groundInputs"]["sha256"] = vp.file_sha256(root / "docs/data/zones/ground-inputs.csv")
    (root / vp.PREREG_RELATIVE).write_text(json.dumps(doc, indent=2, sort_keys=True) + "\n")
    git(root, "add", ".")
    git(root, "commit", "-q", "-m", "prereg and model")
    commit = git(root, "rev-parse", "HEAD")

    inputs = root / "docs/data/verdict/verdict-inputs.csv"
    inputs.write_text(csv_text(rows))
    exclusions = {"setA": {"reports": 9, "kept": 9, "excluded": 0, "byReason": {}, "ids": {}},
                  "setB": {"selected": 6, "kept": 6, "excluded": 0, "byReason": {}, "ids": {}, "preSelection": {}},
                  "sensitivity": {"era5Missing": 1}, "preregistrationCommit": commit}
    (root / "docs/data/verdict/exclusions-acquisition.json").write_text(json.dumps(exclusions, sort_keys=True))
    receipts = {"preregistrationCommit": commit, "requests": {"total": 3, "byApi": {"era5": 1}},
                "overlap": {}, "penticton": {"sha256": "d" * 64}, "setA": {"kept": 9, "reports": 9},
                "setB": {"kept": 6, "selected": 6, "strata": {}, "targetUsed": 37},
                "outputs": {"verdict-inputs.csv": vp.file_sha256(inputs),
                            "exclusions-acquisition.json":
                                vp.file_sha256(root / "docs/data/verdict/exclusions-acquisition.json")}}
    (root / "docs/data/verdict/acquisition-receipts.json").write_text(json.dumps(receipts, sort_keys=True))
    git(root, "add", ".")
    git(root, "commit", "-q", "-m", "inputs")
    return root, commit


@contextlib.contextmanager
def quiet():
    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        yield out, err


class GuardTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root, self.commit = build_root(self.tmp.name)

    def run_main(self, *argv):
        with quiet() as (out, err):
            code = vc.main(list(argv), root=self.root, script=None)
        return code, out.getvalue(), err.getvalue()

    def test_the_guards_return_the_preregistration_commit_when_everything_matches(self):
        document, commit = vc.guards(self.root, script=None)
        self.assertEqual(self.commit, commit)
        self.assertEqual(40, len(commit))

    def test_an_uncommitted_change_to_the_preregistration_stops_the_run_before_computing(self):
        path = self.root / vp.PREREG_RELATIVE
        path.write_text(path.read_text().replace('"seed": 20261212', '"seed": 1'))
        with mock.patch.object(vc, "run_check", side_effect=AssertionError("computed before the guard")):
            code, _, err = self.run_main("--run")
        self.assertEqual(1, code)
        self.assertIn("preregistration", err.lower())
        self.assertFalse((self.root / vc.RESULTS_RELATIVE).exists())

    def test_a_model_file_whose_hash_differs_stops_the_run_before_computing(self):
        path = self.root / "scripts/astr_sky.py"
        path.write_text(path.read_text() + "\n# changed after the preregistration\n")
        with mock.patch.object(vc, "run_check", side_effect=AssertionError("computed before the guard")):
            code, _, err = self.run_main("--run")
        self.assertEqual(1, code)
        self.assertIn("astr_sky.py", err)
        self.assertFalse((self.root / vc.RESULTS_RELATIVE).exists())

    def test_inputs_that_do_not_match_the_receipts_stop_the_run_before_computing(self):
        path = self.root / "docs/data/verdict/verdict-inputs.csv"
        path.write_text(path.read_text() + "\n")
        with mock.patch.object(vc, "run_check", side_effect=AssertionError("computed before the guard")):
            code, _, err = self.run_main("--run")
        self.assertEqual(1, code)
        self.assertIn("verdict-inputs.csv", err)
        self.assertFalse((self.root / vc.RESULTS_RELATIVE).exists())

    def test_receipts_written_against_another_preregistration_commit_stop_the_run(self):
        path = self.root / "docs/data/verdict/acquisition-receipts.json"
        receipts = json.loads(path.read_text())
        receipts["preregistrationCommit"] = "e" * 40
        path.write_text(json.dumps(receipts, sort_keys=True))
        code, _, err = self.run_main("--run")
        self.assertEqual(1, code)
        self.assertIn("preregistration commit", err)

    def test_a_ground_inputs_file_that_differs_from_the_preregistration_stops_the_run(self):
        path = self.root / "docs/data/zones/ground-inputs.csv"
        path.write_text(path.read_text() + "x,1,2,3,cams_global\n")
        code, _, err = self.run_main("--run")
        self.assertEqual(1, code)
        self.assertIn("ground-inputs.csv", err)


class RunAndCheckTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root, self.commit = build_root(self.tmp.name)

    def run_main(self, *argv):
        with quiet() as (out, err):
            code = vc.main(list(argv), root=self.root, script=None)
        return code, out.getvalue(), err.getvalue()

    def test_run_writes_the_results_and_check_accepts_them_byte_for_byte(self):
        code, out, err = self.run_main("--run")
        self.assertEqual(0, code, err)
        path = self.root / vc.RESULTS_RELATIVE
        self.assertTrue(path.is_file())
        first = path.read_bytes()
        self.assertEqual(self.commit, json.loads(first)["preregistrationCommit"])
        git(self.root, "add", ".")
        git(self.root, "commit", "-q", "-m", "results")
        code, _, err = self.run_main("--check")
        self.assertEqual(0, code, err)
        code, _, err = self.run_main("--run")
        self.assertEqual(0, code, err)
        self.assertEqual(first, path.read_bytes())

    def test_check_fails_when_the_committed_results_differ_from_a_fresh_run(self):
        self.run_main("--run")
        path = self.root / vc.RESULTS_RELATIVE
        path.write_text(path.read_text().replace('"label": "preregistered"', '"label": "preregistered "'))
        git(self.root, "add", ".")
        git(self.root, "commit", "-q", "-m", "tampered results")
        code, _, err = self.run_main("--check")
        self.assertEqual(1, code)
        self.assertIn("differ", err)

    def test_run_refuses_to_replace_results_that_would_change(self):
        self.run_main("--run")
        path = self.root / vc.RESULTS_RELATIVE
        path.write_text(path.read_text().replace('"label": "preregistered"', '"label": "preregistered "'))
        code, _, err = self.run_main("--run")
        self.assertEqual(1, code)
        self.assertIn("new reported run", err)

    def test_post_hoc_needs_existing_results_and_writes_a_separate_labelled_file(self):
        code, _, err = self.run_main("--run", "--post-hoc")
        self.assertEqual(1, code)
        self.assertIn(vc.RESULTS_RELATIVE.split("/")[-1], err)
        self.run_main("--run")
        git(self.root, "add", ".")
        git(self.root, "commit", "-q", "-m", "results")
        before = (self.root / vc.RESULTS_RELATIVE).read_bytes()
        code, _, err = self.run_main("--run", "--post-hoc")
        self.assertEqual(0, code, err)
        after = json.loads((self.root / vc.AFTER_RELATIVE).read_text())
        self.assertEqual("post-hoc", after["label"])
        self.assertEqual(before, (self.root / vc.RESULTS_RELATIVE).read_bytes())
        git(self.root, "add", ".")
        git(self.root, "commit", "-q", "-m", "after")
        code, _, err = self.run_main("--check", "--post-hoc")
        self.assertEqual(0, code, err)

    def test_post_hoc_accepts_a_changed_model_file_and_records_its_new_hash(self):
        self.run_main("--run")
        git(self.root, "add", ".")
        git(self.root, "commit", "-q", "-m", "results")
        path = self.root / "docs/data/natural/natural-term-decisions.json"
        path.write_text('{"changed": true}\n')
        code, _, _ = self.run_main("--run")
        self.assertEqual(1, code)
        code, _, err = self.run_main("--run", "--post-hoc")
        self.assertEqual(0, code, err)
        after = json.loads((self.root / vc.AFTER_RELATIVE).read_text())
        recorded = after["provenance"]["modelSha256"]["docs/data/natural/natural-term-decisions.json"]
        self.assertEqual(vp.file_sha256(path), recorded)


class ScriptShapeTests(unittest.TestCase):
    source = (HERE / "verdict_check.py").read_text()

    def test_the_columns_equal_the_acquisition_columns(self):
        self.assertEqual(tuple(verdict_inputs.COLUMNS), tuple(vc.COLUMNS))

    def test_the_states_are_the_models_states(self):
        self.assertEqual(tuple(astr_sky.STATES), tuple(vc.STATES))

    def test_no_gate_or_margin_literal_appears_in_the_script(self):
        code = re.sub(r'"""[\s\S]*?"""', "", self.source)
        code = "\n".join(line.split("#")[0] for line in code.splitlines())
        for literal in (r"\b0\.80?\b", r"\b0\.30?\b", r"\b0\.05\b", r"\b0\.10?\b"):
            self.assertIsNone(re.search(literal, code), f"{literal} appears in the script code")

    def test_the_script_imports_the_model_and_does_not_reimplement_it(self):
        self.assertIn("import astr_sky", self.source)
        for name in ("def hour_quality", "def sky_state", "def moon_ratio", "def why(", "def natural_term"):
            self.assertNotIn(name, self.source)

    def test_the_script_has_no_network_import(self):
        imports = re.findall(r"^\s*(?:import|from)\s+([A-Za-z_][\w.]*)", self.source, re.MULTILINE)
        for banned in ("urllib", "http", "requests", "socket", "ftplib", "smtplib", "ssl"):
            self.assertFalse([name for name in imports if name.split(".")[0] == banned], banned)
        self.assertNotIn("curl", self.source)

    def test_the_run_makes_no_network_call(self):
        with mock.patch.object(natural_inputs, "fetch", side_effect=AssertionError("network used")):
            with mock.patch("socket.socket", side_effect=AssertionError("socket opened")):
                results = check()
        self.assertEqual(9, results["statistics"]["A"]["n"])


if __name__ == "__main__":
    unittest.main()
