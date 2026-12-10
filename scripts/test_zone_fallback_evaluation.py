"""Tests for the version 3 fallback evaluation (zone_fallback_evaluation.py, plan 14-25).

Owner decision 2026-12-10 ("Drop the 2024 map entirely"): nothing here opens the 2024 raster. Every test
uses synthetic step tables, synthetic inputs under patched hashes, and tiny synthetic rasters.
"""

import dataclasses
from hashlib import sha256
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock

import h3
import numpy as np
import rasterio
from rasterio.transform import from_origin

import zone_fallback_evaluation as zfe
import zone_legacy_centre
from calibrate_zones import CalibrationError
from zone_legacy_recipe import NEAR_RECIPE_ID, RECIPE_ID, Recipe
from zone_release_format import load_profile

PARAMETERS = {"fraction": 0.06, "L_km": 20, "d0_km": 10, "beta": 2.5, "rmaxKm": 80}
REASON = "not run: owner removed the 2024 input on 2026-12-10"
MEASURED = ("F0", "F2", "F3", "F4", "F6", "F7", "F8")


def fake_metrics(stations, ratios):
    """Deterministic stand-in for zone_validation scoring on synthetic stations."""
    values = [ratios[s["h3"]] for s in stations]
    mean = float(np.mean(values)) if values else 0.0
    return {"n": len(stations), "nGroups": len(stations), "bias": mean, "mae": abs(mean), "rmse": abs(mean),
            "exact": 0.5, "withinOne": 0.5}, None


def synthetic_stations():
    return [
        {"h3": "a", "region": "r1", "band": "1-3", "source": "s", "centre": 0.5},
        {"h3": "b", "region": "r1", "band": "4-6", "source": "s", "centre": 2.0},
        {"h3": "c", "region": "r2", "band": "7-9", "source": "s", "centre": 4.0},
    ]


def synthetic_steps():
    """Station a changes label and sparse status only between F4 and F6 (the near-field step)."""
    steps = {}
    for step in MEASURED:
        near = step in ("F6", "F7", "F8")
        steps[step] = {"a": 3.0 if near else 0.2, "b": 1.0, "c": 5.0}
    return steps


def write_raster(path, data, left=-2.0, top=2.0, pixel=1 / 120):
    with rasterio.open(path, "w", driver="GTiff", width=data.shape[1], height=data.shape[0], count=1,
                       dtype=data.dtype, transform=from_origin(left, top, pixel, pixel), crs="EPSG:4326") as raster:
        raster.write(data, 1)


def digest(path):
    return sha256(Path(path).read_bytes()).hexdigest()


class StepTableTest(unittest.TestCase):
    def test_v3_lists_f0_to_f8_with_f1_and_f5_not_run(self):
        self.assertEqual([row["step"] for row in zfe.STEPS_V3], [f"F{i}" for i in range(9)])
        self.assertEqual([row["name"] for row in zfe.STEPS_V3],
                         ["shipped", "implementation", "centreSampling", "numerics", "footprint", "inputYear",
                          "nearField", "quantization", "sparseOmission"])
        not_run = [row for row in zfe.STEPS_V3 if row.get("status") == "notRun"]
        self.assertEqual([row["step"] for row in not_run], ["F1", "F5"])
        self.assertTrue(all(row["reason"] == REASON for row in not_run))
        self.assertEqual(zfe.NOT_RUN_REASON, REASON)
        self.assertEqual(zfe.QUANTIZED_FROM, 7)
        self.assertEqual(zfe.STEPS_V3[-1]["step"], "F8")

    def test_no_centre_pixel_or_footprint_mode_remains(self):
        for name in ("MODES", "STEPS", "STEPS_V2", "preflight_comparison", "centre_pixel_comparison",
                     "PREFLIGHT_COMMIT", "TILED", "VNL"):
            self.assertFalse(hasattr(zfe, name), name)


class DecompositionTest(unittest.TestCase):
    def setUp(self):
        self.stations = synthetic_stations()
        self.adoption = self.stations[:2]
        self.steps = synthetic_steps()
        self.labels, self.sparse = zfe.status(self.steps, np.float32(0.32))
        patcher = mock.patch.object(zfe, "metric_block", side_effect=fake_metrics)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.rows = {row["step"]: row for row in
                     zfe.decomposition(self.stations, self.adoption, self.steps, self.labels, self.sparse)}

    def test_status_covers_measured_steps_only(self):
        self.assertEqual(sorted(self.labels), list(MEASURED))
        self.assertEqual(sorted(self.sparse), list(MEASURED))

    def test_not_run_rows_carry_reason_and_no_metrics(self):
        self.assertEqual(list(self.rows), [f"F{i}" for i in range(9)])
        for step in ("F1", "F5"):
            row = self.rows[step]
            self.assertEqual(row["status"], "notRun")
            self.assertEqual(row["reason"], REASON)
            self.assertNotIn("heldOut130", row)
            self.assertFalse(any(key.startswith(("labelsChanged", "sparseChanged", "maxAbs")) for key in row))

    def test_previous_reference_is_nearest_earlier_measured_step(self):
        self.assertEqual(self.rows["F2"]["previous"], "F0")
        self.assertEqual(self.rows["F6"]["previous"], "F4")
        self.assertEqual(self.rows["F3"]["previous"], "F2")
        self.assertNotIn("previous", self.rows["F0"])
        self.assertEqual(self.rows["F2"]["changeFromShippedIncludes"], ["implementation", "inputYear", "centreSampling"])
        self.assertEqual(self.rows["F6"]["labelsChangedFromPrevious167"], 1)
        self.assertEqual(self.rows["F6"]["sparseChangedFromPrevious167"], 1)
        self.assertEqual(self.rows["F4"]["labelsChangedFromPrevious167"], 0)
        self.assertIn("heldOut130", self.rows["F6"])

    def test_near_field_change_is_attributed_to_near_field_not_input_year(self):
        changed = zfe.changed_stations(self.stations, self.steps, self.labels, self.sparse, {"a", "b"})
        self.assertEqual([c["h3"] for c in changed], ["a"])
        self.assertEqual(changed[0]["labelChangedAt"], ["nearField"])
        self.assertEqual(changed[0]["sparseChangedAt"], ["nearField"])
        self.assertNotIn("inputYear", changed[0]["labelByStep"])
        self.assertEqual(sorted(changed[0]["labelByStep"]), list(MEASURED))


class InputCheckTest(unittest.TestCase):
    """verify_inputs raises CalibrationError naming the item for each mismatch."""

    COMMIT = "9" * 40

    def build(self, mutate=None):
        directory = Path(self.enterContext(tempfile.TemporaryDirectory()))
        gz = directory / "vnl-2025.tif.gz"
        gz.write_bytes(b"synthetic gz input")
        tiled = directory / "vnl-2025.tif"
        tiled.write_bytes(b"synthetic tiled raster")
        gz_sha, tiled_sha = digest(gz), digest(tiled)
        profile = load_profile("astr-zone-legacy-ladder-1")
        state = {
            "report": {
                "preregistrationCommit": self.COMMIT, "preregistrationVersion": 2,
                "inputHashes": {"vnlGzipSha256": gz_sha}, "derivedRasterSha256": tiled_sha,
                "adoption": {"adopted": False, "chain": "legacy-ladder", "modelVersion": "astr-zone-legacy-ladder-1",
                             "parameters": PARAMETERS, "recipe": NEAR_RECIPE_ID},
                "scaleDecision": {"edges": profile["edges"], "implicitUpperBound": profile["implicitUpperBound"]},
                "previousVintage": {"heldOutStationsIdentical": {"130": True, "167": True}},
            },
            "prereg": {"version": 2, "inputs": {"vnlGzipSha256": gz_sha, "vnlDerivedSha256": tiled_sha},
                       "fallbackRecipe": {"id": NEAR_RECIPE_ID, "parameters": PARAMETERS, "measurement": "text"}},
            "receipt": {"sourceSha256": gz_sha, "derivedSha256": tiled_sha},
            "footprint": {"stationValues": {"sha256": "f" * 64}},
            "commit": self.COMMIT,
        }
        if mutate:
            mutate(state)
        paths = {name: directory / f"{name}.json" for name in ("report", "prereg", "centre", "footprint")}
        paths["report"].write_text(json.dumps(state["report"]))
        paths["prereg"].write_text(json.dumps(state["prereg"]))
        paths["centre"].write_text(json.dumps({"version": 1}))
        paths["footprint"].write_text(json.dumps(state["footprint"]))
        tiled.with_suffix(".json").write_text(json.dumps(state["receipt"]))
        record = {"sha256": gz_sha, "name": gz.name, "bytes": gz.stat().st_size, "year": 2025, "gz": gz, "tiled": tiled}

        def registry(sha):
            if sha != gz_sha:
                raise ValueError(f"Unregistered VNL input hash {sha!r}")
            return dict(record)

        patches = {
            "REPORT": paths["report"], "PREREG": paths["prereg"], "CENTRE_OUTPUT": paths["centre"],
            "FOOTPRINT_OUTPUT": paths["footprint"], "CALIBRATION_REPORT_SHA256": digest(paths["report"]),
            "CENTRE_SHA256": digest(paths["centre"]), "FOOTPRINT_SHA256": digest(paths["footprint"]),
            "FOOTPRINT_STATION_VALUES_SHA256": "f" * 64, "vnl_source": registry,
            "require_committed_prereg": lambda: state["commit"], "require_committed": lambda path: "r" * 40,
        }
        for name, value in patches.items():
            self.enterContext(mock.patch.object(zfe, name, value))
        return tiled, tiled_sha

    def assertRaisesNaming(self, item, mutate=None, after=None):
        self.build(mutate)
        if after:
            after()
        with self.assertRaises(CalibrationError) as caught:
            zfe.verify_inputs()
        self.assertIn(item, str(caught.exception))

    def test_consistent_inputs_select_the_registry_raster(self):
        tiled, tiled_sha = self.build()
        checked = zfe.verify_inputs()
        self.assertEqual(checked["raster"], tiled)
        self.assertEqual(checked["rasterSha256"], tiled_sha)
        self.assertEqual(checked["commit"], self.COMMIT)

    def test_report_hash(self):
        self.assertRaisesNaming("calibration-report.json",
                                after=lambda: setattr(zfe, "CALIBRATION_REPORT_SHA256", "0" * 64))

    def test_preregistration_version(self):
        self.assertRaisesNaming("preregistrationVersion",
                                lambda s: s["report"].update(preregistrationVersion=1))

    def test_preregistration_commit(self):
        self.assertRaisesNaming("preregistrationCommit", lambda s: s.update(commit="8" * 40))

    def test_unregistered_gz(self):
        def mutate(s):
            s["report"]["inputHashes"]["vnlGzipSha256"] = "e" * 64
        self.assertRaisesNaming("unregistered", mutate)

    def test_tiled_raster_differs_from_derived_hash(self):
        self.assertRaisesNaming("derivedRasterSha256", lambda s: s["report"].update(derivedRasterSha256="d" * 64))

    def test_receipt_differs(self):
        self.assertRaisesNaming("receipt", lambda s: s["receipt"].update(derivedSha256="d" * 64))

    def test_preregistration_derived_hash_differs(self):
        self.assertRaisesNaming("vnlDerivedSha256", lambda s: s["prereg"]["inputs"].update(vnlDerivedSha256="d" * 64))

    def test_v1_artifact_hash(self):
        self.assertRaisesNaming("fallback-centre-evaluation.json",
                                after=lambda: setattr(zfe, "CENTRE_SHA256", "0" * 64))

    def test_v2_artifact_hash(self):
        self.assertRaisesNaming("fallback-footprint-evaluation.json",
                                after=lambda: setattr(zfe, "FOOTPRINT_SHA256", "0" * 64))

    def test_v2_station_values_hash(self):
        self.assertRaisesNaming("stationValues.sha256",
                                lambda s: s["footprint"]["stationValues"].update(sha256="1" * 64))

    def test_recipe_id(self):
        self.assertRaisesNaming("fallbackRecipe.id", lambda s: s["prereg"]["fallbackRecipe"].update(id="other-v9"))

    def test_chain(self):
        self.assertRaisesNaming("legacy-ladder", lambda s: s["report"]["adoption"].update(chain="calibrated"))

    def test_previous_vintage_station_identity(self):
        def mutate(s):
            s["report"]["previousVintage"]["heldOutStationsIdentical"] = {"130": True, "167": False}
        self.assertRaisesNaming("heldOutStationsIdentical", mutate)


class ShippedCheckTest(unittest.TestCase):
    def run_build(self, held, output):
        stations = synthetic_stations()
        adoption = stations[:2]
        strata = {"r1/1-3/s": stations[:1], "r1/4-6/s": stations[1:2], "r2/7-9/s": stations[2:]}
        profile = load_profile("astr-zone-legacy-ladder-1")
        checked = {"report": {"heldOut": held, "adoption": {"parameters": PARAMETERS}}, "profile": profile,
                   "prereg": {"cv": {"seed": 1}}, "raster": Path("unused"), "rasterSha256": "0" * 64}
        with mock.patch.object(zfe, "verify_inputs", return_value=checked), \
                mock.patch.object(zfe, "load_stations", return_value=(stations, adoption, strata)), \
                mock.patch.object(zfe, "field_steps", return_value=(synthetic_steps(), {}, 0, None)), \
                mock.patch.object(zfe, "metric_block", side_effect=fake_metrics), \
                mock.patch.object(zfe, "OUTPUT", output):
            zfe.build_report()

    def held(self):
        steps = synthetic_steps()["F0"]
        stations = synthetic_stations()
        strata = {"r1/1-3/s": stations[:1], "r1/4-6/s": stations[1:2], "r2/7-9/s": stations[2:]}
        return {"overall": {"legacy": fake_metrics(stations[:2], steps)[0]},
                "strata": {key: {"legacy": fake_metrics(members, steps)[0]} for key, members in strata.items()}}

    def test_overall_mismatch_raises_and_writes_nothing(self):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "out.json"
            held = self.held()
            held["overall"]["legacy"] = dict(held["overall"]["legacy"], bias=9.0)
            with self.assertRaises(CalibrationError) as caught:
                self.run_build(held, output)
            self.assertIn("heldOut.overall.legacy", str(caught.exception))
            self.assertFalse(output.exists())

    def test_stratum_mismatch_raises_and_writes_nothing(self):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "out.json"
            held = self.held()
            held["strata"]["r1/4-6/s"]["legacy"] = dict(held["strata"]["r1/4-6/s"]["legacy"], rmse=9.0)
            with self.assertRaises(CalibrationError) as caught:
                self.run_build(held, output)
            self.assertIn("r1/4-6/s", str(caught.exception))
            self.assertFalse(output.exists())


class DeviationTest(unittest.TestCase):
    def test_quotes_measurement_text_verbatim(self):
        text = "Patched measurement: in steps F0 to F8. The input-year change (F5) and the near-field term (F6) are separate steps."
        block = zfe.preregistration_deviation({"version": 2, "fallbackRecipe": {"measurement": text}}, "c" * 40)
        self.assertEqual(block["measurementText"], text)
        self.assertEqual(block["notRun"], ["F1", "F5"])
        self.assertEqual(block["preregistrationCommit"], "c" * 40)
        self.assertIs(block["preregistrationUnchanged"], True)
        self.assertEqual(block["ownerDecision"]["date"], "2026-12-10")
        self.assertEqual(block["ownerDecision"]["statement"], "Drop the 2024 map entirely")
        for word in ("implementation", "input year", "centre sampling", "cannot be split"):
            self.assertIn(word, block["attribution"])


class CheckModeTest(unittest.TestCase):
    def test_check_ignores_created_on_only(self):
        document = {"artifact": "fallback-nearfield-evaluation", "version": 3, "createdOn": "2026-12-10",
                    "measuredLimits": {"n": 130, "rmse": 1.0}}
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "out.json"
            with self.assertRaises(CalibrationError):
                zfe.publish(document, True, output)
            zfe.publish(document, False, output)
            committed = output.read_bytes()
            zfe.publish(dict(document, createdOn="2027-01-01"), True, output)
            with self.assertRaises(CalibrationError):
                zfe.publish(dict(document, createdOn="2027-01-01", measuredLimits={"n": 130, "rmse": 1.1}), True, output)
            self.assertEqual(output.read_bytes(), committed)


class ProductionScatterTest(unittest.TestCase):
    def test_one_cache_per_raster_and_near_field_recipe_accepted(self):
        recipe = Recipe.from_parameters(PARAMETERS, direct="footprint-mean", near="own-block")
        rng = np.random.default_rng(25)
        with tempfile.TemporaryDirectory() as directory:
            directory = Path(directory)
            first, second = directory / "a.tif", directory / "b.tif"
            write_raster(first, rng.uniform(0, 5, (48, 48)).astype(np.float32))
            write_raster(second, rng.uniform(0, 5, (48, 48)).astype(np.float32))
            cache = directory / "cache"
            with mock.patch.object(zfe, "SCATTER_DIR", cache):
                a = zfe.production_scatter(recipe, first)
                first_cache = cache / f"production-scatter-{digest(first)[:16]}.npy"
                self.assertTrue(first_cache.exists())
                before = first_cache.read_bytes()
                b = zfe.production_scatter(recipe, second)
                second_cache = cache / f"production-scatter-{digest(second)[:16]}.npy"
                self.assertTrue(second_cache.exists())
                self.assertEqual(first_cache.read_bytes(), before)
                self.assertEqual(len(list(cache.glob("*.npy"))), 2)
                self.assertFalse(np.array_equal(a, b))
                with mock.patch.object(zfe, "fftconvolve", side_effect=AssertionError("cache not used")):
                    np.testing.assert_array_equal(zfe.production_scatter(dataclasses.replace(recipe, near="none"), first), a)
            key = zfe.scatter_key(recipe, digest(first))
            self.assertEqual(key, zfe.scatter_key(dataclasses.replace(recipe, near="none"), digest(first)))
            self.assertEqual(key["recipe"]["id"], RECIPE_ID)
            self.assertEqual(json.loads(first_cache.with_suffix(".json").read_text())["key"], key)


class LegacyCentreRasterTest(unittest.TestCase):
    def test_sample_group_opens_the_raster_in_its_work_item(self):
        self.assertFalse(hasattr(zone_legacy_centre, "TILED"))
        data = np.random.default_rng(3).uniform(0, 10, (481, 481)).astype(np.float32)
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "synthetic.tif"
            write_raster(path, data)
            cell = h3.latlng_to_cell(0.0, 0.0, 8)
            real_open = rasterio.open
            with mock.patch.object(zone_legacy_centre.rasterio, "open", wraps=real_open) as opened:
                result = zone_legacy_centre.sample_group(([cell], PARAMETERS, path))
            self.assertEqual(opened.call_args.args[0], path)
            with real_open(path) as raster:
                expected = zone_legacy_centre.sample_centre(raster, cell, zone_legacy_centre.legacy_kernel(PARAMETERS))
            self.assertEqual(result, [(cell, expected)])


if __name__ == "__main__":
    unittest.main()
