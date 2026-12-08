---
phase: quick-261108-kji
plan: "19"
subsystem: design-system-flutter
tags: [flutter, cloud-bar, compact, D-01]
requires: ["18"]
provides:
  - Flutter AstrCloudBar compact, the mirror of web AppCloudBar compact, with widget tests
  - Cloud bar page documents the Flutter compact mirror
affects: [website/content/flutter, lib/core/design, website/content/components/cloud-bar.mdx]
key-files:
  modified:
    - website/content/flutter/astr_widgets.dart
    - lib/core/design/astr_widgets.dart
    - test/core/design/astr_widgets_test.dart
    - website/content/components/cloud-bar.mdx
    - website/src/components/app/app-widgets.tsx
decisions:
  - "Retry glyph is CupertinoIcons.arrow_counterclockwise (the Cupertino glyph of the web's replay shape)"
  - "No 55 hit area around the 34 Retry tile: it would overflow the 233 column; same as the web"
status: complete
requirements: [D-01, D-04]
commits: 3
plan_head_before: 263ac3ded7445f14a296ffb5d2196caebdcef2a9
plan_head_after: 4c71a0877db0b02ce3021e1490b6a30ca988c0c4
actuals:
  tokens: 30000
  tasks: 2
  commits: 3
---

# Phase quick-261108-kji Plan 19: Flutter AstrCloudBar compact Summary

`AstrCloudBar(compact: true)` now mirrors the web compact bar: the error says Unavailable with no info glyph, Retry is the small `AstrGlassTile` named Retry, and the label, text and tile share one non-wrapping line with f3 and f5 gaps.

## What was added

- `AstrCloudBar.compact` (default false) and a private `_AstrCompactCloudHead` (label capped so it never pushes the tile out, `Expanded`+`Align` trailing group, message `Flexible` with ellipsis, tile only with `onRetry`). The non-compact path is unchanged (all earlier tests pass untouched). A supplied `message` is ignored in compact; data and loading are unchanged.
- Glyph: `CupertinoIcons.arrow_counterclockwise` (see `motion/after19.md`).
- 14 widget tests in group `AstrCloudBar compact`.
- Cloud bar page: preview description, Flutter usage example, `compact` API row, Retry row note, a Compact group tokens row, `_AstrCompactCloudHead` in the Dart excerpt; the `AppCloudBar` compact comment no longer says "no Flutter mirror yet". It is still called a proposal.

## Commits

| Commit | Hash | Paths |
| --- | --- | --- |
| app: feature and tests | `9b1ed59` | astr_widgets.dart (website copy and mirror), astr_widgets_test.dart |
| app: edge-case tests | `9fb83fa` | astr_widgets_test.dart |
| website: page | `4c71a08` | cloud-bar.mdx, app-widgets.tsx (comment) |

## Verification

- `cmp` website/content/flutter/astr_widgets.dart vs lib/core/design/astr_widgets.dart: identical. `dart-motion` guard: 0 findings. Token guard test green.
- Flutter gate (baseline 1355 / 1416 / 12 skipped): after 9b1ed59 1355 / 1425 passed / 12 skipped / 0 failing; after 9fb83fa 1355 / 1430 / 12 / 0. `flutter test test/core/design` 269 passed.
- Website gate (scratch copy, owner dev server and `.next` untouched): all 10 steps passed, zero NOT RUN (run on the page edits before commit 4c71a08; the committed content is identical).
- `git status -- lib test website` empty after the last commit; index empty.

## Deviations from Plan

- **Hit area (plan Task 2, T-kji-53):** the plan asked for a test that the Retry tile keeps a 55 hit area. `AstrGlassTile` has no built-in 55 hit area (the web tile is 34 with none either), and wrapping it in `AstrHitTarget` adds 21 to the width, which overflows the 233 column. The tile stays 34, as on the web; tests cover its name, size, callback and edge taps instead. The binding "controls under 55 need a 55 hit area" rule is therefore not met for this tile; flagged for the owner (a fix needs a hit-test overhang in the shared tile, a separate change).
- Font note: the test font draws square glyphs, so the real fit of the words is asserted at 610 and 377 wide, and the 233 column asserts no overflow and the f3/f5 gaps; with Satoshi the web figure (fits with 0 px to spare) is the reference and was not re-measured in Flutter.
- The red_mode_components test does not render cloud bars; compact under the overlay is covered by a new test instead.

## Known Stubs

None.

## Self-Check: PASSED

Files and the three commits exist (`git log` 9b1ed59, 9fb83fa, 4c71a08); cmp identical; gates passed.
