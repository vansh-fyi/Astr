---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "38"
subsystem: ui
tags: [flutter, riverpod, air-quality, retry, atmospherics, ux-02, gap-closure]
requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: plan 19-36 (the weather window to plus 10) and plan 19-37 (owner gate, no GAP2-3.2 objection)
provides:
  - OpenMeteoAirQualityService.forecastDays (5), read by the request and by the horizon
  - AirQualityEligibility.requestableEnd, the local midnight that closes the requested days
  - A missing hour or a thrown error at or after that end is a failure that is not retryable, with the same words
  - SkyVerdict.firstAerosolDefaulted and a statement that offers no Retry for defaulted dark hours the request cannot reach
  - The rule stated in docs/runtime-contracts.md and on weather-clouds.mdx
affects: [19-39, 19-40, 19-41]
actuals:
  tokens: 42000
  tasks: 3
  commits: 4
plan_head_before: 4b4da82e71f2bae408698c209c539dfd3e4b2b9f
plan_head_after: f6866a482fcc5fe7c19f0a582ea7b84d219509ef
commits: 4
tech-stack:
  added: []
  patterns:
    - "One private comparison (AirQualityEligibility._beyond) shared by evaluate and the provider's error arm"
    - "An optional, additive verdict field that never enters the score, state, cause or window"
key-files:
  created: []
  modified:
    - lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart
    - lib/features/dashboard/presentation/providers/air_quality_provider.dart
    - lib/features/dashboard/domain/logic/sky_verdict.dart
    - lib/features/dashboard/presentation/widgets/air_quality_words.dart
    - lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
    - test/features/dashboard/presentation/providers/air_quality_provider_test.dart
    - test/features/dashboard/domain/logic/sky_verdict_test.dart
    - test/features/dashboard/presentation/widgets/air_quality_words_test.dart
    - test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart
    - docs/runtime-contracts.md
    - website/content/weather-clouds.mdx
    - website/content/source/lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart
    - website/content/source/lib/features/dashboard/presentation/providers/air_quality_provider.dart
    - website/content/source/lib/features/dashboard/domain/logic/sky_verdict.dart
    - website/content/source/lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
key-decisions:
  - "A missing hour at or after the requested days is the same kind of failure as a hole, with retryable false; unsupported is not used because it changes the words to a date the source does not cover"
  - "The hours between the model's real end (about today plus 4) and the end of the requested days keep their Retry, because a later model run can fill them (flagged assumption of the plan, unresolved)"
requirements-completed: [UX-02]
status: complete
---

# Phase 19 Plan 38: No Retry for air-quality hours the request can never return Summary

The Retry beside the air-quality note is now offered only where a new request can bring the missing hours: nights at plus 6, and the late hours of plus 4, show the same note with no Retry.

## What changed

- **Task 1 (tracer), commit f5b4cfae.** `forecastDays` names the request's literal 5 (the request itself is unchanged). `AirQualityEligibility.requestableEnd` builds the local midnight that starts the day `forecastDays` days after the place's civil date, from calendar fields, returned in UTC, null when the zone cannot be resolved. `evaluate` takes an optional `requestableEnd`: with no reading for the hour (no forecast, no value for the hour, both values null) and the instant not before the end, it returns a failure with `retryable: false` and `unsupported: false`. A held hour always wins. `airQualityInputResultProvider` works the end out once before its `try`, passes it to `evaluate`, and its catch arm applies the same private comparison, so a thrown error for an hour at or after the end is that failure and `airQualityCanRetry` is false; before the end, or with no known end, the thrown error is returned as before. `airQualityCanRetry` and the `unsupported: true` line are unchanged.
- **Task 2, commit e8017125.** `SkyVerdict.firstAerosolDefaulted` (nullable, optional) is the UTC start of the earliest dark hour counted in `aerosolDefaultedHours`; a twilight hour is never it; no score, state, cause, window or model constant changed. `AirQualityWords.statement` takes `firstDefaulted` and `requestableEnd`; in the defaulted-dark-hours branch the Retry needs the existing refreshable rule and a first defaulted hour before the end. The sheet passes the verdict's field and `requestableEnd` for the observer's place and the clock it already reads. No sentence changed.
- **Task 3, commits 2162c5a1 (app) and f6866a48 (website).** The rule is in the Keyed input point of `docs/runtime-contracts.md` and in the Independent values paragraph of `weather-clouds.mdx`; the excerpt there now lists `forecastDays`. Four source copies synced and staged by name.

## Verification (real results)

- Task 1 command: 154 passed, 24 skipped (the opt-in evidence captures, `ASTR_CAPTURE_DIR` unset), exit 0; `flutter analyze` on the two library files: no issues.
- Task 2 command: `flutter test test/features/dashboard test/features/catalog/presentation/providers` 1227 passed, 48 skipped, exit 0; analyze on the three library files: no issues. Wider analyze of `lib/features/dashboard` shows only existing infos (weather_provider.dart, celestial_detail_sheet.dart and test lint infos), none from this plan.
- Task 3 commands, in order, all exit 0: `sync-source.mjs` (145 files copied, only the four named copies differed), `sync-source.mjs --check` (145 copies match), `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod` (a local `next start` on 127.0.0.1; pages 200, console and server log clean).
- No production service, Worker or `/health` was called; the tests use scripted sources and mocks.
- Sentences: the only line added to `air_quality_words.dart` strings is a comment; every user-visible string is the same before and after.
- Not run: the look at the running sheet, which plan 19-41 makes on the final tree. The red phase for the sheet tests was not observed separately (the implementation was written before the sheet tests were first run; the provider tests were seen to fail to compile first).

## Deviations from Plan

### Auto-fixed Issues

None for the app code. Two test-authoring corrections while writing the tests (no production change):

**1. [Test] the supported window in the new eligibility cases.** The group's shared window ended at the same instant as the test's end, so the hour at the end read as unsupported; the new cases use a wider window so only the end decides. Commit f5b4cfae.

**2. [Test] hole by instant equality.** `TZDateTime` and `DateTime.utc` are not `==`, so a filter that compared them removed nothing; it now uses `isAtSameMomentAs`. Commit f5b4cfae.

### Notes

- `.planning/phases/.../19-OWNER-DECISIONS.md` has no GAP2-3.2 row and 19-37 has run (five rows, summary exists), so the precondition was met. The `next dev` process found by `pgrep` belongs to a different repository (cwd `.../tapforce`), not this website's `.next`, so the two builds and the HTTP check were run.
- Flagged assumption kept as written in the plan (UX-02 edge probe, unresolved): the hours between about today plus 4 and the end of the requested days keep their Retry because a later model run can fill them. This is stated behaviour, not a claim that a Retry always succeeds there. The prohibition "MUST NOT hide or reword that haze is assumed clear" (unresolved, judgment) needs an assessment at verify time: no sentence was changed or hidden, and tests assert the words for the nights that lose the Retry.

## Known Stubs

None.

## Threat Flags

None. T-19-45 (useless Retry taps) is mitigated by the end-of-request rule; T-19-46 (the disclosure that haze is assumed clear) is mitigated by unchanged, asserted sentences.

## Self-Check: PASSED

- Files: all four library files, the four test files, `docs/runtime-contracts.md`, `website/content/weather-clouds.mdx` and the four source copies exist and are committed.
- Commits f5b4cfae, e8017125, 2162c5a1, f6866a48 are ancestors of HEAD.
