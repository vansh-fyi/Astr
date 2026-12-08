---
phase: 13-air-quality-in-sky-state-and-atmospherics
plan: "01"
subsystem: sky-model
tags: [aerosol, aod550, open-meteo-air-quality, cams-global, krisciunas-schaefer, sky-verdict, dart, python]

requires:
  - phase: 10-current-baseline-and-runtime-consistency
    provides: SkyVerdictCalculator, AstrSkyModel and the weather datasource pattern this plan extends
provides:
  - OpenMeteoAirQualityService (validated per-field AQI and AOD550 hours, domain pinned to cams_global)
  - ApiConfig.airQualityBaseUrl (direct host, never the Worker)
  - Aerosol-aware sky model (aodReference, aerosolLossMag, sqmFromNelm, rEq, aodTestedMax, haze cause)
  - SkyHourInput.aod550 and SkyVerdict.aerosolDefaultedHours
  - Python reference and nine new vector keys shared by Python and Dart
affects: [13-02 cache and repository, 13-03 providers, 13-04 UI and hero label, 13-05 TypeScript port and docs]

plan_head_before: e1b7f32f0a938d9321b4ea8454ade3d4e7d47b01
plan_head_after: ca410e87cee66167ed72895d4a3f2668b49e698f

actuals:
  tokens: 16600
  tasks: 2
  commits: 2

tech-stack:
  added: []
  patterns:
    - "Per-field nullable parsing: an hour is dropped only when both fields are unusable, never zero-filled"
    - "Aerosol enters at the limiting-magnitude level (nelm - loss) plus a transparency-equivalent ratio rEq; sqm is never dimmed"
    - "One vectors file read by Python and Dart; Python reference is the source of truth"

key-files:
  created:
    - lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart
    - test/fixtures/air_quality/cams_global_ok.json
    - test/features/dashboard/domain/logic/aerosol_tracer_test.dart
  modified:
    - lib/core/config/api_config.dart
    - lib/core/utils/astr_sky_model.dart
    - lib/features/dashboard/domain/logic/sky_verdict.dart
    - scripts/astr_sky.py
    - scripts/test_astr_sky.py
    - test/fixtures/astr_sky_model.vectors.json
    - test/core/utils/astr_sky_model_test.dart

key-decisions:
  - "aodReference 0.05 is the clean-air reference and missing-data default; labelled a proposal, an optimistic bound, not a typical value"
  - "Moonlight baseline moves from AOD 0 to AOD = aodReference; the stellar term charges only the excess, so AOD at the reference changes nothing"
  - "aodTestedMax 0.5 flags (never clamps) results outside tested territory; unverified proposal"
  - "Haze cause ordered cloud, haze, moon, light; needs loss at least 0.25 mag and larger than the moon and light losses"
  - "No AQI field anywhere in the model or verdict (D-07, D-10); AQI is parsed and returned only by the datasource"

requirements-completed: ["AIR-01", "AIR-03"]

coverage:
  - id: D1
    description: "A recorded CAMS response is requested, validated and parsed by the real datasource and its AOD550 changes the night verdict through moonlight extinction and stellar loss"
    requirement: AIR-01
    verification:
      - kind: unit
        ref: "test/features/dashboard/domain/logic/aerosol_tracer_test.dart"
        status: pass
    human_judgment: false
  - id: D2
    description: "A missing AOD is computed on the disclosed default and counted in SkyVerdict.aerosolDefaultedHours, never zero and never withholding the verdict"
    requirement: AIR-03
    verification:
      - kind: unit
        ref: "test/features/dashboard/domain/logic/aerosol_tracer_test.dart#a missing AOD gives the same verdict as AOD at the clean-air reference"
        status: pass
    human_judgment: false
  - id: D3
    description: "The aerosol model is pinned by a Python reference and one vectors file (IAC clear-sky reference check, regression cases, non-monotone moon row, haze cause), passing in Python and Dart"
    requirement: AIR-03
    verification:
      - kind: unit
        ref: "python3 scripts/test_astr_sky.py"
        status: pass
      - kind: unit
        ref: "test/core/utils/astr_sky_model_test.dart (group aerosols)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Whether the proposal constants (aodReference 0.05, aodTestedMax 0.5, the haze rule) are physically right for real hazy skies"
    verification: []
    human_judgment: true
    rationale: "Only the clear-sky IAC reference is a published check; hazy-sky behaviour is unvalidated by observation and needs owner or field review"

duration: 5min
completed: 2026-12-08
status: complete
---

# Phase 13 Plan 01: Aerosol tracer and model pinning Summary

**A recorded Open-Meteo CAMS AOD550 response now flows through a validated datasource into the sky verdict (moonlight extinction plus stellar loss, missing AOD counted), pinned by a Python reference and nine new shared vector keys.**

## Performance

- **Duration:** 5 min
- **Started:** 2026-12-08T14:26:33Z
- **Completed:** 2026-12-08T14:31:22Z (code), summary after
- **Tasks:** 2 (1 tracer, 1 tdd)
- **Files modified:** 10 (3 created, 7 modified)

## Accomplishments

- Tracer: `OpenMeteoAirQualityService.getHourlyForecast` requests `hourly=us_aqi,aerosol_optical_depth`, `domains=cams_global`, `forecast_days=4`, `past_days=3`, `timezone=auto`, `timeformat=unixtime` against `ApiConfig.airQualityBaseUrl`. It checks `USAQI` and the empty-string AOD unit exactly, keeps each field's nulls independent, and throws `FormatException` on malformed shapes.
- The verdict now computes `k_V` per hour from `aod550 ?? aodReference`, subtracts `1.0857 * max(AOD - 0.05, 0)` from NELM, and counts defaulted dark hours in `SkyVerdict.aerosolDefaultedHours`. `SQM_eff` is never dimmed. AQI appears nowhere in the model or verdict.
- Python reference (`scripts/astr_sky.py`) is the source of truth; nine new vector keys (constants, loss, sqm_from_nelm, k_V, IAC clear-sky check, hours, moon sensitivity, why, night state) pass in Python (28 tests) and Dart. Existing vector keys are untouched (955 insertions, 0 deletions).
- Tracer feedback gate: tracer `<verify>` is automated-only and ran green end to end, so "Tracer verified end-to-end, expanding".

## Task Commits

1. **Task 1 (tracer): recorded CAMS response drives the night verdict** - `5ac59e9` (feat)
2. **Task 2 (tdd): Python reference, vectors, haze cause, Dart parity** - `ca410e8` (feat)

## Verification Run

- `flutter test --no-pub test/features/dashboard/domain/logic/aerosol_tracer_test.dart` - run, All tests passed (6 tests)
- `flutter test --no-pub test/core/utils/astr_sky_model_test.dart test/features/dashboard/domain/logic/aerosol_tracer_test.dart test/features/dashboard/domain/logic/sky_verdict_test.dart` - run, All tests passed (44)
- `python3 scripts/test_astr_sky.py` - run, OK (28 tests)
- `flutter analyze lib/core/utils lib/core/config lib/features/dashboard/domain/logic test/core/utils test/features/dashboard/domain/logic lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart` - run, No issues found
- `flutter test --no-pub test/features/dashboard` (wider regression) - run, 424 passed
- No live Open-Meteo call and no Worker call was made (Dio stubbed with the recorded-shape fixture).

## Existing expectations that moved

None. The moonlight baseline moved from AOD 0 to AOD 0.05 inside `SkyVerdictCalculator`, but no existing `sky_verdict_test.dart` or `astr_sky_model_test.dart` expectation changed (all pass unmodified); the existing vectors test the model functions directly, which are unchanged when aerosol arguments are absent.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Verification analyze command exits non-zero on pre-existing issues**
- **Found during:** Task 1 verify
- **Issue:** The plan's `flutter analyze ... lib/features/dashboard/data/datasources ...` includes `open_meteo_weather_service.dart`, which has 9 pre-existing info and warning findings unrelated to this plan.
- **Fix:** Not touched (scope boundary). Analyze was run on the new datasource file explicitly and on every other changed directory: clean. Logged to deferred items below.
- **Files modified:** none

**2. [Process] Commit protocol and TDD split**
- **Issue:** The plan says "one app commit for this plan" while the executor protocol asks for per-task commits and TDD asks for RED then GREEN commits.
- **Resolution:** Two task commits (tracer, then the pinning task). In Task 2 the vectors come from the Python reference, so the RED step was exercised by running the Dart tests before the Dart implementation (compile failure on `aodTestedMax`, `aerosolInTestedRange`, `hazeLoss`) and the GREEN implementation then landed in the same commit as the tests. No separate `test(13-01)` RED commit exists; this is a TDD Gate Compliance note, not a defect in the work.

**Total deviations:** 1 auto-fixed (scope-bounded), 1 process note. **Impact:** none on behaviour.

## Observations for later plans

- Model behaviour worth knowing (pinned by the `aerosol_night_state` vectors, not a bug): when haze makes late-moon hours unusable, the best window shortens and the night state is then computed from the window's moon-free hours, so a hazy night with a late moon can read better than the same night with clean air. This is the existing window-share design interacting with the new unusable hours; the owner may want to revisit it in the model docs (plan 05).
- `HomeSkyHero.causeLabel` has no `'haze'` case and falls to "Nothing significant limits the sky". The app cannot produce haze yet (no provider passes AOD), but the label must be added when the AQ provider is wired (plans 03 and 04).
- `SkyVerdictCalculator.compute` now passes the mean `aerosolLoss` and `rEq` to `why`, so the haze cause and state share the transparency-equivalent ratio.
- Unrelated untracked `android/build/` and a modified `android/gradle/wrapper/gradle-wrapper.properties` were present before this plan and were not touched.

## Known Stubs

None.

## Deferred Issues

- `lib/features/dashboard/data/datasources/open_meteo_weather_service.dart`: 9 pre-existing analyzer findings (`always_specify_types`, `strict_raw_type`, `avoid_dynamic_calls`, `curly_braces_in_flow_control_structures`). Out of scope.

## Threat Flags

None beyond the plan's register. T-13-01 (response tampering) is mitigated in the datasource: type checks per field, grid-identity guard, exact unit check, per-field bounds to null, strictly increasing int timestamps, equal array lengths, `FormatException` otherwise. Hour cap, quarter-hour marks and the full bounds matrix are plan 02. T-13-02 and T-13-03 are mitigated by the named proposal constants, the shared vectors, the clear-sky-only IAC check and `aerosolDefaultedHours`. T-13-SC: no package added.

## Self-Check: PASSED

- Created files exist: open_meteo_air_quality_service.dart, cams_global_ok.json, aerosol_tracer_test.dart (verified on disk and in `git diff --stat`).
- Commits `5ac59e9` and `ca410e8` are on the branch; measured `commits: 2` from `plan_head_before`.
- Acceptance criteria for both tasks re-run and passing (fixture units and 24 hours; `airQualityBaseUrl` with no `useProxy` reference; `aodReference = 0.05`, `aerosolLossMag(`, `sqmFromNelm(`, `aerosolLoss` parameter; no `aqi` text in `sky_verdict.dart`; nine vector keys with the IAC "clear sky only" and 0.130 wording; `AOD_REFERENCE = 0.05`, `AOD_TESTED_MAX = 0.5`, "proposal" and "unverified" labels).
