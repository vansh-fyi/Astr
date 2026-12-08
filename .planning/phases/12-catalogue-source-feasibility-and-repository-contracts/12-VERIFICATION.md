---
phase: 12-catalogue-source-feasibility-and-repository-contracts
verified: 2026-12-08T09:00:00Z
status: passed
score: 8/8 must-haves verified (1 by owner-accepted override)
covered_files:
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-01-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-01-SUMMARY.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-02-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-02-SUMMARY.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-03-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-03-SUMMARY.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-04-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-04-SUMMARY.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-05-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-05-SUMMARY.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-06-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-06-SUMMARY.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-07-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-07-SUMMARY.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-08-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-08-SUMMARY.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-09-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-09-SUMMARY.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-10-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-10-SUMMARY.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-11-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-11-SUMMARY.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-12-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-12-SUMMARY.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-13-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-13-SUMMARY.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-14-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-14-SUMMARY.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-15-PLAN.md"
  - ".planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-15-SUMMARY.md"
  - "docs/catalogue-d0-report.md"
  - "docs/catalogue-owner-gates.md"
  - "docs/catalogue-source-questions.md"
  - "docs/data/catalogue-bucket-gate.json"
  - "docs/data/catalogue-budget-model.json"
  - "docs/data/catalogue-core-probe.json"
  - "docs/data/catalogue-id-decisions.json"
  - "docs/data/catalogue-id-ledger.jsonl"
  - "docs/data/catalogue-identity-vectors.json"
  - "docs/data/catalogue-source-matrix.json"
  - "integration_test/catalogue_capacity_probe_test.dart"
  - "lib/app/router/app_router.dart"
  - "lib/features/catalog/data/legacy/legacy_catalog_lookup_adapter.dart"
  - "lib/features/catalog/data/legacy/legacy_id_table.dart"
  - "lib/features/catalog/data/legacy/legacy_id_table_data.dart"
  - "lib/features/catalog/data/legacy/legacy_reference_migrator.dart"
  - "lib/features/catalog/data/legacy/legacy_route_id.dart"
  - "lib/features/catalog/domain/identity/capability.dart"
  - "lib/features/catalog/domain/identity/catalog_lookup.dart"
  - "lib/features/catalog/domain/identity/catalog_object.dart"
  - "lib/features/catalog/domain/identity/catalogue_limits.dart"
  - "lib/features/catalog/domain/identity/identity_record.dart"
  - "lib/features/catalog/domain/identity/identity_redirects.dart"
  - "lib/features/catalog/domain/identity/namespaced_alias.dart"
  - "lib/features/catalog/domain/identity/object_id.dart"
  - "lib/features/catalog/domain/identity/saved_object_reference.dart"
  - "lib/features/catalog/domain/identity/source_record.dart"
  - "lib/features/catalog/domain/repositories/i_catalog_lookup.dart"
  - "lib/features/catalog/presentation/providers/catalog_lookup_provider.dart"
  - "scripts/catalogue_capacity_check.py"
  - "scripts/catalogue_core_probe.py"
  - "scripts/catalogue_id_ledger.py"
  - "scripts/catalogue_identity_check.py"
  - "scripts/catalogue_matrix_check.py"
  - "scripts/test_catalogue_core_probe.py"
  - "scripts/test_catalogue_id_ledger.py"
  - "scripts/test_catalogue_matrix_check.py"
  - "website/content/catalogue-paths.mdx"
covered_digest: "v3:sha256:0eb81bf1e018127800bef3ca00f501f392106616915a40f11d2e7688aff0a4c4"
behavior_unverified: 0
overrides_applied: 1
overrides:
  - must_have: "SC2: Named-phone, storage, download and read measurements justify core/index/pack budgets and an enforceable zero-operating-cost delivery design"
    reason: "Owner deferred the D-05 on-device probe and Cloudflare O3 (range/cache test) and O4 (kill-switch rehearsal) and accepted that Phase 12 closes with budgets that remain proposals and the kill switch unrehearsed. Production source adoption, publication and Phase 15 artifact publication stay blocked on G1 to G6, D-05 and the bucket gate regardless. Phase 15 and Phase 20 carry the measurements."
    accepted_by: "owner (vanshgrover.work@gmail.com), 12-UAT.md test 1"
    accepted_at: "2026-12-07T18:35:24Z"
re_verification:
  previous_status: human_needed
  previous_score: 7/8
  gaps_closed: []
  gaps_remaining: []
  regressions: []
---

# Phase 12: Catalogue source feasibility and repository contracts Verification Report

**Phase Goal:** Close source/coverage/cost gates and define one stable catalogue repository before production adoption. (D0 / D1; prerequisite to final C4.)
**Verified:** 2026-12-08
**Status:** passed, with one owner-accepted override (SC2)
**Re-verification:** Yes. The 2026-12-07 report was `human_needed` 7/8; its four human items were resolved by the owner in 12-UAT.md (4/4 pass) and the code-review fixes WR-01 to WR-11 landed afterwards. Every previously verified item was re-checked against the current code, not carried forward.

## Verdict in one paragraph

Read this before relying on `status: passed`. The contract half of the goal (one stable catalogue contract: identities, namespaces, aliases, provenance, ambiguity, capabilities, redirects, legacy migration) is achieved and re-run today, including after the review fixes. The gate half ("close the source, coverage and cost gates") is NOT achieved in substance: G1 and G4 and G6 are open, G2, G3 and G5 are only narrowed, no request has been sent to any provider, `docs/data/catalogue-device-measurements.json` does not exist, the Cloudflare bucket gate is `partial` (O3 and O4 null), and the budget model is an assumed model. The owner knowingly accepted that deferral (12-UAT.md test 1), so ROADMAP success criterion 2 is carried as `PASSED (override)`, not as a pass on evidence. The override accepts closing Phase 12 with the gates openly open. It does not unblock production source adoption, publication or Phase 15 artifact publication, which stay blocked on G1 to G6, D-05 and the bucket gate. Owner acceptance is not treated as evidence of anything the code does not do.

## Goal Achievement

### Observable Truths (ROADMAP success criteria are the contract)

| # | Truth | Status | Evidence |
| --- | --- | --- | --- |
| 1 | SC1: Every declared object family and every search mode has a named coverage and rights status; unresolved permissions remain explicit gates | VERIFIED | Re-counted today from `docs/data/catalogue-source-matrix.json`: 8 families x 5 modes = 40 cells, none with a blank `coverage_status` or `rights_status`; 18 sources; gates G1 to G6 with `state_at_phase_12_close` (G1 open, G2 narrowed, G3 narrowed, G4 open, G5 narrowed, G6 open). `catalogue_matrix_check.py --check` and `--check-mdx` exit 0. The three `stars-bright-core` name/alias/prefix cells that were pending an owner source decision now cite the new `simbad` source (live-only, `live-only-uncleared`, request `drafted-unsent`); `PENDING_OWNER_SOURCE_REFS` is `frozenset()` (scripts/catalogue_matrix_check.py:58) and the only remaining source-less `stars-bright-core` cell is `typo`, which is the explicit unsupported-by-provider case the validator allows. Ten requests are `drafted-unsent`, eight sources `not-needed`, none sent. The review fix (44d61aa) makes the validator reject route/rights contradictions, source-less coverage claims and a cell route that differs from its sources' routes; 14 unit tests exercise that. |
| 2 | SC2: Named-phone, storage, download and read measurements justify core/index/pack budgets and an enforceable zero-operating-cost delivery design; alerts are not treated as a cap | PASSED (override), not met on evidence | Override: owner deferred the D-05 device probe and Cloudflare O3/O4, accepted by the owner in 12-UAT.md test 1 on 2026-12-07. Still true in the codebase today (re-run): `catalogue_capacity_check.py --measurements docs/data/catalogue-device-measurements.json --allow-missing` returns state `not-measured` (file absent); `--bucket-gate` returns state `partial`; `--budget` prints "assumed model; not measured" and a 28.80 USD overage scenario at 50,000 installs, with the note that alerts are not a cap and the kill switch cannot refund. What does exist and was re-run: the validator and its rejecting fixtures under `python3 -O` (emulator, debug build, string booleans, alert-as-cap, hand-typed state all rejected, exit 0), the owner runbook, and the on-device probe `integration_test/catalogue_capacity_probe_test.dart` (never run on a device). So the design and the evidence framework are delivered; the measurement and the enforcement rehearsal are not. |
| 3 | SC3: One catalogue contract represents stable identities, namespaces, aliases, source provenance, ambiguity and capabilities; legacy-reference migration preserves user metadata | VERIFIED | `lib/features/catalog/domain/identity/*` and `domain/repositories/i_catalog_lookup.dart`. `CatalogLookup` is sealed (resolved, ambiguous, notFound(scope), unavailable(reason)). After review fix WR-01 the invariants are real checks that throw `ArgumentError` in every build mode (catalog_lookup.dart:47, 50, 142, 145; identity_redirects.dart:40), not `assert`. WR-02/WR-03 (identity_redirects.dart:189-265): a retired id without a retired record is `malformedResponse`, never a plain miss; split targets resolve through the redirects with a depth guard (`redirectMaxDepth`) and an inner outage is returned, not dropped. WR-10: `IReferenceStore.replaceIfUnchanged` compare-and-set with bounded retry and `ReferenceStoreConflict` (legacy_reference_migrator.dart:32-61); user metadata and `savedAt` carried through. `LegacyIdTable` 34 entries equal the 49-line ledger (`--check-dart` ok). `routeObjectKey` wired at app_router.dart:133 (imported at line 6). `flutter test --no-pub test/features/catalog test/app`: 415 passed, 0 failed (run by this verifier after the fixes). The orchestrator's full `flutter test` (1949 passed, 12 skipped, 0 failed) was not re-run by me. |
| 4 | SC4: Cleared fixture examples and repository/provider contract documentation agree; prototypes and candidates stay labelled | VERIFIED (one documentation drift, see Anti-Patterns) | `python3 -O scripts/catalogue_identity_check.py --check` ok (object_ids, aliases, limits, lookup, capabilities, source_records, redirects, identity_records); `dart run scripts/astr_catalogue_paths.dart` ok (27 reads) against the same shared vectors; `node website/scripts/sync-source.mjs --check` 97 copies match; matrix, D0 report and site page tables agree (`--check`, `--check-mdx`). The prototype core is labelled "desktop; not a phone measurement; not shipped" and records `bright_stars.included: false` with its reason. AT-HYG and COBS stay `candidate-not-adopted`. The drift: `docs/session-handoff.md` still says the register has 17 sources with 9 drafted (lines 32 and 84) while the matrix and D0 report say 18 with 10. That file is owner-dirty and the fixer left it untouched; it is a status document, not a fixture or a contract document, so it does not defeat this criterion, but it is stale and should be corrected. |
| 5 | No gate is silently closed and no unmeasured figure is presented as measured | VERIFIED | Gate states as above and re-run; nothing claims a gate closed, a measured budget or a zero-cost guarantee. The forbidden-claims scan now also covers the handoff, owner-gates and runtime-contracts files (98b2ae1) and passes. |
| 6 | D-08/D-10: opaque, never-derived Astr IDs minted once in an append-only hash-chained ledger the owner approved | VERIFIED | `catalogue_id_ledger.py --check --ledger docs/data/catalogue-id-ledger.jsonl` ok (49 lines). WR-05 is now machine-enforced: the check verifies at least the recorded line count and that the recorded line hashes to `ledger_head_sha256` (scripts/catalogue_id_ledger.py:290). WR-04: merge, split and retire lines are validated, with negative fixtures (scripts.test_catalogue_id_ledger). Owner approval ("approve-two-scope") is recorded in the 12-05 summary. |
| 7 | D-09: seed IDs, SQLite DSO/star IDs, persisted references and route paths are inventoried and preserved | VERIFIED | Ledger and `LegacyIdTable` cover the seed slugs and the SQLite-only Polaris; no persisted object-reference store exists in `lib` (migrator is a seam, `IReferenceStore`); route boundary wired and tested. |
| 8 | D-11/D-13: `ICatalogRepository` stays behind an adapter; no SQLite alias index or search wiring is built | VERIFIED | `LegacyCatalogLookupAdapter` wraps `ICatalogRepository` with an exhaustive `Availability` switch; `grep catalogLookupProvider lib` finds only its definition, so no screen consumes it; no search or index code exists. |

**Score:** 8/8 truths verified (7 on evidence, 1 `PASSED (override)`); 0 present-but-behavior-unverified.

### Deferred Items

None. Phases 15 and 20 carry the measurements per the override, but the roadmap text for those phases was not matched against SC2 as a deferral because the owner override, not a later-phase match, is what closes it.

### Required Artifacts

`verify.artifacts` across all 15 plans: every declared artifact exists and is substantive except one.

| Artifact | Expected | Status | Details |
| --- | --- | --- | --- |
| `docs/data/catalogue-source-matrix.json` | rights/coverage/gate matrix | VERIFIED | 18 sources, 8 families, 40 cells, 6 gates |
| `scripts/catalogue_matrix_check.py` + `test_catalogue_matrix_check.py` | checker, renderer, tests | VERIFIED | `--check`, `--check-mdx` exit 0; 14 tests pass |
| `lib/features/catalog/domain/identity/*.dart` | contract types | VERIFIED | substantive, tested |
| `lib/features/catalog/domain/repositories/i_catalog_lookup.dart` | `ICatalogLookup` | VERIFIED | `resolveId`, `resolveAlias` only; free-text search deferred to Phase 18 |
| `lib/features/catalog/data/legacy/*.dart` | table, adapter, migrator, route key | VERIFIED | wired to provider and router |
| `docs/data/catalogue-id-ledger.jsonl`, `catalogue-id-decisions.json` | genesis ledger | VERIFIED | 49 lines, chain and head hash checked |
| `docs/data/catalogue-bucket-gate.json` | owner gate record | PARTIAL by design | state `partial`; covered by the SC2 override |
| `docs/data/catalogue-device-measurements.json` | D-05 phone measurements | MISSING, covered by the SC2 override | validator reports `not-measured` |
| `docs/data/catalogue-budget-model.json` | budget model | VERIFIED as an assumed model | inputs flagged assumed |
| `integration_test/catalogue_capacity_probe_test.dart` | on-device probe | PRESENT, never run on a device | covered by the SC2 override |
| `website/content/catalogue-paths.mdx` + 4 mirrors | site page | VERIFIED | 200 percent root text checked by the owner (12-UAT.md test 2: pass); mirrors match |

### Key Link Verification

`verify.key-links` reported 7 of 15 plans with unmatched links; every miss is a literal-path pattern against a data file or generator whose coupling is by file content, not by a path string. I checked the load-bearing ones by hand:

| From | To | Via | Status | Details |
| --- | --- | --- | --- | --- |
| `app_router.dart` | `legacy_route_id.dart` | import line 6, `routeObjectKey` line 133 | WIRED | tool miss is a pattern artefact |
| `LegacyCatalogLookupAdapter` | `ICatalogRepository`, `LegacyIdTable` | constructor, import line 9 | WIRED | |
| `catalogLookupProvider` | `LegacyCatalogLookupAdapter` | Riverpod `Provider` | WIRED | no consumer screen, by design |
| Vectors JSON | Dart and Python checks | `object_id_test.dart:18`, `catalogue_identity_check.py:34` | WIRED | both sides pass |
| Ledger | `legacy_id_table_data.dart` | generated | WIRED | `--check-dart` ok (34 entries) |
| Matrix | D0 report and site tables | `--check`, `--check-mdx` | WIRED | |
| `LegacyReferenceMigrator` | a reference store | `IReferenceStore` | NOT WIRED, by design | no store exists; seam for Phase 15 |

### Data-Flow Trace (Level 4)

| Artifact | Data | Source | Real data | Status |
| --- | --- | --- | --- | --- |
| `LegacyCatalogLookupAdapter` | `CatalogResolved.object` | `ICatalogRepository.getObjectData` (bundled seed) | Yes | FLOWING |
| `LegacyIdTable` | entries | generated from the owner-approved ledger | Yes | FLOWING |
| Site matrix tables | rows | generated from matrix JSON, checked by `--check-mdx` | Yes | FLOWING |

### Behavioral Spot-Checks

| Behavior | Command | Result | Status |
| --- | --- | --- | --- |
| Catalogue and app behaviour | `flutter test --no-pub test/features/catalog test/app` | 415 passed, 0 failed | PASS |
| Identity vectors, Dart and Python | `python3 -O scripts/catalogue_identity_check.py --check`; `dart run scripts/astr_catalogue_paths.dart` | ok; ok (27 reads) | PASS |
| Validators fail rather than pass vacuously under `-O` (WR-07) | `python3 -O -c "check_limits({'bogus':1})"` | raises `CheckFailure`; no `assert` statements remain in either validator | PASS |
| Capacity validator rejects bad evidence | `python3 -O scripts/catalogue_capacity_check.py --check` | all reject fixtures reject, exit 0 | PASS |
| Ledger and table integrity | `catalogue_id_ledger.py --check --ledger ...`; `--check-dart lib/.../legacy_id_table_data.dart` | ok (49 lines); ok (34 entries) | PASS |
| Matrix and page agree | `catalogue_matrix_check.py --check`, `--check-mdx` | ok; ok | PASS |
| Python unit tests | `python3 -m unittest scripts.test_catalogue_matrix_check scripts.test_catalogue_id_ledger scripts.test_catalogue_core_probe` | 38 tests OK (one printed `FAIL ...` line is the expected output of the negative core-probe test) | PASS |
| Source mirrors | `node website/scripts/sync-source.mjs --check` | 97 copies match | PASS |
| Device measurements | `--measurements ... --allow-missing` | `not-measured` | OPEN, covered by override |
| Bucket gate | `--bucket-gate docs/data/catalogue-bucket-gate.json` | `partial`, no problems | OPEN, covered by override |
| Full workspace `flutter test` | not re-run | orchestrator reported 1949 passed, 12 skipped, 0 failed | NOT INDEPENDENTLY RE-RUN |

The website chain (`tsc`, lint, two builds, consistency and HTTP checks) was not re-run by this verifier.

### Probe Execution

SKIPPED. The phase declares no `probe-*.sh`; its executable checks are the Python and Dart validators above, all run.

### Requirements Coverage

| Requirement | Source Plans | Description | Status | Evidence |
| --- | --- | --- | --- | --- |
| CAT-01 | 12-01, 12-03, 12-06, 12-09, 12-11, 12-13, 12-14, 12-15 | Per-family coverage/search/source-rights matrix and measured phone/storage/read budgets; enforceable zero-operating-cost delivery before production adoption/publication | PARTIAL, owner-accepted deferral | Matrix, rights register, validators, budget model and runbook delivered (truths 1, 5). The "measured phone/storage/read budgets" and "enforceable" clauses are not delivered; the SC2 override closes the phase around that, it does not satisfy the requirement. Recommendation: leave CAT-01 as Pending in REQUIREMENTS.md, or mark it partial, until the measurements exist. |
| CAT-02 | 12-02, 12-04, 12-05, 12-07, 12-08, 12-10, 12-12, 12-13, 12-14, 12-15 | One repository contract with stable identities, namespaced aliases, provenance, legacy-ID migration preserving saved references, ambiguity distinct from identity | SATISFIED at Phase 12 scope | Truths 3, 6, 7, 8. The full repository over local/static/live paths belongs to Phases 15 and 18. |

Every plan `requirements` ID (CAT-01, CAT-02) is accounted for. Orphaned requirements: none (REQUIREMENTS.md maps only CAT-01 and CAT-02 to Phase 12).

### Anti-Patterns Found

TBD/FIXME/XXX grep over `lib/features/catalog`, the catalogue scripts, their tests, the probe and the site page: no hits.

| File | Finding | Severity | Effect |
| --- | --- | --- | --- |
| `docs/session-handoff.md:32,84` | Says 17 sources / 9 drafted requests ("the nine drafted requests"); matrix and D0 report say 18 / 10 after SIMBAD was added in 098a866. The matrix checker's scan does not compare counts, so nothing flags it. | Warning | Documentation drift in an owner-dirty status file. One-line fix. Not a must-have failure: it is not a fixture, contract or gate-state claim. |
| `ROADMAP.md` Phase 12 | Shows 13/15 plans executed and unticked 12-14 and 12-15 although both have summaries and commits; REQUIREMENTS.md CAT-01/CAT-02 Pending. | Info | Orchestrator bookkeeping, not counted. |
| `12-REVIEW-DISPOSITION.md` | WR-01 to WR-11 `fixed` (the table still carries a stale note on WR-08 saying three cells await an owner decision; 098a866 resolved that and `PENDING_OWNER_SOURCE_REFS` is empty). IN-01 to IN-05 `open`, owner accepted that state. | Info | Info-level findings only; none touches a truth. The WR-08 note is stale. |
| Recorded-but-unverified | Review fixes WR-01 to WR-03 and WR-10 are marked "requires human verification (logic)" in 12-REVIEW-FIX.md. I confirmed the code changes and that 415 catalog and app tests pass; I did not independently review the redirect logic beyond reading it. | Info | Covered by passing tests. |

### Human Verification Required

None outstanding. The four items from the previous report were resolved by the owner in 12-UAT.md (4/4 pass): SC2 deferral accepted (recorded above as an override), site page at 200 percent root text passed, capability name `photometry` confirmed, review ledger state accepted.

### Gaps Summary

No code-level or documentation-level gap blocks a must-have. SC2 is carried as an owner-accepted override and remains unmet on evidence. What the override does and does not cover:

- It accepts closing Phase 12 with budgets as proposals, the kill switch unrehearsed, and the gates G1 to G6 open or narrowed.
- It does not unblock production catalogue source adoption, publication or Phase 15 artifact publication; those stay blocked on G1 to G6, D-05 and the bucket gate.
- It does not satisfy CAT-01's "measured" and "enforceable" wording.

Follow-up for the orchestrator (not blocking): correct the 17/9 counts in `docs/session-handoff.md`, refresh the stale WR-08 note in the disposition table, tick 12-14 and 12-15 in ROADMAP.md, and keep CAT-01 Pending or partial.

---

_Verified: 2026-12-08_
_Verifier: Claude (gsd-verifier)_
