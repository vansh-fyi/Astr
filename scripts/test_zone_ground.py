#!/usr/bin/env python3
"""Ground data snapshot checks. Run: python3 scripts/test_zone_ground.py."""

from datetime import datetime
import json
from pathlib import Path
import shutil
import sys
from tempfile import TemporaryDirectory
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent / "zone_ground"))
from acquire import acquire
from freeze import PROOF, filter_observations, verify_snapshot
from sun_moon import altitudes


class GroundSnapshotTest(unittest.TestCase):
    def setUp(self):
        self.reading = {
            "ID": "example", "Latitude": "51.4779", "Longitude": "-0.0015",
            "UTDate": "2024-01-02", "UTTime": "23:30", "SQMReading": "20.4",
            "LimitingMag": "5.4", "CloudCover": "clear",
        }

    def test_altitudes_agree_with_horizons(self):
        fixture = PROOF.parents[2] / "test/fixtures/zone_ground/sun_moon_reference.json"
        reference = json.loads(fixture.read_text())
        self.assertGreaterEqual(len(reference["cases"]), 10)
        for case in reference["cases"]:
            sun, moon = altitudes(datetime.fromisoformat(case["utc"]), case["lat"], case["lon"])
            with self.subTest(case=case["utc"]):
                self.assertAlmostEqual(sun, case["sun"], delta=reference["toleranceDeg"])
                self.assertAlmostEqual(moon, case["moon"], delta=reference["toleranceDeg"])

    def test_filter_order_and_coverage_flag(self):
        cases = (
            ("plausibleSqm", {"SQMReading": "25"}, (-30, -2)),
            ("timeWindow", {"UTDate": "2022-01-02"}, (-30, -2)),
            ("sun", {"CloudCover": "cloudy"}, (-18.4, -2)),
            ("moon", {}, (-30, -.5)),
            ("clouds", {"CloudCover": "1/4 of sky"}, (-30, -2)),
            ("coordinates", {"Latitude": "0", "Longitude": "0"}, (-30, -2)),
        )
        for reason, updates, pair in cases:
            with self.subTest(reason=reason):
                result, failures = filter_observations([(2024, {**self.reading, **updates})], lambda *_: pair)
                self.assertEqual(result, [])
                self.assertEqual(dict(failures), {reason: 1})
        kept, _ = filter_observations([(2024, {**self.reading, "Latitude": "77"})], lambda *_: (-30, -2))
        self.assertEqual(len(kept), 1)
        self.assertFalse(kept[0][-1])

    def test_deduplicates_exact_rows_and_rejects_conflicting_identifier(self):
        matching = (2024, self.reading)
        kept, failures = filter_observations([matching, matching], lambda *_: (-30, -2))
        self.assertEqual(len(kept), 1)
        self.assertEqual(failures["duplicates"], 1)
        another = (2024, {**self.reading, "SQMReading": "20.5"})
        with self.assertRaisesRegex(ValueError, "Conflicting"):
            filter_observations([matching, another], lambda *_: (-30, -2))

    def test_source_without_verified_licence_cannot_be_acquired(self):
        with self.assertRaisesRegex(ValueError, "No verified licence"):
            acquire("unlicensed")

    def test_snapshot_header_ids_hashes_and_change_detection(self):
        snapshot = json.loads((PROOF / "ground-snapshot.json").read_text())
        counts = [step["countAfter"] for step in snapshot["filters"]]
        self.assertEqual(counts, sorted(counts, reverse=True))
        self.assertEqual(verify_snapshot(), counts[-1])
        with TemporaryDirectory() as scratch:
            proof = Path(scratch)
            for name in ("ground-readings.csv", "ground-snapshot.json"):
                shutil.copyfile(PROOF / name, proof / name)
            with (proof / "ground-readings.csv").open("ab") as output:
                output.write(b"x")
            with self.assertRaisesRegex(ValueError, "SHA-256 mismatch"):
                verify_snapshot(proof)


if __name__ == "__main__":
    unittest.main(verbosity=2)
