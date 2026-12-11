---
phase: 13-air-quality-in-sky-state-and-atmospherics
plan: "03"
subsystem: air-quality-cache
tags: [hive, riverpod, cams-global, cache, backoff, keyed-input, dart]

requires:
  - phase: 13-air-quality-in-sky-state-and-atmospherics
    provides: IAirQualitySource, AirQualityRepositoryImpl, AirQualityForecast entities, OpenMeteoAirQualityService (plans 01 and 02)
provides:
  - CachedAirQualityRepository (own cache beside weather, window retention, dedup, backoff, epoch-safe writes, stale label)
  - Hive box airQualityCache (one openBox line, WeatherCacheEntry reused, no new adapter)
  - airQualityRepositoryProvider, airQualityForecastProvider, airQualityInputKeyProvider, airQualityInputResultProvider, airQualityInputStateProvider
  - AirQualityReading, AirQualityUnavailableFailure, AirQualityEligibility.evaluate and aod550At, airQualityCanRetry, retryAirQuality
  - Foreground tick and resume refresh hook in my_app.dart
affects: [13-04 sky verdict aerosol term, 13-06 cloud-bar badge and Atmospherics readouts]

plan_head_before: 5d5b6b589f511814e34b7864d1bb6f161f758c79
plan_head_after: 2140573cc98b36b8508ec22192f9f6f5a9f0a0bb

actuals:
  tokens: 22600
  tasks: 2
  commits: 4

tech-stack:
  added: []
  patterns:
    - "Sibling cache copied from the weather repository, not refactored: its public statics (retryWait, isTransportFailure, transportRetrySeconds, locationKey) are called directly"
    - "Stateless due gate: a refresh inside 3 h of the stored fetchedAt returns the cached envelope, so it survives restart and needs no second ledger"
    - "In-flight map cleared by whenComplete on the stored future, so a source that throws synchronously cannot leave a stuck request"
    - "Retry loading drawn by a retrying flag consulted by the state provider, since no InputLimit exists for air quality"

key-files:
  created:
    - lib/features/dashboard/data/repositories/cached_air_quality_repository.dart
    - lib/features/dashboard/presentation/providers/air_quality_provider.dart
    - test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart
    - test/features/dashboard/presentation/providers/air_quality_provider_test.dart
  modified:
    - lib/hive/hive.dart
    - lib/my_app.dart

key-decisions:
  - "refreshInterval 3 h and staleAfter 12 h are public named constants, doc-commented as proposals awaiting owner confirmation (RESEARCH A5, OQ2)"
  - "Retention is exactly weatherWindow(place, now); eligibility is the selected place unioned with the weather repository's eligibleLocations, so there is no second visit ledger"
  - "Because GuidanceInput and InputLimit must not gain an air-quality entry, CurrentInput.retryable would read true for every error; airQualityCanRetry answers it from AirQualityUnavailableFailure.retryable"
  - "OQ8 deferred and recorded in the provider file doc: automatic transport recovery through InputRecoveryController is not built; recovery is explicit Retry plus the due refresh"
  - "An explicit Retry skips only a transport wait; it does not skip the 3 h due gate, matching how weather behaves"

requirements-completed: ["AIR-02"]

coverage:
  - id: D1
    description: "Air-quality cache beside weather: one in-flight request per place, backoff by failure class reusing the weather statics, 3 h due gate, late writes discarded after eviction, epoch bump or dispose"
    requirement: AIR-02
    verification:
      - kind: unit
        ref: "test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart (groups requests, backoff)"
        status: pass
    human_judgment: false
  - id: D2
    description: "Retention is exactly the weather window for eligible places only; grid-id check before merging; stale is a label and a covered hour stays readable; no neighbour borrowing"
    requirement: AIR-02
    verification:
      - kind: unit
        ref: "test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart (groups retention, staleness, hourAt)"
        status: pass
    human_judgment: false
  - id: D3
    description: "Per-field nullable hours never zero-filled; a corrupt, wrong-grid or other-schema entry is deleted alone; offline restart restores hours without a network call; persistence failure flagged"
    requirement: AIR-02
    verification:
      - kind: unit
        ref: "test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart (groups hours are validated, storage)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Keyed AirQualityReading with independent AQI and AOD, unsupported (no Retry) versus recoverable, same-frame pending on a new place or hour, Retry draws Loading until settled, weather never read"
    requirement: AIR-02
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/providers/air_quality_provider_test.dart"
        status: pass
    human_judgment: false
  - id: D5
    description: "Whether the 3 h refresh and 12 h stale proposals suit CAMS update cadence in real use"
    verification: []
    human_judgment: true
    rationale: "RESEARCH A5 and OQ2 are owner-confirmation items; no test can establish a cadence limit"

duration: 34min
completed: 2026-12-08
status: complete
---

# Phase 13 Plan 03: Air-quality cache and keyed providers Summary

**A bounded, deduplicated, backed-off, late-write-safe air-quality cache over the plan 02 source (own Hive box, exactly the weather window) and keyed Riverpod providers that project the selected place and hour into a CurrentInput<AirQualityReading> with independent AQI and AOD, without ever touching weather or the verdict.**

## Performance

- **Duration:** about 34 min
- **Started:** 2026-12-08T15:23:39Z
- **Completed:** 2026-12-08T15:58:25Z
- **Tasks:** 2 (both tdd="true"; RED then GREEN commits for each)
- **Files:** 6 (4 created, 2 modified)

## Accomplishments

- `CachedAirQualityRepository`: one in-flight future per place, epoch plus `current()` re-check after every await and inside the serialised write, grid-id check before merging, window pruning, per-field validity, corrupt entries deleted alone, synchronous offline restore from `aq_hours_` entries (schema 1) and the `aq_locations` selected-place record.
- Backoff reuses `CachedWeatherRepository.retryWait`, `isTransportFailure` and `transportRetrySeconds` unchanged: transport 3, 5, 8, 13, 21 s, provider side 2 to 32 min, an explicit refresh skips only a transport wait.
- `initHive` gained exactly one line, `openBox<WeatherCacheEntry>('airQualityCache')`.
- `air_quality_provider.dart`: repository, revision, forecast, key (`air-quality-hour-1`), result and state providers; `AirQualityEligibility.evaluate` returns a ready reading or an unsupported (not retryable) or recoverable failure; `retryAirQuality(WidgetRef)` delegates to the tested `retryAirQualityIn(container)`.
- `my_app.dart` `_refreshWeather` also calls `refreshEligible` on the air-quality repository when it exists; no other change.

## Task Commits

1. **Task 1 RED** - `9d0dfc4` (test): 36 of 42 cases failing against an inert skeleton
2. **Task 1 GREEN** - `3de15bd` (feat): repository, hive line, all 42 cases and the untouched weather repository tests pass
3. **Task 2 RED** - `774bc07` (test): 24 of 26 cases failing against an inert provider skeleton
4. **Task 2 GREEN** - `2140573` (feat): providers, Retry helper, foreground hook

## TDD Notes

RED used compile-capable inert skeletons so the failures are assertion-level, not compile errors. The Flutter reporter is not one of the formats `gsd_run check tdd-red-evidence` supports and the plan is `type: execute` (tdd_mode off), so the classifier was not run; the semantic assessment was done by reading the failures (null results and unmet expectations on the planned behaviour, not setup or import faults). Task 2's implementation was drafted before its tests were written; it was set aside, replaced by the skeleton for the RED run and restored for GREEN.

## Verification Run

- `flutter test --no-pub` on the two new test files plus `cached_weather_repository_test.dart`, `weather_provider_test.dart` and `input_recovery_provider_test.dart`: run, All tests passed (152).
- `flutter analyze` on each new or changed file: no issues in air-quality files. The plan's directory-wide analyze commands exit non-zero on pre-existing findings in other files (124 in the combined set), including `lib/hive/hive.dart:15` (the existing `openBox('settings')`) and `lib/my_app.dart:40`; none is on a line this plan added.
- Acceptance checks: `refreshInterval` and `staleAfter` doc comments contain "proposal"; `git diff` of `hive.dart` is exactly one added line; `cached_weather_repository.dart` and `observer_input_provider.dart` have empty diffs; the provider file imports only `dioProvider`, `weatherRepositoryProvider` and `weatherSupportedWindowProvider` from weather and never names `weatherForecastProvider`; `GuidanceInput` is unchanged.
- No live Open-Meteo or Worker call was made; every source is a mocktail mock or a scripted datasource double.

## Deviations from Plan

**1. [Procedural] Four commits instead of one app commit.** The plan's last line asks for one app commit; the dispatcher requires a commit per task and the TDD addendum requires RED then GREEN, as in plans 01 and 02. `.planning` and the root CLAUDE.md were not staged.

**2. [Rule 1 - Bug, found while writing tests] Mock source returning null could wedge the in-flight map.** Copying the weather `putIfAbsent(... finally remove)` shape lets a source that throws before its first await remove the key before it is stored. The repository stores the future first and clears it with `whenComplete` guarded by `identical`, and treats any throw (even a programming Error) as a provider failure. Test: "a source that throws is a provider failure". Commit 3de15bd.

**3. [Rule 2 - Missing critical] Stale in-flight request after eviction.** Weather leaves the old future in `_requests` when a place is evicted, so a place that becomes eligible again joins a request already marked expired. `prune` now also drops the in-flight entry. Test: "a reply after prune bumped the epoch". Commit 3de15bd.

**4. [Scope] No widget test for the one-line `retryAirQuality(WidgetRef)` wrapper.** `testWidgets` runs `setUp` in fake async, which stalls real Hive file IO, so the wrapper was not exercised; it delegates to `retryAirQualityIn(ProviderContainer)`, which is tested (loading until settled, single request for a double tap).

**Total deviations:** 4 (1 Rule 1, 1 Rule 2, 2 procedural/scope). **Impact:** none on scope.

## Issues Encountered

- A first read of a place with no cached data reloads the result once more, because the successful fetch bumps the cache revision; the state is correctly pending meanwhile, and the test helper waits it out. Real screens just see the Loading variant a frame longer.
- Two background test runs hung on the stalled widget test and were killed; no state was left behind.

## Known Stubs

None.

## Threat Surface

No new surface beyond the plan's threat model. T-13-07 (cross-place or cross-hour data) mitigated: place-keyed entries, epoch plus `current()` after every await and in the write, grid-id check, `ObserverInputKey` pending in the same frame, `hourAt` never borrows a neighbour, all tested. T-13-08 (corrupt entry) mitigated: grid range, field types, hour validity and schema are validated and a bad entry is deleted alone. T-13-09 (request hammering) mitigated: one request per place, shared backoff ladders, 3 h gate, at most the selected place plus the weather repository's extras. T-13-SC: no package added.

## Next Phase Readiness

Plan 04 can read `airQualityForecastProvider` as an AsyncValue and `AirQualityEligibility.aod550At` without awaiting it; the UI plans can read `airQualityInputStateProvider`, `airQualityCanRetry` and `retryAirQuality`. Owner confirmation of the 3 h and 12 h constants (RESEARCH A5, OQ2) remains open. One note for plan 04 and the UI: for half-hour zones the key truncates to the UTC hour while the stored hour may start at :30, so the key can briefly span two stored hours; the result provider recomputes in the same build, so no stale hour is shown.

## Self-Check: PASSED

- Files exist: all 6 key files FOUND.
- Commits 9d0dfc4, 3de15bd, 774bc07 and 2140573 are ancestors of HEAD; `git rev-list --count 5d5b6b5..2140573` is 4, matching `commits: 4`.
