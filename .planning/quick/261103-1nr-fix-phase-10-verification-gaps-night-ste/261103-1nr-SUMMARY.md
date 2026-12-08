---
phase: quick-261103-1nr
plan: "01"
subsystem: context-date-selection / forecast / design-system
tags: [flutter, riverpod, observing-night, forecast, cloud-bar, design-system, phase-10-gaps]
requires:
  - phase: 10-current-baseline-and-runtime-consistency
    provides: the review ledger (CR-01, WR-01, WR-07, WR-08, WR-09) and the observer/verdict/Forecast contracts these fixes sit on
provides:
  - one night-for-date rule (observingNightInstant, observingFrameOf) used by the stepper, the picker, the top-bar label, the verdict key and Forecast
  - a place generation separate from date changes
  - a verdict right-now state on the injected observer clock
  - a Retry-less cloud bar (web component, canonical Dart, app mirror)
affects: [phase-19-nightly-sky-state, phase-11-onward-screens-using-top-bar-date]
status: complete
commits: 7
plan_head_before: 833d15aac445dc57cbd13ccef74a2af9215a4ac8
plan_head_after: 555bd9ffebaffd0d1d557cce60ffe85aa6e83be6
actuals:
  tokens: 25800
  tasks: 3
  commits: 7
tech-stack:
  added: []
  patterns:
    - "One shared definition of a selected night: evening anchor at 22:00, frame date by noon-to-noon"
    - "Stale async work is keyed by what it belongs to (place), not by every selection change"
key-files:
  created:
    - lib/features/context/domain/entities/observing_night_date.dart
    - test/features/context/domain/observing_night_date_test.dart
    - test/app/router/scaffold_date_stepper_test.dart
  modified:
    - lib/app/router/scaffold_with_nav_bar.dart
    - lib/app/router/night_picker_sheet.dart
    - lib/features/forecast/domain/entities/daily_forecast.dart
    - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
    - lib/features/forecast/presentation/providers/forecast_provider.dart
    - lib/features/context/presentation/providers/astr_context_provider.dart
    - lib/core/design/astr_widgets.dart
    - docs/runtime-contracts.md
    - website/content/components/cloud-bar.mdx
    - website/content/flutter/astr_widgets.dart
    - website/content/weather-clouds.mdx
    - website/src/components/app/app-widgets.tsx
    - website/src/components/app/playground.tsx
requirements-completed: [RUN-01, RUN-02]
key-decisions:
  - "Evening anchor (22:00 of the civil date) as the single selection rule, not keep-time-of-day"
  - "Top bar names a night by observingFrameDate, so label, stepper base and picker highlight agree with every night provider"
  - "Separate _placeGeneration for name resolution and persistence; _generation keeps its other jobs"
  - "Range check on civil dates so the last allowed day stays reachable under the evening anchor"
  - "Retry is drawn only when a callback exists (D-18), web first then canonical Dart then app mirror"
coverage:
  - id: D1
    description: "Stepper, picker and Forecast row each select the night the top bar names, one night per press, from 22:00, 08:00 and 13:00"
    requirement: RUN-01
    verification:
      - kind: integration
        ref: "test/app/router/scaffold_date_stepper_test.dart (9 shell cases driven through a real AstrContextNotifier to observingFrameDate)"
        status: pass
      - kind: unit
        ref: "test/app/router/night_picker_sheet_test.dart; test/features/context/domain/observing_night_date_test.dart"
        status: pass
    human_judgment: true
    rationale: "The before-noon label change (previous civil date in current-time mode) is a user-visible design choice the owner must confirm"
  - id: D2
    description: "A date change keeps a pending place name and a queued last-location write; a newer place still cancels them"
    requirement: RUN-01
    verification:
      - kind: unit
        ref: "test/features/context/astr_context_test.dart (three WR-01 cases)"
        status: pass
    human_judgment: false
  - id: D3
    description: "Verdict right-now state follows the overridden observer clock"
    requirement: RUN-02
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart (WR-08 group)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Forecast keys on the observing frame and starts at the night in progress before local noon"
    requirement: RUN-02
    verification:
      - kind: unit
        ref: "test/features/forecast/data/forecast_envelope_test.dart; test/features/forecast/presentation/forecast_screen_test.dart (WR-09 cases)"
        status: pass
    human_judgment: false
  - id: D5
    description: "Cloud bar draws no Retry word or control without a callback, web and Flutter; with a callback it is unchanged"
    requirement: RUN-02
    verification:
      - kind: unit
        ref: "test/core/design/astr_widgets_test.dart; test/features/dashboard/presentation/widgets/conditions_card_test.dart"
        status: pass
      - kind: other
        ref: "six ordered website checks on the staged index of commit e1d16c3, all rc=0"
        status: pass
    human_judgment: true
    rationale: "The web component and the playground toggle were built and checked, but not looked at in a browser"
duration: "~2h (including three website check runs)"
completed: 2026-11-03
---

# Phase quick-261103-1nr Plan 01: Close the Phase 10 verification gaps Summary

**Stepper, picker, top bar, verdict and Forecast now share one night-for-date rule (evening of the civil date at 22:00, noon-to-noon frame), plus a place generation that survives date changes, an observer-clock verdict, and a cloud bar that draws no Retry without a callback.**

## Decision for the owner to confirm

**The top-bar date label changed in one state.** The label, the stepper's base and the picker's highlighted row now read `observingFrameDate`, the date every night provider keys on. In current-time mode before local noon (for example 08:00 on 3 Nov) the bar now shows **Nov 2**, the date the night in progress began, instead of Nov 3. After noon, and in every manual selection, the label is the same as before. This is the only way "the label names the night" can hold from every starting state, because from 08:00 the old label (Nov 3) and the night shown (the one that began on Nov 2) differed. If the owner prefers the civil date on the bar, the alternative is keep-time-of-day, which was rejected because the picker's highlighted row would then select a different night than the one shown.

## Performance

- **Tasks:** 3 (7 commits)
- **Files:** 28 changed in git (13 production or doc, 8 tests, 6 website source copies and pages, plus the two new test files)
- **Completed:** 2026-11-03 (UTC 2026-11-02 evening)

## Task Commits

App commits (repository root) and site commits are separate, as AGENTS.md requires.

| # | Finding | Commit | Kind |
|---|---------|--------|------|
| 1 | CR-01 stepper, picker and top bar select the night they name | `e1035e2` | app |
| 2 | WR-01 a date change keeps the place's name lookup and queued write | `1c4508a` | app |
| 3 | WR-08 verdict right-now state follows the observer clock | `f463665` | app |
| 4 | WR-09 Forecast keys on the observing frame, starts at the night in progress | `defaa7f` | app |
| 5 | Source-mirror resync for 1 to 4 and the weather-clouds sentence | `6fb4a18` | site |
| 6 | WR-07 cloud bar without a callback: page, React, playground, canonical Dart | `e1d16c3` | site |
| 7 | WR-07 byte mirror into `lib/core/design/astr_widgets.dart` and its tests | `555bd9f` | app |

## Accomplishments

- **CR-01.** `observing_night_date.dart` defines `kObservingNightHour`, `observingNightInstant` and `observingFrameOf`. `ScaffoldWithNavBar.steppedNight` (public, pure) checks the range on civil dates so the last allowed day stays reachable; the picker emits the evening instant; `kForecastNightHour` aliases the shared constant. The runtime contract has a new "Date selection" paragraph.
- **WR-01.** `_placeGeneration` moves on a new place, a new acquisition and dispose, never on `updateDate`. `_generation` is unchanged (selection token, cancels an in-flight acquisition on a date change).
- **WR-08.** `SkyVerdictCalculator.compute` receives `ref.read(observerClockProvider)().toUtc()`. No `DateTime.now()` remains in that provider's code.
- **WR-09.** `forecastInputKeyProvider` uses `observingFrameDate`; `forecastNights` builds each night from `observingNightInstant`. Runtime contract and the weather-clouds page corrected.
- **WR-07.** `AppCloudBar` renders the button only with `onRetry` and drops the disabled attribute. `AstrCloudBar` builds `_AstrCloudRetry` only for a non-null callback, and the private widget requires one. The `lib/` copy is byte-identical to the canonical file (`cmp` clean). The playground has a "Retry offered" toggle whose generated React and Flutter code omit the callback when off.

## Verification (what was actually run)

| Check | Result |
|-------|--------|
| Shell stepper tests against the **unchanged** shell | 9 of 9 failed (as intended), then passed after the fix |
| WR-01 tests against unchanged provider | 2 of 3 failed (the third is the over-correction guard, passes both ways), all pass after |
| WR-08, WR-09 and WR-07 tests against unchanged code | WR-08: 1 of 2 failed; WR-09: 3 of 4 failed (the minute-tick guard passes both ways); WR-07: 3 of 3 failed; all pass after |
| Focused tests per task | Task 1: 212 passed; Task 2 (context + dashboard providers + forecast + router + navigation): 226 passed; Task 3 (core/design + dashboard widgets): 227 passed |
| Full suite `flutter test --timeout 60s` | **1238 passed, 12 skipped, 0 failed** (baseline 1205 / 12 / 0, so +33) |
| `flutter analyze lib test` | **0 errors, 36 warnings** (baseline 0 / 36; the warning set is identical to the baseline apart from line numbers; 1338 issues in total against 1336, the two extra are infos in the new test files) |
| `node website/scripts/sync-source.mjs --check` | ok, 87 source copies match |
| `cmp lib/core/design/astr_widgets.dart website/content/flutter/astr_widgets.dart` | identical |
| Six ordered website checks on the staged index, commit `6fb4a18` | tsc, lint, build, build:turbo, check, check --http prod: all rc=0 |
| Six ordered website checks on the staged index, commit `e1d16c3` | all rc=0 |

## Deviations from Plan

None that change scope. Notes on execution:

- **[Rule 3 - Blocking] `unused_import` introduced by WR-09.** Moving the Forecast key off `observerCivilDate` made the `home_facts_provider.dart` import in `forecast_provider.dart` unused (a new analyzer warning). Removed it in the same commit. Impact: none.
- The first root-guard run happened after the first four edits (the helper file and three small edits), not before them, because the guard was read after the context load. The guard passed with the pinned root at that point and before every commit. No file outside the repository root was touched.
- The picker and observing-night unit tests could not be run "before" in the strict sense (the helper did not exist); the shell stepper test is the end-to-end failing-then-passing proof for CR-01.

## Deliberately left alone

- **WR-02** (range copy against the weather retention window; deferred to Phase 19), **WR-03** (the phone-date range base), WR-04, WR-05, WR-06, WR-10 to WR-12 and IN-01 to IN-06 stay `open` in the ledger.
- A dead `.app-cloudbar-retry:disabled` rule remains in `website/src/components/app/app-ui.css`. That stylesheet carries owner edits, so it was not touched; the button can no longer be disabled.
- `lib/app/router/night_picker_sheet.dart`'s source copy `website/content/source/lib/app/router/night_picker_sheet.dart` is an untracked owner file. The sync refreshed it in the working tree; it is not committed.

## Ledger

`10-REVIEW-DISPOSITION.md` (working tree only, never staged): CR-01, WR-01, WR-07, WR-08 and WR-09 set to `fixed` with commit SHAs, `open: 19` changed to `open: 14`, every other row untouched.

## Not run (reported honestly)

- No device or simulator run of the stepper, the picker or the cloud bar.
- No Red Mode check, no 200% text check on a device, no reduced-motion check on a device.
- **No browser or screenshot capture** of `/components/cloud-bar` at desktop or narrow width, and the "Retry offered" playground toggle was built and type-checked but not clicked in a browser. Doing so would have meant starting a dev server next to the owner's; the HTTP check (`check --http prod`) passed, which is not a visual review.
- The 08:00 and 22:00 stepper cases run against London in a test harness; other zones and DST-day shells were covered only by the pure helper tests.

## Known Stubs

None.

## Threat Flags

None. No new endpoint, auth path or file access; the change is in-process selection and presentation logic.

## What stays in the working tree for the owner

146 owner entries (modified, deleted, untracked) are unchanged in count. Of the files this plan touched, the owner's own unstaged hunks remain in `website/src/components/app/app-widgets.tsx` and `website/src/components/app/playground.tsx`, plus `website/content/source/manifest.json` and the untracked `night_picker_sheet.dart` copy. `.planning/` and root `CLAUDE.md` were never staged; this SUMMARY and the ledger edit are working-tree only (commit_docs=false, intentional skip).

## Self-Check: PASSED

- Created files exist: `observing_night_date.dart`, `observing_night_date_test.dart`, `scaffold_date_stepper_test.dart` (all in HEAD).
- All seven commit hashes are ancestors of HEAD (`git log 833d15a..HEAD` lists them; `git rev-list --count` = 7).
- `git diff --cached --quiet` is clean; no `.planning/` or `CLAUDE.md` path is in any commit.

---
*Phase: quick-261103-1nr*
*Completed: 2026-11-03*
