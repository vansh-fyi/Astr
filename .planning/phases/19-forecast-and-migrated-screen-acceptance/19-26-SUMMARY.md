---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "26"
subsystem: forecast-acceptance
tags: [dart, flutter-test, forecast, acceptance, narrow-width, red-mode, evidence]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: night-keyed Forecast rows and the legacy rating deleted (19-19), Upcoming events on Forecast (19-23), Home acceptance and the F1 finding (19-24)
provides:
  - "forecast_screen_states_test.dart: the Forecast state matrix, the plus 9, plus 10, plus 11 coverage and selection rules over the real chain, and the 320 / text scale 2.0 backstop, all through ForecastScreen"
  - "28 opt-in widget-rendered captures and four native simulator captures with a written evidence file"
affects: [19-29]

commits: 1
plan_head_before: 97f27058e78e6966a134ca12b0004f9d755d7b28
plan_head_after: 4b1552d67b085fad650031fd39e650b34fb9b929

actuals:
  tokens: 15000   # chars/4 over the realized diff (one test file; the evidence file is not counted)
  tasks: 3
  commits: 1      # measured before this SUMMARY's own commit; all three tasks changed one test file

key-files:
  created:
    - test/features/forecast/presentation/forecast_screen_states_test.dart
    - .planning/ui-reviews/phase-19/astr-19-26-evidence.md
  modified: []

key-decisions:
  - "No lib/, website, docs or mirror change: the captures showed no in-scope design defect (D-10), and the findings the plan's facts name stay owner-visible."
  - "The plus 10 night is asserted as the final code treats it (static, cloud-free, one pill), not as the plan text expected (selectable); weather windows are unchanged and the difference is recorded as finding F1 for the verifier."

requirements-completed: []  # UX-01 and UX-02 stay open: Forecast acceptance is done, but phase verification and the other screens' acceptance plans remain; F1 needs the verifier's routing

completed: 2026-12-28
---

# Phase 19 Plan 26: Forecast screen acceptance Summary

**Forecast is accepted on its final code with 16 screen-level checks (six states, coverage and selection over the real night-keyed chain, 320 wide at text scale 2.0), a clean token guard and captures at both widths under Red Mode; no design defect was found and the +10 night is reported as it is.**

## What was built

- **Tasks 1 to 3 (one commit, `4b1552d6`).** `forecast_screen_states_test.dart`, tests only:
  - Six named states at 390 through `ForecastScreen`: loading (a new place shows every row and the events section loading in the next frame, none of the previous place's values), data, stale or offline (retained weather and events, no stale words, no toast, no banner), error (one shared Retry, per-date Retry only where recoverable, unsupported date, an unresolved place as the screen-wide error), empty (the owner's caption once, distinct from failure and unsupported) and polar or no night (no cause line, informational rows kept).
  - Coverage over the real chain: plus 5 to plus 9 selectable, plus 10 and plus 11 static with `--:--` and one pill, a tap on a static night does nothing, a tap on plus 9 selects 22:00 local and goes to Home.
  - 320 wide at text scale 2.0: every row shape lays out with no overflow, the trailing column stays within its 144 cap, the Upcoming events date column is once per group on one line and never meets a row, a long name wraps in full, seven dates across the 2026-10-25 change keep date order, and the screen scrolls vertically only.
  - 28 opt-in captures (`ASTR_CAPTURE_DIR`): 7 scenes x 390 and 320 x plain and Red Mode.
- **Native simulator captures** (iPhone 17 Pro, UDID `AFE4A784-...`) through a temporary entry point `lib/tmp_capture_26/main.dart`, deleted afterwards and never committed; `git status` was clean before the evidence file.
- **Evidence file** `.planning/ui-reviews/phase-19/astr-19-26-evidence.md` with the state-to-test audit, the guard output, real command results, what each image shows and what was not looked at.

## Verification (real results)

- `flutter analyze lib/features/forecast lib/features/events test/features/forecast`: no issues.
- `flutter test --no-pub test/features/forecast test/core/design/token_guard_test.dart`: 74 passed, 28 skipped (the opt-in captures), 0 failed. `test/features/forecast test/features/events test/core/design` all passed.
- Token guard `rg` over `lib/features/forecast`, `astr_event.dart`, `astr_forecast.dart`: no output.
- Full `flutter test --no-pub`: 4548 passed, 121 skipped, 7 failed. All seven are load-dependent flakes in files this plan did not touch: `input_recovery_provider_test.dart` (2, the known one), `iss_objects_route_test.dart` (4) and `sky_path_test.dart` (1). The three files pass when run alone (44 cases, 0 failed). **New flaky names to record: `iss_objects_route_test.dart`, `sky_path_test.dart`.** The full suite was run once; it was not re-run.

## Deviations from Plan

**1. [Judgement] Plus 10 is asserted static, not "a covered selectable row".** The plan's text expected it selectable; the known finding F1 (19-24, 19-19) says the retained weather ends inside that night. The test records the final code's behaviour. Weather windows were not changed, as instructed.

**2. [Judgement] Tasks 1, 2 and 3 are one commit.** Task 1 and 2 both create the one test file; Task 3 added no code (no design fix was needed) and its output is the evidence file, which lands with this SUMMARY.

**3. [Judgement] `forecast_screen_test.dart` and `upcoming_events_section_test.dart` were not edited** (the plan lists them): the new file covers the states and the screen-level narrow checks, and the existing section-level narrow test already stays. No test needed a change.

**4. [Limit] Narrow checks use the test font.** The narrow tests run with the default square-glyph test font (wider than the real one), so they are conservative; they do not check the map control's own rectangle (the fixture row has none), only the row that contains it.

**Total deviations:** 4 judgements. **Impact:** none on scope.

## Findings for the owner and the verifier

- **F1 (routes to the verifier).** Final Forecast treats the +10 night as: astronomical state, `--:--`, one pill `Weather unavailable`, static. This does not contradict UX-01 or OQ-3; it contradicts this plan's D-19 must-have wording ("nights between plus 5 and plus 10 have weather and a verdict") for plus 10 alone, and the last selectable night can never be selected from Forecast. A weather-window change would fix it; otherwise D-19's wording needs the owner's acceptance of plus 10 as static.
- **Day-offset words on Upcoming events rows (19-23).** The shared Objects projection reads `from 23:00 tomorrow` next to a date column that already names the date. Not changed (it would reach Objects); owner decision.
- **Retry keeps its pill until the answer, and the failed date's Retry is an icon-only tile (19-23).** Pre-existing design-system choices, not changed.
- Owner-visible findings from other plans were not touched.

## Not looked at

The narrow width and 200 percent text on the simulator; a finger tap on a row or Retry; Home after a tap; the Settings Red Mode switch; the real chain with real weather and the JPL ephemeris on the simulator; a rated or windowed event row on the simulator; any physical device (Phase 20); TalkBack and VoiceOver; 18 of the 28 widget-rendered captures were not individually opened (stale in particular).

## Authentication gates

None.

## Known Stubs

None. The temporary preview entry point and its fixtures were deleted.

## Threat Flags

None. Captures use fixed fixture data (London, made-up events); PNGs are gitignored under `.planning/ui-reviews` (T-19-31).

## Self-Check: PASSED

- `test/features/forecast/presentation/forecast_screen_states_test.dart` and `.planning/ui-reviews/phase-19/astr-19-26-evidence.md` exist; commit `4b1552d6` is in history; `lib/tmp_capture_26` is absent.
