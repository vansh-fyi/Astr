---
phase: quick-261107-vnt
plan: "04"
subsystem: runtime-recovery
status: complete
gap_ids: [G-10-2]
requirements: [RUN-01, RUN-02, DOC-01, DOC-02]
tags: [retry-schedule, transport-failure, foreground-recovery, docs-parity]
provides:
  - "CachedWeatherRepository waits by failure class: offline and timeout 3, 5, 8, 13, 21 seconds (repeating), everything else 2, 4, 8, 16, 32 minutes"
  - "refreshLocation and refreshForecast take explicit; WeatherNotifier.refresh (the user's Retry) passes true and skips only the transport wait"
  - "ZoneFailureReason.offline (client or DNS failure) mapped to FailureReason.offline"
  - "InputRecoveryController and inputRecoveryProvider: quiet foreground retry of a transport-failed weather or zone input, wired in MyApp"
  - "Contract text in docs/runtime-contracts.md and a new section plus SourceExcerpt in website/content/offline.mdx"
key-files:
  created:
    - lib/features/dashboard/presentation/providers/input_recovery_provider.dart
    - test/features/dashboard/presentation/providers/input_recovery_provider_test.dart
    - website/content/source/lib/features/dashboard/presentation/providers/input_recovery_provider.dart (synced copy)
  modified:
    - docs/runtime-contracts.md
    - website/content/offline.mdx
    - website/content/source/manifest.json (own line only)
    - lib/features/dashboard/data/repositories/cached_weather_repository.dart
    - lib/features/dashboard/presentation/providers/weather_provider.dart
    - lib/features/data_layer/models/zone_unavailable.dart
    - lib/features/data_layer/services/remote_zone_service.dart
    - lib/features/data_layer/repositories/cached_zone_repository.dart
    - lib/my_app.dart
    - test/features/dashboard/data/repositories/cached_weather_repository_test.dart
    - test/features/dashboard/presentation/providers/weather_provider_test.dart
    - test/features/data_layer/services/remote_zone_service_test.dart
    - test/features/data_layer/repositories/cached_zone_repository_test.dart
    - synced copies under website/content/source/lib for the changed manifest files
decisions:
  - "Retry cadence 3, 5, 8, 13, 21 seconds is a PROPOSAL FOR OWNER REVIEW: the design system has no timing scale for retries, so Fibonacci numbers were chosen to stay with its progression. Stated as such in runtime-contracts.md, offline.mdx and the doc comments. One constant list (CachedWeatherRepository.transportRetrySeconds)."
  - "The repository, not the controller, is the real rate limiter: the controller calls the non-explicit refresh, so a tick inside the repository's wait makes no request."
  - "Controller only retries inputs with no usable data (weather envelope without hours) or a zone whose last answer carried an offline/timeout reason; provider-side failures are never retried."
actuals:
  tokens: 60000
  tasks: 3
  commits: 4
plan_head_before: 41d68cc8e79611a117b7d6abd006f446cb0184c8
plan_head_after: 69f597d0176fa906690b9b9fba0925417f672ff8
---

# Phase quick-261107-vnt Plan 04: Reconnect recovery Summary

**Weather and zone inputs that fail by transport now retry on a 3, 5, 8, 13, 21 second schedule and recover quietly in the foreground; provider-side failures keep the 2 to 32 minute backoff, and the user's Retry skips only the transport wait.**

## What was done

1. **Contract first (Task 1).** `docs/runtime-contracts.md` "Updates and recovery" gained a "Reconnect recovery (G-10-2)" block (schedule, provider-side backoff, explicit Retry rule, `InputRecoveryController` behaviour, stops, cadence as a proposal). The "Recovery and Retry" paragraph and the weather row of the cache table were corrected so they no longer say a failed refresh always waits minutes. `website/content/offline.mdx` rewrote the "Weather Retry reuses..." sentence, added a "When the connection returns" section in the page's own words and a `SourceExcerpt` of `InputRecoveryController`; the provider file is listed in `manifest.json`.
2. **Repository rule (Task 2, TDD).** `CachedWeatherRepository`: `transportRetrySeconds`, `isTransportFailure`, `retryWait`; per-place `_lastFailure`; `explicit` parameter on `refreshLocation` and `refreshForecast`; the count restarts when the failure class changes (a 429 after an outage starts at 2 minutes, not at a long one). `WeatherNotifier.refresh` passes `explicit: true`. Zone: new `ZoneFailureReason.offline` for `http.ClientException` (client and DNS), mapped both ways to `FailureReason.offline`; timeout stays timeout.
3. **Controller (Task 3, TDD).** `InputRecoveryController` (injectable timer, callbacks) plus `inputRecoveryProvider` and `inputRecoveryTimerProvider`. It listens to the selected place, the weather forecast envelope and `VisibilityState`, owns one timer, calls `CachedWeatherRepository.refreshLocation` (never `WeatherNotifier.refresh`) and `VisibilityNotifier.retry`. `MyApp` reads it in `initState`, feeds `setForeground(!lifecycle.isAway)` from the existing lifecycle callback and calls `attemptNow()` on `resumed`; no second observer.

## Verification (printed results)

| Check | Result |
|---|---|
| `flutter test` providers, dashboard/data, data_layer, token_guard_test, token_mirror_test | `+300 ~12: All tests passed!` (skips are the existing H3/FFI ones) |
| New tests | repository retry windows (offline and timeout slots 3,5,8,13,21,21; rate-limit, server, malformed minute backoff; explicit; shared request; success clears; class change), zone reason mapping, `WeatherNotifier.refresh` explicit via the real cache repository, 19 controller and provider tests with fake timers and fake clock |
| `flutter analyze` touched libraries and tests | no errors or warnings; only info-level lints, same kinds as the pre-existing ones in these files (the two new infos are `cascade_invocations` on consecutive `ref.listen` calls) |
| Website gate script | 1/8 to 8/8 all passed, `RESULT: all website gates passed.`; `88 source copies match the repository`; prod check 200 on all pages including offline with the new excerpt, console and server log clean |

TDD note: the repository tests were written before the implementation but the first test run happened after both were in place, so no separate RED run was recorded for them (the zone tests were RED by compile error on the missing enum value).

## Deviations from Plan

**1. [Rule 1/2 - needed for correctness] Backing-off answer keeps the last failure's reason.** The plan did not name it, but the controller can only recognise a transport failure if a refresh inside the wait still reports offline or timeout. Before, it always reported `providerUnavailable` with the message "Weather refresh is backing off." The message is unchanged. The malformed-hours and thrown-exception branches now record their reason too, so an explicit Retry cannot bypass their 30-minute wait because of an older transport failure.

**2. [Order] Commit order.** Docs first as a docs-only commit for `docs/runtime-contracts.md`. `offline.mdx`, the manifest line and the synced copies were committed last, after the provider file exists, because the page quotes it and the build would break otherwise.

**3. [Scope] Raw `SocketException` is not mapped to offline.** Mapping it needs `dart:io`, which the web build cannot import. `http.ClientException` is what the IO client throws for no route and DNS failure, so the app is covered; the existing test that a bare `SocketException` is `providerUnavailable` is unchanged.

## Not verified (stated plainly)

- **A real network on and off switch on a device or simulator was not run.** Timing, the foreground and resume wiring in `MyApp`, and the quietness on screen are proven by fakes only. `MyApp` itself has no test.
- No Cloudflare deploy and no production call; no test touches open-meteo.com or the Worker.
- Weather that already has retained hours (stale) and fails to refresh is not retried by the controller: `getForecast` returns the cache without a reason, so it cannot tell. The 30-minute maintenance cadence and an app resume still refresh it. The controller targets the unavailable state G-10-2 describes.

## Notes for the owner

- **Cadence is a proposal for owner review** (3, 5, 8, 13, 21 seconds). Changing it is one constant list plus the two documents.
- `MyApp.initState` now reads `inputRecoveryProvider`, which listens to `astrContextProvider`, `weatherForecastProvider` and `visibilityProvider`. These therefore start building when the app starts (the weather and zone fetch for the selected place begins once the context resolves, during the splash, rather than when Home first reads them). Behaviour after that is unchanged; this is worth a look on a device.
- A place change races the recompute of the forecast provider: for one evaluation the previous place's failed envelope can be taken as the new place's. The effect is a timer that is cancelled again once the forecast reloads, and the first attempt is 3 seconds later anyway; recorded here, not fixed.

## Known Stubs

None.

## Threat Flags

None new. T-vnt-09: only transport failures use the short slots, cadence capped at 21 s, one timer, repository dedup, tests assert rate limit, server error and malformed are not retried. T-vnt-10: the controller cancels on a place change and the repository's epoch and eligibility checks are untouched. T-vnt-11: zone retry uses the single-cell lookup (`VisibilityNotifier.retry`), never `/health` or `/stats`; tests use fakes.

## Commits (plan base 41d68cc)

- c07072d docs: contract for reconnect recovery (`docs/runtime-contracts.md`)
- 6125da7 feat: reason-aware weather retry window and offline zone reason (code and tests)
- b4e27a9 feat: foreground recovery controller, `MyApp` wiring, tests
- 69f597d docs: `offline.mdx`, manifest line, synced source copies

## Left unstaged / uncommitted (owner hunks, untouched)

`.gitignore`, `android/gradle/wrapper/gradle-wrapper.properties`, `docs/catalogue-spec.md`, `docs/next-steps.md`, `website/content/source/manifest.json` (the owner's other hunks stay in the working tree; only my line is committed), the deleted `website/content/source/lib/...` copies of removed widgets, untracked `website/content/source/lib/app/router/night_picker_sheet.dart`, `website/src/lib/docs-nav.ts` and the other `website/` and `.planning/` changes.

## Self-Check: PASSED

- c07072d, 6125da7, b4e27a9, 69f597d are ancestors of HEAD; `git rev-list --count 41d68cc..HEAD` = 4.
- `input_recovery_provider.dart`, its test and its synced copy exist.
