---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "05"
subsystem: weather-cache
tags: [dart, weather, air-quality, open-meteo, cache-window, docs]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: kObservingNightRangeDays (10) in observing_night_date.dart (plan 19-01)
provides:
  - "weatherWindow spans today minus 10 to today plus 10 local days (21 nights), end exclusive at day plus 11, built on calendar boundaries"
  - "Weather request past_days 11 and forecast_days 12; air-quality request past_days 11 and forecast_days 5; OpenMeteoAirQualityService.maxHours 400"
  - "Contract, synthesis and weather page state the new range and the aerosol limit near today plus 4"
affects: [19-13, 19-24, 19-32, every night consumer of the weather envelope]

commits: 4
plan_head_before: 34560330a77ab88f5858c1861916682931beba76
plan_head_after: 015e428e255976de84f496fadb9378310fa326da

actuals:
  tokens: 40000
  tasks: 3
  commits: 4

tech-stack:
  added: []
  patterns:
    - "One function (weatherWindow) governs the weather cache, the air-quality cache and the eligibility check; widening it is one body, two request pairs and one guard constant"

key-files:
  created:
    - test/features/context/domain/observer_timezone_test.dart
  modified:
    - lib/features/context/domain/entities/observer_timezone.dart
    - lib/features/dashboard/data/datasources/open_meteo_weather_service.dart
    - lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart
    - lib/features/dashboard/data/repositories/cached_weather_repository.dart
    - lib/features/dashboard/data/repositories/cached_air_quality_repository.dart
    - lib/features/dashboard/presentation/providers/weather_provider.dart
    - test/features/dashboard/data/datasources/open_meteo_weather_service_test.dart
    - test/features/dashboard/data/datasources/open_meteo_air_quality_service_test.dart
    - test/features/dashboard/data/repositories/cached_weather_repository_test.dart
    - test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart
    - test/features/dashboard/domain/logic/aerosol_tracer_test.dart
    - test/features/dashboard/presentation/providers/air_quality_provider_test.dart
    - docs/runtime-contracts.md
    - docs/astr_sky_synthesis.md
    - website/content/weather-clouds.mdx
    - website/content/source/lib/features/dashboard/ (five refreshed mirrors)

key-decisions:
  - "D-11: weatherWindow reads kObservingNightRangeDays for both edges (start local midnight of day minus 10, end exclusive local midnight of day plus 11), so the stepper range and the cache can never disagree."
  - "D-19: maxHours is raised to 400 (384 rows plus headroom), not removed; an oversized list is still rejected whole and never truncated. Aerosol beyond about plus 4 days is simply absent, the cache stays available and no refresh loop starts."
  - "D-13: no key change or migration. A restarted repository finds an old narrow entry as partial, one refresh refills it and merges on the same grid id; covered by a test."

requirements-completed: []  # UX-01 was already marked by 19-01; the screens that use the wider range are accepted by later plans

duration: 22 min
completed: 2026-12-28
---

# Phase 19 Plan 05: Prediction range of plus or minus 10 days Summary

Weather and air-quality caches now answer for all 21 observing nights (today minus 10 to today plus 10): `weatherWindow` widened from 5 to 21 local days on calendar boundaries, weather requested as 11 past plus 12 forecast days, air quality as 11 past plus 5 forecast days with the cap raised to 400 and still rejecting oversized answers whole.

## Tasks

| Task | Name | Commit |
| ---- | ---- | ------ |
| 1 (tracer) | A fresh weather fetch covers the plus or minus 10 window and reads available | 60b0bb09 |
| 2 | Air-quality request, raised cap, and aerosol beyond its data | 8047a40d |
| 3 | State the new range in the contract, synthesis and weather page, refresh mirrors | 052bdadb (docs), 015e428e (website) |

The tracer gate re-ran Task 1's verify end to end (analyze plus the three test files) before expansion: it passed, so Task 2 proceeded.

## Verification (real results)

- `flutter test --no-pub test/features/dashboard test/core/providers test/features/forecast test/features/context`: 1218 passed, 0 failed.
- New cases: 6 in `observer_timezone_test.dart` (London 2026-12-28 window, the 2026-10-25 DST change giving 21 days and 1 hour, month and year boundaries, Kathmandu and Honolulu local midnights); weather request carries 11 and 12; full-window fetch reads available with no refresh on re-read; old narrow five-day entry reads partial after a restart, refills with exactly one refresh and keeps its old hours' fetch time; 384 air-quality rows accepted; 401 rejected whole with the too-many-hours FormatException; data ending near plus 4 days stores no later hours and stays available with no refresh; `aod550At` is null beyond the last stored hour.
- Website: `node website/scripts/sync-source.mjs --check` (150 copies match), `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check` and `npm run check -- --http prod` (local `next start`) all exit 0.
- The rg sweep for the old window, request and cap wording in the three document files finds only an unrelated satellite epoch rule (within plus or minus 2 days).
- `flutter analyze lib/features/dashboard/data`: no new issue. It still reports a pre-existing `strict_raw_type` warning at `open_meteo_weather_service.dart:13` (`getCloudCover`, untouched) and pre-existing `avoid_catching_errors` infos, so the command's exit status is non-zero before and after this plan.
- No live provider call was made. Not run: any check in the running app (no layout changes here; plans 19-13 and 19-24 look at the aerosol disclosure).

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Existing tests hard-coded the five-day window**
- **Found during:** Task 1 and Task 2 full-folder runs
- **Issue:** `cached_weather_repository_test.dart` and `cached_air_quality_repository_test.dart` asserted 120 and 121 hours and a 96-hour prune; `air_quality_provider_test.dart` treated 2026-10-20 as outside the window; both service tests and `aerosol_tracer_test.dart` asserted the old request values and cap.
- **Fix:** Updated to 504 (21 civil days), 505 across the DST change, 480 after a one-day prune, 2026-10-23 as the outside date and the new request values. Intent of each test unchanged.
- **Commits:** 60b0bb09, 8047a40d

**2. [Rule 2 - Missing correctness] Stale window wording in code comments**
- **Issue:** Doc comments in `cached_weather_repository.dart`, `cached_air_quality_repository.dart` and `weather_provider.dart` still said five days, minus 2 and plus 3, or today plus or minus 2.
- **Fix:** Comments corrected (no behaviour change); the five source mirrors were refreshed by `sync-source.mjs` as a result and committed with the website change.
- **Commits:** 60b0bb09, 8047a40d, 015e428e

**3. Forecast screen wording (scope note, not a code change)**
- The runtime contract and weather page said the Forecast list loses weather after the day after tomorrow. With the wider window all seven rows carry weather, so those sentences were rewritten here. The Forecast screen behaviour itself is built by later plans.

No Rule 4 items. No auth gates. Package installs: none.

## Known Stubs

None.

## Threat Flags

None. T-19-02 (oversized response) is mitigated by the retained whole-response rejection with 384 accepted and 401 rejected tests; T-19-03 (old narrow cache) by the partial-then-refill test and the unchanged eligibility rejection of any hour outside the window.

## Notes for later plans

- Plan 19-32 still updates `docs/session-handoff.md`, `docs/next-steps.md` and `website/content/offline.mdx` (D-13).
- The weather payload is about 4 times larger (504 hourly rows per retained place); the cache and Hive entry sizes have not been measured on a device.

## Self-Check: PASSED

- Created and modified files exist (observer_timezone_test.dart and every modified file listed above).
- Commits 60b0bb09, 8047a40d, 052bdadb and 015e428e are ancestors of HEAD.
