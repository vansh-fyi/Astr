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
from natural_inputs import batch_groups, galactic_latitude, hourly_values, parse_flux, zenith_radec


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


class NaturalInputsTest(unittest.TestCase):
    def test_galactic_latitude_uses_the_published_j2000_pole(self):
        self.assertAlmostEqual(galactic_latitude(192.85948, 27.12825), 90, places=4)
        self.assertAlmostEqual(galactic_latitude(266.405, -28.936), 0, places=2)

    def test_zenith_ra_matches_local_sidereal_time(self):
        instant = datetime.fromisoformat("2000-01-01T12:00:00Z")
        self.assertEqual(zenith_radec(instant, 30, 0), (280.46061837, 30))
        self.assertAlmostEqual(zenith_radec(instant, -15, 100)[0], 20.46061837)

    def test_groups_are_capped_and_missing_aod_keeps_its_meaning(self):
        self.assertEqual(batch_groups([("2024-01-01", 1, 1), ("2024-01-02", 1, 1)], 1),
                         [("2024-01-01", [(1, 1)])])
        self.assertEqual(hourly_values({"utc_offset_seconds": 0, "hourly": {
            "time": ["2024-01-01T00:00", "2024-01-01T01:00"],
            "aerosol_optical_depth": [None, .04],
        }}, "2024-01-01"), {"2024-01-01T01:00": .04})

    def test_solar_flux_uses_nearest_observed_not_adjusted_value(self):
        flux = parse_flux("20240101 170000 0 0 100 95 90\n20240101 200000 0 0 105 98 90")
        self.assertEqual(flux, {"2024-01-01": 105})

    def test_checked_in_join_has_blank_missing_values_and_monotone_cutoffs(self):
        import csv

        with (PROOF / "ground-inputs.csv").open(newline="") as input_file:
            records = list(csv.DictReader(input_file))
        natural = json.loads((PROOF / "natural-inputs.json").read_text())
        self.assertEqual(len(records), natural["rows"])
        self.assertTrue(all(not row["aod550"] for row in records if row["aodSource"] == "missing"))
        counts = [item["count"] for item in natural["cutoffs"]["thresholds"]]
        self.assertEqual(counts, sorted(counts))


if __name__ == "__main__":
    unittest.main(verbosity=2)
