#!/usr/bin/env python3
"""Checks scripts/astr_zone.py against test/fixtures/astr_zone_scale.vectors.json.

Run: python3 scripts/test_astr_zone.py
"""

import json
import math
import sys
import unittest
from bisect import bisect_right
from decimal import Decimal
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import astr_zone as az  # noqa: E402

VECTORS = json.loads((Path(__file__).resolve().parent.parent / "test" / "fixtures" / "astr_zone_scale.vectors.json").read_text())


class ZoneScaleTest(unittest.TestCase):
    def test_constants_match_vectors(self):
        c = VECTORS["constants"]
        self.assertEqual(az.NATURAL_UCD_PER_M2, c["natural_ucd_per_m2"])
        self.assertEqual(az.REFERENCE_SQM, c["reference_sqm"])
        self.assertEqual(az.FIRST_EDGE, c["first_edge"])
        self.assertEqual(az.STEP, c["step"])
        self.assertEqual(az.ZONE_COUNT, c["zone_count"])
        self.assertEqual(list(az.EDGES), VECTORS["edges"])

    def test_edges_double(self):
        for lo, hi in zip(az.EDGES, az.EDGES[1:]):
            self.assertAlmostEqual(hi / lo, 2.0, places=12)
        self.assertEqual(len(az.EDGES), az.ZONE_COUNT - 1)

    def test_ratio_to_zone(self):
        for case in VECTORS["ratio_to_zone"]:
            self.assertEqual(az.zone_from_ratio(case["r"]), case["zone"], case)

    def test_zone_is_monotonic(self):
        previous = 1
        r = 0.0
        while r < 100:
            zone = az.zone_from_ratio(r)
            self.assertGreaterEqual(zone, previous)
            previous = zone
            r += 0.01

    def test_infinity_is_top_zone_and_nan_is_rejected(self):
        self.assertEqual(az.zone_from_ratio(math.inf), 9)
        with self.assertRaises(ValueError):
            az.zone_from_ratio(float("nan"))
        with self.assertRaises(ValueError):
            az.sqm_from_ratio(float("nan"))
        with self.assertRaises(ValueError):
            az.zone_from_ratio(True)

    def test_ratio_to_sqm(self):
        t = VECTORS["ratio_to_sqm"]["tolerance"]
        for c in VECTORS["ratio_to_sqm"]["cases"]:
            self.assertAlmostEqual(az.sqm_from_ratio(c["r"]), c["sqm"], delta=t)

    def test_sqm_to_ratio(self):
        t = VECTORS["sqm_to_ratio"]["tolerance"]
        for c in VECTORS["sqm_to_ratio"]["cases"]:
            self.assertAlmostEqual(az.ratio_from_sqm(c["sqm"]), c["r"], delta=t)

    def test_sqm_round_trip(self):
        for r in (0.0, 0.05, 0.32, 3.0, 40.96, 500.0):
            self.assertAlmostEqual(az.ratio_from_sqm(az.sqm_from_ratio(r)), r, delta=1e-9 * max(1.0, r))

    def test_nelm(self):
        t = VECTORS["sqm_to_nelm"]["tolerance"]
        for c in VECTORS["sqm_to_nelm"]["cases"]:
            self.assertAlmostEqual(az.nelm_from_sqm(c["sqm"]), c["nelm"], delta=t)

    def test_artificial_luminance(self):
        t = VECTORS["artificial_ucd"]["tolerance"]
        for c in VECTORS["artificial_ucd"]["cases"]:
            self.assertAlmostEqual(az.artificial_ucd_from_ratio(c["r"]), c["ucd"], delta=t)

    def test_legacy(self):
        t = VECTORS["legacy"]["tolerance"]
        for c in VECTORS["legacy"]["cases"]:
            self.assertEqual(az.legacy_zone_from_radiance(c["radiance"]), c["legacy_zone"], c)
            self.assertAlmostEqual(az.legacy_ratio_from_radiance(c["radiance"]), c["ratio"], delta=t)
            self.assertEqual(az.zone_from_ratio(az.legacy_ratio_from_radiance(c["radiance"])), c["ladder_zone"], c)

    def test_legacy_and_ladder_differ_by_at_most_one_zone(self):
        radiance = 0.2
        while radiance < 400:
            legacy = az.legacy_zone_from_radiance(radiance)
            ladder = az.zone_from_ratio(az.legacy_ratio_from_radiance(radiance))
            self.assertLessEqual(abs(legacy - ladder), 1, radiance)
            radiance *= 1.001


class ZoneScaleSourcesTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        source_path = Path(__file__).resolve().parents[1] / "docs/data/zones/scale-sources.json"
        cls.sources = json.loads(source_path.read_text(encoding="utf-8"))
        cls.atlas = cls.sources["falchi2016"]

    def test_reference_and_published_edges(self):
        natural = self.atlas["naturalBrightness"]
        self.assertEqual(natural["ucdPerM2"], az.NATURAL_UCD_PER_M2)
        self.assertEqual(natural["magPerArcsec2"], az.REFERENCE_SQM)

        rows = self.atlas["classes"]
        self.assertEqual(len(rows), 14)
        for left, right in zip(rows, rows[1:]):
            self.assertEqual(left["upperRatioPrinted"], right["lowerRatioPrinted"])
            self.assertEqual(float(right["lowerRatioPrinted"]), right["lowerRatio"])

        published = [
            Decimal(row["lowerRatioPrinted"])
            for row in rows
            if row["lowerRatio"] is not None and row["lowerRatio"] >= az.FIRST_EDGE
        ]
        self.assertEqual(len(published), az.ZONE_COUNT - 1)
        for actual, edge in zip(az.EDGES, published, strict=True):
            self.assertEqual(Decimal(str(actual)).quantize(edge), edge)

    def test_proposed_profile_splits_only_the_existing_darkest_zone(self):
        proposal = self.sources["tenZoneProposal"]
        edge = proposal["additionalEdge"]
        self.assertEqual(proposal["status"], "pending held-out validation")
        self.assertEqual(edge, self.atlas["classes"][4]["lowerRatio"])
        self.assertEqual(proposal["edges"], [edge, *az.EDGES])
        self.assertEqual(bisect_right(proposal["edges"], math.nextafter(edge, 0.0)) + 1, 1)
        self.assertEqual(bisect_right(proposal["edges"], edge) + 1, 2)
        self.assertEqual(bisect_right(proposal["edges"], az.FIRST_EDGE) + 1, 3)
        self.assertEqual(az.zone_from_ratio(edge), 1)


if __name__ == "__main__":
    unittest.main(verbosity=2)
