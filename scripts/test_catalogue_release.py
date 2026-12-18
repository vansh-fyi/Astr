#!/usr/bin/env python3
"""Tests for scripts/catalogue_release.py: the fixture build, local fake-bucket publish and verify.

Everything runs in temporary directories. Nothing here touches the repository, a network or any
hosting bucket. The Dart side consumes the same build in
test/features/catalog/data/artifacts/catalogue_release_test.dart.

Run: python3 -m unittest scripts/test_catalogue_release.py
"""

import copy
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import catalogue_release as release  # noqa: E402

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


if __name__ == "__main__":
    unittest.main()
