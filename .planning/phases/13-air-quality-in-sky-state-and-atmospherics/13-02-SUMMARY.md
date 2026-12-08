---
phase: 13-air-quality-in-sky-state-and-atmospherics
plan: "02"
subsystem: air-quality-source
tags: [open-meteo-air-quality, cams-global, validation, data-envelope, provenance, dart]

requires:
  - phase: 13-air-quality-in-sky-state-and-atmospherics
    provides: OpenMeteoAirQualityService (plan 01 tracer), ApiConfig.airQualityBaseUrl, cams_global_ok.json fixture
provides:
  - AirQualityGrid, AirQualityHour, AirQualityForecast entities (nullable AQI and AOD per hour)
  - Hardened datasource validation (hour cap, equal arrays, quarter-hour strictly increasing int stamps, exact units, bounds, grid identity)
  - IAirQualitySource.fetchForecast and AirQualityRepositoryImpl (DataEnvelope with provenance and typed FailureReason)
  - Recorded-shape fixtures response_shapes.json (europe_aod_null, http_400_no_data, edge_independent_nulls, half_hour_zone)
affects: [13-03 cache and providers, 13-04 UI, 13-05 docs]

plan_head_before: aa45526f3b7e492cd51e456e7bf68c24a6871360
plan_head_after: 75bea348fb0dd810ab375bef43f2d4497da1cc52

actuals:
  tokens: 11100
  tasks: 2
  commits: 2

tech-stack:
  added: []
  patterns:
    - "Per-field nullable parsing end to end: the repository reads elements one by one so a null stays null, never a cast that throws or a zero stand-in"
    - "Weather exception ladder reused: timeouts, offline, 429, 5xx, other bad responses (including 400 No data) to unsupportedRequest"
    - "Quarter-hour (multiple of 900 s) stamp rule so +05:30 and +05:45 zones are accepted under timezone auto"

key-files:
  created:
    - lib/features/dashboard/domain/entities/air_quality_forecast.dart
    - lib/features/dashboard/domain/repositories/i_air_quality_source.dart
    - lib/features/dashboard/data/repositories/air_quality_repository_impl.dart
    - test/fixtures/air_quality/response_shapes.json
    - test/features/dashboard/data/datasources/open_meteo_air_quality_service_test.dart
    - test/features/dashboard/data/repositories/air_quality_repository_impl_test.dart
  modified:
    - lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart

key-decisions:
  - "Hour cap 200 (maxHours) and AOD cap 5.0 (aodMax) are public named constants; both are proposals (RESEARCH A6), reversible by one edit plus a fixture"
  - "A rejected-unit field whose array key is absent stays null for every hour; a present array of the wrong length, or an absent array with an accepted unit, is always a FormatException"
  - "Oversize responses are rejected whole, never truncated, so no unvalidated tail is trusted"
  - "Stamps must be non-negative ints, strictly increasing, multiples of 900 seconds; no whole-hour rule (it would reject all of India and Nepal)"

requirements-completed: ["AIR-01"]

coverage:
  - id: D1
    description: "Every field of the third-party response is validated before use: grid identity, exact unit strings, quarter-hour strictly increasing int stamps, equal array lengths, hour cap and per-field bounds; anything malformed is a FormatException"
    requirement: AIR-01
    verification:
      - kind: unit
        ref: "test/features/dashboard/data/datasources/open_meteo_air_quality_service_test.dart"
        status: pass
    human_judgment: false
  - id: D2
    description: "AQI and AOD are independent per hour: one-value hours kept, both-missing hours dropped, a failed unit rejects only that field, Europe null AOD keeps AQI, zero never substituted"
    requirement: AIR-01
    verification:
      - kind: unit
        ref: "test/features/dashboard/data/datasources/open_meteo_air_quality_service_test.dart (group independent nulls)"
        status: pass
      - kind: unit
        ref: "test/features/dashboard/data/repositories/air_quality_repository_impl_test.dart (Europe and edge fixtures)"
        status: pass
    human_judgment: false
  - id: D3
    description: "The source returns a DataEnvelope with provenance (provider open-meteo-air-quality, schemaVersion 1, grid upstream id, cams_global model, UTC fetchedAt, covered range) and every failure maps to a typed reason, including 400 No data to unsupportedRequest"
    requirement: AIR-01
    verification:
      - kind: unit
        ref: "test/features/dashboard/data/repositories/air_quality_repository_impl_test.dart"
        status: pass
    human_judgment: false
  - id: D4
    description: "Whether the boundary set (AQI 0 to 500, AOD cap 5.0, hour cap 200, quarter-hour marks) matches real provider behaviour for edge cases not probed"
    verification: []
    human_judgment: true
    rationale: "Spec-less probe: the boundary set is the planner's recall, not owner-reviewed, and no live call is made by routine tests"

duration: 20min
completed: 2026-12-08
status: complete
---

# Phase 13 Plan 02: Air-quality source validation and repository Summary

**Open-Meteo air-quality responses are now validated field by field (exact units, quarter-hour stamps, bounds, caps, grid identity) and turned by AirQualityRepositoryImpl into a DataEnvelope carrying cams_global provenance, with independent per-hour AQI and AOD nulls preserved and every failure mapped to a typed FailureReason.**

## Performance

- **Duration:** about 20 min
- **Started:** 2026-12-08T14:27:00Z (approximate; start not recorded by the dispatcher)
- **Completed:** 2026-12-08T14:47:00Z
- **Tasks:** 2 (both tdd="true")
- **Files:** 7 (6 created, 1 modified)

## Accomplishments

- Entities `AirQualityGrid` (id `'$latitude:$longitude'`), `AirQualityHour` (nullable `usAqi` and `aod550`, documented as never zero-filled) and `AirQualityForecast`, all Equatable with doc comments naming the US AQI standard (D-01).
- Datasource hardening in place: `maxHours = 200` and `aodMax = 5.0` public constants; `hourly` and `hourly_units` must be maps; `time` must be a list of at most 200 entries; each value array must be a list of the same length (absent only when its unit is rejected, then null for every hour); stamps must be non-negative ints, strictly increasing and `% 900 == 0`, so :30 and :45 UTC marks from half-hour and 45-minute zones pass and off-quarter marks throw.
- `IAirQualitySource.fetchForecast` and `AirQualityRepositoryImpl` mirror the weather source: same exception ladder, element-wise null-preserving reads (no `cast<double>`), `No usable air-quality hours returned.` for an empty list, provenance with `modelVersion` set to the pinned `cams_global` domain and `coveredUntil` equal to the last hour plus one hour.
- Fixtures `response_shapes.json` with keys `europe_aod_null`, `http_400_no_data`, `edge_independent_nulls`, `half_hour_zone`, each carrying a `_fixture` note.

## Task Commits

1. **Task 1: entities, full response validation and recorded-shape fixtures** - `67e087e` (feat)
2. **Task 2: IAirQualitySource and AirQualityRepositoryImpl with provenance and typed failures** - `75bea34` (feat)

## TDD Notes

- Task 1 RED: after adding only the two public constants so the file compiled, the target service test failed on 5 planned assertions (absent array with rejected unit stays null, off-quarter mark rejected, negative stamp rejected, hour cap, missing `hourly_units` rejected) and 32 others already held from plan 01. GREEN made all 37 pass, and the plan 01 tracer test still passes (43 together).
- Task 2 RED was a compilation failure (the interface and implementation did not exist), which is not a valid assertion-level RED by the tdd.md evidence rules; GREEN followed with all 31 repository tests passing. Each task was committed once with its tests, not as separate test and feat commits (consistent with plan 01; the plan is `type: execute`, not `type: tdd`).

## Verification Run

- `flutter test --no-pub test/features/dashboard/data/datasources/open_meteo_air_quality_service_test.dart test/features/dashboard/domain/logic/aerosol_tracer_test.dart` - run, All tests passed (43)
- `flutter test --no-pub test/features/dashboard/data/repositories/air_quality_repository_impl_test.dart test/features/dashboard/data/datasources/open_meteo_air_quality_service_test.dart test/features/dashboard/domain/logic/aerosol_tracer_test.dart` - run, All tests passed (68)
- `flutter analyze` on each new or changed file - run, No issues found
- `flutter analyze lib/features/dashboard/domain lib/features/dashboard/data test/features/dashboard/data` - run, 197 issues, all pre-existing and none in any air-quality file (see Deviations)
- Acceptance criteria: all checked by grep (classes and nullable fields, `maxHours = 200`, `aodMax = 5.0`, `% 900`, strings `open-meteo-air-quality` and `FailureReason.unsupportedRequest`, no `cast<double>`, `cams_global` and upstream id asserted, Kolkata :30 case, off-quarter throws, one test per FailureReason, only interceptor-backed Dio in the datasource test): PASS
- No live Open-Meteo call and no Worker call was made; every test resolves or rejects through a Dio interceptor, or a scripted service subclass.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Directory-wide analyze exits non-zero on pre-existing findings**
- **Found during:** Task 1 and Task 2 verify
- **Issue:** The plan's analyze commands cover whole directories whose other files (weather service and tests, bortle_scale.dart, many others) carry 197 pre-existing infos and warnings.
- **Fix:** Out of scope, not touched. The new and changed files were analyzed explicitly and are clean; the few project lints they triggered (`prefer_int_literals` on the required `aodMax = 5.0` literal, `avoid_catching_errors` on the mirrored weather ladder, `one_member_abstracts` on the mirrored interface) carry targeted `// ignore:` comments.
- **Files modified:** none beyond the plan's files
- **Commit:** 67e087e, 75bea34

**2. [Plan wording] Commits per task instead of one app commit**
- The plan's last line asks for one app commit; the dispatcher and the executor protocol require a commit per task, matching plan 01. `.planning` and the root `CLAUDE.md` were not staged in either code commit.

**Total deviations:** 2 (1 Rule 3, 1 procedural). **Impact:** none on behaviour or scope.

## Known Stubs

None.

## Threat Surface

No new surface beyond the plan's threat model. T-13-04 and T-13-05 are mitigated and tested (hour cap, equal arrays, stamps, units, bounds, grid identity, typed reasons); T-13-06 is accepted as planned; T-13-SC: no package added.

## Issues Encountered

None.

## Next Plan Readiness

Ready for 13-03: `IAirQualitySource`, `AirQualityRepositoryImpl.providerId`, `schemaVersion` and `model` are available for the cache, which can back off by failure class (`unsupportedRequest` never retried).

## Self-Check: PASSED

- Files exist: all 7 key files FOUND.
- Commits 67e087e and 75bea34 are ancestors of HEAD.
- `git rev-list --count aa45526..75bea34` is 2, matching `commits: 2`.
