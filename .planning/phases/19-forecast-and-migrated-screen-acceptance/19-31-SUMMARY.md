---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "31"
subsystem: ephemeris-coverage-tests
tags: [dart, tests, coverage, refactor]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: JplOperationCoverage.rotationEndUtc and LeapSeconds.verifiedUntil
provides:
  - "Six suites whose end-date boundaries are derived from JplOperationCoverage.rotationEndUtc and LeapSeconds.verifiedUntil, ready for plan 19-09 to move either constant"
affects: [19-09 coverage extension]

commits: 1
plan_head_before: f745a3303ec9478bcfe0fd7409f50ce22f196c6d
plan_head_after: 38428ec5aa0226ef5754ea3d52b5d933d736174d

actuals:
  tokens: 1800
  tasks: 1
  commits: 1

tech-stack:
  added: []
  patterns:
    - "A boundary test names the coverage constants it reads and keeps both sides: the instant just before the end is supported, the end itself is refused"

key-files:
  created: []
  modified:
    - test/features/astronomy/data/fixed_sky_observing_test.dart
    - test/features/catalog/data/services/small_body_observing_test.dart
    - test/features/catalog/data/services/iss_pass_visibility_test.dart
    - test/features/catalog/data/services/satellite_observing_test.dart
    - test/features/dashboard/presentation/widgets/moon_mini_card_test.dart
    - test/features/sky_map/sky_map_test.dart

key-decisions:
  - "Where a test pins the topocentric ceiling (fixed sky, small body, ISS, satellite, sky map) the end is the earlier of rotationEndUtc and verifiedUntil, because JplOperationCoverage refuses at the earlier of the two; this stays correct whichever constant plan 19-09 moves first."
  - "The Moon card test uses the midpoint of the two constants and, when they do not differ, calls markTestSkipped with the stated reason that the next test (which reads verifiedUntil) covers the case."

requirements-completed: []  # UX-02 stays open: behaviour-neutral test preparation, no screen change

duration: 10 min
completed: 2026-12-28
---

# Phase 19 Plan 31: Derive coverage end boundaries from the constants Summary

Six suites now read the Earth-rotation and UTC-TAI ends from `JplOperationCoverage.rotationEndUtc` and `LeapSeconds.verifiedUntil` instead of literal 2027 dates, so plan 19-09 can move either constant without touching these tests. No file under `lib` and no other test changed.

## Literals found and replaced

| File | Literal | Replaced with |
| --- | --- | --- |
| `fixed_sky_observing_test.dart` | `DateTime.utc(2027, 2, 27)` (ceiling) | earlier of `rotationEndUtc` and `verifiedUntil`; the last-instant and ceiling assertions are unchanged |
| `small_body_observing_test.dart` | `DateTime.utc(2027, 2, 27)` (guard on the inside-the-window case) | the same derived end; the guard gains an explicit else that expects the instant is not computed, so neither side is silent |
| `iss_pass_visibility_test.dart` | `2027-02-26T00:00:00.000000Z` epoch, `DateTime.utc(2027, 2, 26)`, `DateTime.utc(2027, 2, 27)` | derived end, its previous day, and the end minus one microsecond |
| `satellite_observing_test.dart` | `DateTime.utc(2027, 2, 26, 23)` / `DateTime.utc(2027, 2, 27, 1)` | the derived end minus and plus one hour (still straddles the end, still refused) |
| `moon_mini_card_test.dart` | 15 March 2027 and its comment; `DateTime.utc(2027, 8, 1, 20)` | the midpoint between the two constants (skipped with a stated reason when they do not differ); `verifiedUntil` plus 31 days 20 hours (the same 1 August 20:00 today) |
| `sky_map_test.dart` | `DateTime.utc(2027, 2, 27)` | derived end; a new assertion that the instant one microsecond earlier still has a frame, so the end is tested on both sides |

`jpl_astro_engine_test.dart` still holds its literals on purpose: plan 19-09 converts it with the ledger test. `forecast_screen_test.dart` also holds 2027-07 literals; it is outside the six files this plan allows and is left for the owner of that suite.

## Verification (real results)

- Baseline before edits: the six suites, 142 tests, all passed.
- After edits: the same six suites, 142 tests, `All tests passed!`.
- `rg -l 'DateTime\.utc\(2027, 2, 2[67]\)|DateTime\.utc\(2027, 7\)|2027, 3, 15|2027, 8, 1'` over the six files: no matches (exit 1).
- `dart analyze` over the six files: one info, `avoid_multiple_declarations_per_line` at `small_body_observing_test.dart:247`, which predates this plan and is not in the changed lines.
- Not run: the full test suite, and a run with a moved constant (the constants are deliberately unchanged here; the proof that the tests follow a moved end belongs to plan 19-09).
- Moon card: the middle test ran (not skipped) because the constants differ today (2027-02-27 and 2027-07-01).
- The small-body else branch is not exercised with the present constants (the window edge lies before the end); it only takes effect once a constant moves.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing critical functionality] Earlier-of-both-constants instead of rotationEndUtc alone**
- **Found during:** Task 1
- **Issue:** `JplOperationCoverage.topocentricTimeLimit` refuses at the earlier of the two ends, so a test reading only `rotationEndUtc` would break if `verifiedUntil` were moved to precede it.
- **Fix:** derived the end as the earlier of the two constants in the five topocentric suites.
- **Files modified:** the five suites above.
- **Commit:** 38428ec5

**2. [Rule 2 - Missing critical functionality] 1 August 2027 literal in the Moon card test**
- **Found during:** Task 1
- **Issue:** the "past verified time data" test pinned `2027-08-01`, which would stop being past the end once `verifiedUntil` moves beyond it.
- **Fix:** derived from `LeapSeconds.verifiedUntil` plus 31 days 20 hours.
- **Files modified:** `moon_mini_card_test.dart`
- **Commit:** 38428ec5

## Known Stubs

None.

## Threat Flags

None. T-19-37 is mitigated: each converted test keeps both sides of its boundary and names the constant it reads.

## Self-Check: PASSED

- All six modified files exist and are in commit 38428ec5.
- Commit 38428ec5 is an ancestor of HEAD.
