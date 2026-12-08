---
phase: 10-current-baseline-and-runtime-consistency
plan: "07"
subsystem: runtime
tags: [flutter, riverpod, go_router, startup, bootstrap, readiness, splash, lottie, native-splash]
status: complete
requires:
  - phase: 10-02
    provides: ObserverAcquisitionState / observerAcquisitionProvider (resolved, fallbackChoiceRequired), typed launch failures, permission-prompt-excluded acquisition budget
  - phase: 10-05
    provides: GpsRecoveryHost in the shell owns GPS-off recovery, so startup needs no GPS dialog
  - phase: 10-06
    provides: AstrStartup (logo, status, failure, onRetry) and the star spinner shape
provides:
  - AppBootstrap / BootstrapTask / BootstrapState / BootstrapPhase and BootstrapHost (lib/app/bootstrap.dart)
  - StartupStage (preparing, loadingSkyData, findingLocation), StartupLimitation, StartupState, kStartupFailureMessage
  - InitializationNotifier (keepAlive) publishing StartupState from the JPL kernel load and the shared observer acquisition
  - SplashScreen(state, onRetry, logo) composing AstrStartup; reused by the bootstrap host
  - goRouterProvider built once with a refreshListenable on Terms and usable
affects: [10-08, 10-12, startup route, Terms gate, Home, Phase 20 device qualification]
actuals:
  tokens: 32000
  tasks: 3
  commits: 9
plan_head_before: d8a6d61268e8d7d3b0943d5dcf6eea4aafa5f108
plan_head_after: 82e3d1ca02f15ecf2b44e55377a91846fa498a69
tech-stack:
  added: []
  patterns:
    - "Required/optional bootstrap tasks with retry from the first unfinished required step; optional tasks fire once and are never awaited"
    - "Startup readiness latches on a terminal observer acquisition; the stage names one truthful running task"
    - "Router built once; redirects read state at run time and refresh only on Terms/usable changes"
key-files:
  created:
    - lib/app/bootstrap.dart
    - test/app/bootstrap_test.dart
    - test/features/splash/presentation/initialization_provider_test.dart
    - test/app/router/startup_routing_test.dart
    - website/content/source/lib/main.dart
    - website/content/source/lib/app/bootstrap.dart
    - website/content/source/lib/features/splash/presentation/providers/initialization_provider.dart
    - website/content/source/lib/features/splash/presentation/splash_screen.dart
  modified:
    - lib/main.dart
    - lib/features/splash/presentation/providers/initialization_provider.dart
    - lib/features/splash/presentation/providers/initialization_provider.g.dart
    - lib/features/splash/presentation/splash_screen.dart
    - lib/app/router/app_router.dart
    - lib/app/router/app_router.g.dart
    - lib/features/splash/presentation/providers/smart_launch_provider.dart
    - lib/features/splash/presentation/providers/smart_launch_provider.g.dart
    - lib/features/splash/domain/services/smart_launch_controller.dart
    - lib/features/dashboard/presentation/home_screen.dart
    - test/features/splash/presentation/splash_screen_test.dart
    - test/features/dashboard/presentation/pages/home_screen_test.dart
    - test/navigation/navigation_test.dart
    - docs/runtime-contracts.md
    - docs/session-handoff.md
    - docs/phase-10-reconciliation.md
    - website/content/offline.mdx
    - website/content/source/manifest.json
    - website/content/source/lib/app/router/app_router.dart
    - website/content/source/lib/features/splash/domain/services/smart_launch_controller.dart
    - website/content/source/lib/features/splash/presentation/providers/smart_launch_provider.dart
    - website/content/source/lib/features/dashboard/presentation/home_screen.dart
    - website/content/components/screen.mdx (owner-untracked; edited in place, not committed)
key-decisions:
  - "The first bootstrap attempt is awaited before runApp, behind the static native launch screen, so a successful start draws no extra Flutter frame and the brand does not fade twice. Only a required failure (or a retry) draws BootstrapHost."
  - "Required: tz.initializeTimeZones, EasyLocalization.ensureInitialized, initHive. Optional (fire once, never awaited, failures recorded): initializeBackgroundSync, setPreferredOrientations, initializePlatformSpecific. Retry reruns from the failed required step only."
  - "Clarity wraps the same app subtree as before; the bootstrap recovery surface is outside it. The recovery surface cannot know Red Mode because that preference lives in the failed storage."
  - "StartupState.failed comes only from required bootstrap work; no in-app startup step is critical. The bootstrap host and the startup route both draw SplashScreen from a StartupState."
  - "Usable = the shared observer acquisition is resolved or fallbackChoiceRequired. Sky data (JPL kernel), weather, zones and the smart-launch zone warm-up never block; a kernel failure becomes StartupLimitation.skyData. Usable latches."
  - "Concurrent stages: Loading sky data while the kernel loads, then Finding your location while acquisition runs (kernel first because it starts first and is usually shorter). The permission prompt adds no startup timeout."
  - "Router order: unaccepted Terms -> /tos first (Terms need no location); then /splash while not usable; then /splash and /tos -> /. Every terminal location outcome opens / with the shell's recovery; the forced /settings/locations/add redirect and launch-result routing are removed."
  - "Smart launch stays only as an optional zone warm-up kept alive by the startup notifier; its result no longer routes or toasts."
  - "Native launch screen left unchanged: it is static (no loader, no progress claim) but shows the legacy assets/img/logo.png glyph; replacing it needs an owner artwork decision and device-verified regenerated platform resources."
patterns-established:
  - "Startup presentation is a pure function of StartupState; no timer or animation callback decides readiness"
requirements-completed: [DOC-01, DOC-02, RUN-01, RUN-02]
coverage:
  - id: D1
    description: "Recoverable bootstrap: required work in order, injected storage/localization failure replaces busy Preparing Astr with the shared Retry, retry reruns only unfinished required work, optional failure or hang never blocks, host renders without storage/localization, no startup frame when already ready"
    requirement: RUN-01
    verification:
      - kind: unit
        ref: "test/app/bootstrap_test.dart (11 tests)"
        status: pass
      - kind: unit
        ref: "test/core/design/astr_screen_test.dart"
        status: pass
    human_judgment: false
  - id: D2
    description: "Truthful readiness: Loading sky data then Finding your location; usable on resolved or fallback choice without waiting for sky data or the zone warm-up; denial/timeout/services-off reach fallback; sky data failure is a limitation; starts once; usable latches; a 45 s unanswered permission prompt adds no timeout"
    requirement: RUN-01
    verification:
      - kind: unit
        ref: "test/features/splash/presentation/initialization_provider_test.dart (9 tests)"
        status: pass
    human_judgment: false
  - id: D3
    description: "Routing: stays on startup with the real stage until usable then opens Home; stages never recreate the router; Terms enforced before and during startup; late startup state and a late launch result never move a navigating user; denied location opens the shell recovery, not a forced setup screen"
    requirement: RUN-02
    verification:
      - kind: automated_ui
        ref: "test/app/router/startup_routing_test.dart (6 tests); test/navigation/navigation_test.dart"
        status: pass
    human_judgment: false
  - id: D4
    description: "SplashScreen composes AstrStartup from state with Copywriting Contract copy, critical failure Retry only when recoverable, nothing timed; no Lottie/loop gate/animation completion on the active startup path; Home shows no launch recovery toast"
    requirement: RUN-01
    verification:
      - kind: automated_ui
        ref: "test/features/splash/presentation/splash_screen_test.dart (9 tests); test/features/dashboard/presentation/pages/home_screen_test.dart (no-launch-toast cases)"
        status: pass
    human_judgment: false
  - id: D5
    description: "Docs and mirrors: runtime contract Startup and readiness section, offline page Startup section with registered source excerpts, byte-identical synced copies, session handoff loader/native audit, ledger evidence; website six-step sequence on committed index and working tree"
    requirement: DOC-01
    verification:
      - kind: other
        ref: "/tmp/astr10-07-index/website: tsc, lint, build, build:turbo, check, check --http prod (/tmp/10-07-idx-*.log)"
        status: pass
      - kind: other
        ref: "/tmp/astr10-07/website working tree incl. owner pages: same six steps (/tmp/10-07-wt2-*.log)"
        status: pass
    human_judgment: false
  - id: D6
    description: "Actual native -> Flutter -> usable sequence on simulator/device: cold and warm start, slow init, GPS prompt/denial/disabled, critical retry, reduced motion, fast path"
    verification: []
    human_judgment: true
    rationale: "Plan human-check items; no simulator or device run was made. Native launch screen still shows a legacy glyph pending an owner artwork decision. Phase 20 owns device qualification."
duration: 31min
completed: 2026-11-02
---

# Phase 10 Plan 07: Real Startup Readiness Summary

**Startup now runs on real work. `AppBootstrap` treats time zones, localization and storage as required and shows a shared Retry if any of them fails. `StartupState` names the stage that is actually running: Loading sky data while the JPL kernel loads, then Finding your location. The router is built once and opens the shell as soon as the location attempt ends, whether it finds a place or falls back to manual choice. Terms are still enforced, and late launch results can no longer pull a user off the screen they chose. The three-loop Lottie gate and Home's launch toasts are gone.**

## Performance

- **Duration:** about 31 min
- **Started:** 2026-11-01T19:49:28Z
- **Completed:** 2026-11-01T20:20:12Z
- **Tasks:** 3
- **Files modified:** 30 committed (plus the owner-untracked `screen.mdx`, edited in place)

## Accomplishments
- Bootstrap can now be retried. A required failure replaces the native wait with the shared `AstrStartup` error and Retry. Optional steps can't block startup.
- Readiness comes from real work. Startup becomes usable when the observer's acquisition finishes, either resolved or needing a fallback choice. Sky data, weather, zones and the zone warm-up never block it.
- Routing: the router is built once and redirects only when Terms or `usable` change. Terms come first. Every location failure opens the shell's own recovery. RED proved that the old router moved a user on `/catalog` to `/settings/locations/add` when a late launch result arrived.
- Home's one-shot GPS timeout, denial and services-off toasts are removed. The startup path is audited (no Lottie, loop gate or animation callback). The native launch screen was reviewed and documented.

## Task Commits

1. **Task 1: Recoverable bootstrap.** `852b38f` (test, RED), `02e5a38` (feat, app + runtime contract)
2. **Task 2: Truthful stages, readiness and routing.** `2d453b3` (test, RED), `b751a35` (feat, app + contract), `6dfa2c4` (docs, website page, manifest and mirrors)
3. **Task 3: Removed launch toasts, loader audit.** `1777c9a` (test, RED), `96a9799` (feat, app + handoff), `8fcbef5` (docs, Home mirror)
4. **Ledger:** `82e3d1c` (docs, phase-10-reconciliation 10-07 section)

**Plan metadata:** commit intentionally skipped (commit_docs=false; `.planning` is never staged).

## TDD

- RED evidence for each task: `10-07-bootstrap-red-evidence.json`, `10-07-readiness-red-evidence.json` and `10-07-toast-red-evidence.json`. All three are `RED_EVIDENCE_OK` from `gsd_run check tdd-red-evidence`. Each target failed on its planned assertion, against compile stubs (Tasks 1 and 2) or against the existing Home code (Task 3).
  - The Task 2 target was the late-launch navigation test. It failed with expected `/catalog` and actual `/settings/locations/add`, which proved the old router rebuilt itself and stole navigation.
- Every RED `test(...)` commit comes before its `feat(...)` commit. No refactor commits were needed.
- The startup-path audit test in Task 3 was already green, because Task 2 had removed the Lottie. The commit message says so.

## Files Created/Modified
- `lib/app/bootstrap.dart`: `AppBootstrap`, `BootstrapState`, and `BootstrapHost`, which reuses `SplashScreen`.
- `lib/main.dart`: the required and optional task lists. The first attempt is awaited before `runApp`, and the host wraps the Clarity/Riverpod/EasyLocalization app.
- `initialization_provider.dart`: `StartupStage`, `StartupState`, and `InitializationNotifier` (keepAlive).
- `splash_screen.dart`: a stateless composition of `AstrStartup` from `StartupState`. The Lottie and the three-loop gate are gone.
- `app_router.dart`: the router is built once, with `refreshListenable`, Terms first, and no launch-result routing.
- `smart_launch_*`: doc updates only. The provider is now a non-routing zone warm-up.
- `home_screen.dart`: the launch toast handling is removed.
- Docs: a "Startup and readiness" section in `runtime-contracts.md`, a startup and loader/native audit in `session-handoff.md`, and a 10-07 section in the ledger.
- Website: a Startup section and excerpts in `offline.mdx`, four manifest entries, and the synced copies.
  - The `screen.mdx` app-usage prose and token row were edited in place but not committed, because the page is owner-untracked (10-03/10-06 precedent).

## Decisions Made
See `key-decisions` in the frontmatter.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] `navigation_test.dart` mock had the old `bool` type**
- **Found during:** Task 2 RED.
- **Issue:** `MockInitializationNotifier.build()` returned `bool`, so every test importing it failed to compile.
- **Fix:** It now returns `const StartupState(usable: true)`.
- **Files:** `test/navigation/navigation_test.dart`
- **Committed in:** `2d453b3`

**2. [Rule 1 - Bug] The router rebuilt itself and stole navigation on a late launch result**
- **Found during:** Task 2.
- **Issue:** The router `ref.watch`ed the launch result inside its redirect. A late result rebuilt the router and moved the user to the forced add-location screen.
- **Fix:** The router is built once and redirects only on Terms or usable changes. Launch results no longer route.
- **Committed in:** `b751a35`

**3. [Rule 2 - Missing critical] Home tests did not cover launch toasts**
- Task 3 added the no-launch-toast cases to `home_screen_test.dart`. That file is not in Task 3's file list, but it is in the verify command and is the natural place for these tests.
- **Committed in:** `1777c9a`

### Scope notes
- **Owner hunks left unstaged:** only the four 10-07 lines of `website/content/source/manifest.json` were staged, through a `git apply --cached` patch.
  - The owner's removed graph/card entries and `night_picker_sheet.dart` registration, the untracked `night_picker_sheet.dart` mirror, and all other owner website/docs edits stay in the working tree.
- **Not committed:** `website/content/components/screen.mdx` (owner-untracked, edited in place).
- **Generated derivatives:** only `initialization_provider.g.dart`, `app_router.g.dart` and `smart_launch_provider.g.dart` changed. The last one changed because its doc comment is copied into the generated file.
- **Mirrors not added:** the plan lists mirrors of `initialization_provider.g.dart` and `app_router.g.dart`. They were not added, because no page quotes them, and manifest entries must match what docs quote.
- **Native launch screen not changed.** It is static and makes no progress claim, so it is not a competing loader. It still shows the legacy `assets/img/logo.png` glyph, which is recorded with exact paths in the handoff and the ledger. Replacing it needs an owner decision on the artwork and device-verified regenerated platform resources.
- **Unused assets left in place:** `assets/lottie/*` and the `lottie` dependency are unused. They were recorded and not removed, to avoid speculative cleanup.

---

**Total deviations:** 3 auto-fixed (1 Rule 1, 1 Rule 2, 1 Rule 3), plus scope notes. **Impact:** all were needed for correctness or compilation. No new dependency.

## Issues Encountered
- **Generated files deleted by mistake.** The first `build_runner` run used `--delete-conflicting-outputs` with build filters. It deleted 29 tracked generated files under `lib/` and `test/` that had no local changes.
  - They were recreated byte for byte with `git show HEAD:<path> > <path>`. No stash, checkout or restore was used, and no owner content was involved.
  - Later runs used build filters without that flag.
- **Fake-time test zone.** Fakes created in `setUp` did not follow the `testWidgets` fake-time zone. The permission-prompt test now builds its fakes inside the test, then disposes and pumps 1 ms to flush the Riverpod scheduler timer.
- **Pre-existing analysis infos remain:** route builder annotations in `app_router.dart`, the end of `main.dart`, and the smart-launch imports.

## Verification
- **Focused tests** pass:
  - `bootstrap_test` (11)
  - `initialization_provider_test` (9)
  - `startup_routing_test` (6)
  - `splash_screen_test` (9)
  - `home_screen_test`, including 5 new cases
  - `smart_launch_controller_test`
  - `astr_screen_test`
  - `navigation_test`
- **Full Flutter suite:** 1020 passed, 12 skipped, 0 failed (`/tmp/10-07-full-suite.log`).
- **Website:** the six ordered checks (tsc, lint, build, build:turbo, check, check --http prod) passed twice:
  - on the committed index export `/tmp/astr10-07-index/website`;
  - on the working-tree copy with the owner's pages, `/tmp/astr10-07/website`.
- **Captures:** `/tmp/10-07-site-{offline,screen}-{desktop,narrow}.png` were taken from a server I started on port 3117 and then stopped. The owner's server was not touched.
- **Not run:** simulator or device cold and warm starts, the native→Flutter handoff, slow or failing initialization, the GPS prompt, denial or disabled services at startup, and reduced motion on device. This is the plan's human-check, and it remains open for Phase 20.

## Known Stubs
None.

## Threat Flags
None. T-10-12: finite retry, optional work never blocks, and the location fallback is terminal. T-10-13: status comes only from real task state. T-10-14: route tests cover Terms and late results. No new network, auth or storage surface.

## User Setup Required
None.

## Next Phase Readiness
Ready for 10-08. Open for the owner: the native launch artwork (`assets/img/logo.png` in `flutter_native_splash`), and the unused Lottie assets and dependency.

## Self-Check: PASSED
- Created files exist: `lib/app/bootstrap.dart`, `test/app/bootstrap_test.dart`, `test/features/splash/presentation/initialization_provider_test.dart`, `test/app/router/startup_routing_test.dart` and the four new mirrors.
- All nine commits (`852b38f` through `82e3d1c`) are ancestors of HEAD. Measured: 9 commits since `d8a6d61`.

---
*Phase: 10-current-baseline-and-runtime-consistency*
*Completed: 2026-11-02*
