"""Guards for the sky model calibration (quick task 261213-2ex, Task 3, design conflict 3).

scripts/verdict_bias_diagnostic.py is hash-pinned by docs/data/verdict/offset-confirmation-prereg.json
(inputs.ruleSource), so it cannot be edited. It reaches the sky model in two places: fit_offsets calls
verdict_check.model_hour and build_holdout calls astr_sky.sqm_effective directly. On the calibrated tree both would
silently return calibrated numbers. This file proves, without editing the pinned script, that

  * with CALIBRATION_ENABLED on, neither predicted-SQM path gives the uncalibrated output (so a caller that wants the
    uncalibrated model must use verdict_check.constants({"CALIBRATION_ENABLED": False}) or work at the frozen commit),
  * the pinned diagnostic is byte-identical to the preregistered hash, and
  * the rule for research scripts is written down in scripts/calibration_research_note.md.

Offline and synthetic: nothing here reads the acquired data or a result file.
"""

import csv
import hashlib
import json
import math
import sys
import tempfile
import types
from datetime import date, timedelta
import unittest
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE / "zone_ground"))

import astr_sky  # noqa: E402
import verdict_bias_diagnostic as diagnostic  # noqa: E402
import verdict_check as vc  # noqa: E402
import verdict_inputs  # noqa: E402

ROOT = HERE.parent
PREREG = ROOT / "docs/data/verdict/offset-confirmation-prereg.json"
DECISIONS = ROOT / "docs/data/verdict/calibration-decisions.json"
NOTE = HERE / "calibration_research_note.md"
OFF = {"CALIBRATION_ENABLED": False}


def make_row(**overrides):
    row = {
        "set": "A", "readingId": "t:1", "utc": "2024-03-01T22:00:00Z", "lat": 40.0, "lon": -100.0,
        "h3": "882a107a2bfffff", "chart": 5, "cloudClass": "clear", "sqm": 20.5, "sunAlt": -40.0,
        "moonAlt": -30.0, "moonIllumination": 0.5, "zoneR": 0.3, "rSource": "release-stored", "aod550": 0.05,
        "f30": 129.0, "cloudForecast": None, "cloudEra5": None, "elevation": 100.0, "zone": 2, "stratum": "",
        "elevationModel": None,
    }
    row.update(overrides)
    return row


def regions():
    return json.loads((ROOT / "docs/data/zones/regions.json").read_text())


class FitOffsetsPathTests(unittest.TestCase):
    """verdict_bias_diagnostic.fit_offsets, reached through verdict_check.model_hour."""

    def rows(self):
        return [make_row(readingId=f"t:{i}", zoneR=r, chart=chart, sqm=sqm)
                for i, (r, chart, sqm) in enumerate([(0.1, 6, 21.6), (0.3, 6, 21.2), (0.8, 5, 20.9),
                                                    (1.5, 5, 20.4), (2.5, 4, 19.9)])]

    def test_the_uncalibrated_fit_is_finite(self):
        with vc.constants(OFF):
            _, sqm_offset, chart_offset = diagnostic.fit_offsets(self.rows(), regions())
        self.assertTrue(math.isfinite(sqm_offset) and math.isfinite(chart_offset))

    def test_with_the_switch_on_the_fit_is_not_the_uncalibrated_one(self):
        with vc.constants(OFF):
            _, off_sqm_offset, _ = diagnostic.fit_offsets(self.rows(), regions())
        # With the switch on the model's reported limiting magnitude carries the chart offset, so decompose cannot
        # reconstruct the error and raises; if it ever returned, its sqm offset must differ. Equality is the failure.
        try:
            _, on_sqm_offset, _ = diagnostic.fit_offsets(self.rows(), regions())
        except ValueError:
            return
        self.assertNotAlmostEqual(off_sqm_offset, on_sqm_offset, places=9)


class BuildHoldoutPathTests(unittest.TestCase):
    """The predicted SQM of verdict_bias_diagnostic.build_holdout, driven offline with one synthetic report."""

    ROW = {"ID": "900001", "ObsType": "GAN", "Latitude": "34.9592083", "Longitude": "-116.419389",
           "Elevation(m)": "788.28", "LocalDate": "2025-11-16", "LocalTime": "23:05", "UTDate": "2025-11-17",
           "UTTime": "07:05", "LimitingMag": "5", "SQMReading": "19.93", "SQMSerial": "", "CloudCover": "clear",
           "Constellation": "Perseus", "SkyComment": "", "LocationComment": "", "Country": "United States"}

    def predicted(self, directory, switch_off):
        raw = Path(directory)
        with (raw / "GaN2025.csv").open("w", newline="", encoding="utf-8") as stream:
            writer = csv.DictWriter(stream, fieldnames=list(self.ROW))
            writer.writeheader()
            writer.writerow(self.ROW)
        paths = types.SimpleNamespace(cache_dir=raw, zones_bin=raw / "none.bin", raw_dir=raw)
        document = {"inputs": {"liveRelease": {"coverage": {"latMin": -90.0, "latMax": 90.0}}}}
        first = date(2025, 10, 1)
        daily = {(first + timedelta(days=k)).isoformat(): 150.0 for k in range(60)}

        class FakeRelease:
            def __init__(self, *_):
                pass

            def resolve(self, _cell):
                return verdict_inputs.Resolution(4, 1.7, "release-stored", None)

            def close(self):
                pass

        def run():
            with mock.patch.object(verdict_inputs, "load_flux", return_value=(daily, None)), \
                    mock.patch.object(verdict_inputs, "locate_factory",
                                      return_value=lambda report: (None, ("2025-11-17", 0, 0))), \
                    mock.patch.object(verdict_inputs, "Release", FakeRelease), \
                    mock.patch.object(diagnostic.sun_moon, "altitudes", return_value=(-40.0, -30.0)):
                rows, counts = diagnostic.build_holdout(paths, document, [], regions(), {})
            self.assertEqual(1, len(rows), counts)
            return rows[0]["predicted_sqm"]

        if switch_off:
            with vc.constants(OFF):
                return run()
        return run()

    def test_the_predicted_sqm_differs_between_the_switch_on_and_off_by_the_sqm_offset(self):
        with tempfile.TemporaryDirectory() as directory:
            off = self.predicted(directory, True)
        with tempfile.TemporaryDirectory() as directory:
            on = self.predicted(directory, False)
        self.assertNotEqual(on, off, "the switch-on predicted SQM equals the uncalibrated one")
        self.assertAlmostEqual(off - on, astr_sky.SQM_OFFSET_MAG, places=12)

    def test_the_pinned_source_still_calls_sqm_effective_on_raw_ratios(self):
        source = (HERE / "verdict_bias_diagnostic.py").read_text()
        self.assertIn("astr_sky.sqm_effective(resolved.r, natural=astr_sky.natural_term(flux))", source)

    def test_sqm_effective_differs_by_exactly_the_offset_over_a_grid(self):
        for r in (0.0, 0.4, 1.0, 3.7, 12.0, 80.0):
            for natural in (0.5, 1.0, 1.2):
                on = astr_sky.sqm_effective(r, natural=natural)
                with vc.constants(OFF):
                    off = astr_sky.sqm_effective(r, natural=natural)
                self.assertNotEqual(on, off)
                self.assertAlmostEqual(off - on, astr_sky.SQM_OFFSET_MAG, places=12)


class PinnedScriptTests(unittest.TestCase):
    def test_the_diagnostic_is_unedited(self):
        recorded = json.loads(PREREG.read_text())["inputs"]["ruleSource"]
        self.assertEqual("scripts/verdict_bias_diagnostic.py", recorded["path"])
        digest = hashlib.sha256((ROOT / recorded["path"]).read_bytes()).hexdigest()
        self.assertEqual(recorded["sha256"], digest)


class ResearchNoteTests(unittest.TestCase):
    def test_the_note_exists_and_states_the_rule(self):
        self.assertTrue(NOTE.is_file(), "scripts/calibration_research_note.md is missing")
        text = NOTE.read_text()
        self.assertIn('constants({"CALIBRATION_ENABLED": False})', text)
        base = json.loads(DECISIONS.read_text())["uncalibratedModelCommit"]
        self.assertIn(base, text)
        self.assertIn("verdict_bias_diagnostic.py", text)
        self.assertIn("fit_offsets", text)


if __name__ == "__main__":
    unittest.main()
