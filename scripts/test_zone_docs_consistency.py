#!/usr/bin/env python3
"""Docs-versus-artifacts consistency checks for the zone release (D-16).

Run: scripts/.venv/bin/python scripts/test_zone_docs_consistency.py

The documents that describe the live zone system must name what the committed artifacts say:
the active release in cloudflare/wrangler.toml, its manifest's identity, the schema-2 contract's
field names and error codes, the scale profile the Worker serves, and a credit for every
licence-registered ground or aerosol source. Every expected value is read from the artifacts, so
the test fails when a document drifts from them, not when the artifacts change together with it.
No network request is made.
"""

from hashlib import sha256
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / "docs/data/zones"
WRANGLER = ROOT / "cloudflare/wrangler.toml"
CONTRACT = EVIDENCE / "schema-2-contract.json"

ZONE_SPEC = ROOT / "docs/astr_zone_scale.md"
SKYGLOW = ROOT / "docs/skyglow_propagation.md"
RUNTIME = ROOT / "docs/runtime-contracts.md"
SETUP = ROOT / "docs/cloudflare_d1_setup.md"
NOTICE = ROOT / "NOTICE"
PIPELINE = ROOT / "scripts/README.md"

# Removed by plan 14-18 (D1 retirement). The current-system documents must not name them.
RETIRED_TOOLING = ("export_zones_to_sql.py", "setup_d1.sh", "LEGACY_BACKEND", "toSigned64")

# Owner direction 2026-12-11 (G-14-2): the zone reference documents state what is live and how it
# is calculated, not how the release came about. Case-insensitive substrings, shared with the
# website's check (website/scripts/check-docs.mjs JOURNEY_MARKERS plus "previous release").
JOURNEY_MARKERS = ("preregistration", "not adopted", "adoption", "ten-zone", "calibrated chain",
                   "calibrated kernel", "calibrated candidate", "historical", "supersede", "2026-06-14",
                   "D-04", "held-out", "phase 14", "previous release")
DOCUMENTS_WITHOUT_JOURNEY = (ZONE_SPEC, SKYGLOW)


def read(path):
    return path.read_text(encoding="utf-8")


def load(path):
    return json.loads(read(path))


def active_release_id():
    match = re.search(r'^ACTIVE_RELEASE\s*=\s*"([^"]+)"\s*$', read(WRANGLER), re.M)
    if not match:
        raise AssertionError("cloudflare/wrangler.toml has no ACTIVE_RELEASE")
    return match.group(1)


def active_manifest():
    return load(EVIDENCE / "releases" / f"{active_release_id()}.json")


def contract_names(contract):
    """Every schema-2 answer field, error reason, legacy field and download header name."""
    names = set()
    for answer in contract["answers"].values():
        names.update(answer["fields"])
    names.update(contract["errors"])
    names.update(contract["legacyRoute"]["fields"])
    names.add(contract["legacyRoute"]["outside"]["reason"])
    names.update(contract["download"]["identityHeaders"])
    return sorted(names)


def registered_sources():
    """(id, licence) for every licence-registered source in the ground and natural-input records."""
    rows = []
    for name in ("ground-snapshot.json", "natural-inputs.json"):
        for source in load(EVIDENCE / name)["sources"]:
            if source.get("licence"):
                rows.append((source["id"], source["licence"]))
    return rows


class ActiveReleaseNamedTest(unittest.TestCase):
    def test_active_release_is_in_the_runtime_contracts_and_the_release_guide(self):
        release = active_release_id()
        for path in (RUNTIME, SETUP, ZONE_SPEC):
            with self.subTest(path=path.name):
                self.assertIn(release, read(path))

    def test_runtime_contracts_name_the_release_cache_keys(self):
        text = read(RUNTIME)
        for key in ("zone_active_release", "zone_previous_release", "zone_explicit_v1_", "zone_<release>_<hex>"):
            with self.subTest(key=key):
                self.assertIn(key, text)


class ManifestIdentityTest(unittest.TestCase):
    def setUp(self):
        self.manifest = active_manifest()

    def test_release_guide_names_the_full_identity_of_the_active_release(self):
        text = read(SETUP)
        m = self.manifest
        values = {
            "releaseId": m["releaseId"], "sha256": m["sha256"], "r2Key": m["r2Key"], "r2Etag": m["r2Etag"],
            "modelVersion": m["modelVersion"], "zoneScale.id": m["zoneScale"]["id"],
            "indexSha256": m["indexSha256"], "crcSha256": m["crcSha256"],
            "recordCount": f"{m['recordCount']:,}", "byteSize": f"{m['byteSize']:,}",
            "sources.vnl.sha256": m["sources"]["vnl"]["sha256"],
            "derivedRasterSha256": m["sources"]["derivedRasterSha256"],
        }
        for field, value in values.items():
            with self.subTest(field=field):
                self.assertIn(str(value), text)

    def test_release_guide_links_the_preregistration_comparator_and_pilot_hashes(self):
        text = read(SETUP)
        calibration = self.manifest["calibration"]
        values = {
            "preregistrationCommit": calibration["preregistrationCommit"],
            "calibrationReportSha256": calibration["calibrationReportSha256"],
            "fallbackEvaluationSha256": calibration["fallbackEvaluationSha256"],
            "groundSnapshotSha256": calibration["groundSnapshotSha256"],
            "pilotSha256": self.manifest["build"]["pilotSha256"],
            "comparator-benchmark.json": sha256((EVIDENCE / "comparator-benchmark.json").read_bytes()).hexdigest(),
        }
        for field, value in values.items():
            with self.subTest(field=field):
                self.assertIn(value, text)

    def test_zone_spec_names_the_source_model_and_scale(self):
        # Owner direction 2026-12-11 (G-14-2): the specification describes the live release only,
        # so it no longer names the preregistration commit. The release guide still does (above).
        text = read(ZONE_SPEC)
        m = self.manifest
        for field, value in {
            "sources.vnl.name": m["sources"]["vnl"]["name"],
            "sources.vnl.year": str(m["sources"]["vnl"]["year"]),
            "modelVersion": m["modelVersion"],
            "zoneScale.id": m["zoneScale"]["id"],
        }.items():
            with self.subTest(field=field):
                self.assertIn(value, text)

    def test_zone_spec_states_the_measured_accuracy(self):
        """The accuracy figures come from the evaluation file the manifest names by hash."""
        path = EVIDENCE / "fallback-nearfield-evaluation.json"
        self.assertEqual(sha256(path.read_bytes()).hexdigest(),
                         self.manifest["calibration"]["fallbackEvaluationSha256"])
        limits = load(path)["measuredLimits"]
        interval = limits["interval95"]

        def pct(value):
            return f"{value * 100:.1f}%"

        expected = {
            "bias": f"{limits['bias']:+.3f}",
            "mae": f"{limits['mae']:.3f}",
            "rmse": f"{limits['rmse']:.3f}",
            "exact": pct(limits["exact"]),
            "withinOne": pct(limits["withinOne"]),
            "n": f"{limits['n']} stations",
            "nGroups": f"{limits['nGroups']} groups",
            "bias interval": f"{interval['bias'][0]:+.3f} to {interval['bias'][1]:+.3f}",
            "mae interval": f"{interval['mae'][0]:.3f} to {interval['mae'][1]:.3f}",
            "rmse interval": f"{interval['rmse'][0]:.3f} to {interval['rmse'][1]:.3f}",
            "exact interval": f"{pct(interval['exact'][0])} to {pct(interval['exact'][1])}",
            "withinOne interval": f"{pct(interval['withinOne'][0])} to {pct(interval['withinOne'][1])}",
        }
        for band in limits["notValidatedBands"]:
            low, high = band.split("-")
            expected[f"band {band}"] = f"zones {low} to {high}"
        text = read(ZONE_SPEC)
        for field, value in expected.items():
            with self.subTest(field=field):
                self.assertIn(value, text)

    def test_zone_spec_lists_every_edge_of_the_active_scale(self):
        text = read(ZONE_SPEC)
        for edge in self.manifest["zoneScale"]["edges"]:
            with self.subTest(edge=edge):
                self.assertIn(f"{edge:g}", text)


class ScaleProfileAgreementTest(unittest.TestCase):
    """The scale the manifest names, the Worker's profile and the calibration report agree."""

    def setUp(self):
        self.manifest = active_manifest()
        self.contract = load(CONTRACT)

    def test_worker_profile_matches_the_manifest_scale(self):
        scale = self.manifest["zoneScale"]
        profile = self.contract["models"][self.manifest["modelVersion"]]
        self.assertEqual(profile["id"], scale["id"])
        self.assertEqual(profile["edges"], scale["edges"])
        self.assertEqual(profile["edges"], sorted(profile["edges"]))
        self.assertEqual(profile["maxZone"], scale["maxZone"])
        self.assertEqual(profile["implicitUpperBound"], scale["implicitUpperBound"])
        self.assertEqual(profile["encodingVersion"], self.manifest["format"]["version"])

    def test_calibration_report_selected_the_same_scale_and_model(self):
        report = load(EVIDENCE / "calibration-report.json")
        decision = report["scaleDecision"]
        self.assertEqual(decision["profile"], self.manifest["zoneScale"]["id"])
        self.assertEqual(decision["modelVersion"], self.manifest["modelVersion"])
        self.assertEqual(decision["edges"], self.manifest["zoneScale"]["edges"])
        self.assertEqual(decision["implicitUpperBound"], self.manifest["zoneScale"]["implicitUpperBound"])
        self.assertEqual(report["preregistrationCommit"], self.manifest["calibration"]["preregistrationCommit"])
        self.assertEqual(report["adoption"]["adopted"], self.manifest["calibration"]["adopted"])
        self.assertEqual(report["adoption"]["chain"], self.manifest["calibration"]["chain"])

    def test_worker_bundle_matches_the_manifest(self):
        bundle = load(ROOT / "cloudflare/releases" / self.manifest["releaseId"] / "release.json")
        self.assertEqual(bundle["id"], self.manifest["releaseId"])
        self.assertEqual(bundle["sha256"], self.manifest["sha256"])
        self.assertEqual(bundle["count"], self.manifest["recordCount"])
        self.assertEqual(bundle["byteSize"], self.manifest["byteSize"])
        self.assertEqual(bundle["etag"], self.manifest["r2Etag"])
        self.assertEqual(bundle["modelVersion"], self.manifest["modelVersion"])
        self.assertEqual(bundle["key"], self.manifest["r2Key"])


class ContractNamesTest(unittest.TestCase):
    def test_every_contract_field_and_error_code_is_in_the_runtime_contracts(self):
        text = read(RUNTIME)
        for name in contract_names(load(CONTRACT)):
            with self.subTest(name=name):
                self.assertIn(f"`{name}`", text)

    def test_runtime_contracts_name_the_coverage_answers_and_both_downloads(self):
        text = read(RUNTIME)
        contract = load(CONTRACT)
        for value in ("`outside`", "`inside`", contract["download"]["path"],
                      contract["download"]["legacyRelease"], "schema=2&release="):
            with self.subTest(value=value):
                self.assertIn(value, text)


class AttributionTest(unittest.TestCase):
    def test_notice_credits_globe_at_night_under_cc_by(self):
        text = read(NOTICE)
        self.assertIn("Globe at Night", text)
        self.assertIn("CC BY 4.0", text)
        self.assertIn(load(EVIDENCE / "ground-snapshot.json")["attribution"], text)

    def test_notice_credits_every_licence_registered_source(self):
        text = read(NOTICE)
        sources = registered_sources()
        self.assertGreaterEqual(len(sources), 3)
        for source_id, licence in sources:
            with self.subTest(source=source_id):
                self.assertIn(source_id, text)
                self.assertIn(licence["source"], text)

    def test_notice_records_the_tess_w_decision(self):
        decision = load(EVIDENCE / "ground-snapshot.json")["sourceDecision"]
        if "tessW" in decision:
            self.assertIn("TESS-W", read(NOTICE))


class SourceVintageTest(unittest.TestCase):
    def test_no_document_names_the_removed_input_file(self):
        # The previous release's own manifest is the only place its input file is named.
        removed = load(EVIDENCE / "releases/legacy-unversioned.json")["sources"]["vnl"]["name"]
        active = active_manifest()["sources"]["vnl"]["name"]
        self.assertNotEqual(removed, active)
        for path in (ZONE_SPEC, SKYGLOW, RUNTIME, SETUP, NOTICE, PIPELINE):
            with self.subTest(path=path.name):
                self.assertNotIn(removed, read(path))

    def test_notice_names_the_active_vnl_composite(self):
        vnl = active_manifest()["sources"]["vnl"]
        text = read(NOTICE)
        self.assertIn(vnl["name"], text)
        self.assertIn(f"(VNL) v2 annual composite, {vnl['year']}", text)


class RetiredBackendTest(unittest.TestCase):
    def test_current_system_documents_do_not_name_the_removed_d1_tooling(self):
        for path in (SETUP, PIPELINE, RUNTIME):
            text = read(path)
            for name in RETIRED_TOOLING:
                with self.subTest(path=path.name, name=name):
                    self.assertNotIn(name, text)

    def test_release_guide_states_that_d1_is_retired(self):
        retirement = load(EVIDENCE / "d1-retirement.json")
        text = read(SETUP)
        self.assertIn(retirement["retiredOn"], text)
        self.assertIn(retirement["databaseStatus"], text)
        self.assertIn(retirement["database"]["name"], text)
        self.assertIn(retirement["workerVersions"]["after"], text)

    def test_release_guide_states_release_ids_are_single_use(self):
        text = read(SETUP)
        self.assertIn("single-use", text)
        self.assertIn("If-None-Match", text)

    def test_release_guide_names_the_rollback_evidence_and_every_rehearsed_version(self):
        text = read(SETUP)
        self.assertIn("docs/data/zones/rehearsal.json", text)
        for step, version in load(EVIDENCE / "rehearsal.json")["workerVersions"].items():
            with self.subTest(step=step):
                self.assertIn(version, text)


class JourneyMarkerTest(unittest.TestCase):
    """The reference documents describe the live release, not the history behind it."""

    def test_reference_documents_contain_no_journey_marker(self):
        for path in DOCUMENTS_WITHOUT_JOURNEY:
            text = read(path).lower()
            for marker in JOURNEY_MARKERS:
                with self.subTest(path=path.name, marker=marker):
                    self.assertNotIn(marker.lower(), text)

    def test_reference_documents_do_not_name_the_rollback_release(self):
        rollback = load(EVIDENCE / "releases/legacy-unversioned.json")["releaseId"]
        self.assertNotEqual(rollback, active_release_id())
        for path in DOCUMENTS_WITHOUT_JOURNEY:
            with self.subTest(path=path.name):
                self.assertNotIn(rollback, read(path))


class PipelineNotesTest(unittest.TestCase):
    def test_pipeline_section_lists_every_stage_command(self):
        text = read(PIPELINE)
        for command in ("zone_ground/acquire.py", "zone_ground/freeze.py", "zone_ground/natural_inputs.py",
                        "calibrate_zones.py prepare-raster", "calibrate_zones.py input-audit",
                        "calibrate_zones.py natural", "calibrate_zones.py feasibility", "calibrate_zones.py baseline",
                        "calibrate_zones.py validate-prereg", "calibrate_zones.py profiles",
                        "calibrate_zones.py candidate", "zone_fallback_evaluation.py",
                        "build_zone_release.py pilot", "build_zone_release.py build", "validate_zones_db.py",
                        "zone_release_compare.py", "upload_to_r2.py", "zone_release_rehearsal.py"):
            with self.subTest(command=command):
                self.assertIn(command, text)

    def test_pipeline_selects_the_raster_by_its_registered_hash(self):
        self.assertIn(active_manifest()["sources"]["vnl"]["sha256"], read(PIPELINE))


if __name__ == "__main__":
    unittest.main()
