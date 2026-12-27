# Phase 19: Forecast and migrated-screen acceptance - Pattern Map

**Mapped:** 2026-12-28
**Files analyzed:** 30 (new or modified)
**Analogs found:** 27 / 30 (3 with no analog or partial analog, listed at the end)

All analog paths below were confirmed git-tracked. Design-system sources of truth are the `website/content/flutter/*.dart` files, which `lib/core/design/*.dart` mirror byte for byte. Edit the website copy first, then run `cd website && npm run sync && npm run check`. Page and React work follows `website/AGENTS.md`.

## File Classification

| New/Modified File | Role | Data Flow | Closest Analog | Match |
|---|---|---|---|---|
| `lib/features/context/domain/entities/observing_night_date.dart` (add `kObservingNightRangeDays`, `observingNightBounds`, clamp) | utility | transform | same file (`kObservingNightHour`, `observingFrameOf`) | exact |
| `lib/features/context/domain/entities/observer_timezone.dart` (`weatherWindow`) | utility | transform | same file, lines 12-21 | exact |
| `lib/app/router/scaffold_with_nav_bar.dart`, `lib/features/sky_map/sky_map_screen.dart` (read shared bounds) | component | request-response | their own current literal-bounds code (RESEARCH Code Examples) | exact |
| `lib/features/context/presentation/providers/astr_context_provider.dart` (clamp in `updateDate`, `updateLocation`, rollover) | provider | event-driven | same file `updateDate` at 248-266, `advanceClock` at 315-326 | exact |
| `lib/features/dashboard/data/datasources/open_meteo_weather_service.dart`, `open_meteo_air_quality_service.dart` (constants, `maxHours`) | service | request-response | themselves, lines 25 and 40-43 | exact |
| `lib/features/events/domain/*` (CelestialEvent, EventKind, ownership, common window) | model | transform | `lib/features/catalog/domain/services/catalogue_visibility.dart` | role-match |
| `lib/core/engine/ephemeris/solar_system_geometry.dart` (extract `_Geometry`) | utility | transform | `lib/features/astronomy/data/jpl_astro_engine.dart` lines 269-326 | exact (extraction) |
| `lib/features/events/data/jpl_event_source.dart` (scan and refine) | service | batch | `lib/features/astronomy/data/jpl_observing_ephemeris.dart` (`_refineMaximum`, horizon search) | role-match |
| `lib/features/events/data/meteor_shower_table.dart` and `assets/events/meteor_showers.*` | service (asset reader) | file-I/O | `lib/core/engine/ephemeris/bundled_kernel.dart` (shared asset loader) | partial |
| `lib/features/events/presentation/providers/*` (night-keyed events, evaluation) | provider | request-response | `lib/features/forecast/presentation/providers/forecast_provider.dart` and `lib/features/dashboard/presentation/providers/sky_verdict_provider.dart` | exact |
| Night-keyed sky inputs (generalise `_gatherNightInputs`) | provider | request-response | `sky_verdict_provider.dart` lines 365-395 | exact |
| `lib/core/design/astr_event.dart` (`AstrEventRow`, `AstrEventList`) + `website/content/components/event-row.mdx`, `event-list.mdx`, React in `website/src/components/app/` | component | request-response | `astr_list.dart` `AstrListRow` with `AstrRowVisibility` and `list-row.mdx` | exact |
| `AstrForecastDayRow` + `forecast-day-row.mdx` | component | request-response | `AstrListRow` (+ `hourly-forecast.mdx` for the page layout) | role-match |
| `astr_list.dart`: `titleMaxLines`, `AstrRowVisibility.tone` | component (option extension) | request-response | `subtitleMaxLines` option in the same file | exact |
| `astr_glass.dart`: `AstrGlassTile.decorative` | component (option extension) | request-response | `AstrGlassTile.onPressed` null-disabled path, lines 341-367 | exact |
| `lib/features/dashboard/presentation/pages/home_screen.dart` (swap `HighlightsFeed` for Events of today) | component | request-response | `highlights_feed.dart` (the file it replaces) | exact |
| `lib/features/forecast/presentation/forecast_screen.dart` (rewrite) | component | request-response | existing `forecast_screen.dart` shell (shared Retry, `updateDate`) | role-match |
| `scripts/ephemeris/generate_event_<type>_reference.py`, `validate_events_<type>.dart` | utility | batch | `generate_phase11_event_reference.py`, `validate_phase11_events.dart` | exact |
| `docs/data/events-*.json` fixtures | config | file-I/O | `docs/data/astronomy-phase-11-event-qualification.json` | exact |
| Tests under `test/features/events/**`, `test/core/design/astr_event_*_test.dart`, forecast, context | test | request-response | `test/features/forecast/presentation/forecast_screen_test.dart`, `test/core/design/astr_list_test.dart` | exact |
| Legacy deletions (see Shared Patterns) | n/a | n/a | RESEARCH Q6 caller table | n/a |

## Pattern Assignments

### `observing_night_date.dart` and `weatherWindow` (utility, transform)

**Analog:** the same files. Add the range constant beside `kObservingNightHour` (line 15) and use civil-date arithmetic like `observingFrameOf` (lines 34-35).

```dart
const int kObservingNightHour = 22;
DateTime observingFrameOf(DateTime local) =>
    DateTime.utc(local.year, local.month, local.hour < 12 ? local.day - 1 : local.day);
```

`weatherWindow` (`observer_timezone.dart:12-21`) is the one window function to widen (`local.day - 2` and `+ 3` become `- kObservingNightRangeDays` and `+ kObservingNightRangeDays + 1`). Keep the `tz.TZDateTime(local.location, ...)` calendar-boundary form so DST days survive. The three callers (`scaffold_with_nav_bar.dart:31,101-122`, `sky_map_screen.dart:1069-1070`) become one `observingNightBounds(placeToday)` call. Request constants follow RESEARCH Q1: weather `past_days: 11`, `forecast_days: 12`, air quality `past_days: 11`, `forecast_days: 5`, `maxHours` about 400.

### Night-keyed sky inputs and event providers (provider, request-response)

**Analog:** `lib/features/dashboard/presentation/providers/night_window_provider.dart` and `sky_verdict_provider.dart`.

Key shape, to copy with `instant` set to the requested frame date (`night_window_provider.dart`, from the RESEARCH excerpt):
```dart
ObserverInputKey siteNightKey(AstrContext observer, AstronomyObserverSite site, {required String model}) =>
    ObserverInputKey.fromAstronomySite(site, model: model,
        effectiveHeight: const JplOperationCoverage().effectiveHeight(site),
        instant: observingFrameDate(observer), identity: site.timeZoneId);
```

Gather pattern (`sky_verdict_provider.dart:370-395`): `_gatherNightInputs(ref, nightKey:, site:, weatherRequired:)` reads `nightPlotResultProvider`, returns `pending` when `night.key != nightKey`, handles `NightInterval`, polar day (`ObservingNight` none) and `AstronomyOutcome` failures via `astronomyFailureOf(...)`. Generalise by passing the night as a parameter and keep Home on the same path (add the Forecast-equals-Home test).

Keyed list and settle pattern (`forecast_provider.dart:36-75, 187-189`):
```dart
final Provider<ObserverInputKey?> forecastInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  return ObserverInputKey.fromContext(observer, model: 'forecast-nights-v1', instant: observingFrameDate(observer));
});
// DST-safe civil offsets:
observingNightInstant(DateTime.utc(frame.year, frame.month, frame.day + d))
// public state:
settledForKey(ref.watch(forecastResultProvider), ref.watch(forecastInputKeyProvider))
```

Error handling: `CurrentInput<T>.pending(key)` / `.ready(...)` / `.failed(key, error, availability:)`; weather eligibility through `WeatherGuidanceEligibility.evaluate` (see `forecastWeatherAt`, `forecast_provider.dart:~58-80`). Events map `AstronomyDateUnsupported` to the existing `Date not supported` words, never to Retry.

### `lib/features/events/domain` and visibility evaluation (model, transform)

**Analog:** `lib/features/catalog/domain/services/catalogue_visibility.dart` (`CatalogueVisibilityClassification.classify`, lines 429-600; `tooCloudy` branch 750-756; statuses 116-131; tiers 135) and `catalogue_visibility_provider.dart` (`CatalogueVisibilityTag.tone` at 940-950, `_tierWords` 1108-1114, `projectCatalogueVisibility` 1119-1328). Pure, immutable value types with no Flutter imports. Reuse via composite min-altitude geometry; clip outside the scorer to leave the Python and TS ports alone (RESEARCH Q3, option 2). Scheduler for per-item work: copy `CatalogueVisibilityScheduler` (max four in flight, LRU).

```dart
AstrTone? get tone => quiet ? null : switch (label) {
  'Excellent' => AstrTone.auroraGreen, 'Good' => AstrTone.deepSpace,
  'Fair' => AstrTone.sodiumAirglow, 'Poor' || 'Very poor' => AstrTone.oxygenAirglow,
  'Too cloudy' || 'Not visible' || 'Ended' => AstrTone.spaceGrey, _ => null };
```

### `solar_system_geometry.dart` and `jpl_event_source.dart` (utility/service, transform/batch)

**Analog:** `lib/features/astronomy/data/jpl_astro_engine.dart:309-326` (`_Geometry`: `geocentricAu`, `heliocentricAu`, `phaseDegrees`, `eclipticLongitude`, `eclipticLatitude`, `ttDays`). Promote to public and keep `getMoonPhaseInfo` (209-243) byte-identical (guard with `jpl_astro_engine_test.dart`). For scan and refine copy the golden-section pattern `_refineMaximum` at `jpl_observing_ephemeris.dart:~530` (private, so write a small shared helper rather than exposing it). Declare coverage in code from `JplOperationCoverage.rotationEndUtc` and `LeapSeconds.verifiedUntil`. NOTE: the owner chose to extend the ephemeris coverage in this phase (context from the coordinator), so the extension scripts follow the Earth-orientation generators (`generate_earth_orientation_reference.py`, `validate_earth_orientation.dart`) and update both constants plus `docs/data` ledgers.

### `meteor_showers` table loader (service, file-I/O)

**Analog (partial):** `lib/core/engine/ephemeris/bundled_kernel.dart:30-40` (`BundledKernel.shared()` loads an asset via `rootBundle` once, with pinned SHA-256). Copy the load-once and integrity-check shape; add inline provenance fields (source, licence, retrieved date). The owner rejected the IMO table (no licence) and asked for another source, so a rights-cleared source is a plan input; store each shower's peak as solar longitude and convert per year with the Sun's apparent longitude. Validate the file on load (schema, finite coordinates, date ranges).

### `AstrEventRow`, `AstrEventList`, `AstrForecastDayRow` (component, request-response)

**Analog:** `website/content/flutter/astr_list.dart` `AstrListRow` and `AstrRowVisibility` (mirrored at `lib/core/design/astr_list.dart:120-160, 300-330`) and `website/content/components/list-row.mdx`.

Visibility slot to compose (the event row's tag plus window):
```dart
class AstrRowVisibility {
  const AstrRowVisibility(this.label, {this.window, this.note, this.quiet = false, this.spoken});
  String get heard => spoken ?? <String>[label, if (window != null) window!, if (note != null) note!].join(', ');
}
```
Leading mark: `SizedBox.square(dimension: AstrSize.mark, child: leading)` (astr_list.dart:~307); the round glyph is a medium `AstrGlassTile(round: true, decorative: true)`. Trailing map button: `AstrGlassTile` with `onPressed` in the row's trailing wrap (capped at `AstrLayout.major`); put interactive trailing controls only on a static row (list-row.mdx rule). Row end uses `Row(spacing: AstrSpace.f13, ...)`, text `AstrText.heading`, all lengths from `AstrSpace`/`AstrSize`/`AstrRadius`.

Website-first pipeline (follow `website/AGENTS.md`, "Adding or changing a component", eight steps): roles in `website/src/components/app/app-ui.css`; React in `website/src/components/app/` (model on `AppListRow`, `RowVisibilityTag` in `app-foundations.tsx`); Flutter in `website/content/flutter/astr_*.dart`; MDX page modelled on `list-row.mdx` (meta, `DocSection` preview/variants/implementation/api/tokens/timing, `DartExcerpt` and `ReactExcerpt` and `CssExcerpt`); playground in `playground.tsx`; register in `src/mdx-components.tsx`, `src/app/components/<name>/page.tsx`, `src/lib/docs-nav.ts`, `scripts/check-docs.mjs`; manifest entry; `npm run sync`.

Option extensions: `titleMaxLines` mirrors `subtitleMaxLines` (replace the hard-coded `maxLines: disclosure ? null : 1` at astr_list.dart:323); `AstrRowVisibility.tone` takes `CatalogueVisibilityTag.tone`'s `AstrTone?` (slot draws `AstrPill(slot.label, quiet:, info:)` today, astr_list.dart:~423); `AstrGlassTile.decorative` removes the disabled look when `onPressed` is null (astr_glass.dart:341-367).

Toast: call `showAstrToast(context, message)` (`astr_feedback.dart:120`), no new component.

### Home swap and Forecast screen (component, request-response)

**Analog:** `lib/features/dashboard/presentation/widgets/highlights_feed.dart` (watches a keyed `CurrentInput`, reads `astrContextProvider`, converts instants with `observerTime`, "Computes nothing and hides no failure: pending is loading, a failure is unavailable with its reason, only a computed answer is empty or no night") and the current `lib/features/forecast/presentation/forecast_screen.dart` (shared Retry, row tap `astrContextProvider.notifier.updateDate(night)` then `context.go('/')` at lines 212-213). Map navigation: `Uri(path: '/sky-map', queryParameters: <String, String>{'find': object.name}).toString()` guarded by `skyMapHolds(object)` (`object_detail_screen.dart:432-436`; `sky_search.dart:60-69`). Never hard-code which event objects the map holds.

### Fixture generators (utility, batch)

**Analog:** `scripts/ephemeris/generate_phase11_event_reference.py` (argparse, pinned `require_pinned`, `LIMITS` dict with predeclared tolerances, `spec(...)` matrix, JSON output with archive sha256) and `scripts/ephemeris/validate_phase11_events.dart` (loads the reference JSON, `SpkType2`, `Json` typedef, kernel byte count and SHA constant). Output ledger shape: `docs/data/astronomy-phase-11-event-qualification.json`. Independent sources per RESEARCH Q2 (USNO phases and seasons, NASA eclipse contacts, SPICE `gf*` on the same kernel). `spiceypy` is not installed; use the offline wheel procedure after the human-verify checkpoint.

### Tests

**Analog:** `test/features/forecast/presentation/forecast_screen_test.dart` (ProviderScope overrides with fakes such as `FakeWeatherRepository`; first-frame-pending tests at 235, 278, 502) and `test/core/design/astr_list_test.dart`, `astr_feedback_test.dart` (toast tests at 689-729) for components. Fixtures prefixed `t`, subject named `sut`. Before deleting `tonight_highlights_provider_test.dart`, relocate its `Observer` fixture (imported by `fixed_sky_observing_test.dart:39`, `jpl_observing_ephemeris_test.dart:38`, `object_input_state_test.dart:47`).

## Shared Patterns

### Keyed, race-safe state
**Source:** `lib/core/providers/observer_input_provider.dart` (`ObserverInputKey`, `CurrentInput`, `settledForKey`).
**Apply to:** every new provider (night-keyed inputs, events, Forecast rows). A new place or night is pending in the same frame; a superseded key's late reply is rejected. Add place-change and date-change tests for each.

### Coverage and missing-value disclosure
**Source:** `WeatherGuidanceEligibility.evaluate` (per hour), `HomeSkyHero.stateLabel/causeLabel/limitLabel`. Unavailable values are `--:--` plus one short info pill (quiet `AstrRowVisibility`). Weather to +10, aerosol `--:--` beyond about +4 (owner decision), never extrapolate cloud.

### Token guard
**Apply to:** all new and touched screen files.
`rg -n "\bColors\.|Color\(0x|#[0-9a-fA-F]{3,8}\b|fontSize:|fontWeight:|\bAppColors|AppSpacing|AppTypography|EdgeInsets\.(all|symmetric|only)\(\s*[0-9]|SizedBox\((width|height):\s*[0-9]" <files> --glob '!*.g.dart' --glob '!*.freezed.dart'` (the `\b` avoids false hits on `AstrColors.`).

### Legacy deletion (D-07)
Delete in the plan that migrates the last caller: Home plan removes `highlights_logic.dart`, `tonight_highlights_provider.dart`, `tonight_highlights.dart`, `highlights_feed.dart`; Forecast plan removes `forecast_logic.dart`, `qualitative_condition_service.dart`, `condition_quality.dart`, `condition_result.dart`, `condition_quality_provider.dart`, `bortle_mpsas_converter.dart`. Each: `rg` shows zero callers, update `website/content/source/manifest.json` and `graphs.mdx:267` SourceExcerpt, run `node website/scripts/sync-source.mjs`, update `docs/runtime-contracts.md` and related docs in the same plan.

### Commit and format rules
Do not `dart format` `object_list_item.dart`, `object_detail_notifier.dart`, `catalogue_search_provider.dart`; format only new files. App and website edits are separate commits; never stage `.planning` or root `CLAUDE.md`. After design-system edits: `cd website && npm run sync && npm run check`.

## No Analog Found

| File | Role | Data Flow | Reason |
|---|---|---|---|
| Event root-finding (`jpl_event_source.dart`: phases, conjunctions, oppositions, eclipses) | service | batch | No root-finding or eclipse geometry exists; only the golden-section and horizon-search patterns are reusable. Use RESEARCH Q2 algorithms. |
| Meteor-shower table asset and provenance | asset | file-I/O | No bundled provenance-carrying data table other than the kernel; source and licence still open (owner rejected IMO). |
| Ephemeris coverage extension beyond 2027-02-27 | config | batch | Only the Earth-orientation generator and validator are close analogs (`generate_earth_orientation_reference.py`, `validate_earth_orientation.dart`); read them before planning, since this phase's extension has no prior run. |

## Metadata

**Analog search scope:** `lib/core/design`, `lib/features/{forecast,dashboard,context,catalog,astronomy,sky_map}`, `lib/app/router`, `scripts/ephemeris`, `test/core/design`, `test/features/forecast`, `website/content/components`, `website/content/flutter`, `docs/data`.
**Pattern extraction date:** 2026-12-28
