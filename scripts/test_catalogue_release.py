#!/usr/bin/env python3
"""Tests for scripts/catalogue_release.py: the fixture build, local fake-bucket publish and verify.

Everything runs in temporary directories. Nothing here touches the repository, a network or any
hosting bucket. The Dart side consumes the same build in
test/features/catalog/data/artifacts/catalogue_release_test.dart.

Run: python3 -m unittest scripts/test_catalogue_release.py
"""

import copy
import csv
import fcntl
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import catalogue_release as release  # noqa: E402
import catalogue_release_pipeline as pipeline  # noqa: E402
import catalogue_release_publish as publication  # noqa: E402

SCRIPT = Path(release.__file__)
VECTORS = json.loads((release.ROOT / "docs/data/catalogue-release-vectors.json").read_text(encoding="utf-8"))
SEED_SOURCE = release.ROOT / "lib/features/catalog/data/repositories/catalog_repository_impl.dart"


class TempCase(unittest.TestCase):
    def setUp(self):
        self._temp = tempfile.TemporaryDirectory()
        self.addCleanup(self._temp.cleanup)
        self.root = Path(self._temp.name)

    def build(self, name="release", **kwargs):
        out = self.root / name
        manifest = release.build_fixture(out, **kwargs)
        return out, manifest


class FixtureBuild(TempCase):
    def test_the_fixture_release_verifies_and_is_deterministic(self):
        first, manifest = self.build("a")
        second, _ = self.build("b")
        self.assertEqual(release.verify_release(first)["release_id"], manifest["release_id"])
        self.assertEqual((first / "manifest.json").read_bytes(), (second / "manifest.json").read_bytes())

    def test_the_manifest_states_versions_bounds_coverage_sizes_and_sources(self):
        _, manifest = self.build()
        self.assertEqual(manifest["schema_version"], 1)
        self.assertEqual(manifest["identity_version"], 1)
        self.assertEqual(manifest["normaliser_version"], "alias-1")
        self.assertEqual(manifest["supported_client"], {"min": 1, "max": 1})
        self.assertFalse(manifest["coverage"]["complete"])
        self.assertEqual(manifest["coverage"]["packs"], [{"pack_id": "fixture-pack-1", "objects": 1}])
        self.assertEqual(manifest["sizes"]["stored_bytes"], sum(e["length"] for e in manifest["inventory"]))
        self.assertEqual(manifest["sources"][0]["fixture"], True)
        self.assertEqual(manifest["sources"][0]["cleared"], False)
        self.assertFalse(manifest["publishable"])

    def test_the_core_holds_a_seed_identity_and_the_pack_holds_an_object_the_seed_lacks(self):
        out, _ = self.build()
        seed = SEED_SOURCE.read_text(encoding="utf-8")
        self.assertIn("id: 'sirius'", seed)
        lines = (out / "core/detail.blocks").read_text(encoding="utf-8").splitlines()
        records = [json.loads(line) for line in lines]
        by_name = {r["name"]: r for r in records}
        self.assertEqual(sorted(by_name), ["Fixture Pack Object", "Sirius"])
        self.assertEqual([r["id"] for r in records], sorted(r["id"] for r in records))
        self.assertIsNone(by_name["Sirius"]["pack"])
        self.assertIn("detail", by_name["Sirius"])
        self.assertEqual(by_name["Fixture Pack Object"]["pack"], "fixture-pack-1")
        self.assertNotIn("detail", by_name["Fixture Pack Object"])
        pack = json.loads((out / "packs/fixture-pack-1/detail.blocks").read_text(encoding="utf-8"))
        self.assertEqual(pack["id"], by_name["Fixture Pack Object"]["id"])
        self.assertNotIn("fixture pack object", seed.lower())

    def test_the_pack_object_id_is_not_minted_in_the_ledger(self):
        _, manifest = self.build()
        pack_id = [o for o in release.fixture_objects() if o["pack"]][0]["id"]
        self.assertNotIn(pack_id, release.ledger_ids())

    def test_the_alias_index_is_sorted_by_namespace_then_key(self):
        out, _ = self.build()
        rows = [json.loads(line) for line in (out / "index/alias.blocks").read_text(encoding="utf-8").splitlines()]
        keys = [(r["ns"], r["key"], r["id"]) for r in rows]
        self.assertEqual(keys, sorted(keys))
        self.assertIn(("ngc", "NGC99999"), [(r["ns"], r["key"]) for r in rows])
        self.assertIn(("name", "fixture pack object"), [(r["ns"], r["key"]) for r in rows])


class Blocks(unittest.TestCase):
    def test_a_block_over_the_size_cap_is_refused_at_build_time(self):
        rows = [(f"{i:013d}", {"id": f"{i:013d}", "pad": "x" * 2000}) for i in range(40)]
        with self.assertRaises(release.ReleaseError) as caught:
            release.encode_blocks(rows, 40)
        self.assertEqual(caught.exception.reason, "block_too_large")

    def test_blocks_cover_the_file_with_contiguous_hashed_ranges(self):
        rows = [(f"k{i}", {"k": i}) for i in range(5)]
        data, blocks = release.encode_blocks(rows, 2)
        self.assertEqual([b["rows"] for b in blocks], [2, 2, 1])
        self.assertEqual(sum(b["length"] for b in blocks), len(data))
        for block in blocks:
            body = data[block["offset"]:block["offset"] + block["length"]]
            self.assertEqual(release.sha256_hex(body), block["sha256"])


class Verify(TempCase):
    def test_a_flipped_byte_in_a_block_file_is_refused(self):
        out, _ = self.build()
        target = out / "core/detail.blocks"
        data = bytearray(target.read_bytes())
        data[10] ^= 0x01
        target.write_bytes(bytes(data))
        with self.assertRaises(release.ReleaseError) as caught:
            release.verify_release(out)
        self.assertEqual(caught.exception.reason, "hash_mismatch")

    def test_a_truncated_file_is_refused_by_length(self):
        out, _ = self.build()
        target = out / "index/alias.blocks"
        target.write_bytes(target.read_bytes()[:-3])
        with self.assertRaises(release.ReleaseError) as caught:
            release.verify_release(out)
        self.assertEqual(caught.exception.reason, "length_mismatch")

    def test_a_missing_file_and_an_undeclared_file_are_refused(self):
        out, _ = self.build("missing")
        (out / "core/detail.fences.json").unlink()
        with self.assertRaises(release.ReleaseError) as missing:
            release.verify_release(out)
        self.assertEqual(missing.exception.reason, "missing_file")
        extra, _ = self.build("extra")
        (extra / "stray.txt").write_text("x", encoding="utf-8")
        with self.assertRaises(release.ReleaseError) as undeclared:
            release.verify_release(extra)
        self.assertEqual(undeclared.exception.reason, "undeclared_file")

    def test_a_manifest_naming_a_path_outside_the_release_is_refused(self):
        out, manifest = self.build()
        manifest["inventory"][0]["path"] = "../escape.blocks"
        (out / "manifest.json").write_bytes(release.canonical_bytes(manifest))
        with self.assertRaises(release.ReleaseError) as caught:
            release.verify_release(out)
        self.assertEqual(caught.exception.reason, "bad_path")


class VerifyMatchesTheReader(TempCase):
    """verify_release is the publish gate, so it refuses what the Dart reader would refuse (WR-07)."""

    def rewrite_fences(self, out, manifest, rel_path, edit):
        entry = next(e for e in manifest["inventory"] if e["path"] == rel_path)
        document = json.loads((out / rel_path).read_bytes())
        edit(document)
        data = release.canonical_bytes(document)
        (out / rel_path).write_bytes(data)
        entry["length"] = entry["installed_length"] = len(data)
        entry["sha256"] = release.sha256_hex(data)
        (out / "manifest.json").write_bytes(release.canonical_bytes(manifest))

    def assert_refused(self, edit, path="core/detail.fences.json"):
        out, manifest = self.build()
        self.rewrite_fences(out, manifest, path, edit)
        # The manifest's size totals are not what is under test; only the fence rules are.
        with mock.patch.object(release, "validate_manifest", return_value=None):
            with self.assertRaises(release.ReleaseError) as caught:
                release.verify_release(out)
        self.assertEqual(caught.exception.reason, "bad_fences")

    def test_the_built_fixture_still_verifies(self):
        out, _ = self.build()
        release.verify_release(out)

    def test_a_gap_between_blocks_is_refused(self):
        self.assert_refused(lambda d: d["blocks"][-1].__setitem__("offset", d["blocks"][-1]["offset"] + 1))

    def test_a_negative_offset_is_refused(self):
        self.assert_refused(lambda d: d["blocks"][0].__setitem__("offset", -1))

    def test_blocks_that_stop_short_of_the_file_are_refused(self):
        self.assert_refused(lambda d: d["blocks"].pop())

    def test_a_block_with_no_rows_is_refused(self):
        self.assert_refused(lambda d: d["blocks"][0].__setitem__("rows", 0))

    def test_a_row_count_that_differs_from_the_block_is_refused(self):
        self.assert_refused(lambda d: d["blocks"][0].__setitem__("rows", d["blocks"][0]["rows"] + 1))

    def test_unsorted_fences_are_refused(self):
        def swap(document):
            document["blocks"][0]["first"], document["blocks"][1]["first"] = (
                document["blocks"][1]["first"], document["blocks"][0]["first"])
        self.assert_refused(swap, "index/alias.fences.json")

    def test_the_wrong_kind_is_refused(self):
        self.assert_refused(lambda d: d.__setitem__("kind", "alias"))


class CoverageTypes(unittest.TestCase):
    def test_a_pack_count_must_be_an_int_as_the_reader_requires(self):
        with tempfile.TemporaryDirectory() as temp:
            manifest = release.build_fixture(Path(temp) / "r")
        self.assertTrue(release._coverage_ok(manifest["coverage"], manifest["packs"]))
        for bad in (True, 1.0, "1"):
            coverage = json.loads(json.dumps(manifest["coverage"]))
            packs = json.loads(json.dumps(manifest["packs"]))
            packs[0]["objects"] = 1
            coverage["packs"][0]["objects"] = bad
            self.assertFalse(release._coverage_ok(coverage, packs), repr(bad))


class LocalBucket(TempCase):
    def test_publish_writes_immutable_files_then_the_pointer(self):
        out, manifest = self.build()
        bucket = self.root / "bucket"
        pointer = release.publish_local(out, bucket, create=True)
        self.assertEqual(pointer["release_id"], manifest["release_id"])
        stored = json.loads((bucket / "pointer.json").read_text(encoding="utf-8"))
        self.assertEqual(stored, pointer)
        manifest_path = bucket / pointer["manifest_path"]
        self.assertEqual(release.sha256_file(manifest_path), pointer["manifest_sha256"])
        self.assertEqual(release.verify_release(bucket / "releases" / manifest["release_id"])["release_id"],
                         manifest["release_id"])

    def test_a_directory_without_the_marker_is_never_a_target(self):
        out, _ = self.build()
        stranger = self.root / "not-a-bucket"
        stranger.mkdir()
        with self.assertRaises(release.ReleaseError) as caught:
            release.publish_local(out, stranger)
        self.assertEqual(caught.exception.reason, "not_a_fake_bucket")
        self.assertEqual(list(stranger.iterdir()), [])

    def test_a_published_release_id_is_never_overwritten(self):
        out, _ = self.build()
        bucket = self.root / "bucket"
        release.publish_local(out, bucket, create=True)
        with self.assertRaises(release.ReleaseError) as caught:
            release.publish_local(out, bucket)
        self.assertEqual(caught.exception.reason, "release_exists")

    def test_a_corrupt_release_never_reaches_the_bucket(self):
        out, _ = self.build()
        (out / "core/detail.blocks").write_bytes(b"x")
        bucket = self.root / "bucket"
        with self.assertRaises(release.ReleaseError):
            release.publish_local(out, bucket, create=True)
        self.assertFalse(bucket.exists())


class ManifestRules(unittest.TestCase):
    def valid(self):
        with tempfile.TemporaryDirectory() as temp:
            return release.build_fixture(Path(temp) / "r")

    def test_the_built_manifest_is_accepted(self):
        self.assertIsNone(release.validate_manifest(self.valid()))

    def test_an_incompatible_client_is_refused(self):
        manifest = self.valid()
        manifest["supported_client"] = {"min": 2, "max": 3}
        self.assertEqual(release.validate_manifest(manifest), "client_incompatible")

    def test_an_unsupported_schema_is_refused(self):
        manifest = self.valid()
        manifest["schema_version"] = 2
        self.assertEqual(release.validate_manifest(manifest), "unsupported_schema")

    def test_a_bad_hash_and_a_bad_length_are_refused(self):
        manifest = self.valid()
        manifest["inventory"][0]["sha256"] = "ABC"
        self.assertEqual(release.validate_manifest(manifest), "bad_hash")
        manifest = self.valid()
        manifest["inventory"][0]["length"] = -1
        self.assertEqual(release.validate_manifest(manifest), "bad_length")


class CommandLine(TempCase):
    def run_cli(self, *args):
        return subprocess.run([sys.executable, str(SCRIPT), *args], capture_output=True, text=True, check=False)

    def test_build_publish_and_verify_through_the_command_line(self):
        out = self.root / "release"
        built = self.run_cli("build-fixture", "--out", str(out))
        self.assertEqual(built.returncode, 0, built.stderr)
        facts = json.loads(built.stdout)
        self.assertEqual(facts["release_id"], release.DEFAULT_RELEASE_ID)
        self.assertEqual(len(facts["identities"]), 2)
        bucket = self.root / "bucket"
        published = self.run_cli("publish-local", "--release", str(out), "--bucket", str(bucket),
                                 "--create-fake-bucket")
        self.assertEqual(published.returncode, 0, published.stderr)
        self.assertEqual(self.run_cli("verify", "--release", str(out)).returncode, 0)

    def test_build_fixture_takes_a_created_at(self):
        out = self.root / "release"
        built = self.run_cli("build-fixture", "--out", str(out), "--created-at", "2026-12-20T00:00:00Z")
        self.assertEqual(built.returncode, 0, built.stderr)
        manifest = json.loads((out / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["created_at"], "2026-12-20T00:00:00Z")

    def test_build_fixture_refuses_a_malformed_created_at(self):
        out = self.root / "release"
        built = self.run_cli("build-fixture", "--out", str(out), "--created-at", "yesterday")
        self.assertEqual(built.returncode, 1)
        self.assertIn("malformed", built.stderr)

    def test_a_refusal_exits_non_zero_with_a_reason(self):
        out = self.root / "release"
        self.run_cli("build-fixture", "--out", str(out))
        stranger = self.root / "stranger"
        stranger.mkdir()
        result = self.run_cli("publish-local", "--release", str(out), "--bucket", str(stranger))
        self.assertEqual(result.returncode, 1)
        self.assertIn("not_a_fake_bucket", result.stderr)


def apply_patch(document, operations):
    """Apply set/delete/append operations from the shared vectors to a deep copy of `document`."""
    document = copy.deepcopy(document)
    for operation in operations:
        path = operation["path"]
        if not path:
            document = copy.deepcopy(operation["value"])
            continue
        parent = document
        for step in path[:-1]:
            parent = parent[step]
        last = path[-1]
        if operation["op"] == "set":
            parent[last] = copy.deepcopy(operation["value"])
        elif operation["op"] == "delete":
            del parent[last]
        elif operation["op"] == "append":
            parent[last].append(copy.deepcopy(operation["value"]))
        else:
            raise AssertionError(f"unknown operation {operation['op']}")
    return document


class SharedVectors(unittest.TestCase):
    """The same file is read by test/features/catalog/data/artifacts/catalogue_release_test.dart."""

    def test_canonical_json_vectors(self):
        for case in VECTORS["canonical_json"]:
            with self.subTest(utf8=case["utf8"]):
                encoded = release.canonical_bytes(case["input"])
                self.assertEqual(encoded.decode("utf-8"), case["utf8"])
                self.assertEqual(release.sha256_hex(encoded), case["sha256"])

    def test_alias_key_vectors(self):
        for case in VECTORS["alias_keys"]:
            with self.subTest(ns=case["ns"], text=case["text"]):
                self.assertEqual(release.normalise_alias_key(case["ns"], case["text"]), case["key"])

    def test_the_same_text_in_two_namespaces_gives_two_keys(self):
        self.assertNotEqual(release.normalise_alias_key("name", "NGC 224"), release.normalise_alias_key("ngc", "NGC 224"))

    def test_path_vectors(self):
        for case in VECTORS["paths"]:
            with self.subTest(path=case["input"]):
                self.assertEqual(release.is_valid_release_path(case["input"]), case["valid"])

    def test_manifest_vectors(self):
        for case in VECTORS["manifests"]:
            with self.subTest(name=case["name"]):
                manifest = apply_patch(VECTORS["manifest_base"], case["patch"])
                self.assertEqual(release.validate_manifest(manifest, VECTORS["client_format"]), case["reason"])

    def test_cursor_vectors(self):
        context = VECTORS["cursors"]["context"]
        for case in VECTORS["cursors"]["cases"]:
            with self.subTest(name=case["name"]):
                args = (case["token"], context["release"], context["normaliser"], context["ns"], context["key"])
                if case["reason"] is None:
                    self.assertEqual(release.decode_cursor(*args), (case["block"], case["row"]))
                else:
                    with self.assertRaises(release.ReleaseError) as caught:
                        release.decode_cursor(*args)
                    self.assertEqual(caught.exception.reason, case["reason"])

    def test_a_cursor_token_names_its_release_normaliser_and_scope(self):
        encoded = VECTORS["cursors"]["encode"]
        fields = encoded["input"]
        token = release.encode_cursor(fields["release"], fields["normaliser"], fields["ns"], fields["key"],
                                      fields["block"], fields["row"])
        self.assertEqual(token, encoded["token"])
        self.assertEqual(release.canonical_bytes(fields).decode("utf-8"), encoded["json"])

    def test_the_vector_names_are_unique_and_every_refusal_has_a_reason(self):
        names = [case["name"] for case in VECTORS["manifests"]]
        self.assertEqual(len(names), len(set(names)))
        self.assertGreaterEqual(len([c for c in VECTORS["manifests"] if c["reason"]]), 40)


# ----------------------------------------------------------------------------- source pipeline

OPENNGC_HEADER = ["Name", "Type", "RA", "Dec", "Const", "MajAx", "MinAx", "PosAng", "B-Mag", "V-Mag", "J-Mag", "H-Mag",
                  "K-Mag", "SurfBr", "Hubble", "Pax", "Pm-RA", "Pm-Dec", "RadVel", "Redshift", "Cstar U-Mag",
                  "Cstar B-Mag", "Cstar V-Mag", "M", "NGC", "IC", "Cstar Names", "Identifiers", "Common names",
                  "NED notes", "OpenNGC notes", "Sources"]


def openngc_row(name, kind, ra="", dec="", const="", vmag="", m="", ngc="", ic="", identifiers="", common=""):
    row = dict.fromkeys(OPENNGC_HEADER, "")
    row.update({"Name": name, "Type": kind, "RA": ra, "Dec": dec, "Const": const, "V-Mag": vmag, "M": m, "NGC": ngc,
                "IC": ic, "Identifiers": identifiers, "Common names": common})
    return row


# Synthetic rows in the real OpenNGC shape. Dup rows point at their target through the NGC or M column.
NGC_ROWS = [
    openngc_row("NGC0224", "G", "00:42:44.35", "+41:16:08.6", "And", "3.44", m="031",
                identifiers="PGC 002557,UGC 00454", common="Andromeda Galaxy"),
    openngc_row("NGC1976", "HII", "05:35:17.30", "-05:23:28.0", "Ori", "4.0", m="042", common="Orion Nebula"),
    openngc_row("NGC0869", "OCl", "02:19:00.00", "+57:08:00.0", "Per", "3.7"),
    openngc_row("NGC9001", "G", "12:00:00.00", "+10:00:00.0", "Vir", "12.1", identifiers="PGC 0099001"),
    openngc_row("IC0010", "G", "00:20:17.34", "+59:18:13.6", "Cas", "11.8"),
    openngc_row("NGC9002", "Dup", ngc="9001"),
    openngc_row("NGC9003", "Dup", m="042"),
    openngc_row("NGC9004", "NonEx"),
]
ADDENDUM_ROWS = [openngc_row("Mel020", "OCl", "03:24:00.00", "+49:52:00.0", "Per", "1.2", common="Alpha Persei Cluster")]
OBJECT_KEYS = ["openngc:IC0010", "openngc:Mel020", "openngc:NGC0224", "openngc:NGC0869", "openngc:NGC1976",
               "openngc:NGC9001"]


def write_openngc(directory, ngc_rows=None, addendum_rows=None):
    directory = Path(directory)
    directory.mkdir(parents=True, exist_ok=True)
    for name, rows in (("NGC.csv", NGC_ROWS if ngc_rows is None else ngc_rows),
                       ("addendum.csv", ADDENDUM_ROWS if addendum_rows is None else addendum_rows)):
        with (directory / name).open("w", newline="", encoding="utf-8") as stream:
            writer = csv.DictWriter(stream, fieldnames=OPENNGC_HEADER, delimiter=";")
            writer.writeheader()
            writer.writerows(rows)


def declared_openngc():
    """Hand-written, not derived from a run: nine rows, six objects, two Dup redirects, one NonEx."""
    return {
        "format": pipeline.DECLARED_FORMAT, "schema_version": 1, "status": "approved", "source": "openngc",
        "source_release": "v20260501",
        "counts": {"raw_rows": 9, "accepted": 6, "duplicate_redirects": 2, "excluded": 1, "quarantined": 0},
        "aliases": 21,
        "membership": {
            "accepted": list(OBJECT_KEYS),
            "duplicate_redirects": {"openngc:NGC9002": "openngc:NGC9001", "openngc:NGC9003": "openngc:NGC1976"},
            "excluded": {"openngc:NGC9004": "nonexistent_in_source"},
            "quarantined": {},
        },
    }


class Interrupted(Exception):
    """Raised from a pipeline event hook to stand in for a killed process."""


class PipelineCase(TempCase):
    def inputs(self, name="inputs", **kwargs):
        write_openngc(self.root / name, **kwargs)
        return self.root / name

    def declare(self, document=None, name="declared.json"):
        path = self.root / name
        path.write_bytes(release.canonical_bytes(declared_openngc() if document is None else document))
        return path

    def config(self, inputs=None, declared=None, **kwargs):
        source = pipeline.SourceInput(source="openngc", inputs_dir=str(inputs or self.inputs()),
                                      declared_coverage=str(declared or self.declare()),
                                      **kwargs.pop("source_kwargs", {}))
        return pipeline.PipelineConfig(sources=[source], id_policy="ledger-or-fixture", **kwargs)

    def run_pipeline(self, work="work", config=None, hook=None, **kwargs):
        return pipeline.Pipeline(config or self.config(), self.root / work, on_event=hook).run(**kwargs)

    def outputs(self, result, work="work"):
        """Every byte a consumer could see: the release tree and the reconciliation report."""
        report = (self.root / work / "checkpoints/reconcile/out/reconciliation.json").read_bytes()
        return pipeline._hash_tree(result.release_dir), report


class SourcePipeline(PipelineCase):
    def test_a_clean_run_builds_a_release_that_reconciles_with_its_declared_coverage(self):
        result = self.run_pipeline()
        self.assertTrue(result.reconciled, result.report["problems"])
        self.assertEqual(result.actions, {stage: "built" for stage in pipeline.STAGES})
        manifest = release.verify_release(result.release_dir)
        self.assertEqual(manifest["content"], {"objects": 6, "aliases": 21, "packs": 1})
        self.assertEqual([p["pack_id"] for p in manifest["packs"]], ["openngc-deep-sky-1"])
        self.assertEqual([p["objects"] for p in manifest["packs"]], [4])
        self.assertFalse(manifest["coverage"]["complete"])
        self.assertFalse(manifest["publishable"])
        source = manifest["sources"][0]
        self.assertEqual((source["id"], source["fixture"], source["cleared"]), ("openngc", True, False))
        counts = result.report["sources"]["openngc"]["observed"]["counts"]
        self.assertEqual(counts, {"raw_rows": 9, "accepted": 6, "duplicate_redirects": 2, "excluded": 1, "quarantined": 0})

    def test_identities_follow_the_ledger_and_the_rest_take_deterministic_fixture_ids(self):
        result = self.run_pipeline()
        ledger_ids, names, _ = pipeline.load_ledger(release.LEDGER_PATH)
        rows = {}
        for line in (result.release_dir / "core/detail.blocks").read_text(encoding="utf-8").splitlines():
            record = json.loads(line)
            rows[record["id"]] = record
        andromeda = ledger_ids[("ngc", "NGC224")]
        self.assertEqual(rows[andromeda]["name"], names[andromeda])
        fixtures = [i for i in rows if i.startswith("1FXT")]
        self.assertEqual(len(fixtures), 4)
        self.assertEqual(len(rows), 6)
        self.assertEqual(rows[ledger_ids[("ngc", "NGC1976")]]["pack"], None)
        again = self.run_pipeline("second")
        self.assertEqual(sorted(i for i in json.loads(json.dumps(
            [json.loads(l)["id"] for l in (again.release_dir / "core/detail.blocks").read_text().splitlines()]))), sorted(rows))

    def test_a_duplicate_row_becomes_an_alias_of_its_target_and_a_nonexistent_row_leaves_no_trace(self):
        result = self.run_pipeline()
        aliases = [json.loads(l) for l in (result.release_dir / "index/alias.blocks").read_text().splitlines()]
        keys = {(a["ns"], a["key"]) for a in aliases}
        self.assertIn(("name", "ngc 9003"), keys)
        self.assertIn(("name", "ngc 9002"), keys)
        self.assertNotIn(("name", "ngc 9004"), keys)
        self.assertNotIn(("ngc", "NGC9004"), keys)

    def test_a_second_run_reuses_every_stage_and_writes_the_same_bytes(self):
        first = self.run_pipeline()
        before = self.outputs(first)
        second = self.run_pipeline()
        self.assertEqual(second.actions, {stage: "reused" for stage in pipeline.STAGES})
        self.assertEqual(self.outputs(second), before)

    def test_an_interrupted_run_resumes_to_exactly_the_clean_outputs(self):
        clean = self.outputs(self.run_pipeline("clean"), "clean")
        for index, stage in enumerate(pipeline.STAGES[:-1]):
            with self.subTest(interrupted_after=stage):
                work = f"resume-{stage}"

                def hook(event, name, stage=stage):
                    if (event, name) == ("sealed", stage):
                        raise Interrupted()

                with self.assertRaises(Interrupted):
                    self.run_pipeline(work, hook=hook)
                resumed = self.run_pipeline(work)
                expected = {name: ("reused" if position <= index else "built")
                            for position, name in enumerate(pipeline.STAGES)}
                self.assertEqual(resumed.actions, expected)
                self.assertEqual(self.outputs(resumed, work), clean)

    def test_a_stage_that_dies_before_sealing_is_rebuilt_and_its_predecessors_reused(self):
        clean = self.outputs(self.run_pipeline("clean"), "clean")

        def hook(event, name):
            if (event, name) == ("built", "build"):
                raise Interrupted()

        with self.assertRaises(Interrupted):
            self.run_pipeline("crash", hook=hook)
        self.assertFalse((self.root / "crash/checkpoints/build/marker.json").exists())
        resumed = self.run_pipeline("crash")
        self.assertEqual([resumed.actions[s] for s in pipeline.STAGES],
                         ["reused", "reused", "reused", "reused", "built", "built"])
        self.assertEqual(self.outputs(resumed, "crash"), clean)

    def test_a_missing_input_stops_at_fetch_with_no_checkpoint_and_resumes_once_supplied(self):
        inputs = self.root / "late"
        config = self.config(inputs=inputs)
        with self.assertRaises(release.ReleaseError) as caught:
            self.run_pipeline(config=config)
        self.assertEqual(caught.exception.reason, "input_missing")
        self.assertFalse((self.root / "work/checkpoints/fetch/marker.json").exists())
        write_openngc(inputs)
        self.assertTrue(self.run_pipeline(config=config).reconciled)

    def test_an_edited_checkpoint_output_is_rebuilt_and_unchanged_bytes_spare_the_later_stages(self):
        clean = self.outputs(self.run_pipeline())
        target = self.root / "work/checkpoints/normalise/out/records.jsonl"
        target.write_bytes(target.read_bytes() + b"\n")
        result = self.run_pipeline()
        self.assertEqual([result.actions[s] for s in pipeline.STAGES],
                         ["reused", "reused", "built", "reused", "reused", "reused"])
        self.assertEqual(self.outputs(result), clean)

    def test_a_changed_input_row_reruns_every_stage_that_depends_on_it(self):
        config = self.config()
        self.run_pipeline(config=config)
        changed = [dict(r) for r in NGC_ROWS]
        changed[2]["Const"] = "Cas"
        write_openngc(self.root / "inputs", ngc_rows=changed)
        result = self.run_pipeline(config=config)
        self.assertEqual(result.actions, {stage: "built" for stage in pipeline.STAGES})
        self.assertTrue(result.reconciled)

    def test_a_pin_mismatch_is_refused_before_any_row_is_read(self):
        wrong = {"NGC.csv": "0" * 64}
        with self.assertRaises(release.ReleaseError) as caught:
            self.run_pipeline(config=self.config(source_kwargs={"pins": wrong}))
        self.assertEqual(caught.exception.reason, "pin_mismatch")
        self.assertFalse((self.root / "work/checkpoints/validate").exists())

    def test_matching_pins_are_recorded_in_the_snapshot(self):
        inputs = self.inputs()
        pins = {name: release.sha256_file(inputs / name) for name in ("NGC.csv", "addendum.csv")}
        self.run_pipeline(config=self.config(inputs=inputs, source_kwargs={"pins": pins}))
        snapshot = json.loads((self.root / "work/checkpoints/fetch/out/snapshot.json").read_text())
        self.assertEqual({n: v["sha256"] for n, v in snapshot["openngc"].items()}, pins)
        self.assertTrue(all(v["pinned"] for v in snapshot["openngc"].values()))


class Reconciliation(PipelineCase):
    def changed_declaration(self, edit):
        document = declared_openngc()
        edit(document)
        return self.declare(document, "changed.json")

    def test_a_wrong_object_count_is_not_acknowledged_and_no_release_is_offered(self):
        path = self.changed_declaration(lambda d: d["counts"].update(accepted=7))
        result = self.run_pipeline(config=self.config(declared=path))
        self.assertFalse(result.reconciled)
        self.assertIsNone(result.release_dir)
        self.assertIn("count_mismatch", [p["code"] for p in result.report["problems"]])
        self.assertFalse(result.report["acknowledged"])

    def test_the_same_counts_with_the_wrong_membership_are_not_acknowledged(self):
        def swap(document):
            document["membership"]["accepted"][0] = "openngc:NGC0001"

        result = self.run_pipeline(config=self.config(declared=self.changed_declaration(swap)))
        self.assertFalse(result.reconciled)
        problem = [p for p in result.report["problems"] if p["code"] == "membership_mismatch"][0]
        self.assertEqual(problem["detail"]["set"], "accepted")
        self.assertEqual(problem["detail"]["declared_only"], ["openngc:NGC0001"])
        self.assertEqual(problem["detail"]["observed_only"], ["openngc:IC0010"])

    def test_the_declared_fingerprint_depends_only_on_the_declaration(self):
        declared = self.declare()
        fingerprint = release.sha256_file(declared)
        first = self.run_pipeline(config=self.config(declared=declared, source_kwargs={"approved_fingerprint": fingerprint}))
        self.assertTrue(first.reconciled)
        self.assertEqual(first.report["sources"]["openngc"]["declared_fingerprint"], fingerprint)
        changed = [dict(r) for r in NGC_ROWS]
        changed[2]["Const"] = "Cas"
        write_openngc(self.root / "other", ngc_rows=changed)
        second = self.run_pipeline("other-work", config=self.config(
            inputs=self.root / "other", declared=declared, source_kwargs={"approved_fingerprint": fingerprint}))
        self.assertEqual(second.report["sources"]["openngc"]["declared_fingerprint"], fingerprint)

    def test_an_edited_declaration_no_longer_matches_the_approved_fingerprint(self):
        approved = release.sha256_file(self.declare())
        path = self.changed_declaration(lambda d: d.update(source_release="v20270101"))
        result = self.run_pipeline(config=self.config(declared=path, source_kwargs={"approved_fingerprint": approved}))
        self.assertFalse(result.reconciled)
        self.assertIn("declared_changed", [p["code"] for p in result.report["problems"]])

    def test_a_missing_declaration_is_a_problem_not_a_pass(self):
        result = self.run_pipeline(config=self.config(declared=self.root / "absent.json"))
        self.assertFalse(result.reconciled)
        self.assertEqual([p["code"] for p in result.report["problems"]], ["declared_unreadable"])


class PipelineCommandLine(PipelineCase):
    def test_a_stopped_run_resumes_through_the_command_line(self):
        inputs = self.inputs()
        declared = self.declare()
        config = self.root / "config.json"
        config.write_text(json.dumps({
            "id_policy": "ledger-or-fixture",
            "sources": [{"source": "openngc", "inputs_dir": str(inputs), "declared_coverage": str(declared)}]}))
        work = self.root / "cli-work"
        script = [sys.executable, str(SCRIPT), "run", "--config", str(config), "--work", str(work)]
        stopped = subprocess.run(script + ["--stop-after", "normalise"], capture_output=True, text=True, check=False)
        self.assertEqual(stopped.returncode, 0, stopped.stderr)
        self.assertEqual(json.loads(stopped.stdout)["reconciled"], False)
        finished = subprocess.run(script, capture_output=True, text=True, check=False)
        self.assertEqual(finished.returncode, 0, finished.stderr)
        document = json.loads(finished.stdout)
        self.assertTrue(document["reconciled"])
        self.assertEqual([document["stages"][s]["action"] for s in pipeline.STAGES],
                         ["reused", "reused", "reused", "built", "built", "built"])

    def test_a_run_that_does_not_reconcile_exits_non_zero(self):
        inputs = self.inputs()
        bad = declared_openngc()
        bad["counts"]["raw_rows"] = 10
        declared = self.declare(bad)
        config = self.root / "config.json"
        config.write_text(json.dumps({
            "id_policy": "ledger-or-fixture",
            "sources": [{"source": "openngc", "inputs_dir": str(inputs), "declared_coverage": str(declared)}]}))
        result = subprocess.run([sys.executable, str(SCRIPT), "run", "--config", str(config), "--work",
                                 str(self.root / "w")], capture_output=True, text=True, check=False)
        self.assertEqual(result.returncode, 1)
        self.assertIn("did not reconcile", result.stderr)


# ----------------------------------------------------------------------------- eligible fixed-sky sources (plan 15-03 task 2)

HIP_RELEASE = "I/239 (CDS), retrieved 2026-12-06"
HIP_FILE = "bright-stars.csv"


def write_bright_stars(directory, lines):
    directory = Path(directory)
    directory.mkdir(parents=True, exist_ok=True)
    (directory / HIP_FILE).write_text("\n".join(lines) + "\n", encoding="utf-8")
    return directory


def declared_doc(source, source_release, counts, aliases, accepted, redirects=None, excluded=None, quarantined=None,
                 **extra):
    return {"format": pipeline.DECLARED_FORMAT, "schema_version": 1, "status": "approved", "source": source,
            "source_release": source_release, "counts": counts, "aliases": aliases,
            "membership": {"accepted": accepted, "duplicate_redirects": redirects or {},
                           "excluded": excluded or {}, "quarantined": quarantined or {}}, **extra}


GOOD_STARS = ["hip,ra_deg,dec_deg,vmag", "11767,37.954,89.264,1.98", "32349,101.287,-16.716,-1.44",
              "91262,279.234,38.784,0.03", "7001,12.0,20.0,5.5"]
GOOD_STAR_KEYS = ["hip:11767", "hip:32349", "hip:7001", "hip:91262"]


def declared_stars():
    return declared_doc("hipparcos-i239", HIP_RELEASE,
                        {"raw_rows": 4, "accepted": 4, "duplicate_redirects": 0, "excluded": 0, "quarantined": 0},
                        11, GOOD_STAR_KEYS)


class Attempt(PipelineCase):
    """Runs return (result, reason) so a refusal is an assertion about the reason, not a crash."""

    def attempt(self, config, work="work", hook=None):
        try:
            return pipeline.Pipeline(config, self.root / work, on_event=hook).run(), None
        except release.ReleaseError as error:
            return None, error.reason

    def source(self, source, inputs, declared, **kwargs):
        path = self.root / f"declared-{source}.json"
        path.write_bytes(release.canonical_bytes(declared))
        return pipeline.SourceInput(source=source, inputs_dir=str(inputs), declared_coverage=str(path), **kwargs)

    def stars(self, lines=None, declared=None, **kwargs):
        inputs = write_bright_stars(self.root / "stars", lines or GOOD_STARS)
        source = self.source("hipparcos-i239", inputs, declared or declared_stars(), **kwargs)
        return pipeline.PipelineConfig(sources=[source], id_policy="ledger-or-fixture")

    def needs(self, name):
        found = getattr(pipeline, name, None)
        if found is None:
            self.fail(f"pipeline.{name} does not exist yet")
        return found


class BrightStarAdapter(Attempt):
    def test_hipparcos_rows_become_star_objects_and_known_stars_keep_their_ledger_ids(self):
        result, reason = self.attempt(self.stars())
        self.assertIsNone(reason)
        self.assertTrue(result.reconciled, result.report["problems"])
        rows = {}
        for line in (result.release_dir / "core/detail.blocks").read_text(encoding="utf-8").splitlines():
            record = json.loads(line)
            rows[record["name"]] = record
        ledger_ids, names, _ = pipeline.load_ledger(release.LEDGER_PATH)
        self.assertEqual(rows["Polaris"]["id"], ledger_ids[("hip", "11767")])
        self.assertEqual(rows["HIP 7001"]["id"][:4], "1FXT")
        self.assertEqual({r["family"] for r in rows.values()}, {"star"})
        manifest = release.verify_release(result.release_dir)
        self.assertEqual(manifest["sources"][0]["id"], "hipparcos-i239")
        self.assertEqual(manifest["content"]["aliases"], 11)

    def test_each_rejected_star_row_is_quarantined_with_a_stable_key_and_a_reason(self):
        lines = ["hip,ra_deg,dec_deg,vmag", "11767,37.954,89.264,1.98", "0,10.0,10.0,3.0", "5,10.0,10.0,3.0",
                 "5,20.0,20.0,4.0", "6,360.0,10.0,3.0", "7,10.0,91.0,3.0", "8,10.0,10.0,7.2", "9,10.0,10.0,abc",
                 "12,1.0,2.0", "7001,12.0,20.0,5.5"]
        quarantined = {"line:bright-stars.csv:3": "bad_hip", "hip:5@bright-stars.csv:4": "duplicate_source_id",
                       "hip:5@bright-stars.csv:5": "duplicate_source_id", "hip:6@bright-stars.csv:6": "bad_ra",
                       "hip:7@bright-stars.csv:7": "bad_dec", "hip:8@bright-stars.csv:8": "vmag_out_of_selection",
                       "hip:9@bright-stars.csv:9": "bad_vmag", "hip:12@bright-stars.csv:10": "malformed_row"}
        declared = declared_doc("hipparcos-i239", HIP_RELEASE,
                                {"raw_rows": 10, "accepted": 2, "duplicate_redirects": 0, "excluded": 0,
                                 "quarantined": 8}, 5, ["hip:11767", "hip:7001"], quarantined=quarantined)
        result, reason = self.attempt(self.stars(lines, declared))
        self.assertIsNone(reason)
        self.assertEqual(result.report["sources"]["hipparcos-i239"]["observed"]["counts"]["quarantined"], 8)
        self.assertEqual(result.report["problems"], [])
        self.assertTrue(result.reconciled)

    def test_an_undeclared_quarantine_stops_the_release(self):
        lines = GOOD_STARS + ["8,10.0,10.0,7.2"]
        result, reason = self.attempt(self.stars(lines))
        self.assertIsNone(reason)
        self.assertFalse(result.reconciled)
        problem = [p for p in result.report["problems"] if p["code"] == "membership_mismatch"
                   and p["detail"]["set"] == "quarantined"][0]
        self.assertEqual(problem["detail"]["observed_only"], ["hip:8@bright-stars.csv:6"])

    def test_a_bad_header_an_empty_file_and_a_truncated_download_fail_the_whole_file(self):
        for name, lines, expected in (("header", ["hip,ra,dec,vmag", "1,1.0,1.0,1.0"], "bad_header"),
                                      ("empty", ["hip,ra_deg,dec_deg,vmag"], "empty_input"),
                                      ("truncated", ["hip,ra_deg,dec_deg,vmag"]
                                       + [f"{n},10.0,10.0,3.0" for n in range(1, 2001)], "truncated_download")):
            with self.subTest(name=name):
                _, reason = self.attempt(self.stars(lines), work=f"work-{name}")
                self.assertEqual(reason, expected)


class RowValidation(Attempt):
    def ngc_config(self, rows, declared):
        inputs = self.root / "ngc-inputs"
        write_openngc(inputs, ngc_rows=rows, addendum_rows=[])
        return pipeline.PipelineConfig(sources=[self.source("openngc", inputs, declared)], id_policy="ledger-or-fixture")

    def test_openngc_rows_that_break_the_source_rules_are_quarantined_not_dropped(self):
        rows = [
            openngc_row("NGC0100", "G", "10:00:00.00", "+10:00:00.0", "Vir", "11.0"),
            openngc_row("NGC0101", "XYZ", "10:00:00.00", "+10:00:00.0"),
            openngc_row("NGC0102", "G"),
            openngc_row("NGC0103", "G", "25:00:00.00", "+10:00:00.0"),
            openngc_row("NGC0104", "G", "10:00:00.00", "+95:00:00.0"),
            openngc_row("NGC0105", "G", "10:00:00.00", "+10:00:00.0", vmag="bright"),
            openngc_row("NGC0106", "G", "10:00:00.00", "+10:00:00.0"),
            openngc_row("NGC0106", "G", "11:00:00.00", "+11:00:00.0"),
            openngc_row("NGC0107", "Dup", ngc="999"),
            openngc_row("NGC0108", "G", "12:00:00.00", "+12:00:00.0"),
        ]
        quarantined = {
            "openngc:NGC0101@NGC.csv:3": "unknown_type:XYZ", "openngc:NGC0102@NGC.csv:4": "missing_coordinates",
            "openngc:NGC0103@NGC.csv:5": "bad_coordinates", "openngc:NGC0104@NGC.csv:6": "bad_coordinates",
            "openngc:NGC0105@NGC.csv:7": "bad_magnitude", "openngc:NGC0106@NGC.csv:8": "duplicate_source_id",
            "openngc:NGC0106@NGC.csv:9": "duplicate_source_id",
            "openngc:NGC0107@NGC.csv:10": "dup_target_unresolved:no real target"}
        declared = declared_doc("openngc", "v20260501",
                                {"raw_rows": 10, "accepted": 2, "duplicate_redirects": 0, "excluded": 0,
                                 "quarantined": 8}, 4, ["openngc:NGC0100", "openngc:NGC0108"], quarantined=quarantined)
        result, reason = self.attempt(self.ngc_config(rows, declared))
        self.assertIsNone(reason)
        self.assertEqual(result.report["problems"], [])
        self.assertTrue(result.reconciled)

    def test_an_alias_over_the_length_limit_is_dropped_and_counted_apart_from_the_aliases_kept(self):
        long_name = "Very " * 40 + "Long Name"
        rows = [openngc_row("NGC0100", "G", "10:00:00.00", "+10:00:00.0", "Vir", "11.0", common=long_name)]
        declared = declared_doc("openngc", "v20260501",
                                {"raw_rows": 1, "accepted": 1, "duplicate_redirects": 0, "excluded": 0,
                                 "quarantined": 0}, 1, ["openngc:NGC0100"], aliases_dropped=2)
        result, reason = self.attempt(self.ngc_config(rows, declared))
        self.assertIsNone(reason)
        self.assertTrue(result.reconciled, result.report["problems"])
        observed = result.report["sources"]["openngc"]["observed"]
        self.assertEqual((observed["aliases"], observed.get("aliases_dropped")), (1, 2))

    def test_a_shared_designation_quarantines_both_objects_and_the_redirect_that_pointed_at_one(self):
        rows = [
            openngc_row("NGC0200", "G", "10:00:00.00", "+10:00:00.0", identifiers="PGC 1234"),
            openngc_row("NGC0201", "G", "10:10:00.00", "+10:00:00.0", identifiers="PGC 1234"),
            openngc_row("NGC0202", "G", "10:20:00.00", "+10:00:00.0", common="Twin Name"),
            openngc_row("NGC0203", "Dup", ngc="0200"),
            openngc_row("NGC0204", "G", "10:30:00.00", "+10:00:00.0", common="Twin Name"),
        ]
        quarantined = {"openngc:NGC0200@NGC.csv:2": "alias_collision:pgc:PGC1234",
                       "openngc:NGC0201@NGC.csv:3": "alias_collision:pgc:PGC1234",
                       "openngc:NGC0203@NGC.csv:5": "redirect_target_unavailable"}
        declared = declared_doc("openngc", "v20260501",
                                {"raw_rows": 5, "accepted": 2, "duplicate_redirects": 0, "excluded": 0,
                                 "quarantined": 3}, 4, ["openngc:NGC0202", "openngc:NGC0204"], quarantined=quarantined)
        result, reason = self.attempt(self.ngc_config(rows, declared))
        self.assertIsNone(reason)
        self.assertEqual(result.report["problems"], [])
        self.assertTrue(result.reconciled)


class ReleaseGates(Attempt):
    def edited(self, edit, **kwargs):
        document = declared_openngc()
        edit(document)
        source = self.source("openngc", self.inputs(), document)
        for name, value in kwargs.items():
            setattr(source, name, value)
        return pipeline.PipelineConfig(sources=[source], id_policy="ledger-or-fixture")

    def codes(self, config):
        result, reason = self.attempt(config)
        self.assertIsNone(reason)
        self.assertFalse(result.reconciled)
        return [p["code"] for p in result.report["problems"]]

    def test_a_proposed_declaration_is_not_an_approval(self):
        self.assertIn("declared_not_approved", self.codes(self.edited(lambda d: d.update(status="proposed"))))

    def test_a_declaration_whose_counts_do_not_match_its_own_membership_is_inconsistent(self):
        def skew(document):
            document["counts"]["accepted"] = 7
            document["counts"]["raw_rows"] = 10

        codes = self.codes(self.edited(skew))
        self.assertIn("declared_inconsistent", codes)

    def test_a_source_release_the_matrix_no_longer_names_stops_for_review(self):
        self.assertIn("release_changed", self.codes(self.edited(lambda d: d.update(source_release="v20260101"))))

    def test_objects_that_vanish_without_a_declared_reason_stop_the_release(self):
        previous = self.root / "previous.json"
        explained = ["openngc:NGC9004", "openngc:NGC9003"]
        previous.write_text(json.dumps(OBJECT_KEYS + explained + ["openngc:GONE1"]), encoding="utf-8")
        config = self.edited(lambda d: None, previous_membership=str(previous))
        result, _ = self.attempt(config)
        problems = [p for p in result.report["problems"] if p["code"] == "unexpected_deletions"]
        self.assertTrue(problems, "no unexpected_deletions problem was reported")
        self.assertEqual(problems[0]["detail"]["unexplained"], ["openngc:GONE1"])
        self.assertFalse(result.reconciled)

    def test_an_explained_removal_and_a_generous_threshold_both_pass(self):
        previous = self.root / "previous.json"
        previous.write_text(json.dumps(OBJECT_KEYS + ["openngc:NGC9004", "openngc:NGC9003"]), encoding="utf-8")
        result, _ = self.attempt(self.edited(lambda d: None, previous_membership=str(previous)))
        self.assertTrue(result.reconciled, result.report["problems"])
        previous.write_text(json.dumps(OBJECT_KEYS + ["openngc:GONE1"]), encoding="utf-8")
        config = self.edited(lambda d: None, previous_membership=str(previous))
        config.max_deleted_fraction = 0.5
        result, _ = self.attempt(config, work="generous")
        self.assertTrue(result.reconciled, result.report["problems"])

    def test_a_release_whose_inventory_no_longer_verifies_is_not_acknowledged(self):
        config = self.edited(lambda d: None)
        error = release.ReleaseError("hash_mismatch", "core/detail.blocks")
        with mock.patch.object(release, "verify_release", side_effect=error):
            result, reason = self.attempt(config)
        self.assertIsNone(reason)
        self.assertFalse(result.reconciled)
        self.assertIn("inventory_inconsistent", [p["code"] for p in result.report["problems"]])

    def test_a_release_whose_manifest_counts_disagree_with_the_observation_is_not_acknowledged(self):
        config = self.edited(lambda d: None)
        real_verify = release.verify_release

        def lying(path):
            manifest = real_verify(path)
            manifest["content"]["objects"] += 1
            return manifest

        with mock.patch.object(release, "verify_release", side_effect=lying):
            result, _ = self.attempt(config)
        self.assertIn("inventory_inconsistent", [p["code"] for p in result.report["problems"]])


class CheckpointSeams(PipelineCase):
    """Properties of the checkpoint machinery, asserted for every stage and every dependency."""

    def test_a_failure_at_the_start_of_any_stage_leaves_no_marker_and_resumes(self):
        clean = self.outputs(self.run_pipeline("clean"), "clean")
        for stage in pipeline.STAGES:
            with self.subTest(stage=stage):
                def hook(event, name, stage=stage):
                    if (event, name) == ("start", stage):
                        raise Interrupted()

                with self.assertRaises(Interrupted):
                    self.run_pipeline(f"seam-{stage}", hook=hook)
                self.assertFalse((self.root / f"seam-{stage}/checkpoints/{stage}/marker.json").exists())
                resumed = self.run_pipeline(f"seam-{stage}")
                self.assertEqual(resumed.actions[stage], "built")
                self.assertEqual(self.outputs(resumed, f"seam-{stage}"), clean)

    def test_an_edited_output_in_any_stage_is_detected_and_rebuilt(self):
        for stage in pipeline.STAGES:
            with self.subTest(stage=stage):
                work = f"stale-{stage}"
                self.run_pipeline(work)
                victim = sorted((self.root / work / "checkpoints" / stage / "out").rglob("*.*"))[0]
                victim.write_bytes(victim.read_bytes() + b" ")
                result = self.run_pipeline(work)
                self.assertEqual(result.actions[stage], "built")
                self.assertTrue(result.reconciled)

    def test_a_marker_for_another_key_is_never_trusted(self):
        self.run_pipeline()
        marker = self.root / "work/checkpoints/validate/marker.json"
        document = json.loads(marker.read_text())
        document["key"] = "0" * 64
        marker.write_bytes(release.canonical_bytes(document))
        self.assertEqual(self.run_pipeline().actions["validate"], "built")

    def test_a_new_stage_version_rebuilds_that_stage_and_unchanged_bytes_spare_the_rest(self):
        self.run_pipeline()
        with mock.patch.dict(pipeline.STAGE_VERSIONS, {"normalise": 2}):
            result = self.run_pipeline()
        self.assertEqual([result.actions[s] for s in pipeline.STAGES],
                         ["reused", "reused", "built", "reused", "reused", "reused"])

    def test_a_changed_ledger_reruns_resolve_onward_only(self):
        config = self.config()
        self.run_pipeline(config=config)
        ledger = self.root / "ledger.jsonl"
        ledger.write_bytes(release.LEDGER_PATH.read_bytes())
        config.ledger = str(ledger)
        self.assertEqual(self.run_pipeline(config=config).actions["resolve"], "reused")  # same bytes, same key
        edited = release.LEDGER_PATH.read_bytes().replace(b'"name":"Sun"', b'"name":"Sol"', 1)
        ledger.write_bytes(edited)
        result = self.run_pipeline(config=config)
        self.assertEqual([result.actions[s] for s in pipeline.STAGES],
                         ["reused", "reused", "reused", "built", "reused", "reused"])

    def test_a_changed_block_size_or_matrix_row_reruns_build_and_reconcile_only(self):
        config = self.config()
        self.run_pipeline(config=config)
        config.rows_per_block = {"detail": 8, "alias": 16}
        result = self.run_pipeline(config=config)
        self.assertEqual([result.actions[s] for s in pipeline.STAGES],
                         ["reused", "reused", "reused", "reused", "built", "built"])
        matrix = json.loads(pipeline.MATRIX_PATH.read_text(encoding="utf-8"))
        for row in matrix["sources"]:
            if row["id"] == "openngc":
                row["attribution_text"] += " (edited)"
        path = self.root / "matrix.json"
        path.write_text(json.dumps(matrix), encoding="utf-8")
        config.matrix = str(path)
        result = self.run_pipeline(config=config)
        self.assertEqual([result.actions[s] for s in pipeline.STAGES],
                         ["reused", "reused", "reused", "reused", "built", "built"])


class SourceEligibility(Attempt):
    def matrix_with(self, source, **changes):
        matrix = json.loads(pipeline.MATRIX_PATH.read_text(encoding="utf-8"))
        for row in matrix["sources"]:
            if row["id"] == source:
                row.update(changes)
        path = self.root / "matrix.json"
        path.write_text(json.dumps(matrix), encoding="utf-8")
        return str(path)

    def real_config(self, pins=None, matrix=None):
        inputs = self.inputs()
        pins = pins if pins is not None else {n: release.sha256_file(inputs / n) for n in ("NGC.csv", "addendum.csv")}
        config = self.config(inputs=inputs, source_kwargs={"pins": pins, "run_kind": "real"})
        if matrix:
            config.matrix = matrix
        return config

    def test_a_real_run_needs_pins_that_the_adapter_approves(self):
        _, reason = self.attempt(self.real_config(pins={}), work="nopins")
        self.assertEqual(reason, "pins_required")
        _, reason = self.attempt(self.real_config(), work="unapproved")
        self.assertEqual(reason, "pin_not_approved")

    def test_a_real_run_with_approved_pins_marks_the_source_cleared_and_not_a_fixture(self):
        inputs = self.inputs()
        pins = {n: release.sha256_file(inputs / n) for n in ("NGC.csv", "addendum.csv")}
        config = self.real_config(pins=pins)
        config.id_policy = "ledger"
        with mock.patch.object(pipeline.OpenNgcAdapter, "known_pins", pins):
            result, reason = self.attempt(config)
        self.assertIsNone(reason)
        self.assertFalse(result.reconciled)  # four objects have no ledger id and are quarantined, so it stops
        source = release.verify_release(self.root / "work/checkpoints/build/out/release")["sources"][0]
        self.assertEqual((source["cleared"], source["fixture"], source["dry_run"]), (True, False, False))

    def test_a_release_holding_fixture_ids_is_never_marked_cleared_even_from_a_real_run(self):
        inputs = self.inputs()
        pins = {n: release.sha256_file(inputs / n) for n in ("NGC.csv", "addendum.csv")}
        with mock.patch.object(pipeline.OpenNgcAdapter, "known_pins", pins):
            result, reason = self.attempt(self.real_config(pins=pins))
        self.assertIsNone(reason)
        source = release.verify_release(self.root / "work/checkpoints/build/out/release")["sources"][0]
        self.assertEqual((source["cleared"], source["fixture"]), (False, True))

    def test_a_real_run_of_a_source_the_matrix_does_not_clear_is_refused(self):
        inputs = self.inputs()
        pins = {n: release.sha256_file(inputs / n) for n in ("NGC.csv", "addendum.csv")}
        matrix = self.matrix_with("openngc", rights_status="live-only-uncleared", route="live-only")
        with mock.patch.object(pipeline.OpenNgcAdapter, "known_pins", pins):
            _, reason = self.attempt(self.real_config(pins=pins, matrix=matrix))
        self.assertEqual(reason, "source_not_eligible")
        result, reason = self.attempt(self.config(matrix=matrix), work="fixture")
        self.assertIsNone(reason)

    def test_uncleared_families_have_a_declared_adapter_name_and_nothing_to_build_with(self):
        _, reason = self.attempt(pipeline.PipelineConfig(sources=[
            pipeline.SourceInput(source="pgc2003", inputs_dir=str(self.root), declared_coverage="x")]), work="pgc")
        self.assertEqual(reason, "adapter_declared_only")
        _, reason = self.attempt(pipeline.PipelineConfig(sources=[
            pipeline.SourceInput(source="nonsense", inputs_dir=str(self.root), declared_coverage="x")]), work="nope")
        self.assertEqual(reason, "unknown_source")

    def test_the_eligibility_report_keeps_eligibility_presence_terms_and_adoption_apart(self):
        report = {row["id"]: row for row in self.needs("eligibility_report")(self.root / "empty-inputs")}
        openngc, hip, athyg, pgc = (report[k] for k in ("openngc", "hipparcos-i239", "at-hyg", "pgc2003"))
        self.assertTrue(openngc["eligibility"]["eligible"])
        self.assertEqual(openngc["local_presence"]["state"], "absent")
        self.assertIn("CC-BY-SA-4.0", openngc["terms"]["stated_licence"])
        self.assertEqual(openngc["owner_adoption"]["status_label"], "prototype")
        self.assertTrue(hip["eligibility"]["eligible"])
        self.assertFalse(athyg["eligibility"]["eligible"])
        self.assertFalse(pgc["eligibility"]["eligible"])
        self.assertEqual((openngc["adapter"], pgc["adapter"]), ("implemented", "declared-only"))

    def test_local_presence_is_reported_without_changing_eligibility(self):
        inputs = self.inputs()
        pins = {n: release.sha256_file(inputs / n) for n in ("NGC.csv", "addendum.csv")}
        states = {}
        for label, approved in (("mismatch", None), ("ok", pins)):
            with mock.patch.object(pipeline.OpenNgcAdapter, "known_pins", approved or {"NGC.csv": "0" * 64,
                                                                                       "addendum.csv": "1" * 64}):
                report = {r["id"]: r for r in self.needs("eligibility_report")(inputs)}
                states[label] = (report["openngc"]["local_presence"]["state"], report["openngc"]["eligibility"]["eligible"])
        self.assertEqual(states, {"mismatch": ("present_pin_mismatch", True), "ok": ("present_pin_ok", True)})


class ProposedFiles(Attempt):
    def test_ids_are_proposed_outside_the_pipeline_and_a_rerun_keeps_them(self):
        config = self.config()
        config.id_policy = "ledger"
        result, reason = self.attempt(config)
        self.assertIsNone(reason)
        self.assertFalse(result.reconciled)
        quarantined = result.report["sources"]["openngc"]["observed"]["counts"]["quarantined"]
        self.assertEqual(quarantined, 5)  # four unminted objects and the Dup row that pointed at one of them
        propose = self.needs("propose_assignments")
        first = propose(self.root / "work", None)
        keys = sorted((a["ns"], a["key"]) for a in first["assignments"])
        self.assertEqual(keys, [("ic", "IC10"), ("ngc", "NGC869"), ("ngc", "NGC9001"), ("unknown", "MEL020")])
        again = propose(self.root / "work", first)
        self.assertEqual(again, first)
        path = self.root / "assignments.json"
        path.write_bytes(release.canonical_bytes(first))
        config.assignments = str(path)
        result, _ = self.attempt(config, work="assigned")
        self.assertTrue(result.reconciled, result.report["problems"])
        rows = [json.loads(l) for l in (result.release_dir / "core/detail.blocks").read_text().splitlines()]
        rows += [json.loads(l) for l in (result.release_dir / "packs/openngc-deep-sky-1/detail.blocks").read_text().splitlines()]
        assigned = {a["id"] for a in first["assignments"]}
        self.assertTrue(assigned <= {r["id"] for r in rows})
        self.assertFalse(any(i.startswith("1FXT") for i in {r["id"] for r in rows}))

    def test_a_declaration_proposed_from_a_run_is_not_approved_until_a_person_says_so(self):
        wrong = declared_openngc()
        wrong["counts"]["accepted"] = 7
        config = self.config(declared=self.declare(wrong))
        result, _ = self.attempt(config)
        self.assertFalse(result.reconciled)
        proposal = self.needs("propose_declaration")(self.root / "work", "openngc")
        self.assertEqual(proposal["status"], "proposed")
        self.assertEqual(proposal["counts"]["accepted"], 6)
        self.assertEqual(proposal["aliases"], 21)
        self.assertEqual(proposal["source_release"], "v20260501")
        proposed = self.declare(proposal, "proposed.json")
        result, _ = self.attempt(self.config(declared=proposed), work="proposed")
        self.assertEqual([p["code"] for p in result.report["problems"]], ["declared_not_approved"])
        proposal["status"] = "approved"
        result, _ = self.attempt(self.config(declared=self.declare(proposal, "approved.json")), work="approved")
        self.assertTrue(result.reconciled, result.report["problems"])


class TwoSources(Attempt):
    def test_openngc_and_bright_stars_build_one_reconciled_release_with_both_sources_stamped(self):
        ngc = self.source("openngc", self.inputs(), declared_openngc())
        stars = self.source("hipparcos-i239", write_bright_stars(self.root / "stars", GOOD_STARS), declared_stars())
        config = pipeline.PipelineConfig(sources=[ngc, stars], id_policy="ledger-or-fixture")
        result, reason = self.attempt(config)
        self.assertIsNone(reason)
        self.assertTrue(result.reconciled, result.report["problems"])
        manifest = release.verify_release(result.release_dir)
        self.assertEqual([s["id"] for s in manifest["sources"]], ["openngc", "hipparcos-i239"])
        self.assertEqual(manifest["content"], {"objects": 10, "aliases": 32, "packs": 1})
        self.assertEqual(manifest["coverage"]["scope"], "openngc+hipparcos-i239")


class ProposalCommands(PipelineCase):
    def run_cli(self, *args):
        return subprocess.run([sys.executable, str(SCRIPT), *args], capture_output=True, text=True, check=False)

    def test_sources_declare_and_propose_ids_through_the_command_line(self):
        listed = self.run_cli("sources", "--inputs", str(self.root / "nothing-staged"))
        self.assertEqual(listed.returncode, 0, listed.stderr)
        by_id = {row["id"]: row for row in json.loads(listed.stdout)}
        self.assertEqual(by_id["openngc"]["local_presence"]["state"], "absent")
        self.run_pipeline()
        proposal = self.root / "proposal.json"
        made = self.run_cli("declare", "--work", str(self.root / "work"), "--source", "openngc", "--out", str(proposal))
        self.assertEqual(made.returncode, 0, made.stderr)
        self.assertEqual(json.loads(proposal.read_text())["status"], "proposed")
        again = self.run_cli("declare", "--work", str(self.root / "work"), "--source", "openngc", "--out", str(proposal))
        self.assertEqual(again.returncode, 1)
        self.assertIn("output_exists", again.stderr)
        assignments = self.root / "ids.json"
        minted = self.run_cli("propose-ids", "--work", str(self.root / "work"), "--out", str(assignments))
        self.assertEqual(minted.returncode, 0, minted.stderr)
        first = assignments.read_bytes()
        self.assertEqual(self.run_cli("propose-ids", "--work", str(self.root / "work"), "--out", str(assignments)).returncode, 0)
        self.assertEqual(assignments.read_bytes(), first)

    def test_proposed_ids_are_refused_inside_the_repository(self):
        self.run_pipeline()
        inside = release.ROOT / ".catalogue-scratch-test-ids.json"
        result = self.run_cli("propose-ids", "--work", str(self.root / "work"), "--out", str(inside))
        self.assertEqual(result.returncode, 1)
        self.assertIn("inside_repository", result.stderr)
        self.assertFalse(inside.exists())


class RealSourceEvidence(unittest.TestCase):
    """Runs only when the owner has staged the pinned OpenNGC files. Otherwise it is skipped, not passed."""

    def test_the_pinned_openngc_rows_reconcile_with_the_recorded_core_probe(self):
        import os
        inputs = Path(os.environ.get("ASTR_D0_INPUTS") or "/tmp/astr-d0")
        missing = [n for n in pipeline.OpenNgcAdapter.files if not (inputs / n).is_file()]
        if missing:
            self.skipTest(f"pinned OpenNGC input not staged: {missing} under {inputs}")
        pins = pipeline.OpenNgcAdapter.known_pins
        if any(release.sha256_file(inputs / n) != pin for n, pin in pins.items()):
            self.skipTest("staged OpenNGC files do not match the recorded pins")
        recorded = json.loads((release.ROOT / "docs/data/catalogue-core-probe.json").read_text())["counts"]
        with tempfile.TemporaryDirectory() as temp:
            source = pipeline.SourceInput(source="openngc", inputs_dir=str(inputs), declared_coverage=str(Path(temp) / "x"),
                                          pins=dict(pins), run_kind="real")
            pipe = pipeline.Pipeline(pipeline.PipelineConfig(sources=[source], id_policy="ledger-or-fixture"),
                                     Path(temp) / "work")
            pipe.run(stop_after="resolve")
            records = pipeline._read_jsonl(pipe.out("resolve") / "resolved.jsonl")
        counts = pipeline.observe(records, {}, "openngc")["counts"]
        self.assertEqual(counts["raw_rows"], recorded["rows"])
        self.assertEqual(counts["excluded"], recorded["nonex"])
        self.assertEqual(sum(counts[k] for k in ("accepted", "duplicate_redirects", "quarantined")),
                         recorded["rows"] - recorded["nonex"])


# ----------------------------------------------------------------------------- plan 15-04: publication

MATRIX = pipeline.read_matrix(pipeline.MATRIX_PATH)

# A child process that publishes or rolls back and dies, with no cleanup at all, right after one persisted seam.
KILL_CHILD = """
import os, sys
sys.path.insert(0, sys.argv[1])
import catalogue_release_publish as publication
seam, op, bucket = sys.argv[2], sys.argv[3], sys.argv[4]
def hook(name):
    if name == seam:
        os._exit(137)
if op == "publish":
    publication.publish_local(sys.argv[5], bucket, on_seam=hook)
else:
    publication.rollback_local(bucket, on_seam=hook)
os._exit(0)
"""


def cleared_stamp(source="openngc", **changes):
    """The stamp a faithful build of a matrix-cleared source carries. `changes` forge single fields."""
    row = MATRIX[source]
    stamp = {"id": source, "release": row["release"], "cleared": True, "fixture": False, "dry_run": False,
             "licence": row["stated_licence"], "attribution": row["attribution_text"]}
    stamp.update(changes)
    return stamp


class PublicationCase(TempCase):
    def fixture_release(self, name, release_id):
        out = self.root / name
        release.build_fixture(out, release_id=release_id)
        return out

    def source_release(self, name, sources, release_id="source-1"):
        out = self.root / name
        release.build_release(out, release.fixture_objects(), release_id, sources=sources, scope="rights-test")
        return out

    def reconciliation(self, release_dir, name="reconciliation.json", **changes):
        manifest = json.loads((release_dir / "manifest.json").read_bytes())
        document = {"format": pipeline.RECONCILIATION_FORMAT, "schema_version": 1, "release_id": manifest["release_id"],
                    "manifest_sha256": release.sha256_file(release_dir / "manifest.json"), "acknowledged": True,
                    "problems": [], "sources": {}}
        document.update(changes)
        path = self.root / name
        path.write_bytes(release.canonical_bytes(document))
        return path

    def publish(self, release_dir, bucket=None, **options):
        return publication.publish_local(release_dir, bucket or self.root / "bucket", create=True, **options)

    def pointer_bytes(self, bucket):
        return (Path(bucket) / "pointer.json").read_bytes()

    def snapshot(self, path):
        return pipeline._hash_tree(path) if Path(path).exists() else None


class RightsGuardAtPublication(PublicationCase):
    def refused(self, release_dir, reason, bucket=None, **options):
        bucket = bucket or self.root / "bucket"
        before = self.snapshot(bucket)
        with self.assertRaises(release.ReleaseError) as caught:
            publication.publish_local(release_dir, bucket, create=True, **options)
        self.assertEqual(caught.exception.reason, reason)
        self.assertEqual(self.snapshot(bucket), before, "a refusal must write no artifact, pointer, status or lock")

    def test_the_synthetic_fixture_reaches_the_fake_bucket(self):
        pointer = self.publish(self.fixture_release("a", "rel-a"))
        self.assertEqual(pointer["release_id"], "rel-a")

    def test_a_matrix_cleared_source_publishes_with_an_acknowledged_reconciliation_for_this_manifest(self):
        out = self.source_release("src", [cleared_stamp()])
        pointer = self.publish(out, reconciliation=self.reconciliation(out))
        self.assertEqual(pointer["release_id"], "source-1")
        self.assertEqual(publication.bucket_state(self.root / "bucket")["status"]["active"]["release_id"], "source-1")

    def test_a_fixture_stamp_on_a_real_source_never_borrows_the_fixture_exemption(self):
        out = self.source_release("src", [cleared_stamp(cleared=False, fixture=True)])
        self.refused(out, "stamp_not_cleared", reconciliation=self.reconciliation(out))

    def test_an_uncleared_matrix_source_is_refused_even_when_its_stamp_claims_cleared(self):
        out = self.source_release("src", [cleared_stamp("pgc2003", licence=MATRIX["pgc2003"]["stated_licence"])])
        self.refused(out, "matrix_uncleared", reconciliation=self.reconciliation(out))

    def test_a_source_the_matrix_has_never_heard_of_is_refused(self):
        out = self.source_release("src", [{**cleared_stamp(), "id": "invented-catalogue"}])
        self.refused(out, "source_unknown", reconciliation=self.reconciliation(out))

    def test_a_source_built_release_without_its_reconciliation_is_refused_before_any_write(self):
        out = self.source_release("src", [cleared_stamp()])
        self.refused(out, "reconciliation_missing")

    def test_a_reconciliation_that_is_not_acknowledged_or_is_for_another_manifest_is_refused(self):
        out = self.source_release("src", [cleared_stamp()])
        self.refused(out, "reconciliation_not_acknowledged", reconciliation=self.reconciliation(out, acknowledged=False))
        self.refused(out, "reconciliation_not_acknowledged",
                     reconciliation=self.reconciliation(out, problems=[{"source": "openngc", "code": "x"}]))
        self.refused(out, "reconciliation_mismatch", reconciliation=self.reconciliation(out, manifest_sha256="0" * 64))
        self.refused(out, "reconciliation_mismatch", reconciliation=self.reconciliation(out, release_id="other-1"))
        self.refused(out, "reconciliation_unreadable", reconciliation=self.root / "missing.json")

    def test_a_refusal_after_an_earlier_publication_changes_nothing_in_the_bucket(self):
        bucket = self.root / "bucket"
        self.publish(self.fixture_release("a", "rel-a"), bucket)
        out = self.source_release("src", [cleared_stamp(cleared=False)])
        self.refused(out, "stamp_not_cleared", bucket=bucket, reconciliation=self.reconciliation(out))

    def test_a_corrupt_release_is_refused_by_verification_before_the_rights_guard_or_any_write(self):
        out = self.source_release("src", [cleared_stamp()])
        (out / "core/detail.blocks").write_bytes(b"x")
        self.refused(out, "length_mismatch", reconciliation=self.reconciliation(out))


class FakeBucketRehearsal(PublicationCase):
    """Local fake bucket only. Every kill is a real `os._exit` in a child process, so no finally block runs."""

    def seeded(self):
        """A, B, then a rollback: A is served, B is the previous release, three attempts have succeeded."""
        bucket = self.root / "seed"
        for name, release_id in (("a", "rel-a"), ("b", "rel-b")):
            self.publish(self.fixture_release(name, release_id), bucket)
        publication.rollback_local(bucket)
        return bucket

    def copy_of(self, seed, name):
        target = self.root / name
        shutil.copytree(seed, target)
        return target

    def kill(self, op, seam, bucket, release_dir=None):
        args = [sys.executable, "-I", "-c", KILL_CHILD, str(SCRIPT.parent), seam, op, str(bucket)]
        if release_dir is not None:
            args.append(str(release_dir))
        result = subprocess.run(args, capture_output=True, text=True, check=False)
        self.assertEqual(result.returncode, 137, f"the child was meant to die at {seam}: {result.stderr}")

    def served(self, bucket):
        return json.loads(self.pointer_bytes(bucket))["release_id"]

    def test_a_to_b_back_to_a_keeps_both_releases_and_the_pointer_follows(self):
        bucket = self.root / "bucket"
        self.publish(self.fixture_release("a", "rel-a"), bucket)
        first_pointer = self.pointer_bytes(bucket)
        self.assertEqual(publication.bucket_state(bucket)["status"]["previous"], None)
        self.publish(self.fixture_release("b", "rel-b"), bucket)
        status = publication.bucket_state(bucket)["status"]
        self.assertEqual((status["active"]["release_id"], status["previous"]["release_id"]), ("rel-b", "rel-a"))
        publication.rollback_local(bucket)
        self.assertEqual(self.pointer_bytes(bucket), first_pointer, "rolling back restores the exact pointer bytes of A")
        state = publication.bucket_state(bucket)
        status = state["status"]
        self.assertEqual((status["active"]["release_id"], status["previous"]["release_id"]), ("rel-a", "rel-b"))
        self.assertEqual((status["last_attempt"]["op"], status["last_attempt"]["outcome"], status["last_attempt"]["attempt"]),
                         ("rollback", "succeeded", 3))
        self.assertEqual((status["last_success"]["release_id"], status["last_success"]["attempt"]), ("rel-a", 3))
        self.assertFalse(status["stale"])
        self.assertTrue(state["active_verified"])
        self.assertFalse(state["needs_recovery"])
        self.assertEqual(sorted(p.name for p in (bucket / "releases").iterdir()), ["rel-a", "rel-b"])
        for release_id in ("rel-a", "rel-b"):
            release.verify_release(bucket / "releases" / release_id)
        publication.rollback_local(bucket)  # a rollback can be undone: the release switched away from is kept
        self.assertEqual(self.served(bucket), "rel-b")

    def test_a_publish_killed_before_the_pointer_moves_leaves_the_last_good_release_serving(self):
        seed = self.seeded()
        c = self.fixture_release("c", "rel-c")
        for seam in publication.PUBLISH_SEAMS[:5]:
            with self.subTest(killed_after=seam):
                bucket = self.copy_of(seed, f"bucket-{seam}")
                before = self.pointer_bytes(bucket)
                self.kill("publish", seam, bucket, c)
                self.assertEqual(self.pointer_bytes(bucket), before)
                state = publication.bucket_state(bucket)
                self.assertTrue(state["active_verified"], "the pointer must still name a verified release")
                status = state["status"]
                self.assertEqual((status["active"]["release_id"], status["previous"]["release_id"]), ("rel-a", "rel-b"))
                self.assertEqual(status["last_success"]["attempt"], 3)
                if seam == "locked":  # nothing had been recorded yet
                    self.assertEqual((status["last_attempt"]["attempt"], status["stale"]), (3, False))
                else:
                    self.assertEqual((status["last_attempt"]["attempt"], status["last_attempt"]["release_id"],
                                      status["last_attempt"]["outcome"]), (4, "rel-c", "interrupted"))
                    self.assertTrue(status["stale"], "the newest attempt did not succeed, so users hold the last good release")
                    self.assertTrue(state["needs_recovery"])
                # the dead writer's lock is gone with it: the same publication simply runs again
                self.publish(c, bucket)
                after = publication.bucket_state(bucket)
                self.assertEqual((self.served(bucket), after["status"]["previous"]["release_id"]), ("rel-c", "rel-a"))
                self.assertEqual(after["status"]["last_attempt"]["outcome"], "succeeded")
                self.assertFalse(after["status"]["stale"])
                self.assertTrue(after["active_verified"])
                self.assertFalse(after["needs_recovery"])

    def test_a_publish_killed_after_the_pointer_moves_is_matched_to_the_pointer_by_release_and_attempt(self):
        seed = self.seeded()
        c = self.fixture_release("c", "rel-c")
        for seam in publication.PUBLISH_SEAMS[5:]:
            with self.subTest(killed_after=seam):
                bucket = self.copy_of(seed, f"bucket-{seam}")
                self.kill("publish", seam, bucket, c)
                self.assertEqual(self.served(bucket), "rel-c")
                state = publication.bucket_state(bucket)
                status = state["status"]
                self.assertTrue(state["active_verified"])
                self.assertEqual((status["active"]["release_id"], status["previous"]["release_id"]), ("rel-c", "rel-a"))
                self.assertEqual((status["last_success"]["release_id"], status["last_success"]["attempt"],
                                  status["last_success"]["op"]), ("rel-c", 4, "publish"))
                self.assertEqual((status["last_attempt"]["outcome"], status["stale"]), ("succeeded", False))
                self.assertEqual(state["needs_recovery"], seam != "intent_cleared")
                settled = publication.recover_local(bucket)
                self.assertEqual(settled, status)
                self.assertFalse(publication.bucket_state(bucket)["needs_recovery"])
                self.assertEqual(sorted(p.name for p in (bucket / "releases").iterdir()), ["rel-a", "rel-b", "rel-c"])

    def test_a_rollback_killed_at_any_seam_leaves_a_served_verified_release_and_a_truthful_status(self):
        bucket_ab = self.root / "ab"
        for name, release_id in (("a", "rel-a"), ("b", "rel-b")):
            self.publish(self.fixture_release(name, release_id), bucket_ab)
        for seam in publication.ROLLBACK_SEAMS:
            with self.subTest(killed_after=seam):
                bucket = self.copy_of(bucket_ab, f"rollback-{seam}")
                self.kill("rollback", seam, bucket)
                state = publication.bucket_state(bucket)
                status = state["status"]
                self.assertTrue(state["active_verified"])
                moved = seam in ("pointer_replaced", "status_recorded", "intent_cleared")
                self.assertEqual(self.served(bucket), "rel-a" if moved else "rel-b")
                self.assertEqual(status["active"]["release_id"], "rel-a" if moved else "rel-b")
                if moved:
                    self.assertEqual((status["previous"]["release_id"], status["last_success"]["op"]), ("rel-b", "rollback"))
                    self.assertFalse(status["stale"])
                elif seam == "attempt_recorded":
                    self.assertEqual((status["last_attempt"]["outcome"], status["stale"]), ("interrupted", True))
                    self.assertEqual(status["last_success"]["attempt"], 2)

    def test_a_copy_that_fails_verification_is_recorded_as_failed_and_leaves_no_staging_or_release(self):
        bucket = self.seeded()
        before = self.pointer_bytes(bucket)
        c = self.fixture_release("c", "rel-c")

        def corrupt(seam):
            if seam == "staged":
                staged = bucket / "releases/.rel-c.partial"
                (staged / "core/detail.blocks").write_bytes(b"x")

        with self.assertRaises(release.ReleaseError) as caught:
            publication.publish_local(c, bucket, on_seam=corrupt)
        self.assertEqual(caught.exception.reason, "length_mismatch")
        self.assertEqual(self.pointer_bytes(bucket), before)
        self.assertFalse((bucket / "releases/.rel-c.partial").exists())
        self.assertFalse((bucket / "releases/rel-c").exists())
        self.assertFalse((bucket / "intent.json").exists())
        status = publication.bucket_state(bucket)["status"]
        self.assertEqual((status["last_attempt"]["outcome"], status["last_attempt"]["reason"], status["last_attempt"]["attempt"]),
                         ("failed", "length_mismatch", 4))
        self.assertEqual((status["last_success"]["attempt"], status["stale"], status["active"]["release_id"]), (3, True, "rel-a"))

    def test_an_upstream_build_failure_keeps_the_last_good_release_and_turns_the_status_stale(self):
        bucket = self.root / "bucket"
        self.publish(self.fixture_release("a", "rel-a"), bucket)
        before = self.pointer_bytes(bucket)
        status = publication.record_failed_build(bucket, "rel-b", "upstream_unavailable")
        self.assertEqual(self.pointer_bytes(bucket), before)
        self.assertEqual((status["last_attempt"]["op"], status["last_attempt"]["outcome"], status["last_attempt"]["release_id"],
                          status["last_attempt"]["attempt"]), ("build", "failed", "rel-b", 2))
        self.assertEqual((status["last_success"]["release_id"], status["last_success"]["attempt"], status["stale"]),
                         ("rel-a", 1, True))
        self.publish(self.fixture_release("b", "rel-b"), bucket)
        after = publication.bucket_state(bucket)["status"]
        self.assertEqual((after["last_attempt"]["attempt"], after["last_attempt"]["outcome"], after["stale"]), (3, "succeeded", False))

    def test_a_second_writer_is_turned_away_and_the_bucket_is_untouched(self):
        bucket = self.root / "bucket"
        self.publish(self.fixture_release("a", "rel-a"), bucket)
        b = self.fixture_release("b", "rel-b")
        before = self.snapshot(bucket)
        with open(bucket / ".writer.lock", "a+b") as held:
            fcntl.flock(held, fcntl.LOCK_EX | fcntl.LOCK_NB)
            with self.assertRaises(release.ReleaseError) as caught:
                publication.publish_local(b, bucket)
            self.assertEqual(caught.exception.reason, "writer_busy")
            with self.assertRaises(release.ReleaseError) as caught:
                publication.rollback_local(bucket)
            self.assertEqual(caught.exception.reason, "writer_busy")
        self.assertEqual(self.snapshot(bucket), before)
        self.publish(b, bucket)
        self.assertEqual(self.served(bucket), "rel-b")

    def test_a_different_release_under_a_published_id_is_never_written_over(self):
        bucket = self.root / "bucket"
        self.publish(self.fixture_release("a", "rel-a"), bucket)
        other = self.root / "other"
        release.build_fixture(other, release_id="rel-a", created_at="2027-01-01T00:00:00Z")
        before = self.snapshot(bucket)
        with self.assertRaises(release.ReleaseError) as caught:
            publication.publish_local(other, bucket)
        self.assertEqual(caught.exception.reason, "release_exists")
        self.assertEqual(self.snapshot(bucket), before)
        with self.assertRaises(release.ReleaseError) as caught:  # nor the identical one, which is already served
            publication.publish_local(self.root / "a", bucket)
        self.assertEqual(caught.exception.reason, "release_exists")

    def test_an_unreferenced_leftover_that_is_not_identical_blocks_publication_instead_of_being_overwritten(self):
        bucket = self.root / "bucket"
        self.publish(self.fixture_release("a", "rel-a"), bucket)
        shutil.copytree(self.fixture_release("x", "rel-c"), bucket / "releases/rel-c")
        different = self.root / "different"
        release.build_fixture(different, release_id="rel-c", created_at="2027-01-01T00:00:00Z")
        with self.assertRaises(release.ReleaseError) as caught:
            publication.publish_local(different, bucket)
        self.assertEqual(caught.exception.reason, "release_exists")
        self.assertEqual(release.sha256_file(bucket / "releases/rel-c/manifest.json"),
                         release.sha256_file(self.root / "x/manifest.json"))

    def test_a_bucket_written_before_there_was_a_status_file_is_adopted_not_trusted_away(self):
        bucket = self.root / "legacy"
        a = self.fixture_release("a", "rel-a")
        (bucket / "releases").mkdir(parents=True)
        (bucket / ".fake-bucket").write_text("x", encoding="utf-8")
        shutil.copytree(a, bucket / "releases/rel-a")
        manifest_bytes = (a / "manifest.json").read_bytes()
        (bucket / "pointer.json").write_bytes(release.canonical_bytes(publication.pointer_document(
            {"release_id": "rel-a", "manifest_sha256": release.sha256_hex(manifest_bytes)})))
        state = publication.bucket_state(bucket)
        self.assertEqual((state["status"]["active"]["release_id"], state["status"]["last_success"]["op"]), ("rel-a", "adopted"))
        self.assertTrue(state["needs_recovery"])
        self.publish(self.fixture_release("b", "rel-b"), bucket)
        status = publication.bucket_state(bucket)["status"]
        self.assertEqual((status["active"]["release_id"], status["previous"]["release_id"], status["last_attempt"]["attempt"]),
                         ("rel-b", "rel-a", 1))
        with self.assertRaises(release.ReleaseError) as caught:  # the adopted release counts as held
            publication.publish_local(a, bucket)
        self.assertEqual(caught.exception.reason, "release_exists")

    def test_a_rollback_with_no_target_or_a_damaged_target_refuses_and_writes_nothing(self):
        bucket = self.root / "bucket"
        self.publish(self.fixture_release("a", "rel-a"), bucket)
        before = self.snapshot(bucket)
        with self.assertRaises(release.ReleaseError) as caught:
            publication.rollback_local(bucket)
        self.assertEqual(caught.exception.reason, "no_rollback_target")
        self.assertEqual(self.snapshot(bucket), before)
        self.publish(self.fixture_release("b", "rel-b"), bucket)
        (bucket / "releases/rel-a/core/detail.blocks").write_bytes(b"x")
        before = self.snapshot(bucket)
        with self.assertRaises(release.ReleaseError) as caught:
            publication.rollback_local(bucket)
        self.assertEqual(caught.exception.reason, "rollback_target_unverified")
        self.assertEqual(self.snapshot(bucket), before)
        self.assertEqual(self.served(bucket), "rel-b")

    def test_a_directory_without_the_marker_is_never_rolled_back_or_inspected(self):
        stranger = self.root / "stranger"
        stranger.mkdir()
        for call in (publication.rollback_local, publication.bucket_state, publication.recover_local):
            with self.assertRaises(release.ReleaseError) as caught:
                call(stranger)
            self.assertEqual(caught.exception.reason, "not_a_fake_bucket")
        self.assertEqual(list(stranger.iterdir()), [])


class BucketCommandLine(PublicationCase):
    def run_cli(self, *args):
        return subprocess.run([sys.executable, str(SCRIPT), *args], capture_output=True, text=True, check=False)

    def test_publish_rollback_and_status_through_the_command_line(self):
        bucket = self.root / "bucket"
        for name, release_id in (("a", "rel-a"), ("b", "rel-b")):
            out = self.fixture_release(name, release_id)
            self.assertEqual(self.run_cli("publish-local", "--release", str(out), "--bucket", str(bucket),
                                          "--create-fake-bucket").returncode, 0)
        rolled = self.run_cli("rollback-local", "--bucket", str(bucket))
        self.assertEqual(rolled.returncode, 0, rolled.stderr)
        self.assertEqual(json.loads(rolled.stdout)["release_id"], "rel-a")
        status = json.loads(self.run_cli("bucket-status", "--bucket", str(bucket)).stdout)
        self.assertEqual((status["pointer"]["release_id"], status["status"]["previous"]["release_id"], status["active_verified"]),
                         ("rel-a", "rel-b", True))

    def test_a_rights_refusal_exits_non_zero_with_the_reason_and_writes_nothing(self):
        out = self.root / "src"
        release.build_release(out, release.fixture_objects(), "source-1", sources=[cleared_stamp(dry_run=True)], scope="x")
        bucket = self.root / "bucket"
        result = self.run_cli("publish-local", "--release", str(out), "--bucket", str(bucket), "--create-fake-bucket")
        self.assertEqual(result.returncode, 1)
        self.assertIn("stamp_dry_run", result.stderr)
        self.assertFalse(bucket.exists())

    def test_a_pipeline_failure_is_a_refusal_not_a_traceback(self):
        config = self.root / "config.json"
        config.write_text(json.dumps({"id_policy": "ledger-or-fixture", "sources": [
            {"source": "openngc", "inputs_dir": "nowhere", "declared_coverage": "declared.json"}]}), encoding="utf-8")
        result = self.run_cli("run", "--config", str(config), "--work", str(self.root / "work"))
        self.assertEqual(result.returncode, 1)
        self.assertIn("refused: input_missing", result.stderr)
        self.assertNotIn("Traceback", result.stderr)

# ----------------------------------------------------------------------------- plan 15-04: scratch dry runs

SAMPLE_HEADER = "key,name,family,ra_deg,dec_deg,magnitude"
SAMPLE_ROWS = ["QX-1,Quillon One,star,10.5,20.25,3.2", "QX-2,Quillon Two,deepSky,200.0,-45.5,11.8",
               "QX-3,Quillon Three,star,359.99,89.5,"]
METRIC_KEYS = {"format", "kind", "real_source_evidence", "dry_run", "input", "counts", "bytes", "elapsed_seconds"}


class ScratchCase(PublicationCase):
    def needs(self, name):
        found = getattr(publication, name, None)
        if found is None:
            self.fail(f"publication.{name} does not exist yet")
        return found

    def repo(self, name="repo", ignore=True):
        """A throwaway git repository, ignoring the scratch root unless told not to."""
        repo = self.root / name
        repo.mkdir()
        subprocess.run(["git", "init", "-q"], cwd=repo, check=True)
        if ignore:
            (repo / ".gitignore").write_text(".catalogue-scratch/\n", encoding="utf-8")
        return repo

    def samples(self, lines=None, header=SAMPLE_HEADER, name="samples.csv"):
        path = self.root / name
        path.write_text("\n".join([header, *(SAMPLE_ROWS if lines is None else lines)]) + "\n", encoding="utf-8")
        return path

    def dry(self, repo, name="run", **kwargs):
        return self.needs("dry_run")(name, repo_root=repo, **kwargs)

    def refused_with(self, reason, call, *args, **kwargs):
        with self.assertRaises(release.ReleaseError) as caught:
            call(*args, **kwargs)
        self.assertEqual(caught.exception.reason, reason)


class ScratchRoot(ScratchCase):
    def test_git_ignores_the_scratch_root_of_this_repository(self):
        result = subprocess.run(["git", "check-ignore", "-q", ".catalogue-scratch/fixture/manifest.json"],
                                cwd=release.ROOT, check=False)
        self.assertEqual(result.returncode, 0, "the scratch root must be gitignored in this repository")
        self.assertTrue(self.needs("scratch_is_ignored")(release.ROOT))

    def test_a_scratch_root_git_does_not_ignore_is_refused_and_nothing_is_created(self):
        repo = self.repo(ignore=False)
        self.refused_with("scratch_not_ignored", self.needs("scratch_root"), repo)
        self.assertFalse((repo / ".catalogue-scratch").exists())
        plain = self.root / "not-a-repository"
        plain.mkdir()
        self.refused_with("scratch_not_ignored", self.needs("scratch_root"), plain)
        self.assertEqual(list(plain.iterdir()), [])

    def test_a_scratch_root_that_is_a_symlink_is_refused(self):
        repo = self.repo()
        outside = self.root / "elsewhere"
        outside.mkdir()
        (repo / ".catalogue-scratch").symlink_to(outside, target_is_directory=True)
        self.refused_with("scratch_unsafe", self.needs("scratch_root"), repo)
        self.refused_with("scratch_unsafe", self.dry, repo, synthetic_rows=5)
        self.assertEqual(list(outside.iterdir()), [])

    def test_a_run_name_cannot_traverse_or_hide(self):
        repo = self.repo()
        for name in ("../escape", "a/b", "..", ".", "", ".hidden", "x\\y", "has space", "/abs", None):
            with self.subTest(name=name):
                self.refused_with("bad_scratch_name", self.dry, repo, name=name, synthetic_rows=5)
        self.assertEqual(sorted(p.name for p in self.root.iterdir() if p.name != "repo"), [])

    def test_a_run_directory_that_is_a_symlink_is_never_followed(self):
        repo = self.repo()
        outside = self.root / "elsewhere"
        outside.mkdir()
        (outside / "keep.txt").write_text("keep", encoding="utf-8")
        scratch = self.needs("scratch_root")(repo)
        (scratch / "run").symlink_to(outside, target_is_directory=True)
        self.refused_with("scratch_unsafe", self.dry, repo, synthetic_rows=5)
        self.refused_with("scratch_unsafe", self.dry, repo, synthetic_rows=5, replace=True)
        self.assertEqual([p.name for p in outside.iterdir()], ["keep.txt"])

    def test_an_earlier_run_is_kept_unless_replacement_is_asked_for_and_only_our_own_output_is_replaced(self):
        repo = self.repo()
        self.dry(repo, synthetic_rows=5)
        self.refused_with("scratch_exists", self.dry, repo, synthetic_rows=5)
        self.dry(repo, synthetic_rows=7, replace=True)
        stranger = repo / ".catalogue-scratch/stranger"
        stranger.mkdir()
        (stranger / "notes.txt").write_text("not a dry run", encoding="utf-8")
        self.refused_with("scratch_unsafe", self.dry, repo, name="stranger", synthetic_rows=5, replace=True)
        self.assertEqual((stranger / "notes.txt").read_text(encoding="utf-8"), "not a dry run")


class DryRun(ScratchCase):
    def test_a_synthetic_dry_run_is_stamped_dry_run_and_uncleared_inside_the_scratch_root(self):
        repo = self.repo()
        metrics = self.dry(repo, synthetic_rows=70)
        out = repo / ".catalogue-scratch/run"
        manifest = release.verify_release(out / "release")
        self.assertEqual(len(manifest["sources"]), 1)
        stamp = manifest["sources"][0]
        self.assertEqual((stamp["id"], stamp["dry_run"], stamp["cleared"], stamp["fixture"]), ("scale-sample", True, False, False))
        self.assertFalse(manifest["publishable"])
        self.assertEqual(manifest["coverage"]["complete"], False)
        self.assertTrue((out / ".dry-run").is_file())
        self.assertEqual((metrics["counts"]["objects"], metrics["counts"]["aliases"]), (70, 140))
        self.assertEqual(sorted(p.name for p in out.iterdir() if p.name != ".dry-run"), ["metrics.json", "release"])

    def test_a_dry_run_leaves_nothing_tracked_untracked_or_staged(self):
        repo = self.repo()
        subprocess.run(["git", "add", ".gitignore"], cwd=repo, check=True)
        self.dry(repo, synthetic_rows=40)
        status = subprocess.run(["git", "status", "--porcelain"], cwd=repo, capture_output=True, text=True, check=True)
        self.assertEqual(status.stdout.strip(), "A  .gitignore")
        ignored = subprocess.run(["git", "status", "--porcelain", "--ignored"], cwd=repo, capture_output=True, text=True, check=True)
        self.assertIn("!! .catalogue-scratch/", ignored.stdout)

    def test_the_metrics_are_aggregates_only_and_say_they_are_not_source_evidence(self):
        repo = self.repo()
        metrics = self.dry(repo, samples=self.samples())
        self.assertEqual(set(metrics), METRIC_KEYS)
        self.assertEqual((metrics["kind"], metrics["real_source_evidence"], metrics["dry_run"]), ("scratch", False, True))
        self.assertEqual(metrics["input"]["kind"], "local_sample")
        self.assertEqual(metrics["input"]["rows"], 3)
        self.assertEqual((metrics["counts"]["objects"], metrics["counts"]["aliases"]), (3, 6))
        manifest = json.loads((repo / ".catalogue-scratch/run/release/manifest.json").read_bytes())
        self.assertEqual((metrics["bytes"]["stored"], metrics["bytes"]["installed"]),
                         (manifest["sizes"]["stored_bytes"], manifest["sizes"]["installed_bytes"]))
        self.assertTrue(all(isinstance(v, (int, float)) and v >= 0 for v in metrics["elapsed_seconds"].values()))
        text = (repo / ".catalogue-scratch/run/metrics.json").read_text(encoding="utf-8")
        self.assertEqual(json.loads(text), metrics)
        for row in SAMPLE_ROWS:
            for cell in row.split(",")[:2]:
                self.assertNotIn(cell, text, "metrics must hold no row content")
        self.assertNotIn(str(self.root), text, "metrics must hold no local path")
        self.assertFalse((repo / ".catalogue-scratch/run/reconciliation.json").exists())

    def test_the_same_rows_give_byte_identical_release_files_whatever_the_clock_says(self):
        repo = self.repo()
        self.dry(repo, name="one", synthetic_rows=50)
        first = pipeline._hash_tree(repo / ".catalogue-scratch/one/release")
        self.dry(repo, name="one", synthetic_rows=50, replace=True)
        self.assertEqual(pipeline._hash_tree(repo / ".catalogue-scratch/one/release"), first)

    def test_a_sample_row_that_breaks_the_contract_fails_the_whole_dry_run_before_any_output(self):
        repo = self.repo()
        bad = {
            "wrong header": (None, "key,name,family,ra,dec,mag"),
            "no rows": ([], SAMPLE_HEADER),
            "duplicate key": (["K1,One,star,1,1,1", "K1,Two,star,2,2,2"], SAMPLE_HEADER),
            "empty name": (["K1,,star,1,1,1"], SAMPLE_HEADER),
            "unknown family": (["K1,One,galaxy-ish,1,1,1"], SAMPLE_HEADER),
            "ra out of range": (["K1,One,star,360,1,1"], SAMPLE_HEADER),
            "dec out of range": (["K1,One,star,1,90.5,1"], SAMPLE_HEADER),
            "bad magnitude": (["K1,One,star,1,1,bright"], SAMPLE_HEADER),
            "short row": (["K1,One,star"], SAMPLE_HEADER),
        }
        for label, (lines, header) in bad.items():
            with self.subTest(label):
                path = self.samples(lines=lines if lines is not None else SAMPLE_ROWS, header=header)
                self.refused_with("bad_sample", self.dry, repo, name=f"bad-{label.replace(' ', '-')}", samples=path)
        scratch = repo / ".catalogue-scratch"
        self.assertEqual(sorted(p.name for p in scratch.iterdir()) if scratch.exists() else [], [])

    def test_exactly_one_input_is_required(self):
        repo = self.repo()
        self.refused_with("bad_dry_run", self.dry, repo)
        self.refused_with("bad_dry_run", self.dry, repo, samples=self.samples(), synthetic_rows=5)
        self.refused_with("bad_dry_run", self.dry, repo, synthetic_rows=0)

    def test_the_scale_contract_adopts_no_uncleared_family_and_adds_no_pipeline_adapter(self):
        self.assertEqual(sorted(pipeline.ADAPTERS), ["hipparcos-i239", "openngc"])
        self.assertNotIn("scale-sample", pipeline.read_matrix(pipeline.MATRIX_PATH))
        self.assertEqual(tuple(self.needs("SAMPLE_COLUMNS")), ("key", "name", "family", "ra_deg", "dec_deg", "magnitude"))

    def test_the_command_line_refuses_a_bad_name_without_writing_and_requires_an_input(self):
        run = lambda *a: subprocess.run([sys.executable, str(SCRIPT), "dry-run", *a], capture_output=True, text=True, check=False)
        result = run("--name", "../escape", "--synthetic-rows", "5")
        self.assertEqual(result.returncode, 1)
        self.assertIn("bad_scratch_name", result.stderr)
        result = run("--name", "no-input")
        self.assertEqual(result.returncode, 1)
        self.assertIn("bad_dry_run", result.stderr)
        self.assertFalse((release.ROOT / ".catalogue-scratch/no-input").exists())


class ForbiddenManifestVariants(ScratchCase):
    """Publication refuses every way a release can claim more than the matrix and its own build allow."""

    def refused(self, out, reason, **options):
        bucket = self.root / "bucket"
        with self.assertRaises(release.ReleaseError) as caught:
            publication.publish_local(out, bucket, create=True, reconciliation=self.reconciliation(out), **options)
        self.assertEqual(caught.exception.reason, reason)
        self.assertFalse(bucket.exists(), "a refused release must not even create the bucket")

    def codes(self, out):
        manifest = json.loads((out / "manifest.json").read_bytes())
        return {p["code"] for p in publication.rights_problems(manifest)}

    def test_a_dry_run_release_is_refused_by_location_and_by_stamp(self):
        repo = self.repo()
        self.dry(repo, synthetic_rows=20)
        out = repo / ".catalogue-scratch/run/release"
        self.refused(out, "dry_run_artifact")
        elsewhere = self.root / "copied"
        shutil.copytree(out, elsewhere)
        self.assertLessEqual({"stamp_dry_run", "stamp_not_cleared", "source_unknown"}, self.codes(elsewhere))
        self.refused(elsewhere, "source_unknown")

    def test_stamps_forged_cleared_cannot_save_a_release_that_sits_in_the_scratch_root(self):
        repo = self.repo()
        scratch = self.needs("scratch_root")(repo)
        forged = scratch / "forged"
        release.build_release(forged / "release", release.fixture_objects(), "forged-1", sources=[cleared_stamp()], scope="x")
        self.assertEqual(self.codes(forged / "release"), set(), "the stamps alone would pass")
        with mock.patch.object(release, "ROOT", repo):
            self.refused(forged / "release", "dry_run_artifact")
        marked = self.root / "elsewhere/run"
        shutil.copytree(forged, marked)
        (marked / ".dry-run").write_text("x", encoding="utf-8")
        self.refused(marked / "release", "dry_run_artifact")

    def test_a_dry_run_flag_forged_on_an_otherwise_eligible_release_is_refused(self):
        out = self.source_release("a", [cleared_stamp(dry_run=True)])
        self.assertEqual(self.codes(out), {"stamp_dry_run"})
        self.refused(out, "stamp_dry_run")

    def test_an_uncleared_source_forged_onto_an_eligible_release_is_refused(self):
        out = self.source_release("a", [cleared_stamp(cleared=False)])
        self.assertEqual(self.codes(out), {"stamp_not_cleared"})
        self.refused(out, "stamp_not_cleared")

    def test_a_forged_publishable_claim_does_not_help(self):
        out = self.source_release("a", [cleared_stamp(cleared=False)])
        manifest = json.loads((out / "manifest.json").read_bytes())
        manifest["publishable"] = True
        (out / "manifest.json").write_bytes(release.canonical_bytes(manifest))
        self.refused(out, "uncleared_publishable")

    def test_one_bad_source_among_cleared_ones_refuses_the_whole_release(self):
        mixed = self.source_release("m1", [cleared_stamp(), cleared_stamp("pgc2003", licence=MATRIX["pgc2003"]["stated_licence"])])
        self.assertEqual(self.codes(mixed), {"matrix_uncleared", "route_not_built", "obligations_not_established"})
        self.refused(mixed, "matrix_uncleared")
        with_fixture = self.source_release("m2", [cleared_stamp(), release.FIXTURE_SOURCES[0]])
        self.assertLessEqual({"source_unknown", "stamp_fixture"}, self.codes(with_fixture))
        self.refused(with_fixture, "source_unknown")
        twice = self.source_release("m3", [cleared_stamp(), cleared_stamp()])
        self.assertEqual(self.codes(twice), {"duplicate_source"})

    def test_a_synthetic_fixture_stamp_forged_cleared_is_not_the_fixture_registry(self):
        out = self.source_release("a", [{**release.FIXTURE_SOURCES[0], "cleared": True, "fixture": False}])
        self.assertEqual(self.codes(out), {"source_unknown"})

    def test_an_upstream_licence_chain_the_matrix_flags_refuses_the_release_behind_it(self):
        out = self.source_release("a", [cleared_stamp()])
        matrix = {k: dict(v) for k, v in MATRIX.items()}
        matrix["openngc"]["licence_chain_unresolved"] = True
        self.assertEqual(self.codes(out), set())
        manifest = json.loads((out / "manifest.json").read_bytes())
        self.assertEqual({p["code"] for p in publication.rights_problems(manifest, matrix)}, {"licence_chain_unresolved"})
        self.refused(out, "licence_chain_unresolved", matrix=self.matrix_file(matrix))

    def test_the_terms_must_be_the_matrixs_exact_terms(self):
        cases = (("release", {"release": "v1"}, "release_mismatch"),
                 ("licence", {"licence": "CC0"}, "licence_mismatch"),
                 ("attribution", {"attribution": "OpenNGC"}, "attribution_mismatch"))
        for number, (field, changes, code) in enumerate(cases):
            with self.subTest(field):
                out = self.source_release(f"terms-{number}", [cleared_stamp(**changes)], release_id=f"terms-{number}")
                self.assertEqual(self.codes(out), {code})
                self.refused(out, code)
        with self.assertRaises(release.ReleaseError) as caught:  # a blank attribution cannot even be built
            self.source_release("blank", [cleared_stamp(attribution="")], release_id="blank-1")
        self.assertEqual(caught.exception.reason, "bad_source")

    def test_a_cleared_source_on_a_live_only_route_is_not_a_built_artifact(self):
        self.assertEqual(MATRIX["gaia-dr3"]["route"], "live-only")
        out = self.source_release("a", [cleared_stamp("gaia-dr3")])
        self.assertIn("route_not_built", self.codes(out))
        self.refused(out, "route_not_built")

    def test_a_manifest_edited_after_reconciliation_no_longer_matches_its_report(self):
        out = self.source_release("a", [cleared_stamp()])
        report = self.reconciliation(out)
        manifest = json.loads((out / "manifest.json").read_bytes())
        manifest["coverage"]["known_gaps"] = ["edited after reconciliation"]
        (out / "manifest.json").write_bytes(release.canonical_bytes(manifest))
        bucket = self.root / "bucket"
        self.refused_with("reconciliation_mismatch", publication.publish_local, out, bucket, True, reconciliation=report)
        self.assertFalse(bucket.exists())

    def matrix_file(self, matrix):
        path = self.root / "matrix.json"
        path.write_text(json.dumps({"sources": list(matrix.values())}), encoding="utf-8")
        return path

if __name__ == "__main__":
    unittest.main()
