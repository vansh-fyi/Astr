#!/usr/bin/env python3
"""Tests for scripts/catalogue_prefix_build.py: name and typo portions, the exact identifier route and the fake bucket.

Everything runs in temporary directories on synthetic rows. Nothing here touches the repository's data, a
network or any hosting bucket. The Dart side consumes the same builds in
test/features/catalog/data/artifacts/catalogue_prefix_store_test.dart.

Run: python3 -m unittest discover -s scripts -p 'test_catalogue_prefix_build.py'
"""

import copy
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
import catalogue_prefix_build as prefix  # noqa: E402
import catalogue_release as release  # noqa: E402
import catalogue_release_pipeline as pipeline  # noqa: E402
import catalogue_release_publish as publication  # noqa: E402
from catalogue_release import ReleaseError, canonical_bytes  # noqa: E402

SCRIPT = Path(prefix.__file__)
MATRIX = pipeline.read_matrix(pipeline.MATRIX_PATH)


def osa_distance(a, b):
    """Optimal string alignment distance, written independently of the builder's `within_one_edit`."""
    rows = [[0] * (len(b) + 1) for _ in range(len(a) + 1)]
    for i in range(len(a) + 1):
        rows[i][0] = i
    for j in range(len(b) + 1):
        rows[0][j] = j
    for i in range(1, len(a) + 1):
        for j in range(1, len(b) + 1):
            cost = 0 if a[i - 1] == b[j - 1] else 1
            rows[i][j] = min(rows[i - 1][j] + 1, rows[i][j - 1] + 1, rows[i - 1][j - 1] + cost)
            if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]:
                rows[i][j] = min(rows[i][j], rows[i - 2][j - 2] + 1)
    return rows[len(a)][len(b)]


def cleared_openngc_sources():
    row = MATRIX["openngc"]
    return [{"id": "openngc", "release": row["release"], "cleared": True, "fixture": False, "dry_run": False,
             "licence": row["stated_licence"], "attribution": row["attribution_text"]}]


def synthetic_objects(names, designations=()):
    """Synthetic identities. `names` is [(index, name)], `designations` is [(index, namespace, text)]."""
    objects = {}
    for index, name in names:
        ident = pipeline.fixture_id("prefix-test", str(index))
        objects[index] = {"id": ident, "family": "deepSky", "name": name, "pack": None,
                          "aliases": release._aliases([("name", name)]),
                          "detail": {"type": "galaxy", "magnitude": 10.0, "ra": 1.0, "dec": 1.0}}
    for index, namespace, text in designations:
        objects[index]["aliases"] += release._aliases([(namespace, text)])
    return [objects[k] for k in sorted(objects)]


class Case(unittest.TestCase):
    def setUp(self):
        self._temp = tempfile.TemporaryDirectory()
        self.addCleanup(self._temp.cleanup)
        self.root = Path(self._temp.name)

    def fixture(self, name="prefix", **kwargs):
        out = self.root / name
        manifest = prefix.build_fixture(out, **kwargs)
        return out, manifest

    def core(self, objects, name="core", sources=None):
        out = self.root / name
        release.build_release(out, objects, "synthetic-core-1", "2026-12-26T00:00:00Z", sources=sources,
                              rows_per_block={"detail": 32, "alias": 64})
        return out


class Build(Case):
    def test_the_fixture_release_verifies_and_is_byte_for_byte_reproducible(self):
        first, manifest = self.fixture("a")
        second, _ = self.fixture("b")
        self.assertEqual(prefix.verify_prefix_release(first)["release_id"], manifest["release_id"])
        files = lambda root: {p.relative_to(root).as_posix(): p.read_bytes() for p in root.rglob("*") if p.is_file()}
        self.assertEqual(files(first), files(second))

    def test_the_manifest_states_versions_limits_layout_coverage_and_sources(self):
        _, manifest = self.fixture()
        self.assertEqual((manifest["schema_version"], manifest["normaliser_version"]), (1, "alias-1"))
        self.assertEqual(manifest["limits"], {"search_reads": 3, "search_bytes": 102400, "max_rows": 50, "shard_max_bytes": 24576,
                                              "identifier_block_max_bytes": 8192,
                                              "status": "provisional, unmeasured on a phone"})
        self.assertFalse(manifest["coverage"]["complete"])
        self.assertFalse(manifest["publishable"])
        self.assertEqual(manifest["sources"][0]["id"], release.FIXTURE_SOURCE_ID)
        self.assertEqual(sorted(manifest["coverage"]["modes"]), ["alias", "exact", "name", "prefix", "typo"])

    def test_every_page_stays_within_the_page_cap_and_the_counts_reconcile(self):
        out, manifest = self.fixture()
        directory = json.loads((out / "directory.json").read_bytes())
        for kind in ("name", "typo"):
            for entry in directory[kind]["pages"]:
                self.assertLessEqual(entry["length"], prefix.SHARD_MAX_BYTES)
        coverage = manifest["coverage"]
        self.assertEqual(coverage["name_aliases"]["source"], coverage["name_aliases"]["indexed"] + coverage["name_aliases"]["excluded"])
        self.assertEqual(sum(e["rows"] for e in directory["name"]["pages"]), coverage["name_aliases"]["indexed"])
        self.assertEqual(manifest["sizes"]["shard_pages"], len(directory["name"]["pages"]) + len(directory["typo"]["pages"]))

    def test_a_name_in_a_typo_shard_is_reachable_from_every_neighbour_prefix(self):
        out, _ = self.fixture()
        reader = prefix.Reader(out)
        for entry in reader.directory["typo"]["pages"]:
            for key, _, _ in reader.page("typo", entry)["rows"]:
                self.assertTrue(any(prefix.key_prefix(dk, 2) == entry["prefix"] for dk in prefix.deletion_keys(key)))

    def test_the_width_experiment_picks_a_wider_prefix_only_when_one_page_cannot_hold_the_shard(self):
        def rows(keys):
            return [{"ns": "name", "key": key, "id": f"1FXT{index:09d}", "text": "t"} for index, key in enumerate(keys)]

        spread = rows(f"{c}{d} name" for c in "abcdefgh" for d in "abcdefgh")
        mixed = rows(f"ab{c}{n:03d} {'x' * 30}" for c in "abcdefghij" for n in range(100))
        crowded = rows(f"abcd{n:05d} {'x' * 30}" for n in range(1500))
        self.assertEqual(prefix.experiment(spread)["chosen"], {"name_width": 2, "typo_width": 2})
        self.assertEqual(prefix.experiment(mixed)["chosen"], {"name_width": 3, "typo_width": 2})
        wide = prefix.experiment(crowded)
        self.assertEqual(wide["chosen"], {"name_width": 4, "typo_width": 2})
        by_width = {w["width"]: w for w in wide["widths"]}
        self.assertFalse(by_width[2]["fits_one_page"])
        self.assertFalse(by_width[4]["fits_one_page"])  # one shard still needs pages: the experiment says so
        self.assertEqual(by_width[3]["typo_worst_reads"], 4)  # a wider typo prefix would pass the 3-read limit

    def test_a_crowded_prefix_is_paged_and_a_page_is_found_by_its_first_key(self):
        objects = synthetic_objects([(i, f"ngc crowd {i:05d} with a long common tail of words") for i in range(900)])
        out = self.root / "crowd"
        prefix.build_prefix_release(self.core(objects), out)
        reader = prefix.Reader(out)
        width = reader.manifest["layout"]["name_width"]
        pages = reader.pages("name", "ngc crowd"[:width])
        self.assertGreater(len(pages), 3)
        budget = prefix.ReadBudget()
        result = prefix.query_prefix(reader, "ngc crowd 00450", budget)
        self.assertEqual([r["key"][:15] for r in result["rows"]], ["ngc crowd 00450"])
        self.assertEqual(budget.reads, 1)

    def test_writing_into_a_non_empty_directory_is_refused(self):
        out, _ = self.fixture()
        with self.assertRaises(ReleaseError) as caught:
            prefix.build_fixture(out)
        self.assertEqual(caught.exception.reason, "output_exists")


class Queries(Case):
    def setUp(self):
        super().setUp()
        self.out, self.manifest = self.fixture(count=300)
        self.reader = prefix.Reader(self.out)
        source = self.root / "source-core"
        shutil.rmtree(source, ignore_errors=True)
        release.build_release(source, prefix.fixture_prefix_objects(300), "fixture-prefix-core-1", prefix.DEFAULT_CREATED_AT,
                              rows_per_block={"detail": 32, "alias": 64})
        _, _, aliases = prefix.read_source(source)
        self.names = prefix.name_keys(aliases)
        self.aliases = aliases

    def test_prefix_answers_match_a_brute_force_scan_of_the_names(self):
        for key in ("al", "alder", "alder d", "boreal", "zephyr willow", "ember", "xe"):
            budget = prefix.ReadBudget()
            got = prefix.query_prefix(self.reader, key, budget)
            wanted = sorted({(k, i) for k, i, _ in self.names if k.startswith(key)}, key=lambda r: release.utf8_key(*r))
            self.assertEqual([(r["key"], r["id"]) for r in got["rows"]], wanted[:50], key)
            self.assertEqual(got["truncated"], len(wanted) > 50, key)
            self.assertFalse(got["complete"])
            self.assertLessEqual(budget.reads, 3)

    def test_a_query_shorter_than_the_shard_width_is_unsupported_not_empty(self):
        got = prefix.query_prefix(self.reader, "a", prefix.ReadBudget())
        self.assertTrue(got["unsupported"])

    def test_a_prefix_nothing_starts_with_reads_nothing_and_never_proves_absence(self):
        budget = prefix.ReadBudget()
        got = prefix.query_prefix(self.reader, "qqqq", budget)
        self.assertEqual((got["rows"], budget.reads, got["complete"]), ([], 0, False))

    def test_more_than_fifty_matches_are_cut_with_a_cursor_that_resumes_exactly(self):
        objects = synthetic_objects([(i, f"ngc crowd {i:05d}") for i in range(130)])
        out = self.root / "many"
        prefix.build_prefix_release(self.core(objects, "many-core"), out)
        reader = prefix.Reader(out)
        first = prefix.query_prefix(reader, "ngc crowd", prefix.ReadBudget())
        self.assertEqual((len(first["rows"]), first["truncated"]), (50, True))
        second = prefix.query_prefix(reader, "ngc crowd", prefix.ReadBudget(), cursor=first["cursor"])
        third = prefix.query_prefix(reader, "ngc crowd", prefix.ReadBudget(), cursor=second["cursor"])
        keys = [r["key"] for r in first["rows"] + second["rows"] + third["rows"]]
        self.assertEqual(keys, sorted(f"ngc crowd {i:05d}" for i in range(130)))
        self.assertEqual((len(third["rows"]), third["truncated"], third["cursor"]), (30, False, None))

    def test_a_cursor_for_another_release_normaliser_or_query_is_refused(self):
        objects = synthetic_objects([(i, f"ngc crowd {i:05d}") for i in range(130)])
        out = self.root / "cursors"
        prefix.build_prefix_release(self.core(objects, "cursor-core"), out, "prefix-cursor-1")
        reader = prefix.Reader(out)
        first = prefix.query_prefix(reader, "ngc crowd", prefix.ReadBudget())
        for token, reason in (
                (release.encode_cursor("prefix-other", "alias-1", "name", "ngc crowd", 0, 5), "wrong_release"),
                (release.encode_cursor("prefix-cursor-1", "alias-2", "name", "ngc crowd", 0, 5), "wrong_normaliser"),
                (release.encode_cursor("prefix-cursor-1", "alias-1", "name", "ngc other", 0, 5), "wrong_scope"),
                ("not a cursor", "malformed")):
            with self.assertRaises(ReleaseError) as caught:
                prefix.query_prefix(reader, "ngc crowd", prefix.ReadBudget(), cursor=token)
            self.assertEqual(caught.exception.reason, reason)
        again = prefix.query_prefix(reader, "ngc crowd", prefix.ReadBudget(), cursor=first["cursor"])
        self.assertEqual(again["rows"][0]["key"], "ngc crowd 00050")

    def test_a_search_that_runs_out_of_reads_or_bytes_says_truncated_with_a_cursor(self):
        objects = synthetic_objects([(i, f"ngc crowd {i:05d} {'x' * 60}") for i in range(900)])
        out = self.root / "budget"
        prefix.build_prefix_release(self.core(objects, "budget-core"), out)
        reader = prefix.Reader(out)
        out_of_reads = prefix.query_prefix(reader, "ngc crowd", prefix.ReadBudget(reads=0))
        self.assertEqual((out_of_reads["rows"], out_of_reads["truncated"]), ([], True))
        self.assertIsNotNone(out_of_reads["cursor"])
        out_of_bytes = prefix.query_prefix(reader, "ngc crowd", prefix.ReadBudget(bytes_=100))
        self.assertTrue(out_of_bytes["truncated"])
        tight = prefix.ReadBudget(used_bytes=prefix.SEARCH_BYTES - 10)
        self.assertTrue(prefix.query_prefix(reader, "ngc crowd", tight)["truncated"])

    def test_typo_answers_match_an_independent_edit_distance_scan(self):
        queries = ["alder dusk cluser", "alder dsk cluster", "alderr dusk cluster", "alder duks cluster", "boreal gran nebula",
                   "zephyr willow galaxx"]
        for query in queries:
            budget = prefix.ReadBudget()
            got = prefix.query_typo(self.reader, query, budget)
            wanted = sorted({(k, i) for k, i, _ in self.names
                             if k != query and prefix.MIN_TYPO_TERM <= len(k) <= prefix.MAX_TYPO_TERM and osa_distance(query, k) == 1},
                            key=lambda r: release.utf8_key(*r))
            self.assertEqual([(r["key"], r["id"]) for r in got["rows"]], wanted, query)
            self.assertFalse(got["complete"])
            self.assertLessEqual(budget.reads, 3)

    def test_a_typo_that_reaches_a_real_name_finds_it_and_never_returns_the_query_itself(self):
        got = prefix.query_typo(self.reader, "alder dusk cluser", prefix.ReadBudget())
        self.assertIn("alder dusk cluster", [r["key"] for r in got["rows"]])
        exact = prefix.query_typo(self.reader, "alder dusk cluster", prefix.ReadBudget())
        self.assertNotIn("alder dusk cluster", [r["key"] for r in exact["rows"]])

    def test_a_typo_query_outside_the_length_bounds_is_unsupported(self):
        self.assertTrue(prefix.query_typo(self.reader, "abc", prefix.ReadBudget())["unsupported"])
        self.assertTrue(prefix.query_typo(self.reader, "x" * 41, prefix.ReadBudget())["unsupported"])

    def test_a_typo_search_that_cannot_read_every_neighbour_shard_is_truncated(self):
        got = prefix.query_typo(self.reader, "alder dusk cluser", prefix.ReadBudget(reads=1))
        self.assertTrue(got["truncated"])

    def test_the_identifier_route_answers_with_one_index_read_and_one_block_read(self):
        for namespace, key in (("ngc", "NGC1005"), ("ic", "IC310"), ("messier", "M5")):
            budget = prefix.ReadBudget()
            got = prefix.query_identifier(self.reader, namespace, key, budget)
            self.assertEqual((got["state"], len(got["rows"]), budget.reads), ("match", 1, 2), key)
            self.assertTrue(got["complete"])
            self.assertRegex(got["rows"][0]["id"], r"^1FXT[0-9A-Z]{9}$")
            self.assertLessEqual(budget.bytes, prefix.SEARCH_BYTES)

    def test_a_covered_namespace_answers_a_complete_miss_and_pgc_only_an_alias_miss(self):
        budget = prefix.ReadBudget()
        missing = prefix.query_identifier(self.reader, "ngc", "NGC7000", budget)
        self.assertEqual((missing["state"], missing["complete"], missing["upstream"]), ("noMatch", True, "synthetic-fixture-fixture-1"))
        pgc_hit = prefix.query_identifier(self.reader, "pgc", "PGC50000", prefix.ReadBudget())
        self.assertEqual((pgc_hit["state"], pgc_hit["complete"]), ("match", False))
        pgc_miss = prefix.query_identifier(self.reader, "pgc", "PGC99999", prefix.ReadBudget())
        self.assertEqual((pgc_miss["state"], pgc_miss["complete"]), ("noMatch", False))

    def test_a_namespace_the_release_does_not_carry_is_unsupported_and_reads_nothing(self):
        budget = prefix.ReadBudget()
        got = prefix.query_identifier(self.reader, "hip", "HIP1", budget)
        self.assertEqual((got["state"], budget.reads), ("unsupported", 0))

    def test_an_identifier_search_without_the_reads_it_needs_is_truncated_not_a_miss(self):
        got = prefix.query_identifier(self.reader, "ngc", "NGC1005", prefix.ReadBudget(reads=1))
        self.assertEqual((got["state"], got["complete"]), ("truncated", False))


class Rights(Case):
    def test_a_cleared_source_needs_its_matrix_row_and_an_acknowledged_reconciliation(self):
        core = self.core(synthetic_objects([(1, "Alder Galaxy")], [(1, "ngc", "NGC 1")]), "cleared", cleared_openngc_sources())
        with self.assertRaises(ReleaseError) as caught:
            prefix.build_prefix_release(core, self.root / "out")
        self.assertEqual(caught.exception.reason, "reconciliation_missing")

    def test_a_cleared_source_with_a_matching_reconciliation_builds_and_records_its_obligations(self):
        core = self.core(synthetic_objects([(1, "Alder Galaxy")], [(1, "ngc", "NGC 1")]), "cleared", cleared_openngc_sources())
        manifest = release.verify_release(core)
        report = {"format": pipeline.RECONCILIATION_FORMAT, "acknowledged": True, "problems": [],
                  "release_id": manifest["release_id"], "manifest_sha256": release.sha256_file(core / "manifest.json")}
        path = self.root / "reconciliation.json"
        path.write_bytes(canonical_bytes(report))
        built = prefix.build_prefix_release(core, self.root / "out", scopes={"ngc": "complete"}, reconciliation=path)
        self.assertTrue(built["source_reconciled"])
        self.assertEqual(built["obligations"], ["SA", "credit"])
        self.assertEqual(built["sources"][0]["attribution"], MATRIX["openngc"]["attribution_text"])
        self.assertEqual(built["coverage"]["namespaces"][0]["upstream"], "openngc-v20260501")
        self.assertEqual(prefix.require_publishable(built), "release")

    def test_a_reconciliation_for_another_release_is_refused(self):
        core = self.core(synthetic_objects([(1, "Alder Galaxy")]), "cleared", cleared_openngc_sources())
        path = self.root / "wrong.json"
        path.write_bytes(canonical_bytes({"format": pipeline.RECONCILIATION_FORMAT, "acknowledged": True, "problems": [],
                                          "release_id": "someone-else", "manifest_sha256": "0" * 64}))
        with self.assertRaises(ReleaseError) as caught:
            prefix.build_prefix_release(core, self.root / "out", reconciliation=path)
        self.assertEqual(caught.exception.reason, "reconciliation_mismatch")

    def test_at_hyg_is_a_candidate_that_is_not_adopted_so_a_release_naming_it_is_refused(self):
        row = MATRIX["at-hyg"]
        stamp = [{"id": "at-hyg", "release": row["release"], "cleared": True, "fixture": False, "dry_run": False,
                  "licence": row["stated_licence"], "attribution": "AT-HYG, David Nash"}]
        core = self.core(synthetic_objects([(1, "Synthetic Star Alpha")]), "athyg", stamp)
        with self.assertRaises(ReleaseError) as caught:
            prefix.build_prefix_release(core, self.root / "out")
        self.assertEqual(caught.exception.reason, "matrix_uncleared")

    def test_a_source_the_matrix_does_not_list_and_an_uncleared_stamp_are_refused(self):
        unknown = [{"id": "made-up", "release": "1", "cleared": True, "fixture": False, "dry_run": False,
                    "licence": "x", "attribution": "x"}]
        with self.assertRaises(ReleaseError) as caught:
            prefix.build_prefix_release(self.core(synthetic_objects([(1, "Alder Galaxy")]), "unknown", unknown), self.root / "o1")
        self.assertEqual(caught.exception.reason, "source_unknown")
        stamped = cleared_openngc_sources()
        stamped[0]["cleared"] = False
        with self.assertRaises(ReleaseError) as caught:
            prefix.build_prefix_release(self.core(synthetic_objects([(1, "Alder Galaxy")]), "stamp", stamped), self.root / "o2")
        self.assertEqual(caught.exception.reason, "stamp_not_cleared")

    def test_a_source_under_the_dry_run_scratch_root_is_refused(self):
        core = self.core(synthetic_objects([(1, "Alder Galaxy")]), "dry")
        (self.root / publication.DRY_RUN_MARKER).write_text("scratch", encoding="utf-8")
        with self.assertRaises(ReleaseError) as caught:
            prefix.build_prefix_release(core, self.root / "out")
        self.assertEqual(caught.exception.reason, "dry_run_artifact")

    def test_a_source_that_the_client_cannot_read_is_refused(self):
        core = self.core(synthetic_objects([(1, "Alder Galaxy")]), "incompatible")
        manifest = json.loads((core / "manifest.json").read_bytes())
        manifest["supported_client"] = {"min": 2, "max": 2}
        (core / "manifest.json").write_bytes(canonical_bytes(manifest))
        with self.assertRaises(ReleaseError):
            prefix.build_prefix_release(core, self.root / "out")

    def test_an_oversized_source_or_release_is_refused_and_leaves_nothing_behind(self):
        core = self.core(synthetic_objects([(i, f"ngc crowd {i:05d}") for i in range(60)]), "big")
        with mock.patch.object(prefix, "MAX_SOURCE_ALIAS_ROWS", 10):
            with self.assertRaises(ReleaseError) as caught:
                prefix.build_prefix_release(core, self.root / "o1")
        self.assertEqual(caught.exception.reason, "oversized_source")
        with mock.patch.object(prefix, "MAX_RELEASE_BYTES", 1000):
            with self.assertRaises(ReleaseError) as caught:
                prefix.build_prefix_release(core, self.root / "o2")
        self.assertEqual(caught.exception.reason, "oversized_release")
        self.assertFalse((self.root / "o2").exists())

    def test_a_scope_the_source_may_not_declare_is_refused(self):
        core = self.core(synthetic_objects([(1, "Alder Galaxy")], [(1, "pgc", "PGC 5")]), "pgc")
        with self.assertRaises(ReleaseError) as caught:
            prefix.build_prefix_release(core, self.root / "out", scopes={"pgc": "complete"})
        self.assertEqual(caught.exception.reason, "scope_not_allowed")

    def test_pgc_rows_are_exactly_the_cross_identifiers_the_source_lists_and_the_scope_is_alias_only(self):
        core = self.core(synthetic_objects([(1, "Alder Galaxy"), (2, "Boreal Galaxy")], [(1, "pgc", "PGC 0000123"), (2, "ngc", "NGC 2")]), "pgc")
        built = prefix.build_prefix_release(core, self.root / "out", scopes={"ngc": "complete", "pgc": "alias_only"})
        by_ns = {n["ns"]: n for n in built["coverage"]["namespaces"]}
        self.assertEqual((by_ns["pgc"]["status"], by_ns["pgc"]["rows"], by_ns["pgc"]["complete"]), ("alias_only", 1, False))
        self.assertEqual((by_ns["ngc"]["status"], by_ns["ngc"]["complete"]), ("covered", True))
        reader = prefix.Reader(self.root / "out")
        self.assertEqual(prefix.query_identifier(reader, "pgc", "PGC123", prefix.ReadBudget())["rows"][0]["text"], "PGC 0000123")
        self.assertTrue(any("PGC2003" in gap for gap in built["coverage"]["known_gaps"]))

    def test_a_namespace_with_no_rows_stays_uncovered_and_a_complete_claim_without_rows_is_refused(self):
        core = self.core(synthetic_objects([(1, "Alder Galaxy")], [(1, "ngc", "NGC 1")]), "ns")
        built = prefix.build_prefix_release(core, self.root / "out", scopes={"ngc": "complete"})
        self.assertEqual([n["ns"] for n in built["coverage"]["namespaces"]], ["ngc"])
        with self.assertRaises(ReleaseError) as caught:
            prefix.build_prefix_release(core, self.root / "out2", scopes={"ngc": "complete", "ic": "complete"})
        self.assertEqual(caught.exception.reason, "scope_without_rows")

    def test_the_builder_never_imports_a_network_module(self):
        text = SCRIPT.read_text(encoding="utf-8")
        for name in ("socket", "urllib", "http.client", "requests", "ftplib", "ssl"):
            self.assertNotRegex(text, rf"(?m)^\s*(import|from)\s+{name}\b")


class Tamper(Case):
    def build(self):
        out, _ = self.fixture()
        return out

    def refuse(self, out, reason):
        with self.assertRaises(ReleaseError) as caught:
            prefix.verify_prefix_release(out)
        self.assertEqual(caught.exception.reason, reason)

    def test_a_changed_shard_a_missing_shard_and_an_extra_file_are_refused(self):
        out = self.build()
        shard = next((out / "name").iterdir())
        original = shard.read_bytes()
        shard.write_bytes(original.replace(b"a", b"b", 1))
        self.assertRaises(ReleaseError, prefix.verify_prefix_release, out)
        shard.write_bytes(original)
        shard.unlink()
        self.refuse(out, "missing_file")
        shard.write_bytes(original)
        (out / "name" / "stray.json").write_bytes(b"{}")
        self.refuse(out, "undeclared_file")

    def test_a_shard_that_names_another_release_prefix_or_page_is_refused(self):
        out = self.build()
        directory = json.loads((out / "directory.json").read_bytes())
        entry = directory["name"]["pages"][0]
        path = out / prefix.shard_path("name", entry["prefix"], entry["page"])
        document = json.loads(path.read_bytes())
        document["release_id"] = "other-release"
        data = canonical_bytes(document)
        path.write_bytes(data)
        entry["length"], entry["sha256"] = len(data), release.sha256_hex(data)
        self.rewrite_directory(out, directory)
        self.refuse(out, "bad_shard")

    def rewrite_directory(self, out, directory):
        data = canonical_bytes(directory)
        (out / "directory.json").write_bytes(data)
        manifest = json.loads((out / "manifest.json").read_bytes())
        for item in manifest["inventory"]:
            if item["role"] == "directory":
                item["length"] = item["installed_length"] = len(data)
                item["sha256"] = release.sha256_hex(data)
        manifest["sizes"]["stored_bytes"] = sum(e["length"] for e in manifest["inventory"]) + manifest["sizes"]["shard_bytes"]
        (out / "manifest.json").write_bytes(canonical_bytes(manifest))

    def test_a_directory_entry_with_an_unsafe_prefix_or_unsorted_order_is_refused(self):
        out = self.build()
        directory = json.loads((out / "directory.json").read_bytes())
        directory["name"]["pages"].reverse()
        self.rewrite_directory(out, directory)
        self.refuse(out, "bad_directory")

    def test_manifest_rules_refuse_each_bad_field(self):
        _, manifest = self.fixture("rules")
        cases = [
            ("wrong_format", lambda m: m.update(format="x")),
            ("unsupported_schema", lambda m: m.update(schema_version=2)),
            ("bad_release_id", lambda m: m.update(release_id="Bad Id")),
            ("unsupported_normaliser", lambda m: m.update(normaliser_version="alias-2")),
            ("client_incompatible", lambda m: m.update(supported_client={"min": 2, "max": 3})),
            ("bad_client_bounds", lambda m: m.update(supported_client={"min": 3, "max": 2})),
            ("unsupported_encoding", lambda m: m.update(encoding="gzip")),
            ("bad_limits", lambda m: m["limits"].update(search_reads=0)),
            ("bad_layout", lambda m: m["layout"].update(typo_width=3)),
            ("bad_path", lambda m: m["inventory"][0].update(path="../escape")),
            ("bad_hash", lambda m: m["inventory"][0].update(sha256="zz")),
            ("unknown_role", lambda m: m["inventory"][0].update(role="other")),
            ("bad_coverage", lambda m: m["coverage"].update(complete=True)),
            ("size_mismatch", lambda m: m["sizes"].update(stored_bytes=1)),
            ("bad_source", lambda m: m["sources"][0].update(cleared="yes")),
        ]
        for reason, mutate in cases:
            changed = copy.deepcopy(manifest)
            mutate(changed)
            self.assertEqual(prefix.validate_manifest(changed), reason, reason)
        self.assertIsNone(prefix.validate_manifest(manifest))

    def test_an_identifier_block_that_does_not_match_its_fence_is_refused(self):
        out = self.build()
        blocks = out / "identifiers" / "ngc.blocks"
        data = bytearray(blocks.read_bytes())
        data[10] ^= 1
        blocks.write_bytes(bytes(data))
        with self.assertRaises(ReleaseError):
            prefix.verify_prefix_release(out)


class FakeBucket(Case):
    def publish(self, out, bucket, **kwargs):
        return prefix.publish_local(out, bucket, create=True, **kwargs)

    def test_publishing_places_the_release_and_moves_the_pointer_last(self):
        out, manifest = self.fixture()
        bucket = self.root / "bucket"
        pointer = self.publish(out, bucket)
        self.assertEqual(pointer["release_id"], manifest["release_id"])
        self.assertIsNone(pointer["previous"])
        self.assertTrue((bucket / "prefix" / "releases" / manifest["release_id"] / "manifest.json").is_file())
        self.assertEqual(json.loads((bucket / prefix.POINTER_FILE).read_bytes()), pointer)
        self.assertTrue(prefix.bucket_state(bucket)["active_verified"])

    def test_a_second_release_keeps_the_first_as_previous_and_a_rollback_can_be_undone(self):
        first, _ = self.fixture("one", release_id="prefix-fixture-1")
        second, _ = self.fixture("two", release_id="prefix-fixture-2", count=260)
        bucket = self.root / "bucket"
        self.publish(first, bucket)
        pointer = self.publish(second, bucket)
        self.assertEqual(pointer["previous"]["release_id"], "prefix-fixture-1")
        back = prefix.rollback_local(bucket)
        self.assertEqual((back["release_id"], back["previous"]["release_id"]), ("prefix-fixture-1", "prefix-fixture-2"))
        forward = prefix.rollback_local(bucket)
        self.assertEqual(forward["release_id"], "prefix-fixture-2")

    def test_a_published_release_id_is_never_replaced(self):
        out, _ = self.fixture()
        bucket = self.root / "bucket"
        self.publish(out, bucket)
        with self.assertRaises(ReleaseError) as caught:
            prefix.publish_local(out, bucket)
        self.assertEqual(caught.exception.reason, "release_exists")

    def test_a_publication_that_dies_before_the_pointer_moves_leaves_the_last_good_release_serving(self):
        first, _ = self.fixture("one", release_id="prefix-fixture-1")
        second, _ = self.fixture("two", release_id="prefix-fixture-2", count=260)
        bucket = self.root / "bucket"
        self.publish(first, bucket)
        before = (bucket / prefix.POINTER_FILE).read_bytes()
        for seam in ("staged", "staged_verified", "release_placed"):
            def die(name, seam=seam):
                if name == seam:
                    raise RuntimeError("killed at " + seam)
            with self.assertRaises(RuntimeError):
                prefix.publish_local(second, bucket, on_seam=die)
            self.assertEqual((bucket / prefix.POINTER_FILE).read_bytes(), before, seam)
            self.assertTrue(prefix.bucket_state(bucket)["active_verified"], seam)
            self.assertEqual(list((bucket / "prefix" / "releases").glob(".*.partial")), [], seam)
            shutil.rmtree(bucket / "prefix" / "releases" / "prefix-fixture-2", ignore_errors=True)
        # an identical unreferenced leftover of the last attempt is reused by the next publication
        with self.assertRaises(RuntimeError):
            prefix.publish_local(second, bucket, on_seam=lambda n: (_ for _ in ()).throw(RuntimeError()) if n == "release_placed" else None)
        pointer = prefix.publish_local(second, bucket)
        self.assertEqual(pointer["release_id"], "prefix-fixture-2")

    def test_a_directory_that_is_not_a_fake_bucket_is_refused(self):
        out, _ = self.fixture()
        (self.root / "plain").mkdir()
        with self.assertRaises(ReleaseError) as caught:
            prefix.publish_local(out, self.root / "plain")
        self.assertEqual(caught.exception.reason, "not_a_fake_bucket")

    def test_a_release_that_no_longer_verifies_is_not_published(self):
        out, _ = self.fixture()
        next((out / "typo").iterdir()).write_bytes(b"{}")
        with self.assertRaises(ReleaseError):
            self.publish(out, self.root / "bucket")
        self.assertFalse((self.root / "bucket").exists())

    def test_a_manifest_that_claims_a_cleared_source_it_was_not_reconciled_for_is_not_published(self):
        out, manifest = self.fixture()
        forged = copy.deepcopy(manifest)
        forged["sources"] = cleared_openngc_sources()
        forged["source_reconciled"] = False
        with self.assertRaises(ReleaseError) as caught:
            prefix.require_publishable(forged)
        self.assertEqual(caught.exception.reason, "reconciliation_missing")
        uncleared = copy.deepcopy(manifest)
        uncleared["sources"] = [dict(cleared_openngc_sources()[0], cleared=False)]
        with self.assertRaises(ReleaseError):
            prefix.require_publishable(uncleared)

    def test_the_command_line_builds_verifies_publishes_and_queries(self):
        def run(*args):
            return subprocess.run([sys.executable, str(SCRIPT), *args], capture_output=True, text=True)

        out = self.root / "cli"
        built = run("build-fixture", "--out", str(out))
        self.assertEqual(built.returncode, 0, built.stderr)
        self.assertEqual(run("verify", "--release", str(out)).stdout.strip(), "ok")
        published = run("publish-local", "--release", str(out), "--bucket", str(self.root / "b"), "--create-fake-bucket")
        self.assertEqual(published.returncode, 0, published.stderr)
        found = run("query", "--release", str(out), "--mode", "identifier", "--namespace", "ngc", "--key", "NGC1005")
        self.assertEqual(json.loads(found.stdout)["state"], "match")
        refused = run("verify", "--release", str(self.root / "missing"))
        self.assertNotEqual(refused.returncode, 0)


if __name__ == "__main__":
    unittest.main()
