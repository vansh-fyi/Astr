---
phase: 16-per-family-observing-support
plan: "06"
subsystem: data
tags: [riverpod, hive-ce, owned-cache, recents, identity-notes, jpl-sbdb, celestrak, offline]

requires:
  - phase: 16-per-family-observing-support
    provides: 16-02 typed observing contract; 16-03 and 16-04 observing adapters; 16-05 provider clients
  - phase: 15-catalogue-artifacts-and-owned-caches
    provides: Recents ownership ledger, owned cache and identity notes
provides:
  - catalogueObservingProvider (CatalogueDeviceObserving) with resolveExactProviderOrbit and retainOrbit
  - OrbitSolutionRepository with typed lookup results and a generation-bound reopen
  - IdentityNoteLookup so the observing service resolves device identities
  - CatalogueIdentityNotes.readOrBind and readByAlias; CatalogueOwnedCache.readFetchedSlot and removeFetched
  - opt-in native smoke harness for plan 16-08
affects: [16-07, 16-08, 17, 18]

actuals:
  tokens: 22300
  tasks: 2
  commits: 2
commits: 2
plan_head_before: 4004551e39644c8e902c57651189d8a5f481c5b9
plan_head_after: 63c6eb6e4322f50cd82f01b15513924e418c54dd

tech-stack:
  added: []
  patterns:
    - "Identity note first, orbit bytes only under a Recents owner"
    - "A stored payload is re-read by the provider parser and checked against its key, owner and fingerprint"
    - "Refresh interval, element age and request limits are separate clocks"

key-files:
  created:
    - lib/features/catalog/data/repositories/orbit_solution_repository.dart
    - lib/features/catalog/presentation/providers/catalogue_observing_provider.dart
    - test/features/catalog/data/services/catalogue_orbit_integration_test.dart
    - integration_test/orbit_provider_native_smoke_test.dart
  modified:
    - lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart
    - lib/features/catalog/data/owned_cache/catalogue_recents_store.dart
    - lib/features/catalog/data/services/catalogue_observing_impl.dart
    - lib/hive/hive.dart
    - docs/runtime-contracts.md
    - docs/orbit-provider-contracts.md

key-decisions:
  - "A retained SBDB solution is used for 1 day and a GP set for 2 hours before the provider is asked again; a failed refresh falls back to the retained one"
  - "A provider statement that a satellite decayed, or that it holds no current elements or record, drops the retained set"
  - "Only an SPK ID or a NORAD catalogue number is accepted; designations and names are not"

requirements-completed: []  # CAT-07 spans later plans in this phase

coverage:
  - id: D1
    description: "An exact lookup writes one identity note, never a visit or orbit bytes; an explicit visit retains one slot"
    requirement: CAT-07
    verification:
      - kind: integration
        ref: "test/features/catalog/data/services/catalogue_orbit_integration_test.dart#a lookup, a visit and a restart"
        status: pass
    human_judgment: false
  - id: D2
    description: "A retained solution reopens offline after restart with its fetch date; stale, decayed and unavailable cases compute nothing"
    requirement: CAT-07
    verification:
      - kind: integration
        ref: "test/features/catalog/data/services/catalogue_orbit_integration_test.dart#artificial satellites, comets and asteroids"
        status: pass
    human_judgment: false
  - id: D3
    description: "Eviction, reopening, merge, changed inputs and older answers write nothing"
    verification:
      - kind: integration
        ref: "test/features/catalog/data/services/catalogue_orbit_integration_test.dart#late completion"
        status: pass
    human_judgment: false
  - id: D4
    description: "The production providers work against the live sources on a device"
    requirement: CAT-07
    verification: []
    human_judgment: true
    rationale: "The harness has not run against a provider; plan 16-08 needs the owner's approval"

completed: 2026-12-20
status: complete
---

# Phase 16 Plan 06: Observing service with owned orbit solutions Summary

**One device observing service that binds a durable identity to an exact SBDB or NORAD lookup, retains its orbit only under a Recents owner and reopens it offline after restart; tested with fake transports only, and no screen calls it.**

## Performance

- **Run:** one session on 2026-12-20, ending about 05:48Z. The start was not recorded; it was after the 16-05 commit at 05:33Z.
- **Tasks:** 2 of 2
- **Files:** 10 across both commits

## Task Commits

1. **Task 1: reopen an owned solution through the observing service** - `3a2f160` (feat, tracer). Its verification was re-run before Task 2.
2. **Task 2: expiry, provider failure and ownership races** - `63c6eb6` (test)

Planning files stay on disk and are not committed. No website file changed.

## Verification

| Check | Result |
| --- | --- |
| `flutter test --no-pub` on the new integration test, `owned_cache` and `domain/identity` | 283 passed (29 in the new file) |
| `flutter build web --no-pub` | built. `lib/main.dart` does not import the new provider, so this did not compile it |
| Web build of a temporary entry point that does import it (removed afterwards) | built |
| `flutter test --no-pub`, full suite | 1 failure, 12 skipped, the rest passed. The failure is `input_recovery_provider_test.dart`, already in `deferred-items.md`; it passed alone 3 of 3 |
| `flutter analyze` on the new and test files | no issues |
| `flutter analyze`, whole repository | errors only under `website/content` and `archive/common`; none in `lib`, `test` or `integration_test` |
| Smoke harness with no defines, run from a temporary copy under `test/` | all skipped, no request |
| `website/scripts/sync-source.mjs --check` | 121 source copies match |

**Reference results:** none apply; this plan adds no computation. Outputs before and after restart are compared with each other.

**Unrun:** the smoke harness on any device and against any provider; device behaviour; website checks beyond the mirror check and visual review (no rendered surface changed).

**TDD:** neither task is a TDD task. The cases were written after the code.

## Deviations from Plan

**1. [Rule 3 - Blocking] Policy box opened in `lib/hive/hive.dart`**
- The plan's file list has no place for the `Box<String>` that `HiveProviderPolicyStore` needs. Added `openOrbitProviderPolicyBox`, called from `initHive`. Commit `3a2f160`.

**2. [Rule 2 - Missing critical] `IdentityNoteLookup`**
- The observing service resolves each request's object, and no lookup knew a device identity minted here. It answers after the installed catalogue. Commit `3a2f160`.

**3. [Rule 1 - Bug] Shared in-flight request and withdrawn-set removal**
- A caller without a known identity could have joined a request that binds none; requests are now shared only between callers with the same identity. Removing a withdrawn set now checks the request's currency inside the commit. Commit `63c6eb6`.

**4. Documentation:** `docs/orbit-provider-contracts.md` said nothing in the app called the clients; corrected.

**5. CAT-07 not marked complete:** it needs plans 16-07 and 16-08.

## Issues and open points

- **CelesTrak stop:** still nothing calls `resumeAfterInvestigation`. Owner decision (in `deferred-items.md`).
- **Satellites compute nothing in the product** until element ages are measured (16-04).
- **Pass search is not isolated** (part of T-16-14). Inputs and the 10-day window are bounded, and the product runs no search yet. Revisit when satellites are enabled.
- **Two identities possible:** if the installed catalogue cannot answer when an identifier is first seen, a device identity is minted; a later release needs a redirect for it.
- **Smoke harness record:** CelesTrak stops are kept in the app's support directory, which an uninstall erases.

## Known Stubs

None. No screen calls the service, as planned (Phases 17 and 18).

## For plans 16-07 and 16-08

- Public entry: `catalogueObservingProvider.resolveExactProviderOrbit`; `OrbitSolutionFound` carries `fetchedAt`, `reopened` and `refreshFailure`.
- 16-08 runs `integration_test/orbit_provider_native_smoke_test.dart` with a private define file; its header lists the values.

## Self-Check: PASSED

- Created files exist: the repository, provider, integration test and smoke harness.
- Commits `3a2f160` and `63c6eb6` are ancestors of HEAD.
