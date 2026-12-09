import math
from pathlib import Path
import tempfile
import unittest

import h3
import numpy as np
import rasterio
from rasterio.transform import from_origin
from unittest.mock import patch

from calibrate_zones import (
    CalibrationError, EVIDENCE, build_profiles, exclusion, json_file, metrics, predicted_sqm,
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

    def test_profile_stage_checks_preregistration_before_hashing_the_raster(self):
        with patch("calibrate_zones.require_committed_prereg", side_effect=CalibrationError("guard refused")):
            with patch("calibrate_zones.verify_prereg_inputs") as verify:
                with self.assertRaisesRegex(CalibrationError, "guard refused"):
                    build_profiles()
                verify.assert_not_called()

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


class CandidateTest(unittest.TestCase):
    def test_geodesic_profiles_preserve_pixel_integral_and_hash(self):
        from zone_profiles import collect_profiles, geodesic_km, radial_profile

        self.assertAlmostEqual(float(geodesic_km(60, 0, 60, 1.8)), 100.07, delta=0.2)
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch)
            path = root / "radiance.tif"
            values = np.zeros((40, 40), dtype=np.float32)
            values[20, 29] = 10
            with rasterio.open(
                path, "w", driver="GTiff", width=40, height=40, count=1,
                dtype="float32", crs="EPSG:4326", transform=from_origin(-2, 62, 0.1, 0.1),
            ) as raster:
                raster.write(values, 1)
            edges = np.asarray([0, 20, 60, 95])
            shape = {"L_km": 100, "d0_km": 1, "beta": 2}
            with rasterio.open(path) as raster:
                total, weighted, area, covered = radial_profile(raster, 60, 0, edges, shape)
            self.assertTrue(covered)
            self.assertEqual(total[0], 0)
            self.assertGreater(total[1], 0)
            self.assertEqual(total[2], 0)
            self.assertLess(weighted[1], total[1])
            self.assertTrue(np.all(area > 0))
            cell = h3.latlng_to_cell(60, 0, 8)
            first = collect_profiles(path, [cell], edges, shape, root / "first.npz")
            second = collect_profiles(path, [cell], edges, shape, root / "second.npz")
            self.assertEqual(first, second)
            with np.load(root / "first.npz") as proof:
                self.assertEqual(proof["cells"].tolist(), [cell])

    def test_known_amplitude_and_independent_regions(self):
        from zone_validation import evaluate_station, fit_amplitude, paired_summary, region_folds

        stations = []
        profiles = {}
        for i in range(6):
            cell = str(i)
            signal = i + 1
            profiles[cell] = {"weighted": np.asarray([signal]), "upperEdges": np.asarray([80])}
            observation = predicted_sqm(1.1, 0.7 * signal)
            stations.append({"h3": cell, "cluster": cell, "region": str(i % 3), "centre": 0.7 * signal,
                             "legacy": {"radiance": 0.0}, "perDay": {"day": [
                                 {"naturalLuminance": 1.1, "sqm": observation}
                             ]}})
        model = {"k": {"initial": 0.1, "bounds": [0, 10]}, "loss": "soft_l1", "fScaleMag": 0.3}
        for _, training, test in region_folds(stations, ["0", "1", "2"]):
            amplitude = fit_amplitude(training, profiles, 80, model)
            self.assertAlmostEqual(amplitude, 0.7, places=6)
            for station in test:
                prediction = amplitude * (int(station["h3"]) + 1)
                self.assertAlmostEqual(evaluate_station(station, prediction)[0][0], 0, places=6)
        paired = paired_summary([(station, station["centre"]) for station in stations], 1)
        self.assertEqual(paired["candidate"]["n"], paired["legacy"]["n"])
        self.assertEqual(len(paired["stations"]), 6)
        stations[0]["cluster"] = stations[1]["cluster"]
        with self.assertRaises(CalibrationError):
            list(region_folds(stations, ["0", "1", "2"]))

    def test_adoption_and_dark_edge_gates(self):
        from zone_validation import adoption_decision, dark_edge_stats, scale_decision

        config = {"ratio": 0.08, "observedWindow": {"lowerSignedRatio": -0.25, "upperSignedRatio": 0.32},
                  "minGroupsPerSide": 20, "minRegions": 3, "minGroupsPerSidePerRegion": 5,
                  "minSensitivity": 0.7, "minSpecificity": 0.7, "minLowerBound": 0.6}
        entries = [
            ({"cluster": str(index), "region": str(index % 3), "centre": 0.2 if index % 2 else 0.01,
              "darkCategory": "above" if index % 2 else "below"}, 0.2 if index % 2 else 0.01)
            for index in range(54)
        ]
        sensitivity = {"referenceSensitivity": {"year": {"status": "supported"}}, "naturalSensitivity": {}}
        passing = dark_edge_stats(entries, config, 1)
        self.assertFalse(passing["failedConditions"])
        self.assertEqual(scale_decision(True, passing, sensitivity, "test")["profile"], "astr-ten")
        for failed in (dark_edge_stats(entries[:1], config, 1),
                       dark_edge_stats([(station, 0) for station, _ in entries], config, 1)):
            self.assertTrue(failed["failedConditions"])
            self.assertEqual(scale_decision(True, failed, sensitivity, "test")["profile"], "astr-nine")
        summary = {"candidate": {"bias": 0, "rmse": 0.25}, "legacy": {"rmse": 0.7}}
        plan = {"targets": {"absBias": 0.1, "rmse": 0.3}, "margin": {"minMag": 0.05, "minFraction": 0.1}}
        self.assertFalse(adoption_decision(summary, sensitivity, plan)[0])
        summary["candidate"]["rmse"] = 0.35
        self.assertIn("held-out RMSE", adoption_decision(summary, sensitivity, plan)[0])


if __name__ == "__main__":
    unittest.main()
