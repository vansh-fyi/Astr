---
phase: 10-current-baseline-and-runtime-consistency
reviewed: 2026-11-03T00:00:00Z
depth: standard
files_reviewed: 63
files_reviewed_list:
  - lib/app/bootstrap.dart
  - lib/app/router/app_router.dart
  - lib/app/router/scaffold_with_nav_bar.dart
  - lib/core/design/astr_feedback.dart
  - lib/core/design/astr_glass.dart
  - lib/core/design/astr_screen.dart
  - lib/core/design/astr_widgets.dart
  - lib/core/error/failure.dart
  - lib/core/providers/observer_input_provider.dart
  - lib/core/services/device_location_service.dart
  - lib/core/services/location_service_provider.dart
  - lib/core/utils/timezone_helper.dart
  - lib/features/catalog/data/repositories/catalog_repository_impl.dart
  - lib/features/catalog/domain/repositories/i_catalog_repository.dart
  - lib/features/catalog/presentation/providers/object_detail_notifier.dart
  - lib/features/catalog/presentation/providers/rise_set_provider.dart
  - lib/features/catalog/presentation/providers/visibility_graph_notifier.dart
  - lib/features/catalog/presentation/screens/object_detail_screen.dart
  - lib/features/catalog/presentation/widgets/object_list_item.dart
  - lib/features/catalog/presentation/widgets/visibility_graph_widget.dart
  - lib/features/context/data/gps_reminder_store.dart
  - lib/features/context/presentation/providers/astr_context_provider.dart
  - lib/features/context/presentation/providers/gps_reminder_provider.dart
  - lib/features/context/presentation/providers/observer_lifecycle_provider.dart
  - lib/features/context/presentation/widgets/gps_recovery_host.dart
  - lib/features/context/presentation/widgets/location_sheet.dart
  - lib/features/dashboard/presentation/home_screen.dart
  - lib/features/dashboard/presentation/providers/darkness_provider.dart
  - lib/features/dashboard/presentation/providers/home_facts_provider.dart
  - lib/features/dashboard/presentation/providers/prime_view_provider.dart
  - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
  - lib/features/dashboard/presentation/providers/tonight_highlights_provider.dart
  - lib/features/dashboard/presentation/providers/visibility_provider.dart
  - lib/features/dashboard/presentation/providers/weather_provider.dart
  - lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
  - lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart
  - lib/features/dashboard/presentation/widgets/conditions_card.dart
  - lib/features/dashboard/presentation/widgets/conditions_graph.dart
  - lib/features/dashboard/presentation/widgets/highlights_feed.dart
  - lib/features/dashboard/presentation/widgets/home_sky_hero.dart
  - lib/features/dashboard/presentation/widgets/hourly_forecast_list.dart
  - lib/features/dashboard/presentation/widgets/moon_mini_card.dart
  - lib/features/dashboard/presentation/widgets/visibility_mini_card.dart
  - lib/features/forecast/data/repositories/forecast_repository.dart
  - lib/features/forecast/domain/entities/daily_forecast.dart
  - lib/features/forecast/domain/repositories/i_forecast_repository.dart
  - lib/features/forecast/presentation/forecast_screen.dart
  - lib/features/forecast/presentation/providers/forecast_provider.dart
  - lib/features/profile/presentation/widgets/location_options_sheet.dart
  - lib/features/splash/domain/entities/launch_result.dart
  - lib/features/splash/domain/services/smart_launch_controller.dart
  - lib/features/splash/presentation/providers/initialization_provider.dart
  - lib/features/splash/presentation/providers/smart_launch_provider.dart
  - lib/features/splash/presentation/splash_screen.dart
  - lib/main.dart
  - lib/my_app.dart
  - website/src/components/app/app-feedback.tsx
  - website/src/components/app/app-foundations.tsx
  - website/src/components/app/app-icons.tsx
  - website/src/components/app/app-ui.css
  - website/src/components/app/app-widgets.tsx
  - website/src/components/app/component-playgrounds.tsx
  - website/src/components/app/playground.tsx
findings:
  critical: 1
  warning: 12
  info: 6
  total: 19
status: issues_found
---

# Phase 10: Code Review Report

**Reviewed:** 2026-11-03
**Depth:** standard
**Files Reviewed:** 63
**Status:** issues_found

## Summary

The keyed-input design (`ObserverInputKey`, `CurrentInput`, `settledForKey`) is sound. Keys are captured before awaits. Stale replies are rejected by key and by generation. Error and absent states are mostly kept distinct from empty data. The lifecycle and GPS-reminder controllers are careful about stale tokens, disposal and double release. I traced the request-generation ownership in `AstrContextNotifier`, `VisibilityNotifier` and `ObjectDetailNotifier`. I found no stale-write-after-dispose path in the notifiers.

The defects cluster in three places:

1. **Date selection.** The shell's date stepper and picker discard time of day. A date-only selection lands on a different observing night than the label says, and than the Forecast screen selects (CR-01). The selectable range and its copy also disagree with the weather retention window (WR-02, WR-03).
2. **Phase 10 state machines.** `updateDate` silently cancels reverse-geocoding and persistence (WR-01). The GPS reminder controller can wedge permanently on an unexpected error (WR-04). The reminder presenter gate covers only root-level routes (WR-05).
3. **Truthfulness and UI.** Smaller issues include a rendered-but-disabled Retry, a "Galaxie" label, and mixed device-clock and observer-clock use in places that must follow the observer.

No fallow structural findings were supplied. `website/src` files carry the owner's uncommitted working-tree edits; WR-12 and IN-05 are in uncommitted code.

## Critical Issues

### CR-01: Date stepper and picker select a different observing night than the one shown

**File:** `lib/app/router/scaffold_with_nav_bar.dart:64-98` (see also `lib/features/context/presentation/providers/astr_context_provider.dart:220-238`, `lib/features/forecast/presentation/forecast_screen.dart:193`)

**Issue:**
`step()` builds `DateTime(selectedDate.year, selectedDate.month, selectedDate.day + days)`. The picker (`NightPickerSheet`) returns `DateUtils.dateOnly(...)`. Both are local midnight. `updateDate` copies year, month, day, hour, minute and second into a place-zone `TZDateTime`, so every date-only selection becomes **00:00 on that date**.

All night keys use a noon-to-noon frame:
- `observingFrameDate` (`sky_verdict_provider.dart:36`) maps `local.hour < 12` to the previous date.
- `observingNightAt` (`observing_night_logic.dart:44-57`) returns the night that began the previous evening.

Walkthrough for "now" = Nov 3 22:00 (current-time mode, frame = Nov 3, night Nov 3 to Nov 4):
- Pressing next sets Nov 4 00:00. The top bar changes to "Nov 4", but the frame is still Nov 3 and the night is the same Nov 3 to 4 night. The press changes nothing visible apart from the label.
- Pressing previous from Nov 3 22:00 sets Nov 2 00:00, which is the Nov 1 to 2 night. The Nov 2 to 3 night is skipped.
- Picker row "Today" selects the night that ended this morning, not tonight.
- Picker row "Today" and Forecast row "Today" (`forecast_screen.dart:193` calls `updateDate(night)` with a **22:00** sample) therefore select different nights.

**Fix:** Keep the observer's time of day when stepping. For an explicit date choice, anchor on the evening of that date, which is what the Forecast rows do.
```dart
// scaffold_with_nav_bar.dart
void step(int days) {
  final DateTime next = DateTime(selectedDate.year, selectedDate.month,
      selectedDate.day + days, selectedDate.hour, selectedDate.minute);
  ...
}
// picker onSelect:
ref.read(astrContextProvider.notifier).updateDate(
    DateTime(picked.year, picked.month, picked.day, kForecastNightHour));
```
Consider moving the "date plus night hour" rule into `AstrContextNotifier.updateDate` or a named helper so all three callers share it.

## Warnings

### WR-01: `updateDate` cancels in-flight place-name resolution and pending persistence

**File:** `lib/features/context/presentation/providers/astr_context_provider.dart:237` (consumers at `:306` and `:321`)

**Issue:**
`updateDate` publishes with `generation: ++_generation`. `_resolveName` (`:306`) and the queued `_persist` closure (`:321`) both bail out when `generation != _generation`. The generation is meant to change only on a new **place**. A date change leaves the place unchanged, yet it silently discards:
- the pending reverse-geocode result, so the sheet shows `null` or "Selected location" for the rest of the session;
- a queued last-location write, if it has not yet run.

The failure is easy to hit. Acquire a fix, then tap the next-day arrow within the geocode round-trip.

**Fix:** Do not bump the place generation for a date-only change. Either track a separate `_placeGeneration` used by `_resolveName` and `_persist`, or make `updateDate` keep `generation: selected.generation`.

### WR-02: The selectable date range and its copy contradict the weather retention window

**File:** `lib/app/router/scaffold_with_nav_bar.dart:27, 72-75, 80-98`; `lib/features/context/domain/entities/observer_timezone.dart:15-21`

**Issue:**
The shell offers plus or minus 10 days. The toast and picker subtitle claim "Cloud cover forecasts reach 10 days either side of today". `weatherWindow` retains only `[today - 2, today + 3)` local days, as the `weather_provider.dart:95` comment states. Every night from 3 to 10 days out is reachable. Each one yields the "Weather unavailable for this place/time" limit with no Retry. The copy is untrue, and most of the range is unusable for guidance.

**Fix:** Derive the picker bounds from `weatherSupportedWindowProvider` (or the same constants), and correct the copy. If wider navigation is wanted for astronomy-only facts, say so ("Weather covers 2 days either side").

### WR-03: Range check and "past/future night" toast use the phone's date, not the observer's

**File:** `lib/app/router/scaffold_with_nav_bar.dart:65, 81`; `lib/features/dashboard/presentation/home_screen.dart:33-45`

**Issue:**
`DateUtils.dateOnly(DateTime.now())` is the device-local date. `selectedDate` is a place-zone `TZDateTime`.
- The stepper's first and last allowed day are wrong by up to a day when the place's date differs from the phone's.
- `_handleDateChange` compares `selected != today` on mixed bases. In plain current-time mode, an observer at a place whose calendar date differs from the device's gets "Viewing a future night: ..." on first build. This is a spurious toast on every cold start.

**Fix:** Use `observerTime(observer.location, ref.read(observerClockProvider)())` for "today" in both places. Suppress the toast while `observer.isCurrentTime` is true.

### WR-04: GPS reminder controller can wedge permanently on an unexpected error

**File:** `lib/features/context/presentation/providers/gps_reminder_provider.dart:213-239`

**Issue:**
- `_servicesEnabled()` is guarded by `on Exception`. A thrown `Error` (for example `TypeError` or `StateError` from a platform channel) skips the handler. `_checking` stays `true`, `_idle` is permanently false, and `_evaluate` returns at the first guard forever. Reminders silently stop.
- `await presenter.present()` has no guard. If `present()` throws, `_presenting` stays `true` and the controller is wedged the same way.
- `_load` has the same `on Exception`-only shape (`:108`). `_ready` completes with an error and every `_evaluate` throws from `await _ready`. Those are unawaited futures, so the error is unhandled.

**Fix:**
```dart
try { enabled = await _servicesEnabled(); }
on Object { /* same unconfirmed branch */ }
...
AstrDialogResult result;
try { result = await presenter.present(); }
on Object { result = AstrDialogResult.dismissed; }
```
Reset `_checking` and `_presenting` in `finally` blocks. Catch `Object` in `_load`.

### WR-05: Reminder dialog is not deferred behind screens pushed inside the shell

**File:** `lib/features/context/presentation/widgets/gps_recovery_host.dart:51-60`

**Issue:**
`canPresent` relies on `ModalRoute.isCurrentOf(context)` for the shell's own route. Screens pushed into a branch navigator do not change that route's `isCurrent`. Examples are `/catalog/:objectId`, `/settings/locations`, and `/settings/locations/add`, which `LocationSheet.chooseLocation` pushes. The GPS-off dialog can therefore open on top of the Add Location form or Object detail. This contradicts the documented rule that "a screen above the shell defers the reminder".

**Fix:** Gate on the router location, or on whether any branch navigator can pop. For example, check `GoRouter.of(context).state.matchedLocation` against the shell's top-level routes. Alternatively expose "top-level shell page" through a provider that the host reads.

### WR-06: Object type pill shows "Galaxie"

**File:** `lib/features/catalog/presentation/screens/object_detail_screen.dart:103-104`

**Issue:**
The singular is derived by `displayName.substring(0, length - 1)`. That is correct for "Planets" and "Stars". It yields "Galaxie" for `CelestialType.galaxy` ("Galaxies"). Andromeda Galaxy's detail screen shows a misspelled pill.

**Fix:** Add a `singularName` getter to `CelestialType` with explicit strings. Do not derive plurals by truncation.

### WR-07: A disabled "Retry" is still drawn when Retry is deliberately not offered

**File:** `lib/core/design/astr_widgets.dart:153` (called from `lib/features/dashboard/presentation/widgets/conditions_card.dart:59-62`); web counterpart `website/src/components/app/app-widgets.tsx:28`

**Issue:**
`conditions_card.dart` passes `onCloudRetry: null` for unsupported coverage and explicitly comments "no futile Retry". `AstrCloudBar` always builds `_AstrCloudRetry(onPressed: onRetry)`. With a null callback the "Retry" word is still rendered, only dimmed to `Mag.m2`. It reads as an offered action. The web version renders a disabled button.

**Fix:** Render the retry control only when `onRetry != null`, in both Dart and TSX.

### WR-08: Sky verdict uses the wall clock instead of the observer clock

**File:** `lib/features/dashboard/presentation/providers/sky_verdict_provider.dart:152`

**Issue:**
`now: DateTime.now().toUtc()` bypasses `observerClockProvider`. Every other eligibility and window decision in the same provider uses the injected clock (`:96`, `:97`). Tests and previews that override the observer clock get a verdict computed against a different "now". `ref.read` of a non-reactive value also means the verdict never changes when the observer clock moves.

**Fix:** `now: ref.read(observerClockProvider)().toUtc()`.

### WR-09: Forecast nights start from the civil date, skipping the night in progress

**File:** `lib/features/forecast/presentation/providers/forecast_provider.dart:40`

**Issue:**
`forecastInputKeyProvider` uses `observerCivilDate`, while every other night-keyed provider (`sky verdict`, `highlights`, `object events`, `observing night`) uses `observingFrameDate`. Between local midnight and noon, the current night (frame = previous date) is not in the forecast. The first row, labelled "Today", is the **next** evening's 22:00 sample. At 01:00 the Forecast list does not include the night the user is standing under.

**Fix:** Use `observingFrameDate(observer)` for the key instant and `forecastNights`. Or label and document the civil-date choice if it is intentional.

### WR-10: Delete flow claims a reset that may have failed, and uses a different place-equality than the sheet

**File:** `lib/features/profile/presentation/widgets/location_options_sheet.dart:80-106`

**Issue:**
- After deleting the selected place, `refreshLocation(explicitCurrent)` never throws. If the fix fails, the shell is already showing the "Choose a location" recovery. The toast still says "<name> deleted. Reset to current location."
- `selected` is computed with exact `double ==`. `LocationSheet._same` uses a 0.0001 tolerance. A saved place the sheet marks selected can be treated as unselected here, leaving the observer pointed at a deleted place.
- After the awaits, `ref.read` runs without a `context.mounted` re-check. A `StateError` after dispose is swallowed by the blanket `catch (_)`, which shows "Failed to delete location" after the record was in fact deleted.

**Fix:**
- Check `ref.read(astrContextProvider).hasValue` after the refresh, and word the toast by outcome.
- Share the tolerance helper.
- Re-check `context.mounted` after each await, and narrow the catch.

### WR-11: Superseded location acquisitions still reach the platform concurrently

**File:** `lib/features/context/presentation/providers/astr_context_provider.dart:194-209`; `lib/core/services/device_location_service.dart:54-62`

**Issue:**
`refreshLocation` starts a new `_acquire` even when one is in flight. Only `resetToCurrentSelection` guards on `_acquiring`. The older call is ignored by generation but keeps running. If permission is still undecided, the second `requestPermission()` call can throw `PermissionRequestInProgressException` on Android. That exception falls into the generic `catch` and becomes `LocationFailure('Current location is unavailable.')`. The newest generation, which is the one honoured, then shows a generic failure while the superseded call's real answer is dropped. The window is narrow (undecided permission plus an overlapping explicit refresh) but the outcome is wrong.

**Fix:** Coalesce in `DeviceLocationService` by sharing the in-flight future. Alternatively, have the notifier await the pending attempt instead of starting a second platform call when `_acquiring` is true.

### WR-12: Web modal hook can steal focus back from the restored trigger (uncommitted)

**File:** `website/src/components/app/app-feedback.tsx:52-85` (uncommitted working-tree edit)

**Issue:**
When `open` goes false, the effect cleanup removes the old `close` listener, calls `dialog.close()` and `release()`, which restores focus to the trigger. `dialog.close()` queues the `close` event as a task. The new effect then registers a fresh `close` listener. That listener's `release` runs against the queued event with `previousFocus = null`. Its target is therefore `fallbackFocus` (the `AppDialog` GPS usage passes one), and focus jumps from the trigger to the fallback.

**Fix:** Ignore the stale event, for example `if (!dialog.open && previousFocus === null && !pending) return;`. Or mark the closing state in a ref and remove the listener inside the `close` handler after it fires once.

## Info

### IN-01: Absolute `package:astr/` imports inside `lib/`

**File:** `lib/features/splash/domain/services/smart_launch_controller.dart:1-4`; `lib/features/splash/presentation/providers/smart_launch_provider.dart:2-10`; `lib/features/splash/domain/entities/launch_result.dart:1-2`; `lib/features/dashboard/presentation/providers/sky_verdict_provider.dart:1`

**Issue:** CLAUDE.md requires relative imports inside `lib/`. These files use `package:astr/...`.

**Fix:** Convert to relative imports.

### IN-02: Dead and misleading code

**File:** `lib/features/catalog/presentation/providers/object_detail_notifier.dart:79`; `lib/features/dashboard/presentation/providers/weather_provider.dart:58`; `lib/features/catalog/data/repositories/catalog_repository_impl.dart:98, 106, 149-150`

**Issue:**
- `ObjectDetailNotifier._ref` is never read.
- `hourlyForecastProvider` has no consumer outside `WeatherNotifier.refresh`, which only invalidates it.
- The seed catalogue gives Mercury `ephemerisId: 1` (annotated `SE_MERCURY`) and Venus `2`. Swiss Ephemeris numbers are Mercury 2, Venus 3, and 1 is the Moon. Only presence is read today, so this is harmless but misleading.
- "// Major Stars" is duplicated.

**Fix:** Remove the unused members. Correct or drop the numeric ids and comments.

### IN-03: GoRouter diagnostics are always on

**File:** `lib/app/router/app_router.dart:43`

**Issue:** `debugLogDiagnostics: true` is unconditional. `debugPrint` is silenced in release, but go_router logs through `developer.log`. Route paths and `extra` (a `UserLocation` with coordinates) reach the platform log in release builds.

**Fix:** `debugLogDiagnostics: kDebugMode`.

### IN-04: Cold-start deep links are dropped through the splash redirect

**File:** `lib/app/router/app_router.dart:55-62`

**Issue:** A platform-supplied initial route is redirected to `/splash` until startup is usable, then to `/` (`isSplashRoute` returns `'/'`). The original target is lost.

**Fix:** Carry the original location in a `from` query parameter, or store it in the redirect notifier, and restore it once usable.

### IN-05: Website stylesheet and a11y nits (uncommitted)

**File:** `website/src/components/app/app-ui.css:311`; `website/src/components/app/app-feedback.tsx:22-28`; `website/src/components/app/app-foundations.tsx:83`

**Issue:**
- `@container (max-width: 38rem)` uses a literal `rem` length. AGENTS.md prime rule 2 forbids any rem number.
- `AppStatus` is `role="status"`, and it nests `AppSpinner` (`role="status"`) and the busy note (`role="status"`). This produces nested live regions.
- `AppReadout` sets `aria-labelledby` on a plain `div` with no role, which assistive technology ignores.

**Fix:** Use a container-width token. Make only the outer element a live region. Give the readout `role="group"`.

### IN-06: Small copy and duplication issues

**File:** `lib/features/context/presentation/widgets/location_sheet.dart:177-184, 148-154`; `lib/features/splash/domain/services/smart_launch_controller.dart:89`

**Issue:**
- `recordedLocationAge` renders "Recorded 1 days ago" and "1 hours ago".
- The saved-place row calls `updateLocation(...)` unawaited, so an `ArgumentError` from coordinate validation becomes an unhandled async error.
- The H3 resolution `8` is a magic number duplicated from `LightPollutionRepository._h3Resolution`.

**Fix:** Pluralise by count. Wrap the call in `unawaited(...).catchError` or handle the failure. Share one constant.

---

_Reviewed: 2026-11-03_
_Reviewer: Claude (gsd-code-reviewer)_
_Depth: standard_
