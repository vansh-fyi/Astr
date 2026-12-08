# Phase 10: Current baseline and runtime consistency — Pattern Map

**Mapped:** 2026-10-31  
**Scope:** Current CONTEXT.md D-01–D-23, RESEARCH.md and approved UI-SPEC.md. This maps reuse, not completed implementation. No source changes or behavior checks were performed.

## File Classification

Related files are grouped where they share the same pattern assignment. Proposed new paths below are suggestions for the planner, not existing APIs.

| New/modified files | Role | Data flow | Closest pattern | Match |
|---|---|---|---|---|
| `lib/features/context/presentation/providers/astr_context_provider.dart`; `lib/my_app.dart` | provider/controller | event-driven | P1 generation/clock ownership | exact/role |
| `lib/core/services/device_location_service.dart`; `lib/core/services/i_location_service.dart`; `lib/core/error/failure.dart` | service/model | request-response | P1 typed result and generation guard | role |
| Proposed `lib/features/context/domain/logic/location_recovery_policy.dart`; owning provider beside shared observer | utility/provider | event-driven | P1 clock injection; P4 owned persistence | partial; reminder policy is new |
| Proposed `lib/features/context/data/location_reminder_store.dart` | store | file-I/O | P4 narrow store interface | role |
| `lib/features/splash/domain/services/smart_launch_controller.dart`; `lib/features/splash/presentation/providers/smart_launch_provider.dart` | controller/provider | request-response | P1 shared acquisition, typed outcomes | role |
| `lib/features/splash/presentation/providers/initialization_provider.dart`; `lib/app/router/app_router.dart`; `lib/main.dart` | provider/route/bootstrap | event-driven | P1 cancellation/ownership, explicit finite stages | partial; readiness state is new |
| `lib/features/splash/presentation/splash_screen.dart` | component | transform | P3 documented shared feedback | role; must replace loop gate |
| `lib/core/providers/observer_selection_provider.dart`; proposed shared current-input projection beside it | provider/utility | transform | P2 pending dependent values | exact |
| `lib/features/dashboard/presentation/providers/weather_provider.dart`; `lib/features/dashboard/presentation/providers/sky_verdict_provider.dart` | provider | request-response/transform | P2 envelope projection | role |
| `lib/features/dashboard/data/repositories/cached_weather_repository.dart` | repository | file-I/O/request-response | P2 envelope preservation | role |
| `lib/features/forecast/presentation/providers/forecast_provider.dart`; `lib/features/forecast/data/repositories/forecast_repository.dart` | provider/repository | request-response/transform | P2 truthful availability | role; keep Phase 19 model deferred |
| `lib/features/catalog/data/repositories/catalog_repository_impl.dart`; `lib/features/catalog/presentation/providers/object_detail_notifier.dart`; `lib/features/catalog/presentation/providers/rise_set_provider.dart` | repository/provider | request-response | P1 obsolete-result guard; P2 envelope | role; full event semantics remain Phase 11 |
| `lib/features/dashboard/presentation/home_screen.dart`; `lib/features/dashboard/presentation/widgets/conditions_card.dart`; `lib/features/dashboard/presentation/widgets/home_sky_hero.dart`; affected Forecast/object consumers found during implementation | component | transform | P2 identity gate before P3 rendering | role |
| `website/content/flutter/astr_feedback.dart`; byte-identical `lib/core/design/astr_feedback.dart` | component | event-driven | P3 shared modal/status/toast | exact |
| `website/content/flutter/astr_widgets.dart`; byte-identical `lib/core/design/astr_widgets.dart` | component | transform | P3 shared data state/spinner | exact |
| `website/src/components/app/app-widgets.tsx`; `website/src/components/app/app-feedback.tsx`; `website/src/components/app/app-foundations.tsx`; `website/src/components/app/app-ui.css` | component/style | transform/event-driven | P3 existing App components | exact; preserve untracked authored files |
| `website/content/components/dialog.mdx`; `toast.mdx`; `spinner.mdx`; `status.mdx`; `screen.mdx`; `sky-state.mdx`; affected existing card/readout pages | documentation | transform | P3 source-backed component pipeline | role |
| `website/src/components/app/playground.tsx`; existing `component-playgrounds.tsx`; affected `website/src/app/components/*/page.tsx`; `website/src/mdx-components.tsx`; `website/src/lib/docs-nav.ts`; `website/content/components.mdx` | component/route/config | transform | P3 reuse registrations; add only if needed | role |
| `website/content/source/manifest.json`; generated affected copies under `website/content/source/`; existing `website/scripts/check-docs.mjs` registration lists only | config/generated data | batch | P3 canonical source sync | exact; do not weaken checker |
| `docs/runtime-contracts.md`; `docs/session-handoff.md`; `docs/next-steps.md`; affected science/API pages | documentation | transform | Reconciliation ledger, preserve historical evidence | no implementation analog required |
| `test/features/context/astr_context_test.dart`; `test/core/providers/observer_selection_provider_test.dart`; `test/core/services/device_location_service_test.dart` | test | event-driven | P5 controlled completions/overrides | exact |
| `test/features/splash/presentation/splash_screen_test.dart`; `test/features/splash/domain/services/smart_launch_controller_test.dart`; proposed readiness/router/reminder tests | test | event-driven | P5 provider fakes and controllable clocks | role; new boundary cases required |
| `test/features/dashboard/presentation/providers/weather_provider_test.dart`; `sky_verdict_provider_test.dart` in same directory; `test/features/dashboard/data/repositories/cached_weather_repository_test.dart`; `test/features/catalog/presentation/providers/object_detail_notifier_test.dart`; proposed Forecast race tests | test | request-response | P5 completer race fixtures | role |
| `test/core/design/astr_feedback_test.dart`; `test/core/design/astr_widgets_test.dart`; proposed cross-surface first-frame tests | test | event-driven/transform | P5 overrides plus shared component harness | role |

## Pattern Assignments

### P1 — Shared observer owns generations, clock and publication

**Tracked analog:** `lib/features/context/presentation/providers/astr_context_provider.dart`.

Imports at lines 1–16 separate package dependencies from relative internal services/entities. Follow existing `flutter_riverpod` provider ownership rather than creating a separate screen-level location source.

Clock and persistence injection, lines 20–23:

```dart
final Provider<DateTime Function()> observerClockProvider =
    Provider<DateTime Function()>((Ref ref) => DateTime.now);
final Provider<LastLocationStore> lastLocationStoreProvider =
    Provider<LastLocationStore>((Ref ref) => StoredLastLocation(GetStorage()));
```

Request publication guard, lines 82–88:

```dart
Future<void> _acquire() async {
  final int generation = ++_generation;
  _acquiring = true;
  final ILocationService service = ref.read(locationServiceProvider);
  try {
    final Either<Failure, GeoLocation> result = await service.getCurrentLocation();
    if (_disposed || generation != _generation) return;
```

Reuse in object/recovery asynchronous operations: capture ownership before starting; recheck after each awaited operation before changing visible state. `ref.onDispose` at lines 63–67 invalidates ownership and cancels the clock timer. Lines 167–179 repeat the guard for reverse-geocoded names. Validation at lines 133–138 rejects nonfinite/out-of-range coordinates. Existing failures publish `AsyncValue.error`; this is a pattern for typed outcomes, not authorization to keep collapsing distinct causes into generic `LocationFailure`.

**Do not copy:** the 30-second threshold at line 200, broad failure collapsing, or relying only on acquisition flags for picker/permission interruption exemptions. D-01 requires five minutes and explicit classification. Automatic reacquisition must remain distinguishable from an explicit current-location attempt for D-06.

### P2 — Preserve envelopes and withhold reloading dependencies

**Tracked analogs:** `lib/core/data/data_envelope.dart` and `lib/core/providers/observer_selection_provider.dart`.

Envelope projection, `data_envelope.dart` lines 96–102:

```dart
DataEnvelope<R> map<R>(R Function(T payload) convert) => DataEnvelope<R>(
      availability: availability,
      payload: payload == null ? null : convert(payload as T),
      provenance: provenance,
      reason: reason,
      message: message,
    );
```

Use for Home/Forecast/object adapters so payload conversion does not erase availability/reason/provenance. Reuse the existing enums, not a replacement repository vocabulary. `hasPayload` alone does not certify scientific usability. `copyWith` at lines 104–109 uses `??`, so it cannot clear an old error/reason by passing null; a recovered result must be reconstructed or given explicit clear semantics.

Independent pending dependency, `observer_selection_provider.dart` lines 17–27:

```dart
final AstrContext context = await ref.watch(astrContextProvider.future);
final ObservingNight night = await ref.watch(nightWindowProvider.future);
final AsyncValue<DataEnvelope<ObserverElevation>> elevation = ref.watch(observerElevationProvider);
return ObserverSelection(
  context: context,
  night: night,
  elevation: elevation.isLoading
      ? null
      : elevation.hasError
          ? const DataEnvelope<ObserverElevation>.failed(FailureReason.providerUnavailable)
          : elevation.valueOrNull,
);
```

This establishes current-place elevation withholding. Extend the principle to full scientific input identity; do not copy a blanket `isLoading => discard` rule into same-input quiet refresh. Independent identity-only facts and astronomy can render without weather. Refresh age and scientific validity remain separate policies.

### P3 — Shared token-based feedback and source-backed web counterparts

**Tracked analog:** `website/content/flutter/astr_feedback.dart`; **tracked web analog:** `website/src/components/app/app-widgets.tsx`. These are authored sources; `lib/core/design/` is their required app mirror, not an alternative editing origin.

Shared local action, Flutter lines 49–56:

```dart
if (actionLabel != null && onAction != null)
  AstrHitTarget(
      onPressed: onAction,
      child: AstrGlassButton(
          label: actionLabel!,
          variant: AstrButtonVariant.glass,
          compact: true,
          onPressed: onAction)),
```

Token composition, Flutter lines 379–390:

```dart
Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
    child: Material(
        type: MaterialType.transparency,
        child: _AstrFeedbackGlass(
            radius: BorderRadius.circular(AstrRadius.f21),
            child: Padding(
                padding: const EdgeInsets.all(AstrSpace.f21),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AstrSpace.f13,
```

Refine this shared component to the UI contract; never reproduce its chrome in GPS recovery. Existing heading role and fixed row need the prescribed hierarchy and large-text/narrow layout changes. Current bool helper conflates cancel/dismissal; preserve separate explicit Ignore versus dismissed outcomes before wiring persistent suppression.

Web imports, `app-widgets.tsx` lines 1–4:

```tsx
import type { ReactNode } from "react";
import "./app-ui.css";
import { AppButton, AppIconTile, type GlyphName } from "./app-icons";
import { AppSpinner, AppPill, AppRatingBars } from "./app-foundations";
```

`AppCloudBar` lines 25–31 separates loading/error from numeric rendering. Extend shared state variants to skeletons without a fake numeric value. Existing `AppDataState` lines 52–55 and stale-note behavior require reconciliation with D-10; do not copy routine stale labels into quiet refresh.

**Pipeline assignment for every visual task:** update component roles/page and actual React source/playground; then canonical `website/content/flutter/astr_*.dart`; mirror byte-for-byte into `lib/core/design/`; then integrate consumers. Update manifest before quoting new app sources and run `node scripts/sync-source.mjs` from `website`. Never hand-edit generated source copies. New public components require all page/route/sidebar/overview/MDX/check registrations; existing variants usually avoid a new public component.

### P4 — Narrow injectable persistence, not global metadata resets

**Tracked analog:** `lib/features/context/data/last_location_store.dart` lines 11–18:

```dart
abstract interface class LastLocationStore {
  LastLocation? read();
  Future<void> write(LastLocation value);
}

class StoredLastLocation implements LastLocationStore {
  StoredLastLocation(this.storage);
  final GetStorage storage;
```

Lines 21–41 validate coordinates and retain original recorded time; lines 45–51 write one owned versioned key. Use the interface/injected-store structure for durable reminder preference with validated serialized fields and explicit persistence-failure behavior. Do not overwrite last-location metadata or broad caches. There is no existing exact ten-minute foreground GPS reminder controller; it needs a bounded clock/state design with one outstanding reminder, modal deferral and generation-safe condition rechecks.

### P5 — Controlled completions expose races before settled state

**Tracked test analog:** `test/core/providers/observer_selection_provider_test.dart` lines 53–61:

```dart
container = ProviderContainer(overrides: <Override>[
  astrContextProvider.overrideWith(() => notifier),
  nightWindowProvider.overrideWith((Ref ref) async => tNight),
  observerElevationProvider.overrideWith((Ref ref) async {
    final AstrContext context = await ref.watch(astrContextProvider.future);
    return (lookups[context.location] ??= Completer<DataEnvelope<ObserverElevation>>()).future;
  }),
]);
addTearDown(container.dispose);
```

Changed-input assertion, same file lines 93–99:

```dart
notifier.select(contextB);
final ObserverSelection switched = await settle();
expect(switched.location, tB);
expect(switched.elevation, isNull);

lookups[tB]!.complete(elevation(216));
expect((await settle()).elevation!.payload!.metres, 216);
```

`test/features/context/astr_context_test.dart` lines 73–82 similarly completes a late GPS fix after selecting B and verifies B remains selected. Extend to out-of-order A/B/date results, immediate first-frame placeholders, same-key quiet refresh and recovered-error clearing. Use injected clock/store for reminder and five-minute boundaries rather than wall-clock waits. Widget tests must inspect the first frame after selection before settling dependent futures. Add explicit behavior tests for prompt-time exclusion; checking a timeout constant/comment is insufficient.

## Shared Patterns and Constraints

- No authentication integration is introduced. Relevant guards are observer/request ownership and foreground/modal eligibility; preserve user location metadata and avoid coordinates in diagnostic evidence.
- Existing source is evidence of structure only. Context and UI contract override its old 30-second reset, bool-dialog, refresh notices, manufactured values and animation-driven readiness.
- Keep initialization state finite and tied to real work. No exact production readiness-stage controller exists to copy; retain shared observer acquisition and existing ToS/onboarding route responsibilities.
- Every task names its docs, actual React/Flutter examples, canonical/app/source mirrors and evidence. A final reconciliation ledger cannot defer documentation obligations from earlier slices.
- Tests/analysis/site builds/screenshots listed in research remain **not run**. Plans must provide a failure signal immediately after each automated command and create new fixtures before referencing them.
- Keep app/website commits separate, preserve dirty work, never stage `.planning` or root `CLAUDE.md`, do not switch branches.

## No Exact Analog Found

| Proposed responsibility | Reason |
|---|---|
| Durable GPS suppression plus foreground reminder controller | Existing location store and notifier provide ingredients; no current controller implements Ignore/restart/ten-minute/coalescing behavior |
| Real startup stage/readiness recovery | Existing initialization boolean and Lottie completion are the defects, not a reusable readiness model |
| Shared complete input-identity presentation projection | Existing observer elevation provider demonstrates withholding, but not the full same-key refresh versus changed-key policy |
| Scientific weather usability cutoff | Existing refresh interval is maintenance policy, not a validated scientific expiry; planner must not invent a numeric threshold |

## Metadata

**Search scope:** current `lib/`, `test/`, `website/content/`, `website/src/components/app/`, approved phase artifacts. Stopped after five strong pattern families. Every source analog above was verified with `git ls-files`; current untracked feedback/foundation React/page files are modification targets, not falsely described as tracked analogs. `.github/agents/gsd-pattern-mapper.md` was absent; installed `.agents/agents/gsd-pattern-mapper.md` supplied role instructions. No package installation, source modification, staging, commit, tests, builds or screenshots.
