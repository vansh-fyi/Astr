---
phase: 12-catalogue-source-feasibility-and-repository-contracts
plan: "10"
subsystem: catalogue-identity
tags: [dart, python, riverpod, legacy-ids, generated-data, adapter, availability, capabilities, tdd]

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: plan 12-05 owner-approved genesis ledger (34 canonical objects, two-scope); plan 12-04 ICatalogLookup, CatalogLookup and CoverageScope; plan 12-07 ObjectCapabilities
provides:
  - "scripts/catalogue_id_ledger.py --emit-dart and --check-dart (ledger to Dart projection, byte-compared)"
  - "legacyGenesisData (generated const data, 34 entries) and LegacyIdTable, LegacyIdEntry, LegacyKey"
  - "LegacyCatalogLookupAdapter implements ICatalogLookup over ICatalogRepository with an exhaustive Availability switch"
  - "catalogLookupProvider (Provider<ICatalogLookup>), not consumed by any screen"
affects: [12-13, 12-14, phase-16, phase-18]

actuals:
  tokens: 14300
  tasks: 3
  commits: 5

plan_head_before: db4a8ad2437dc04404b2fbaa01a8844608dd87d3
plan_head_after: fa76df83ada0ae496148881ac74bae73a7830390

tech-stack:
  added: []
  patterns:
    - "Generated Dart data with a --check-dart gate plus a Dart test that re-parses the ledger, so a hand edit fails in both languages"
    - "Exhaustive switch over Availability with one arm per value and no default arm, so a new value is a compile error"
    - "A table or seed miss is an incomplete CoverageScope naming bundled-seed-v1; only an authoritative complete source can give a confirmed miss"

key-files:
  created:
    - lib/features/catalog/data/legacy/legacy_id_table_data.dart
    - lib/features/catalog/data/legacy/legacy_id_table.dart
    - lib/features/catalog/data/legacy/legacy_catalog_lookup_adapter.dart
    - lib/features/catalog/presentation/providers/catalog_lookup_provider.dart
    - test/features/catalog/data/legacy/legacy_catalog_lookup_adapter_test.dart
    - test/features/catalog/data/legacy/legacy_id_table_test.dart
    - test/features/catalog/presentation/providers/catalog_lookup_provider_test.dart
  modified:
    - scripts/catalogue_id_ledger.py

key-decisions:
  - "The adapter reads the seed's legacy Swiss identifier for presence only (one line) and never copies the value into CatalogObject"
  - "A payload-less available, partial or stale envelope is CatalogUnavailable (reason or malformedResponse), never CatalogNotFound"
  - "resolveAlias uses QueryMode.exact for a recognised namespace and QueryMode.alias for an unrecognised one"
  - "Constellations get riseSet supported with the same 'centre point only' note as position, matching what the app computes today; their lack of a magnitude makes photometry and the observing window unsupported"
  - "Ledger lines of kind merge, split and retire are not projected into the Dart table; redirects are applied by the redirect layer from plan 12-08"

patterns-established:
  - "Legacy identifiers resolve to one canonical ObjectId only through ledger-stated namespace keys (HIP, Messier, NGC, legacy_seed, legacy_sqlite_*)"

requirements-completed: ["CAT-02"]

coverage:
  - id: D1
    description: "Generated legacy-ID table data equal to the approved genesis ledger, with --emit-dart and --check-dart in the ledger tool"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/data/legacy/legacy_id_table_test.dart#the generated Dart data equals the genesis ledger entry for entry"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_id_ledger.py --check-dart lib/features/catalog/data/legacy/legacy_id_table_data.dart"
        status: pass
    human_judgment: false
  - id: D2
    description: "Seed and SQLite objects collapse to one canonical ID by stated namespace keys; every seed, CelestialBody and SQLite row has a key; andromeda and andromeda-galaxy stay distinct"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/data/legacy/legacy_id_table_test.dart"
        status: pass
    human_judgment: false
  - id: D3
    description: "LegacyCatalogLookupAdapter maps every Availability and FailureReason to the right CatalogLookup variant; no outage, seed miss or corrupt payload is a confirmed miss"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/data/legacy/legacy_catalog_lookup_adapter_test.dart#Availability mapping (D-11)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Derived capability set for all 32 seed objects, with no legacy ephemeris key carried"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/data/legacy/legacy_catalog_lookup_adapter_test.dart#every seed object follows the capability rule"
        status: pass
    human_judgment: false
  - id: D5
    description: "catalogLookupProvider exposes the contract and no screen, route or listing is switched"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/presentation/providers/catalog_lookup_provider_test.dart"
        status: pass
    human_judgment: false

duration: 4min
completed: 2026-12-07
status: complete
---

# Phase 12 Plan 10: Legacy ID Table and Seed Lookup Adapter Summary

**The owner-approved genesis ledger is projected into generated Dart data, and the bundled seed answers the stable ICatalogLookup contract through an adapter with an exhaustive Availability switch, derived capabilities and a provider no screen uses yet.**

## Performance

- **Duration:** 4 min
- **Started:** 2026-12-07T03:54:09Z
- **Completed:** 2026-12-07T03:58:29Z
- **Tasks:** 3 (tracer, adapter mapping and capabilities, table integrity and provider)
- **Files modified:** 8 (7 created, 1 modified)

## Accomplishments

- `scripts/catalogue_id_ledger.py --emit-dart` writes `legacy_id_table_data.dart` (34 entries) from `docs/data/catalogue-id-ledger.jsonl`; `--check-dart` exits non-zero with a FAIL line when the file differs from a fresh generation. The ledger itself was not touched.
- `LegacyIdTable.genesis` gives `canonicalFor`, `entryFor`, `seedSlugFor` and `entries`. Sirius, Vega, Betelgeuse, M31, M42 and M45 collapse to one canonical ID through HIP, Messier, NGC and legacy namespace keys; `andromeda` and `andromeda-galaxy` stay distinct; Polaris has an identity and a HIP key but no `legacy_seed` key.
- `LegacyCatalogLookupAdapter` resolves aliases and IDs through the real `CatalogRepositoryImpl`, which is unchanged. Pluto resolves to an incomplete `CatalogNotFound`, as does Polaris (without calling the repository).
- `catalogLookupProvider` is available and unused by any screen, route or notifier.

The Availability switch (seven arms, no wildcard or default):

```dart
return switch (envelope.availability) {
  Availability.available => _resolved(entry, envelope, ResolutionFreshness.current),
  Availability.partial => _resolved(entry, envelope, ResolutionFreshness.partial),
  Availability.stale => _resolved(entry, envelope, ResolutionFreshness.stale),
  Availability.missingCoverage => CatalogNotFound(_scopeOf(envelope, mode: mode, complete: false)),
  Availability.confirmedAbsence => CatalogNotFound(_scopeOf(envelope, mode: mode, complete: true)),
  Availability.unavailable => CatalogUnavailable(envelope.reason ?? FailureReason.providerUnavailable, message: envelope.message),
  Availability.corrupt => CatalogUnavailable(FailureReason.malformedResponse, message: envelope.message),
};
```

## TDD Notes

- **RED (Task 2):** the placeholder from the tracer returned `CatalogUnavailable(providerUnavailable)` for everything but `available` and unsupported capabilities. Running the new test file gave 22 failures of 31 tests, each on a planned assertion (for example `Expected: <Instance of 'CatalogResolved'>  Actual: CatalogUnavailable` for partial and stale, `Expected: FailureReason.timeout  Actual: FailureReason.providerUnavailable` for the reason mapping). No compile, import or fixture error was involved. Semantic assessment: valid RED, the target assertions failed for the intended reason. `workflow.tdd_mode` is false and the Dart `flutter test` output is not in a format the `check tdd-red-evidence` classifier reads, so the classifier was not run; the evidence is the captured run and the test commit.
- **GREEN (Task 2):** all 31 adapter tests pass. No REFACTOR commit was needed.
- **Task 3:** the table tests characterise the table written in Task 1, so they pass on first run and there is no meaningful RED; the provider test cannot compile before the provider exists. Both are recorded here rather than staged as an artificial failure.

## Task Commits

1. **Task 1: Tracer, ledger to Dart table data and the sirius slug through the real seed** - `414efed` (feat)
2. **Task 2: Availability and FailureReason mapping, seed capabilities** - `042ed77` (test, RED), `f546057` (feat, GREEN)
3. **Task 3: Table integrity tests and catalogLookupProvider** - `b89f089` (test), `fa76df8` (feat)

**Plan metadata:** committed with the final docs commit if `commit_docs` allows; `commit_docs` is false for this project, so no `.planning/` file was committed.

## Files Created/Modified

- `scripts/catalogue_id_ledger.py` - added `--emit-dart PATH` and `--check-dart PATH` (standard library only, no network)
- `lib/features/catalog/data/legacy/legacy_id_table_data.dart` - generated const data `legacyGenesisData` (do not edit)
- `lib/features/catalog/data/legacy/legacy_id_table.dart` - `LegacyKey`, `LegacyIdEntry`, `LegacyIdTable`
- `lib/features/catalog/data/legacy/legacy_catalog_lookup_adapter.dart` - the adapter and capability derivation
- `lib/features/catalog/presentation/providers/catalog_lookup_provider.dart` - `catalogLookupProvider`
- `test/features/catalog/data/legacy/legacy_catalog_lookup_adapter_test.dart` - 31 tests (tracer, mapping, misses, capabilities)
- `test/features/catalog/data/legacy/legacy_id_table_test.dart` - 12 tests (counts, coverage, collapses, ledger equality, malformed data)
- `test/features/catalog/presentation/providers/catalog_lookup_provider_test.dart` - 1 test

## Checks Actually Run

- `python3 scripts/catalogue_id_ledger.py --check --ledger docs/data/catalogue-id-ledger.jsonl` - `ok id ledger (49 lines)`
- `python3 scripts/catalogue_id_ledger.py --emit-dart ...` then `--check-dart ...` - `ok legacy id table data (34 entries)`
- `flutter test --no-pub test/features/catalog/` - `+345: All tests passed!`
- `flutter analyze` on `lib/features/catalog/data/legacy`, `catalog_lookup_provider.dart`, `test/features/catalog/data/legacy` and the provider test - `No issues found!`
- `flutter analyze lib/features/catalog test/features/catalog` reports 60 pre-existing info-level issues, all in files this plan did not touch (screens, widgets and their tests). None is in a file changed by this plan.
- Drift demonstration: changing `name: 'Sirius'` to `'Sirium'` in the generated file made the ledger-equality test fail (`Expected: 'Sirius'  Actual: 'Sirium'`) and `--check-dart` exit 1 with a FAIL line. The file was then restored from a scratch copy and `--check-dart` passed again.
- `git diff` over `catalog_repository_impl.dart`, `i_catalog_repository.dart`, `catalog_repository_provider.dart`, `lib/app`, and the catalogue screens and widgets is empty.

**Acceptance criteria:** `grep -c "LegacyIdEntryData("` on the generated file is 35, which is 34 entries plus the constructor declaration. The first line of the generated file says it is generated and not to be edited. `grep -n ephemerisId` on the adapter lists one line (the presence read).

**Test counts in `test/features/catalog/`:** 301 before this plan, 345 after (31 adapter, 12 table, 1 provider). The plan text quotes 189 existing tests; the directory had grown by earlier plans in this phase, so 301 is the measured baseline.

## Decisions Made

See `key-decisions` above. The constellation `riseSet` choice follows the app's current behaviour (`rise_set_provider` computes it for any object with a direction) and carries the same limit note as position.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Lint] Used `Ref` instead of the deprecated `ProviderRef` in the new provider**
- **Found during:** Task 3
- **Issue:** `catalogRepositoryProvider` uses `ProviderRef`, which the analyzer flags as deprecated; copying it would add a warning to a new file.
- **Fix:** `Provider<ICatalogLookup>((Ref ref) ...)`. The sibling provider was left unchanged as the plan requires.
- **Files modified:** `lib/features/catalog/presentation/providers/catalog_lookup_provider.dart`
- **Committed in:** `fa76df8`

**2. [Rule 1 - Lint] Replaced `forEach` closures with for loops in the table test**
- **Found during:** Task 3 (analyzer `cascade_invocations`)
- **Files modified:** `test/features/catalog/data/legacy/legacy_id_table_test.dart`
- **Committed in:** `b89f089`

---

**Total deviations:** 2 auto-fixed (both lint cleanups). **Impact on plan:** none on behaviour.

Plan interpretations (not deviations): the baseline test count differs from the plan text (above); Task 3 has no RED stage (above); the tracer's temporary handling returned `CatalogUnavailable` for a table miss, and Task 2 replaced it with an incomplete `CatalogNotFound` as the plan specified.

## Issues Encountered

None.

## Known Stubs

None. The adapter's doc comment calls the capability derivation a placeholder for the per-family models of Phase 16; it is a working derivation, not a stub that blocks this plan's goal.

## Threat Flags

None. No new endpoint, auth path, file access at runtime or schema. The Dart test reads `docs/data/catalogue-id-ledger.jsonl` locally. No network request and no production Worker, D1 or R2 call was made (D-03).

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness

- Plans 12-13 and 12-14 can document the adapter and refresh the website mirrors; `catalog_repository_impl.dart` symbols the website quotes are unchanged.
- Phase 18 can switch discovery and detail to `catalogLookupProvider`.

## Self-Check: PASSED

- Created files exist: all seven created files and the ledger tool change verified on disk.
- Commits `414efed`, `042ed77`, `f546057`, `b89f089`, `fa76df8` are ancestors of HEAD; `git rev-list --count` from the recorded base gives 5.

---
*Phase: 12-catalogue-source-feasibility-and-repository-contracts*
*Completed: 2026-12-07*
