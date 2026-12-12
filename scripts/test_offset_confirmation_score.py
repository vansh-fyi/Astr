"""Tests for scripts/offset_confirmation_score.py (quick task 261213-1h0).

Offline, synthetic rows and temporary directories only. The 750 MB release, the network and the real holdout are
never touched: the scorer's pure functions take already-built rows, and the guards are tested on a throwaway
git repository.
"""

import copy
import json
import math
import random
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE / "zone_ground"))

import astr_sky  # noqa: E402
import offset_confirmation_prereg as ocp  # noqa: E402
import offset_confirmation_score as ocs  # noqa: E402
import verdict_bias_diagnostic as diagnostic  # noqa: E402
from astr_zone import nelm_from_sqm  # noqa: E402

ROOT = HERE.parent
SQM, CHART = ocp.FROZEN_SQM_OFFSET, ocp.FROZEN_CHART_OFFSET
REGIONS = {"rules": [{"id": "alpha"}, {"id": "beta"}, {"id": "gamma"}, {"id": "delta", "fallback": True}]}


def document():
    return json.loads((ROOT / ocp.PREREG_RELATIVE).read_text())


def make_row(index, cell=None, region="alpha", band="1-3", aerosol=0.2, source="fetched", chart=5, sqm=20.5):
    return {"readingId": f"r{index:04d}", "cell": cell or f"cell{index:04d}", "region": region, "band": band,
            "chart": chart, "measured_sqm": sqm, "predicted_sqm": sqm + 0.4, "aerosol": aerosol,
            "hour": "2025-08-01T03:00", "aerosol_key": ("2025-08-01", 1, 1), "day": "2025-08-01", "source": source}


def spread_rows(count=60, cells=30, regions=("alpha", "beta", "gamma"), seed=3):
    rng = random.Random(seed)
    bands = ("1-3", "4-6", "7-9")
    rows = []
    for index in range(count):
        row = make_row(index, cell=f"cell{index % cells:04d}", region=regions[(index // 3) % len(regions)],
                       band=bands[index % 3], chart=rng.randint(3, 7), sqm=round(rng.uniform(19.0, 21.8), 2),
                       aerosol=round(rng.uniform(0.0, 0.6), 3), source="cache" if index % 7 == 0 else "fetched")
        rows.append(row)
    return rows


def inputs_for(rows, counts=None, document_override=None, receipt=None):
    doc = document_override or document()
    return SimpleNamespace(document=doc, regions=REGIONS, rows=rows, counts=counts or {"kept": len(rows)},
                           receipt=receipt or {"counts": {"matched": len(rows), "matchedBySource": {},
                                                          "excluded": 0, "excludedByReason": {}},
                                               "requests": {"http": 1, "units": 1}},
                           sqm_offset=SQM, chart_offset=CHART,
                           provenance={"preregistrationCommit": "a" * 40, "scorerCommit": "b" * 40})


class ErrorTests(unittest.TestCase):
    def test_the_per_row_error_is_the_preregistered_formula(self):
        row = make_row(1, chart=5, sqm=20.3, aerosol=0.35)
        expected = 5 - nelm_from_sqm(row["predicted_sqm"] - SQM) + astr_sky.aerosol_loss_mag(0.35) - CHART
        self.assertEqual(expected, ocs.row_error(row, SQM, CHART))

    def test_the_mean_equals_the_diagnostics_matched_aerosol_with_both_offsets(self):
        rows = spread_rows()
        mean = sum(ocs.row_error(r, SQM, CHART) for r in rows) / len(rows)
        oracle = diagnostic.holdout_score(rows, SQM, CHART)["matchedAerosolWithBothOffsets"]["bias"]
        self.assertAlmostEqual(oracle, mean, places=4)

    def test_the_reference_block_with_no_offsets_equals_the_diagnostics_baseline(self):
        rows = spread_rows()
        mean = sum(ocs.row_error(r, 0.0, 0.0) for r in rows) / len(rows)
        oracle = diagnostic.holdout_score(rows, SQM, CHART)["matchedAerosolBaseline"]["bias"]
        self.assertAlmostEqual(oracle, mean, places=4)


class GateTests(unittest.TestCase):
    def test_exactly_0_30_passes_and_a_hair_above_fails(self):
        self.assertEqual("pass", ocs.gate_verdict(0.30, 20, 3))
        self.assertEqual("pass", ocs.gate_verdict(-0.30, 20, 3))
        self.assertEqual("fail", ocs.gate_verdict(0.3000001, 20, 3))
        self.assertEqual("fail", ocs.gate_verdict(-0.3000001, 20, 3))

    def test_too_few_cells_or_regions_is_not_validated_not_pass_or_fail(self):
        for cells, regions in ((19, 3), (20, 2), (3, 1), (0, 0)):
            self.assertEqual("not validated", ocs.gate_verdict(0.9, cells, regions), (cells, regions))
            self.assertEqual("not validated", ocs.gate_verdict(0.0, cells, regions), (cells, regions))


class LabelTests(unittest.TestCase):
    def test_a_band_with_19_cells_or_2_regions_is_not_validated(self):
        self.assertTrue(ocs.slice_label("band", 19, 3)[0])
        self.assertTrue(ocs.slice_label("band", 20, 2)[0])
        self.assertFalse(ocs.slice_label("band", 20, 3)[0])

    def test_the_overall_set_follows_the_band_rule(self):
        self.assertTrue(ocs.slice_label("overall", 19, 7)[0])
        self.assertTrue(ocs.slice_label("overall", 249, 2)[0])
        self.assertFalse(ocs.slice_label("overall", 20, 3)[0])

    def test_a_region_slice_is_not_validated_below_20_cells_whatever_its_region_count(self):
        self.assertTrue(ocs.slice_label("region", 19, 1)[0])
        self.assertFalse(ocs.slice_label("region", 20, 1)[0])
        self.assertFalse(ocs.slice_label("region", 80, 1)[0])

    def test_the_reason_is_stated(self):
        flag, reason = ocs.slice_label("band", 5, 1)
        self.assertTrue(flag)
        self.assertIn("5 cells", reason)
        self.assertEqual((False, None), ocs.slice_label("band", 30, 4))


class BootstrapTests(unittest.TestCase):
    def groups(self):
        return {f"c{i}": [(-1.0 if i % 2 else 1.0)] for i in range(40)}

    def test_it_resamples_cells_and_is_identical_on_a_repeat(self):
        first = ocs.bootstrap_interval(self.groups())
        self.assertEqual(first, ocs.bootstrap_interval(self.groups()))

    def test_the_interval_encloses_the_mean_of_a_symmetric_example(self):
        low, high = ocs.bootstrap_interval(self.groups())
        self.assertLess(low, 0.0)
        self.assertGreater(high, 0.0)

    def test_it_keeps_every_row_of_a_drawn_cell(self):
        # one cell holds three rows of 3.0, the other one row of 0.0: a replicate mean is 0, 0.75, 1.5, 2.25 or 3
        low, high = ocs.bootstrap_interval({"a": [3.0, 3.0, 3.0], "b": [0.0]})
        self.assertGreaterEqual(low, 0.0)
        self.assertLessEqual(high, 3.0)
        self.assertEqual(0.0, low)
        self.assertEqual(3.0, high)

    def test_it_follows_the_preregistered_generator_and_indexes(self):
        groups = {f"c{i}": [float(i)] for i in range(10)}
        rng = random.Random(20261213)
        means = []
        for _ in range(10000):
            total = count = 0
            for _ in range(10):
                values = groups[f"c{math.floor(rng.random() * 10)}"]
                total += sum(values)
                count += len(values)
            means.append(total / count)
        means.sort()
        self.assertEqual((means[250], means[9750]), ocs.bootstrap_interval(groups))

    def test_an_empty_slice_has_no_interval(self):
        self.assertEqual((None, None), ocs.bootstrap_interval({}))


class ResultsTests(unittest.TestCase):
    def results(self, rows=None, **kwargs):
        return ocs.build_results(inputs_for(rows if rows is not None else spread_rows(), **kwargs))

    def test_a_row_without_aerosol_is_never_scored_or_defaulted(self):
        rows = spread_rows()
        rows.append(make_row(999, aerosol=None))
        results = self.results(rows)
        self.assertEqual(60, results["overall"]["n"])
        self.assertEqual(60, results["reference"]["noOffsets"]["n"])

    def test_every_region_id_is_listed_with_n_zero_shown(self):
        results = self.results()
        self.assertEqual(["alpha", "beta", "delta", "gamma"], sorted(results["regions"]))
        self.assertEqual(0, results["regions"]["delta"]["n"])
        self.assertIsNone(results["regions"]["delta"]["mean"])
        self.assertTrue(results["regions"]["delta"]["notValidated"])

    def test_the_three_zone_bands_are_present(self):
        self.assertEqual(["1-3", "4-6", "7-9"], sorted(self.results()["bands"]))

    def test_the_gate_uses_the_unrounded_absolute_mean_and_states_the_verdict(self):
        results = self.results()
        errors = [ocs.row_error(r, SQM, CHART) for r in spread_rows()]
        mean = sum(errors) / len(errors)
        self.assertAlmostEqual(abs(mean), results["gate"]["value"], places=5)
        self.assertEqual(0.30, results["gate"]["threshold"])
        self.assertEqual(30, results["gate"]["cells"])
        self.assertEqual(3, results["gate"]["regions"])
        self.assertEqual(ocs.gate_verdict(mean, 30, 3), results["gate"]["verdict"])
        self.assertIn(results["gate"]["verdict"], ("pass", "fail"))

    def test_a_validated_overall_set_is_passed_or_failed_on_its_number(self):
        rows = spread_rows(count=90, cells=45)
        results = self.results(rows)
        self.assertEqual(ocs.gate_verdict(results["gate"]["meanSigned"], 45, 3), results["gate"]["verdict"])
        self.assertIn(results["gate"]["verdict"], ("pass", "fail"))

    def test_a_validated_band_states_whether_its_absolute_mean_exceeds_0_30(self):
        rows = spread_rows(count=150, cells=75)
        band = self.results(rows)["bands"]["1-3"]
        self.assertFalse(band["notValidated"])
        self.assertEqual(abs(band["mean"]) > 0.30, band["exceeds030"])

    def test_a_not_validated_band_carries_no_exceeds_statement(self):
        rows = spread_rows(count=60, cells=30)
        band = self.results(rows)["bands"]["1-3"]
        self.assertTrue(band["notValidated"])
        self.assertIsNone(band["exceeds030"])

    def test_the_extra_without_previously_viewed_rows_drops_exactly_the_cache_sourced_rows(self):
        rows = spread_rows()
        viewed = sum(r["source"] == "cache" for r in rows)
        results = self.results(rows)
        self.assertEqual(len(rows) - viewed, results["reference"]["excludingPreviouslyViewed"]["n"])
        self.assertEqual(len(rows), results["overall"]["n"])

    def test_the_results_text_is_reproducible_byte_for_byte(self):
        first = ocs.dumps(self.results())
        second = ocs.dumps(self.results())
        self.assertEqual(first, second)
        self.assertTrue(first.endswith("\n"))
        self.assertEqual(first, ocs.dumps(json.loads(first)))

    def test_it_does_not_modify_its_input_rows(self):
        rows = spread_rows()
        before = copy.deepcopy(rows)
        self.results(rows)
        self.assertEqual(before, rows)

    def test_the_preregistration_commit_is_recorded(self):
        self.assertEqual("a" * 40, self.results()["provenance"]["preregistrationCommit"])


class GuardTests(unittest.TestCase):
    def test_a_second_run_is_refused_once_the_results_file_exists(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "results.json"
            ocs.write_once(path, "{}\n")
            with self.assertRaises(ocs.ScoreError):
                ocs.write_once(path, "{}\n")
            self.assertEqual("{}\n", path.read_text())

    def test_a_rederived_offset_that_differs_is_refused(self):
        inputs = inputs_for(spread_rows())
        ocs.assert_offsets(inputs)
        for field, value in (("sqm_offset", SQM + 1e-9), ("chart_offset", CHART - 1e-9)):
            changed = copy.copy(inputs)
            setattr(changed, field, value)
            with self.assertRaises(ocs.ScoreError, msg=field):
                ocs.assert_offsets(changed)

    def receipt_for(self, rows):
        return {"rows": [{"readingId": r["readingId"], "hour": r["hour"], "aerosolKey": list(r["aerosol_key"]),
                          "source": r["source"], "aod550": r["aerosol"], "exclusion": None} for r in rows]}

    def test_rows_that_agree_with_the_receipt_are_accepted(self):
        rows = spread_rows(count=10, cells=10)
        ocs.assert_rows_match_receipt(rows, self.receipt_for(rows))

    def test_a_row_that_disagrees_with_the_receipt_is_refused(self):
        rows = spread_rows(count=10, cells=10)
        receipt = self.receipt_for(rows)
        receipt["rows"][3]["aod550"] = 0.99
        with self.assertRaises(ocs.ScoreError):
            ocs.assert_rows_match_receipt(rows, receipt)
        receipt = self.receipt_for(rows)
        receipt["rows"].pop()
        with self.assertRaises(ocs.ScoreError):
            ocs.assert_rows_match_receipt(rows, receipt)

    def test_the_previously_viewed_count_must_equal_the_preregistered_one(self):
        rows = spread_rows(count=10, cells=10)
        doc = document()
        doc["holdout"]["expectedPreviouslyViewedMatched"] = sum(r["source"] == "cache" for r in rows)
        ocs.assert_previously_viewed(rows, doc)
        doc["holdout"]["expectedPreviouslyViewedMatched"] += 1
        with self.assertRaises(ocs.ScoreError):
            ocs.assert_previously_viewed(rows, doc)

    def git(self, root, *args):
        subprocess.run(["git", *args], cwd=root, check=True, capture_output=True, text=True)

    def test_an_uncommitted_or_modified_file_stops_every_mode(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            self.git(root, "init", "-q")
            self.git(root, "config", "user.email", "t@example.com")
            self.git(root, "config", "user.name", "T")
            self.git(root, "config", "commit.gpgsign", "false")
            (root / "a.py").write_text("a\n")
            (root / "b.py").write_text("b\n")
            self.git(root, "add", "a.py")
            self.git(root, "commit", "-q", "-m", "a")
            with self.assertRaises(ocs.PreregError):
                ocs.require_all_committed(root, ["a.py", "b.py"])          # b.py has no commit
            self.git(root, "add", "b.py")
            self.git(root, "commit", "-q", "-m", "b")
            ocs.require_all_committed(root, ["a.py", "b.py"])
            (root / "a.py").write_text("changed\n")
            with self.assertRaises(ocs.PreregError):
                ocs.require_all_committed(root, ["a.py", "b.py"])


class BlockTests(unittest.TestCase):
    def setUp(self):
        self.results = json.loads(ocs.dumps(ocs.build_results(inputs_for(spread_rows(count=150, cells=75)))))
        self.blocks = ocs.render_blocks(self.results)
        self.report = ("# Offset confirmation\n\n" + "\n\n".join(self.blocks.values()) + "\n\n"
                       "partial prior exposure; same observer population; same release; a calibration, not a "
                       "physical explanation; drift.\n")

    def test_the_headline_gives_the_verdict_and_the_number(self):
        headline = self.blocks["headline"]
        self.assertIn(self.results["gate"]["verdict"], headline)
        self.assertIn(f"{self.results['gate']['value']:.3f}", headline)
        self.assertIn("0.30", headline)

    def test_the_tables_label_every_not_validated_slice(self):
        tables = self.blocks["tables"]
        for name, block in self.results["regions"].items():
            self.assertIn(name, tables)
        self.assertEqual(any(b["notValidated"] for b in self.results["regions"].values()), "not validated" in tables)

    def test_the_exclusions_block_states_both_stages(self):
        text = self.blocks["exclusions"]
        for reason, count in self.results["holdout"]["counts"].items():
            self.assertIn(reason, text)
        self.assertIn("aod-missing", text)
        self.assertIn("request-failed", text)

    def test_a_report_with_the_blocks_and_phrases_passes(self):
        self.assertEqual([], ocs.check_report(self.results, self.report))

    def test_a_report_that_omits_a_generated_block_is_rejected(self):
        for name, block in self.blocks.items():
            problems = ocs.check_report(self.results, self.report.replace(block, ""))
            self.assertTrue(problems, name)

    def test_a_report_that_alters_a_generated_block_is_rejected(self):
        altered = self.report.replace("fail", "nearly passed").replace("pass", "nearly passed")
        self.assertTrue(ocs.check_report(self.results, altered))
        altered_number = self.report.replace(f"{self.results['gate']['value']:.3f}", "0.000")
        self.assertTrue(ocs.check_report(self.results, altered_number))

    def test_a_report_missing_a_required_phrase_is_rejected(self):
        for phrase in ("partial prior exposure", "same observer population", "same release", "calibration", "drift"):
            problems = ocs.check_report(self.results, self.report.replace(phrase, "xxxx"))
            self.assertTrue(any(phrase in p for p in problems), phrase)

    def test_the_verdict_word_must_appear(self):
        results = copy.deepcopy(self.results)
        results["gate"]["verdict"] = "pass" if self.results["gate"]["verdict"] != "pass" else "fail"
        self.assertTrue(ocs.check_report(results, self.report))


if __name__ == "__main__":
    unittest.main()
