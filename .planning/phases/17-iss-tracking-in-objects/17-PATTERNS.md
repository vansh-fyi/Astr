# Phase 17 — ISS tracking in Objects pattern map

**Mapped:** 2026-12-20

**Source:** Phase 17 CONTEXT, RESEARCH and approved UI-SPEC. Implementation paths below are candidates for planning. Existing source paths were inspected in their active tree.

## File Classification

| Existing or candidate file | Role and data flow | Closest analog | Match |
|---|---|---|---|
| `lib/features/catalog/presentation/screens/catalog_screen.dart`, `lib/features/catalog/presentation/providers/catalog_notifier.dart`, `lib/app/router/app_router.dart` | Route, view and controller, selection and navigation | Existing catalogue category load and details push | Exact route, new local lookup interaction |
| `lib/features/catalog/data/repositories/catalog_repository_impl.dart`, `lib/features/catalog/presentation/providers/catalog_lookup_provider.dart` | Repository/provider, identity lookup | Existing detail envelopes and separate exact-name directory | Same role, different source authority |
| `lib/features/catalog/presentation/screens/object_detail_screen.dart`, `lib/features/catalog/presentation/providers/object_detail_notifier.dart`, `lib/features/catalog/presentation/providers/catalogue_recents_provider.dart` | View, state controller and store, route lifecycle | Existing detail/Recents path and ownership guard | Exact |
| `lib/features/catalog/presentation/providers/catalogue_observing_provider.dart`, `lib/features/catalog/data/repositories/orbit_solution_repository.dart` | Dependency assembly and retained orbit lookup | Existing NORAD orbit and owned-slot wiring | Exact |
| `lib/features/catalog/data/repositories/celestrak_orbit_client.dart` | Provider client, serialized request-response and policy I/O | Existing durable stop, cadence, failure parsing and recovery | Exact |
| `lib/features/dashboard/data/datasources/open_meteo_weather_service.dart`, `lib/features/dashboard/presentation/providers/weather_provider.dart`, `lib/core/providers/astronomy_observer_site_provider.dart` | Parsing, keyed selection, site derivation | Existing weather parsing and same-key output | Exact input, new qualification step |
| `lib/features/catalog/data/services/satellite_observing.dart`, `lib/core/engine/ephemeris/sgp4_propagator.dart` | Service and engine, deterministic trajectory transformation | Phase 16 geometric look and pass evaluator | Exact geometry, new illumination classification |
| Candidate ISS qualification script under `scripts/ephemeris/` | Validation tool, offline batch/file I/O | `scripts/ephemeris/generate_satellite_reference.py` | Same role and data flow |
| `website/src/components/app/app-foundations.tsx`, `website/content/flutter/astr_list.dart`, `lib/core/design/astr_list.dart`, `website/content/components/list-row.mdx`, `website/content/components/readout.mdx` | Shared component sources, mirrors and previews | Existing list row and readout grid | Exact visual primitives, possible disclosure variant |
| `website/content/planets-sky.mdx`, `website/scripts/sync-source.mjs` | Science docs and source excerpt synchronization | Existing satellite observing excerpt | Exact |

## Pattern Assignments

### Identity, detail route and Recents

- `catalog_screen.dart:23–55` renders the category selector and category-derived list. Its open action is `context.push('/catalog/${state.objects[i].id}')`. There is no text search in this screen today. Preserve the existing route, and connect ISS-only alias resolution from the Objects entry point rather than delivering it solely as a lookup in an inactive boundary or broadening Phase 18 search.
- `catalog_repository_impl.dart:359–410` separates the static category list from typed detail results. The latter validates `object.id != id || object.name.trim().isEmpty`, differentiates missing coverage, confirmed absence and corruption, and keeps source provenance. Normalize aliases upstream of that identity equality or expressly validate against the canonical ID. Do not weaken mismatched source rejection.
- `catalog_lookup_provider.dart:37` provides a named exact-search example for a separate directory. This is a reference for canonical identity lookup and does not itself populate the visible Objects route. In `app_router.dart:130`, keep the current catalogue branch and existing detail child.
- `object_detail_screen.dart:119–144` takes a visit claim via `recorder.begin(widget.objectId)`, observes first object resolution and calls `unawaited(recorder.settle(intent, object))`; disposing an unresolved visit cancels it. `catalogue_recents_provider.dart:205–224,257–262` tries `canonicalIdFor(object.id) ?? canonicalIdFor(intent.routeKey)` then follows redirects. Alias searches and position ticks must not add visits. Use the existing owning key for orbit storage and eviction.
- Reuse `test/features/catalog/data/repositories/catalog_repository_impl_test.dart`, `test/features/catalog/presentation/screens/object_detail_screen_test.dart` and `test/features/catalog/data/owned_cache/catalogue_recents_test.dart` for route, envelope and ownership assertions. Include aliases before and after reopening, plus late-commit rejection for a retired ownership token.

### Orbit lookup, durable refusals and refresh

- `catalogue_observing_provider.dart:76–101` creates `CatalogueDeviceObserving` over `IdentityNoteLookup`, `CatalogueObservingImpl`, the satellite service and `OrbitSolutionRepository`. The current detail route watches `objectDetailNotifierProvider` and uses its legacy detail presentation. Connect the approved ISS detail projection deliberately. Reusing this provider without a route consumer cannot satisfy ISS-02/03.
- `orbit_solution_repository.dart:269–306,319–355` captures an ownership ticket before fetch, checks `inputsCurrent` when retaining and can reopen a matching held orbit with refresh failure metadata. `_fetch` at lines 428–435 deduplicates by target. Keep `fetchedAt` for refresh policy and element epoch for measured science. Keep issued orbit results attached to the request's site, identity and solution generation through publication.
- `celestrak_orbit_client.dart:82–122,330–383` has a persisted global stop record with status, dataset and UTC time. The client owns `currentStop` and investigated recovery at lines 450–479, stops requests before sending at lines 535–542, and records non-200 plus its in-memory fallback at lines 638–643. Extend the same durable policy boundary for any approved D-04 change. Do not infer permission for production silent retry from the presence of a timer. Preserve the existing stop while live recovery remains unresolved.
- `test/features/catalog/data/repositories/orbit_provider_client_test.dart:37–58,155,447–523` defines an injected clock, fake transport and in-memory policy store plus overlap, stop, restart and non-followed redirect cases. Reuse the test doubles. `test/features/catalog/data/services/catalogue_orbit_integration_test.dart` exercises retained-solution wiring.

### Observer inputs, time and weather

- `open_meteo_weather_service.dart:59–72` validates elevation and keeps unknown as `null`. `weather_provider.dart:235–259` reads `forecast.payload?.grid.elevationM` from retained forecast input. `observer_elevation.dart:5–13` states the value is a mean-sea-level terrain estimate. Keep this value's present meaning and semantics when deriving separately qualified ISS site height.
- `astronomy_observer_site_provider.dart:7–27` models coordinate-specific `VerifiedEllipsoidalHeight?` and reconstructs the shared observer site from coordinates, site time zone and verified value. Its production verified height provider currently returns null. Scope the qualified ISS path and preserve old/external record handling. Follow the existing selected context and injectable `observerClockProvider` in `astr_context_provider.dart:21`. A position tick in current-time mode does not change a manually selected instant or itself require another orbit fetch.
- `weather_provider.dart:313–350,361–398` builds an input key, wraps async results with it and publishes via `settledForKey(result, key)` (`lib/core/providers/observer_input_provider.dart:190`). Apply the same ownership principle to position and pass results. Keep same-key eligible data during refresh. Weather used for pass annotation follows its own keyed coverage. Missing weather does not remove a geometric or likely visible pass.

### Geometry and independent evidence

- `satellite_observing.dart:44–67,91–126` provides `position` and `geometricPasses` over a common preparation path. The production `qualifiedElementAge` map is empty. `_prepare` at lines 175–218 checks solution source, model, age at both endpoints and observer rules. `_passes` at lines 286–354 returns immutable geometric results with clipped limits. Preserve typed refusal separately from an empty successful list, and reuse that geometry for a distinct visibility classification.
- `scripts/ephemeris/generate_satellite_reference.py:32–63,102–185,299–317` provides the independent UTC/frame and pass comparator pattern. `pinned(path, sha256)` rejects unavailable or changed source bytes. Public fixture output and local-only data under `data/reference-cache/` are distinct. The ISS-specific OEM parser, time/frame normalization, source uncertainty gate and matched captures need their own tests. No Phase 16 class limit follows from this ISS-only evidence.

### Website-first presentation

- `app-foundations.tsx:88–132` and `website/content/flutter/astr_list.dart:141,427,607` supply row/readout/grid primitives. The current React row takes visual/press callbacks and selected state. Document any disclosure state or content-slot API through the shared component before app integration. Keep focus, semantics, clipped values and one reason pill in the approved spec, with no independent ISS visual token scale.
- `website/content/components/list-row.mdx:10–11` and `readout.mdx:10–11` read source excerpts for React and Flutter. `planets-sky.mdx:280` already references `SatelliteObserving`. Follow the website integration/source manifest and mirror procedure in `website/AGENTS.md`. Keep app and website commit paths separate and exercise real screenshots and the prescribed six website checks at execution.

## No Analog Found

| Candidate | Role and data flow | Gap |
|---|---|---|
| NASA TOPO ISS OEM and matched age measurement | Offline validation script, batch input | Existing reference harness supplies process and frame analogues. There is no ISS OEM qualification or provenance parser. |
| Site-qualified EGM2008-to-WGS84 observer conversion | Scientific input, per-site transform | The current path has weather-derived height and a typed verified-height slot but does not implement the datum conversion or a site-specific error bound. |
| ISS viewing interval and Earth shadow classification | Observing service, deterministic interval search | Existing code implements geometric passes and solar ephemeris, leaving the intersection and illumination model to Phase 17. |

## Shared Patterns

- Only canonical NORAD identity proceeds to orbit requests, cache ownership and the Objects route. Alias text remains local identity input.
- Provenance and error states remain typed. Scientific freshness, fetch cadence and the global policy stop are separate.
- The observer site, selected time mode, and qualified orbit inputs own computed presentation. Unrelated Home calculations retain their documented height semantics.
- This was source inspection for planning. Flutter tests, builds, website checks and screenshots were not run.
