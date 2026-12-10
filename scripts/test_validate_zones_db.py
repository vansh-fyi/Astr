#!/usr/bin/env python3
"""Tests for the 25-place recheck (scripts/validate_zones_db.py, ZREL-02, D-07 to D-09).

Every case runs on a synthetic ASTR v1 release, a synthetic ASTR v2 release and synthetic
kept stations written to a temporary directory. Only the ground-evidence test reads the
committed calibration report, comparator benchmark and near-field evaluation, read-only.

Run: scripts/.venv/bin/python scripts/test_validate_zones_db.py
"""

import hashlib
import json
import math
from pathlib import Path
import sys
import tempfile
import unittest

import h3
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))

import astr_zone  # noqa: E402
import validate_zones_db as vz  # noqa: E402
from zone_release_format import RECORDS, load_profile, write_release  # noqa: E402

EDGE_CITY = ("Edge City, Testland", 10.0, 10.0)
NEAR_CITY = ("Near Miss, Testland", 20.0, 20.0)
FAR_CITY = ("Far Town, Testland", 30.0, 30.0)
POLAR_CITY = ("Polar Base", -78.0, 160.0)
DARK_CITY = ("Dark Site, Testland", 40.0, 40.0)
CITIES = (EDGE_CITY, NEAR_CITY, FAR_CITY, POLAR_CITY, DARK_CITY)


def cell(lat, lon):
    return h3.latlng_to_cell(lat, lon, 8)


def sha256(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def reading(reading_id, cell_id, r_meas, kept=True):
    return {"readingId": reading_id, "h3": cell_id, "rMeas": repr(float(r_meas)),
            "kept": "True" if kept else "False"}


class Fixture:
    """Two synthetic releases, their manifests, reference rows, stations, atlas and investigations."""

    def __init__(self, root):
        self.root = Path(root)
        self.cells = {name: cell(lat, lon) for name, lat, lon in CITIES}
        self.v2_path = self.root / "rebuilt.bin"
        self.v1_path = self.root / "legacy.bin"
        self._write_v2()
        self._write_v1()
        self.v2_manifest = self._manifest(self.v2_path, "zr-test-rebuilt-1", 2, "astr-zone-legacy-ladder-1", {
            "sources": {"vnl": {"name": "REBUILT-INPUT.tif.gz", "year": 2030, "sha256": "cd" * 32}},
            "calibration": {"supersededReport": {"path": "docs/archived-old-report.json", "sha256": "ef" * 32}},
        })
        self.v1_manifest = self._manifest(self.v1_path, vz.LEGACY_RELEASE_ID, 1, "astr-zone-legacy-thresholds-2", {
            "sources": {"vnl": {"name": "OLD-INPUT.tif.gz", "sha256": "ab" * 32}},
            "calibration": None,
        })
        self.reference = [
            {"name": name, "landmark": f"{name} landmark", "lat": lat, "lon": lon, "h3": self.cells[name]}
            for name, lat, lon in CITIES
        ]
        far_station = cell(FAR_CITY[1] + 0.045, FAR_CITY[2])  # about 5 km north of Far Town
        self.far_station = far_station
        self.readings = [
            reading("gan:1", self.cells[EDGE_CITY[0]], 0.64),           # exactly on the 0.64 edge
            reading("gan:2", self.cells[NEAR_CITY[0]], 0.70),
            reading("gan:3", self.cells[NEAR_CITY[0]], 0.70),
            reading("gan:4", self.cells[NEAR_CITY[0]], 9.0, kept=False),  # excluded reading never counts
            reading("gan:5", far_station, 3.0),
            reading("gan:6", self.cells[POLAR_CITY[0]], 0.2),           # outside coverage stays no-data
            reading("gan:7", self.cells[DARK_CITY[0]], 0.1),
        ]
        self.atlas = {EDGE_CITY[0]: 3, NEAR_CITY[0]: 4, FAR_CITY[0]: 7, POLAR_CITY[0]: 1, DARK_CITY[0]: 1}
        self.investigations = {
            "Near Miss": {"city": "Near Miss", "conclusion": {
                "cause": "coordinate placement", "failureTag": "coordinate placement", "fixableInRebuild": True,
                "fix": "Use the cited landmark in the recheck.", "uncertainty": "Atlas-derived expectation."}},
            "Far Town": {"city": "Far Town", "conclusion": {
                "cause": "unresolved", "failureTag": "cause unconfirmed", "fixableInRebuild": False,
                "fix": None, "uncertainty": "Ground data are needed."}},
        }
        self.historical = ("Near Miss", "Far Town")

    def _write_v2(self):
        rows = [(self.cells[EDGE_CITY[0]], 0.64, 0.5), (self.cells[NEAR_CITY[0]], 1.5, 2.0),
                (self.cells[FAR_CITY[0]], 30.0, 40.0)]
        records = np.zeros(len(rows), dtype=RECORDS[2])
        edges = np.asarray(load_profile("astr-zone-legacy-ladder-1")["edges"], dtype="<f4")
        for i, (cell_id, ratio, radiance) in enumerate(sorted(rows, key=lambda row: int(row[0], 16))):
            records[i]["h3"] = int(cell_id, 16)
            records[i]["r"] = np.float32(ratio)
            records[i]["radiance"] = np.float32(radiance)
            records[i]["zone"] = int(np.searchsorted(edges, np.float32(ratio), side="right")) + 1
        write_release(self.v2_path, records, 2, model_version="astr-zone-legacy-ladder-1")

    def _write_v1(self):
        rows = [(self.cells[EDGE_CITY[0]], 4, 1.0), (self.cells[NEAR_CITY[0]], 6, 10.0),
                (self.cells[FAR_CITY[0]], 7, 30.0)]
        records = np.zeros(len(rows), dtype=RECORDS[1])
        for i, (cell_id, zone, radiance) in enumerate(sorted(rows, key=lambda row: int(row[0], 16))):
            records[i]["h3"] = int(cell_id, 16)
            records[i]["zone"] = zone
            records[i]["radiance"] = np.float32(radiance)
            records[i]["sqm"] = np.float32(20.0)
        write_release(self.v1_path, records, 1)

    def _manifest(self, path, release_id, version, model, extra):
        manifest = {
            "releaseId": release_id, "schemaVersion": version, "modelVersion": model,
            "zoneScale": {"id": "astr-nine", "implicitUpperBound": 0.32},
            "format": {"magic": "ASTR", "version": version},
            "recordCount": 3, "sha256": sha256(path),
            "coverage": {"rule": "H3 cell centre latitude", "latMin": -65, "latMax": 75,
                         "absentInside": "implicit-zone-1", "outside": "missing-coverage"},
            **extra,
        }
        out = self.root / f"{release_id}.json"
        out.write_text(json.dumps(manifest), encoding="utf-8")
        return out

    def releases(self):
        return [vz.load_release(self.v2_path, self.v2_manifest), vz.load_release(self.v1_path, self.v1_manifest)]

    def build(self, created_on="2030-01-02", parity=None):
        return vz.build_recheck(
            self.releases(), self.reference, vz.kept_stations(self.readings), self.atlas, self.investigations,
            created_on=created_on, parity=vz.parity_block(None) if parity is None else parity,
            inputs={"referenceLocations": {"path": "synthetic", "sha256": "00" * 32}},
            evidence=None, historical=self.historical)


class RecheckTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.fx = Fixture(temporary.name)
        self.doc = self.fx.build()
        self.rows = {row["name"]: row for row in self.doc["rows"]}
        self.rebuilt, self.legacy = "zr-test-rebuilt-1", vz.LEGACY_RELEASE_ID

    def test_match_radius_is_a_declared_constant(self):
        self.assertEqual(vz.MATCH_RADIUS_KM, 2.0)
        self.assertTrue(vz.MATCH_RADIUS_REASON)
        self.assertEqual(self.doc["provenance"]["match"]["radiusKm"], 2.0)

    def test_rows_follow_reference_order(self):
        self.assertEqual([row["name"] for row in self.doc["rows"]], [name for name, _, _ in CITIES])

    def test_measured_r_is_median_of_kept_stations_and_edge_takes_the_upper_zone(self):
        row = self.rows[EDGE_CITY[0]]
        self.assertEqual(row["kind"], "measured")
        self.assertEqual(row["measured"]["r"], 0.64)
        self.assertEqual(row["measured"]["zone"], 3)  # r exactly on an edge belongs to the higher zone
        self.assertEqual(row["measured"]["zone"], astr_zone.zone_from_ratio(0.64))
        self.assertEqual(row["measured"]["stations"], 1)
        self.assertEqual(row["measured"]["readings"], 1)
        # The float32 0.64 stored in the v2 release is compared in float32, as the release checks do.
        self.assertEqual(row["releases"][self.rebuilt]["zone"], 3)
        self.assertEqual(row["releases"][self.rebuilt]["ladderZone"], 3)
        self.assertTrue(row["releases"][self.rebuilt]["exact"])

    def test_excluded_readings_never_count(self):
        measured = self.rows[NEAR_CITY[0]]["measured"]
        self.assertEqual(measured["readings"], 2)
        self.assertEqual(measured["r"], 0.7)
        self.assertEqual(measured["stationCells"], [self.fx.cells[NEAR_CITY[0]]])

    def test_within_one_counts_a_difference_of_exactly_one(self):
        row = self.rows[NEAR_CITY[0]]
        rebuilt = row["releases"][self.rebuilt]
        self.assertEqual((rebuilt["ladderZone"], row["measured"]["zone"]), (4, 3))
        self.assertFalse(rebuilt["exact"])
        self.assertTrue(rebuilt["withinOne"])
        self.assertTrue(row["withinOne"])
        legacy = row["releases"][self.legacy]
        self.assertEqual(legacy["ladderZone"], astr_zone.zone_from_ratio(astr_zone.legacy_ratio_from_radiance(10.0)))
        self.assertFalse(legacy["withinOne"])

    def test_v1_value_is_the_legacy_ratio_and_keeps_its_stored_zone(self):
        legacy = self.rows[EDGE_CITY[0]]["releases"][self.legacy]
        self.assertEqual(legacy["zone"], 4)
        self.assertAlmostEqual(legacy["r"], astr_zone.legacy_ratio_from_radiance(1.0), places=12)
        self.assertEqual(legacy["ladderZone"], astr_zone.zone_from_ratio(legacy["r"]))
        self.assertFalse(legacy["implicit"])

    def test_measured_mismatch_takes_the_investigation_tag_or_cause_unconfirmed(self):
        self.assertEqual(self.rows[NEAR_CITY[0]]["releases"][self.legacy]["failureTag"], "coordinate placement")
        self.assertIsNone(self.rows[EDGE_CITY[0]]["releases"][self.rebuilt]["failureTag"])
        self.assertEqual(vz.mismatch_tag(None), "cause unconfirmed")

    def test_city_without_station_in_radius_is_atlas_only_and_excluded(self):
        row = self.rows[FAR_CITY[0]]
        self.assertEqual(row["kind"], "atlas-only")
        self.assertIsNone(row["measured"])
        self.assertIsNone(row["withinOne"])
        self.assertEqual(row["atlasComparison"], {"zone": 7, "label": vz.ATLAS_LABEL, "source": vz.ATLAS_SOURCE})
        self.assertGreater(row["nearestKeptStationKm"], vz.MATCH_RADIUS_KM)
        for block in self.doc["accuracy"]:
            self.assertEqual(block["measuredCities"], 2 + 1)  # edge, near and dark; never the atlas-only city
            self.assertEqual(block["atlasOnlyCities"], 1)

    def test_radius_boundary_is_inclusive(self):
        self.assertTrue(vz.within_match(2.0, False))
        self.assertFalse(vz.within_match(2.0000001, False))
        self.assertTrue(vz.within_match(9.0, True))

    def test_city_outside_coverage_is_no_data_never_zone_one(self):
        row = self.rows[POLAR_CITY[0]]
        self.assertEqual(row["kind"], "no-data")
        self.assertEqual(row["coverage"], "outside")
        self.assertIsNone(row["measured"])  # a station in the cell does not make it measured
        for block in row["releases"].values():
            self.assertIsNone(block["zone"])
            self.assertIsNone(block["ladderZone"])
            self.assertFalse(block["implicit"])
            self.assertEqual(block["failureTag"], "no data")
        self.assertEqual(row["failureTag"], "no data")

    def test_absent_cell_inside_coverage_is_implicit_zone_one_below_the_bound(self):
        row = self.rows[DARK_CITY[0]]
        block = row["releases"][self.rebuilt]
        self.assertEqual((block["zone"], block["ladderZone"], block["implicit"]), (1, 1, True))
        self.assertIsNone(block["r"])
        self.assertEqual(block["rUpperBound"], 0.32)
        self.assertTrue(block["measuredBelowUpperBound"])
        self.assertTrue(block["exact"])

    def test_accuracy_keeps_point_interval_and_client_convention_apart(self):
        block = self.doc["accuracy"][0]
        self.assertEqual(block["releaseId"], self.rebuilt)
        self.assertEqual(block["comparisonProfile"], "astr-nine")
        self.assertEqual((block["exactMatches"], block["withinOneMatches"]), (2, 3))
        self.assertAlmostEqual(block["withinOneShare"], 1.0)
        point = block["pointPrediction"]
        self.assertEqual(point["cells"], 2)
        diffs = [astr_zone.sqm_from_ratio(float(np.float32(0.64))) - astr_zone.sqm_from_ratio(0.64),
                 astr_zone.sqm_from_ratio(float(np.float32(1.5))) - astr_zone.sqm_from_ratio(0.7)]
        self.assertAlmostEqual(point["meanMagDifference"], sum(diffs) / 2, places=12)
        self.assertAlmostEqual(point["rmseMagDifference"], math.sqrt(sum(d * d for d in diffs) / 2), places=12)
        interval = block["implicitInterval"]
        self.assertEqual((interval["cells"], interval["measuredBelowUpperBound"], interval["zoneOneMatches"]), (1, 1, 1))
        client = block["clientConvention"]
        self.assertEqual(client["cells"], 3)
        dark = astr_zone.sqm_from_ratio(0.0) - astr_zone.sqm_from_ratio(0.1)
        self.assertAlmostEqual(client["meanMagDifference"], (sum(diffs) + dark) / 3, places=12)
        self.assertEqual(block["citiesByFailureTag"], {"coordinate placement": 1})

    def test_no_measured_city_reports_zero_and_no_accuracy_figure(self):
        self.fx.readings = [row for row in self.fx.readings if row["readingId"] == "gan:5"]
        doc = self.fx.build()
        for block in doc["accuracy"]:
            self.assertEqual(block["measuredCities"], 0)
            self.assertIsNone(block["withinOneShare"])
            self.assertIsNone(block["pointPrediction"]["meanMagDifference"])
            self.assertIsNone(block["clientConvention"]["rmseMagDifference"])
            self.assertIn("no accuracy figure", block["note"])

    def test_station_ties_break_by_distance_then_reading_id(self):
        stations = [{"h3": "b", "distanceKm": 1.0, "firstReadingId": "gan:9"},
                    {"h3": "a", "distanceKm": 1.0, "firstReadingId": "gan:2"},
                    {"h3": "c", "distanceKm": 0.5, "firstReadingId": "gan:8"}]
        self.assertEqual([s["h3"] for s in vz.order_stations(stations)], ["c", "a", "b"])

    def test_investigation_outcome_fixed_or_limit(self):
        near = self.rows[NEAR_CITY[0]]["investigation"]
        self.assertEqual(near["path"], vz.INVESTIGATION_LINK)
        self.assertEqual(near["outcome"], "fixed")
        far = self.rows[FAR_CITY[0]]["investigation"]
        self.assertEqual(far["outcome"], "limit")
        self.assertEqual(far["failureTag"], "cause unconfirmed")
        self.assertIn("Ground data are needed.", far["statement"])
        self.assertEqual(self.rows[FAR_CITY[0]]["failureTag"], "cause unconfirmed")
        self.assertEqual([h["name"] for h in self.doc["historicalFailures"]], [NEAR_CITY[0], FAR_CITY[0]])
        self.assertIsNone(self.rows[EDGE_CITY[0]]["investigation"])

    def test_atlas_comparison_is_labelled_and_separate_from_accuracy(self):
        summary = self.doc["atlasComparisonSummary"]
        self.assertIn("not accuracy", summary["note"])
        self.assertNotIn("atlasComparison", json.dumps(self.doc["accuracy"]))
        self.assertEqual(summary["phase2"], None)

    def test_legacy_release_is_identified_by_manifest_and_sha_only(self):
        text = vz.render(self.doc)
        self.assertNotIn("OLD-INPUT", text)
        self.assertNotIn("archived-old-report", text)
        self.assertIn("REBUILT-INPUT.tif.gz", text)
        legacy = [r for r in self.doc["provenance"]["releases"] if r["id"] == self.legacy][0]
        self.assertNotIn("source", legacy)
        self.assertEqual(legacy["sha256"], sha256(self.fx.v1_path))

    def test_archived_reference_guard_rejects_a_leak(self):
        forbidden = vz.archived_references(self.fx.releases(), [])
        self.assertIn("docs/archived-old-report.json", forbidden)
        self.assertIn("OLD-INPUT.tif.gz", forbidden)
        vz.assert_no_archived_references(vz.render(self.doc), forbidden)
        with self.assertRaises(vz.RecheckError):
            vz.assert_no_archived_references('{"x": "docs/archived-old-report.json"}', forbidden)

    def test_manifest_hash_mismatch_is_refused(self):
        manifest = json.loads(self.fx.v2_manifest.read_text())
        manifest["sha256"] = "00" * 32
        self.fx.v2_manifest.write_text(json.dumps(manifest))
        with self.assertRaises(vz.RecheckError):
            vz.load_release(self.fx.v2_path, self.fx.v2_manifest)

    def test_two_runs_are_byte_identical(self):
        self.assertEqual(vz.render(self.fx.build()), vz.render(self.fx.build()))

    def test_parity_not_run_is_never_passed(self):
        parity = vz.parity_block(None)
        self.assertIn("it is not accuracy", parity["note"])
        self.assertTrue(parity["commands"])
        for command in parity["commands"]:
            self.assertEqual(command["status"], "not run")
            self.assertIsNone(command["exitCode"])
        self.assertEqual(vz.command_status(0, ran=True), "passed")
        self.assertEqual(vz.command_status(1, ran=True), "failed")
        self.assertEqual(vz.command_status(None, ran=False), "not run")

    def test_cli_writes_then_checks_byte_identically(self):
        out = self.fx.root / "recheck.json"
        args = ["--release", f"{self.fx.v2_path}={self.fx.v2_manifest}",
                "--release", f"{self.fx.v1_path}={self.fx.v1_manifest}",
                "--out", str(out), "--created-on", "2030-01-02"]
        context = {"reference": self.fx.reference, "readings": self.fx.readings, "atlas": self.fx.atlas,
                   "investigations": self.fx.investigations, "historical": self.fx.historical,
                   "inputs": {}, "evidence": None}
        self.assertEqual(vz.main(args, context=context), 0)
        first = out.read_bytes()
        self.assertEqual(vz.main(["--check", "--out", str(out)], context=context), 0)
        self.assertEqual(out.read_bytes(), first)
        out.write_bytes(first.replace(b'"kind": "atlas-only"', b'"kind": "measured"', 1))
        self.assertEqual(vz.main(["--check", "--out", str(out)], context=context), 1)


class GroundEvidenceTest(unittest.TestCase):
    def test_links_current_reports_and_keeps_model_results_apart(self):
        evidence = vz.ground_evidence()
        self.assertEqual(evidence["calibrationReport"]["path"], "docs/data/zones/calibration-report.json")
        self.assertEqual(evidence["comparatorBenchmark"]["path"], "docs/data/zones/comparator-benchmark.json")
        self.assertEqual(evidence["calibrationReport"]["preregistrationVersion"], 2)
        chain = evidence["releasedChainEvaluation"]
        self.assertEqual(set(chain["audited"]), {"continuousModel", "serializedDataset", "clientConvention"})
        self.assertTrue(evidence["claimScope"])
        forbidden = vz.archived_references([], vz.EVIDENCE_FILES)
        self.assertTrue(forbidden)
        vz.assert_no_archived_references(json.dumps(evidence), forbidden)


if __name__ == "__main__":
    unittest.main(verbosity=2)
