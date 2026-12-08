---
phase: 12-catalogue-source-feasibility-and-repository-contracts
fixed_at: 2026-12-07T00:00:00Z
review_path: .planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-REVIEW.md
iteration: 1
findings_in_scope: 11
fixed: 11
skipped: 0
status: all_fixed
---

# Phase 12: Code Review Fix Report

**Fixed at:** 2026-12-07
**Source review:** .planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-REVIEW.md
**Iteration:** 1

**Summary:**
- Findings in scope: 11 (WR-01 to WR-11)
- Fixed: 11 (one with a part pending an owner decision, see WR-08)
- Skipped: 0

Verification ran in the main checkout (`workflow.use_worktrees` is false), not an isolated worktree. Before every commit: `flutter test test/features/catalog test/app`, `catalogue_identity_check.py --check`, `catalogue_matrix_check.py --check`, `catalogue_id_ledger.py --check --ledger docs/data/catalogue-id-ledger.jsonl`, `catalogue_capacity_check.py --check`, `catalogue_core_probe.py --check --inputs /tmp/astr-d0`, each also under `python3 -O`, and `node website/scripts/sync-source.mjs --check`. All green. No network request was made and no production endpoint was called. The owner's uncommitted files were never edited or staged (changed-line content verified identical to the baseline diff).

New Python test files (run directly, no framework): `scripts/test_catalogue_id_ledger.py`, `scripts/test_catalogue_matrix_check.py`, `scripts/test_catalogue_core_probe.py`.

## Fixed Issues

### WR-01: Lookup-state invariants are assert only
**Files modified:** `lib/features/catalog/domain/identity/catalog_lookup.dart`, `lib/features/catalog/domain/identity/identity_redirects.dart`, two test files, website mirror of `catalog_lookup.dart`
**Commit:** f340426
**Applied fix:** `CoverageScope`, `CatalogAmbiguous` and `SplitInto` throw `ArgumentError` in every build mode; `CatalogNotFound.isConfirmedMiss` also refuses a typo-mode or release-less scope. Tests that pinned `AssertionError` now pin `ArgumentError`; added a `SplitInto` test. Status: fixed, requires human verification (logic).

### WR-02: Retired redirect with no record answered a plain miss
**Files modified:** `identity_redirects.dart`, `scripts/catalogue_identity_check.py`, `docs/data/catalogue-identity-vectors.json` (+ mirror), redirects test
**Commit:** 66c2953
**Applied fix:** only a resolved retired record answers a retired identity; a missing or non-retired record is `malformedResponse`; an inner outage stays an outage. Python replica mirrored; vector case `retired_without_record` added. Status: fixed, requires human verification (logic).

### WR-03: Split targets bypassed the redirects
**Files modified:** `identity_redirects.dart`, `scripts/catalogue_identity_check.py`, vectors JSON (+ mirror), redirects test
**Commit:** df28ac6
**Applied fix:** each target is resolved through the decorator; candidates carry the surviving id (deduplicated); a split that splits again is flattened with a depth guard (`redirectMaxDepth`); an inner outage is returned instead of dropped. Vector cases `split_with_merged_target`, `split_that_lists_itself`. Status: fixed, requires human verification (logic).

### WR-04: Ledger check did not validate merge, split or retire lines
**Files modified:** `scripts/catalogue_id_ledger.py`, new `scripts/test_catalogue_id_ledger.py`
**Commit:** 01dabf5
**Applied fix:** merge needs exactly one target that is not the id; split needs two or more distinct targets, none the id; retire needs no target and a non-empty reason; one redirect line per id; merge cycles and chains over 8 hops are rejected. Negative fixtures for each.

### WR-05: ledger_head_sha256 was never verified
**Files modified:** `scripts/catalogue_id_ledger.py`, `scripts/test_catalogue_id_ledger.py`
**Commit:** 8dee98d
**Applied fix:** `check_ledger` on the repository ledger checks that it has at least the recorded line count and that the recorded line hashes to `ledger_head_sha256`.

### WR-06: existing_assignments discarded kept IDs on a parse error
**Files modified:** `scripts/catalogue_id_ledger.py`, `scripts/test_catalogue_id_ledger.py`
**Commit:** 4c0fab6
**Applied fix:** an unreadable existing proposal raises `LedgerError` (exit 1) instead of returning `{}`, so `--propose` cannot silently reshuffle IDs.

### WR-07: Validators pass vacuously under python -O
**Files modified:** `scripts/catalogue_identity_check.py`, `scripts/catalogue_capacity_check.py`
**Commit:** 0866325
**Applied fix:** all 124 and 6 `assert` statements became `require()` calls raising `CheckFailure` in every mode; both entry points print `FAIL ...` and exit 1. Verified `python3 -O` now raises on the drifted-limits case and all checks pass under `-O`.

### WR-08: Matrix validator accepted cells that contradict their sources
**Files modified:** `scripts/catalogue_matrix_check.py`, `docs/data/catalogue-source-matrix.json` (+ mirror), `docs/catalogue-d0-report.md` (generated block), new `scripts/test_catalogue_matrix_check.py`
**Commit:** 44d61aa
**Applied fix:** the validator now rejects (a) route core or static-blocks with rights not-used, (b) a coverage claim with empty `source_refs` (other than not-measured, unsupported-by-provider, no-source-selected), (c) a cell route that differs from the recorded route of its sources. Resolved from the matrix's own source rows: the five `solar-system` cells now carry route `not-used`, matching `jpl-planetary-kernel`; the generated D0 report table was regenerated (`--write-docs`, `--write-mdx` produced no other change).
**Needs owner decision (not invented):** the cells `stars-bright-core` name, alias and prefix claim `demonstrated-on-sample` / `documented-not-tested` from SIMBAD live probes but name no source, and the matrix has no SIMBAD source row. Adding one decides a new licence and rights claim, so these three cells are listed in `PENDING_OWNER_SOURCE_REFS` in the validator: every other source-less claim fails, and the check prints a `note` line for each of the three. The owner either adds a SIMBAD source row (then removes the entries; the validator fails on a stale entry) or changes the claim.

### WR-09: Forbidden-claims scan gaps
**Files modified:** `scripts/catalogue_matrix_check.py`, `scripts/test_catalogue_matrix_check.py`
**Commit:** 98b2ae1
**Applied fix:** `docs/catalogue-owner-gates.md`, `docs/session-handoff.md` and `docs/runtime-contracts.md` are scanned; the negation list is explicit negators only (plus "no ... guarantee/claim", "none", "remains/stays open"); sentences split on a dot followed by whitespace, not inside `v1.0` or after `e.g.`; seeded violations now include the weak words no, if and before.

### WR-10: Reference migrator non-atomic and duplicate policy
**Files modified:** `lib/features/catalog/domain/identity/saved_object_reference.dart`, `lib/features/catalog/data/legacy/legacy_reference_migrator.dart`, migrator test
**Commit:** b12d35d
**Applied fix:** `IReferenceStore.writeAll` replaced by `replaceIfUnchanged(expected, next)` (compare-and-set, must be atomic in the implementation); the migrator re-reads and retries up to three times, then throws `ReferenceStoreConflict` having written nothing. Duplicate policy documented and pinned: two rows for one object stay two rows (migration never merges or drops saved data). Note: `docs/runtime-contracts.md` line 347 does not mention `writeAll`, so no doc edit was needed there. Status: fixed, requires human verification (logic).

### WR-11: --core-out could delete or overwrite any tracked file
**Files modified:** `scripts/catalogue_core_probe.py`, new `scripts/test_catalogue_core_probe.py`
**Commit:** 1a152aa
**Applied fix:** the core must live outside the repository and may replace only an empty or SQLite file; the record path must end in `.json` and may overwrite only an earlier core probe record (label check) and not the core file. Both guards run before any read or write.

### WR-08 follow-up: SIMBAD added as a live-only source
**Files modified:** `docs/data/catalogue-source-matrix.json` (and its website mirror), `scripts/catalogue_matrix_check.py`, `scripts/test_catalogue_matrix_check.py`, `docs/catalogue-d0-report.md`, `docs/catalogue-source-questions.md`, `website/content/catalogue-paths.mdx`
**Commit:** 098a866
**Applied fix:** new source row `simbad` (live-only, `live-only-uncleared`, label candidate, request `drafted-unsent` through the generic CDS wording of the discovery-provider draft; no sent date, no licence grant claimed, bundling not cleared, acknowledgement recorded as a requested not mandated credit, rate figure marked confirm on the SIMBAD page before shipping). The `stars-bright-core` name, alias and prefix cells already had route `live-only` and `live-only-uncleared`, so only their `source_refs` changed to `simbad`; their coverage statuses and the unsupported typo cell are unchanged. `PENDING_OWNER_SOURCE_REFS` is now empty (stale-entry and unlisted source-less rejection kept and tested). Register count 17 to 18 in the matrix G1 text and the D0 report section 9 text. `docs/session-handoff.md` still says 17 sources (9 drafted, 8 none needed): owner-dirty, left untouched. Gates G1 to G6 unchanged. Status: fixed.

---

_Fixed: 2026-12-07_
_Fixer: Claude (gsd-code-fixer)_
_Iteration: 1_
