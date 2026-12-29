---
phase: 19-forecast-and-migrated-screen-acceptance
reviewed: 2026-12-29T00:00:00Z
depth: standard
files_reviewed: 89
files_reviewed_list:
  - lib/app/router/scaffold_with_nav_bar.dart
  - lib/core/design/astr_event.dart
  - lib/core/design/astr_forecast.dart
  - lib/core/design/astr_glass.dart
  - lib/core/design/astr_graph.dart
  - lib/core/design/astr_list.dart
  - lib/core/engine/ephemeris/solar_system_geometry.dart
  - lib/features/astronomy/data/jpl_astro_engine.dart
  - lib/features/astronomy/data/jpl_operation_coverage.dart
  - lib/features/catalog/domain/services/catalogue_visibility.dart
  - lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart
  - lib/features/context/domain/entities/observer_timezone.dart
  - lib/features/context/domain/entities/observing_night_date.dart
  - lib/features/context/presentation/providers/astr_context_provider.dart
  - lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart
  - lib/features/dashboard/data/datasources/open_meteo_weather_service.dart
  - lib/features/dashboard/data/repositories/cached_air_quality_repository.dart
  - lib/features/dashboard/data/repositories/cached_weather_repository.dart
  - lib/features/dashboard/domain/logic/sky_verdict.dart
  - lib/features/dashboard/presentation/home_screen.dart
  - lib/features/dashboard/presentation/providers/home_facts_provider.dart
  - lib/features/dashboard/presentation/providers/night_window_provider.dart
  - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
  - lib/features/dashboard/presentation/providers/weather_provider.dart
  - lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
  - lib/features/dashboard/presentation/widgets/home_sky_hero.dart
  - lib/features/events/** (data/, domain/, presentation/, index.dart)
  - lib/features/forecast/domain/entities/daily_forecast.dart
  - lib/features/forecast/domain/entities/forecast_night.dart
  - lib/features/forecast/presentation/forecast_screen.dart
  - lib/features/forecast/presentation/providers/forecast_provider.dart
  - lib/features/forecast/presentation/widgets/upcoming_events_section.dart
  - lib/features/profile/presentation/screens/locations_screen.dart
  - lib/features/sky_map/sky_map_screen.dart
  - scripts/ephemeris/check_ut1_utc_bound.py
  - scripts/ephemeris/fetch_usno_event_reference.py
  - scripts/ephemeris/generate_event_eclipse_reference.py
  - scripts/ephemeris/generate_event_geometry_reference.py
  - scripts/ephemeris/validate_events_astronomical.dart
  - website/src/components/app/app-event.tsx
  - website/src/components/app/app-forecast-day-row.tsx
  - website/src/components/app/app-foundations.tsx
  - website/src/components/app/app-icons.tsx
  - website/src/lib/astr-observing-family.ts
findings:
  critical: 0
  warning: 8
  info: 5
  total: 13
status: issues_found
---

# Phase 19: Code Review Report

**Reviewed:** 2026-12-29
**Depth:** standard
**Files Reviewed:** 89 (the list above groups the `lib/features/events/**` and remaining `website/src` and `scripts/ephemeris` members; every file in `review-src.txt` was read or diffed)
**Status:** issues_found

## Summary

The astronomy finders, the scan and refine helper, the night-keyed providers and the meteor table loader are in good shape. I traced these specifically:

- Every search is bounded: `findRoots` rejects spans over `maxSteps`, `refineRoot` and `refineExtremum` end within `maxIterations`, and `_splitByCloud`, `eventFrameContaining` and `eventFramesOf` always advance.
- Slice boundaries share one sample, and a crossing exactly on a sample belongs to one bracket only.
- The ±180 wrap guard in `findRoots` is correct for the step sizes used.
- Stale async replies are handled consistently: the key is read before the first await, tagged on the result, and re-checked through `settledForKey` or `superseded`.
- The meteor table loader rejects oversize, unknown-field, non-finite and out-of-range input, and one violation rejects the whole file.

No security vulnerability, data-loss path or crash was found. There are no Critical issues.

The eight warnings are behavioural contradictions or latent defects:

- A lunar eclipse is withheld by a Zone or sky failure although its rule says it needs no sky (WR-01).
- The weather window comment claims all 21 nights are covered, which is false for +10 (WR-02, the known F1).
- The night clamp compares civil dates rather than frames (WR-03).
- The solar evaluation cache key omits a disclosed value (WR-04).
- Event and night providers are never evicted (WR-05).
- The meteor table has two latent integrity gaps (WR-06).
- The domain layer imports presentation providers (WR-07).
- The reference-fetch scripts verify less than their documentation implies (WR-08).

## Warnings

### WR-01: A lunar eclipse is withheld when the Zone or sky inputs fail, although its rule reads no sky

**File:** `lib/features/events/presentation/providers/event_visibility_provider.dart:505-540`
**Issue:** `EclipseVisibilityRule` documents that "a lunar eclipse needs no dark-sky test ... so no sky hour is read" (`eclipse_visibility_rule.dart:15-16`), and the solar path deliberately avoids the sky ("a Zone or sky failure cannot hide a daytime event", `event_visibility_provider.dart:638-641`). The lunar path does not. For every non-solar rateable event the provider awaits `skySamplesResultFamily(frameDate)`. When that set is null (Zone lookup failed or still unsupported) it returns `EventVisibility.projected(CatalogueVisibilityScience.unavailable(unavailableZone / skyUnavailable))` before the rule runs. It also returns `unavailable` when the set's model or place check fails. So a lunar eclipse shows as unavailable on a Zone outage, and is pending while the Zone settles, although the rule would rate it from the Moon's altitude and the forecast cloud alone. `skyHours` is passed to the rule and ignored.
**Fix:** Branch on the event type before the sky wait, as the solar branch does. A lunar eclipse needs the night interval, the Moon trajectory and the cloud hours, not the sky set.
```dart
if (event.type == EventType.lunarEclipse) {
  // no sky samples: the rule never reads them
  return _bodyEvaluation(ref, key: key, event: event, site: site, interval: interval,
      clip: clip, reference: reference, skyHours: const <CatalogueSkyHour>[],
      isSuperseded: () => superseded, pending: pending);
}
```
(or hoist the `gate.run(...)` block into a helper that takes `skyHours` and `cloudSavedAt` as optional).

### WR-02: The retained weather window excludes the end of the +10 night, and the comment says it does not (known F1)

**File:** `lib/features/context/domain/entities/observer_timezone.dart:13-29` (also `weather_provider.dart:95-102`, `cached_weather_repository.dart:152-156`, `observing_night_date.dart:16-20`)
**Issue:** This confirms the known open finding F1 and gives the root cause. The night of civil date D+10 runs from the evening of D+10 to the following morning, but the window ends (exclusive) at local midnight of D+11, so the hours after midnight are `unsupported`. The doc comment on `weatherWindow` ("so the 21 observing nights the calendar offers are all covered") and the `kObservingNightRangeDays` doc ("The top-bar stepper, the night picker, the Sky Map picker ... read it") are therefore false for the last night. This goes beyond Forecast: Home, the stepper and the picker can still select +10. There `_gatherNightInputs(weatherRequired: true)` finds `WeatherGuidanceEligibility.evaluate` unusable (`unsupported`, `retryable: false`), so Home's verdict for the last selectable night is withheld. Events on that night treat the post-midnight hours as uncovered, so `cloudMissing` is set and the row reads "Clouds not included". The service already fetches through D+11 23:00 (`forecast_days: 12`), so the data is present and then discarded by `_withinWindow`.
**Fix:** Either end the window at the frame end of the last selectable night (local noon of D+11), or make the selectable range one night shorter than the retained window.
```dart
tz.TZDateTime(local.location, local.year, local.month,
        local.day + kObservingNightRangeDays + 1, 12) // local noon: end of the +10 frame
    .toUtc(),
```
Update the doc comments on both constants either way.

### WR-03: The night clamp compares civil dates, not frames, so a selected night can shift by one on a cross-zone place change

**File:** `lib/features/context/domain/entities/observing_night_date.dart:41-53`; used by `lib/features/context/presentation/providers/astr_context_provider.dart:143-153, 202, 273, 305`
**Issue:** `clampObservingNight` tests the wall-clock civil date of `selectedDate` against `[today-10, today+10]`, but a night is identified by its frame (`observingFrameOf`: before 12:00 the night is the previous civil day's). `updateLocation` and `_acquire` keep the *instant* when the place changes (`observerTime(location, previous.selectedDate)`), so the 22:00 anchor becomes a different wall-clock time in the new zone. Two consequences follow.
- **Upper bound:** a +10 night anchored at 22:00 in New York is 03:00 on D+11 in London. Its civil date D+11 is over the bound, so it is clamped to D+10 03:00, which is the frame of D+9. The user's night silently becomes +9.
- **Lower bound:** a selection that lands at 03:00 on civil date D-10 in the new zone is the frame of D-11, which is outside the selectable range, but it passes the `civil >= first` test and is kept.
The clamp and the range the UI offers are defined on frames (`NightPickerSheet`, `steppedNight`), so this is an inconsistency between the rule and its two readers.
**Fix:** Clamp on the frame date and re-anchor at `kObservingNightHour`.
```dart
final DateTime frame = observingFrameOf(selected);          // UTC midnight of the night's date
final ({DateTime first, DateTime last}) b = observingNightBounds(placeToday);
final DateTime first = DateTime.utc(b.first.year, b.first.month, b.first.day);
final DateTime last  = DateTime.utc(b.last.year,  b.last.month,  b.last.day);
if (!frame.isBefore(first) && !frame.isAfter(last)) return selected;
final DateTime bound = frame.isBefore(first) ? first : last;
return observingNightInstant(bound);
```

### WR-04: The solar eclipse evaluation cache key omits `cloudSavedAt`, so the "saved N ago" disclosure can use an old fetch time

**File:** `lib/features/events/presentation/providers/event_visibility_provider.dart:686-696`
**Issue:** The composite and lunar path keys the gate with `skyFingerprint(set)`, which includes each hour's `cloud.updatedAt`. The solar path keys it with the constant `'solar-eclipse-local-1'` plus `cloudHours`, which hold only the cloud fractions. `cloudSavedAt = weather.provenance.fetchedAt` is baked into the settled science (`EventVisibilityInput.cloudSavedAt`), but it is not part of the key. After a refresh that returns the same cloud values, the gate returns the cached science with the previous `cloudSavedAt`. `_projectedAt` then applies only the current `stale` flag. When the forecast next goes stale the row says "Cloud forecast saved <age> ago", measured from the old fetch, so the age is overstated by up to the time since the refresh.
**Fix:** Include the value in the key.
```dart
_EvaluationKey(key, event, 'solar-eclipse-local-1:${cloudSavedAt?.microsecondsSinceEpoch}', cloudHours),
```

### WR-05: Night- and event-keyed provider families are never evicted

**File:** `lib/features/events/presentation/providers/events_provider.dart:48, 81, 111, 217`; `lib/features/events/presentation/providers/event_visibility_provider.dart:239, 390, 769, 791`; `lib/features/forecast/presentation/providers/forecast_provider.dart:124`; `lib/features/dashboard/presentation/providers/night_window_provider.dart:89, 147`; `lib/features/dashboard/presentation/providers/sky_verdict_provider.dart:55, 93, 127, 154, 264, 270, 329, 346, 394`; `lib/features/dashboard/presentation/providers/home_facts_provider.dart:292, 312`
**Issue:** All of these are plain `Provider.family` or `FutureProvider.family` (none `autoDispose`) keyed by a frame date, or by (frame date, `CelestialEvent`). A new frame date is a new member every day, and every selected night, stepper tap and Upcoming date adds members that live for the whole process. Each member holds its settled `CurrentInput` (night intervals, 128-sample sky sets, trajectories, `EventVisibility` with geometry and sky hours) and its dependency subscriptions. `EventVisibilityGate` caps only its own LRU copy at 128 results, so the provider layer defeats that bound. The growth is slow but unbounded for a long-running session, and `eventVisibilityFamily` is keyed by the whole event object, so a recomputed event of the same id adds a second member.
**Fix:** Use `.autoDispose` on the per-night and per-event families. Keep alive only the selected frame, for example with `ref.keepAlive()` inside the selected-frame readers, or by keeping one listener on the selected night, so Home does not recompute while another screen is in front.

### WR-06: Meteor table integrity gaps: `synthetic` tables are accepted, and a rejected table is reported as a quiet period

**File:** `lib/features/events/data/meteor_shower_table.dart:164-185, 233-256`; `lib/features/events/data/finders/meteor_shower_finder.dart:50-59`
**Issue:** Two latent defects, both dormant while `kMeteorShowersShipped` is false and live the moment plan 19-35 ships an asset.
- **Synthetic tables.** `MeteorShowerProvenance.synthetic` is documented "A shipped table must not be synthetic" (`:114`), but `load`, `shared` and `parse` never check it. A bundled table carrying `"synthetic": true` is accepted and listed as real data. The only guard is a test of the flag.
- **Rejected table.** `MeteorShowerFinder.find` catches every table error and returns an empty list. `JplEventSource` declares `meteorShower` as covered once the finder is registered, and its own contract (`event_coverage.dart:16-20`) says an unavailable answer is never an empty period. A corrupt or oversize asset therefore yields "No events tonight", and `eventsBetween` returns `EventsComputed` rather than `EventsFailure`. The comment excuses it as "not an engine failure", but the user sees an outage worded as a valid empty period, which the events design rules out.
- **Minor.** `provenance.url` and `terms` are only checked as non-empty text, and `activityStart` and `activityEnd` are validated but unused by any rule.
**Fix:** Reject `synthetic == true` in `MeteorShowerTable.load` (keep it accepted in `parse` for tests via a `{bool allowSynthetic = false}` argument). Let `MeteorShowerFinder.find` throw `EventFinderException(CalculationFailure('The meteor shower table could not be read.'))` so `JplEventSource` reports `EventsFailure(recoverable: false)` instead of an empty list.

### WR-07: Domain code imports presentation providers

**File:** `lib/features/events/domain/entities/event_visibility.dart:10`; `lib/features/events/domain/logic/event_visibility_rules.dart:20-23`; `lib/features/events/domain/logic/eclipse_visibility_rule.dart:47-50`; `lib/features/events/domain/logic/meteor_shower_rule.dart:33-36`
**Issue:** CLAUDE.md fixes the layering: domain "Depends on: Nothing platform-specific" and `presentation/` depends on domain, not the reverse. These domain files import `catalog/presentation/providers/catalogue_visibility_provider.dart` (for `CatalogueVisibilityScience`) and `catalogue_detail_sections_provider.dart` (for `CataloguePositionLimit`), and so transitively `flutter_riverpod`, the engine providers and the weather providers. The "pure value, no clock, no service" claim for `EventVisibilityInput` is therefore only true at the call level, not at the dependency level, and a rule cannot be unit-tested without the provider graph being importable. `CatalogueVisibilityScience` and `CataloguePositionLimit` are plain value types.
**Fix:** Move `CatalogueVisibilityScience`, `CataloguePositionLimit` and `CatalogueVisibilityCause` into `catalog/domain/` (the Phase 18 `catalogue_visibility.dart` is already there) and re-export from the provider files so existing imports keep compiling.

### WR-08: The reference-fetch scripts check less than their documentation says

**File:** `scripts/ephemeris/fetch_usno_event_reference.py:81-96, 189-229`; `scripts/ephemeris/generate_event_eclipse_reference.py:362-368, 410-441, 732-741, 779-820`; `scripts/ephemeris/generate_event_geometry_reference.py:228-232`
**Issue:**
- **Redirects.** `urllib.request.urlopen` follows redirects, including to other hosts, and the scripts only check `response.status == 200`. The recorded `url` is the requested one, not `response.geturl()`. The header says "Two fixed public URLs per year", but nothing enforces that the body came from that host. `response.read()` has no size cap, so a hostile or broken response can grow without bound.
- **USNO `--check`.** The USNO check re-hashes the stored bodies against the stored hashes, and both live in the same file, so any edit that updates the body and its hash passes. It proves internal consistency, not provenance. This is true only of the USNO fixture. The NASA page fetch compares against hard-coded pins, which is the right design.
- **Pin mismatch.** In the eclipse generator a pin or phrase mismatch is caught as `ValueError` and recorded as `'status': 'not run'` with exit status 0 (`:441`, `:785`). A changed NASA page, the exact event the pins exist for, produces a quiet fixture instead of a failing run.
- **USNO solar listing.** The USNO solar-eclipse JSON (`:790-800`) is fetched unpinned and parsed with `json.loads`, so it has no integrity check beyond the recorded hash.
**Fix:** Add a shared `fetch` that refuses a final URL outside the expected host and reads at most a fixed number of bytes.
```python
with urllib.request.urlopen(request, timeout=T) as response:
    if urllib.parse.urlsplit(response.geturl()).netloc != urllib.parse.urlsplit(url).netloc:
        raise ReferenceError_(f'{url}: redirected to {response.geturl()}')
    raw = response.read(MAX_BYTES + 1)
    if len(raw) > MAX_BYTES:
        raise ReferenceError_(f'{url}: body larger than {MAX_BYTES} bytes')
```
For the pins, make a mismatch an explicit `--allow-unpinned` decision or a non-zero exit, and say in the `--check` docstring that it verifies consistency only.

## Info

### IN-01: `EventType` documentation contradicts the shipped conventions

**File:** `lib/features/events/domain/entities/event_type.dart:14-18, 24-25`
**Issue:** `conjunction` reads "share the same ecliptic longitude or right ascension", but the owner convention OQ-5 and `ConjunctionFinder` use ecliptic longitude only. `meteorShower` reads "at its peak and over its activity period", but OQ-4B and `MeteorShowerFinder` use the peak night only. `activityStart` and `activityEnd` do not widen the window.
**Fix:** Align both doc lines with `conjunction_finder.dart` and `meteor_shower_finder.dart`.

### IN-02: New date formatting uses the default locale while every other word is English

**File:** `lib/features/forecast/presentation/forecast_screen.dart:206-207`; `lib/features/forecast/presentation/widgets/upcoming_events_section.dart:55-65`
**Issue:** `DateFormat('EEEE')`, `'d MMM'`, `'EEEE d MMMM'`, `'EEE'` and `'MMM'` have no locale argument. The app registers `tr` through `EasyLocalization`, and `Today`, `Cloud 32%`, the pills and the website documentation ("Wed 28 Dec") are English only. On a Turkish device the day rows and the date column mix languages. Without date data initialised for that locale the format call can also throw `LocaleDataException` during build.
**Fix:** Pass `'en'` (or the locale the rest of the screen uses) consistently, or format through one shared helper.

### IN-03: `check_ut1_utc_bound.py` fails with a traceback on a short or incomplete file

**File:** `scripts/ephemeris/check_ut1_utc_bound.py:86-91`
**Issue:** After recording a failure for "no row for the last day", the script continues to `max(values)`, `max(window)` and `max(d for ... if f == 'I')`. On a truncated or wrong file any of these raises `ValueError: max() arg is an empty sequence`. It still exits non-zero, but with no JSON and no `failures` list, which is the output the ledger records. A non-ASCII byte also raises on `data.decode('ascii')`.
**Fix:** Return early with the failures printed when `values`, `window` or the measured rows are empty, and decode with `errors='strict'` inside a `try` that appends to `failures`.

### IN-04: Dead code left by the final design

**File:** `lib/features/forecast/presentation/providers/forecast_provider.dart:38-48`; `lib/features/events/domain/logic/eclipse_visibility_rule.dart:109-114`; `lib/features/events/domain/logic/event_visibility_rules.dart:46-47`
**Issue:**
- `forecastNights(ObserverInputKey)` has no caller in `lib/`; `forecastNightRowProvider` rebuilds the same instant itself, so the two copies can drift and `forecastNights` throws on an unknown zone where the provider degrades.
- `EclipseVisibilityRule`'s `night == null` / `noNight` branch cannot be reached from the provider, which returns `EventVisibility.noNight` for every non-solar rateable event in a polar-day frame (`event_visibility_provider.dart:447-456`).
- `EventVisibilityInput.cloudStale` is never set by the provider (the stale flag is applied afterwards in `_projectedAt`), so the three `cloudStale: input.cloudStale` reads are always false.
**Fix:** Delete `forecastNights`. Either remove the unreachable branch and parameter, or have the provider pass the flag so the rule is the single place it is applied.

### IN-05: The earlier "is this night rated" horizon is measured from the frame, not the civil date

**File:** `lib/features/dashboard/presentation/providers/sky_verdict_provider.dart:280-288, 397-407`
**Issue:** `isNightRated` counts nights from `todayFrame` (`observingFrameOf(now)`), which before local noon is yesterday's frame, while the selectable range counts civil dates (`observingNightBounds`). Between local midnight and noon the last selectable night is +11 frames from `todayFrame`, so it is shown `cloudFree` even where weather is usable. At present this is hidden by WR-02 (the +10 night has no usable weather), but the two will disagree as soon as WR-02 is fixed.
**Fix:** Compute `todayFrame` from the place's civil date for this comparison, or compare `kRatedNightHorizon` against the same civil-date bound the UI uses.

---

_Reviewed: 2026-12-29_
_Reviewer: Claude (gsd-code-reviewer)_
_Depth: standard_
