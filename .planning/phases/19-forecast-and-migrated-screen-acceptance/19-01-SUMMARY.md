---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "01"
subsystem: context
tags: [flutter, riverpod, observing-night, calendar, design-system-docs]
status: complete

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: the shared selected night, the night picker sheet and the top-bar stepper
provides:
  - "kObservingNightRangeDays (10), observingNightBounds and clampObservingNight in observing_night_date.dart"
  - "Top-bar stepper, night picker sheet and Sky Map picker all read observingNightBounds"
  - "AstrContextNotifier._clampSelection: a chosen night is moved to the nearest bound on updateDate, updateLocation, a new fix and a day rollover"
  - "One sentence on night-calendar.mdx naming the app's plus or minus 10 bounds"
affects: [19-05 weather window, forecast, sky-map, night picker]

commits: 3
plan_head_before: 2965b04a467eb9d786f927d508c68b00e984e423
plan_head_after: 86731c4b034f31bafea38ccdeda3024b16f27742

actuals:
  tokens: 21000
  tasks: 3
  commits: 3

tech-stack:
  added: []
  patterns:
    - "One range constant read through a bounds helper; no widget clamps on its own (D-12, D-13)"
    - "Clamp returns the same instance when nothing moves, so callers publish only on a real change"

key-files:
  created: []
  modified:
    - lib/features/context/domain/entities/observing_night_date.dart
    - lib/features/context/presentation/providers/astr_context_provider.dart
    - lib/app/router/scaffold_with_nav_bar.dart
    - lib/features/sky_map/sky_map_screen.dart
    - test/features/context/domain/observing_night_date_test.dart
    - test/features/context/astr_context_test.dart
    - test/features/context/observer_lifecycle_test.dart
    - test/features/context/presentation/providers/astr_context_provider_test.dart
    - test/app/router/scaffold_date_stepper_test.dart
    - test/app/router/night_picker_sheet_test.dart
    - website/content/components/night-calendar.mdx
    - website/content/source/lib/features/context/presentation/providers/astr_context_provider.dart
    - website/content/source/lib/app/router/scaffold_with_nav_bar.dart
    - website/content/source/docs/data/catalogue-source-matrix.json

key-decisions:
  - "D-11/D-12: the selectable range is today minus 10 through today plus 10 in the observing place's civil date, defined once as kObservingNightRangeDays and observingNightBounds, built from calendar fields so DST cannot move a bound."
  - "D-13: the clamp lives in the shared context, not in any widget; a current-time selection is never clamped."
  - "advanceClock publishes a clamped night only when the civil date really moved, so the one-minute tick never republishes."

requirements-completed: [UX-01, UX-02]

duration: 15 min
completed: 2026-12-28
---

# Phase 19 Plan 01: One shared observing-night range Summary

One definition of the plus or minus 10 night range (`kObservingNightRangeDays`, `observingNightBounds`, `clampObservingNight`) now drives the top-bar stepper, the night picker sheet and the Sky Map picker, and the shared selected-night context clamps a chosen night on update, place change, new fix and day rollover.

## Accomplishments

- **Task 1 (tracer)** `79936190`: added the constant, the bounds helper and the clamp to `observing_night_date.dart`; the stepper now calls `observingNightBounds(now)` and builds the refusal toast from the constant, with the words unchanged (`Choose a night within 10 days of today`). Tests cover bounds across month, year, leap day and the 2026-03-29 spring-forward day, the clamp (in range unchanged by identity, minus 11 and plus 11 moved, hour kept), and the real shell stepper reaching plus 10 and minus 10 and refusing plus 11 and minus 11 without calling `updateDate`.
- **Task 2** `6f87f85a`: `pickDate` and the Sky Map `_chooseNight` read `observingNightBounds`; `_dateRange` and both literal 10s are gone. `AstrContextNotifier._clampSelection` is applied in `updateDate`, `updateLocation`, the acquisition fix path and `advanceClock`. New tests: plus 11 stores plus 10 and minus 11 stores minus 10; rollover moves a first-bound selection after local midnight; a Pago Pago to Kiritimati place change moves the selection to the new first bound; a current-time selection follows the clock past 60 days; an in-range tick does not republish; the sheet's first and last equal `observingNightBounds` and plus 10 and minus 10 are selectable while plus 11 and minus 11 are not.
- **Task 3** `86731c4b`: one sentence on `night-calendar.mdx`; no prop, variant or component change, props table rows unchanged. Mirrored source copies synced.

## Verification (real results)

- `flutter test --no-pub test/features/context/domain/observing_night_date_test.dart test/app/router/scaffold_date_stepper_test.dart`: 30 passed.
- `flutter test --no-pub test/features/context test/app/router`: 150 passed.
- `flutter test --no-pub test/features/forecast test/features/dashboard/presentation/pages/home_screen_test.dart test/features/sky_map`: 86 passed.
- `flutter analyze` on the three lib files: 8 info-level issues, none on a line this plan changed (`use_setters_to_change_properties`, `avoid_positional_boolean_parameters`, `avoid_catching_errors` at provider lines 81 and 106, and `directives_ordering`, `unnecessary_import`, `cascade_invocations` in `sky_map_screen.dart`). Analyze exits non-zero on infos, so the plan's `flutter analyze ... && flutter test` chain exits at analyze for the pre-existing infos; the two files of Task 1 analyze with no issues.
- Task 2 acceptance `rg -n "_dateRange|now.day - 10|today.day - 10|today.day + 10"` over the scaffold and Sky Map files: no matches. `rg -c kObservingNightRangeDays observing_night_date.dart`: 3.
- Website: `node website/scripts/sync-source.mjs --check` ok (150 copies); `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check` (exit 0, no FAIL lines) and `npm run check -- --http prod` (pages 200, Chrome console clean, server log clean) all passed.
- Not run: no simulator capture (the plan states none is required; bounds changed, not a layout). The Task 1 tracer gate was satisfied by its automated verify, which passed.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Existing tests used selected nights far outside the range**
- **Found during:** Task 2
- **Issue:** With the clamp in the shared context, tests that chose 2027-03-14, 2028, 2025-12-25 or 2028-03-14 now correctly saw those nights moved to a bound (14 failures across `astr_context_test.dart`, `observer_lifecycle_test.dart`, `astr_context_provider_test.dart`).
- **Fix:** moved those tests to in-range nights (2026-10-14, 15 or 20 against the fixed 2026-10-11 clock; today plus 3 against the real clock) and asserted the day instead of the year. No production behaviour changed for this.
- **Files modified:** test/features/context/astr_context_test.dart, test/features/context/observer_lifecycle_test.dart, test/features/context/presentation/providers/astr_context_provider_test.dart
- **Commit:** 6f87f85a

**2. [Rule 2 - Missing critical functionality] The new-fix acquisition path also changes the place**
- **Found during:** Task 2
- **Issue:** `_acquire` builds a new context from the previous non-current selection in the fix's zone, so a time-zone change there could leave the night outside the bounds, which D-13 forbids ("on a place or time-zone change").
- **Fix:** `_clampSelection` is applied there too, alongside the plan's three call sites.
- **Files modified:** lib/features/context/presentation/providers/astr_context_provider.dart
- **Commit:** 6f87f85a

**3. [Rule 3 - Blocking] Mirrored website sources were stale beyond the one listed file**
- **Found during:** Task 3
- **Issue:** `sync-source.mjs --check` named `scaffold_with_nav_bar.dart` (changed by this plan) and `docs/data/catalogue-source-matrix.json` (already differing before this plan) as stale, not only the listed provider copy; the manifest was unchanged by the sync.
- **Fix:** ran the sync, which refreshed those two mirrors as well.
- **Files modified:** website/content/source/lib/app/router/scaffold_with_nav_bar.dart, website/content/source/docs/data/catalogue-source-matrix.json
- **Commit:** 86731c4b

**Total deviations:** 3 auto-fixed (1 bug, 1 missing critical, 1 blocking). **Impact:** no scope growth in behaviour; tests and mirrors only, plus one extra clamp call site that D-13 requires.

## Notes

- `NightPickerSheet` still carries the hard-coded subtitle `10 days either side of today`. It is unchanged: the plan names no copy change, and the words remain correct while the constant is 10.
- The plan's frontmatter lists `website/content/source/manifest.json`; the sync left it unchanged, so it is not in the commit.

## Known Stubs

None.

## Threat Flags

None. T-19-01 is mitigated by `_clampSelection` with tests for update, rollover and zone change.

## Self-Check: PASSED

- Created or modified files exist: observing_night_date.dart, astr_context_provider.dart, scaffold_with_nav_bar.dart, sky_map_screen.dart, the six test files and night-calendar.mdx all present.
- Commits `79936190`, `6f87f85a` and `86731c4b` are ancestors of HEAD; the measured count from the ledger base is 3.
