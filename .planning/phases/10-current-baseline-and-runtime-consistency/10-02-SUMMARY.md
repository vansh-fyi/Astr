---
phase: 10-current-baseline-and-runtime-consistency
plan: "02"
subsystem: runtime
tags: [flutter, geolocator, observer, riverpod, recovery]
status: complete
requires:
  - phase: 10-01
    provides: Approved current-input cloud tracer and shared input contract
provides:
  - Injectable location platform and truthful typed acquisition/launch failures
  - Separate acquisition phase, intent and previous-context metadata
  - Immediate manual recovery and truthful last-known age
  - Shared wrapping recovery-button labels with React/Flutter parity
affects: [10-03, 10-04, 10-05, 10-07, 10-12]
actuals:
  tokens: 43535
  tasks: 2
  commits: 10
plan_head_before: 5260c61a79b7dd8b40e4a52cbf230ba027e92dc2
plan_head_after: 465cb2d093cf15828de70a26b83333049531d98d
tech-stack:
  added: []
  patterns: [Injectable native boundary, separate acquisition metadata, generation-owned fallback]
key-files:
  created:
    - website/content/source/lib/core/services/device_location_service.dart
    - website/content/source/lib/features/context/presentation/providers/astr_context_provider.dart
    - website/src/components/app/app-feedback.tsx
    - website/content/components/status.mdx
  modified:
    - lib/core/error/failure.dart
    - lib/core/services/device_location_service.dart
    - lib/features/splash/domain/entities/launch_result.dart
    - lib/features/splash/domain/services/smart_launch_controller.dart
    - lib/features/splash/presentation/providers/smart_launch_provider.dart
    - lib/features/context/presentation/providers/astr_context_provider.dart
    - lib/features/context/presentation/widgets/location_sheet.dart
    - lib/app/router/scaffold_with_nav_bar.dart
    - lib/core/design/astr_glass.dart
    - lib/core/design/astr_feedback.dart
    - website/content/offline.mdx
    - docs/runtime-contracts.md
    - docs/phase-10-reconciliation.md
key-decisions:
  - Native position timeout starts after the permission future; prompt hooks bracket the actual request in finally.
  - Acquisition failure is separate from retained context; an older GPS payload is last-known, never a newly acquired current fix.
  - Explicit location retry and fallback preserve the selected manual UTC instant; genuine return reset remains plan 10-04.
  - Additive wrapLabel grows above minimum f55 with f8 vertical padding rather than clipping or shrinking recovery labels.
requirements-completed: [DOC-01, DOC-02, RUN-01, RUN-02]
coverage:
  - id: D1
    description: Native adapter preserves failure causes and excludes permission prompt duration from the position budget.
    requirement: RUN-01
    verification:
      - kind: unit
        ref: test/core/services/device_location_service_test.dart
        status: pass
      - kind: unit
        ref: test/features/splash/domain/services/smart_launch_controller_test.dart
        status: pass
    human_judgment: false
  - id: D2
    description: Manual and last-known recovery preserve context identity, recording age and manual time.
    requirement: RUN-02
    verification:
      - kind: automated_ui
        ref: test/features/context/presentation/widgets/location_sheet_test.dart
        status: pass
      - kind: unit
        ref: test/features/context/astr_context_test.dart
        status: pass
    human_judgment: true
    rationale: Controlled tests and reviewed widget captures passed; native OS prompt and physical-device interaction remain unrun in WINDOWS entry 3.
  - id: D3
    description: Recovery label wrapping and source-backed documentation agree across React and Flutter.
    requirement: DOC-01
    verification:
      - kind: automated_ui
        ref: test/core/design/astr_glass_test.dart
        status: pass
      - kind: other
        ref: /tmp/10-02-accepted-http.log
        status: pass
    human_judgment: false
duration: 33min
completed: 2026-11-01
---

# Phase 10 Plan 02: Truthful location acquisition and recovery Summary

**Location failures now retain their actual cause, while manual and last-known recovery remain reachable without inventing a current fix, age or observing time.**

## Accomplishments

- Replaced configuration-only acquisition tests with behavioral fake-platform checks. A permission prompt lasting eleven seconds remains pending; after grant, the position call gets its own ten-second budget. Disabled services, denied/permanently denied access, timeout and unexpected platform failures remain distinct.
- Smart launch no longer labels a generic provider failure as disabled GPS. Zone failure after a valid fix keeps `LaunchSuccess` with no zone data. H3 preparation failure is generic unavailability, not a fictitious GPS timeout. Explicit latitude/longitude and H3-cell logging was removed.
- Acquisition metadata carries separately identified previous context and original recorded time. Riverpod retains previous values across errors: retained GPS origin is therefore last-known, and the shell shows local recovery over the old content while keeping the location control reachable. Manual/fallback selection invalidates late fixes and reverse-name completions.
- Actual manual-search navigation works while acquisition is unresolved. Last-known controls exist only with a stored fix; full place/age disclosures wrap and unknown recording time stays unknown. Location retry/fallback preserves a manual UTC instant across timezone changes.
- Widget review at 200% text exposed clipped shared recovery labels. Added `wrapLabel` to the shared button, documented and implemented in working React and canonical/app Flutter before adoption. Default buttons keep their prior sizing; recovery labels grow above f55 with f8 vertical padding. Status actions and the last-known CTA use it.

## Public APIs for Plans 10-04 / 10-05 / 10-07

- `LocationPlatform`: `Future<bool> isLocationServiceEnabled()`, `Future<LocationPermission> checkPermission()`, `requestPermission()`, and `Future<Position> getCurrentPosition(LocationSettings settings)`. `GeolocatorLocationPlatform` delegates to the installed Geolocator. `DeviceLocationService({Duration timeoutDuration = 10 seconds, LocationPlatform platform = const GeolocatorLocationPlatform(), void Function({required bool active})? onPermissionPromptChanged})` preserves `ILocationService`. Its optional named hook fires `active: true` immediately before the actual permission future and `active: false` in `finally`. Plan 10-04 attaches lifecycle interruption ownership; this plan does not claim that lifecycle policy is already complete.
- `LocationServicesDisabledFailure()` extends `LocationFailure`. `PermissionFailure(String message, {bool permanentlyDenied = false})` retains denied-forever status. `LaunchPermissionDenied({bool permanentlyDenied = false})` carries it through launch. `LaunchLocationUnavailable(Failure failure)` is the additive generic result; router/Home exhaustive callers were updated.
- `ObserverAcquisitionPhase`: `unresolved`, `acquiring`, `resolved`, `fallbackChoiceRequired`. `LocationAttemptOrigin`: `automatic`, `explicitCurrent`.
- `ObserverAcquisitionState({required phase, required attemptOrigin, required int generation, Failure? failure, LastLocation? lastKnown, AstrContext? previousContext, DateTime? previousRecordedAt})`; `observerAcquisitionProvider` is `Provider<ObserverAcquisitionState>` derived from the shared observer owner.
- `LocationSelectionRequired(Failure failure, LastLocation? lastKnown, {AstrContext? previousContext, DateTime? previousRecordedAt})` is additive and retains existing positional compatibility.
- `AstrContextNotifier.refreshLocation({LocationAttemptOrigin origin = LocationAttemptOrigin.automatic})` preserves manual time. All production call sites declare intent: current-location controls and Home pull refresh use `explicitCurrent`; open/build and MyApp resume use `automatic`. `resetToCurrentSelection` and the five-minute interruption-aware policy remain plan 10-04.
- `AppButton.wrapLabel` / `AstrGlassButton.wrapLabel` default false. True allows complete text wrapping with minimum f55 height and f8 vertical padding, including compact button typography. `AppStatus` / `AstrStatus` action buttons enable it. Existing `onRetry` cloud behavior and owner-approved spinner/info/spacing remain unchanged.

## Task Commits

1. **Task 1: Preserve acquisition causes and permission timing** — `c41e11c` (RED), `37423ce` (app/docs), `962982b` (website/mirrors).
2. **Task 2: Manual and named previous-context recovery** — `88cbcde` (RED), `9ba15e0` (app/docs), `e017745` (website/parity), `af989bb` (staged prerequisite whitespace), `43603d6` (original router whitespace), `bbe9378` (synced router whitespace), `465cb2d` (evidence ledger).

Metadata commit intentionally skipped: `commit_docs=false` and repository prohibition on staging `.planning`. STATE/ROADMAP/requirements updates remain orchestrator-owned. Measured 10 commits, 44 changed files and 43,535 chars/4 tokens over the persisted ledger range. Duration is approximately 33 minutes from the first RED commit to close-out; earlier interrupted context-load time was not measured.

## Verification

- **93 focused Flutter tests passed**, zero failures/skips: `/tmp/10-02-final-green.log`. Includes both plan test bundles, shell location labels, location options, shared glass/feedback, token mirrors and Red Mode. The real navigation test reaches manual search before the pending fix completes; timezone assertions compare UTC instants.
- Task 1 focused run passed 18 tests. Task 2/shared-wrap run passed 66 before the final combined run. These overlap; they are not added to the final count.
- **17-file analysis: 38 existing infos versus 56 baseline, zero introduced diagnostics/errors**, `/tmp/10-02-final-analysis.log` and `/tmp/10-02-final-baseline-analysis.log`; normalized file/message multiset comparison found no additions. Broad `flutter analyze lib test --no-pub`: **1,338 findings, zero errors**, `/tmp/10-02-broad-analysis.log`. No clean whole-project claim.
- All six ordered website checks passed in isolated `/tmp/astr10-02/website`: TypeScript, lint, webpack build, Turbopack build, static check and production HTTP/Chrome/server checks. Final logs: `/tmp/10-02-accepted-{tsc,lint,webpack,turbo,check,http}.log`. Root static check `/tmp/10-02-root-check.log` passes; 58 registered source copies match. Canonical/app glass and feedback are byte-identical; working-tree and full committed-range `git diff --check` pass after whitespace-only cleanup.
- **Four real-font widget captures passed**, `/tmp/10-02-final-visual.log`: `/tmp/10-02-final-{desktop-denied,narrow-timeout,text200-disabled,narrow-red-timeout}.png`. Executor/orchestrator reviewed full long place/unknown age and complete recovery labels; 200% text uses the sheet's scroll rather than shrinking. These are widget renders, not live native-device evidence.
- React desktop and narrow 200% wrapped-label captures were reviewed: `/tmp/10-02-web-button-desktop.png`, `/tmp/10-02-web-button-narrow200-final.png`; `/tmp/10-02-web-visual.json` confirms full text, growing height and no vertical clipping/browser errors. Offline recovery prose also captured at narrow width. Only owned diagnostic/review servers were stopped; ports 3107/3122/3123 are clear. Existing cloud review server 3119 was untouched.
- Both task RED records passed the GSD classifier as **RED_EVIDENCE_OK**. `10-02-red-evidence.json` contains the actual platform-check assertion (escaped Exception instead of typed failure); `10-02-fallback-red-evidence.json` contains actual manual-date reset (2028 expected, 2026 observed). Ignored TAP adapters execute real Flutter targets and check the intended assertion before exit status; no synthetic test reports.

## Deviations and Delivery Notes

- **Rule 2:** Added `wrapLabel` to the existing shared button/status after actual 200% screenshots exposed clipped required actions. This expanded scope to canonical/app glass/feedback, their test, button/status pages, React component/CSS/playground and minimal existing AppHitTarget/AppStatus prerequisite exports. No new component family or dependency. Owner-authored unrelated exports/styles/playground changes remain in the working tree; selective index staging included only the affected component/dependency closure. The affected button page also retains its existing truthful app-usage reconciliation.
- **Rule 1:** H3 errors previously impersonated GPS timeouts; changed the result and corresponding test to generic unavailability. Additional real callers: `lib/app/router/app_router.dart`, `lib/features/dashboard/presentation/home_screen.dart`, `lib/my_app.dart`, `lib/features/profile/presentation/widgets/location_options_sheet.dart`.
- **Verification tooling:** An owned orphan Next server on 3107 served cached old HTML while builds replaced chunks, causing hydration 418. Its PID/cwd identified it as this execution's scratch process. A fresh production server passed both Playwright and the exact Chrome invocation; after removing only owned stale servers, the complete final ordered sequence passed. A Gallery whitespace hypothesis was ruled out by actual valid SSR HTML. No suppression/checker weakening.
- Screenshot capture initially awaited raster work under the fake clock and hung; moved image/PNG work inside `tester.runAsync`, bounded the helper to 30 seconds, reran to four passing captures. Initial failed tooling logs are not product evidence. A couple of inherited router/source and staged prerequisite whitespace lines were corrected without semantic changes.

## Source Mirror Paths

New/updated generated copies under `website/content/source/`: `lib/core/error/failure.dart`, `lib/core/services/device_location_service.dart`, `lib/features/splash/domain/entities/launch_result.dart`, `lib/features/splash/domain/services/smart_launch_controller.dart`, `lib/features/splash/presentation/providers/smart_launch_provider.dart`, `lib/app/router/app_router.dart`, `lib/app/router/scaffold_with_nav_bar.dart`, `lib/features/dashboard/presentation/home_screen.dart`, `lib/features/context/presentation/providers/astr_context_provider.dart`, `lib/features/context/presentation/widgets/location_sheet.dart`, `lib/my_app.dart`, and `lib/features/profile/presentation/widgets/location_options_sheet.dart`. All were generated by sync, never hand-edited.

## Known Limits / Next Readiness

No goal-blocking stubs. Null stored age and absent stored fix are intentional truthful states. Native Android/iOS permission prompts, disabled services, timeout and fallback interactions remain **unrun on live simulators/physical devices**, recorded in WINDOWS entry 3; widget captures and owner cloud approval do not close that evidence. The saved-location row's existing long-title ellipsis at 200% does not hide the complete local recovery action or last-known identity. Full-suite, scientific, signing and release qualification were not run. No installs, push, deployment or external messages.

Plans 10-03/10-04/10-05/10-07 can consume the exact APIs above. Keep the genuine-return reset/interruption and durable GPS reminder policies in their owning plans. Shared requirement IDs record this plan's contribution, not blanket phase completion.

## Self-Check: PASSED

Key-created files exist; all 10 task commits are ancestors of HEAD; ledger base/head/count match. Mirrors and actual passing logs were inspected. Native evidence remains explicitly open. No `.planning` or root `CLAUDE.md` was staged, and app/site commits are separate.
