---
phase: 16-per-family-observing-support
plan: "02"
subsystem: data
tags: [natural-satellites, identity, jpl, observing-contract, riverpod]

requires:
  - phase: 16-per-family-observing-support
    provides: 16-09 approval E and the cached, hashed JPL moon pages
  - phase: 11-astronomy-replacement
    provides: typed site-qualified observing service and astro engine
provides:
  - 460 moons of other planets with permanent Astr IDs, listed and found by ID and exact name, position declared unsupported
  - ICatalogueObserving with CatalogueObservationRequest, OrbitInput variants, GeometricPass, EstimatedMagnitude and typed outcomes
  - CatalogueObservingImpl sending only named bodies to the planetary engine
  - catalogLookupProvider decorated, naturalSatelliteDirectoryProvider added
affects: [16-03, 16-04, 16-05, 16-06, 16-07, 16-08, 18]

actuals:
  tokens: 48500
  tasks: 2
  commits: 2
plan_head_before: 61cfdd9759105bdfcfb834038a4d2e2904c276f9
plan_head_after: 03229c68ca2f3418e8ceca557f04f9342fb94988

tech-stack:
  added: []
  patterns:
    - "Identity snapshots are built offline from hash-pinned cached pages; IDs are kept on every rebuild"
    - "An unsupported operation is a typed outcome with a null computation, never a substitute target"

key-files:
  created:
    - lib/features/catalog/data/legacy/natural_satellite_lookup.dart
    - lib/features/catalog/data/legacy/natural_satellite_data.dart
    - lib/features/catalog/domain/repositories/i_natural_satellite_directory.dart
    - lib/features/catalog/domain/services/i_catalogue_observing.dart
    - lib/features/catalog/data/services/catalogue_observing_impl.dart
    - scripts/natural_satellite_snapshot.py
    - docs/data/natural-satellite-directory.json
    - docs/natural-satellite-directory.md
    - test/features/catalog/domain/identity/natural_satellite_observing_test.dart
  modified:
    - lib/features/catalog/presentation/providers/catalog_lookup_provider.dart
    - docs/catalogue-spec.md
    - docs/runtime-contracts.md
    - test/features/catalog/data/artifacts/catalogue_release_test.dart

key-decisions:
  - "The 460 moon IDs are hosted-scope, minted with the ledger tool's mint_id and stored with the snapshot; the owner-approved ledger is not appended to"
  - "A named body (Sun, Moon, planets, Pluto) is dispatched by its ledger ID without a seed lookup, because the seed list holds no Pluto"
  - "An orbit input never reaches the planetary engine, even for a planet's ID"
  - "Moon aliases live in the name namespace only; the NAIF code is kept in provenance, not as an alias"

requirements-completed: []

coverage:
  - id: D1
    description: "A moon of another planet resolves as itself by ID and exact name, and position and events report an unsupported kernel without reaching a planetary operation"
    requirement: CAT-07
    verification:
      - kind: integration
        ref: "test/features/catalog/domain/identity/natural_satellite_observing_test.dart#one real moon"
        status: pass
    human_judgment: false
  - id: D2
    description: "The Moon and Jupiter answer through the catalogue contract as through the direct operations, Jupiter within the Phase 11 reference tolerance"
    requirement: CAT-07
    verification:
      - kind: integration
        ref: "test/features/catalog/domain/identity/natural_satellite_observing_test.dart#existing bodies keep the planetary operations"
        status: pass
    human_judgment: false
  - id: D3
    description: "Listing, exact name search, ambiguity, outage and unavailable-listing rules over all 460 moons; installed version 1 release unchanged"
    requirement: CAT-07
    verification:
      - kind: integration
        ref: "test/features/catalog/domain/identity/natural_satellite_observing_test.dart#the listing"
        status: pass
      - kind: integration
        ref: "test/features/catalog/data/artifacts/catalogue_release_test.dart#installed version 1 release"
        status: pass
      - kind: other
        ref: "python3 -I scripts/natural_satellite_snapshot.py --check"
        status: pass
    human_judgment: false
  - id: D4
    description: "Keeping the moon IDs outside the owner-approved ledger"
    verification: []
    human_judgment: true
    rationale: "IDs become permanent once released; only the owner approves ledger lines."

duration: about 15min
completed: 2026-12-19
status: complete
---

# Phase 16 Plan 02: Natural-satellite identity and the observing contract Summary

**The 460 listed moons of other planets now resolve as their own objects with position declared unsupported, and a typed observing contract keeps every moon and orbit-family object away from the planetary engine.**

## Performance

- **Duration:** about 15 minutes (start recorded 2026-12-19T16:13:47Z, after the reading; last task commit before 16:23:49Z)
- **Tasks:** 2 of 2
- **Files changed in git:** 13 (two of them generated data)

## Accomplishments

- Snapshot built from the two cached JPL pages: Mars 2, Jupiter 115, Saturn 293, Uranus 29, Neptune 16, Pluto 5; 459 NAIF codes, S/2009 S1 without one.
- `ICatalogueObserving` offers position, daily events, passes and estimated magnitude; 16-03 and 16-04 add elements to the two `OrbitInput` variants.
- A name shared with another catalogue object is ambiguous (for example the moon and the star Atlas); an outage is never a miss.

## Task Commits

1. **Task 1 (tracer):** `bbc5732` (feat)
2. **Task 2:** `03229c6` (test)

No plan metadata commit: `.planning/` is never committed in this run.

Tracer feedback gate: automated-only verify, re-run after the Task 1 commit (192 passed); no checkpoint.

## Verification run

| Check | Result |
| --- | --- |
| Task 1 verify (identity tests and ephemeris boundary) | 192 passed |
| Task 2 verify (identity and artifact tests) | 274 passed |
| `flutter test --no-pub` (full) | 2855 passed, 12 skipped, 0 failed (baseline 2835 / 12 / 0) |
| `flutter analyze --no-pub lib test integration_test` | 0 errors (exit 1 on info and warnings); no warning in a changed file |
| Snapshot `--check`; a second `--build` | matches cached pages; every ID kept |
| Observing ledger, ID ledger (49 lines), Dart ID table, matrix, identity vectors, ledger tool tests | passed |
| `website/scripts/sync-source.mjs --check` | 121 copies match |

**Not run:** website build chain and visual review (no website file or rendered surface changed), simulator, physical device, release build. No network request and no production call.

**Science gates:** no moon position is claimed. Planet and Moon figures are model agreement under the unchanged Phase 11 limits.

**Planets and the sky page:** unchanged; its claims about supported bodies stay true. 16-07 adds the examples.

## Decisions Made

- See `key-decisions`. The tracer commit already carries the whole snapshot, not only Io.
- Approval E's "ship names and identifiers" is read as covering the copy bundled in the app; the ledger records it under `identity_distribution` (`runtime_input` stays `not-sought`).

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Files outside the plan's list**
- A generator script, the snapshot JSON and generated Dart, a domain interface file, one test in `catalogue_release_test.dart` (the installed version 1 fixture lives there) and `docs/runtime-contracts.md` (its statement that hosted IDs come through the ledger needed the exception).
- **Commits:** `bbc5732`, `03229c6`

**2. [Rule 1 - Bug] A moon with a name but no code and no designation crashed the lookup**
- **Found during:** Task 2, with synthetic records. No real record has this shape.
- **Fix:** the name is its source identifier. **Commit:** `03229c6`

**3. [CLAUDE.md naming] Interface name**
- The plan's `NaturalSatelliteDirectory` is `INaturalSatelliteDirectory`.

**4. Branch**
- Commits are on `main`, as the coordinator directed and the branching strategy `none` allows.

**Total deviations:** 2 auto-fixed, 2 noted. No new dependency.

## Issues Encountered

- **Moon IDs are not ledger lines.** The ledger is append-only and owner-approved, and has no namespace for a moon's source key (asteroids share moon names, so `name` would collide). Adding them is an owner step that must reuse the stored IDs, before any release that lets a person save a moon.
- **Attribution:** the NASA/JPL SSD credit is not yet in `NOTICE` (it holds other uncommitted work), and the source matrix has no `jpl-ssd-satellites` row (16-07's scope).

## Known Stubs

None. `GeometricPass`, `SmallBodyOrbitInput` and `SatelliteOrbitInput` are contract types with no producer yet, as the plan directs; unsupported outcomes are returned until 16-03 and 16-04.

## User Setup Required

None.

## Next Phase Readiness

16-03, 16-04 and 16-05 can start. Add elements to the `OrbitInput` variants and replace the `orbitModelUnavailable` branch in `CatalogueObservingImpl._dispatch`; the request already refuses a solution of another object. 16-04 may need nullable rise or set on `GeometricPass` (a pass in progress, or an object that never sets). 16-06 adds the Riverpod provider for the service. CAT-07 stays open.

## Self-Check: PASSED

The nine created files exist; `bbc5732` and `03229c6` are on `HEAD`.
