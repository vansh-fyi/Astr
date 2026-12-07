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

    def test_the_pending_owner_cells_are_the_only_source_less_claims(self):
        sourceless = {
            (family["id"], mode)
            for family in MATRIX["families"]
            for mode, c in family["cells"].items()
            if c["coverage_status"] not in check.NO_SOURCE_NEEDED and not c["source_refs"]
        }
        self.assertEqual(sourceless, set(check.PENDING_OWNER_SOURCE_REFS))

    def test_a_stale_pending_entry_is_rejected(self):
        found = self.problems(lambda m: cell(m, "stars-bright-core", "name").update(source_refs=["hipparcos-i239"], route="core"))
        self.assertTrue(any("remove it from PENDING_OWNER_SOURCE_REFS" in p for p in found), found)


if __name__ == "__main__":
    unittest.main()
