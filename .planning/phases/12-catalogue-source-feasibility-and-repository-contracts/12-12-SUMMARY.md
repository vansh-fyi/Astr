---
phase: 12-catalogue-source-feasibility-and-repository-contracts
plan: "12"
subsystem: catalogue-identity
tags: [dart, go-router, legacy-ids, migration, saved-references, tdd]

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: plan 12-10 LegacyIdTable (genesis ledger projection) and seedSlugFor; plan 12-02 strict ObjectId
provides:
  - "routeObjectKey: /catalog/<canonical Astr ID> and /catalog/<legacy slug> load the same seed object"
  - "StoredObjectReference, SavedObjectReference, IReferenceStore, ILegacyReferenceMigrator, sealed ReferenceMigrationOutcome, ReferenceMigrationReport"
  - "LegacyReferenceMigrator: legacy seed key to canonical ID, idempotent, metadata preserved"
affects: [12-13, 12-14, phase-15, phase-18]

actuals:
  tokens: 5350
  tasks: 2
  commits: 4

plan_head_before: b02503da88b5e14fd3a55856f8aaaa2fa76bdf4f
plan_head_after: 71e94cf248b67e2bcf5bcf73a9649d8fb6c40cdd

tech-stack:
  added: []
  patterns:
    - "One tested function at the router edge; the route builder makes a single call and no screen or notifier changes"
    - "Unknown or non-seed canonical IDs pass through unchanged so the repository answers missing coverage, never confirmed absence"
    - "Migrator talks to storage only through a one-key store interface, proven by a spy over a whole-app state map"

key-files:
  created:
    - lib/features/catalog/data/legacy/legacy_route_id.dart
    - lib/features/catalog/domain/identity/saved_object_reference.dart
    - lib/features/catalog/data/legacy/legacy_reference_migrator.dart
    - test/features/catalog/data/legacy/legacy_route_id_test.dart
    - test/features/catalog/data/legacy/legacy_reference_migrator_test.dart
  modified:
    - lib/app/router/app_router.dart
    - website/content/source/lib/app/router/app_router.dart

key-decisions:
  - "routeObjectKey treats only strict ObjectId.tryParse text as canonical; lowercase, padded, path-like and oversize text is passed through unchanged"
  - "A canonical ID with no seed slug (Polaris, SQLite only) is passed through, so it reaches the repository as an unknown key and ends in missing coverage"
  - "migrateOne checks the strict canonical parse before the legacy table, so an ID the ledger never minted is still ReferenceAlreadyCanonical"
  - "migrateStore writes back only when at least one reference migrated, which makes a rerun a no-op and leaves unresolvable references byte-for-byte as stored"

patterns-established:
  - "Deep-copied unmodifiable metadata on reference types so a caller map cannot alias stored data"

requirements-completed: ["CAT-02"]

coverage:
  - id: D1
    description: "/catalog/<canonical Astr ID> and /catalog/sirius load the same seed object; unknown IDs end as missing coverage, never confirmed absence"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/data/legacy/legacy_route_id_test.dart#through the real seed repository"
        status: pass
      - kind: unit
        ref: "test/features/catalog/data/legacy/legacy_route_id_test.dart#every seed-backed object maps its canonical ID to its slug"
        status: pass
    human_judgment: false
  - id: D2
    description: "Crafted route parameters (lowercase, padded, path-like, empty, 200 characters) are passed through unchanged"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/data/legacy/legacy_route_id_test.dart#path-like, empty, whitespace-padded and oversize text is passed through"
        status: pass
    human_judgment: false
  - id: D3
    description: "Legacy saved references migrate to canonical IDs with metadata (nested list, map, null) and dates preserved; unresolvable references kept untouched"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/data/legacy/legacy_reference_migrator_test.dart"
        status: pass
    human_judgment: false
  - id: D4
    description: "The migrator touches only the object_references key, and a second run writes nothing"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/data/legacy/legacy_reference_migrator_test.dart#migrateStore reports the counts, writes only the reference list and leaves all other state identical"
        status: pass
      - kind: unit
        ref: "test/features/catalog/data/legacy/legacy_reference_migrator_test.dart#migrateStore a second run migrates nothing and does not write"
        status: pass
    human_judgment: false

duration: 12min
completed: 2026-12-07
status: complete
---

# Phase 12 Plan 12: Legacy Route and Saved-Reference Migration Boundary Summary

**The catalogue route now accepts a canonical Astr ID as well as a legacy slug through one tested function, and saved object references migrate to canonical IDs through the redirect table with metadata kept, unresolvable entries preserved and no other stored data touched.**

## Performance

- **Duration:** 12 min
- **Started:** 2026-12-07T05:42:07Z
- **Tasks:** 2 (tracer, TDD migration boundary)
- **Files modified:** 7 (5 created, 2 modified)

## Accomplishments

- `routeObjectKey` maps a strictly parsed canonical ID to its seed slug and returns every other parameter unchanged. `app_router.dart` changed by one import and one call in the `:objectId` builder. Every seed-backed canonical ID in the table maps to its slug; the canonical ID of Polaris (no seed slug) and `4000000000000` reach the real seed repository unchanged and end as `Availability.missingCoverage` with no object.
- The saved-reference contracts and `LegacyReferenceMigrator` exist with tests. No object reference is persisted today, so no UI, Hive adapter or route was added.
- The website mirror of `app_router.dart` was refreshed with the sync tool; `--check` reports `ok   94 source copies match the repository`, and it was the only mirror that changed.

## Task Commits

1. **Task 1 (tracer): routeObjectKey and the router call** - `25eafcd` (feat); website mirror in a separate commit `4c87720` (chore)
2. **Task 2 (TDD): saved-reference migration** - `aa9b8af` (test, RED), `71e94cf` (feat, GREEN)

**Plan metadata:** not committed; `commit_docs` is false, so nothing under `.planning/` was committed.

## TDD Notes (Task 2)

- **RED:** `aa9b8af` carries the test file, the contract types (needed to compile) and a placeholder migrator that resolves nothing. Running the target file gave 4 failures of 8 tests, each on a planned assertion: `Expected: <Instance of 'ReferenceMigrated'>  Actual: <Instance of 'ReferenceUnresolvable'>`, the same for `ReferenceAlreadyCanonical`, and `Expected: ReferenceMigrationReport(2, 1, 1)  Actual: ReferenceMigrationReport(0, 0, 0)` (and the second-run counts). No compile, import or fixture error. Semantic assessment: valid RED. The deep-copy test, the unknown-identifier test, the date/order test and the empty-store test pass against the placeholder because they describe behaviour a do-nothing migrator already satisfies; they stay as regression guards. `workflow.tdd_mode` is false and `flutter test` output is not a format the `check tdd-red-evidence` classifier reads, so the classifier was not run.
- **GREEN:** `71e94cf`, all 8 tests pass. No REFACTOR commit.
- Task 1 is a tracer and was written together with its test; it has no separate RED commit.

## Checks Actually Run

- `flutter test --no-pub test/features/catalog/data/legacy/legacy_route_id_test.dart test/app/router` - `All tests passed!` (+42)
- `flutter test --no-pub test/features/catalog/data/legacy/legacy_reference_migrator_test.dart` - `+8: All tests passed!`
- `flutter test --no-pub test/features/catalog/ test/app/router` - before: `+379`, after: `+395: All tests passed!` (8 route tests and 8 migrator tests added)
- `node website/scripts/sync-source.mjs` then `--check` - `ok   94 source copies match the repository (0 originals not present)`; `git status --short website` listed only `website/content/source/lib/app/router/app_router.dart`
- `flutter analyze lib/features/catalog/domain/identity lib/features/catalog/data/legacy test/features/catalog/data/legacy` - `No issues found!`
- `flutter analyze lib/app/router/app_router.dart` - 7 `always_specify_types` info lines, all pre-existing (the changed line, `routeObjectKey(...)`, is not among them; the `MaterialPage(` line at 134 was line 133 before and was already flagged).
- `git diff` of `app_router.dart` before commit: one added import line, one changed line.
- `grep -c "features/profile\|features/context"` on the migrator: `0`.
- Spy test asserts `accessedKeys` equals `{'object_references'}`.
- No network request and no production Worker, D1 or R2 call was made (D-03).

## Decisions Made

See `key-decisions` above.

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered

None.

## Known Stubs

None.

## Threat Flags

None. No new endpoint, auth path, runtime file access or schema. T-12-29 (crafted route parameter) and T-12-30 (migration altering saved data) are mitigated as planned and covered by tests.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness

- Plan 12-13 can document `routeObjectKey` and the migration boundary in `docs/catalogue-spec.md` section 3 and `docs/runtime-contracts.md` (owner-dirty files; the plan 12-13 executor must check them before editing).
- Phase 15 implements `IReferenceStore` over real storage; Phase 18 removes `routeObjectKey` when the real catalogue replaces the seed.

## Self-Check: PASSED

- Created files exist on disk: all five created files verified.
- Commits `25eafcd`, `4c87720`, `aa9b8af`, `71e94cf` are ancestors of HEAD; `git rev-list --count` from the recorded base gives 4.

---
*Phase: 12-catalogue-source-feasibility-and-repository-contracts*
*Completed: 2026-12-07*
