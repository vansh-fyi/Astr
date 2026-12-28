---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "30"
subsystem: events-engine
tags: [dart, ephemeris, events, root-finding, refactor]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: the JPL DE442s chain (lightTimeCorrectedPosition, precessionNutationMatrix) and JplAstroEngine
provides:
  - "SolarSystemGeometry (public, shared): geocentricAu, heliocentricAu, phaseDegrees, eclipticLongitude, eclipticLatitude, ttDays; SolarSystemGeometry.at, SolarSystemGeometry.atUtc, SolarSystemGeometry.ttDaysOf"
  - "findRoots, refineRoot, refineExtremum, wrapDegrees with typed ScanFailure, RootBracket and Extremum (lib/features/events/data/scan_refine.dart)"
affects: [19-07 first event finders and the JPL event source]

commits: 2
plan_head_before: 3b669d66bbf905726cbb006152968a11f21f6f89
plan_head_after: 08cef7b4f6abc48e61705c9ec392352bca388b14

actuals:
  tokens: 8600
  tasks: 2
  commits: 2

tech-stack:
  added: []
  patterns:
    - "Event finders scan at a coarse step, bracket a sign change on the wrapped difference, then bisect or golden-section to under a second, every call bounded by maxSteps and maxIterations"
    - "Typed failure (ScanFailure with ScanFailureKind) instead of a guessed root"

key-files:
  created:
    - lib/core/engine/ephemeris/solar_system_geometry.dart
    - lib/features/events/data/scan_refine.dart
    - test/core/engine/ephemeris/solar_system_geometry_test.dart
    - test/features/events/data/scan_refine_test.dart
  modified:
    - lib/features/astronomy/data/jpl_astro_engine.dart

key-decisions:
  - "The ttDays formula the engine kept private is public as SolarSystemGeometry.ttDaysOf, so the engine and the finders share one definition; the engine's own _ttDays is deleted."
  - "Zero counts as non-negative when bracketing, so a crossing that lands exactly on a sample is reported by exactly one bracket."
  - "A wrapped crossing is genuine only when the wrapped difference moves less than 180 degrees across the step; this is how the plus or minus 180 jump is told from a root, and it puts a documented limit on the scan step (under 180 degrees of motion per step)."
  - "Defaults: defaultMaxScanSteps 5000 (about 3.4 years at a 6 h step) and defaultMaxIterations 100; both are per-call parameters, not hidden constants."

requirements-completed: []  # UX-02 stays open: this plan is a behaviour-neutral foundation, no screen changes

duration: 12 min
completed: 2026-12-28
---

# Phase 19 Plan 30: Shared geometry and scan-and-refine helper Summary

**The private JPL geometry is now the public `SolarSystemGeometry` with `getMoonPhaseInfo` unchanged, and `scan_refine.dart` gives every event finder one bounded root-finder and extremum search with typed failures.**

## What was built

1. **`SolarSystemGeometry`** (`lib/core/engine/ephemeris/solar_system_geometry.dart`). The private `_Geometry` class and `_geometry` function moved out of `JplAstroEngine` with their arithmetic unchanged. `JplAstroEngine.getMoonPhaseInfo` and `getPositionForSite` now read it; `class _Geometry` and `_ttDays` are gone from the engine (net -65 lines there).
2. **`scan_refine.dart`** (`lib/features/events/data/`). `findRoots` scans a quantity over a UTC span and returns the sub-intervals where it crosses a target; `refineRoot` bisects a bracket; `refineExtremum` runs golden-section for a maximum or minimum. Angles use `wrap: true`, which compares on the wrapped difference. All three return `Either<ScanFailure, ...>` (fpdart), with kinds `nonFinite`, `spanTooLong`, `invalidSpan`, `notBracketed`, `iterationLimit`.

No event type was added and nothing a screen shows changed.

## Pinned values (recorded from the private code before the move)

Instant 2026-07-15 20:00 UTC, bundled DE442s kernel, TT days 9692.334134074074:

| Body | geocentric AU | heliocentric AU | phase deg | ecliptic longitude deg | ecliptic latitude deg |
| --- | --- | --- | --- | --- | --- |
| Moon (301) | 0.0024371914348508515 | 1.0141311055277733 | 160.0829024081556 | 133.1690653240969 | 1.5237667185268686 |
| Sun (10) | 1.016422863008553 | 0 | 0 | 113.35492229052021 | 0.00007615152523261873 |

`getMoonPhaseInfo` at the same instant (old code): phaseAngle 19.814143033576684, illumination 0.029906743633618227. The new test compares the Moon and Sun values to 1e-9; `jpl_astro_engine_test.dart` passes unmodified (no commit in this plan touches it), which is the guard on `getMoonPhaseInfo`.

## Verification (real results)

- `flutter analyze` on `solar_system_geometry.dart` and `jpl_astro_engine.dart`: No issues found (before: the same two files, 0 issues; after: 0). `flutter analyze` on `scan_refine.dart` and both new tests: No issues found.
- `flutter test --no-pub test/features/astronomy/data/jpl_astro_engine_test.dart test/core/engine/ephemeris`: 155 tests, All tests passed.
- `flutter test --no-pub test/core/engine/ephemeris/solar_system_geometry_test.dart`: 4 tests passed.
- `flutter test --no-pub test/features/events/data/scan_refine_test.dart`: 18 tests passed (known root, falling crossing, non-zero target, crossing on a sample, 360 wrap with a 180 jump, wrapped non-zero target, no-root span, not-bracketed, iteration cap for root and extremum, oversized span with zero calls made, invalid span, non-finite for scan, refine and extremum, known maximum and minimum, `wrapDegrees`).
- Wider run `test/features/events test/core/engine/ephemeris test/features/astronomy`: 277 tests, All tests passed (includes the ephemeris boundary test that forbids Swiss Ephemeris).
- `rg "class _Geometry"` in the engine: no match. `rg "maxIterations|maxSteps"` in `scan_refine.dart`: named parameters and constants present.

Not run: no simulator capture (no screen changed, per the plan). The wider `flutter analyze lib/core/engine lib/features/astronomy lib/features/events` reports 115 issues (103 info, 12 warning), none in files this plan created or modified; they predate it and were left alone.

## Deviations from Plan

None - plan executed exactly as written. Two small additions beyond the plan text, both inside the planned files: `SolarSystemGeometry.ttDaysOf` is public (the plan said `atUtc` derives TT "through the same formula as _ttDays", and the engine needs the same formula for its own calls), and `wrapDegrees` is public from `scan_refine.dart` because the finders will compare angles the same way.

## Known Stubs

None.

## Threat Flags

None. T-19-13 is mitigated as planned: `maxSteps` rejects an oversized span before any sample is taken (tested with a zero-call counter), `maxIterations` ends bisection and golden-section, a non-finite value gives `ScanFailureKind.nonFinite`, and a no-root span returns an empty list. T-19-SC: nothing was installed.

## Self-Check: PASSED

- FOUND: lib/core/engine/ephemeris/solar_system_geometry.dart
- FOUND: lib/features/events/data/scan_refine.dart
- FOUND: test/core/engine/ephemeris/solar_system_geometry_test.dart
- FOUND: test/features/events/data/scan_refine_test.dart
- FOUND commit: 4596f742 (refactor(19-30): extract shared SolarSystemGeometry)
- FOUND commit: 08cef7b4 (feat(19-30): add bounded scan-and-refine helper)
