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


def recon_cell(matrix, family, mode):
    return next(f for f in matrix["reconciliation"]["families"] if f["id"] == family)["cells"][mode]


def recon_op(matrix, op_id):
    return next(o for o in matrix["reconciliation"]["operations"] if o["id"] == op_id)


class ReconciliationRules(unittest.TestCase):
    """Phase 18 reconciliation (D-07, D-09, D-14): negative fixtures for each rule."""

    def problems(self, mutate):
        matrix = copy.deepcopy(MATRIX)
        mutate(matrix)
        return check.validate(matrix)

    def test_the_real_reconciliation_is_valid(self):
        self.assertEqual(check.validate_reconciliation(copy.deepcopy(MATRIX), {s["id"]: s for s in MATRIX["sources"]}), [])

    def test_every_family_and_mode_has_a_state_and_an_existing_artifact(self):
        for family in MATRIX["reconciliation"]["families"]:
            self.assertEqual(sorted(family["cells"]), sorted(MATRIX["vocab"]["modes"]))
            for cell_ in family["cells"].values():
                self.assertIn(cell_["state"], ("built", "gated", "open"))
                for rel in cell_["evidence"]:
                    self.assertTrue((check.ROOT / rel).is_file(), rel)

    def test_the_documented_counts_are_the_matrix_counts(self):
        counts = {"built": 0, "gated": 0, "open": 0}
        for family in MATRIX["reconciliation"]["families"]:
            for cell_ in family["cells"].values():
                counts[cell_["state"]] += 1
        text = (check.ROOT / "docs/catalogue-search-feasibility.md").read_text(encoding="utf-8")
        self.assertIn(f"{counts['gated']} are gated on an owner step and {counts['open']} are open", text)
        self.assertEqual(counts["built"], 0)

    def test_a_gated_cell_must_name_what_is_outstanding(self):
        found = self.problems(lambda m: recon_cell(m, "small-bodies", "exact").update(gate="none"))
        self.assertTrue(any("small-bodies mode exact" in p and "must name what is outstanding" in p for p in found), found)

    def test_a_built_cell_has_no_gate(self):
        found = self.problems(lambda m: recon_cell(m, "deep-sky-core", "exact").update(state="built"))
        self.assertTrue(any("deep-sky-core mode exact" in p and "built cell has gate none" in p for p in found), found)

    def test_evidence_must_be_a_file_that_exists(self):
        found = self.problems(lambda m: recon_cell(m, "stars-deep", "exact").update(evidence=["test/missing_test.dart"]))
        self.assertTrue(any("stars-deep mode exact" in p and "is not a file" in p for p in found), found)

    def test_evidence_cannot_leave_the_repository(self):
        found = self.problems(lambda m: recon_cell(m, "stars-deep", "exact").update(evidence=["../outside.txt"]))
        self.assertTrue(any("not a repository-relative path" in p for p in found), found)

    def test_a_cell_without_a_selected_source_must_be_open(self):
        def promote(matrix):
            recon_cell(matrix, "constellations", "name").update(state="gated")

        found = self.problems(promote)
        self.assertTrue(any("constellations mode name" in p and "no source is selected" in p for p in found), found)

    def test_a_built_cell_cannot_rest_on_an_uncleared_source(self):
        def promote(matrix):
            recon_cell(matrix, "small-bodies", "exact").update(state="built", gate="none")

        found = self.problems(promote)
        self.assertTrue(any("small-bodies mode exact" in p and "live-only-uncleared" in p for p in found), found)

    def test_a_family_cannot_be_dropped(self):
        found = self.problems(lambda m: m["reconciliation"]["families"].pop())
        self.assertTrue(any("must be exactly the declared set" in p for p in found), found)

    def test_a_mode_cannot_be_dropped(self):
        found = self.problems(lambda m: m["reconciliation"]["families"][1]["cells"].pop("typo"))
        self.assertTrue(any("stars-deep" in p and "cells must be exactly" in p for p in found), found)

    def test_eligibility_needs_permission_and_capture_each_on_its_own(self):
        found = self.problems(lambda m: recon_op(m, "jpl_sbdb_exact").update(production_eligible=True))
        self.assertTrue(any("jpl_sbdb_exact" in p and "each on its own" in p for p in found), found)
        found = self.problems(lambda m: recon_op(m, "jpl_sbdb_exact").update(production_eligible=True, live_evidence="captured"))
        self.assertTrue(any("jpl_sbdb_exact" in p and "each on its own" in p for p in found), found)
        found = self.problems(lambda m: recon_op(m, "jpl_sbdb_exact").update(production_eligible=True, permission="cleared"))
        self.assertTrue(any("jpl_sbdb_exact" in p and "each on its own" in p for p in found), found)

    def test_both_facts_recorded_force_a_stated_eligibility(self):
        found = self.problems(lambda m: recon_op(m, "jpl_sbdb_exact").update(permission="cleared", live_evidence="captured"))
        self.assertTrue(any("jpl_sbdb_exact" in p and "eligibility must be stated" in p for p in found), found)

    def test_no_operation_is_eligible_or_cleared_today(self):
        for op in MATRIX["reconciliation"]["operations"]:
            self.assertFalse(op["production_eligible"], op["id"])
            self.assertNotEqual(op["permission"], "cleared", op["id"])
            self.assertNotEqual(op["live_evidence"], "captured", op["id"])

    def test_every_registered_discovery_operation_is_reconciled(self):
        registered = {"sesame_name", "sesame_designation", "vizier_gaia_dr3", "esa_gaia_dr3", "jpl_sbdb_exact",
                      "jpl_sbdb_name", "celestrak_satcat_exact", "celestrak_satcat_name"}
        ids = {op["id"] for op in MATRIX["reconciliation"]["operations"]}
        self.assertTrue(registered <= ids, registered - ids)

    def test_the_satellite_limit_is_never_extended(self):
        def extend(matrix):
            matrix["reconciliation"]["boundaries"]["satellite_limit"]["extended"] = True

        found = self.problems(extend)
        self.assertTrue(any("satellite_limit must state extended false" in p for p in found), found)

    def test_a_gate_is_never_recorded_closed(self):
        def close(matrix):
            matrix["reconciliation"]["gates"][0]["state_at_phase_18_close"] = "closed"

        found = self.problems(close)
        self.assertTrue(any("reconciliation gate G1" in p and "never closed" in p for p in found), found)

    def test_a_built_case_has_no_gate_and_another_case_names_one(self):
        case = next(c for c in MATRIX["reconciliation"]["cases"] if c["state"] == "built")
        found = self.problems(lambda m: next(c for c in m["reconciliation"]["cases"] if c["id"] == case["id"]).update(gate="a gate"))
        self.assertTrue(any(case["id"] in p and "built case has gate none" in p for p in found), found)

    def test_markup_characters_are_rejected_in_the_reconciliation(self):
        found = self.problems(lambda m: recon_cell(m, "stars-deep", "name").update(built="a <b> tag"))
        self.assertTrue(any("cannot quote" in p for p in found), found)

    def test_the_open_items_carry_the_known_gaps(self):
        ids = {item["id"] for item in MATRIX["reconciliation"]["open_items"]}
        for needed in ("spk-id", "title-ellipsis", "pill-wrap", "glyphs", "red-mode-pill", "detail-overflow",
                       "no-verdict-families", "iss-handover", "unmeasured-limits", "check-docs-gap"):
            self.assertIn(needed, ids)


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
