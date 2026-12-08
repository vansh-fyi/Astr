---
phase: quick-261107-vnt
plan: "08"
subsystem: design-system / startup screen
tags: [startup, animation, reduced-motion, design-system, G-10-1]
gap_ids: [G-10-1]
requirements: [UX-02, DOC-01]
status: complete
commits: 3
plan_head_before: 5b13991eac38d8e6cf5d339ee769c4f1a42732aa
plan_head_after: 26f8ae27af49136a39c7ef291456baebd888d0ed
actuals:
  tokens: 14500
  tasks: 2
  commits: 3
key-files:
  created: []
  modified:
    - website/src/components/app/app-widgets.tsx
    - website/src/components/app/app-ui.css
    - website/content/flutter/astr_screen.dart
    - lib/core/design/astr_screen.dart
    - test/core/design/astr_screen_test.dart
    - website/content/components/screen.mdx (untracked owner page, edited in place, not committed)
    - website/src/components/app/component-playgrounds.tsx (untracked owner file, edited in place, not committed)
decisions:
  - "Timeline and dip depth are proposals for owner review (screen.mdx table); the sequence supersedes two lines of 10-UI-SPEC S1 (no spring or bounce, no minimum splash time)"
---

# Phase quick-261107-vnt Plan 08: Startup brand sequence Summary

The startup screen now plays the owner's sequence on the site and in Flutter: the actual logo fades in, dips to the mark size and springs back with one easeOutBack overshoot while a deep space ring pulses out of it along the Mag ladder, the Astr wordmark fades in below, the star and real status show while the app is not ready, then the whole screen fades out only once the sequence has run and the caller says `ready`.

## What was done

**Start state.** The earlier rate-limited run had left uncommitted work. I inspected `git status` and `git diff` first. It was complete and correct for `app-widgets.tsx` (AppStartup with `ready`/`onFinished`, reduced-motion hook, staged order), `app-ui.css` (keyframes, ring, still class) and `component-playgrounds.tsx` (Replay, Ready, Still controls and `ready`/`onFinished` in the generated React and Flutter strings). I kept it, with one change: `@keyframes app-startup-ring-fade` is now a single line so the page's `CssExcerpt` (which cuts a rule at the first line ending in `}`) quotes the whole keyframes. `screen.mdx` had not been touched, and no `lib/` or `test/` file was modified. No owner change was discarded.

**Task 1, site first (commit 699e36d plus uncommitted untracked pages).**
- `screen.mdx`: Startup section rewritten in the owner's words; timeline table (window, what moves, token and source); `ready` and `onFinished` API rows; token rows (dip `AstrSize.mark`, ring `markLarge` to `w233` stroke `f2` `AstrRoles.accent` `Mag.m2` to `m10`, spring curve, durations); the supersession of the two 10-UI-SPEC lines stated; CSS excerpt selectors and the Dart excerpt (adds `AstrStartupRingPainter`) updated; the wiring paragraph says the app side is a later plan.
- `app-widgets.tsx` and `app-ui.css`: committed as my hunks only (built with `git apply --cached` from a filtered diff). React `AppStartup` and the CSS keyframes run the same order as Flutter, with `.is-still` and `prefers-reduced-motion` showing the final brand with no ring and no fade.

**Task 2, Flutter (commits f9b2fdb website canonical, 26f8ae27 app mirror and tests).**
- `AstrStartup` gained `ready` (default false) and `onFinished`. One 1450 ms `_run` controller drives logo fade (0 to 300), logo scale (`TweenSequence`: hold, easeOut dip to `AstrSize.mark / AstrSize.markLarge`, easeOutBack back, hold), wordmark fade (450 to 750), star and status fade-in (750 to 1050) and the ring (450 to 1450). A 300 ms `_out` controller fades the whole screen with a `FadeTransition` and calls `onFinished` once. The exit starts when `_run` completes and `ready` is true, or when `ready` turns true later.
- New public `AstrStartupRingPainter` draws one stroked circle (`AstrSpace.f2`, `AstrRoles.accent` at the Mag ladder value: m2 down to m10 then transparent in nine equal segments), diameter from `markLarge` to `w233` with easeOut, not painted before 450 ms or from 1450 ms.
- Reduced motion: controllers set to end values, no ring, star holds, a ready app finishes on the next frame with no fade. A failure replaces the star and status, never exits, and brings the screen back if it arrives mid-exit.
- Mirror made with `cp` and confirmed with `cmp` (identical).

## Proposals for owner review

The timeline in `screen.mdx` is a proposal: logo in 0 to 300 ms, dip 300 to 450 ms (to `AstrSize.mark`, 55 over 89, 0.618), spring back 450 to 1050 ms with one overshoot, ring 450 to 1450 ms, wordmark 450 to 750 ms, star and status from 750 ms, exit 300 ms after 1450 ms and ready, earliest end 1750 ms. The 150 ms dip and 600 ms spring lengths and the 55-over-89 dip depth are my derivations (half and double of the 300 ms feedback fade and the golden major) and are marked as proposals in the page. Everything else uses documented tokens. This sequence supersedes the "no spring, bounce" and "no minimum splash time" lines of 10-UI-SPEC S1, stated on the page.

## Deviations from Plan

**1. [Rule 3 - Blocking] Single-line ring-fade keyframes.** The page's `CssExcerpt` reader cuts a rule at the first line ending in `}`, so the multi-line `@keyframes app-startup-ring-fade` could not be quoted whole. Rewrote it as one line (same stops).

**2. [Addition] Star and status give way once ready.** The plan says the star and status "show while the app is not ready". Both the CSS (`.is-ready .app-startup-wait`) and Flutter (`AnimatedOpacity`, 300 ms) fade them out when `ready` is true, so the brand alone fades out. Documented in the page.

**3. [Test finding] Fake-clock timing windows.** The fake clock starts the controllers about 1 ms after the first frame and `onFinished` follows the final frame of the fade, so exit tests assert windows (not before 1745 ms, done by 1765 ms) rather than exact milliseconds. Real devices have no such issue; it is within one frame of "1750 ms at the earliest".

**4. [Scope] Untracked owner pages not committed.** `screen.mdx` and `component-playgrounds.tsx` carry this plan's edits in the working tree only (as in plans 02 and 03). Committing them would add the owner's whole files.

## Verification

- `npm --prefix website exec -- tsc --noEmit`, `npm --prefix website run lint`: pass.
- CSS braces balance; `app-startup-ring` present; `onFinished` in screen.mdx and app-widgets.tsx: pass.
- `cmp website/content/flutter/astr_screen.dart lib/core/design/astr_screen.dart`: identical.
- `flutter analyze lib/core/design`: no issues in `astr_screen.dart` (the remaining infos are in untouched files, as before).
- `flutter test test/core/design test/features/splash test/app/bootstrap_test.dart`: 261 passed (includes `token_guard_test`, `token_mirror_test`, and 30 tests in `astr_screen_test.dart`, the startup group rewritten for the sequence).
- `bash .planning/quick/261107-vnt-fix-phase-10-uat-gaps-g-10-1-g-10-10-des/261107-vnt-verify-website.sh`: all 8 steps pass (tsc, lint, sync and sync --check, webpack build, turbo build, check, check --http prod). Run twice, the second after adding `AstrStartupRingPainter` to the page's Dart excerpt. The only build output is the existing Turbopack tracing warning about `web-source.ts`.

**Not run:** watching the animation in a browser (desktop and narrow), on a device, in Red Mode or with reduced motion on a device. Only fake-time widget tests exercised the Flutter timing, and the React/CSS timing was not observed. Existing callers `SplashScreen` and `BootstrapHost` compile unchanged (optional parameters) and their tests pass; the app does not pass `ready` or `onFinished` yet (plan 09).

## Known Stubs

None.

## Threat Flags

None new. T-vnt-19: exit requires ready and the finished sequence, a failure never exits, tests cover ready before, during and after the sequence and a mid-exit failure. T-vnt-20: tests assert the logo is never wrapped in `ColorFiltered`/`RotationTransition` and the `Image` has no colour or blend. T-vnt-21: only my hunks staged; mirror verified with `cmp`.

## Commits

- 699e36d website: startup choreography on the site (AppStartup, keyframes, ring, still) - my hunks of `app-widgets.tsx` and `app-ui.css`
- f9b2fdb website: canonical `astr_screen.dart` AstrStartup sequence
- 26f8ae2 app: mirror and tests

## Left unstaged / uncommitted

- `website/content/components/screen.mdx` and `website/src/components/app/component-playgrounds.tsx` (untracked owner files carrying this plan's edits).
- Owner hunks left in `website/src/components/app/app-ui.css` and `app-widgets.tsx` (AppPill/AppRatingBars/AppSpinner swaps, legend, rating width, pulse opacity and others), plus the rest of the owner's tree as listed in plan 07: `.gitignore`, `android/gradle/wrapper/gradle-wrapper.properties`, `android/build/`, `docs/*`, `app-feedback.tsx`, `app-foundations.tsx`, `app-graphs.tsx`, `app-icons.tsx`, `app-object-graph.tsx`, `graph-pill.tsx`, `playground.tsx`, `tokens.ts`, `styles.css`, `docs-nav.ts`, `mdx-components.tsx`, `check-docs.mjs`, `manifest.json`, other component pages and untracked pages, and `.planning` files.

## Self-Check: PASSED

Files exist: `/Users/hp/Desktop/Work/Repositories/Astr/website/content/flutter/astr_screen.dart`, `/Users/hp/Desktop/Work/Repositories/Astr/lib/core/design/astr_screen.dart`, `/Users/hp/Desktop/Work/Repositories/Astr/test/core/design/astr_screen_test.dart`. Commits 699e36d, f9b2fdb, 26f8ae2 are in `git log`.
