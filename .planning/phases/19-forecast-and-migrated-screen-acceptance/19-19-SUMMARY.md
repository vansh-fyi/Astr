---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "19"
subsystem: forecast-night-rows-and-legacy-rating-removal
tags: [dart, riverpod, forecast, night-keyed-state, deletion, website, docs]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: AstrForecastDayRow (19-12), NightSkyState and skyNightStateStateFamily (19-13), night-keyed families (19-10), shared context bounds (19-01)
provides:
  - "ForecastNight, forecastNightRowsProvider, forecastNightRowProvider: Forecast rows as members of the night-keyed family Home reads"
  - "Forecast screen of AstrForecastDayRow rows in Home's words, cloud at 22:00 or --:--, one pill, covered nights selectable, others static"
  - "The legacy star-rating path deleted after a zero-caller check; excerpts, mirrors and documents updated"
affects: [19-23, 19-26, 19-29]

commits: 5
plan_head_before: c25bcb22acb8bd503692e1515c65259b8d19341b
plan_head_after: a11df2c0404fe0e4281f8dae98254850debcd077

actuals:
  tokens: 52000   # chars/4 over the realized diff (lib, test, website prose, docs; generated mirrors excluded)
  tasks: 4
  commits: 5      # measured before this SUMMARY's own commit; one is the owner-answer record

key-files:
  created:
    - lib/features/forecast/domain/entities/forecast_night.dart
    - test/features/forecast/presentation/forecast_night_rows_test.dart
  modified:
    - lib/features/forecast/presentation/forecast_screen.dart
    - lib/features/forecast/presentation/providers/forecast_provider.dart
    - lib/features/forecast/domain/entities/daily_forecast.dart
    - test/features/forecast/presentation/forecast_screen_test.dart
    - test/features/forecast/data/forecast_envelope_test.dart
    - test/navigation/navigation_test.dart
    - test/app/router/startup_routing_test.dart
    - website/content/weather-clouds.mdx
    - website/content/sky-states.mdx
    - website/content/components/forecast-day-row.mdx
    - website/content/source/manifest.json
    - docs/runtime-contracts.md
    - docs/astr_sky_synthesis.md
    - docs/session-handoff.md
    - docs/next-steps.md
    - .planning/phases/19-forecast-and-migrated-screen-acceptance/19-OWNER-DECISIONS.md
  deleted:
    - lib/features/forecast/domain/logic/forecast_logic.dart
    - lib/features/forecast/data/repositories/forecast_repository.dart
    - lib/features/forecast/domain/repositories/i_forecast_repository.dart
    - lib/core/services/qualitative/qualitative_condition_service.dart
    - lib/features/dashboard/presentation/providers/condition_quality_provider.dart
    - lib/core/engine/models/condition_quality.dart
    - lib/core/engine/models/condition_result.dart
    - lib/core/utils/bortle_mpsas_converter.dart
    - test/core/services/qualitative/qualitative_condition_service_test.dart
    - three website source mirrors of the deleted files

key-decisions:
  - "OPEN-1, OPEN-7, OQ-1, OQ-9 (owner, UI-SPEC defaults): no header subtitle, seven rows, days first, tap on a covered day goes to Home with no selected mark, no aerosol note on a row, no extra named staleness bugs (generic place, date and late-reply tests only)."
  - "A night is selectable only when its own weather is in its state (weatherUsable and not cloud-free) and its 22:00 instant resolves; a pending, failed, uncovered or cloud-free night is a static row."
  - "One pill slot: a failed night shows its limits joined once (Date not supported, or the load failure); a night that is both without an astronomical night and without weather shows the weather pill, because the cloud cell is --:--."
  - "The cloud value is shown only for a night whose weather is in its state. The +10 night is not wholly inside the retained hours (19-24 F1), so it is cloud-free with --:-- and the pill Weather unavailable; weather windows were not changed."
  - "No-night words are the hero's existing heading No astronomical night, with no cause line."

requirements-completed: []  # UX-01 and UX-03 stay open: Upcoming events (19-23) and screen acceptance (19-26) remain

completed: 2026-12-28
---

# Phase 19 Plan 19: Forecast on the night-keyed state Summary

**Each Forecast day row is now a member of the night-keyed family Home reads, in Home's words with the cloud at 22:00 or `--:--` and at most one pill, and the whole legacy star-rating path was deleted in the same plan after a zero-caller check.**

## What was built

- **Task 1 (owner decision, answered).** OPEN-1, OPEN-7, OQ-1 and OQ-9 recorded in `19-OWNER-DECISIONS.md` (`dbcbaf83`), all as the UI-SPEC defaults.
- **Task 2 (tracer), `6017466a`.** `ForecastNight` (frame date, 22:00 instant in the place's zone, keyed `NightSkyState`, weather at the instant, and the one limit that explains a missing weather value). `forecastNightRowsProvider` lists the seven frame dates; `forecastNightRowProvider(frameDate)` watches `skyNightStateStateFamily` and reads `forecastWeatherAt` at 22:00. The screen draws one `AstrForecastDayRow` per night using `HomeSkyHero.stateLabel`, `causeLabel` and `limitLabel`; a night with usable weather calls `updateDate` with its 22:00 instant and goes to Home; any other night passes no callback. One shared Retry appears only for a recoverable weather, zone, astronomy or Moon phase limit; a place or zone that cannot be resolved is `AstrStatus` error with Retry.
- **Task 3, `fca2fe63`.** Deleted the logic, repository and interface, qualitative service, dead condition-quality provider, two condition models, Bortle converter and the qualitative service test; trimmed `forecast_provider.dart` and `daily_forecast.dart` to the live functions; rewrote the envelope test around the live groups.
- **Task 4, `ee66c96a` (website) and `a11df2c0` (docs).** Pages, manifest and mirrors name no deleted file or symbol; `runtime-contracts.md`, `astr_sky_synthesis.md`, `session-handoff.md` and `next-steps.md` describe the night-keyed Forecast as the current path.

## Caller proof (Task 3)

`rg -l` of the plan's symbol list over `lib test` before deletion listed these files: the nine files deleted, `forecast_provider.dart`, `daily_forecast.dart`, `forecast_envelope_test.dart` (all edited as planned), and two files the plan did not name: `test/navigation/navigation_test.dart` and `test/app/router/startup_routing_test.dart`. Both only fed the legacy `forecastStateProvider` with a `ForecastDayState` override in an app-shell test (no screen, widget or provider in `lib`), so the proof held; see Deviations. After the deletion the same search returns nothing, and `git ls-files` lists none of the deleted paths.

## Verification (real results)

- `flutter analyze lib test`: 1549 issues after Task 2 (before the deletion), 1538 after (all pre-existing info and warning items in unrelated files, zero errors). The count before the whole plan was not measured separately.
- `flutter analyze lib/features/forecast test/features/forecast`: no issues.
- Full `flutter test --no-pub`: 4462 passed, 93 skipped, 0 failed (no flaky failure seen in this run, including `input_recovery_provider_test`).
- Forecast, dashboard, core, navigation and app suites together, after Task 3: 2125 passed, 58 skipped, 0 failed.
- Website: `node scripts/sync-source.mjs` and `--check` (145 copies match), `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod` (served locally on 127.0.0.1, not the production site): all exit 0.
- Acceptance greps: no `ForecastLogic|ratingLabel|AstrRatingBars|calculateStarRating` in `forecast_screen.dart`; no `Color(0x|Colors.|fontSize:|fontWeight:` in `lib/features/forecast`.
- The Task 2 `<verify>` command as written (`flutter analyze lib/features/forecast && ...`) passed only after Task 3, because the one remaining info item (`one_member_abstracts` on the deleted repository interface) was part of the deleted path.

## Looked at in the running app

Drawn from fixtures on the iPhone 17 Pro simulator (UDID AFE4A784-B300-4835-9042-C6F733A02EE2, 402 points wide, hot start) through a temporary entry point in `lib/` (deleted, never committed; `git status` clean). The night states were scripted fixtures (the real ephemeris chain was not run on the simulator; the real chain is covered by `forecast_night_rows_test.dart`). Seen: a covered row (Today, Starry skies, Limited by the moon, Cloud 8%), a cloudy row, a Milky Way row with Nothing significant limits the sky, a No astronomical night row with no cause, a Date not supported row (`--:--`, one pill), a loading row (spinner) and a Weather unavailable row (state, cause, `--:--`, one pill). Titles, dates and values aligned; the pill sat under the value inside the capped column; nothing clipped.

**Not looked at:** 320-point width, large text and Red Mode on the simulator (the 200 percent text scale was only widget-tested, no overflow), the Retry status on a device, a tap on the simulator, a real-chain run with real weather and the JPL ephemeris, any physical device, and Home after a tap.

## F1 (19-24): how the plus 10 night looked

The retained weather ends at 00:00 of plus 11, so the plus 10 night (18:00 to 06:00) is partly outside it. In `forecast_night_rows_test.dart` (selected date plus 4, so the seventh row is plus 10) the first six rows are rated with their cloud value and selectable, and the plus 10 row shows its cloud-free state (not Cloudy, never rated from absent cloud), `--:--`, the single pill **Weather unavailable** (the guidance reports it as unsupported, no Retry) and no callback. Weather windows were not changed. A consequence for the owner: the last selectable night can never be selected from Forecast.

## Deviations from Plan

**1. [Rule 3 - Blocking] Two shell tests outside the plan's file list edited.** `test/navigation/navigation_test.dart` and `test/app/router/startup_routing_test.dart` overrode the deleted `forecastStateProvider` with a `ForecastDayState`, and the first asserted the removed `7-Day Outlook` subtitle. I removed the legacy override and changed the assertion to `ForecastScreen` shown and no subtitle (owner answer OPEN-1). Commit `fca2fe63`.

**2. [Judgement] `docs/data/reliability-checkpoint.json` left alone.** It records SHA-256 hashes of two deleted files as dated evidence of an old checkpoint; rewriting it would falsify that record, and the plan's search does not cover `docs/data`.

**3. [Judgement] `kForecastNightHour` kept** (only a context test reads it); its comment now says the row reads cloud and selects at that hour, while the state is the whole night's.

## Authentication gates

None.

## Known Stubs

None. The temporary preview fixtures were deleted.

## Notes for later plans

- 19-23 adds Upcoming events after the day rows (OPEN-1: days first); `ForecastScreen` builds a plain `ListView`, so add the section as further children.
- The Forecast row's selected mark is not used (OPEN-7); `AstrForecastDayRow(selected:)` stays available.
- 19-29 lists Tier B dead code; nothing Tier B was touched here.
- `ForecastScreen.stateWords`, `causeWords` and `noteWords` are static and reusable for a Forecast acceptance test in 19-26.

## Threat Flags

None. The only boundary changes are the ones in the plan's threat model: an uncovered night has no callback (T-19-27) and the deleted code had no remaining caller (T-19-28).

## Self-Check: PASSED

- Created files exist: `forecast_night.dart`, `forecast_night_rows_test.dart`.
- Deleted paths absent from `git ls-files`; caller-proof search returns nothing.
- Commits in history: `dbcbaf83`, `6017466a`, `fca2fe63`, `ee66c96a`, `a11df2c0`.
