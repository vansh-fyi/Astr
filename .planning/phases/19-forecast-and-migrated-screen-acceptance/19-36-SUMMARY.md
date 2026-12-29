---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "36"
subsystem: weather
tags: [flutter, riverpod, weather-window, forecast, observing-night, ux-01, ux-03]
requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: gap 1 of 19-VERIFICATION.md (UX-01), review items WR-02 and IN-05
provides:
  - The retained weather window ends, excluded, at local noon of day plus 11, so all 21 observing nights are held whole
  - The night of plus 10 is rated like the nights before it and its Forecast row is pressable
  - The rating horizon counts nights from the place's civil date, the day the calendar bounds count from (IN-05)
  - Tests, comments, runtime contract and website pages that state the window the code has
affects: [19-41]
actuals:
  tokens: 18800
  tasks: 3
  commits: 4
plan_head_before: d335faff76f43dccff159eef9b21323aa2bc024c
plan_head_after: 8cc55728c67593261c9f7a7be4bb3acf8f2bca63
commits: 4
tech-stack:
  added: []
  patterns:
    - "The window end is built from calendar fields (local noon), never a 24-hour addition, so a daylight-saving change cannot move it"
    - "The horizon reads the place's civil date through observerTime, with the UTC clock as the fallback so a key never throws"
key-files:
  created: []
  modified:
    - lib/features/context/domain/entities/observer_timezone.dart
    - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
    - lib/features/dashboard/domain/logic/sky_verdict.dart
    - lib/features/dashboard/data/datasources/open_meteo_weather_service.dart
    - lib/features/dashboard/data/repositories/cached_weather_repository.dart
    - lib/features/dashboard/data/repositories/cached_air_quality_repository.dart
    - test/features/context/domain/observer_timezone_test.dart
    - test/features/dashboard/presentation/providers/night_sky_state_test.dart
    - test/features/forecast/presentation/forecast_night_rows_test.dart
    - test/features/forecast/presentation/forecast_screen_states_test.dart
    - test/features/dashboard/data/repositories/cached_weather_repository_test.dart
    - test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart
    - test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart
    - docs/runtime-contracts.md
    - docs/astr_sky_synthesis.md
    - website/content/sky-states.mdx
    - website/content/weather-clouds.mdx
    - website/content/components/forecast-day-row.mdx
    - website/content/source/lib/features/dashboard (five synced copies)
key-decisions:
  - "The window end is local noon of day plus 11 (the end of the observing frame of day plus 10), so no cache key, request or migration changes"
  - "isNightRated takes placeToday, the civil date of the place, not the frame date; kRatedNightHorizon, isNightRated and NightSkyState keep their names"
requirements-completed: [UX-01, UX-03]
coverage:
  - id: D1
    description: "weatherWindow ends at local noon of day plus 11 (excluded) in London, Kathmandu, Honolulu, New York and across both daylight-saving changes"
    requirement: UX-01
    verification:
      - kind: unit
        ref: "test/features/context/domain/observer_timezone_test.dart"
        status: pass
    human_judgment: false
  - id: D2
    description: "The horizon counts from the place's civil date, also between local midnight and noon and in a zone where the UTC and local dates differ"
    requirement: UX-01
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/providers/night_sky_state_test.dart#the horizon counts from the place civil date (IN-05)"
        status: pass
    human_judgment: false
  - id: D3
    description: "The Forecast row for plus 10 is rated and pressable with a whole night of weather; a night with missing hours inside the window stays static with one pill"
    requirement: UX-01
    verification:
      - kind: unit
        ref: "test/features/forecast/presentation/forecast_night_rows_test.dart, forecast_screen_states_test.dart"
        status: pass
    human_judgment: false
  - id: D4
    description: "The caches keep 516 hours (517 across the end of summer time); an entry of the previous 504-hour window reads partial and one refresh fills it under the same key"
    requirement: UX-01
    verification:
      - kind: unit
        ref: "test/features/dashboard/data/repositories/cached_weather_repository_test.dart, cached_air_quality_repository_test.dart"
        status: pass
    human_judgment: false
  - id: D5
    description: "Comments, runtime contract and website pages agree with the code; the website order passes"
    requirement: UX-03
    verification:
      - kind: other
        ref: "cd website && npx tsc --noEmit, npm run lint, npm run build, npm run build:turbo, npm run check, npm run check -- --http prod"
        status: pass
    human_judgment: false
  - id: D6
    description: "How the Forecast screen looks with plus 10 now rated (running-app look)"
    verification: []
    human_judgment: true
    rationale: "The look at the running app is made by plan 19-41 on the final tree; this plan did not run the app"
duration: 16min
completed: 2026-12-29
status: complete
---

# Phase 19 Plan 36: The night of plus 10 is rated Summary

**The retained weather window now ends at local noon of day plus 11, so the 21 observing nights are held whole, the night of plus 10 is rated and pressable on Forecast, and the rating horizon counts from the place's civil date.**

## Performance

- **Duration:** 16 min
- **Started:** 2026-12-29T07:02:56Z
- **Completed:** 2026-12-29T07:19Z
- **Tasks:** 3
- **Files modified:** 25 (13 in lib and test, 2 in docs, 3 website pages, 5 synced source copies, plus this summary and planning files)

## Accomplishments

- Gap 1 (UX-01, WR-02, finding 3.1): `weatherWindow` keeps its signature and its start (local midnight of day minus 10); its end, excluded, is now local noon of day plus 11 (`day + range + 1` at hour 12). London on 2026-12-28 gives 2026-12-18 00:00 UTC to 2027-01-08 12:00 UTC, 516 hours; Kathmandu ends 06:15 UTC and Honolulu 22:00 UTC on 2027-01-08; across the end of summer time the window is 517 hours and across the start of it 515 hours, still ending at local noon.
- IN-05: `isNightRated` takes `placeToday` (the place's civil date, a UTC midnight) instead of a frame date, so between local midnight and noon, and in a zone far from UTC, plus 10 is rated and plus 11 is not. The helper `_todayFrame` became `_placeToday` and keeps the UTC-clock fallback so a key never throws.
- The weather and air-quality caches keep 516 hours; an entry stored under the previous window (504 hours to local midnight of plus 11) reads partial and one ordinary refresh fills the 12 new hours on the same grid under the same key. No key, request or migration changed.
- Forecast: plus 10 reads Cloudy, Cloud 100%, no pill and is pressable when its night has weather for every hour; a night with hours missing inside the window keeps its astronomical state, `--:--` and the one pill "Weather unavailable for this time" and is static (D-05). Plus 11 stays static with one pill.
- The plus 10 test in `atmospherics_sheet_test.dart` that was skipped for open finding 19-24-F1 now runs and passes; the OPEN FINDING comment is gone.
- Comments, `docs/runtime-contracts.md`, `docs/astr_sky_synthesis.md`, `sky-states.mdx`, `weather-clouds.mdx` and `forecast-day-row.mdx` state the window the code has and no longer call plus 10 static, partly covered or an open finding. The forecast skill at plus 8 to plus 10 stays stated as unverified, and no skill is claimed.

## Task Commits

1. **Task 1 (tracer): The night of plus 10 is rated end to end** - `237b7f56` (feat)
2. **Task 2: The caches, the Forecast screen and the sheet hold the longer window** - `cb610d1e` (test; lists no file in lib)
3. **Task 3a: Comments and runtime contract (app commit)** - `007df52f` (docs; no file under website/)
4. **Task 3b: Website pages and synced source copies (website commit)** - `8cc55728` (docs; only files under website/)

**Plan metadata:** the commit that adds this summary (docs: complete plan).

## Tracer feedback gate

Task 1 is a tracer with automated-only verify, `HUMAN_VERIFY_MODE` end-of-phase and auto mode off: its `<verify>` was re-run end to end after the commit's final state (the three suites plus the analyzer on the two lib files) and passed, so the expansion tasks continued.

RED for the changes that carry a behaviour change was seen as assertion failures, not as load errors: six window assertions in `observer_timezone_test.dart` failed on the old end, and the two IN-05 cases failed with "plus 10 counted from the civil date is rated: Expected false, Actual true" (cloudFree) before the horizon change. The `placeToday` rename was made first, on its own, so the IN-05 tests could load (a parameter rename is not a behaviour change). The plan is `type: execute`, not `type: tdd`, so no separate `test(...)` RED commit was required; the test-first order is recorded here and the single commit of Task 1 carries tests and code.

## Test counts and verification (real results)

- Task 1 verify: `flutter test --no-pub` on the three suites: 36 passed, 0 failed; `flutter analyze --no-pub --no-fatal-infos` on the two lib files: no issues.
- Task 2 verify: `flutter test --no-pub test/features/dashboard test/features/forecast test/features/context test/features/events test/core/providers`: 1674 passed, 76 skipped (screenshot capture groups that need `ASTR_CAPTURE_DIR`, and other pre-existing skips), 0 failed. Re-run after the comment and doc commits: the same 1674 passed. `test/core` and `test/features/astronomy` also pass (1470 passed, 9 skipped). The suites that build their hours from `weatherWindow` (input_recovery_provider_test, iss_observer_site_provider_test, air_quality_provider_test) needed no change.
- Task 3 verify: `flutter test` on `test/features/dashboard/data` and `test/features/dashboard/domain`: 444 passed. `node website/scripts/sync-source.mjs` copied 145 files; `--check`: "145 source copies match the repository". The six website commands each passed: `npx tsc --noEmit` ok, `npm run lint` ok, `npm run build` ok, `npm run build:turbo` ok, `npm run check` ok, `npm run check -- --http prod` ok (all pages 200, headless Chrome console clean, server log clean; the server was the local build on 127.0.0.1, no production service was called).
- Plan-level: `rg -n "weatherWindow\(" lib` shows one definition and only readers (weather_provider, the two cache repositories). `rg -n "todayFrame" lib test` returns nothing. `rg "plus or minus two local days" lib` returns nothing. `kRatedNightHorizon` is still `kObservingNightRangeDays`. No request parameter, cache key, word, colour or layout changed.
- Not run: any production call, any simulator or running-app look. The running-app look at the Forecast screen belongs to plan 19-41 on the final tree; this summary does not call the Forecast screen done.
- `flutter analyze` on the wider changed directories shows only info and three pre-existing `strict_raw_type` warnings (geocoding_service.dart, open_meteo_weather_service.dart line 13) in lines this plan did not touch.

## Files Created/Modified

See the frontmatter. Suites changed beyond the named ones: none. Note on counts the plan computed: the air-quality prune test, which kept 480 hours after one day, now keeps 492 (516 less the first day), the same reasoning as before with the longer window.

## Docs and pages checked and found already right (no change)

`docs/astr_sky_synthesis.md` 581 and 628 to 631 (581 states the window as today plus or minus 10 days without an end; 628 to 631 states the horizon and the unverified skill; one clause was added to 629 saying the horizon counts from the civil date), `docs/celestial-events.md` 761, `weather-clouds.mdx` 70 and 134, `sky-states.mdx` 203 and 259, `offline.mdx` 26, `planets-sky.mdx` 136 and `components/night-calendar.mdx` 33. Lines 265, 447 and 448 of `docs/runtime-contracts.md` do not state the old end and were left. `docs/session-handoff.md` (it still carries an F1 row), `docs/next-steps.md` and `.planning/WINDOWS.md` are left to plan 19-41, as the plan says.

## Decisions Made

- The window end is the end of the frame of the last selectable night (local noon of day plus 11), derived from `kObservingNightRangeDays`; no second window or horizon was added (UX-03).
- `isNightRated`'s second parameter is `placeToday`; the helper returns the place's civil date as a UTC midnight.

## Deviations from Plan

### Auto-fixed Issues

None to the code. Two handling deviations:

**1. [Rule 3 - Blocking] Protected branch**
- **Found during:** Task 1 commit
- **Issue:** `git.base-branch --is-protected main` returned true, and the pre-commit assertion forbids committing on a protected branch. The working tree was on `main`, where the earlier Phase 19 plans were committed.
- **Fix:** Created and switched to the branch `gsd/phase-19-plan-36-window-noon` (the re-homing the assertion names) from `main` at `d335faff`, and made all commits there. Nothing on `main` was moved or rewritten, and `.planning/config.json` was not changed. The orchestrator needs to fast-forward `main` to this branch (or merge it) before the next plan runs on `main`.
- **Files modified:** none
- **Commit:** all four commits are on that branch

**2. [Precondition note] A dev server is running**
- **Found during:** Task 3 precondition
- **Issue:** `pgrep -fl "next dev"` printed one process (pid 70642), which is not empty as the precondition asks.
- **Fix:** Its working directory is `/Users/hp/Desktop/Work/Repositories/tapforce`, a different project; no process used Astr's `website/.next`. I did not stop it, and the two builds and the HTTP check were run, and passed, in Astr's own `website/`.

**Total deviations:** 1 handling (Rule 3), 1 precondition note. **Impact:** none on the code or the plan's content; the branch needs merging.

## Issues Encountered

None beyond the above. The first `Finder.single` use in a widget test did not compile (no such getter) and was replaced by `findsOneWidget` plus a tap.

## Known Stubs

None added. Out of scope and unchanged: `docs/session-handoff.md` still lists F1 (plan 19-41).

## Threat Flags

None. No new endpoint, auth path, file access or schema at a trust boundary. T-19-40 (one window definition, end excluded, last kept hour and first dropped hour pinned) and T-19-41 (exactly one refresh for an old entry) are covered by tests.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness

- Plan 19-41 makes the running-app look at Forecast and Home on the final tree and updates `docs/session-handoff.md`, `docs/next-steps.md` and `.planning/WINDOWS.md`.
- Merge `gsd/phase-19-plan-36-window-noon` into `main` (fast-forward from `d335faff`, plus the summary commit) before further plans run.

---
*Phase: 19-forecast-and-migrated-screen-acceptance*
*Completed: 2026-12-29*

## Self-Check: PASSED

All four commits are ancestors of HEAD; the changed files exist; the three task verifications and the six website commands passed.
