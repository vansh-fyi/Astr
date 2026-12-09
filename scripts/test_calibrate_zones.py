import math
import unittest
from unittest.mock import patch

from calibrate_zones import (
    CalibrationError, EVIDENCE, exclusion, json_file, metrics, predicted_sqm,
    reference_luminance, region, request_candidate, treat, validate_prereg,
)
from zone_ground.natural_sky import (
    AIRGLOW_SLOPE_MAG_PER_SFU, F107_REFERENCE, NATURAL_SQM_BASE, natural_sqm, r_measured,
)


class CalibrationTest(unittest.TestCase):
    def setUp(self):
        self.row = {
            "insideVnlCoverage": "True", "readingId": "sample", "source": "test",
            "instrument": "SQM", "utc": "2024-10-01T00:00:00Z", "h3": "cell",
            "sqm": str(NATURAL_SQM_BASE),
        }
        self.inputs = {"f107": str(F107_REFERENCE), "galacticB": "50", "aod550": "0.05"}

    def test_solar_response_and_ratio(self):
        self.assertEqual(natural_sqm(F107_REFERENCE), NATURAL_SQM_BASE)
        self.assertAlmostEqual(natural_sqm(F107_REFERENCE + 100), NATURAL_SQM_BASE - 100 * AIRGLOW_SLOPE_MAG_PER_SFU)
        self.assertEqual(r_measured(22, 22), 0)
        self.assertAlmostEqual(r_measured(22 - 0.753, 22), 1, delta=0.001)
        self.assertEqual(r_measured(23, 22), 0)

    def test_signed_luminance_stays_signed_and_reconstructs_observation(self):
        for sqm in (21.0, 22.0):
            row = treat({**self.row, "sqm": str(sqm)}, self.inputs, 0.05)
            self.assertAlmostEqual(row["signedRatio"], reference_luminance(sqm) - row["naturalLuminance"])
            self.assertAlmostEqual(predicted_sqm(row["naturalLuminance"], row["signedRatio"]), sqm)
            self.assertEqual(row["rMeas"], max(0, row["signedRatio"]))

    def test_ordered_exclusion(self):
        self.assertEqual(exclusion(self.row, self.inputs, 0.05), "")
        self.assertEqual(exclusion(self.row, {**self.inputs, "aod550": ""}, 0.05), "haze-missing")
        high_aod = {**self.inputs, "aod550": "0.10"}
        self.assertEqual(exclusion(self.row, high_aod, 0.05), "haze")
        self.assertEqual(exclusion(self.row, high_aod, None), "")
        low_galactic = {**high_aod, "galacticB": "3"}
        self.assertEqual(exclusion(self.row, low_galactic, 0.05), "galactic")
        self.assertEqual(exclusion({**self.row, "insideVnlCoverage": "False"}, low_galactic, 0.05), "outside-coverage")

    def test_regions_and_station_weighted_metrics(self):
        regions = json_file(EVIDENCE / "regions.json")
        self.assertEqual(region(51, -0.1, regions), "europe")
        self.assertEqual(region(0, 30, regions), "africa-and-middle-east")
        summary = metrics([(1, 1, 1, 1, 2), (-2, 2, 4, 3, 5)])
        self.assertEqual(summary["bias"], -0.5)
        self.assertEqual(summary["mae"], 1.5)
        self.assertAlmostEqual(summary["rmse"], math.sqrt(2.5))
        self.assertEqual(summary["withinOne"], 0.5)
        self.assertEqual(sum(map(sum, summary["confusion"])), 2)

    def test_candidate_checks_preregistration_first(self):
        with patch("calibrate_zones.require_committed_prereg", side_effect=CalibrationError("guard refused")) as guard:
            with patch("calibrate_zones.read_csv") as read:
                with self.assertRaisesRegex(CalibrationError, "guard refused"):
                    request_candidate()
                read.assert_not_called()
            guard.assert_called_once_with()

    def test_preregistration_validation(self):
        document = {
            "version": 1, "inputs": {}, "referenceAtmosphere": {}, "window": {}, "strata": {},
            "targets": {"measuredScatter": 0.2, "rmse": 0.3, "absBias": 0.1},
            "margin": {}, "adoptionRule": {},
            "cv": {"scheme": "leave-one-region-out", "groupResolution": 4},
            "model": {"freeParameters": ["k"], "response": "uncensored-observed-total-magnitude"},
            "profiles": {}, "variants": {}, "finalFit": {}, "failureTags": {}, "reporting": [],
            "darkEdge": {"ratio": 0.08, "minGroupsPerSide": 20, "minRegions": 3,
                         "minGroupsPerSidePerRegion": 5, "minSensitivity": 0.70,
                         "minSpecificity": 0.70, "minLowerBound": 0.60},
            "comparatorProtocol": {"layers": [{"id": "mock"}], "fittingUse": "prohibited"},
        }
        validate_prereg(document)
        with self.assertRaises(CalibrationError):
            validate_prereg({**document, "candidateResults": {"rmse": 0.15}})
        with self.assertRaises(CalibrationError):
            validate_prereg({**document, "targets": {**document["targets"], "rmse": 0.01}})
        with self.assertRaises(CalibrationError):
            validate_prereg({key: value for key, value in document.items() if key != "darkEdge"})


if __name__ == "__main__":
    unittest.main()
