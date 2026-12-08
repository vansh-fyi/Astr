---
phase: 11-astronomy-contract-completion
reviewed: 2026-12-04T11:10:06Z
depth: standard
files_reviewed: 105
files_reviewed_list:
  - docs/astronomy-replacement.md
  - docs/data/astronomy-phase-11-event-qualification.json
  - docs/data/astronomy-phase-11-qualification.json
  - docs/runtime-contracts.md
  - docs/session-handoff.md
  - lib/core/design/astr_feedback.dart
  - lib/core/design/astr_graph.dart
  - lib/core/design/astr_widgets.dart
  - lib/core/engine/ephemeris/horizon_events.dart
  - lib/core/providers/astronomy_observer_site_provider.dart
  - lib/core/providers/observer_input_provider.dart
  - lib/features/astronomy/data/jpl_astro_engine.dart
  - lib/features/astronomy/data/jpl_observing_ephemeris.dart
  - lib/features/astronomy/data/jpl_operation_coverage.dart
  - lib/features/astronomy/domain/entities/astronomy_observer_site.dart
  - lib/features/astronomy/domain/entities/astronomy_outcome.dart
  - lib/features/astronomy/domain/entities/astronomy_state.dart
  - lib/features/astronomy/domain/entities/celestial_position.dart
  - lib/features/astronomy/domain/entities/moon_phase_info.dart
  - lib/features/astronomy/domain/logic/observing_night_logic.dart
  - lib/features/astronomy/domain/repositories/i_astro_engine.dart
  - lib/features/astronomy/domain/services/i_observing_ephemeris.dart
  - lib/features/astronomy/presentation/providers/astro_engine_provider.dart
  - lib/features/astronomy/presentation/providers/astronomy_provider.dart
  - lib/features/astronomy/presentation/providers/observing_ephemeris_provider.dart
  - lib/features/catalog/data/services/visibility_service_impl.dart
  - lib/features/catalog/domain/entities/visibility_graph_data.dart
  - lib/features/catalog/presentation/providers/rise_set_provider.dart
  - lib/features/catalog/presentation/providers/visibility_graph_notifier.dart
  - lib/features/catalog/presentation/screens/object_detail_screen.dart
  - lib/features/catalog/presentation/widgets/object_list_item.dart
  - lib/features/catalog/presentation/widgets/visibility_graph_painter.dart
  - lib/features/catalog/presentation/widgets/visibility_graph_widget.dart
  - lib/features/dashboard/presentation/providers/darkness_provider.dart
  - lib/features/dashboard/presentation/providers/home_facts_provider.dart
  - lib/features/dashboard/presentation/providers/night_window_provider.dart
  - lib/features/dashboard/presentation/providers/prime_view_provider.dart
  - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
  - lib/features/dashboard/presentation/providers/tonight_highlights_provider.dart
  - lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
  - lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart
  - lib/features/dashboard/presentation/widgets/conditions_card.dart
  - lib/features/dashboard/presentation/widgets/conditions_graph.dart
  - lib/features/dashboard/presentation/widgets/home_sky_hero.dart
  - lib/features/dashboard/presentation/widgets/moon_mini_card.dart
  - lib/features/forecast/data/repositories/forecast_repository.dart
  - lib/features/forecast/presentation/forecast_screen.dart
  - lib/features/forecast/presentation/providers/forecast_provider.dart
  - scripts/ephemeris/README.md
  - scripts/ephemeris/generate_phase11_event_reference.py
  - scripts/ephemeris/generate_phase11_topocentric_reference.py
  - scripts/ephemeris/validate_phase11_events.dart
  - scripts/ephemeris/validate_phase11_topocentric.dart
  - test/core/design/astr_graph_test.dart
  - test/core/design/astr_widgets_test.dart
  - test/core/engine/ephemeris/horizon_events_test.dart
  - test/features/astronomy/data/jpl_astro_engine_test.dart
  - test/features/astronomy/data/jpl_observing_ephemeris_test.dart
  - test/features/astronomy/domain/logic/observing_night_logic_test.dart
  - test/features/astronomy/ephemeris_boundary_test.dart
  - test/features/catalog/data/services/visibility_service_impl_test.mocks.dart
  - test/features/catalog/domain/services/visibility_service_test.mocks.dart
  - test/features/catalog/presentation/providers/object_input_state_test.dart
  - test/features/catalog/presentation/screens/object_detail_screen_test.dart
  - test/features/catalog/presentation/widgets/object_list_item_test.dart
  - test/features/catalog/visibility_fixtures.dart
  - test/features/dashboard/presentation/pages/home_screen_test.dart
  - test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart
  - test/features/dashboard/presentation/providers/tonight_highlights_provider_test.dart
  - test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart
  - test/features/dashboard/presentation/widgets/celestial_detail_sheet_test.dart
  - test/features/dashboard/presentation/widgets/conditions_card_test.dart
  - test/features/dashboard/presentation/widgets/conditions_graph_test.dart
  - test/features/dashboard/presentation/widgets/home_sky_hero_test.dart
  - test/features/dashboard/presentation/widgets/moon_mini_card_test.dart
  - test/features/forecast/data/forecast_envelope_test.dart
  - test/features/forecast/presentation/forecast_screen_test.dart
  - test/features/splash/presentation/initialization_provider_test.dart
  - test/navigation/navigation_test.dart
  - website/content/components/button.mdx
  - website/content/components/conditions-card.mdx
  - website/content/components/conditions-graph.mdx
  - website/content/components/graph-chrome.mdx
  - website/content/components/highlights.mdx
  - website/content/components/icon-tile.mdx
  - website/content/components/moon-card.mdx
  - website/content/components/object-graph.mdx
  - website/content/components/pill.mdx
  - website/content/components/readout.mdx
  - website/content/components/sky-hero.mdx
  - website/content/components/status.mdx
  - website/content/flutter/astr_feedback.dart
  - website/content/flutter/astr_graph.dart
  - website/content/flutter/astr_widgets.dart
  - website/content/graphs.mdx
  - website/content/planets-sky.mdx
  - website/src/components/app/app-feedback.tsx
  - website/src/components/app/app-foundations.tsx
  - website/src/components/app/app-graphs.tsx
  - website/src/components/app/app-icons.tsx
  - website/src/components/app/app-object-graph.tsx
  - website/src/components/app/app-ui.css
  - website/src/components/app/app-widgets.tsx
  - website/src/components/app/component-playgrounds.tsx
  - website/src/components/app/playground.tsx
findings:
  critical: 1
  warning: 6
  info: 6
  total: 13
status: issues_found
---

# Phase 11: Code Review Report

**Reviewed:** 2026-12-04T11:10:06Z
**Depth:** standard
**Files Reviewed:** 105
**Status:** issues_found

## Summary

The review covered all 48 Dart source and script files under `lib/` and `scripts/` in full. That includes the typed boundary (`JplObservingEphemeris`, `JplOperationCoverage`, `horizon_events.dart`, `JplAstroEngine`), every keyed Home, Objects and Forecast provider that consumes it, and the widgets that turn typed outcomes into cells and notes. The tests, website TSX/CSS and docs got a lighter pass, mainly to check them against the code.

The core numerical boundary is careful. The horizon search is bounded (`maxEvaluations = 4096` per search, three searches per operation, and `_peakAltitude`'s golden section ends at 1 s). Coverage windows fail closed. The kernel-retry memo clears only recoverable failures of the same attempt. Typed outcomes reach the UI without being collapsed into absences.

The main defect is in keying. Home's night is keyed by the noon-to-noon frame. It is computed by `observingNightAtSite`, which changes answer at sunrise. So between sunrise and local noon the same key can hold two different nights, depending on when the provider first ran. That night also disagrees with the top bar, Objects and Forecast, which are all frame-based.

The other findings:
- The Objects graph silently drops its optional Moon layers, which contradicts the documented contract.
- The daily altitude peak (shown as TRANSIT) is null for objects that culminate near the day's edges.
- The Moon-rise "unsettled" check ignores the day-level limitation.
- The darkness value goes stale within its hour key.
- The two engines memoise a malformed kernel differently.

## Critical Issues

### CR-01: Home night key (noon frame) does not determine the computed night (sunrise switch), so the same key can show an ended or a different night

**File:** `lib/features/dashboard/presentation/providers/night_window_provider.dart:63-77, 117-133` (with `lib/features/astronomy/data/jpl_observing_ephemeris.dart:303-322`, `lib/features/context/domain/entities/observing_night_date.dart` `observingFrameOf`)

**Issue:** `nightPlotInputKeyProvider` keys the night on `observingFrameDate(observer)`. That is the noon-to-noon frame, so from local midnight to 11:59 the key is frame D-1. `nightPlotResultProvider` does not compute that frame. It calls `observingNightAtSite(instant: observer.selectedDate)`, which returns last night only while `instant.isBefore(night.end)` (sunrise) and otherwise returns tonight (frame D). This is confirmed by `observing_night_logic_test.dart:67` ("morning after sunrise shows the coming night") and docs/runtime-contracts.md:358.

The result provider recomputes only when the key changes. Minute ticks keep the key (Equatable), so:
- **Running session across sunrise:** computed at 05:00, it shows night D-1. At 07:01, after sunrise, the key is unchanged, so Home keeps showing a night that has already ended until noon. The verdict, night facts, Prime View, highlights, Moon curve, Moon rises and `observerSelectionProvider` (through `nightWindowProvider`) all follow it.
- **Fresh launch at 07:01:** the same key K(D-1) now holds night D. One key holds two different scientific answers depending on compute time. This breaks the "same key, same answer" rule that `settledForKey` relies on.
- **Cross-screen disagreement:** between sunrise and noon, the top bar labels the night D-1 (`scaffold_with_nav_bar.dart:90`, `observingFrameDate`). The Objects visibility graph plots frame D-1 (`visibility_graph_notifier.dart:73-76`, `observingNightForSite(civilDate: key.instant)`). The Forecast's first row is D-1. Home can meanwhile show night D under the D-1 label.

**Fix:** make the computed night a pure function of the key. Either:
- Compute the frame that the key names, as Objects already does:
  ```dart
  // nightPlotResultProvider
  night = await ephemeris.observingNightForSite(civilDate: key.instant!, site: site);
  ```
  This matches the top bar, Forecast and Objects. If showing the coming night after sunrise is the product intent, move the frame/label rule (`observingFrameOf`) to the same sunrise-based rule everywhere.
- Or keep `observingNightAtSite` and put the boundary into the key. Add a "preceding night ended" component, and schedule `ref.invalidateSelf()` (or a key bump) at the returned `night.end` so the switch happens at sunrise without depending on when the provider ran.

Add a provider test that advances the observer clock across sunrise before noon and asserts that the settled night changes, or that it does not, consistently with the top bar.

## Warnings

### WR-01: Objects graph silently drops failed Moon/Sun layers; contract says the layer "keeps its own outcome"

**File:** `lib/features/catalog/data/services/visibility_service_impl.dart:77-99`, `lib/features/catalog/presentation/providers/visibility_graph_notifier.dart:189-206`, `lib/features/catalog/presentation/widgets/visibility_graph_widget.dart:143-150`

**Issue:** `moonCurve` maps every non-computed Moon trajectory to an empty list: unsupported date, height required, kernel failure (recoverable or not), provenance mismatch, and any sample whose phase lookup failed. The state provider then uses `valueOrNull ?? const []` for the curve and `valueOrNull` for each `_crossingsProvider` day, which discards errors entirely.

The consequences:
- The legend still shows MOON and nothing explains the missing layer.
- `VisibilityGraphData._optimalWindows` returns no windows because `moon.length != object.length`.
- No Retry is offered even for a recoverable kernel failure.

This contradicts docs/runtime-contracts.md ("An unsupported or failed Moon layer keeps its own outcome"). It also diverges from Home's graph, which names a missing curve or rise in its pill (`AtmosphericsSheet.graphNote`). An empty Moon layer looks the same as "no Moon interference".

**Fix:** return `AstronomyOutcome<List<GraphPoint>>` from `moonCurve`, and keep `AsyncValue`/outcome per event day in `withLayers`. In the widget, add the same single info pill as Home (for example "Moon altitude unavailable", or "Moonrise unavailable after midnight" for an uncertified day). Offer Retry only when `AstronomyFailure.recoverable` is true. Omit the MOON legend item when the layer is absent.

### WR-02: Daily altitude peak (shown as TRANSIT) is null whenever the day's maximum falls on an edge sample, so a complete day reads "Transit unavailable"

**File:** `lib/features/astronomy/data/jpl_observing_ephemeris.dart:270-283`; consumer `lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart:160-165`, `lib/features/catalog/presentation/providers/rise_set_provider.dart:56`

**Issue:** `_peakAltitude` returns null when `best == start` or `best + 10 min` is not before `end`. Fixed directions culminate every 23 h 56 m, so an object that culminates within about 5 minutes of local midnight has its maximum on the first or last grid sample. This also covers days with two culminations (for example 00:02 and 23:58).

On those days `peakAltitudeUtc` is null even though the day is complete. `ownTimes` then sets TRANSIT to `--:--`, and the note reads "Transit unavailable today", which describes a failure. It happens for every catalogue object on a few days per year, and it falls on the objects that are best placed at midnight. It is also not distinguished from a real calculation gap.

**Fix:** search for interior local maxima instead of the global grid maximum:

```dart
for (int i = 1; i < grid.length - 1; i++) {
  if (alt[i] >= alt[i - 1] && alt[i] >= alt[i + 1]) { /* refine in [t[i-1], t[i+1]] */ }
}
```

Return the highest refined interior maximum. If the only maxima are at the edges, return a typed "no culmination inside this day" rather than null, and word it as a confirmed answer, not "unavailable".

### WR-03: Moon-rise "unsettled" check ignores the day-level limitation, so an incomplete Moon day can hide an uncertified rise inside the night without a note

**File:** `lib/features/dashboard/presentation/providers/home_facts_provider.dart:367-372`

**Issue:** `settled(o)` is `o is AstronomyComputed && o.value.rise is! AstronomyEventIndeterminate`. `_QualifiedHorizonSearch.toDailyEvents` puts crossings into a slot whenever any certified crossing of that kind exists, even when `limitation != null` (incompleteCoverage or modelSensitivity elsewhere in the day). So a date whose only certified rise lies outside the night counts as settled, even though the day may hold another, uncertified rise inside the night. This is possible at the high latitudes where grazing happens.

The graph then shows no marker inside the night and no "Moonrise unavailable…" note. Read as a graph, that is a confirmed absence, which the contract forbids ("A date that … left the rise indeterminate … is listed in `unsettled`").

**Fix:**
```dart
bool settled(AstronomyOutcome<DailyAstronomyEvents> o) => switch (o) {
      AstronomyComputed<DailyAstronomyEvents>(:final DailyAstronomyEvents value) =>
        value.rise is! AstronomyEventIndeterminate &&
            (value.isComplete ||
                (value.rise is AstronomyEventCrossings &&
                    (value.rise as AstronomyEventCrossings).crossings.any((AstronomyCrossing c) => inside(c.utc)))),
      _ => false,
    };
```
That is: an incomplete day counts as settled only when it already contributed a certified rise inside the night.

### WR-04: Darkness keyed per UTC hour is computed once at whatever minute the hour first ran, so the Moon altitude is up to ~59 minutes stale (comment claims a quiet refresh)

**File:** `lib/features/dashboard/presentation/providers/darkness_provider.dart:34-49, 59-82`

**Issue:** The key is the selected UTC hour. `darknessResultProvider` watches only the key, `visibilityProvider` and `moonPhaseResultProvider`, and computes the Moon position at `observer.selectedDate` as read at that moment. Nothing recomputes it within the hour, but the doc comment says "Within the hour it is refreshed quietly".

Near moonrise or moonset the Moon's altitude changes by several degrees within the hour. The darkness value and its label (via `moonAltitude`) can stay on "Moon below horizon" for most of an hour after the Moon has risen, or the reverse. The result also depends on the minute of first computation, not on the key.

**Fix:** compute at a key-determined instant, for example the start or middle of the keyed hour (`key.instant!.add(const Duration(minutes: 30))`), so the value is a pure function of the key. Or narrow the key, for example to 10-minute buckets. Correct the comment either way.

### WR-05: `JplAstroEngine` re-reads a malformed kernel on every request, contradicting the documented memoisation policy

**File:** `lib/features/astronomy/data/jpl_astro_engine.dart:149, 178`; `lib/core/engine/ephemeris/bundled_kernel.dart:27-36`

**Issue:** `JplObservingEphemeris._ready` keeps a non-recoverable failure memoised (FormatException or UnsupportedError), matching docs/runtime-contracts.md ("A malformed or unsupported kernel … stays memoised and is not re-read for each request"). `JplAstroEngine` instead calls `_loadKernel()`, which is `BundledKernel.shared`, on every call, and `_loadShared` sets `_shared = null` on any error.

With a malformed asset, each position, moon-phase, highlight-magnitude and darkness call re-reads and re-parses the 32 MB asset. `VisibilityServiceImpl.moonCurve` makes one `getMoonPhaseInfo` call per sample (about 60 per graph). The two engines also disagree about the same kernel's state.

**Fix:** give `JplAstroEngine` the same memoised `_ready` as `JplObservingEphemeris`. Or move the policy into `BundledKernel.shared`: forget only recoverable failures, and keep the failed future for FormatException and UnsupportedError.

### WR-06: Objects graph "NOW" marker and current-position dot use the wall clock instead of the injected observer clock

**File:** `lib/features/catalog/presentation/widgets/visibility_graph_widget.dart:251` (also the 1-minute `Timer` at :54)

**Issue:** `currentTime: DateTime.now()` bypasses `observerClockProvider`, which every other Phase 11 consumer uses for "now". Examples are `skyVerdictResultProvider:102,184`, `observerIsToday` callers and the Forecast `_today`. Tests that inject a fixed clock cannot control or verify the marker. The marker can also disagree with the verdict's "now" state and with Home's graph.

**Fix:** `currentTime: ref.watch(observerClockProvider)()`. Then drop the widget's own timer or keep it only to trigger repaints.

## Info

### IN-01: Every topocentric operation stops on 2027-02-27, 85 days from now

**File:** `lib/features/astronomy/data/jpl_operation_coverage.dart:25`

**Issue:** This is documented as a product limit in session-handoff.md, astronomy-replacement.md:164 and runtime-contracts.md:383. It is still a hard expiry: from 2027-02-17 the ±10-day night stepper and the 7-night Forecast start returning "Date not supported" for future nights. No code path warns ahead of time.

**Fix:** track this as a release blocker with an owner and date, and consider a startup diagnostic once the rotation end is within the stepper range.

### IN-02: `CurrentInput.retryable` is true for any limit-less failure, including deterministic typed ones

**File:** `lib/core/providers/observer_input_provider.dart:176-177`

**Issue:** `failed(key, AstroDateUnsupportedFailure(...))` without `limits` reports `retryable == true`. Prime View (`notComputed`), darkness and night facts build failures this way. No current UI reads `.retryable` on those inputs, so this is latent, but the getter's doc comment ("only when it can help") is wrong for them.

**Fix:** derive retryability from the error when there are no limits (`canRetryCalculation(error)` / `astronomyLimitOf(error).retryable`).

### IN-03: `AstronomyEventIndeterminate.recoverable` is never set to true

**File:** `lib/features/astronomy/domain/entities/astronomy_outcome.dart:96-106`

**Issue:** The only constructors (jpl_observing_ephemeris.dart:526, 529) leave the default `false`. Nothing reads it. This is a dead field in the public outcome contract.

**Fix:** remove it, or document when a slot becomes recoverable (for example a kernel failure on part of the day).

### IN-04: Deep-sky positions return sentinel `magnitude: 0` and `distance: 0`

**File:** `lib/features/astronomy/data/jpl_astro_engine.dart:115-126`

**Issue:** `CelestialPosition.magnitude` and `distance` are non-nullable, so fixed directions report 0, which is a plausible bright magnitude. No current caller reads them, but any future highlight or ranking would treat the object as magnitude 0.

**Fix:** make the fields nullable for fixed directions, or carry the catalogue magnitude.

### IN-05: Event-ledger validator certifies crossings with a different rule than the runtime

**File:** `scripts/ephemeris/validate_phase11_events.dart:255-281`

**Issue:** `_separatedFromGrazing` uses an absolute secant `(at(a) - at(b)).abs() / width`. It has no direction check, no ±`_rootPrecision` widening, no required residual signs beyond ±allowance, no exclusion of overlapping unresolved spans, and no `wholeWindowSide` topology check. The runtime `_QualifiedHorizonSearch.search` (jpl_observing_ephemeris.dart:437-491) applies all of these. The published counts in the qualification ledger ("indeterminate windows", "0.52 s of 30 s") therefore describe a related but not identical classifier. The runtime test (`jpl_observing_ephemeris_test.dart:250`) covers only the `civilDay` and `grazingDay` named-target rows.

**Fix:** share one certification function between the validator and the runtime, or have the validator call the runtime `JplObservingEphemeris` on the fixture windows.

### IN-06: Darkness readout says "Moon position unavailable" for a phase failure or an unsupported date

**File:** `lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart:153-157`

**Issue:** Any darkness failure without limits is worded as a Moon position failure. That includes a missing geocentric phase (`darkness_provider.dart:75-77`), a date outside the supported range, and a verified-height requirement. Elsewhere the same sheet distinguishes "Not supported" and "Needs verified height".

**Fix:** map `darkness.error` with the same `AstroDateUnsupportedFailure` / `AstroVerifiedHeightRequiredFailure` switch used for the cells.

---

_Reviewed: 2026-12-04T11:10:06Z_
_Reviewer: Claude (gsd-code-reviewer)_
_Depth: standard_
