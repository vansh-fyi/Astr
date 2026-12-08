---
phase: 10-current-baseline-and-runtime-consistency
plan: "10"
subsystem: runtime
tags: [flutter, riverpod, current-input, forecast, envelopes, design-system, docs]
status: complete
requires:
  - phase: 10-08
    provides: CurrentInput availability/limits, settledForKey, WeatherGuidanceEligibility, VisibilityState.guidanceFor, weatherInputStateProvider, local Retry
  - phase: 10-09
    provides: keyed Home facts (place + local date / frame), observerTime formatting, AstrBusyAction Retry pattern
provides:
  - ForecastDayState (daily_forecast.dart): per-night weather, Moon and rating as independent keyed CurrentInput facts with availability, reason and provenance
  - IForecastRepository.getForecastData / ForecastRepository.getForecastData returning the nights inside an envelope; per-night Moon, a failure never becomes 0 % and never erases another night
  - forecastResultProvider / forecastStateProvider keyed by place + selected night, weather decided by the shared WeatherGuidanceEligibility, zone by guidanceFor
  - ForecastScreen reading forecastStateProvider with local reasons, pending spinners and one shared busy Retry
  - test/features/forecast/data/forecast_envelope_test.dart (new) and rewritten forecast_screen_test.dart
affects: [10-11, 10-12, Phase 19 nightly sky-state model, Forecast list]
actuals:
  tokens: 32152
  tasks: 2
  commits: 6
plan_head_before: 2fb0bf9004377ec6ab7f47e6789a4e9269bb730d
plan_head_after: 241ffb619e4cc91a6567928c5dcc16083874fa07
tech-stack:
  added: []
  patterns:
    - "Forecast nights are keyed by place + selected night; a new key shows its own nights pending in the first frame, never the previous key's ratings"
    - "A dependent rating exists only when every prerequisite (weather, Moon, zone) is valid; otherwise the night carries the local reason, never a substitute value (no Moon 0 %, cloud 0 %, Zone 1)"
    - "Weather coverage limits (cache today ±2 local days) are stated per night as unsupported with no Retry; the selected date is never clamped into the window"
key-files:
  created:
    - test/features/forecast/data/forecast_envelope_test.dart
    - website/content/source/lib/features/forecast/domain/entities/daily_forecast.dart
    - website/content/source/lib/features/forecast/domain/repositories/i_forecast_repository.dart
    - website/content/source/lib/features/forecast/data/repositories/forecast_repository.dart
    - website/content/source/lib/features/forecast/presentation/providers/forecast_provider.dart
    - website/content/source/lib/features/forecast/presentation/forecast_screen.dart
  modified:
    - lib/features/forecast/domain/entities/daily_forecast.dart
    - lib/features/forecast/domain/repositories/i_forecast_repository.dart
    - lib/features/forecast/data/repositories/forecast_repository.dart
    - lib/features/forecast/presentation/providers/forecast_provider.dart
    - lib/features/forecast/presentation/forecast_screen.dart
    - test/features/forecast/presentation/forecast_screen_test.dart
    - test/app/router/startup_routing_test.dart
    - test/navigation/navigation_test.dart
    - docs/runtime-contracts.md
    - website/content/weather-clouds.mdx
    - website/content/offline.mdx
    - website/content/components/status.mdx
    - website/content/source/manifest.json
key-decisions:
  - "10-10: Forecast nights are ForecastDayState values whose weather, Moon and rating are independent keyed facts; the existing 22:00 cloud/Moon/zone rating formula is kept and appears only when all three inputs are valid (Phase 19 replaces the one-hour sample)."
  - "10-10: Nights outside the cached weather window (today ±2 local days) read Weather unavailable for this place/time with no Retry; the selected date stays selected and astronomy (Moon) still shows."
  - "10-10: One shared busy Retry sits above the Forecast nights, only for recoverable weather or zone failures, routed to their owners; same-key recovery is quiet and rows keep their reasons until the answer replaces them."
  - "10-10: The forecastListProvider compatibility adapter and the DailyForecast entity were removed once ForecastScreen moved to forecastStateProvider (no remaining callers)."
requirements-completed: [DOC-01, DOC-02, RUN-01, RUN-02]
coverage:
  - id: D1
    description: "Forecast repository/provider keep per-night envelopes, independent facts, prerequisite-gated ratings and current-key generation safety (Task 1)"
    requirement: RUN-01
    verification:
      - kind: unit
        ref: "test/features/forecast/data/forecast_envelope_test.dart"
        status: pass
    human_judgment: false
  - id: D2
    description: "Forecast rows render current-input facts, pending/withheld ratings with local reasons, one busy local Retry, unsupported dates kept selected, 200 % text readable (Task 2)"
    requirement: RUN-02
    verification:
      - kind: automated_ui
        ref: "test/features/forecast/presentation/forecast_screen_test.dart"
        status: pass
      - kind: unit
        ref: "timeout 600 flutter test --timeout 60s (full suite, 1143 passed, 12 skipped)"
        status: pass
    human_judgment: false
  - id: D3
    description: "Source-backed weather/offline/status docs, source mirrors and manifest for the Forecast contract (Tasks 1 and 2)"
    requirement: DOC-01
    verification:
      - kind: other
        ref: "webcheck-narrow.sh on the staged index: tsc, lint, build, build:turbo, check, check --http prod all rc=0 (10-10-t1web, 10-10-t2web)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Simulator and desktop/narrow docs visual check of Forecast current/unsupported dates, partial facts, local retry, long labels and 200 % text (plan human-check)"
    requirement: DOC-02
    verification: []
    human_judgment: true
    rationale: "The plan's human-check asks for simulator and docs captures; no simulator capture was taken in this run, so visual acceptance is left to verify-work."
duration: 1h 35m
completed: 2026-11-02
---

# Phase 10 Plan 10: Truthful Forecast Nights Summary

**The Forecast list now keeps each night's weather, Moon and rating as separate keyed facts. A rating shows only when the cloud, Moon and zone for that night are all valid. Nights outside the today ±2 weather window keep their Moon and the selected date. One busy local Retry covers recoverable failures, and the first frame after a place or date change never shows the previous selection's ratings.**

## Performance

- **Duration:** 1h 35m. This includes one stalled executor and this continuation.
- **Started:** 2026-11-02T10:10:29Z
- **Completed:** 2026-11-02T11:45:00Z
- **Tasks:** 2 of 2
- **Files modified:** 19 (1925 insertions, 197 deletions across 6 commits)

## Accomplishments

- `ForecastDayState` keeps each night's weather, Moon and rating as independent `CurrentInput` facts, each with its availability, reason and provenance.
  - A Moon failure reads unavailable, never 0 %.
  - A zone failure withholds only the rating, never Zone 1.
  - One bad night never erases another night.
- `getForecastData` returns the nights inside an envelope. Unsupported, corrupt, offline, not-covered and invalid weather stay distinct.
- `forecastResultProvider` and `forecastStateProvider` are keyed by place and selected night.
  - Weather uses the shared `WeatherGuidanceEligibility`; the zone uses `guidanceFor`.
  - Astronomy never waits for the weather.
  - The old zone throw and the blanket stale-day skip are gone.
- `ForecastScreen` renders the following through the shared `AstrListRow`, `AstrRatingBars`, `AstrStatus` and `AstrSpinner`:
  - ready cloud and Moon facts;
  - a spinner while a rating is pending, or its local reason when it is withheld;
  - one `AstrBusyAction` Retry above the nights, only when a weather or zone failure can recover.
- Tapping a night still sets the shared observer date and opens Home.
- Updated docs and mirrors:
  - `weather-clouds.mdx`, `offline.mdx`, `status.mdx` and `docs/runtime-contracts.md`;
  - five Forecast source mirrors, with `forecast_screen.dart` newly added to the manifest.

## Task Commits

1. **Task 1: Preserve Forecast input envelopes and independent daily facts**
   - `ecb381d`: test (RED)
   - `f724b1d`: feat (GREEN)
   - `2c05562`: docs (site, mirrors and manifest)
2. **Task 2: Render current-input Forecast rows and local recovery**
   - `fbf540b`: test (RED)
   - `0217635`: feat (GREEN)
   - `241ffb6`: docs (site, mirrors and manifest)

**Plan metadata:** not committed. This skip is intentional (`skipped_commit_docs_false`): commit_docs=false and `.planning/` is never staged.

## Files Created/Modified

- `lib/features/forecast/domain/entities/daily_forecast.dart`: `ForecastDayState`. The legacy `DailyForecast` was removed in Task 2.
- `lib/features/forecast/domain/repositories/i_forecast_repository.dart` and `lib/features/forecast/data/repositories/forecast_repository.dart`: envelope-bearing `getForecastData` with a per-night Moon.
- `lib/features/forecast/presentation/providers/forecast_provider.dart`: keyed result/state providers. The `forecastListProvider` adapter was removed in Task 2.
- `lib/features/forecast/presentation/forecast_screen.dart`: current-input rows, local reasons and the shared Retry.
- `test/features/forecast/data/forecast_envelope_test.dart` (new) and `test/features/forecast/presentation/forecast_screen_test.dart`.
- `test/app/router/startup_routing_test.dart` and `test/navigation/navigation_test.dart`: the shell tests now override the keyed Forecast state.
- `docs/runtime-contracts.md`, `website/content/weather-clouds.mdx`, `website/content/offline.mdx`, `website/content/components/status.mdx` and `website/content/source/manifest.json`.
- `website/content/source/lib/features/forecast/**`: five source copies, each identical to HEAD.

## Decisions Made

- The existing 22:00 cloud/Moon/zone rating formula is unchanged. It is gated on valid prerequisites only; no Phase 19 nightly model work was done.
- Weather coverage is stated as it is: the cache holds today ±2 local days, from a fetch of 3 past and 4 forecast days. Later nights are unsupported with no Retry and no clamping of the date. The list does not claim seven days of weather.
- Recovery under the same key is quiet: no overall stale, Updating or success notices.
- No schema or cache migration was needed. No mocks needed regeneration, and the full suite passes.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Shell tests overrode the removed Forecast provider**
- **Found during:** Task 2.
- **Issue:** `startup_routing_test.dart` and `navigation_test.dart` (not in the task file list) overrode the old list provider.
- **Fix:** They now override the keyed Forecast state.
- **Commit:** `0217635`

**2. [Rule 2 - Missing critical] Removed the compatibility adapter once it had no callers**
- **Found during:** Task 2.
- **Issue:** The plan allowed `forecastListProvider` and `DailyForecast` only "for actual callers". After `ForecastScreen` moved to the keyed state, nothing called them.
- **Fix:** Both were removed, so no flattened, confident path remains.
- **Commit:** `0217635`

**3. [Scope] `docs/runtime-contracts.md` and `status.mdx` were updated**
- **Issue:** Neither was in Task 2's file list.
- **Fix:** The runtime contract records the Forecast API. The status page's Busy action row now names its Forecast use.
- **Commits:** `0217635`, `241ffb6`

**Total deviations:** 3 (1 Rule 3, 1 Rule 2, 1 scope note).
**Impact:** each was needed for compilation, truthfulness or accurate docs. There is no new dependency, no formula change and no cache schema change.

### Scope notes

- **Owner hunks left unstaged.** In `weather-clouds.mdx`, `status.mdx` and `manifest.json`, only the 10-10 hunks were staged. The owner's manifest deletions and the `night_picker_sheet.dart` addition stay in the working tree. `docs/catalogue-spec.md` and `docs/next-steps.md` were not touched. Nothing under `.planning/` and no root CLAUDE.md was staged.
- **Untracked owner file edited in place, not committed:** `website/content/components/rating-bars.mdx`. It gained one paragraph: in the Forecast list, bars appear only when the rating exists, a pending rating shows the spinner, and a withheld rating names its reason, never zero or partly lit bars. It was left uncommitted, following the 10-03 precedent, so that unrelated owner work is not published. The owner should commit it with their page.
- **`readout.mdx` was not changed.** The Forecast rows use list-row, rating-bars, status and spinner, and no readout. No new readout or rating variant was adopted, so no React → Flutter variant work was required.
- **Continuation:** the first executor stalled after the Task 2 app commit, with the Task 2 docs hunks already staged. This continuation found that the staged set held only 10-10 hunks and was complete. The source copies were byte-identical to HEAD. The six ordered website checks had already passed on this exact index (10-10-t2web: tsc, lint, build, build:turbo, check, check --http prod, all rc=0; the index was not modified after the check started). This run re-ran the focused Forecast tests (30 passed) and committed `241ffb6`.

## Issues Encountered

- `flutter analyze` on the Forecast files and the touched shell tests reports 17 info-level lints (always_specify_types, prefer_int_literals and others) and no errors or warnings. These were left as is; none blocks.
- The human-check simulator and docs captures were not taken in this run. They are recorded as coverage item D4 for verify-work.

## User Setup Required

None. No external service configuration is required.

## Next Phase Readiness

- Ready for 10-11 (catalogue `riseSetProvider`/`visibilityGraphProvider` keyed inputs).
- Phase 19 still owns the shared nightly sky-state model and best-window replacement for the Forecast's one-hour sample.

---
*Phase: 10-current-baseline-and-runtime-consistency*
*Completed: 2026-11-02*

## Self-Check: PASSED

Found on disk: forecast_envelope_test.dart, the forecast_screen.dart source copy and this SUMMARY. All six commits (ecb381d, f724b1d, 2c05562, fbf540b, 0217635, 241ffb6) are ancestors of HEAD. Focused Forecast tests: 30 passed.
