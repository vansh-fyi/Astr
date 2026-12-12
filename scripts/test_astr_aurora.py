#!/usr/bin/env python3
"""Check the Python aurora model against the shared vectors."""

import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import astr_aurora as aurora  # noqa: E402

VECTOR_PATH = Path(__file__).resolve().parents[1] / "test/fixtures/astr_aurora.vectors.json"
V = json.loads(VECTOR_PATH.read_text(encoding="utf-8"))
REFERENCE_PATH = VECTOR_PATH.parents[2] / "docs/data/aurora/kp-latitude-reference.json"
REFERENCE = json.loads(REFERENCE_PATH.read_text(encoding="utf-8"))

VIEWING_FIELDS = (
    "sun_altitude_deg", "cloud_fraction", "moon_altitude_deg", "moon_illumination", "zone",
)


def number(value):
    """Decode the JSON-safe spellings of non-finite inputs."""
    return float(value) if isinstance(value, str) else value


def viewing(case):
    return {field: number(case.get(field)) for field in VIEWING_FIELDS}


class AuroraModelTest(unittest.TestCase):
    def test_constants(self):
        table = V["constants"]
        for case in table["cases"]:
            with self.subTest(name=case["name"]):
                self.assertAlmostEqual(
                    getattr(aurora, case["name"].upper()),
                    case["value"],
                    delta=table["tolerance"],
                )

    def test_dipole_latitude(self):
        table = V["dipole_latitude"]
        for case in table["cases"]:
            with self.subTest(name=case["name"]):
                self.assertIn("aacgm_v2_110km", case)
                self.assertAlmostEqual(
                    aurora.dipole_latitude_deg(case["lat"], case["lon"]),
                    case["phi"],
                    delta=table["tolerance"],
                )

    def test_eligibility(self):
        for case in V["eligibility"]["cases"]:
            with self.subTest(name=case["name"]):
                self.assertIs(aurora.eligible(case["lat"], case["lon"]), case["eligible"])

    def test_latitude_level(self):
        for case in V["latitude_level"]["cases"]:
            with self.subTest(latitude=case["phi"]):
                self.assertIs(aurora.eligible_dipole_latitude(case["phi"]), case["eligible"])

    def test_noaa_reference_points(self):
        for case in V["k_need"]["cases"]:
            if "noaa_level" in case:
                with self.subTest(level=case["noaa_level"]):
                    self.assertEqual(aurora.k_need(case["phi"]), case["expected"])

    def test_thresholds_match_reference(self):
        need = REFERENCE["kNeed"]
        noaa = need["noaa"]
        ramp = need["ramp"]
        levels = REFERENCE["levels"]["thresholds"]
        blockers = REFERENCE["blockers"]
        actual = {
            "KP_NEED_MIN_DEG": need["minLatitudeDeg"],
            "KP_NEED_NOAA_MAX_DEG": noaa["maxLatitudeDeg"],
            "KP_NEED_NOAA_INTERCEPT_DEG": noaa["interceptDeg"],
            "KP_NEED_SLOPE_DEG": noaa["degreesPerKp"],
            "KP_NEED_RAMP_ZERO_LAT_DEG": ramp["latitudeAtZeroKpDeg"],
            "KP_NEED_RAMP_DEG_PER_KP": ramp["latitudeDropPerKpDeg"],
            "KP_NEED_RAMP_CAP": ramp["capKp"],
            "KP_NEED_ZERO_DEG": need["zeroLatitudeDeg"],
            "LEVEL_LIKELY_MIN": levels["likely"],
            "LEVEL_POSSIBLE_MIN": levels["possible"],
            "LEVEL_UNLIKELY_MIN": levels["unlikely"],
            "BLOCKER_DAYLIGHT_SUN_ALTITUDE_DEG": blockers["daylightSunAltitudeDeg"],
            "BLOCKER_CLOUD_MAX_FRACTION": blockers["cloudMaxFraction"],
            "BLOCKER_MOON_MIN_ALTITUDE_DEG": blockers["moonMinAltitudeDeg"],
            "BLOCKER_MOON_MIN_ILLUMINATION": blockers["moonMinIlluminatedFraction"],
            "BLOCKER_ZONE_MIN": blockers["zoneMinZone"],
            "KP_BIN_SECONDS": REFERENCE["kp"]["binHours"] * 3600,
        }
        for name, expected in actual.items():
            with self.subTest(constant=name):
                self.assertEqual(getattr(aurora, name, None), expected)

    def test_k_need(self):
        table = V["k_need"]
        for case in table["cases"]:
            with self.subTest(phi=case["phi"]):
                actual = aurora.k_need(number(case["phi"]))
                if case["expected"] is None:
                    self.assertIsNone(actual)
                else:
                    self.assertAlmostEqual(actual, case["expected"], delta=table["tolerance"])
        segment = [aurora.k_need(55 + step / 100) for step in range(1101)]
        self.assertTrue(all(left >= right for left, right in zip(segment, segment[1:])))
        self.assertAlmostEqual(aurora.k_need(55.000001), 6, delta=table["tolerance"])

    def test_chance_level(self):
        for case in V["chance_level"]["cases"]:
            with self.subTest(kp=case["kp"], phi=case["phi"]):
                self.assertEqual(
                    aurora.chance_level(number(case["kp"]), number(case["phi"])),
                    case["expected"],
                )

    def test_blocker(self):
        for case in V["blocker"]["cases"]:
            with self.subTest(name=case["name"]):
                self.assertEqual(aurora.blocker(**viewing(case)), case["expected"])

    def test_assessment(self):
        table = V["assessment"]
        for case in table["cases"]:
            with self.subTest(name=case["name"]):
                latitude = number(case["lat"])
                longitude = number(case["lon"])
                if "eligible" in case:
                    self.assertIs(aurora.eligible(latitude, longitude), case["eligible"])
                assessment = aurora.assess(number(case["kp"]), latitude, longitude, **viewing(case))
                expected = case["expected"]
                if expected is None:
                    self.assertIsNone(assessment)
                else:
                    self.assertEqual(assessment["level"], expected["level"])
                    self.assertEqual(assessment["blocker"], expected["blocker"])
                    for field in ("k_need", "dipole_latitude"):
                        self.assertAlmostEqual(assessment[field], expected[field], delta=table["tolerance"])

    def test_kp_bin(self):
        for case in V["kp_bin"]["cases"]:
            with self.subTest(name=case["name"]):
                self.assertEqual(aurora.kp_bin_start_epoch(case["epoch"]), case["expected"])

    def test_kp_display(self):
        for case in V["kp_display"]["cases"]:
            with self.subTest(kp=case["kp"]):
                self.assertEqual(aurora.kp_display(case["kp"]), case["expected"])


if __name__ == "__main__":
    unittest.main()
