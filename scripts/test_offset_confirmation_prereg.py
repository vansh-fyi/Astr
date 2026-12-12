"""Tests for scripts/offset_confirmation_prereg.py (quick task 261213-1h0).

Covers what the later scripts rely on: validate accepts the committed design and refuses every loosening or
leak, the raw text keeps the two frozen constants' digits, verify_inputs_unchanged names the first input whose
sha256 changed, and check_holdout refuses a holdout that is not the preregistered one. No network, no release.
"""

import contextlib
import copy
import hashlib
import io
import json
import math
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import offset_confirmation_prereg as ocp  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
REAL = ROOT / ocp.PREREG_RELATIVE


def document():
    return json.loads(REAL.read_text())


class ValidateTests(unittest.TestCase):
    def reject(self, mutate, message):
        doc = document()
        mutate(doc)
        with self.assertRaises(ocp.PreregError, msg=message):
            ocp.validate(doc)

    def test_accepts_the_committed_preregistration(self):
        ocp.validate(document())

    def test_does_not_modify_its_input(self):
        doc = document()
        before = copy.deepcopy(doc)
        ocp.validate(doc)
        self.assertEqual(before, doc)

    def test_rejects_a_gate_threshold_above_0_30(self):
        self.reject(lambda d: d["gate"].__setitem__("threshold", 0.31), "gate 0.31")

    def test_rejects_either_frozen_constant_changed_in_the_last_digit(self):
        # the next representable float is the smallest possible change to a constant
        self.reject(lambda d: d["frozenConstants"]["sqmOffset"].__setitem__(
            "value", math.nextafter(ocp.FROZEN_SQM_OFFSET, 1.0)), "sqm")
        self.reject(lambda d: d["frozenConstants"]["chartOffset"].__setitem__(
            "value", math.nextafter(ocp.FROZEN_CHART_OFFSET, -1.0)), "chart")

    def test_rejects_a_missing_required_key(self):
        self.assertTrue(ocp.REQUIRED_KEYS)
        for key in sorted(ocp.REQUIRED_KEYS):
            self.reject(lambda d, key=key: d.pop(key), key)

    def test_rejects_a_result_bearing_key(self):
        for key in sorted(ocp.FORBIDDEN_KEYS):
            self.reject(lambda d, key=key: d.__setitem__(key, {"mean": 0.1}), key)

    def test_rejects_caps_above_400_requests_or_600_units(self):
        self.reject(lambda d: d["aerosolAcquisition"]["caps"].__setitem__("httpRequests", 401), "requests")
        self.reject(lambda d: d["aerosolAcquisition"]["caps"].__setitem__("locationUnits", 601), "units")

    def test_rejects_a_host_list_that_is_not_exactly_the_air_quality_host(self):
        self.reject(lambda d: d["aerosolAcquisition"].__setitem__(
            "allowedHosts", ["air-quality-api.open-meteo.com", "archive-api.open-meteo.com"]), "two hosts")
        self.reject(lambda d: d["aerosolAcquisition"].__setitem__("allowedHosts", []), "no host")
        self.reject(lambda d: d["aerosolAcquisition"].__setitem__("allowedHosts", ["archive-api.open-meteo.com"]),
                    "wrong host")

    def test_rejects_spacing_below_the_minimum(self):
        self.reject(lambda d: d["aerosolAcquisition"]["spacing"].__setitem__("minimumSeconds", 0.1), "0.1 s")
        self.reject(lambda d: d["aerosolAcquisition"]["spacing"].__setitem__("secondsPerLocationUnit", 0.1), "0.1/unit")

    def test_rejects_a_not_validated_threshold_other_than_20_cells_and_3_regions(self):
        self.reject(lambda d: d["notValidatedRule"].__setitem__("minCells", 19), "cells")
        self.reject(lambda d: d["notValidatedRule"].__setitem__("minRegions", 2), "regions")

    def test_rejects_an_expected_row_count_other_than_395(self):
        self.reject(lambda d: d["holdout"].__setitem__("expectedRows", 394), "rows")

    def test_rejects_a_malformed_row_id_fingerprint(self):
        for bad in ("", "abc", "G" * 64, "A" * 64, None):
            self.reject(lambda d, bad=bad: d["holdout"].__setitem__("rowIdsSha256", bad), repr(bad))

    def test_rejects_a_missing_exposure_disclosure(self):
        self.reject(lambda d: d.__setitem__("priorExposure", {"statement": ""}), "empty")
        self.reject(lambda d: d.__setitem__("priorExposure", {}), "absent statement")
        self.reject(lambda d: d.__setitem__("priorExposure", {"statement": "No exposure."}), "no partial-exposure wording")


class RawTextTests(unittest.TestCase):
    def test_the_two_frozen_constants_appear_with_their_exact_digits(self):
        text = REAL.read_text()
        self.assertIn("0.3104864043054718", text)
        self.assertIn("-0.21063229299089667", text)
        self.assertEqual(0.3104864043054718, ocp.FROZEN_SQM_OFFSET)
        self.assertEqual(-0.21063229299089667, ocp.FROZEN_CHART_OFFSET)


class InputsTests(unittest.TestCase):
    def build(self, directory):
        root = Path(directory)
        (root / "docs/data/verdict").mkdir(parents=True)
        names = {
            "rawFile": "data/raw.csv", "ruleSource": "scripts/rule.py", "regions": "docs/regions.json",
            "frozenInputs": "docs/data/verdict/frozen.csv", "earlierAcquisitionReceipts": "docs/data/verdict/receipts.json",
        }
        inputs = {}
        for key, relative in names.items():
            path = root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(f"content of {key}\n")
            inputs[key] = {"path": relative, "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
        model = root / "model.py"
        model.write_text("model\n")
        inputs["modelUnderTest"] = {"files": [{"path": "model.py", "sha256": hashlib.sha256(model.read_bytes()).hexdigest()}]}
        return root, {"inputs": inputs}, names

    def test_passes_when_every_hash_matches(self):
        with tempfile.TemporaryDirectory() as directory:
            root, doc, _ = self.build(directory)
            ocp.verify_inputs_unchanged(doc, root)

    def test_names_the_first_input_that_changed(self):
        with tempfile.TemporaryDirectory() as directory:
            root, doc, names = self.build(directory)
            (root / names["regions"]).write_text("changed\n")
            (root / names["frozenInputs"]).write_text("changed too\n")
            with self.assertRaises(ocp.PreregError) as caught:
                ocp.verify_inputs_unchanged(doc, root)
            self.assertIn(names["regions"], str(caught.exception))
            self.assertNotIn(names["frozenInputs"], str(caught.exception))

    def test_names_each_kind_of_input(self):
        for key in ("rawFile", "ruleSource", "regions", "frozenInputs", "earlierAcquisitionReceipts"):
            with tempfile.TemporaryDirectory() as directory:
                root, doc, names = self.build(directory)
                (root / names[key]).write_text("changed\n")
                with self.assertRaises(ocp.PreregError, msg=key) as caught:
                    ocp.verify_inputs_unchanged(doc, root)
                self.assertIn(names[key], str(caught.exception))

    def test_names_a_changed_model_file(self):
        with tempfile.TemporaryDirectory() as directory:
            root, doc, _ = self.build(directory)
            (root / "model.py").write_text("changed\n")
            with self.assertRaises(ocp.PreregError) as caught:
                ocp.verify_inputs_unchanged(doc, root)
            self.assertIn("model.py", str(caught.exception))

    def test_names_a_missing_input(self):
        with tempfile.TemporaryDirectory() as directory:
            root, doc, names = self.build(directory)
            (root / names["rawFile"]).unlink()
            with self.assertRaises(ocp.PreregError) as caught:
                ocp.verify_inputs_unchanged(doc, root)
            self.assertIn(names["rawFile"], str(caught.exception))


class HoldoutTests(unittest.TestCase):
    def synthetic(self):
        doc = document()
        rows = [{"readingId": f"r{index:03d}"} for index in range(doc["holdout"]["expectedRows"])]
        doc["holdout"]["rowIdsSha256"] = ocp.row_ids_fingerprint(rows)
        counts = dict(doc["holdout"]["expectedCounts"])
        return doc, rows, counts

    def test_accepts_the_preregistered_holdout(self):
        doc, rows, counts = self.synthetic()
        ocp.check_holdout(doc, rows, counts)

    def test_raises_when_the_row_count_is_not_395(self):
        doc, rows, counts = self.synthetic()
        with self.assertRaises(ocp.PreregError):
            ocp.check_holdout(doc, rows[:-1], counts)

    def test_raises_when_the_fingerprint_differs(self):
        doc, rows, counts = self.synthetic()
        rows[0] = {"readingId": "another"}
        with self.assertRaises(ocp.PreregError):
            ocp.check_holdout(doc, rows, counts)

    def test_raises_when_the_counts_by_reason_differ(self):
        doc, rows, counts = self.synthetic()
        counts["duplicate"] += 1
        with self.assertRaises(ocp.PreregError):
            ocp.check_holdout(doc, rows, counts)

    def test_fingerprint_does_not_depend_on_row_order(self):
        _, rows, _ = self.synthetic()
        self.assertEqual(ocp.row_ids_fingerprint(rows), ocp.row_ids_fingerprint(list(reversed(rows))))


class RealFingerprintTests(unittest.TestCase):
    def test_the_fingerprint_rule_matches_the_text_rule(self):
        ids = ["b", "a"]
        expected = hashlib.sha256(b"a\nb\n").hexdigest()
        self.assertEqual(expected, ocp.row_ids_fingerprint([{"readingId": i} for i in ids]))


class CheckCommandTests(unittest.TestCase):
    def test_check_without_a_commit_fails_cleanly_and_prints_nothing_to_stdout(self):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = ocp.main(["--check"], root=Path(tempfile.mkdtemp()))
        self.assertEqual(1, code)
        self.assertEqual("", out.getvalue())


if __name__ == "__main__":
    unittest.main()
