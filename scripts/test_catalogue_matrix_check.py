#!/usr/bin/env python3
"""Negative fixtures for the cell-versus-source rules of scripts/catalogue_matrix_check.py.

Each case mutates a deep copy of the real matrix and expects `validate` to name the broken cell.
Nothing here writes a file.

Run: python3 scripts/test_catalogue_matrix_check.py
"""

import copy
import json
import sys
import unittest
from unittest import mock
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import catalogue_matrix_check as check  # noqa: E402

MATRIX = json.loads(check.MATRIX.read_text(encoding="utf-8"))


def cell(matrix, family, mode):
    return next(f for f in matrix["families"] if f["id"] == family)["cells"][mode]


class CellRules(unittest.TestCase):
    def problems(self, mutate):
        matrix = copy.deepcopy(MATRIX)
        mutate(matrix)
        return check.validate(matrix)

    def test_the_real_matrix_is_valid(self):
        self.assertEqual(check.validate(copy.deepcopy(MATRIX)), [])

    def test_a_core_route_cannot_carry_not_used_rights(self):
        found = self.problems(lambda m: cell(m, "solar-system", "exact").update(route="core"))
        self.assertTrue(any("solar-system mode exact" in p and "not-used" in p for p in found), found)

    def test_a_cell_route_must_equal_its_sources_route(self):
        found = self.problems(lambda m: cell(m, "deep-sky-core", "exact").update(route="live-only"))
        self.assertTrue(any("deep-sky-core mode exact" in p and "differs from the recorded route" in p for p in found), found)

    def test_a_coverage_claim_must_name_a_source(self):
        found = self.problems(lambda m: cell(m, "deep-sky-core", "name").update(source_refs=[]))
        self.assertTrue(any("deep-sky-core mode name" in p and "names no source" in p for p in found), found)

    def test_unmeasured_cells_may_name_no_source(self):
        def blank(matrix):
            cell(matrix, "deep-sky-deep", "exact").update(source_refs=[])

        self.assertEqual(self.problems(blank), [])

    def test_no_cell_awaits_an_owner_source_decision(self):
        self.assertEqual(set(check.PENDING_OWNER_SOURCE_REFS), set())

    def test_the_bright_star_live_cells_name_the_simbad_row(self):
        for mode in ("name", "alias", "prefix"):
            self.assertEqual(cell(MATRIX, "stars-bright-core", mode)["source_refs"], ["simbad"])
        self.assertEqual(cell(MATRIX, "stars-bright-core", "typo")["coverage_status"], "unsupported-by-provider")

    def test_the_pending_owner_cells_are_the_only_source_less_claims(self):
        sourceless = {
            (family["id"], mode)
            for family in MATRIX["families"]
            for mode, c in family["cells"].items()
            if c["coverage_status"] not in check.NO_SOURCE_NEEDED and not c["source_refs"]
        }
        self.assertEqual(sourceless, set(check.PENDING_OWNER_SOURCE_REFS))

    def test_a_stale_pending_entry_is_rejected(self):
        with mock.patch.object(check, "PENDING_OWNER_SOURCE_REFS", frozenset({("stars-bright-core", "name")})):
            found = self.problems(lambda m: None)
        self.assertTrue(any("remove it from PENDING_OWNER_SOURCE_REFS" in p for p in found), found)

    def test_a_source_less_claim_is_rejected_when_not_listed(self):
        found = self.problems(lambda m: cell(m, "stars-bright-core", "name").update(source_refs=[]))
        self.assertTrue(any("stars-bright-core mode name" in p and "names no source" in p for p in found), found)


class ClaimScan(unittest.TestCase):
    def test_weak_words_do_not_excuse_a_claim(self):
        for text in ("G1 is closed, no further work.", "D0 is complete if the owner replies.",
                     "Before the next release D0 is complete.", "Version v1.0 is out and D0 is complete."):
            with self.subTest(text):
                self.assertTrue(check.scan_text(text))

    def test_explicit_negators_still_excuse_a_claim(self):
        for text in ("The D0 release gate remains open.", "Phase 12 does not close G1.",
                     "There is no established zero-cost guarantee.", "It left G1 and G4 open and closed none."):
            with self.subTest(text):
                self.assertEqual(check.scan_text(text), [])

    def test_a_dot_inside_a_version_or_abbreviation_keeps_the_negation(self):
        self.assertEqual(check.scan_text("For v1.0 the claim that D0 is complete cannot be made."), [])
        self.assertEqual(check.scan_text("G1 is closed is never written, e.g. in notes."), [])

    def test_the_gate_and_cost_documents_are_scanned(self):
        for rel in ("docs/catalogue-owner-gates.md", "docs/session-handoff.md", "docs/runtime-contracts.md"):
            self.assertIn(rel, check.SCAN_FILES)


if __name__ == "__main__":
    unittest.main()
