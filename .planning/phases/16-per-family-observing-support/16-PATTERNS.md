# Phase 16 Per-family observing support

**Mapped** 2026-12-19  
**Scope** CAT-07 and the decisions in `16-CONTEXT.md`. New paths below are candidates. Source analogs are tracked repository paths.

## File Classification

| Planned file or edit | Role | Data flow | Closest analog |
| --- | --- | --- | --- |
| Candidate `lib/core/engine/ephemeris/fixed_sky_astrometry.dart` | Numerical utility | Transform | `lib/core/engine/ephemeris/topocentric.dart`, direct seam |
| `lib/features/astronomy/data/jpl_astro_engine.dart` and `lib/features/astronomy/data/jpl_observing_ephemeris.dart` | Engine adapters | Request-response | Existing qualified position, event and trajectory methods |
| `lib/features/catalog/presentation/providers/rise_set_provider.dart` and `lib/features/catalog/data/services/visibility_service_impl.dart` | Existing consumer wiring | Event-driven | Existing current-key day and qualified plot paths |
| `lib/features/catalog/domain/identity/capability.dart` and `lib/features/catalog/data/repositories/catalog_repository_impl.dart` | Model and compatibility adapter | Transform and lookup | Existing total capability maps, injectable seed-source repository |
| Candidate `lib/features/catalog/data/repositories/orbit_solution_repository.dart` and provider-specific client files | Live-input adapters | Request-response | `lib/features/dashboard/data/repositories/{air_quality_repository_impl,cached_air_quality_repository}.dart`, structural match only |
| `lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart` | Owned storage | File I/O | Its existing exact fetched orbit key and serialized replacement |
| Candidate small-body and satellite numerical utilities | Numerical utilities | Transform | `lib/core/engine/ephemeris/topocentric.dart` for separation at frame boundary. No existing conic or SGP4/SDP4 implementation |
| Candidate per-family numerical/reference tests and scripts | Scientific qualification | Batch and file I/O | `scripts/ephemeris/generate_star_reference.py`, `test/features/astronomy/data/jpl_observing_ephemeris_test.dart` |
| `docs/catalogue-spec.md`, `docs/astronomy-replacement.md`, `docs/session-handoff.md` | Science and run evidence | Documentation | Their Phase 11 acceptance and Phase 15 recorded evidence sections |
| Candidate per-family science pages and shared examples | React/Flutter examples and source mirrors | Interaction and build-time file I/O | `website/content/{planets-sky,catalogue-paths}.mdx`, `website/content/source/manifest.json` |

## Pattern Assignments

### Fixed sky and real callers

`lib/features/astronomy/data/jpl_observing_ephemeris.dart:115–156,180–221` imports the common ephemeris/frame layer and feature-domain outcome types. `fixedTrajectory` validates the coordinates, then joins `_trajectory`. `fixedDailyEvents` follows the same validation and joins `_dailyEvents`.

```dart
if (!_validDirection(ra, dec)) return _invalidInput<AstronomyTrajectory>();
return _trajectory(site, start, end, null, (TopocentricFrame frame) => frame.direction(ra, dec).$1);
```

`lib/features/astronomy/data/jpl_astro_engine.dart:125–156` independently calls `frame.direction(ra, dec)` in `getDeepSkyPositionForSite` via `_atQualifiedSite`. Even the apparent direction itself is currently a stationary GCRS direction with no space-motion/parallax step (`lib/core/engine/ephemeris/topocentric.dart:173–176`). Pass one fixed coordinate or astrometry input into a shared evaluator on every operation's actual time sample. Retain the read-only legacy wrappers when consumers need them. Tests that exercise only the engine method do not prove integration.

The object detail screen watches `objectEventsStateProvider(object)` around `lib/features/catalog/presentation/screens/object_detail_screen.dart:262`. `objectEventsResultProvider` captures the observer site/date and owner, dispatches to `fixedDailyEvents`, validates the returned site/interval/family, then discards stale ownership (`lib/features/catalog/presentation/providers/rise_set_provider.dart:139–177`). For the actual curve, `visibility_graph_notifier.dart:78` watches the qualified service and `lib/features/catalog/data/services/visibility_service_impl.dart:23–68` dispatches `calculateVisibility` to `fixedTrajectory`, validates site/window and translates typed failures. Preserve its equivalent of the following guard in the day pipeline.

```dart
if (!ownership.stillCurrent) return const CurrentInput<ObjectEvents>.pending(null);
```

Regression targets are `test/features/astronomy/data/jpl_astro_engine_test.dart`, `test/features/astronomy/data/jpl_observing_ephemeris_test.dart`, `test/features/catalog/data/services/visibility_service_impl_test.dart` and `test/features/catalog/presentation/screens/object_detail_screen_test.dart`. `getDeepSkyPositionForSite` is an astronomy engine seam, with no direct presentation caller found; verify the event and plot paths for D-11. Qualify the existing site logic in `lib/features/astronomy/data/jpl_operation_coverage.dart` for any reuse by orbit-based branches. General pass computation needs a cadence appropriate to the orbit and evidence for short passes. The existing fixed trajectory's 15-minute spacing is a display cadence.

### Capability and identities

`lib/features/catalog/domain/identity/capability.dart:58–141` defines `ValidityLimit`, supported and unsupported capability values, and requires every enum entry in each `ObjectCapabilities` map. Include a reason explicitly and keep lookup identity separate from operation outcomes. Adding an enum entry requires checking all producers and the existing installed reader, including backward compatibility. `lib/features/catalog/data/repositories/catalog_repository_impl.dart:24–64` defines `CatalogObjectSource` and the bundled seed implementation. Keep new identity evidence on the catalogue repository contract, and avoid putting new family rows into the old screen seed to prove computation. No artificial or non-Earth lunar object should run through `JplObservingEphemeris.naifId(CelestialBody)`. Check `test/features/catalog/domain/identity` and `test/features/astronomy/ephemeris_boundary_test.dart`.

### Bounded live clients and exact ownership

`lib/features/dashboard/data/repositories/air_quality_repository_impl.dart:11–28` is a source-adapter analog for transport injection and typed envelopes. The cached implementation's strong pattern is to share the same future per key and clear only that exact future, alongside fresh-response and policy gates (`lib/features/dashboard/data/repositories/cached_air_quality_repository.dart:294–321`).

```dart
final Future<DataEnvelope<AirQualityForecast>>? inFlight = _requests[id];
if (inFlight != null) return inFlight;
// Evaluate provider wait and freshness before allocating a request.
final Future<DataEnvelope<AirQualityForecast>> request = _fetch(location, id);
_requests[id] = request;
unawaited(request.whenComplete(() {
  if (identical(_requests[id], request)) _requests.remove(id);
}));
```

Use injected clock and fake HTTP checks as in `test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart`. Apply JPL and CelesTrak's separate obligations from the research, including JPL serialization across keys and CelesTrak non-200 stop. The weather/air quality retry timings and a user Retry bypass are not provider policy.

`lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart:345–355,409–463` uses `putFetched` and `readFetched` on one `_OwnerRecord`; the latter expects the exact key. Start offline reopening from the current owner's generation, validate source, schema and solution before reuse, and keep any slot metadata inside the same serialized record. The existing committer rechecks inputs inside `_store.runOwned` and serializes one value.

```dart
final RetainOutcome? outcome =
    await _store.runOwned<RetainOutcome>(ticket, () async {
  // Recheck inputsCurrent, derive owner record and replace its matching slot.
```

Reuse `CatalogueRecentsStore.payloadKeyFor` and the provider binding in `lib/features/catalog/presentation/providers/catalogue_recents_provider.dart:47`. Preserve the owner eviction and atomic swap tests in `test/features/catalog/data/owned_cache/catalogue_recents_test.dart` and add offline cold reopen, expired scientific solution and late superseded response assertions on the new path.

### Independent references and public examples

`scripts/ephemeris/generate_star_reference.py` writes the pinned `test/fixtures/ephemeris/star_reference.json`. Its current scope is static coordinates. The `stored fixed directions match independent standard-altitude rise and set` case and cutoff/whole-curve cases in `test/features/astronomy/data/jpl_observing_ephemeris_test.dart:488–628` demonstrate evidence through a qualified entry point. Retain these regressions and use a separate independent-reference file for time-varying fixed-sky results. Build conic and SGP4/SDP4 fixtures per the research since no numerical orbit analog exists.

`website/content/planets-sky.mdx:216–228` is a real-source excerpt and science-page analog. `website/content/catalogue-paths.mdx:380–384` has actual React and Flutter example symbols wired into the tabs. In `website/src/components/app/catalogue-status-example.tsx:153–212` and `website/content/flutter/catalogue_status_example.dart`, the existing examples exercise shared feedback components. Pair new observing science examples with tested calculation paths and public synthetic/approved inputs, and source actual code through `website/content/source/manifest.json` and `website/scripts/sync-source.mjs`. Preserve `test/features/catalog/presentation/catalogue_status_example_test.dart` as an example regression. The science view uses documented shared feedback and site components. No new product screen follows from the docs example.

## No Analog Found

| Planned capability | Direction |
| --- | --- |
| Near-parabolic, hyperbolic and perturbation-qualified propagation | Apply research's independently qualified numerical model and fail closed outside its window. The DE442s planetary engine supplies positions, not an orbit-element solver. |
| SGP4/SDP4 and TEME | Apply research's reference/rights checks and use a separately validated frame adapter. The existing ICRF/GCRS chain is not a TEME transform. |
| Short-arc satellite pass search and age-domain measurement | Use independent observer/pass and physical reference tooling. Existing daily horizon helpers are useful for typed event behavior but have a different sampling regime. |
