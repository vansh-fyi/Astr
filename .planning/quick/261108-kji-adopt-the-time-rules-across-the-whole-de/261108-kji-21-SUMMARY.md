---
phase: quick-261108-kji
plan: "21"
subsystem: design-system-flutter
tags: [flutter, startup, handoff, time-ladder, D-01, D-02]
requires: ["20"]
provides:
  - Flutter AstrStartup on the Time ladder (mark with no container, ring, wordmark at step 2 with a real f21 pull-up, Moffat glow in deep space 900 on space grey 950, no loader, status at step -2), with onLeaving
  - AstrStartupHandoff, the documented Flutter composition of the hand-off (dimmed Home with the Dialog scrim colour and the centred logo spinner)
  - AstrSpinnerShape.star removed (A-15 amended); no consumer remains
affects: [website/content/flutter, lib/core/design, lib/app/bootstrap.dart, lib/features/splash, website/content/components/screen.mdx, website/content/components/spinner.mdx, website/content/time.mdx]
key-files:
  modified:
    - website/content/flutter/astr_screen.dart
    - lib/core/design/astr_screen.dart
    - website/content/flutter/astr_widgets.dart
    - lib/core/design/astr_widgets.dart
    - test/core/design/astr_screen_test.dart
    - test/core/design/astr_widgets_test.dart
    - test/app/bootstrap_test.dart
    - test/app/router/startup_routing_test.dart
    - test/features/splash/presentation/splash_screen_test.dart
    - test/navigation/navigation_test.dart
    - lib/app/bootstrap.dart
    - lib/features/splash/presentation/splash_screen.dart
    - website/content/components/screen.mdx
    - website/content/components/spinner.mdx
    - website/content/time.mdx
    - website/src/components/app/component-playgrounds.tsx
    - website/content/source/lib/app/bootstrap.dart
    - website/content/source/lib/features/splash/presentation/splash_screen.dart
decisions:
  - "Status follows the web and the signed map (M-019, M-020), not the plan text: it starts at 912 ms after the wordmark (opaque at 1320 ms) and gives way over f55 on orbitIn when ready"
  - "The f21 pull-up is a private render object (RenderShiftedBox) that really shortens the wordmark box; Padding cannot take a negative value"
  - "onLeaving is called after the frame (post-frame callback) so a caller may set state in it even when ready arrives during a build"
  - "AstrStartupHandoff keeps the dimmed Home and the logo spinner after the startup has finished, as the web StartupHandoff does; the caller replaces it"
  - "Star removal also removes its five tests; the star's only consumer was AstrStartup"
  - "The two default logo parameters move to assets/icons/astr/astr-mark.png (owner decision applied)"
status: complete
requirements: [D-01, D-02, D-04]
commits: 2
plan_head_before: 442c730fb288c58da2abd758255dfdb5802668db
plan_head_after: 8dce6efb184dce694d7a614388c38d99b9e7162a
---

# Phase quick-261108-kji Plan 21: Flutter AstrStartup on the Time ladder Summary

`AstrStartup` is now the Flutter mirror of the web `AppStartup`: the mark with no container, the ring and the wordmark over the Moffat glow with no loader, the whole timeline built from `AstrTime` and `AstrCurves` (introduction 1752 ms, exit f55 on orbitInOut, 2160 ms at the earliest), with `onLeaving`; `AstrStartupHandoff` composes the dimmed Home and the logo spinner as the startup leaves; the star spinner shape is gone.

## What was built

- **AstrStartup** (`astr_screen.dart`): `Image` of the caller's logo at `AstrSize.markLarge` with no clip, radius or decoration; wordmark `AstrText.display(2)` under an f3 gap and an f21 pull-up (`_AstrPullUp`, a render object that shortens the box so the status and the centring below follow); background `ColoredBox(spaceGrey[950])` holding `AstrGradients.moffat(deepSpace[900])` at full strength; status `AstrType.style(-2)` at weight 400 in `AstrRoles.muted`; failure replaces it with the shared `AstrStatus` and never exits. Timeline: sequence controller f55 + f21 + f89 + f55; logo fade f55 orbitOut; dip over f21 orbitOut to 55/89; release over f89 on `AstrCurves.spring` (peak 1.104); ring from 504 ms over f89 on orbitOut with a linear Mag fade; wordmark fade f55 at 504; status fade f55 at 912; exit controller f55 on orbitInOut. `onLeaving` once as the exit starts (also under reduced motion). Reduced motion: final brand at once, no ring, a ready app finishes on the next frame.
- **AstrStartupHandoff**: `home` under the startup; on `onLeaving` the scrim (`AstrRoles.fill`, the AstrDialog barrier colour) with `AstrSpinner(shape: logo)` centred, faded in over f55 on orbitInOut by a `TweenAnimationBuilder`; the startup is removed at `onFinished`. No scrim prop on the spinner (A-16).
- **Star removal** (A-15 amended): `AstrSpinnerShape.star`, its build branch and its docs removed from `astr_widgets.dart` (both copies), and its five tests from `astr_widgets_test.dart`. Grep of lib, test and website shows no remaining consumer.
- **Consumer tests** (not weakened; each claim kept, numbers from `AstrTime`): `bootstrap_test.dart` (no spinner while loading), `splash_screen_test.dart` (no star, new logo asset, finish no earlier than introduction plus exit, split at the boundary), `startup_routing_test.dart` (flag set between 2160 and 2360 ms, settle from the sums, Home transition still 300 ms, no loader while holding), `navigation_test.dart` (pump built from the sum plus Home fade plus margin).
- **Screen-adjacent edit for the owner** (applied on the owner's instruction): the default `logo` parameter in `lib/app/bootstrap.dart` and `lib/features/splash/presentation/splash_screen.dart` changed from `assets/favicon/Icon.png` to `assets/icons/astr/astr-mark.png` (the transparent mark from plan 20), because AstrStartup no longer clips the logo and the square icon would otherwise show as a square. No other screen or router change; the router's 300 ms Home transition is untouched. One stale doc comment remains in `splash_screen.dart` ("the star") and was left unedited under "no other screen change".
- **Website pages** (separate commit): `screen.mdx` (startup note, implementation paragraph, API rows, token rows now say Flutter mirrors it; `AstrStartupHandoff` row and excerpt symbol added; states that the app's startup route does not compose the hand-off yet), `spinner.mdx` (no star in Flutter, rows updated), `time.mdx` (the "Flutter app today" column became a Flutter column with Dart tokens, the adoption table and list now say what was done), the startup playground's Flutter tab (mark and `onLeaving`), and the two synced source copies.
- `motion/after21.md` records each startup row beside its Dart line and test.

## Commits

- App: `66fa243` feat(design): AstrStartup is the Time ladder sequence ... plus onLeaving and the hand-off (kji 213/24), 12 paths (the plan listed 7; the star removal and the two default-logo lines add `astr_widgets.dart` x2, `astr_widgets_test.dart`, `bootstrap.dart`, `splash_screen.dart`)
- Website: `8dce6ef` docs(website): Screen, Spinner and Time pages state the Flutter startup, hand-off and logo-only spinner as mirrored (kji 214/24), 6 paths

## Verification

- `cmp` website/content/flutter vs lib/core/design: `astr_screen.dart` and `astr_widgets.dart` identical; `token_mirror_test` green in the gate.
- `guards.py dart-motion` on `astr_screen.dart` (both copies) and `astr_widgets.dart`: ok, 0 marked exceptions.
- `flutter test test/core/design/astr_screen_test.dart`: 38 passed (startup group rewritten on fake time with `AstrTime` sums; new `AstrStartupHandoff` group). Four consumer files plus `test/core/design`: 320 passed.
- Flutter gate, before the commit (`/tmp` scratch log): 1355 analyzer findings (baseline 1355), 1445 run, 1445 passed, 12 skipped, 0 failing (baseline 1441 passing). After the commit, `post.sh flutter t213` (log `baseline/gate-t213.txt`): gate ok, Flutter tree clean, owner-check ok.
- Website gate, `post.sh web t214` (log `baseline/gate-t214.txt`): `RESULT: all website gates passed`, all ten steps ran (tsc, lint, guarded sync, sync --check, static check, webpack build, turbopack build and `check --http prod` in the scratch copy, owner dev server on 3001 untouched), zero NOT RUN; owner-check ok. Page-timing guard on screen.mdx and spinner.mdx: ok.
- Disk free: 13 GiB before and after (floors 9 and 3).
- Dart-motion guard counts: 0 marked exceptions in each of the three files checked.

## Deviations from Plan

- **[Plan text vs signed map] Status timing and the ready fade.** The plan said the status fades with the wordmark and the ready-driven fade is removed. The signed map (M-019, M-020) and the web do otherwise; the owner asked for 1:1, so the status starts at 912 ms (opaque at 1320 ms) and gives way when ready (f55, orbitIn). Tests assert this.
- **[Rule 3 - scope] Star removal and the default logos touch more than the seven planned paths** (owner decisions A-15 amended and the logo default), so the app commit has 12 paths. All were listed in the instruction.
- **[Process] TDD order.** The implementation was written before the new tests; the old tests, which fail against the new behaviour, served as RED. The new tests were then written against the spec and all pass.
- **[Process] wip-save/wip-verify** were used between tasks (`t211`, `t212`, `t213`); everything was verified before `git add` and the plan ended committed.
- `flutter analyze` and `flutter test` ran `pub get` ("Got dependencies!"); pubspec and lockfile are unchanged.

## Known Stubs

None.

## Threat Flags

None. No network, auth or schema surface; no package was installed; pubspec untouched.

## Hand-off notes for the owner

- The app's startup route and `BootstrapHost` still draw `AstrStartup` alone and the router fades Home in over 300 ms; `AstrStartupHandoff` exists and is tested and documented but no screen composes it yet.
- The default logo is the transparent mark in both screens.
- `splash_screen.dart` still has a doc comment saying the failure replaces "the star"; it is stale and untouched.

## Self-Check: PASSED

- Files found: `lib/core/design/astr_screen.dart`, `lib/core/design/astr_widgets.dart`, `website/content/flutter/astr_screen.dart`, `test/core/design/astr_screen_test.dart`, `motion/after21.md`, `baseline/gate-t213.txt`, `baseline/gate-t214.txt`.
- Commits `66fa243` and `8dce6ef` are ancestors of HEAD; `git status -- lib test website assets` is empty; index empty.
