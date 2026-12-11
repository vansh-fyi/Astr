---
phase: 13-air-quality-in-sky-state-and-atmospherics
reviewed: 2026-12-08T00:00:00Z
depth: standard
files_reviewed: 50
files_reviewed_list:
  - lib/constants/external_urls.dart
  - lib/core/config/api_config.dart
  - lib/core/design/astr_list.dart
  - lib/core/design/astr_widgets.dart
  - lib/core/utils/astr_sky_model.dart
  - lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart
  - lib/features/dashboard/data/repositories/air_quality_repository_impl.dart
  - lib/features/dashboard/data/repositories/cached_air_quality_repository.dart
  - lib/features/dashboard/domain/entities/air_quality_forecast.dart
  - lib/features/dashboard/domain/logic/sky_verdict.dart
  - lib/features/dashboard/domain/repositories/i_air_quality_source.dart
  - lib/features/dashboard/presentation/providers/air_quality_provider.dart
  - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
  - lib/features/dashboard/presentation/widgets/air_quality_words.dart
  - lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
  - lib/features/dashboard/presentation/widgets/conditions_card.dart
  - lib/features/dashboard/presentation/widgets/home_sky_hero.dart
  - lib/hive/hive.dart
  - lib/my_app.dart
  - scripts/astr_sky.py
  - scripts/test_astr_sky.py
  - test/core/design/astr_aqi_category_test.dart
  - test/core/design/astr_list_test.dart
  - test/core/design/astr_widgets_test.dart
  - test/core/design/red_mode_components_test.dart
  - test/core/utils/astr_sky_model_test.dart
  - test/features/dashboard/data/datasources/open_meteo_air_quality_service_test.dart
  - test/features/dashboard/data/repositories/air_quality_repository_impl_test.dart
  - test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart
  - test/features/dashboard/domain/logic/aerosol_tracer_test.dart
  - test/features/dashboard/domain/logic/sky_verdict_test.dart
  - test/features/dashboard/presentation/pages/home_screen_test.dart
  - test/features/dashboard/presentation/providers/air_quality_provider_test.dart
  - test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart
  - test/features/dashboard/presentation/widgets/air_quality_words_test.dart
  - test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart
  - test/features/dashboard/presentation/widgets/conditions_card_test.dart
  - test/features/dashboard/presentation/widgets/home_sky_hero_test.dart
  - website/src/app/styles.css
  - website/src/components/app/app-foundations.tsx
  - website/src/components/app/app-ui.css
  - website/src/components/app/app-widgets.tsx
  - website/src/components/app/component-playgrounds.tsx
  - website/src/components/app/playground.tsx
  - website/src/components/app/science.tsx
  - website/src/components/docs/demos/sky-calculators.tsx
  - website/src/components/docs/demos/sky-tables.tsx
  - website/src/lib/astr-sky.ts
  - website/src/lib/sky-vectors.ts
  - website/src/mdx-components.tsx
findings:
  critical: 0
  warning: 5
  info: 5
  total: 10
status: issues_found
---

# Phase 13: Code Review Report

**Reviewed:** 2026-12-08
**Depth:** standard
**Files Reviewed:** 50
**Status:** issues_found

## Summary

Reviewed the air-quality datasource, repository, cache, providers, verdict wiring, widgets, the Python and
TypeScript sky-model ports, and the tests. `dart analyze` on the touched `lib` code reports no errors (only
pre-existing `avoid_catching_errors` infos), the Python reference tests pass (28/28) and the Dart sky-model and
verdict-logic tests pass. The datasource validation is careful (per-field units, strict timestamps, no
null-to-zero substitution) and the sky-model Dart, Python and TypeScript ports agree.

No data-loss or security defect was found. The problems are behavioural: one cache path that can repeat
network requests, a Retry affordance that can be a silent no-op, a failure reason that overrides retained
valid hours (contradicting the stated D-08a rule), a documented flag that is never produced, and a stale-label
gap in the merge. Nothing in the website or the byte-identical mirrors changes these conclusions. There is no
Structural Findings (fallow) input for this review.

## Warnings

### WR-01: A failed cache write still notifies, so the forecast provider can refetch in a loop

**File:** `lib/features/dashboard/data/repositories/cached_air_quality_repository.dart:359-376`
**Issue:** In `_fetch`, when `_write` throws (disk full, box closed), `persisted` becomes false but the code
continues to `_failures.remove`, `_retryAfter.remove` and `_notify()` unconditionally. `_notify()` makes
`airQualityRevisionProvider` emit, which invalidates `airQualityForecastProvider`. That calls `getForecast`,
and `cachedForecast` is null because nothing was stored (or the old entry is past `refreshInterval`). So
`refreshForecast` is not gated by `_isFresh`, `_retryAfter` was just cleared, and a new network request
starts. Each successful request fails to persist, notifies again and repeats. It stops only when a 429 or
other failure sets a backoff. The only test (`cached_air_quality_repository_test.dart:534`) checks the
returned envelope and never the follow-up request count, so this is not covered.
**Fix:** Do not signal a change, and set a due-gate, when the write did not land:
```dart
if (!current()) return expired;
if (!persisted) {
  // Validated data is usable in memory, but a retry storm must not follow.
  _retryAfter[id] = fetchedAt.add(refreshInterval);
  return _envelope(stored).copyWith(reason: FailureReason.persistenceFailure);
}
_failures.remove(id);
_lastFailure.remove(id);
_retryAfter.remove(id);
_notify();
return cachedForecast(location) ?? _envelope(stored);
```
Add a test that counts `source.fetchForecast` calls after a refresh on a closed box plus a `changes` event.

### WR-02: Retry is offered for missing values but is a silent no-op inside the 3 hour gate

**File:** `lib/features/dashboard/presentation/widgets/air_quality_words.dart:143-153,162`
(with `air_quality_provider.dart:244-269` and `cached_air_quality_repository.dart:311-314`)
**Issue:** `statement` sets `retry = true` when the covered hour has no AQI, when the hour's AOD is unusable,
or when `defaultedDarkHours > 0`. `foot` likewise offers `onRetry` when a reading exists. But
`retryAirQualityIn` calls `refreshLocation(explicit: true)`, and `refreshForecast` returns the cached
envelope without any request while `_isFresh(cached.fetchedAt)` (under 3 hours) and also during any
provider-side backoff. The doc comment on `retryAirQualityIn` admits Retry skips only a transport wait and
"never the 3 hour due gate". So for a hole in otherwise fresh data, the user taps Retry, sees the loading
variant flash, and the same statement returns with no new data. A provider-side outage backoff of up to 32
minutes behaves the same way. Retry that can never change the outcome is the false affordance the
"Retry only when a new attempt can help" rule forbids.
**Fix:** Offer Retry only when a request can actually be made: expose the due and backoff state from the
repository (for example `bool canRefreshNow(location, {explicit})`), have `AirQualityReading`/the provider
carry it, and gate `canRetry`/`onRetry` on it. Alternatively let an explicit refresh bypass the fresh gate
once per `refreshInterval` when the selected hour has a null field.

### WR-03: A failure reason of `unsupportedRequest` hides retained, covered hours

**File:** `lib/features/dashboard/presentation/providers/air_quality_provider.dart:153-157`
(with `cached_air_quality_repository.dart:416-421`)
**Issue:** `AirQualityEligibility.evaluate` returns `unsupported` whenever `envelope.reason ==
unsupportedRequest`, before looking at the payload. `_fallback` returns the retained cache with
`copyWith(reason: reason)`, and `AirQualityRepositoryImpl._reason` maps every non-429, non-5xx bad response
(any 4xx, not only the "No data" 400) to `unsupportedRequest`. So a single odd 4xx on a refresh turns a place
with fully covered, valid hours into "Air quality not supported for this date" with no Retry, for as long as
the backoff envelope is returned. That contradicts the stated rule (D-08a): "a covered, valid hour stays
usable through a failed or due refresh". The same envelope reason is also what `refreshForecast` returns for a
not-retained place, so a transient ineligibility is reported as a permanent "not supported".
**Fix:** Decide from the payload first. Look up the hour, and return `unsupported` for a reason of
`unsupportedRequest` only when there is no covering hour:
```dart
final AirQualityHour? hour = CachedAirQualityRepository.hourAt(envelope.payload, t);
if (hour == null && (envelope.reason == FailureReason.unsupportedRequest || ...)) {
  return (null, unsupported);
}
```
Also narrow the `_reason` mapping so only 400 (not every 4xx, such as 401, 403 or 408) maps to
`unsupportedRequest`.

### WR-04: The "flagged, never clamped" out-of-range AOD claim is never implemented

**File:** `lib/core/utils/astr_sky_model.dart:128-131,222` and `lib/features/dashboard/domain/logic/sky_verdict.dart:30-34`
**Issue:** `aodTestedMax` is documented as: "A result above it is flagged with [aerosolInTestedRange], never
clamped." `aerosolInTestedRange` has no caller anywhere in `lib/`. `SkyVerdict` carries no field for it, the
hero has no note for it, and `SkyVerdictCalculator.compute` runs the moon-extinction fit and the haze loss at
any AOD up to the datasource cap of 5.0. So for a smoke or dust event (AOD above 0.5) the verdict, the cause
`haze` and the state are produced from a model the code itself calls untested, with no disclosure on Home.
Only the Atmospherics HAZE cell says "Above tested range", and it re-implements the test with
`aod > AstrSkyModel.aodTestedMax` instead of calling the function. This is dead code plus a missing
disclosure, in the exact scenario (heavy haze) the feature exists for.
**Fix:** Add an `aerosolOutOfRangeHours` (or bool) to `SkyVerdict`, computed in `compute` from
`aerosolInTestedRange(aodOf(h))` over dark hours, surface it in `HomeSkyHero.partialNotes` (and the sheet's
statement), and have `hazeDetail` call `aerosolInTestedRange`. Otherwise delete the function and fix the
docs.

### WR-05: Merged old hours keep their values but are relabelled with the new fetch time

**File:** `lib/features/dashboard/data/repositories/cached_air_quality_repository.dart:345-358`
**Issue:** On a successful refresh, retained hours of the same grid cell are merged under the new
`fetchedAt = now`, and only hours present with at least one valid field in the new response overwrite them.
If a later response drops an hour (both fields invalid or missing, which `_validHours` and the datasource
discard), the previous fetch's value for that hour survives and is now reported as fresh (`availability:
available`, `fetchedAt = now`, and `AirQualityReading.stale == false`). The reading, the "Updated HH:MM"
source row and the verdict all treat a value that may be days old as if just fetched. Forecast values change
between model runs, so the displayed age is wrong for those hours, and staleness is deliberately "a label
only", which makes the label the only protection.
**Fix:** Store `fetchedAt` per hour (or store the fetch time of the oldest merged hour) and compute
`stale`/`updated` from the age of the selected hour's own fetch. Alternatively, drop retained hours that the
new response covers by time but not by value, so a gap is shown as a gap.

## Info

### IN-01: Atmospherics readouts flash to Loading on a routine refresh when a statement offers Retry

**File:** `lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart:212`
**Issue:** `airBusy` includes `((said?.canRetry ?? false) && airResultLoading)`. `airResultLoading` is true
during any background recompute of `airQualityInputResultProvider` (for example after a successful
refresh notification), not only during a user Retry, which `airRetrying` already covers. While a hole exists
(`canRetry` true), the two cells and the statement drop to Loading on every background refresh, contrary to
the "a covered same-key reading stays quietly through a routine refresh" intent in
`airQualityInputStateProvider`.
**Fix:** Drop the `airResultLoading` term and rely on `airRetrying`, or confirm it is intentional and
document why.

### IN-02: Air-quality input key truncates to the UTC hour, which is wrong for half-hour zones

**File:** `lib/features/dashboard/presentation/providers/air_quality_provider.dart:186-191`
**Issue:** The key instant is `DateTime.utc(y, m, d, h)`, but the datasource explicitly supports hourly
marks at :30 and :45 UTC (India, Nepal). Two selected instants in different provider hours can share a key
(10:10 and 10:50 UTC both map to 10:00, though the hour boundary is 10:30). The same-key rule then keeps the
previous hour's reading on screen while the new one loads, and `settledForKey` will accept it. Minor, since
the next result replaces it.
**Fix:** Key on the provider hour (the stored `hourStart`) or on the zone's local hour, as the weather key
does, rather than the UTC clock hour.

### IN-03: Presentation providers call the data layer for domain logic, and stale logic is duplicated

**File:** `lib/features/dashboard/presentation/providers/air_quality_provider.dart:160-165,180`
**Issue:** `AirQualityEligibility` (presentation) calls `CachedAirQualityRepository.hourAt` and re-derives the
stale rule (`isNegative || age >= staleAfter`) that `CachedAirQualityRepository._isStale` already owns. The two
can drift. CLAUDE.md lists "presentation providers importing the data layer" as an existing anti-pattern; this
adds more of it.
**Fix:** Move `hourAt` to `AirQualityForecast` (domain) and expose staleness as a static or entity method used
by both places.

### IN-04: Hero says "Haze unavailable" while air quality is merely loading

**File:** `lib/features/dashboard/presentation/providers/sky_verdict_provider.dart:116-121` and
`lib/features/dashboard/presentation/widgets/home_sky_hero.dart:91-100`
**Issue:** By design (D-05) a pending air-quality forecast makes every dark hour take the default AOD and the
verdict `partial`, so on cold start the hero first shows "Haze unavailable, assuming clear air", then the
note disappears when the forecast arrives. During a normal load the haze is not unavailable, only not yet
read, so the first frame states something untrue.
**Fix:** Pass the `AsyncValue` state into the verdict result (or a separate flag) and omit the note while
`aq.isLoading`; show it only for a settled error or a gap.

### IN-05: Minor hygiene

**File:** `lib/constants/external_urls.dart:14`, `lib/core/config/api_config.dart:15`
**Issue:** `external_urls.dart` ends with a stray blank line inside the class. `api_config.dart` describes
Open-Meteo as "free for non-commercial use" while this phase adds a second direct, unproxied Open-Meteo call
from a store-distributed app. That is a licensing question for the owner (the free tier excludes commercial
use), not a code defect.
**Fix:** Remove the blank line; confirm the Open-Meteo commercial plan or attribution terms before store
submission, and note the decision next to `airQualityBaseUrl`.

---

_Reviewed: 2026-12-08_
_Reviewer: Claude (gsd-code-reviewer)_
_Depth: standard_
