# Phase 10: Current baseline and runtime consistency — Research

**Researched:** 2026-10-31  
**Domain:** Flutter/Riverpod observer lifecycle, availability adapters, startup and shared component documentation  
**Confidence:** HIGH for opened repository evidence; official API citations are supporting evidence, not a new framework recommendation.

<user_constraints>
## User Constraints (from CONTEXT.md)

The following decisions, discretion and deferrals are copied verbatim from the approved context. They are owner requirements, not research assumptions.

### Returning to Astr and location recovery
- **D-01:** A genuine return after five minutes away resets shared manual place/date to current location and time. Shorter app switches preserve the manual selection. Permission prompts, in-app pickers and brief system interruptions remain exempt; do not classify every resumed event as a reset.
- **D-02:** If current location cannot be resolved, retain previous content only with its actual place/date clearly identified, while offering manual search and an explicitly labelled last-known location. Do not show that content as results for a newly resolved/current location. Preserve the agreed ten-second acquisition budget excluding OS permission-prompt time, immediate fallback on denial and generation-safe late-response handling.
- **D-03:** Distinguish location services switched off, permission denial and acquisition timeout. GPS-off guidance must accurately tell the user to turn on location services in settings; do not prescribe that fix for every acquisition failure. Manual location selection stays available.
- **D-04:** Use the shared larger dialog for GPS-off recovery, with **Ignore** and **Understood** actions. Review/refine the existing shared toast and dialog under the complete design-system rules, including working React/Flutter examples and documented interaction/accessibility states.
- **D-05:** **Understood** dismisses the dialog and permits another reminder after ten minutes while Astr is open, if GPS remains off. No background notifications or background reminder service. If a reminder becomes due while backgrounded, show one on return if still applicable; never stack missed reminders. Recheck whether the condition still exists before prompting.
- **D-06:** **Ignore** suppresses GPS-off reminders across app restarts until the user explicitly tries current location again. Ordinary automatic resume/acquisition must not silently cancel this choice.

### Changing place/date and loading
- **D-07:** Update the shared selected place/date immediately. Replace affected old values with loading placeholders immediately, so old results cannot appear to belong to the new selection. Retain content independent of the changed inputs.
- **D-08:** Reveal independently valid results progressively as they become ready; astronomy need not wait for weather. A result requiring missing inputs cannot be presented as complete or confidently inferred.
- **D-09:** Use subtle skeletons or low-opacity pulses in affected value regions, visibly signalling a pending new value. Supply a static loading equivalent under reduced motion and accessible loading semantics. Keep their treatment inside shared documented components.
- **D-10:** Routine refreshes for the same selection happen quietly in the background while existing values remain usable. Do not add routine **stale** badges, refresh notices or **Updating** labels. This final owner clarification supersedes the earlier recommendation to show freshness/Updating during every refresh. Preserve provenance internally; disclose age/context when it materially affects interpretation, particularly explicitly retained previous-location content. Quiet refresh never authorizes showing invalid data or another selection's values.
- **D-11:** Replace the current in-app loading Lottie with a simple normal blue spinner using the design system's existing palette/tokens. Reconcile the existing spinner component's current text-colour-only contract and examples with this owner-selected treatment; do not introduce an arbitrary hard-coded blue.

### Startup presentation and actual readiness
- **D-12:** Remove the startup Lottie. Use a simple design-system deep-space gradient backdrop, the Astr logo centred with **Astr** in the heading font (Satoshi), and a restrained fade. Logo and name fade in together, remain while initialization requires it, then transition into the usable app. No forced loop count or artificial display delay.
- **D-13:** Startup uses a simple rotating **star icon spinner**, with separate status text. This is the startup-specific loader; ordinary in-app loading uses the blue spinner. Honour reduced motion. A more elaborate custom branded icon animation is not required.
- **D-14:** Remove misleading startup copy such as **Connecting to NASA**. Show short truthful messages tied to work actually running, such as **Loading sky data** and **Finding your location** only during those steps. No decorative fake progress or provider connections that are not happening. Trace actual initialization/router work rather than treating an immediately set boolean or animation completion as proof of readiness.
- **D-15:** Optional weather/service failure must not trap users on startup or require acknowledgment of every failed service. Open usable parts of the app and explain limitations in affected sections. Reserve blocking startup feedback for failures that truly prevent initialization from continuing. Location acquisition remains bounded and offers the agreed fallback.

### Partial, missing and unavailable results
- **D-16:** Show available facts normally. Explain missing inputs briefly beside the affected guidance, without an overall partial-data banner or technical maintenance labels.
- **D-17:** When weather is too old or unavailable for reliable guidance, keep independent facts visible, withhold the affected verdict and show an inline explanation such as **Weather unavailable for this time**, with **Retry** when recovery is possible. Never manufacture clear sky, Zone 1, a moonless night or a confirmed catalogue miss.
- **D-18:** Recover automatically when appropriate under existing deduplication/backoff/eligibility contracts; also offer Retry. Reveal recovered results quietly, without a success popup or toast. Retry availability must reflect recoverability; unsupported coverage is not a transient outage.
- **D-19:** Unsupported weather coverage does not change the user's selected place/date or hide supported astronomy. Explain unavailable weather locally as **Weather unavailable for this place/time** and withhold guidance that depends on it.
- **D-20:** Retain the common envelope's distinctions and provenance at repository boundaries even where presentation abstracts them. Corrupt, missing, offline, stale, partial and confirmed-absence outcomes must not collapse into fabricated defaults. Scientific validity and usable cached payloads remain separate from routine refresh messaging.

### Carried-forward delivery rules
- **D-21:** Each step names and updates affected specs/component/API pages, working React/TypeScript and Flutter examples, app code, source mirrors and evidence together. Website page → shared Flutter source → byte-identical app mirror → screen remains binding. No deferred documentation cleanup and no replay of completed UI/JPL foundations.
- **D-22:** Preserve existing working-tree changes. Keep app and website commits separate; never stage root CLAUDE.md or .planning; commit_docs is false. Record actual tests, analysis, builds, website checks and visual evidence; unrun checks remain unrun. Historical checkpoint totals are not fresh results.
- **D-23:** During verify-work, apply in-scope design improvements directly with matching documentation/code and necessary change-specific checks in that session. No separate design fix-planning or re-verification loop. Physical-device release qualification remains Phase 20.

### Agent's Discretion
- Exact component composition, token choices within the existing blue/deep-space palette, fade/pulse timing, accessible labels and final concise copy follow the binding design rules and selected behavior. No new design system or arbitrary colours/scales.
- Choose implementation, state representation, controlled-clock tests and plan decomposition after inspecting current code. These technical choices were not delegated back to the owner.
- A settings deep-link or a third dialog action was not selected; the agreed actions are Ignore and Understood with accurate settings guidance. Do not silently replace these with a different action scheme.

### Deferred Ideas
- Accelerometer/other future sensor-setting prompts; no sensor feature added in this phase.
- More elaborate custom icon-based branded loader; the simple startup star spinner is in scope now.
- Existing roadmap deferrals stand: astronomy completion in Phase 11, catalogue/source/cache work in its owning phases, full Forecast nightly-model acceptance in Phase 19, physical-device release qualification in Phase 20, privacy/signing/submission in Phase 21. Twilight, map/AR, equipment and a full React PWA remain deferred.
</user_constraints>

## Project Constraints (from AGENTS.md)

[VERIFIED: AGENTS.md, opened this session] Preserve authority order: next-steps execution ordering → runtime contracts → website design system/pipeline → historical handoff. GSD is explicitly requested here. Do not reorder phases. App and website commits stay separate; never stage root CLAUDE.md or .planning. Report actual checks and explicitly unrun checks. The orchestrator owns the post-command ask-user feedback loop.

[VERIFIED: website/AGENTS.md, opened in inherited context; 10-UI-SPEC.md:13-25] The approved UI contract binds all implementation to the existing colour, Fibonacci/type, opacity, glass, interaction, accessibility and reduced-motion rules. Website page/working React precede canonical Flutter and byte-identical app copies, then screen adoption. Do not alter immutable stops, hashes or vectors to pass checks. Do not overwrite another person's server/build output. New public components require page/playground/source tabs/routes/navigation/overview/check registration. These are delivery constraints, not discretionary cleanup.

## Summary

[VERIFIED: lib/features/context/presentation/providers/astr_context_provider.dart:33-195; lib/core/providers/observer_selection_provider.dart:12-29] Existing shared context already owns generation checks, late-fix protection, last-known age and foreground clock progression. Preserve those foundations. The remaining work is explicit lifecycle/acquisition state, current-input presentation gates and failure propagation, rather than replacing the observer architecture.

[VERIFIED: lib/features/splash/presentation/splash_screen.dart:19-65; lib/features/splash/presentation/providers/initialization_provider.dart:21-40; lib/app/router/app_router.dart:32-88] Startup presently uses animation completion to start initialization, then marks initialization complete while real work is merely launched. Replace this complete control path, not just the picture. Existing weather and zone envelopes must reach their consumers intact; Forecast and object-detail adapters currently lose distinctions.

**Primary recommendation (research synthesis):** Lead with a production end-to-end changed-selection tracer, including documented shared placeholder states, one real Home consumer, matching input keys and race tests. Expand into lifecycle/fallback, GPS reminder policy, startup readiness, remaining adapters and baseline reconciliation with docs/mirrors/evidence in every slice.

## Architectural Responsibility Map

| Capability | Primary tier | Secondary tier | Rationale / evidence |
|---|---|---|---|
| Shared observer identity and lifecycle | Flutter state/domain | Platform adapter | Existing notifier owns generations; lifecycle signals arrive in MyApp. [VERIFIED: lib/my_app.dart:55-80; astr_context_provider.dart:82-158] |
| GPS cause and permission timing | Platform adapter | Domain acquisition state | Permission request precedes position timeout. Preserve this ordering. [VERIFIED: lib/core/services/device_location_service.dart:17-66] |
| Durable Ignore and next reminder | Domain controller + local storage | Root foreground presentation | Owner D-05/D-06 requires persistence and single foreground modal; proposed new controller, not a background service. |
| Data identity, availability and provenance | Repository/domain | Presentation adapter | Existing envelope separates payload and reason. [VERIFIED: lib/core/data/data_envelope.dart:70-110] |
| Startup stage/readiness | Startup orchestration | Router/shared view | Animation currently invokes initialize; router watches its boolean. [VERIFIED: splash_screen.dart:32-42; app_router.dart:34-47] |
| Tokens and state rendering | Canonical design system | React docs + Flutter consumers | Owner D-21; approved UI contract. |

## Standard Stack

Keep existing dependencies; **no package installation or upgrade is recommended**. These are declared repository constraints, not latest registry versions. [VERIFIED: pubspec.yaml, opened this session; website/package.json, opened this session]

| Existing declaration (verbatim) | Use |
|---|---|
| `flutter_riverpod: ^2.6.1`, `riverpod_annotation: ^2.6.1`, `riverpod_generator: ^2.6.4` | Provider composition and controlled overrides |
| `geolocator: ^14.0.2` | Platform location checks/acquisition |
| `get_storage: ^2.1.1`, `hive_ce: ^2.11.1` | Existing preference and weather/zone storage |
| `go_router: ^16.2.4` | Existing route ownership |
| `"next": "16.3.5"`, `"react": "19.2.8"`, `"typescript": "^5"` | Existing website documentation implementation |

Package legitimacy audit: not applicable; no new dependencies. Do not treat declared constraints as a fresh compatibility or latest-version audit.

## Architecture Patterns

```mermaid
flowchart TD
  A[Open, return, explicit place or date] --> B[Shared selection and acquisition controller]
  B --> C{Current input resolved?}
  C -->|No| D[Named previous context plus manual / last-known choice]
  C -->|Yes| E[Current generation and scientific input keys]
  E --> F[Astronomy]
  E --> G[Weather and zone envelopes]
  F --> H[Independent facts]
  G --> I{Required inputs valid?}
  F --> I
  I -->|Yes| J[Guidance]
  I -->|No| K[Local explanation / eligible Retry]
  G --> L[Bounded cache, deduplication and backoff]
```

Diagram is a recommended decomposition, not a claim of current implementation.

### 1. Scientific input identity before previous-value reuse

[CITED: https://pub.dev/documentation/flutter_riverpod/2.6.1/flutter_riverpod/AsyncValue-class.html] Riverpod exposes previous data during loading/error and distinguishes refresh from dependency reload. A previous value is not evidence that it belongs to the current observer.

[VERIFIED: lib/features/dashboard/presentation/widgets/conditions_card.dart:27-76] Current card reads `weather.valueOrNull?.cloudCover ?? 0` and tests `weather.hasValue` first; event adapters also use previous-value access. [VERIFIED: lib/features/dashboard/presentation/home_screen.dart:129-135] Background also reads previous verdict payload directly. Those patterns can preserve old visible values during input changes.

**Plan prescription:** Centralize a presentation decision comparing selection generation/full scientific key, not only AsyncValue flags. Changed input means placeholders immediately; identical-input refresh may reuse scientifically valid values quietly. Keep identity-only object data independent of observer calculations. Do not attach generation-only invalidation to fields independent of date, and do not equate every one-minute clock tick with changing the place or whole night's identity. Test the exact intended dependency keys.

### 2. Lifecycle and acquisition are separate state machines

[VERIFIED: lib/features/context/presentation/providers/astr_context_provider.dart:198-212] Existing declaration is `const Duration kResumeReacquireThreshold = Duration(seconds: 30);`. This conflicts with D-01's five minutes. [VERIFIED: lib/my_app.dart:55-79] Current guard tracks acquisition-at-pause and elapsed time but no explicit picker/permission interruption scope.

[CITED: https://api.flutter.dev/flutter/dart-ui/AppLifecycleState.html] Flutter can synthesize hidden transitions, can skip notifications and includes system interruptions among inactive cases. **Plan prescription:** Put clock-injected return classification and explicit interruption guards beside shared observer ownership; change the threshold to five minutes, test boundary cases and keep cold-open distinct. Acquisition error state must retain a separately identified previous context if displayed, rather than promoting it to current. Automatic reacquisition and explicit current-location retry must be distinguishable commands so only the latter clears durable Ignore.

[VERIFIED: lib/core/services/device_location_service.dart:21-66] Disabled services currently return `LocationFailure('Location services are disabled.')`; unexpected failures also return `LocationFailure(msg)`. [VERIFIED: lib/features/splash/domain/services/smart_launch_controller.dart:55-72] Every failure other than timeout/permission becomes `LaunchServiceDisabled()`. Add an explicit typed disabled-services cause and preserve generic acquisition failure; never branch on UI wording or mislabel zone/H3 failures as GPS-off. Keep the position timeout after permission resolution; do not add an outer timeout covering OS prompt time.

### 3. One foreground reminder owner with durable opt-out

[VERIFIED: website/content/flutter/astr_feedback.dart:364-437] Existing dialog contract says `Future<bool> showAstrDialog(`, explicit cancel returns false, and dismissal ends with `?? false`. [VERIFIED: website/src/components/app/app-feedback.tsx:63-75] React `onResult: (confirmed: boolean) => void` similarly sends false for Escape/backdrop/cancel. This cannot encode explicit Ignore safely.

**Plan prescription:** Extend shared dialog outcomes/action wiring to distinguish explicit secondary action from dismissal, preserving existing confirmation callers through migration or a compatible wrapper. Refine the shared title hierarchy, scroll/stack behavior, focus and toast dismissal states per UI-SPEC. Add a clock-injected GPS reminder controller with persisted Ignore, one due timestamp, in-flight service recheck and one active-modal flag. Cancel foreground timers on suspension; recheck once on return. Defer behind pickers/modals and coalesce missed reminders. Persist Ignore before treating the action as durable; expose failed persistence truthfully in tests. New preference names are implementation choices, not existing schema values.

### 4. Startup must follow actual work

[VERIFIED: lib/main.dart:21-41] Localization, Hive, orientation and platform initialization happen before runApp; a Flutter status cannot truthfully describe work completed before its view exists. [VERIFIED: lib/features/splash/presentation/providers/smart_launch_provider.dart:59-69] Smart launch already uses `astrContextProvider.future` via `_SharedObserverLocationService`; do not create a second GPS acquisition.

[VERIFIED: lib/features/splash/presentation/providers/initialization_provider.dart:27-39] Current work is `.init().ignore()`, `launchResultProvider.future).ignore()` then `state = true`. [VERIFIED: lib/app/router/app_router.dart:45-77] Router consumes that boolean and has a default dashboard fallback while launch remains pending.

**Plan prescription:** Start initialization from orchestration/provider lifecycle once, independently of animation. Define real stage/readiness/failure data; await only genuine critical prerequisites, expose bounded location/manual recovery and let optional data continue locally. Preserve ToS routing and navigation state; test asynchronous work completing after navigation. Decide explicitly whether pre-runApp critical failures can reach the recovery UI: moving critical initialization into a bootstrap boundary is required if it must display a shared actionable failure. Do not promise recovery for failures still outside that boundary.

[VERIFIED: pubspec.yaml, native-splash block opened this session] Configured native image is `image: assets/img/logo.png`; launcher points at `image_path: "assets/favicon/Icon.png"`. Audit both brand artifacts, not only Flutter splash. Native launch cannot show live Dart progress. Existing source search found Lottie use in the splash only; confirm the active in-app loading path before removing a dependency or unrelated assets. Owner wording does not prove an additional Lottie still exists.

### 5. Preserve availability at adapters; separate refresh age and validity

[VERIFIED: lib/core/data/data_envelope.dart:5-32] Existing enum values, verbatim: `available`, `partial`, `stale`, `missingCoverage`, `confirmedAbsence`, `unavailable`, `corrupt`; reasons: `offline`, `timeout`, `denied`, `rateLimited`, `providerUnavailable`, `malformedResponse`, `unsupportedRequest`, `persistenceFailure`. Reuse them; do not mint another repository vocabulary. New presentation states are projections, not replacements.

[VERIFIED: lib/features/dashboard/data/repositories/cached_weather_repository.dart:138-202] Cache envelope exists, but unreadable entries are caught and treated as missing; legacy hourly adaptation maps most missing-payload failures to generic server failure. [VERIFIED: same file:173-177] Refresh staleness uses age against `refreshInterval`; that maintenance signal alone is not a researched scientific expiry threshold. Preserve corrupt evidence if reacquisition fails and preserve source availability/reason rather than replacing it during fallback. Retention eligibility and weather guidance validity require separate checks; do not invent an hour limit or claim freshness because a payload exists.

[VERIFIED: lib/features/dashboard/presentation/providers/sky_verdict_provider.dart:38-55,105-111] Zone loading returns a never-completed completer; missing weather loses original availability; stale payload can still become a verdict. Replace hanging pending construction with finite, recomputable state and preserve outcome distinctions. Avoid blocking independent astronomy on weather. [VERIFIED: lib/features/dashboard/presentation/widgets/home_sky_hero.dart:48-56] Current hero emits `Some inputs are out of date`; reconcile routine refresh presentation with D-10 rather than changing internal provenance.

[VERIFIED: lib/features/forecast/presentation/providers/forecast_provider.dart:33-49; lib/features/forecast/data/repositories/forecast_repository.dart:21-61] Forecast rejects unavailable/stale zone before fetching; repository skips stale days and wraps all exceptions as server failures. Plan an envelope-preserving adapter for existing forecast facts and local limitations without implementing Phase 19's replacement nightly scoring model. Keep stale rows visible only where scientifically applicable; empty rows after filtering are not proof of no forecast.

[VERIFIED: lib/features/catalog/data/repositories/catalog_repository_impl.dart:305-315] Both lookup absence and caught errors return `CacheFailure('Object not found: $id')`. Add bounded envelope-aware identity lookup or truthful adapter; confirmed absence is only established within the known bundled scope, not the future online corpus. [VERIFIED: lib/features/catalog/presentation/providers/object_detail_notifier.dart:21-30,58-74] Copy-with preserves old error on success, overlapping loads have no request token/disposal guard. Repair retry/error clearing and obsolete writes as part of adapter integration. [VERIFIED: lib/features/catalog/presentation/providers/rise_set_provider.dart:33-58] Current events collapse exceptions into null times; Phase 10 can expose loading/request failure honestly, but full engine event-absence semantics remain Phase 11.

## Don't Hand-Roll

| Problem | Use instead | Reason |
|---|---|---|
| Loading, dialog, toast, startup visual language | Existing shared components extended under approved UI-SPEC | Owner D-04/D-09/D-11–13/D-21 |
| Shared selected place/time | Existing context + observing-night selection | Existing generation/clock/last-known behavior already implemented |
| Availability and provenance | Existing common envelope | Prevent adapter information loss |
| Retry scheduling/cache ownership | Existing repository dedup/backoff/eligibility | Preserve cache contract; do not bypass it with screen timers |
| Platform prompt classification | Explicit scoped interruptions + lifecycle clock | Lifecycle event alone is insufficient |

## Runtime State Inventory

| Category | Evidence found | Plan action |
|---|---|---|
| Stored data | `observer_last_location_v1` written with coordinates/name/recordedAt; legacy coordinate fallbacks read. [VERIFIED: lib/features/context/data/last_location_store.dart:20-51] | Preserve existing metadata/age. Add narrowly owned durable Ignore state, test restart and storage failure; no broad cache wipe. |
| Live service config | No service deployment/configuration change is required by approved scope. This is a scope statement, not an audit of external accounts. | Inventory access/lead-time status without secrets; keep unknowns explicit. |
| OS-registered state | Native splash generated from pubspec configuration; existing background sync started before app. [VERIFIED: pubspec.yaml native-splash block; lib/main.dart:32-38] | Audit native launch art; no GPS-reminder registration/background service. Do not remove unrelated background scheduling under this phase. |
| Secrets/env vars | No credential rename required by proposed changes. External account status was not observed. | Do not read, request, expose or assume credentials. Record only account availability/prerequisite questions. |
| Build artifacts | Native splash assets and generated provider/mocks can lag source changes. [VERIFIED: initialization_provider.dart:5; smart_launch_provider.dart:13; app_router.dart:22] | Regenerate affected artifacts through existing generator; do not commit output folders; never build into owner's active site output. |

## Common Pitfalls

- **Previous data under a new label:** test after the first pump/frame of selection change, not only the settled final state. Assert old values and old background are absent while new work is pending. Evidence: ConditionsCard and Riverpod previous-value behavior above.
- **New GPS controller duplicates acquisition:** smart launch is already connected to shared observer; reuse its ownership.
- **Ignore on Escape/back:** boolean false is not explicit opt-out; cover cancel/backdrop/system back individually.
- **Quiet refresh becomes stale-validity bypass:** suppress routine maintenance copy, never scientific validity checks. No new threshold is established by this research.
- **All-or-nothing Home/Forecast:** independent astronomy remains visible through weather failure, date outside weather coverage and zone outage.
- **Historical evidence reported as current:** quick-task summary records historical counts and pending visual acceptance; rerun actual checks, retain skipped native checks as unresolved qualification.
- **Docs check turns green while stale originals remain:** source verifier skips absent originals, but sync throws when a manifest original is missing. [VERIFIED: website/scripts/sync-source.mjs:19-39] Reconcile manifest/page references against current source; never restore removed legacy widgets to satisfy sync.
- **Check tooling weakened to accommodate drift:** preserve immutable guards; if registering components, change registration data only, not acceptance logic/hash/vectors.

## Code Examples

Existing generation guard to preserve (verbatim): [VERIFIED: lib/features/context/presentation/providers/astr_context_provider.dart:83-88]

```dart
final int generation = ++_generation;
_acquiring = true;
final ILocationService service = ref.read(locationServiceProvider);
try {
  final Either<Failure, GeoLocation> result = await service.getCurrentLocation();
  if (_disposed || generation != _generation) return;
```

Existing envelope map pattern (verbatim): [VERIFIED: lib/core/data/data_envelope.dart:96-102]

```dart
DataEnvelope<R> map<R>(R Function(T payload) convert) => DataEnvelope<R>(
      availability: availability,
      payload: payload == null ? null : convert(payload as T),
      provenance: provenance,
      reason: reason,
      message: message,
    );
```

## Baseline and documentation reconciliation

[VERIFIED: .planning/quick/261012-p4h-full-app-redesign-onto-design-system/SUMMARY.md, opened this session] Completed migration explicitly records 14 completed plans, historical final test evidence and pending mobile visual walk-through. The previous app-first/docs-later exception is superseded by this phase's owner requirements. Existing working-tree website pages, routes, React components and manifest edits must be diffed against current implementation, not rewritten wholesale.

**Plan prescription:** Include a reconciliation ledger tying current shared components and active science excerpts to their pages, React source, canonical Flutter, app mirror and meaningful checks. Initial ledger/account-access inventory can be part of the tracer task; final ledger closure cannot substitute for missing documentation in earlier tasks. Update the historical top sections of runtime-contracts/session-handoff/next-steps to distinguish completed foundations from remaining work; preserve archived evidence rather than replacing its historical counts with invented current numbers.

## Phase Requirements

<phase_requirements>

| ID | Description / scope from REQUIREMENTS.md | Research support |
|---|---|---|
| DOC-01 | Each implementation updates specs, component/API pages, working React/Flutter, code and source mirrors; actual capability/state/accessibility parity | Every vertical slice includes its docs/component/mirror chain; reconciliation ledger |
| DOC-02 | Real test/analysis/build/visual evidence; separate scoped app/site commits; no planning/root CLAUDE staging | Explicit verification sequence and evidence status per task |
| DOC-03 | Reconcile documentation with completed 14-plan migration and current edits | Current component/manifest audit, no legacy restoration |
| RUN-01 | Correct shared observer through changes, returns, permissions/fallback/current-time | Five-minute lifecycle boundary, explicit interruption/acquisition ownership and input-key race tests |
| RUN-02 | Missing/partial/stale/offline/corrupt distinctions; no fabricated defaults | Envelope-preserving Home/Forecast/object adapters, local validity and eligible Retry |

</phase_requirements>

## Validation Architecture

### Test Framework

[VERIFIED: pubspec.yaml dev_dependencies; existing opened tests] Use current Flutter test infrastructure and provider overrides. New behavior tests are needed; existing tests sometimes check timeout constructors/comments instead of actual acquisition and even describe an outer timeout that implementation intentionally avoids. Do not count those as permission-timeout evidence.

| Property | Command / value |
|---|---|
| Quick observer regression | `flutter test test/features/context/astr_context_test.dart test/core/providers/observer_selection_provider_test.dart` |
| Data regressions | `flutter test test/features/dashboard/presentation/providers/weather_provider_test.dart test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart test/features/dashboard/data/repositories/cached_weather_repository_test.dart test/features/catalog/presentation/providers/object_detail_notifier_test.dart` |
| Shared feedback/loading | `flutter test test/core/design/astr_feedback_test.dart test/core/design/astr_widgets_test.dart` — existing paths confirmed by file inventory; not run during research |
| Full suite | `flutter test --reporter expanded` |
| Analysis | `flutter analyze` — report actual findings and baseline versus introduced errors; not a promise of a zero-finding tree |
| Generator when signatures change | `dart run build_runner build` |

Commands above are proposed checks, **not run**. The planner must verify every existing path before copying it and provide an observable failing direction for every automated command.

### Phase Requirements → Test Map

| Req ID | Behavior | Test type | Automated command | Existing / gap |
|---|---|---|---|---|
| RUN-01 | Manual/late-fix/name races, current clock, exact resume boundary | Provider + lifecycle widget | `flutter test test/features/context/astr_context_test.dart` | Existing cases opened; add five-minute boundary, long picker/prompt exemption and explicit retry distinction |
| RUN-01 | GPS causes, prompt time excluded, immediate denial fallback | Platform-adapter fake + controller | `flutter test test/core/services/device_location_service_test.dart` | Existing file opened; replace configuration-only assertions with executable behavior tests |
| RUN-01 | Reminder due/restart/Ignore/modal coalescing | Clock + fake store/controller widget | Wave-0 new test paths chosen by planner | Missing functionality and fixtures |
| RUN-01 | Real startup readiness, no loop delay, optional failure, ToS preservation | Router/provider/widget | `flutter test test/features/splash/presentation/splash_screen_test.dart test/features/splash/domain/services/smart_launch_controller_test.dart` | Existing files opened; router/readiness regression coverage must be added |
| RUN-02 | Finite pending, partial/outage/corruption, correct input keys | Provider/repository | Data regressions above | Expand identity/availability assertions and corruption retention |
| RUN-02 | Changed-input first frame + progressive facts + quiet refresh | Cross-surface widget | New Home/Forecast/object race fixtures chosen by planner | Existing settled-state tests do not establish this matrix |
| DOC-01/03 | Source parity, examples, registration and excerpts | Static/build/HTTP | Website sequence below | Existing scripts opened; reconcile pre-existing edits |
| DOC-02 | Actual evidence/limitations and split commits | Artifact/review | Explicit per-task evidence review | Not reducible to an exit-zero shell command |

### Sampling Rate and website sequence

Per task: focused behavior tests + analysis for affected code; source sync and applicable website checks; screenshots for visual changes. Per wave: relevant cross-surface regression group. Phase gate: full Flutter suite, analysis and full website sequence with independently recorded results. Physical-device release qualification remains Phase 20.

[VERIFIED: website/package.json scripts; website/scripts/sync-source.mjs:34-41; website/AGENTS.md workflow read in inherited context] Run from website, after source manifest reconciliation: `node scripts/sync-source.mjs`, `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod`. Build/check in isolated output if the owner has an active server. Review desktop and narrow screenshots, reduced motion, 200% text, focus/dismissal and Red Mode. Test exact recovered/current-input states, not only a default preview. No scientific formula change is recommended; if one becomes necessary, all reference ports and independent validity gates apply.

### Wave 0 Gaps

- Clock-injected lifecycle/interruption tests at just below/exactly/above five minutes.
- Injectable location platform facade or equivalent fake for disabled/permission/timeout timing.
- Durable reminder store/controller tests: explicit Ignore versus dismissal, restart, foreground due time, overdue coalescing, stale recheck response and persistence failure.
- Startup stage/router readiness tests independent of animation and optional zone/weather availability.
- Shared component tests for new ring/star/skeleton states, layout/focus/dismissal and static reduced motion.
- Cross-surface first-frame stale-value rejection and independent astronomy under failed weather.
- Envelope adapter tests for corrupt-versus-missing, unsupported coverage versus retryable outage, recovered retries clearing old errors, and confirmed absence scope.

## Security Domain

[VERIFIED: .planning/config.json, opened in inherited context] Security enforcement is active; use a per-plan threat model. This phase has no new authentication, accounts, server session or authorization surface. Relevant threats are late observer responses exposing incorrect location context; unredacted coordinate diagnostics; corrupt persisted state; and accidental opt-out reset. Mitigate with generation/input-key checks, existing metadata ownership, validated persistence and explicit command origin. Treat this as application-specific threat analysis; no ASVS compliance certification is implied. Check the applicable current standard before claiming numbered ASVS conformance.

## Environment Availability

| Dependency | Observation this session | Planning implication |
|---|---|---|
| Node | `v25.8.2` from `node --version` | Existing site/GSD runtime available |
| Flutter/Dart | `Flutter 3.35.1`, `Dart 3.9.0` from approved `flutter --version` | SDK cache access needs escalation in sandbox; initial version probe failed on engine.stamp permissions, approved rerun succeeded |
| Context7/ctx7 | No callable Context7 tool was available to this agent; `command -v ctx7` returned no path | Used official API pages directly; no package installation |
| Knowledge graph | GSD reports disabled | Current source inspection used; no stale graph assumed |
| Physical devices/store accounts | Not inspected | Record unknown early; no secrets, production access or device acceptance inferred |

No tests, website builds, runtime screenshot or device qualification were run during this research. Framework version reporting is not behavior verification.

## Assumptions Log and Open Questions

No proposed product decisions override locked context. Recommended decomposition/API names/new file names are design recommendations, not claims of existing code.

1. **Scientific weather usability limit:** current refresh interval is not a validated scientific cutoff. Plan a documented validity policy using existing covered-hour/fetch evidence; do not invent an exact age threshold or collapse ordinary refresh-stale into unusable. If implementation needs an unresolved product/scientific limit, keep it explicit and withhold unsupported guidance.
2. **Pre-runApp failure UI:** bootstrap work currently runs before Flutter UI; plan must decide the smallest actual readiness boundary that enables critical recovery, and document native versus Flutter status limits.
3. **Account/testing lead time:** inventory account access/status and current official prerequisites early, without assuming account type or requesting secrets; refresh changing policy at release execution. This is an external input, not permission to submit or message providers.
4. **No other loading Lottie found in inspected active source:** inspect consumer paths before dependency removal; use owner-selected shared ring where appropriate.

### Planning dispositions — 2026-10-31

| Question | Planning disposition | Execution or external limit |
|---|---|---|
| 1. Scientific weather usability limit | **Bounded handling planned in 10-08 task 1:** WeatherGuidanceEligibility uses requested covered hours, validated values and justified source/coverage policy separately from the 30-minute refresh cadence. Failed refresh alone does not invalidate usable covered data; unsupported guidance is withheld. | **Scientific unknown remains:** no age-only cutoff is established by this research. Execution must document existing justified limits and keep any unsupported guarantee unresolved; planning does not certify a new scientific expiry. |
| 2. Pre-runApp failure UI | **Execution choice specified in 10-07 tasks 1–2:** AppBootstrap/BootstrapState provides a shared startup host before required storage/localization work, with critical retry and optional-service failure handling; StartupState drives router readiness and preserves Terms enforcement. | Exact critical/optional dependency classification must be checked against real bootstrap operations during execution. Native launch remains static before Flutter can report real work; no readiness test has run. |
| 3. Account/testing lead time | **Inventory assigned to 10-01 task 2:** record known/unknown access and dated official Apple/Google testing prerequisites early; refresh changing release policies when executing their owning release phase. | **External unknown remains:** actual account type/access and account-specific requirements are not observed here. No secrets, account creation, submission or provider messaging is authorized. |
| 4. Loading Lottie caller inventory | **Audit assigned to 10-07 task 3:** inspect active/native startup and ordinary-loading consumers, adopt the documented ring/star treatment, and record unused asset/dependency findings before any cleanup. | The inspected-source finding is not an exhaustive absence claim. Unrelated feature animations and speculative dependency removal remain outside this bounded change. |

These are planning dispositions, not implementation completion or resolution of external/scientific facts.

## Sources and Confidence

Primary repository sources opened this session are cited adjacent to findings. Authoritative policy inputs: CONTEXT.md, UI-SPEC.md, REQUIREMENTS.md, ROADMAP.md, next-steps/runtime-contracts and historical migration summary. Existing code supplies baseline evidence, not product authority.

Official supporting API sources retrieved 2026-10-31:
- https://api.flutter.dev/flutter/dart-ui/AppLifecycleState.html — lifecycle semantics and missing/synthetic events.
- https://pub.dev/documentation/flutter_riverpod/2.6.1/flutter_riverpod/AsyncValue-class.html — version-specific previous-value and loading semantics.
- https://api.flutter.dev/flutter/material/showDialog.html — nullable result and root dialog focus/navigation behavior; validate installed-SDK API before use.

Research-plan seam requested Context7; unavailable here, so official-web fallback was used. Confidence seam classifies `webfetch` LOW even with verified flag; cached digests preserve that conservative tier. Official citations support narrow API facts, not locked new product decisions. Repository conclusions are grounded in opened definitions; proposed new implementation structures remain recommendations.

**Valid until:** Recheck against source changes before execution; changing external account/store policies are intentionally not frozen here.
