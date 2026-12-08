---
phase: quick-261108-kji
plan: "20"
subsystem: design-system-flutter
tags: [flutter, spinner, logo, D-01]
requires: ["19"]
provides:
  - Flutter AstrSpinnerShape.logo, the mirror of web AppSpinner shape logo (bare mark, rise f13, settle, one Y turn in f55, perspective w233, 2088 ms, still under reduced motion), with the mark as an image parameter
  - assets/icons/astr/astr-mark.png (the transparent mark)
  - Spinner page and playground Flutter tab say the logo shape is mirrored
affects: [website/content/flutter, lib/core/design, assets/icons/astr, website/content/components/spinner.mdx]
key-files:
  created:
    - assets/icons/astr/astr-mark.png
  modified:
    - website/content/flutter/astr_widgets.dart
    - lib/core/design/astr_widgets.dart
    - test/core/design/astr_widgets_test.dart
    - website/content/components/spinner.mdx
    - website/src/components/app/component-playgrounds.tsx
decisions:
  - "A-16: no scrim prop on the logo shape; Task 2 of the written plan (scrim and fade) is superseded and was not built"
  - "A-15 amended: the star shape and its consumers are left working here; removal belongs to plan 21"
  - "The mark is the `logo` ImageProvider parameter (asserted non-null for the logo shape); the component names no asset"
  - "assets/icons/astr/ is already declared as a directory in pubspec.yaml, so pubspec is untouched"
  - "Perspective entry is -1/AstrLayout.w233, the sign of CSS perspective(d) with z toward the viewer"
status: complete
requirements: [D-01, D-02, D-04]
commits: 2
plan_head_before: 4c71a0877db0b02ce3021e1490b6a30ca988c0c4
plan_head_after: 442c730fb288c58da2abd758255dfdb5802668db
---

# Phase quick-261108-kji Plan 20: Flutter logo spinner shape Summary

`AstrSpinnerShape.logo` mirrors the web logo loader: the bare mark rises `AstrSpace.f13` and settles back (each `AstrTime.f89` on `AstrCurves.orbitInOut`), then turns once about the vertical axis in `AstrTime.f55` under a perspective of `AstrLayout.w233`; 2088 ms, repeating, still under reduced motion.

## What was built

- `AstrSpinner` gets a `logo` `ImageProvider?` parameter (assert: required for the logo shape) and the new shape. One controller, whose period follows the shape (f89 for ring and star, `f89 x 2 + f55` for logo, updated in `didUpdateWidget`). The rise is a `TweenSequence` weighted by the ladder milliseconds (840, 840, 408, so the web's 40.23 and 80.46 percent offsets), the angle a second sequence (rest for 2 x f89, then 0 to 2 pi over f55 on `orbitInOut`). The build is a `Transform.translate` over a perspective `Transform` around the `SizedBox.square(AstrSize.mark)` holding an `Image`: no clip, no decoration, no container. Named Loading like the other shapes.
- Ring and star are untouched in behaviour (their existing tests pass unchanged).
- The transparent mark was copied from `website/public/astr-mark.png` to `assets/icons/astr/astr-mark.png` (byte identical, `cmp` ok; `assets/icons/astr/logo.png` untouched). `pubspec.yaml` already declares `assets/icons/astr/` as a directory, so no pubspec edit.
- 11 widget tests (group "logo shape"): size, bareness (no clip, decoration, container, painter, icon, RotationTransition), the mark image, the assertion, rest at 0 ms with perspective `-1/w233`, the rise against the curve at 1/2, 3/4 and the end of f89, the settle, the turn (quarter point against the curve, half a turn back to front, vertical untouched, no rise while turning), the 2088 ms cycle repeating with no pause, reduced motion (still, no running animation, settles), stopping when reduced motion is switched on, period follows a shape change ring -> logo -> ring, name under the red overlay.
- Spinner page (`spinner.mdx`): the Dart-tab paragraph, the API rows, the token rows and the Timing note now say the logo shape is mirrored; the playground Flutter tab passes the logo image. The statements that Flutter still has the star until its consumers move are kept for plan 21.

## Commits

- App: `9d8b45d` feat(design): AstrSpinner logo shape, the mark rises, settles and turns (kji 201/24) — `website/content/flutter/astr_widgets.dart`, `lib/core/design/astr_widgets.dart`, `test/core/design/astr_widgets_test.dart`, `assets/icons/astr/astr-mark.png`
- Website: `442c730` docs(website): the Spinner page documents the Flutter logo shape as mirrored (kji 202/24) — `website/content/components/spinner.mdx`, `website/src/components/app/component-playgrounds.tsx`

## Verification

- `cmp website/content/flutter/astr_widgets.dart lib/core/design/astr_widgets.dart`: identical.
- `guards.py dart-motion` on both files: ok, 0 marked exceptions (no raw duration, curve or number).
- `flutter test test/core/design/astr_widgets_test.dart`: 75 passed. RED run before the implementation failed to compile (no `logo`), as intended.
- Flutter gate (`post.sh flutter t201`, log `baseline/gate-t201.txt`): 1355 analyzer findings (baseline 1355, no new); tests 1441 run, 1441 passed, 12 skipped, 0 failing (baseline 1430 passing + 11 new); Flutter tree clean after commit; owner-check ok.
- Website gate (`post.sh web t202`, log `baseline/gate-t202.txt`): `RESULT: all website gates passed`, all ten steps ran (tsc, lint, sync, sync --check, static check, webpack build, turbopack build, `check --http prod` in the scratch copy, owner dev server untouched), no NOT RUN; owner-check ok.
- Disk free 13 GiB before and after.

## Deviations from Plan

- [Orchestrator revision] Plan 20 ends committed and green; the plan text's uncommitted-between-plans state was not used.
- [Owner decision A-16] Task 2 (scrim prop and fade) was not built: the logo shape has no scrim prop. The hand-off (dimmed Home plus the centred logo loader) belongs to plan 21. `motion/after20.md` was not written (it recorded the scrim); the web-rule to Dart-line mapping is in this summary and in the Spinner page.
- [Owner decision A-15] The Flutter star shape and its consumers were left in place; plan 21 removes them.
- Commit subject ids: the app commit uses `kji 201/24` as planned; the website commit uses `kji 202/24` (the plan's 202 was the scrim commit, which does not exist).

## Known Stubs

None.

## Threat Flags

None. No network, auth or schema surface; the logo is a caller-supplied image provider, no install ran, pubspec untouched.

## Self-Check: PASSED

- `assets/icons/astr/astr-mark.png`, `lib/core/design/astr_widgets.dart`, `test/core/design/astr_widgets_test.dart`: found. Commits `9d8b45d` and `442c730` are ancestors of HEAD. `git status -- lib test website assets` empty.
