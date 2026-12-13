import copy
import gzip
import hashlib
import json
import math
from pathlib import Path
import shutil
import subprocess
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

# Synthetic previous-vintage gz hash (version 1 lineage fixtures). It has no registry record: the owner removed
# the 2024 input on 2026-12-10, and no test needs the real hash.
SHA_PREVIOUS = "7e57" * 16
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


def prereg_v1():
    """A minimal version 1 document that passes validate_prereg."""
    return {
        "version": 1, "inputs": {"vnlGzipSha256": SHA_PREVIOUS, "regionsCommit": "c" * 40}, "referenceAtmosphere": {},
        "window": {"rasterYear": 2024, "sensitivity": [2024]}, "strata": {},
        "targets": {"measuredScatter": 0.2, "rmse": 0.3, "absBias": 0.1},
        "margin": {}, "adoptionRule": {"referenceGate": "plus the 2024-only slice."},
        "cv": {"scheme": "leave-one-region-out", "groupResolution": 4},
        "model": {"freeParameters": ["k"], "response": "uncensored-observed-total-magnitude"},
        "profiles": {}, "variants": {"innerAnnulus": "Apply the same kernel."}, "finalFit": {}, "failureTags": {},
        "reporting": [],
        "darkEdge": {"ratio": 0.08, "minGroupsPerSide": 20, "minRegions": 3,
                     "minGroupsPerSidePerRegion": 5, "minSensitivity": 0.70,
                     "minSpecificity": 0.70, "minLowerBound": 0.60},
        "comparatorProtocol": {"layers": [{"id": "mock", "vintageMismatch": "versus VNL 2024"}],
                               "fittingUse": "prohibited"},
    }


def prereg_v2(v1=None, commit="a" * 40, sha="b" * 64, derived="d" * 64):
    """Version 2 of prereg_v1 with every difference declared."""
    v1 = prereg_v1() if v1 is None else v1
    v2 = copy.deepcopy(v1)
    v2["version"] = 2
    v2["inputs"]["vnlGzipSha256"] = SHA_2025
    v2["inputs"]["vnlDerivedSha256"] = derived
    v2["inputs"]["vnlSource"] = {"name": "vnl-2025.tif.gz", "bytes": 340_942_192, "year": 2025}
    v2["window"]["rasterYear"] = 2025
    v2["window"]["sensitivity"] = [2025]
    v2["window"]["reportOnlySlices"] = [2024]
    v2["comparatorProtocol"]["layers"][0]["vintageMismatch"] = "shares a year with VNL 2025"
    v2["fallbackRecipe"] = {"id": "legacy-scatter-footprint-nearfield-v3",
                            "parameters": {"fraction": 0.06, "L_km": 20, "d0_km": 10, "beta": 2.5, "rmaxKm": 80},
                            "nearField": {"rule": "N = sum over the block.", "rationale": "Same kernel."}}
    v2["supersedes"] = {"version": 1, "commit": commit, "sha256": sha, "statement": "Only declared changes differ."}
    forced = (("inputs.vnlGzipSha256", SHA_PREVIOUS, SHA_2025), ("inputs.vnlDerivedSha256", None, derived),
              ("inputs.vnlSource", None, v2["inputs"]["vnlSource"]), ("window.rasterYear", 2024, 2025),
              ("window.sensitivity", [2024], [2025]), ("window.reportOnlySlices", None, [2024]),
              ("comparatorProtocol.layers[0].vintageMismatch", "versus VNL 2024", "shares a year with VNL 2025"))
    v2["forcedChanges"] = [{"path": path, "from": old, "to": new, "reason": "Input switch."} for path, old, new in forced]
    v2["ownerDecidedChanges"] = [{"path": "fallbackRecipe", "from": None, "decisions": ["2026-12-09 #2"],
                                  "reason": "Owner decision."}]
    v2["changeNotes"] = ["A note."]
    return v2


def git(root, *args):
    return subprocess.run(["git", *args], cwd=root, check=True, capture_output=True, text=True).stdout.strip()


class VnlSourceTest(unittest.TestCase):
    def test_registry_holds_only_the_2025_input(self):
        # Owner decision 2026-12-10, "Drop the 2024 map entirely": one record, no year-2024 record, no aliases.
        self.assertEqual(list(zone_profiles.VNL_SOURCES), [SHA_2025])
        self.assertFalse(any(entry["year"] == 2024 for entry in zone_profiles.VNL_SOURCES.values()))
        self.assertFalse(hasattr(zone_profiles, "VNL"))
        self.assertFalse(hasattr(zone_profiles, "TILED"))
        with self.assertRaisesRegex(ValueError, "Unregistered"):
            zone_profiles.vnl_source(SHA_PREVIOUS)
        new = zone_profiles.vnl_source(SHA_2025)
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
        document = prereg_v1()
        validate_prereg(document)
        with self.assertRaises(CalibrationError):
            validate_prereg({**document, "candidateResults": {"rmse": 0.15}})
        with self.assertRaises(CalibrationError):
            validate_prereg({**document, "targets": {**document["targets"], "rmse": 0.01}})
        with self.assertRaises(CalibrationError):
            validate_prereg({key: value for key, value in document.items() if key != "darkEdge"})


class PreregVersionTest(unittest.TestCase):
    """14-22 (D-03b): version 2 is accepted only with its supersession and change declarations."""

    def test_version_two_with_declarations_is_valid(self):
        validate_prereg(prereg_v2())

    def test_version_three_is_rejected(self):
        with self.assertRaisesRegex(CalibrationError, "version"):
            validate_prereg({**prereg_v2(), "version": 3})

    def test_version_two_missing_a_required_field_is_rejected(self):
        removals = {
            "supersedes": lambda d: d.pop("supersedes"),
            "forcedChanges": lambda d: d.pop("forcedChanges"),
            "ownerDecidedChanges": lambda d: d.pop("ownerDecidedChanges"),
            "fallbackRecipe.nearField.rule": lambda d: d["fallbackRecipe"]["nearField"].pop("rule"),
            "fallbackRecipe.parameters": lambda d: d["fallbackRecipe"].pop("parameters"),
            "inputs.vnlDerivedSha256": lambda d: d["inputs"].pop("vnlDerivedSha256"),
        }
        for name, remove in removals.items():
            with self.subTest(name):
                document = prereg_v2()
                remove(document)
                with self.assertRaises(CalibrationError):
                    validate_prereg(document)

    def test_frozen_version_one_pin_matches_committed_fixture(self):
        from calibrate_zones import PREREG_RELATIVE, PREREG_V1, ROOT, prereg_lineage

        archived = (ROOT / "test/fixtures/zone-calibration-preregistration.v1.json").read_bytes()
        self.assertEqual(PREREG_V1["sha256"], hashlib.sha256(archived).hexdigest())
        previous = json.loads(archived)
        validate_prereg(previous)
        self.assertEqual(1, previous["version"])

        current = json_file(ROOT / PREREG_RELATIVE)
        validate_prereg(current)
        self.assertEqual(2, current["version"])
        expected_pin = {"version": previous["version"], **PREREG_V1}
        self.assertEqual(expected_pin, {key: current["supersedes"][key] for key in expected_pin})
        self.assertEqual(0, prereg_lineage(previous, current)["undeclared"])

    def test_any_candidate_results_are_rejected(self):
        for document in (prereg_v1(), prereg_v2()):
            for value in ({"rmse": 0.15}, None):
                with self.subTest(version=document["version"], value=value):
                    with self.assertRaisesRegex(CalibrationError, "precede candidate results"):
                        validate_prereg({**document, "candidateResults": value})


class PreregLineageTest(unittest.TestCase):
    """14-22 (D-03b): every leaf that differs from version 1 is declared, with exact from and to values."""

    def test_declared_changes_pass_and_are_counted(self):
        from calibrate_zones import prereg_lineage

        report = prereg_lineage(prereg_v1(), prereg_v2())
        self.assertEqual((report["declarations"], report["forced"], report["ownerDecided"]), (8, 7, 1))
        self.assertEqual(report["undeclared"], 0)
        self.assertGreater(report["changedPaths"], report["declarations"])

    def test_undeclared_change_fails(self):
        from calibrate_zones import prereg_lineage

        v2 = prereg_v2()
        v2["targets"]["rmse"] = 0.4
        with self.assertRaisesRegex(CalibrationError, r"undeclared.*targets\.rmse"):
            prereg_lineage(prereg_v1(), v2)

    def test_declared_path_that_did_not_change_fails(self):
        from calibrate_zones import prereg_lineage

        v2 = prereg_v2()
        v2["forcedChanges"].append({"path": "targets.rmse", "from": 0.3, "to": 0.3, "reason": "None."})
        with self.assertRaisesRegex(CalibrationError, r"targets\.rmse.*did not change"):
            prereg_lineage(prereg_v1(), v2)

    def test_wrong_from_or_to_fails(self):
        from calibrate_zones import prereg_lineage

        for key, value in (("from", 2023), ("to", 2026)):
            with self.subTest(key):
                v2 = prereg_v2()
                entry = next(e for e in v2["forcedChanges"] if e["path"] == "window.rasterYear")
                entry[key] = value
                with self.assertRaisesRegex(CalibrationError, rf"window\.rasterYear.*{key}"):
                    prereg_lineage(prereg_v1(), v2)

    def test_type_change_is_a_change(self):
        from calibrate_zones import prereg_lineage

        v2 = prereg_v2()
        v2["darkEdge"]["minRegions"] = 3.0
        with self.assertRaisesRegex(CalibrationError, r"darkEdge\.minRegions"):
            prereg_lineage(prereg_v1(), v2)

    def test_bookkeeping_keys_may_change_freely(self):
        from calibrate_zones import prereg_lineage

        v2 = prereg_v2()
        v2["changeNotes"] = ["Another note.", "And one more."]
        v2["supersedes"]["statement"] = "Reworded."
        self.assertEqual(prereg_lineage(prereg_v1(), v2)["undeclared"], 0)


class PreregGuardTest(unittest.TestCase):
    """14-22 (D-03b): require_committed_prereg on a temporary repository."""

    PATH = "docs/data/zones/preregistration.json"

    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        git(self.root, "init", "-q")
        for key, value in (("user.email", "test@example.com"), ("user.name", "Test"), ("commit.gpgsign", "false")):
            git(self.root, "config", key, value)
        self.file = self.root / self.PATH
        self.file.parent.mkdir(parents=True)
        self.v1 = prereg_v1()
        self.v1_commit = self.commit_prereg(self.v1, "version 1")
        self.v1_sha = hashlib.sha256(self.file.read_bytes()).hexdigest()
        pin = patch("calibrate_zones.PREREG_V1", {"commit": self.v1_commit, "sha256": self.v1_sha})
        pin.start()
        self.addCleanup(pin.stop)

    def write(self, document):
        self.file.write_text(json.dumps(document, indent=2) + "\n", encoding="utf-8")

    def commit_prereg(self, document, message, *others):
        self.write(document)
        for name in others:
            (self.root / name).write_text(message, encoding="utf-8")
        git(self.root, "add", self.PATH, *others)
        git(self.root, "commit", "-q", "-m", message)
        return git(self.root, "rev-parse", "HEAD")

    def v2(self, **changes):
        return prereg_v2(self.v1, commit=self.v1_commit, sha=self.v1_sha) | changes

    def guard(self):
        from calibrate_zones import require_committed_prereg

        return require_committed_prereg(root=self.root)

    def test_version_one_at_head_is_accepted(self):
        self.assertEqual(self.guard(), self.v1_commit)

    def test_version_two_committed_alone_after_version_one_is_accepted(self):
        commit = self.commit_prereg(self.v2(), "version 2")
        self.assertEqual(self.guard(), commit)

    def test_uncommitted_version_two_is_refused(self):
        self.write(self.v2())
        with self.assertRaisesRegex(CalibrationError, "must be committed and unmodified"):
            self.guard()

    def test_modified_version_two_is_refused(self):
        self.commit_prereg(self.v2(), "version 2")
        self.write(self.v2(changeNotes=["Edited after the commit."]))
        with self.assertRaisesRegex(CalibrationError, "must be committed and unmodified"):
            self.guard()

    def test_version_two_committed_with_another_file_is_refused(self):
        self.commit_prereg(self.v2(), "version 2 and a note", "notes.txt")
        with self.assertRaisesRegex(CalibrationError, "alone"):
            self.guard()

    def test_supersedes_hash_not_matching_the_version_one_blob_is_refused(self):
        document = prereg_v2(self.v1, commit=self.v1_commit, sha="0" * 64)
        self.commit_prereg(document, "version 2")
        with patch("calibrate_zones.PREREG_V1", {"commit": self.v1_commit, "sha256": "0" * 64}):
            with self.assertRaisesRegex(CalibrationError, "blob"):
                self.guard()

    def test_supersedes_commit_that_is_not_an_ancestor_is_refused(self):
        branch = git(self.root, "rev-parse", "--abbrev-ref", "HEAD")
        git(self.root, "checkout", "-q", "--orphan", "side")
        side = self.commit_prereg(self.v1, "version 1 on an unrelated branch")
        git(self.root, "checkout", "-q", branch)
        self.commit_prereg(prereg_v2(self.v1, commit=side, sha=self.v1_sha), "version 2")
        with patch("calibrate_zones.PREREG_V1", {"commit": side, "sha256": self.v1_sha}):
            with self.assertRaisesRegex(CalibrationError, "ancestor"):
                self.guard()

    def test_version_two_superseding_another_version_one_than_the_frozen_one_is_refused(self):
        self.commit_prereg(self.v2(), "version 2")
        with patch("calibrate_zones.PREREG_V1", {"commit": self.v1_commit, "sha256": "f" * 64}):
            with self.assertRaisesRegex(CalibrationError, "frozen version 1"):
                self.guard()

    def test_committed_version_two_with_an_undeclared_change_is_refused(self):
        document = self.v2()
        document["margin"] = {"minMag": 0.01}
        self.commit_prereg(document, "version 2")
        with self.assertRaisesRegex(CalibrationError, "undeclared"):
            self.guard()


class PreregInputsTest(unittest.TestCase):
    """14-22: verify_prereg_inputs selects the VNL input through the registry; version 2 pins the tiled raster."""

    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        self.sha, entry = synthetic_source(self.root, year=2025)
        self.tiled = Path(entry["tiled"])
        self.tiled.parent.mkdir(parents=True)
        self.tiled.write_bytes(b"tiled raster stand-in")
        self.entry = entry
        for patcher in (patch.dict("zone_profiles.VNL_SOURCES", {self.sha: entry}, clear=True),
                        patch("calibrate_zones.prereg_input_paths", return_value={}),
                        patch("calibrate_zones.require_committed", return_value="c" * 40)):
            patcher.start()
            self.addCleanup(patcher.stop)

    def document(self, version=2, derived=None):
        document = prereg_v1() if version == 1 else prereg_v2(derived=derived or sha256_file(self.tiled))
        document["inputs"]["vnlGzipSha256"] = self.sha
        if version == 2:
            document["inputs"]["vnlSource"] = {"name": self.entry["name"], "bytes": self.entry["bytes"], "year": 2025}
        return document

    def test_inputs_are_selected_through_the_registry(self):
        from calibrate_zones import verify_prereg_inputs

        with patch("zone_profiles.vnl_source", wraps=zone_profiles.vnl_source) as lookup:
            inputs = verify_prereg_inputs(self.document())
            lookup.assert_called_with(self.sha)
        self.assertEqual(inputs["vnlGzipSha256"], self.sha)

    def test_version_one_does_not_need_a_tiled_pin(self):
        from calibrate_zones import verify_prereg_inputs

        self.tiled.unlink()
        self.assertEqual(verify_prereg_inputs(self.document(version=1))["vnlGzipSha256"], self.sha)

    def test_version_two_tiled_hash_mismatch_fails(self):
        from calibrate_zones import verify_prereg_inputs

        with self.assertRaisesRegex(CalibrationError, "vnl-2025.tif"):
            verify_prereg_inputs(self.document(derived="0" * 64))

    def test_version_two_source_description_must_match_the_registry(self):
        from calibrate_zones import verify_prereg_inputs

        document = self.document()
        document["inputs"]["vnlSource"]["year"] = 2024
        with self.assertRaisesRegex(CalibrationError, "registry"):
            verify_prereg_inputs(document)

    def test_unregistered_or_altered_gz_fails(self):
        from calibrate_zones import verify_prereg_inputs

        document = self.document()
        document["inputs"]["vnlGzipSha256"] = "0" * 64
        with self.assertRaisesRegex(CalibrationError, "Preregistered input mismatch"):
            verify_prereg_inputs(document)
        Path(self.entry["gz"]).write_bytes(b"x" * self.entry["bytes"])
        with self.assertRaisesRegex(CalibrationError, "Preregistered input mismatch"):
            verify_prereg_inputs(self.document())


class ProfilesCheckTest(unittest.TestCase):
    """14-22: profiles --check compares only with a receipt from the same preregistration and source."""

    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.receipt = Path(scratch.name) / "profiles.json"

    def write_receipt(self, commit="1" * 40, source=SHA_2025):
        self.receipt.write_text(json.dumps({"sourceSha256": source, "preregistrationCommit": commit,
                                            "profilesSha256": "e" * 64}))

    def test_matching_receipt_gives_the_prior_hash(self):
        from calibrate_zones import prior_profiles_hash

        self.write_receipt()
        self.assertEqual(prior_profiles_hash(self.receipt, "1" * 40, SHA_2025), "e" * 64)

    def test_missing_or_foreign_receipt_has_no_prior_run(self):
        from calibrate_zones import prior_profiles_hash

        with self.assertRaisesRegex(CalibrationError, "no prior run under this preregistration"):
            prior_profiles_hash(self.receipt, "1" * 40, SHA_2025)
        for commit, source in (("2" * 40, SHA_2025), ("1" * 40, SHA_PREVIOUS)):
            with self.subTest(commit=commit[0], source=source[:4]):
                self.write_receipt(commit, source)
                with self.assertRaisesRegex(CalibrationError, "no prior run under this preregistration"):
                    prior_profiles_hash(self.receipt, "1" * 40, SHA_2025)

    def test_profiles_check_exits_non_zero_before_any_raster_work(self):
        self.write_receipt(commit="2" * 40)
        with patch("calibrate_zones.require_committed_prereg", return_value="1" * 40), \
                patch("calibrate_zones.json_file", return_value=prereg_v2()), \
                patch("calibrate_zones.verify_prereg_inputs", return_value={"vnlGzipSha256": SHA_2025}), \
                patch("zone_profiles.PROFILES", self.receipt.with_suffix(".npz")), \
                patch("zone_profiles.prepare_tiled") as tile, patch("zone_profiles.collect_profiles") as collect, \
                patch.object(sys, "argv", ["calibrate_zones.py", "profiles", "--check"]):
            with self.assertRaises(SystemExit) as stop:
                calibrate_zones.main()
            tile.assert_not_called()
            collect.assert_not_called()
        self.assertEqual(stop.exception.code, 3)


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


def slice_plan(version, sensitivity=None, report_only=None):
    """A preregistration with the fields sensitivity_reports reads."""
    plan = prereg_v2() if version == 2 else prereg_v1()
    plan["referenceAtmosphere"] = {"source": {"cutoff": 0.05, "sensitivityCutoffs": [0.08, 0.1]}}
    plan["cv"]["seed"] = 1
    if sensitivity is not None:
        plan["window"]["sensitivity"] = sensitivity
    if report_only is not None:
        plan["window"]["reportOnlySlices"] = report_only
    return plan


def vintage_report(vnl, adopted, failed, profile, held, scored, candidate_bias=0.147, legacy_bias=0.087):
    """The parts of a calibration report that previousVintage reads."""
    def metrics(bias, rmse, n, groups):
        return {"n": n, "nGroups": groups, "bias": bias, "mae": 0.5, "rmse": rmse, "exact": 0.4,
                "withinOne": 0.8, "confusion": [[n]]}

    return {
        "inputHashes": {"vnlGzipSha256": vnl},
        "adoption": {"adopted": adopted, "failedConditions": failed,
                     "chain": "calibrated" if adopted else "legacy-ladder"},
        "scaleDecision": {"profile": profile},
        "heldOut": {
            "overall": {"candidate": metrics(candidate_bias, 1.0, len(held), 2),
                        "legacy": metrics(legacy_bias, 1.01, len(held), 2), "stations": held},
            "allScored": {"candidate": metrics(candidate_bias, 1.1, len(scored), 3),
                          "legacy": metrics(legacy_bias, 1.14, len(scored), 3), "stations": scored},
        },
    }


class PreregDrivenEvaluationTest(unittest.TestCase):
    """14-23: slices, fallback recipe, profile provenance and lineage come from the committed preregistration."""

    @staticmethod
    def treated_rows():
        return [{"utc": f"{year}-03-0{day}T00:00:00Z", "kept": "True", "excludedReason": "", "aod550": "0.04",
                 "sqm": "21.0", "sqmNat": "21.6"} for year in (2023, 2024, 2025) for day in (1, 2)]

    def run_slices(self, plan):
        import zone_validation

        def stations(regions, records, rows=None):
            yield {"h3": "cell", "source": "test", "boundary": False, "rows": list(rows or [])}

        def paired(entries, peers, seed):
            return {"status": "supported",
                    "years": sorted({row["utc"][:4] for peer in peers.values() for row in peer["rows"]})}

        with patch("zone_validation.read_csv", return_value=self.treated_rows()), \
                patch("zone_validation.read_stations", side_effect=stations), \
                patch("zone_validation.paired_sensitivity", side_effect=paired), \
                patch("zone_validation.dark_edge_stats", return_value={"failedConditions": []}):
            return zone_validation.sensitivity_reports([], plan, {}, None)

    def test_version_two_gating_and_report_only_slices_come_from_the_window(self):
        reports = self.run_slices(slice_plan(2))
        self.assertEqual(list(reports["referenceSensitivity"]), ["AOD≤0.08", "AOD≤0.10", "2025 only"])
        self.assertEqual(reports["referenceSensitivity"]["2025 only"]["years"], ["2025"])
        self.assertEqual(list(reports["referenceSensitivityReportOnly"]), ["2024 only"])
        self.assertEqual(reports["referenceSensitivityReportOnly"]["2024 only"]["years"], ["2024"])

    def test_version_one_keeps_exactly_the_version_one_scenarios(self):
        reports = self.run_slices(slice_plan(1))
        self.assertEqual(list(reports["referenceSensitivity"]), ["AOD≤0.08", "AOD≤0.10", "2024 only"])
        self.assertEqual(reports["referenceSensitivity"]["2024 only"]["years"], ["2024"])
        self.assertNotIn("referenceSensitivityReportOnly", reports)

    def test_slice_years_are_read_from_the_plan_not_a_literal(self):
        reports = self.run_slices(slice_plan(2, sensitivity=[2023], report_only=[2024, 2025]))
        self.assertEqual(list(reports["referenceSensitivity"]), ["AOD≤0.08", "AOD≤0.10", "2023 only"])
        self.assertEqual(reports["referenceSensitivity"]["2023 only"]["years"], ["2023"])
        self.assertEqual(list(reports["referenceSensitivityReportOnly"]), ["2024 only", "2025 only"])

    def test_adoption_gates_only_on_the_sensitivity_slices(self):
        from zone_validation import adoption_decision

        summary = {"candidate": {"bias": 0, "rmse": 0.25}, "legacy": {"rmse": 0.7}}
        plan = {"targets": {"absBias": 0.1, "rmse": 0.3}, "margin": {"minMag": 0.05, "minFraction": 0.1}}
        report_only_fails = {"referenceSensitivity": {"2025 only": {"status": "supported"}},
                             "referenceSensitivityReportOnly": {"2024 only": {"status": "inconclusive"}}}
        self.assertEqual(adoption_decision(summary, report_only_fails, plan)[0], [])
        gating_fails = {"referenceSensitivity": {"2025 only": {"status": "inconclusive"}},
                        "referenceSensitivityReportOnly": {"2024 only": {"status": "supported"}}}
        self.assertEqual(adoption_decision(summary, gating_fails, plan)[0], ["reference-atmosphere equivalence"])

    def test_fallback_parameters_and_recipe_come_from_the_preregistration(self):
        from zone_validation import LEGACY_CONFIGURATION, adoption_record

        legacy = {"modelVersion": "astr-zone-legacy-ladder-1"}
        plan = prereg_v2()
        plan["fallbackRecipe"]["parameters"] = {**plan["fallbackRecipe"]["parameters"], "rmaxKm": 90}
        record = adoption_record(["held-out RMSE"], 0.1, legacy, {"k": 1.0}, plan)
        self.assertEqual(record["chain"], "legacy-ladder")
        self.assertEqual(record["parameters"], plan["fallbackRecipe"]["parameters"])
        self.assertEqual(record["recipe"], "legacy-scatter-footprint-nearfield-v3")
        old = adoption_record(["held-out RMSE"], 0.1, legacy, {"k": 1.0}, prereg_v1())
        self.assertEqual(old["parameters"], {"fraction": 0.06, "L_km": 20, "d0_km": 10, "beta": 2.5, "rmaxKm": 80})
        self.assertEqual(old["parameters"], LEGACY_CONFIGURATION)
        self.assertNotIn("recipe", old)
        adopted = adoption_record([], 0.1, {"modelVersion": "astr-zone-calibrated-1"}, {"k": 1.0}, plan)
        self.assertEqual((adopted["chain"], adopted["parameters"]), ("calibrated", {"k": 1.0}))
        self.assertNotIn("recipe", adopted)

    def test_profiles_are_checked_against_the_registered_tiled_raster(self):
        from zone_validation import load_profiles

        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch)
            sha, entry = synthetic_source(root, year=2025)
            tiled = Path(entry["tiled"])
            tiled.parent.mkdir(parents=True)
            tiled.write_bytes(b"tiled 2025 stand-in")
            profiles = root / "profiles.npz"
            np.savez(profiles, cells=np.asarray(["c1"], dtype="U15"), edges=np.asarray([0, 1, 2]),
                     weighted=np.asarray([[1.0, 2.0]]), covered=np.asarray([True]))
            plan = prereg_v2(derived=sha256_file(tiled))
            plan["inputs"]["vnlGzipSha256"] = sha
            plan["profiles"] = {"annulusEdgesKm": [0, 1, 2]}
            receipt = {"sourceSha256": sha, "derivedSha256": sha256_file(tiled), "preregistrationCommit": "1" * 40,
                       "profilesSha256": sha256_file(profiles)}
            with patch.dict("zone_profiles.VNL_SOURCES", {sha: entry}, clear=True), \
                    patch("zone_validation.PROFILES", profiles):
                profiles.with_suffix(".json").write_text(json.dumps(receipt))
                self.assertEqual(list(load_profiles("1" * 40, plan)[1]), ["c1"])
                for key in ("sourceSha256", "derivedSha256"):
                    with self.subTest(key):
                        profiles.with_suffix(".json").write_text(json.dumps({**receipt, key: "0" * 64}))
                        with self.assertRaisesRegex(CalibrationError, "provenance"):
                            load_profiles("1" * 40, plan)
                profiles.with_suffix(".json").write_text(json.dumps(receipt))
                pinned = copy.deepcopy(plan)
                pinned["inputs"]["vnlDerivedSha256"] = "0" * 64
                with self.assertRaisesRegex(CalibrationError, "provenance"):
                    load_profiles("1" * 40, pinned)

    def test_report_names_its_preregistration_version_and_what_it_supersedes(self):
        from zone_validation import report_lineage

        plan = prereg_v2(commit="a" * 40, sha="b" * 64)
        plan["supersedes"]["resultsReport"] = {"path": "docs/data/zones/calibration-report-2024.json",
                                               "sha256": "c" * 64, "adopted": False}
        self.assertEqual(report_lineage(plan), {
            "preregistrationVersion": 2,
            "supersedes": {"preregistration": {"version": 1, "commit": "a" * 40, "sha256": "b" * 64},
                           "report": {"path": "docs/data/zones/calibration-report-2024.json", "sha256": "c" * 64}},
        })
        self.assertEqual(report_lineage(prereg_v1()), {"preregistrationVersion": 1})

    def write_previous(self, root, report):
        path = root / "previous.json"
        path.write_text(json.dumps(report))
        return path, sha256_file(path)

    def test_previous_vintage_compares_both_years(self):
        from zone_validation import previous_vintage

        previous = vintage_report(SHA_PREVIOUS, False, ["absolute held-out bias", "held-out RMSE"], "astr-nine",
                                  ["a", "b", "c"], ["a", "b", "c", "d"])
        with tempfile.TemporaryDirectory() as scratch:
            path, sha = self.write_previous(Path(scratch), previous)
            with patch("zone_validation.PREVIOUS_REPORT", path), patch("zone_validation.PREVIOUS_REPORT_SHA256", sha):
                same = previous_vintage(vintage_report(SHA_2025, False, ["held-out RMSE"], "astr-nine",
                                                       ["c", "b", "a"], ["a", "b", "c", "d"], candidate_bias=0.2))
                changed = previous_vintage(vintage_report(SHA_2025, True, [], "astr-ten", ["a", "b", "e"],
                                                          ["a", "b", "c", "d"], legacy_bias=0.09))
        self.assertEqual(same["report"]["sha256"], sha)
        self.assertTrue(same["report"]["path"].endswith("previous.json"))
        self.assertEqual(same["years"], [2024, 2025])
        self.assertEqual(same["adoption"], {"2024": {"adopted": False, "chain": "legacy-ladder"},
                                            "2025": {"adopted": False, "chain": "legacy-ladder"}})
        self.assertEqual(same["failedConditions"], {"2024": ["absolute held-out bias", "held-out RMSE"],
                                                    "2025": ["held-out RMSE"]})
        self.assertEqual(same["scaleProfile"], {"2024": "astr-nine", "2025": "astr-nine"})
        candidate = same["metrics"]["overall"]["candidate"]
        self.assertEqual(set(candidate["2025"]), {"n", "nGroups", "bias", "mae", "rmse", "exact", "withinOne"})
        self.assertEqual((candidate["2024"]["bias"], candidate["2025"]["bias"]), (0.147, 0.2))
        self.assertAlmostEqual(candidate["difference"]["bias"], 0.2 - 0.147)
        self.assertEqual(same["metrics"]["allScored"]["legacy"]["difference"]["rmse"], 0)
        self.assertEqual(same["heldOutStationsIdentical"], {"3": True, "4": True})
        self.assertTrue(same["legacyMetricsIdentical"])
        self.assertEqual((same["verdictChanged"], same["scaleChanged"]), (False, False))
        self.assertEqual(changed["heldOutStationsIdentical"], {"3": False, "4": True})
        self.assertEqual(changed["heldOutStationDifferences"]["3"], {"onlyPrevious": ["c"], "onlyCurrent": ["e"]})
        self.assertFalse(changed["legacyMetricsIdentical"])
        self.assertEqual((changed["verdictChanged"], changed["scaleChanged"]), (True, True))

    def test_previous_vintage_takes_the_archived_year_from_its_pin_not_the_registry(self):
        import zone_validation
        from zone_validation import previous_vintage

        self.assertEqual(zone_validation.PREVIOUS_REPORT_YEAR, 2024)
        previous = vintage_report(SHA_PREVIOUS, False, ["held-out RMSE"], "astr-nine", ["a"], ["a"])
        current = vintage_report("8" * 64, False, [], "astr-nine", ["a"], ["a"])
        current["inputHashes"]["vnlSource"] = {"name": "current.tif.gz", "bytes": 1, "year": 2031}
        lookups = []

        def registry(sha256):
            lookups.append(sha256)
            raise ValueError(f"Unregistered VNL input hash {sha256!r}")

        with tempfile.TemporaryDirectory() as scratch:
            path, sha = self.write_previous(Path(scratch), previous)
            with patch("zone_validation.PREVIOUS_REPORT", path), patch("zone_validation.PREVIOUS_REPORT_SHA256", sha), \
                    patch("zone_validation.PREVIOUS_REPORT_YEAR", 2019), patch("zone_profiles.vnl_source", registry):
                result = previous_vintage(current)
        self.assertEqual(result["years"], [2019, 2031])
        self.assertEqual(set(result["adoption"]), {"2019", "2031"})
        self.assertEqual(lookups, [], "no registry lookup for either report when the years are pinned or recorded")
        self.assertEqual(zone_validation.vintage_year(vintage_report(SHA_2025, False, [], "astr-nine", ["a"], ["a"])), 2025)

    def test_previous_vintage_refuses_a_report_with_another_hash(self):
        from zone_validation import previous_vintage

        previous = vintage_report(SHA_PREVIOUS, False, ["held-out RMSE"], "astr-nine", ["a"], ["a"])
        with tempfile.TemporaryDirectory() as scratch:
            path, _ = self.write_previous(Path(scratch), previous)
            with patch("zone_validation.PREVIOUS_REPORT", path), \
                    patch("zone_validation.PREVIOUS_REPORT_SHA256", "0" * 64), \
                    patch("zone_validation.json.loads") as parse:
                with self.assertRaisesRegex(CalibrationError, "SHA-256"):
                    previous_vintage(vintage_report(SHA_2025, False, [], "astr-nine", ["a"], ["a"]))
                parse.assert_not_called()

    def test_self_scatter_reports_the_candidate_and_the_fallback_chain(self):
        from zone_validation import self_scatter

        plan = prereg_v2()
        entry = self_scatter(plan)
        self.assertEqual(entry["candidate"]["status"], "fixed in candidate")
        self.assertEqual(entry["candidate"]["detail"], plan["variants"]["innerAnnulus"])
        self.assertEqual(entry["fallback"]["recipe"], "legacy-scatter-footprint-nearfield-v3")
        self.assertEqual(entry["fallback"]["rule"], plan["fallbackRecipe"]["nearField"]["rule"])
        self.assertEqual(entry["fallback"]["evaluationStep"], "F6")
        self.assertEqual(self_scatter(prereg_v1()), {"status": "fixed in candidate",
                                                    "detail": prereg_v1()["variants"]["innerAnnulus"]})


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
