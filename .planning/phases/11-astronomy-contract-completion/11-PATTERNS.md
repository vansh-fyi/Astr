# Phase 11 · Astronomy contract pattern map

**Mapped** 2026-12-02  
**Scope** Twelve implementation surfaces with local analogs, including one numerical reference gap.

The active JPL code supplies integration patterns. The behavior comes from the Phase 11 context and UI spec, `docs/next-steps.md` §11, `docs/runtime-contracts.md`, `website/AGENTS.md`, and `docs/session-handoff.md`.

## File classification

| Target file or surface | Role | Data flow | Closest tracked analog | Match |
| --- | --- | --- | --- | --- |
| `lib/features/astronomy/domain/services/i_observing_ephemeris.dart` and typed result definitions | Service contract and model | Request-response | `lib/features/astronomy/domain/entities/observing_night.dart`, `lib/core/engine/ephemeris/horizon_events.dart` | Role and flow |
| `lib/core/engine/ephemeris/horizon_events.dart` and associated tests | Numerical utility | Transform | `lib/features/astronomy/domain/logic/observing_night_logic.dart` | Role and flow |
| `lib/features/astronomy/data/jpl_observing_ephemeris.dart`, `lib/features/astronomy/data/jpl_astro_engine.dart` | Native adapters | Request-response | `lib/core/engine/ephemeris/topocentric.dart`, `lib/core/engine/ephemeris/leap_seconds.dart` | Flow |
| Effective astronomy site and observer preparation | Model and provider | Transform, event-driven | `lib/features/context/domain/entities/observer_elevation.dart`, `lib/core/providers/observer_selection_provider.dart` | Role and flow |
| `lib/features/dashboard/presentation/providers/home_facts_provider.dart` and affected night/sky consumers | Provider | Event-driven | `lib/features/catalog/presentation/providers/visibility_graph_notifier.dart` | Role and flow |
| `lib/features/catalog/presentation/providers/rise_set_provider.dart` and `lib/features/catalog/presentation/providers/visibility_graph_notifier.dart` | Provider | Event-driven | `lib/features/catalog/presentation/providers/visibility_graph_notifier.dart` | Role and flow |
| `lib/features/catalog/data/services/visibility_service_impl.dart` | Service | Request-response | `lib/features/forecast/data/repositories/forecast_repository.dart` | Flow |
| `lib/features/forecast/data/repositories/forecast_repository.dart` and affected Forecast callers | Repository | Batch | `lib/features/forecast/data/repositories/forecast_repository.dart` | Role and flow |
| `scripts/ephemeris/generate_topocentric_reference.py`, `scripts/ephemeris/generate_event_reference.py` and offline fixtures | Numerical generator, fixture | Batch, file I/O | `scripts/ephemeris/generate_topocentric_reference.py` | Role and flow, independent event topology gap |
| Adapter and caller regression tests | Test | Request-response, event-driven | `test/core/engine/ephemeris/horizon_events_test.dart`, `test/features/astronomy/domain/logic/observing_night_logic_test.dart`, `test/features/catalog/presentation/providers/object_input_state_test.dart` | Role and flow |
| Shared Flutter and React event/status/graph components and affected screen consumers | Component | Transform, event-driven | `website/content/flutter/astr_feedback.dart`, `website/src/components/app/app-feedback.tsx`, `website/src/components/app/app-widgets.tsx` | Role and flow |
| Affected component pages, science/runtime documentation and source excerpts | Documentation, sync | File I/O | `website/content/components/status.mdx`, `website/content/components/conditions-card.mdx`, `website/content/components/object-graph.mdx`, `website/scripts/sync-source.mjs` | Role and flow |

## Pattern assignments

### Typed outcomes and observer-local interval construction

`lib/features/astronomy/domain/entities/observing_night.dart:8–23,26–59` models a real bounded night and an explicit no-night result through one sealed type. Its frame starts and ends at calendar anchors in the observer’s own zone.

```dart
static (DateTime, DateTime) frame(tz.Location location, DateTime civilDate) => (
      tz.TZDateTime(location, civilDate.year, civilDate.month, civilDate.day, 12),
      tz.TZDateTime(location, civilDate.year, civilDate.month, civilDate.day + 1, 12),
    );
```

Use that local-calendar pattern for date-based event windows with midnight anchors and half-open event membership. An operation must qualify the full window it needs. Reuse the standard threshold functions and ordered event model in `lib/core/engine/ephemeris/horizon_events.dart:7–30,42–71`. Design separate outcomes for a calculation failure and date coverage. Treat the existing sampling loop as a current implementation under test. Its equal coarse signs cannot certify a near-grazing interval.

### One site and time gate at both active adapters

- `lib/core/engine/ephemeris/leap_seconds.dart:12–16,48–64` exposes `({UtcTaiOffset offset, bool verified})`. Both adapter paths presently discard `verified`. Check the value before success and cover the secondary TT conversion in `lib/features/astronomy/data/jpl_astro_engine.dart:121–145`.
- `lib/core/engine/ephemeris/topocentric.dart:9–27,73–130` already receives an ellipsoid site, UTC, a UTC/TAI offset and UT1 offset separately. Keep WGS84 fallback provenance distinct from mean-sea-level measurements from `lib/features/context/domain/entities/observer_elevation.dart:5–22`.
- `lib/core/providers/observer_selection_provider.dart:12–28` awaits the night provider. Resolve the effective site upstream of night calculation. Use the effective site for the topocentric dependency key. Leave geocentric Moon illumination independent of it.
- Retain target IDs from `lib/features/astronomy/data/jpl_observing_ephemeris.dart:41–53`. Preserve the asset and digest assertion in `test/core/engine/ephemeris/bundled_kernel_test.dart:1–35`.

### Keyed availability and partial facts

`lib/features/catalog/presentation/providers/visibility_graph_notifier.dart:44–89` snapshots its key and observer before awaiting. Its typed result distinguishes a supported no-night result from unsupported object coverage and calculation errors. The screen reads a projection through the same key.

```dart
settledForKey(
  ref.watch(visibilityGraphResultProvider(objectId)),
  ref.watch(visibilityGraphInputKeyProvider(objectId)),
)
```

Use the pattern for date and observer changes and add effective site to the keys that consume it. Preserve supported data beside unsupported or failed siblings. `lib/features/forecast/data/repositories/forecast_repository.dart:24–60` offers a concrete batch analog.

```dart
final List<CurrentInput<double>> moons =
    await Future.wait(<Future<CurrentInput<double>>>[for (final DateTime night in nights) _moonAt(key, night)]);
```

Each Forecast row carries its Moon, weather and rating inputs separately. Move the appropriate coverage reason through that boundary while preserving the selected dates and unaffected facts. Apply the same independence to Home’s Sun and Moon events and graph curves and markers. The `on Object` fallback in current callers remains a safety net. Handle known typed outcomes before it.

### Pinned external reference and offline regression

`scripts/ephemeris/generate_topocentric_reference.py:35–55,66–95` hashes source inputs, builds the observer position and calls CSPICE with the specified frame and correction modes. It emits source hashes and versions with results.

```python
result = {'sources': {k: {'sha256': PINNED[k], 'url': URLS[k]} for k in PINNED},
          'reference': {'spiceypy': spice.__version__, 'toolkit': spice.tkvrsn('TOOLKIT'),
```

Reuse this fixture provenance format for expanded target/date/site coverage, followed by the existing Dart validation and offline test patterns. The current event fixture generator’s coarse scan shares the same topology limitation as the current app. Use the independent extrema and bracketing approach from the research for grazing qualification. Test position tolerances separately from missing or extra roots. Use the real native adapters for at least one path through each supported operation and keep the offline kernel guard.

### Shared component semantics and executable documentation examples

`website/content/flutter/astr_feedback.dart:45–60` already delegates pending, error mark and Retry to the shared system with the existing roles. In particular, the action is conditional on both a real label and handler and takes its busy state as an input.

```dart
if (actionLabel != null && onAction != null)
  AstrBusyAction(
    label: actionLabel!,
    busy: actionBusy,
    onPressed: onAction!,
  ),
```

Use the corresponding `AppStatus` in `website/src/components/app/app-feedback.tsx:22` and the existing event-cell entry points `website/src/components/app/app-widgets.tsx:258` and `website/content/flutter/astr_widgets.dart:837`. Preserve the existing `AppObjectGraph` entry in `website/src/components/app/app-object-graph.tsx:90` and plot/frame pattern in `website/src/components/app/app-graph-chrome.tsx` and `website/content/flutter/astr_graph.dart`. A valid curve retains its existing interactions when optional markers are missing.

`website/content/components/status.mdx:7–13` shows the required documentation arrangement.

```mdx
<DocSection id="variants" title="Variants"><Playground name="status" /></DocSection>
```

The next section provides React, Flutter and CSS excerpts from source. Apply that pattern to every changed state. Look up existing component attributes in the authoritative Astr sources before editing. Extend the documented shared variant where necessary, update website React and Flutter examples, mirror the canonical Flutter files into `lib/core/design/astr_widgets.dart`, `lib/core/design/astr_feedback.dart` or `lib/core/design/astr_graph.dart` as applicable, then wire screens. Use `website/scripts/sync-source.mjs` for excerpts. Update `website/content/planets-sky.mdx` and `docs/astronomy-replacement.md` and the runtime contract where the new engine behavior changes their claims.

## Shared implementation checks

- All consumer paths preserve the observing place’s date and time zone across async work. Old keys do not supply values for a new date, place or effective site.
- Reuse component-provided pending, empty, unavailable and error patterns. Keep a supported no-night result and a successful empty visibility curve distinct. Offer the shared busy Retry only on recoverable failures.
- Keep the canonical website role definitions and public documentation synchronized with both renderers. The app’s tracked copies are explicitly required to mirror the shared Flutter source byte for byte.
- Qualify production UTC, effective site and event-topology decisions against the pinned reference. Keep parity test evidence and independent scientific accuracy evidence distinct.

## No exact analog

| Proposed surface | Role | Data flow | Gap |
| --- | --- | --- | --- |
| Independent near-grazing event topology fixture generator | Test oracle | Batch, file I/O | Local generators establish provenance and positional reference patterns. Use the research’s separate numerical search to avoid copying the coarse event scan into the oracle. |
| Effective-site qualification contract shared by both adapters | Model and policy | Transform | The adjacent models already describe MSL and WGS84. This phase establishes their boundary and proof of fallback coverage. |
