---
phase: quick-261107-vnt
plan: "09"
subsystem: startup / router
tags: [startup, router, fade, session-flag, G-10-1]
gap_ids: [G-10-1]
requirements: [UX-02, RUN-01, DOC-01, DOC-02]
status: complete
commits: 4
plan_head_before: 26f8ae27af49136a39c7ef291456baebd888d0ed
plan_head_after: 5a2856170092e90b60ba83e9a6da2f21a4686080
actuals:
  tokens: 21000
  tasks: 3
  commits: 4
key-files:
  created:
    - lib/features/splash/presentation/providers/startup_intro_provider.dart
    - test/features/splash/presentation/startup_intro_provider_test.dart
    - website/content/source/lib/features/splash/presentation/providers/startup_intro_provider.dart
  modified:
    - lib/app/router/app_router.dart
    - lib/features/splash/presentation/splash_screen.dart
    - test/app/router/startup_routing_test.dart
    - test/features/splash/presentation/splash_screen_test.dart
    - test/navigation/navigation_test.dart
    - docs/runtime-contracts.md
    - website/content/offline.mdx
    - website/content/source/manifest.json
    - website/content/source/lib/app/router/app_router.dart
    - website/content/source/lib/features/splash/presentation/splash_screen.dart
    - website/content/components/screen.mdx (untracked owner page, edited in place, not committed)
decisions:
  - "Owner decision of 2026-11-07: the minimum startup sequence (about 1.75 s) supersedes the Phase 10 line that the app exits as soon as it is usable. It never waits for sky data, weather, zones or the warm-up, and a failure never exits."
  - "On a first-ever launch the sequence plays after Terms (Terms precedence unchanged)."
---

# Phase quick-261107-vnt Plan 09: Startup sequence wired into the router Summary

A cold start with accepted Terms now shows the startup route from the first Flutter frame, plays the plan 08 AstrStartup sequence, and only then fades into Home; the router leaves `/splash` only when startup is usable AND a kept-alive session flag says the sequence has finished.

**Owner decision restated.** The minimum sequence (about 1.75 seconds after the first frame) supersedes the earlier Phase 10 line that the app must exit as soon as it is usable. It still never waits for sky data, weather, zones or the smart-launch warm-up, and a failure never exits. On a first-ever launch the sequence plays after the Terms, because Terms precedence is unchanged.

## What was done

**Task 1, documents first (commit 2efdcae).** `docs/runtime-contracts.md` (Startup and readiness, Routing) and `website/content/offline.mdx` describe the sequence contract, the routing order with the finished flag, the 300 ms Home fade (none under reduced motion), the plain-ground native launch screen and the owner decision. `website/content/components/screen.mdx` (app-side paragraph rewritten, `SourceExcerpt` of `StartupIntroNotifier` added) is edited in place but untracked, as in plans 02, 03 and 08. The manifest lists `startup_intro_provider.dart` (my one line staged from a HEAD blob; the file also carries owner hunks).

**Task 2, logic and route (commit 0885416).**
- `StartupIntroNotifier` / `startupIntroProvider`: plain `NotifierProvider<StartupIntroNotifier, bool>`, no codegen (so no new generated file), starts false, `finish()` sets true, no reset.
- `SplashScreen`: optional `ready` and `onFinished`, forwarded to `AstrStartup`; the bootstrap host passes neither and plays and holds as before.
- `app_router.dart`: new `ref.listen` on `startupIntroProvider` asks for a redirect; redirect order is Terms first, then `/splash` while not usable or flag false, then `/splash` and `/tos` go to `/`; the `/splash` route passes `ready: startup.usable` and `onFinished: ...finish`; `StatefulShellRoute.indexedStack` gets a `pageBuilder` returning a `CustomTransitionPage` with a `FadeTransition`, 300 ms (the same literal the nav bar and glass use), `Duration.zero` when `MediaQuery.maybeDisableAnimationsOf` is true; no reverse transition. Router is still built once, `bootstrap.dart` untouched, `app_router.g.dart` still valid.
- Tests first/updated: `startup_intro_provider_test.dart` (new), `splash_screen_test.dart` (ready/onFinished pass-through with 1600/2000 ms checks, bootstrap-style plays and holds, failure never finishes; guard test now also scans the new provider file), `startup_routing_test.dart` (existing cases moved to the longer settle).

**Task 3, end to end and gates.** The five end-to-end cases are in `startup_routing_test.dart` (committed with Task 2 because they test the same wiring): usable from the first frame (startup route and logo on the first frame, no shell, still splash at 1700 ms, flag set between 1750 and 2000 ms, shell page transition 300 ms, then Home and startup gone); not usable (3000 ms still brand, star and real status, no shell; then usable, exit and Home); critical failure (error status shown, no spinner, no shell after 4 s); reduced motion (Home on the next frames, page transition `Duration.zero`); Terms first (then sequence before Home). Plus a no-replay case (`go('/splash')` after Home goes straight to `/`, no `AstrStartup`). Synced copies committed in ed9ef76.

**Collateral fix (commit 5a28561).** `test/navigation/navigation_test.dart` builds the real router with a usable startup and expected Home after about 1.3 s; it now pumps through the sequence (6 x 500 ms). Found by running the whole suite.

## Verification

- `flutter test test/app test/features/splash test/navigation test/core/design` (incl. `token_guard_test`, `token_mirror_test`, `bootstrap_test`): pass.
- Whole suite `flutter test`: 1378 passed, 12 skipped (the existing skips), 0 failed.
- `flutter analyze lib/features/splash lib/app test/features/splash test/app`: no errors or warnings; the remaining infos are in lines/files this plan did not change (existing `always_specify_types` in `app_router.dart` routes, `directives_ordering` at `startup_routing_test.dart:29`, smart-launch test).
- `bash .../261107-vnt-verify-website.sh`: all 8 steps passed ("all website gates passed"), 90 source copies match; only the existing Turbopack tracing warning on `web-source.ts`.
- Docs checks: `StartupIntroNotifier`, `1.75` and the manifest entry present.

## Deviations from Plan

**1. [Rule 3 - Blocking] `test/navigation/navigation_test.dart` updated** (not in `files_modified`): it expected Home before the sequence could have finished.

**2. [Note] Retry on the startup route.** The plan's third-task behaviour says the failure case shows the error status "with Retry". The router never passed `onRetry` (in-app startup has no critical step; `failed` comes only from bootstrap, whose host owns Retry), so the router test asserts the shared error status, no Home and no exit; Retry rendering with an `onRetry` stays covered in `splash_screen_test.dart`. I did not add a retry to the route.

**3. [Test finding] Timing windows.** With the fake clock the controller starts about one pump after the first frame, so the exit tests assert "not before 1750 ms and by 2000 ms" rather than exact milliseconds.

**4. [Scope] Untracked owner page.** `screen.mdx` is not committed (committing would add the owner's whole file); its excerpt rendered in the website build.

## Not run

A real cold start on a device or simulator, Red Mode and 200 percent text on the startup route, and watching the Home fade in a running app. Only fake-time widget tests exercised the sequence and the page transition. The Home fade runs over the already transparent startup page (the startup screen has faded out itself before `onFinished`), so the visual crossfade as designed ("screen fades out and Home fades in") is realised as startup fade-out then Home fade-in over the page ground; this was not seen on a device.

## Known Stubs

None.

## Threat Flags

None new. T-vnt-22 (never-finishing sequence): `onFinished` fires on every non-failure path including reduced motion; tests cover ready before the sequence, after it, and a never-usable start that keeps the status. T-vnt-23: Terms precedence unchanged and tested; the route never skips `/tos`. T-vnt-24: flag kept alive and never reset, router built once, no-replay test.

## Left unstaged / uncommitted

- `website/content/components/screen.mdx` (untracked owner page carrying this plan's edits).
- Owner hunks in `website/content/source/manifest.json` (dashboard file removals, `night_picker_sheet.dart`), plus the rest of the owner's tree: `.gitignore`, `android/gradle/wrapper/gradle-wrapper.properties`, `android/build/`, `docs/catalogue-spec.md`, `docs/next-steps.md`, `website/content/components*.mdx`, `graphs.mdx`, the deleted synced dashboard copies, `night_picker_sheet.dart` copy, `check-docs.mjs`, `styles.css`, `app-*.tsx`, `app-ui.css`, `graph-pill.tsx`, `playground.tsx`, `tokens.ts`, `docs-nav.ts`, `mdx-components.tsx`, other untracked component pages, and `.planning` files.

## Commits

- 2efdcae docs: startup and readiness with the sequence, flag and Home fade (runtime-contracts, offline.mdx, manifest line)
- 0885416 feat: router plays the startup sequence before Home and fades Home in (provider, splash, router, tests)
- ed9ef76 docs: synced source copies
- 5a28561 test: navigation shell test waits for the sequence

## Self-Check: PASSED

Files exist: `lib/features/splash/presentation/providers/startup_intro_provider.dart`, `test/features/splash/presentation/startup_intro_provider_test.dart`, `website/content/source/lib/features/splash/presentation/providers/startup_intro_provider.dart`. Commits 2efdcae, 0885416, ed9ef76, 5a28561 are in `git log`.
