---
phase: quick-261108-kji
plan: "17"
subsystem: design-system-dart
tags: [d-02, d-04, time, flutter, glass, list, nav]
requires: ["16"]
provides:
  - "astr_glass.dart, astr_list.dart, astr_nav.dart animate on AstrTime and AstrCurves (no raw duration or curve)"
  - "AstrPressState.moveDuration (f13, zero when still) and glowDuration (f21, kept under reduced motion) replace duration"
status: complete
commits: 3
plan_head_before: ec572bd1032bff5c37245608fef9bc4e86e4bc88
plan_head_after: 62cf6f1f346d72ceff9e349874fe5e782e78ac01
key-files:
  modified:
    - website/content/flutter/astr_glass.dart
    - lib/core/design/astr_glass.dart
    - website/content/flutter/astr_list.dart
    - lib/core/design/astr_list.dart
    - website/content/flutter/astr_nav.dart
    - lib/core/design/astr_nav.dart
    - test/core/design/astr_glass_test.dart
    - test/core/design/astr_list_test.dart
    - test/core/design/astr_nav_test.dart
    - website/content/components/toggle.mdx
    - website/content/components/nav-bar.mdx
    - website/content/components/pressable.mdx
actuals:
  tokens: 45000
  tasks: 3
  commits: 3
---

# Phase quick-261108-kji Plan 17: Flutter glass, list and nav on the Time ladder Summary

The Flutter glass tile, button, toggle, list row and nav tab label now take their steps and curves from `AstrTime` and `AstrCurves` as the signed motion map says, the same as their web twins of plan 08.

## Commits

| Hash | Kind | What |
| --- | --- | --- |
| `2914c25` | app | glass components (3 paths) |
| `a4b3672` | app | list row and nav bar (8 paths, see deviations) |
| `62cf6f1` | website | Toggle, Nav bar and Pressable pages state the Flutter timing now (3 paths) |

## Per map row

- M-001/M-003: lift and squeeze take `AstrPressState.moveDuration` (`AstrTime.f13`, zero when `still`) on `AstrCurves.orbitOut`; press and release are symmetric, no spring (A-01, A-03). The 100 and 400 ms constants and the `duration` getter are gone.
- M-002: glow, border and fill take `glowDuration` (`AstrTime.f21`, `orbitOut`), also under reduced motion (A-02), for the tile, button and list row. A list row with no callback stays at `Duration.zero`.
- M-004: toggle thumb `AstrTime.f21`, `AstrTime.f13` when compact, `orbitInOut`, zero under reduced motion (A-04).
- M-005: toggle track colour and glow `AstrTime.f21`, `orbitOut`, kept under reduced motion.
- M-007: nav tab label (colour and glow shadows) `AstrTime.f21`, `orbitOut`, kept under reduced motion (A-02, A-09).
- M-006 (text field): not applied, A-05 (web only; the Dart field keeps the framework border, no explicit duration).

## Verification

- cmp of the three mirrors: identical. `dart-motion` guard on all three files: `ok: 0 marked exception(s)`.
- Flutter gate (baseline 1355 findings, 1394 passing): after commit 1: 1355 findings, 1402 passed, 12 skipped, 0 failing; after commit 2: 1355, 1409 passed, 0 failing; final run (t174): 1355, 1409 passed, 12 skipped, 0 failing. No new finding. Flutter tree clean after each commit. Each gate ran first uncommitted (before the commit) and again after it.
- Website gate (scratch copy, all ten steps, port 3107, owner server and `.next` untouched), run after the pages were edited: `RESULT: all website gates passed`, zero NOT RUN.
- Tests added: 8 in astr_glass_test, 4 in astr_list_test, 3 in astr_nav_test; each asserts the ladder duration and curve on the animated widget and pumps across it (squeeze landing within f13 both ways, glow within f21, toggle thumb travel 21 or 13 units, nav label lit within f21).
- Disk 12 GiB free throughout (floors 8 and 2). token_mirror_test green.

## Deviations from Plan

**1. [Rule 3 - Blocking] Glass commit alone broke the list row**
- **Found during:** Task 1 gate. `astr_list.dart` read `state.duration`, which the glass commit removed (3 analyzer errors, 26 failing tests).
- **Fix:** commit 1 kept a transitional `duration` getter (alias of `glowDuration`); commit 2 moved the list row to `moveDuration`/`glowDuration` and deleted the alias. So commit 2 holds 8 paths (the plan said 6: it also includes `astr_glass.dart` and its mirror).
- **Commits:** `2914c25`, `a4b3672`.

**2. [Rule 2 - owner decision over plan text] Glow keeps its step under reduced motion**
- The plan text said `still` gives `Duration.zero`; the accepted A-02 and the Time rules keep colour and glow feedback under reduced motion (as the web does since plan 08). Movement (lift, squeeze, thumb travel) still gives zero. Tests assert both.

**3. Website pages updated in this plan (lead instruction)**
- The plan said page columns wait for plan 23; per the instruction, exactly the statements that became false were updated (Toggle motion row and reduced-motion note, Nav bar label note, Pressable getter list) in a separate website commit. Task ids for the gate: web `t173`, final Flutter `t174` (the helper needs `t<integer>`).

## Known remaining differences

- The Dart toggle thumb colour is a plain `Container` (not animated, as before); the web animates it at f21. Not named by a Dart id in the map, left alone.

## Known Stubs

None.

## Threat Flags

None.

## Self-Check: PASSED

Commits `2914c25`, `a4b3672`, `62cf6f1` are in HEAD; `after17.md` exists; the Flutter tree is clean; mirrors identical.
