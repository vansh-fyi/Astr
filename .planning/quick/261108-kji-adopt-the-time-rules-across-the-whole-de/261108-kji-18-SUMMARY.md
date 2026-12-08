---
phase: quick-261108-kji
plan: "18"
subsystem: design-system-flutter
tags: [motion, time-ladder, flutter, toast, spinner, cloud-bar, graph-pulse]
requires: ["17"]
provides:
  - Flutter toast entrance, graph NOW pulse, cloud bar fill and spinner turn on AstrTime and AstrCurves
affects: [website/content/flutter, lib/core/design, website/content/components]
key-files:
  modified:
    - website/content/flutter/astr_feedback.dart
    - lib/core/design/astr_feedback.dart
    - website/content/flutter/astr_graph.dart
    - lib/core/design/astr_graph.dart
    - website/content/flutter/astr_widgets.dart
    - lib/core/design/astr_widgets.dart
    - test/core/design/astr_feedback_test.dart
    - test/core/design/astr_graph_test.dart
    - test/core/design/astr_widgets_test.dart
    - website/content/components/{toast,cloud-bar,spinner,conditions-graph,cloud-cover-graph,object-graph,graph-primitives}.mdx
decisions:
  - "A-06/A-07/A-08/A-09/A-13 applied as signed; ring replaced by a painted ring (A-07)"
status: complete
requirements: [D-02, D-04]
commits: 3
plan_head_before: 62cf6f1f346d72ceff9e349874fe5e782e78ac01
plan_head_after: 263ac3ded7445f14a296ffb5d2196caebdcef2a9
actuals:
  tokens: 45000
  tasks: 3
  commits: 3
---

# Phase quick-261108-kji Plan 18: Flutter feedback, graph and widgets motion Summary

The Flutter toast entrance, the NOW pulse, the cloud bar fill and the ring and star spinner turn now use `AstrTime` and `AstrCurves` with the step, curve and period of their signed map rows, matching what plan 09 did on the web.

## Per map row

- **M-011 toast entrance:** `AstrTime.f21` on `AstrCurves.orbitOut` (was 300 ms easeOutCubic). Reduced motion now shows the toast at once: no fade and no slide (before, only the slide was removed). The expiry (3 s, 5 s) keeps its numbers, each line with a `motion-allow:` marker (A-13).
- **M-008 cloud bar fill:** `AstrTime.f55`, `AstrCurves.orbitOut` (was 1 s easeOutCubic); zero under reduced motion.
- **M-009 spinner turn:** one turn per `AstrTime.f89` on `AstrCurves.linear` for ring and star (was 1 s for the star and the framework's own pace for the ring). The ring is now painted (`_AstrRingPainter`: f2 stroke, accent, open quarter on the right) and rotated, replacing `CircularProgressIndicator` (A-07). Reduced motion: no animation, resting angle. The star shape was left as is apart from its period.
- **M-010 NOW pulse:** `AstrGraph.pulsePeriod = AstrTime.f144`; the value eases on `AstrCurves.orbitInOut` over the two keyframe spans (peak at 55 percent). No 1:2:4 partners (A-08).

## Commits

| Commit | Hash | Paths |
| --- | --- | --- |
| app: toast | `077995b` | astr_feedback.dart (website copy and mirror), astr_feedback_test.dart |
| app: graph, widgets | `0d2ad3b` | astr_graph.dart and astr_widgets.dart (copies and mirrors), their two tests |
| website: pages | `263ac3d` | toast, cloud-bar, spinner, conditions-graph, cloud-cover-graph, object-graph, graph-primitives pages |

## Verification

- `cmp` website copy vs `lib/core/design/` identical for astr_feedback, astr_graph, astr_widgets.
- `dart-motion` guard: astr_feedback 4 marked exceptions (the two expiry lines, two patterns each), astr_graph 0, astr_widgets 0; no finding.
- Flutter gate (baseline 1355 analyzer findings, 1409 passing, 12 skipped): after commit 1 1355 / 1411 passed / 12 skipped / 0 failing; after commit 2 1355 / 1416 passed / 12 skipped / 0 failing (a first run failed with 4 new `avoid_redundant_argument_values` infos in my new tests; fixed and the commit amended before any later work); final run after all commits 1355 / 1416 / 12 / 0.
- Website gate after the page edits (before the website commit): all 10 steps passed, zero NOT RUN, scratch copy used; owner's dev server and `.next` untouched.
- `git status -- lib test website` empty after the last commit; index empty.

## Deviations from Plan

**1. [Rule 2 - Missing critical functionality] Pulse follows the web's two keyframe spans.** Found during Task 2. The Dart pulse was a one way 0 to 1 sawtooth that snapped back; the web keyframes (0, 55, 100 percent) grow and return, each span on the orbit curve. Applying the curve to a sawtooth would not have matched the web row, so `AstrGraph.pulseFraction` and `pulsePeak` were added and used by `AstrGraphPulse`. The builder contract (0 to 1, 0 at rest) is unchanged.

**2. [Rule 3 - Blocking] Painted ring.** The plan's tests need the ring on a ladder period; the framework indicator cannot take one. A-07 (accepted) already calls for the painted ring, so no checkpoint was raised. The old tests of `CircularProgressIndicator` were rewritten.

**3. [Process] RED first not strictly observed.** Tests and code for the toast were written together, then run; all new tests assert ladder values and passed on the first run after the change. The new assertions would fail against the old values (300 ms, 1 s, 2 s).

**4. [Process] Amended my own commit** `0d2ad3b` once (lint fix in my new test) before the gate; nothing else was rewritten, nothing pushed.

Also: the "Task 3" gate runs used ids t181, t182, t183 (website), t184 (final Flutter) rather than t181..t183 as the plan names them.

## Known Stubs

None.

## Threat Flags

None. No new network, auth or file surface.

## Not done

- The Spinner page's logo rows and the star shape remain "not yet mirrored" or "to be removed" (plans 20 and 21).
- The hover and press behaviour of nothing here changed; no on-device visual check was made (no emulator run); the painted ring's look was verified by a paint assertion (arc, accent, f2 stroke), not by eye.

## Self-Check: PASSED

Commits 077995b, 0d2ad3b, 263ac3d are ancestors of HEAD; the nine Dart paths and seven pages exist; the `after18.md` record exists.
