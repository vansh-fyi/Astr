---
phase: 16-per-family-observing-support
plan: "04"
subsystem: data
tags: [artificial-satellites, sgp4, sdp4, teme, geometric-passes, vallado, cspice]

requires:
  - phase: 16-per-family-observing-support
    provides: 16-09 approvals B, C and D with the cached AIAA package; 16-02 typed observing contract; 16-03 orbit dispatch
  - phase: 11-astronomy-replacement
    provides: verified UTC and Earth-rotation dates, height policy, WGS84 site conversion
provides:
  - Sgp4Propagator with the near-Earth and deep-space branches, both resonances, stateless
  - SatelliteObserving with geometric position and passes behind ICatalogueObserving
  - SatelliteMeanElements on SatelliteOrbitInput; GeometricPass with open ends; causes orbitDecayed and orbitAgeUnqualified
  - a separate CSPICE and ERFA reference chain and committed published vectors
affects: [16-05, 16-06, 16-07, 16-08, 17, 18]

actuals:
  tokens: 30369
  tasks: 2
  commits: 3
plan_head_before: bbef8eec6581193a6508067bb7f225c46c0d9ce3
plan_head_after: db1772a14962cea28b5e52e8ae7f54b1b111eb51

tech-stack:
  added: []
  patterns:
    - "A limit with no measured evidence is an empty table that refuses; a visibleForTesting constructor lets the calculation be checked inside it"
    - "Horizon crossings are searched between refined turning points, so no pass depends on the sampling step"

key-files:
  created:
    - lib/core/engine/ephemeris/sgp4_propagator.dart
    - lib/features/catalog/data/services/satellite_observing.dart
    - test/features/catalog/data/services/satellite_observing_test.dart
    - scripts/ephemeris/generate_satellite_reference.py
    - docs/satellite-qualification.md
    - test/fixtures/ephemeris/satellite_pass_reference.json
    - test/fixtures/ephemeris/sgp4/
  modified:
    - lib/features/catalog/domain/services/i_catalogue_observing.dart
    - lib/features/catalog/data/services/catalogue_observing_impl.dart
    - docs/catalogue-spec.md
    - docs/runtime-contracts.md
    - docs/observing-reference-inputs.md

key-decisions:
  - "Element-age windows are empty: one capture and no precise orbit file measure nothing, so the product refuses every satellite position and pass"
  - "The assumed 0 m height is allowed only where a 10 km height error stays under 0.1 degrees at perigee; low orbits need a verified height"
  - "A mean perigee below the surface refuses an orbit as decayed, because the model's own decay error does not last"
  - "A pass is geometric altitude above 0 degrees, UT1 = UTC, no polar motion, refraction or light time"

requirements-completed: []

coverage:
  - id: D1
    description: "SGP4 and SDP4 reproduce every published verification case, including both resonances, and stop where the published runs stop"
    requirement: CAT-07
    verification:
      - kind: unit
        ref: "test/features/catalog/data/services/satellite_observing_test.dart#published Vallado cases"
        status: pass
    human_judgment: false
  - id: D2
    description: "States, observer directions and passes match a separate CSPICE and ERFA chain, including short, grazing, clipped, zenith, wrap, never-rising and never-setting passes"
    requirement: CAT-07
    verification:
      - kind: integration
        ref: "test/features/catalog/data/services/satellite_observing_test.dart#passes against the separate chain"
        status: pass
    human_judgment: false
  - id: D3
    description: "Stale, unqualified, decayed, out-of-date, unverified-height and invalid requests have no position and no pass, each with its own reason"
    requirement: CAT-07
    verification:
      - kind: unit
        ref: "test/features/catalog/data/services/satellite_observing_test.dart#the service"
        status: pass
    human_judgment: false
  - id: D4
    description: "D-10: a published tolerance under 0.5 degrees with a measured element-age window per orbit class"
    requirement: CAT-07
    verification: []
    human_judgment: true
    rationale: "Not met. No matched orbit window exists; the gate is left open for 16-08 and the low-orbit truth source needs an owner decision."

duration: about 26 min
completed: 2026-12-19
status: complete
---

# Phase 16 Plan 04: Artificial satellite position and passes Summary

**SGP4 and SDP4 are translated and match every published case, and a pass service gives geometric rise, peak and set, but no element-age limit is measured, so the product refuses every satellite request.**

## Performance

- **Duration:** about 26 minutes
- **Started:** 2026-12-19T16:59Z
- **Completed:** 2026-12-19T17:25Z
- **Tasks:** 2 of 2
- **Files changed in git:** 16

## Accomplishments

- Tracer: a near-Earth pass from Vallado case 06251, from typed elements through the catalogue contract.
- 32 published element sets within 4.1e-6 km (limit 1e-4); case 33334 cannot start and is refused.
- Against the separate chain: direction within 0.000002 degrees, rise and set within 0.0004 s, peak time within 0.29 s. Real cached CelesTrak sets (local only) within 0.19 s and 0.004 degrees.
- Ten-day pass search: 46 to 61 ms on this laptop. Phones not measured.

## Task Commits

0. **Preregistration:** `ed699ff` (docs) thresholds, cases and limit rules, before any comparison
1. **Task 1 (tracer):** `cc7e666` (feat)
2. **Task 2:** `db1772a` (feat)

No plan metadata commit: `.planning/` is never committed in this run.

Tracer feedback gate: automated-only verify, re-run after the Task 1 commit (16 passed); no checkpoint.

## Open gates (not met)

1. **Element age and published tolerance (D-10; Task 2 acceptance criterion "nonempty age window").** No class is qualified. IGS final files for 2026-12-19 are due from about 2026-12-31 and cover navigation satellites only. No source of precise low orbits is confirmed, so the near-Earth class, which holds the ISS, cannot be qualified yet. 16-08 owns the measurement; nothing is scheduled.
2. **Verified height for low orbits.** `verifiedAstronomyHeightProvider` returns nothing. The assumed height can be 0.71 degrees wrong for a low orbit, so even a qualified age window would leave ISS passes unavailable. This needs a decision before Phase 18.
3. **NOTICE credit** for AIAA 2006-6753 is due now; `NOTICE` holds other uncommitted work.
4. CAT-07 stays open.

## Network and downloads

None. All inputs came from `data/reference-cache/`; their hashes matched the ledger. The pinned wheels were installed offline into a temporary venv. The real-element reference was written to `data/reference-cache/celestrak-gp/pass-dataset.json`. No production call, no scheduled job.

## Verification run

| Check | Result |
| --- | --- |
| Task verify (`satellite_observing_test.dart`) | 28 passed |
| `flutter test --no-pub` (full), runs 4 and 5 | 2908 passed, 12 skipped, 0 failed (baseline 2880 / 12 / 0) |
| The same, runs 1 to 3 | 2907 passed, 12 skipped, **1 failed**; see below |
| Full suite without the new test file, two runs | 2880 passed, 12 skipped, 0 failed both times |
| `input_recovery_provider_test.dart` alone, six times | 19 passed each time |
| `flutter analyze --no-pub lib test integration_test` | 0 errors; no warning in a changed file |
| Public reference rebuilt | byte identical |
| Ledger `--check-ledger`, `--self-test` | passed |
| `sync-source.mjs --check` | 121 copies match |

**The intermittent failure** is in `input_recovery_provider_test.dart`, which this plan does not touch: "weather that failed offline recovers by itself" twice and "leaving the foreground stops recovery" once. Those tests wait a fixed 20 event-loop turns for real cache file I/O, so they depend on machine load. It failed more often here than the brief's "once"; an effect of the new file on test scheduling is not ruled out (three failures in five runs with it, none in two without). Logged as a follow-up.

**Not run:** website build chain and visual review (no website file or rendered surface changed), web or native compile, simulator, physical device, release build. No TypeScript port of SGP4 exists, so there is no formula parity check.

## Decisions Made

See `key-decisions`.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] A decayed satellite got a position again**
- **Found during:** Task 2, by the decay test.
- **Issue:** SGP4 reports decay only when the instantaneous radius is under the surface. Case 29141 is lost at 423 minutes and gives states again from 1376.
- **Fix:** `meanPerigeeAltitudeKmAt`; the service refuses when either end of the request is under the surface. Propagation and the published results are unchanged.
- **Commit:** `db1772a`

**2. [Rule 3 - Blocking] Files outside the plan's list**
- The observing contract and dispatcher (elements, open-ended passes, two causes, satellite routing), two existing tests that build a satellite input, the fixtures, and three documents whose satellite statements were out of date.
- **Commits:** `cc7e666`, `db1772a`

**3. Noted, not fixes**
- A very short synthetic pass was added to the reference cases after the first comparison (the grazing pass was no shorter than the search step). No threshold changed.
- The published line for case 33334 is a driver artifact (it repeats the previous case); the test asserts exactly that and that Astr refuses.
- A separate preregistration commit. Commits are on `main`, as directed.

**Total deviations:** 1 bug fixed, 1 scope addition, 3 noted. No new app dependency.

## Issues Encountered

- The open gates above.
- The intermittent `input_recovery_provider_test.dart` failure.

## Known Stubs

`SatelliteObserving.qualifiedElementAge` is empty on purpose: it is the fail-closed gate above, recorded in `.planning/WINDOWS.md` as an unmet truth.

## User Setup Required

None.

## Next Phase Readiness

- 16-05 builds `SatelliteOrbitInput` with `source: 'celestrak-gp'`, `schemaVersion: 1`, `epoch` in UTC and `SatelliteMeanElements`. It should reject non-SGP4 element types and check that the record's catalogue number matches the object; this plan checks only the object ID.
- 16-06 wires `SatelliteObserving` into a provider. A pass search is CPU work on the calling isolate.
- 16-07 words the science page: no satellite result is available yet.
- 16-08 measures the element-age windows by the rule in `docs/satellite-qualification.md` section 3.

## Self-Check: PASSED

The created files exist; `ed699ff`, `cc7e666` and `db1772a` are on `HEAD`.
