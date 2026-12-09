import gzip
import json
import math
from pathlib import Path
import shutil
import sys
import tempfile
import unittest

import h3
import numpy as np
import rasterio
from rasterio.transform import from_origin
from unittest.mock import patch

import calibrate_zones
from calibrate_zones import (
    CalibrationError, EVIDENCE, build_profiles, exclusion, json_file, metrics, predicted_sqm,
    prepare_raster, reference_luminance, region, request_candidate, treat, validate_prereg,
)
from zone_ground.natural_sky import (
    AIRGLOW_SLOPE_MAG_PER_SFU, F107_REFERENCE, NATURAL_SQM_BASE, natural_sqm, r_measured,
)
import zone_profiles
from zone_release_format import sha256_file

SHA_2024 = "3ca90702b5fef27c7ece4e64c72537a08cebb251e31402157fa65d51bdf84971"
SHA_2025 = "55cdc85dab51a26b2806071c2efee49314d1d8bb235581df2b0a03574c95e3ab"


def write_raster(path, values, transform=None, dtype="float32", nodata=None):
    height, width = values.shape
    with rasterio.open(
        path, "w", driver="GTiff", width=width, height=height, count=1, dtype=dtype,
        crs="EPSG:4326", transform=transform or from_origin(-180, 75, 360 / width, 360 / width), nodata=nodata,
    ) as raster:
        raster.write(values.astype(dtype), 1)


def synthetic_source(root, name="synthetic.tif.gz", year=2025):
    """A gzipped GeoTIFF registered under its own hash, with tiled output under root."""
    plain = root / "plain.tif"
    values = np.arange(24 * 48, dtype=np.float32).reshape(24, 48) / 7
    write_raster(plain, values)
    gz = root / name
    with plain.open("rb") as source, gzip.GzipFile(gz, "wb", mtime=0) as target:
        shutil.copyfileobj(source, target)
    sha = sha256_file(gz)
    entry = {"name": name, "bytes": gz.stat().st_size, "year": year, "gz": str(gz),
             "tiled": str(root / "vnl" / f"vnl-{year}.tif")}
    return sha, entry


class VnlSourceTest(unittest.TestCase):
    def test_registry_selects_both_vintages_by_hash(self):
        old, new = zone_profiles.vnl_source(SHA_2024), zone_profiles.vnl_source(SHA_2025)
        self.assertEqual((old["year"], old["bytes"]), (2024, 328_397_352))
        self.assertEqual(old["gz"], zone_profiles.VNL)
        self.assertEqual(old["tiled"], zone_profiles.ROOT / "data/zones/vnl/vnl-2024.tif")
        self.assertEqual((new["year"], new["bytes"]), (2025, 340_942_192))
        self.assertEqual(new["name"], "VNL_npp_2025_global_vcmslcfg_v2_c202604011200.average_masked.dat.tif.gz")
        self.assertEqual(new["tiled"], zone_profiles.ROOT / "data/zones/vnl/vnl-2025.tif")
        self.assertEqual(set(new), {"sha256", "name", "bytes", "year", "gz", "tiled"})
        with self.assertRaisesRegex(ValueError, "Unregistered"):
            zone_profiles.vnl_source("0" * 64)

    def test_verify_source_checks_size_before_hash(self):
        with tempfile.TemporaryDirectory() as scratch:
            path = Path(scratch) / "input.gz"
            path.write_bytes(b"abc")
            record = {"sha256": sha256_file(path), "name": "input.gz", "bytes": 3, "gz": path}
            self.assertIs(zone_profiles.verify_source(record), record)
            with patch("zone_profiles.sha256_file") as digest:
                with self.assertRaisesRegex(ValueError, "bytes"):
                    zone_profiles.verify_source({**record, "bytes": 4})
                digest.assert_not_called()
            with self.assertRaisesRegex(ValueError, "SHA-256"):
                zone_profiles.verify_source({**record, "sha256": "0" * 64})


class PrepareRasterTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        self.sha, entry = synthetic_source(self.root)
        self.tiled = Path(entry["tiled"])
        for patcher in (patch.dict("zone_profiles.VNL_SOURCES", {self.sha: entry}, clear=True),
                        patch("zone_profiles.TILING_FREE_BYTES", 0)):
            patcher.start()
            self.addCleanup(patcher.stop)

    def run_stage(self, *extra):
        with patch.object(sys, "argv", ["calibrate_zones.py", "prepare-raster", "--source-sha256", self.sha, *extra]):
            calibrate_zones.main()

    def test_stage_reads_no_ground_data_and_needs_no_preregistration(self):
        with patch("calibrate_zones.require_committed_prereg") as guard, patch("calibrate_zones.read_csv") as read:
            proof = prepare_raster(self.sha)
            guard.assert_not_called()
            read.assert_not_called()
        self.assertEqual(proof, {"sourceSha256": self.sha, "derivedSha256": sha256_file(self.tiled)})
        with rasterio.open(self.tiled) as raster:
            self.assertTrue(raster.profile["tiled"])
            self.assertEqual(raster.read(1)[3, 5], np.float32((3 * 48 + 5) / 7))

    def test_unregistered_hash_fails_closed(self):
        with self.assertRaises(SystemExit) as stop:
            with patch.object(sys, "argv", ["calibrate_zones.py", "prepare-raster", "--source-sha256", "0" * 64]):
                calibrate_zones.main()
        self.assertEqual(stop.exception.code, 3)
        self.assertFalse(self.tiled.exists())

    def test_determinism_converts_twice_and_records_the_check(self):
        with patch("zone_profiles.tile_raster", wraps=zone_profiles.tile_raster) as convert:
            self.run_stage("--determinism")
            self.assertEqual(convert.call_count, 2)
        receipt = json.loads(self.tiled.with_suffix(".json").read_text())
        derived = sha256_file(self.tiled)
        self.assertEqual(receipt, {"sourceSha256": self.sha, "derivedSha256": derived,
                                   "determinismCheck": {"rerunSha256": derived, "identical": True}})
        self.assertEqual(sorted(path.name for path in self.tiled.parent.iterdir()), ["vnl-2025.json", "vnl-2025.tif"])

    def test_determinism_difference_exits_non_zero(self):
        prepare_raster(self.sha)
        derived = sha256_file(self.tiled)

        def different(source, temporary):
            temporary.write_bytes(b"not the same raster")
            return sha256_file(temporary)

        with patch("zone_profiles.tile_raster", side_effect=different):
            with self.assertRaises(SystemExit) as stop:
                self.run_stage("--determinism")
        self.assertEqual(stop.exception.code, 3)
        check = json.loads(self.tiled.with_suffix(".json").read_text())["determinismCheck"]
        self.assertFalse(check["identical"])
        self.assertNotEqual(check["rerunSha256"], derived)
        self.assertFalse(self.tiled.with_suffix(".rerun.tif").exists())
        self.assertEqual(sha256_file(self.tiled), derived)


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


class InputAuditTest(unittest.TestCase):
    """Task 2 (14-21): grid identity, pixel census and receipt matching for the VNL input audit."""

    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)

    def raster(self, name, values, **options):
        path = self.root / name
        write_raster(path, values, **options)
        return path

    def test_identical_grids_and_named_differences(self):
        from calibrate_zones import grid_differences, grid_identity

        values = np.ones((24, 48), dtype=np.float32)
        same = [self.raster(name, values) for name in ("a.tif", "b.tif")]
        moved = self.raster("moved.tif", values, transform=from_origin(-179.5, 75, 7.5, 7.5))
        wider = self.raster("wider.tif", np.ones((24, 49), dtype=np.float32), transform=from_origin(-180, 75, 7.5, 7.5))
        doubled = self.raster("doubled.tif", values, dtype="float64")
        grids = {}
        for path in (*same, moved, wider, doubled):
            with rasterio.open(path) as raster:
                grids[path.name] = grid_identity(raster)
        self.assertEqual(grid_differences([grids["a.tif"], grids["moved.tif"]]), ["transform.c"])
        self.assertEqual(grid_differences([grids["a.tif"], grids["b.tif"]]), [])
        self.assertEqual(grids["a.tif"]["coarseRows"], 2)
        self.assertEqual(grids["a.tif"]["coarseCols"], 4)
        self.assertTrue(grids["a.tif"]["periodicLongitude"])
        self.assertEqual(grids["a.tif"]["crsEpsg"], 4326)
        self.assertIn("width", grid_differences([grids["a.tif"], grids["wider.tif"]]))
        self.assertEqual(grid_differences([grids["a.tif"], grids["doubled.tif"]]), ["dtype"])

    def test_pixel_census_counts_and_totals_are_exact(self):
        from calibrate_zones import pixel_census

        values = np.full((24, 48), 0.5, dtype=np.float32)
        values[0, :3] = np.nan
        values[1, 0] = np.inf
        values[2, :4] = -1.25
        values[3, :5] = 0
        values[23, 47] = 1024
        path = self.raster("census.tif", values)
        with rasterio.open(path) as raster:
            census = pixel_census(raster, strip_rows=5)
        positive = 24 * 48 - 4 - 4 - 5
        self.assertEqual(census, {
            "nonFinite": 4, "negative": 4, "zero": 5, "positive": positive,
            "sumPositive": 0.5 * (positive - 1) + 1024.0, "maxPositive": 1024.0,
        })

    def test_only_matching_registered_receipts_are_audited(self):
        from calibrate_zones import input_audit

        entries = {}
        for year in (2024, 2025):
            folder = self.root / str(year)
            folder.mkdir()
            sha, entry = synthetic_source(folder, name=f"synthetic-{year}.tif.gz", year=year)
            entries[sha] = entry
        missing_sha, missing = synthetic_source(self.root / "2025", name="never-tiled.tif.gz", year=2026)
        entries[missing_sha] = missing
        output = self.root / "audit.json"
        with patch.dict("zone_profiles.VNL_SOURCES", entries, clear=True), \
                patch("zone_profiles.TILING_FREE_BYTES", 0), \
                patch("calibrate_zones.read_csv") as read, \
                patch("calibrate_zones.require_committed_prereg") as guard:
            for sha, entry in entries.items():
                if entry["year"] != 2026:
                    prepare_raster(sha)
            audit = input_audit(output)
            self.assertEqual(sorted(audit), ["createdOn", "gridDifferences", "gridIdentical", "method", "skipped",
                                             "sources", "statement"])
            read.assert_not_called()
            guard.assert_not_called()
            self.assertEqual([source["year"] for source in audit["sources"]], [2024, 2025])
            self.assertEqual(audit["skipped"], [{"year": 2026, "name": "never-tiled.tif.gz",
                                                 "reason": "tiled raster or receipt absent"}])
            self.assertIs(audit["gridIdentical"], True)
            self.assertEqual(audit["gridDifferences"], [])
            self.assertEqual(json.loads(output.read_text()), audit)
            first = audit["sources"][0]
            self.assertEqual(set(first), {"year", "name", "bytes", "gzSha256", "derivedSha256", "determinismCheck",
                                          "grid", "nonFinite", "negative", "zero", "positive", "sumPositive",
                                          "maxPositive"})
            tiled = Path(next(e["tiled"] for e in entries.values() if e["year"] == 2025))
            receipt = tiled.with_suffix(".json")
            receipt.write_text(json.dumps({**json.loads(receipt.read_text()), "derivedSha256": "0" * 64}))
            with self.assertRaisesRegex(CalibrationError, "receipt"):
                input_audit(output)


if __name__ == "__main__":
    unittest.main()
