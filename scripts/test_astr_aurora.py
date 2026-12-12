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


if __name__ == "__main__":
    unittest.main()
