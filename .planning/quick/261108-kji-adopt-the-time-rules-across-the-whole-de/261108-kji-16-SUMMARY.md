---
phase: quick-261108-kji
plan: "16"
subsystem: design-system-dart
tags: [d-02, d-04, time, flutter, mirror, check-docs]
requires: ["15"]
provides:
  - "AstrTime (f13..f144 Duration constants, times) and AstrCurves (orbitIn, orbitOut, orbitInOut, spring, springSoft, linear) in website/content/flutter/astr_time.dart, mirrored byte for byte into lib/core/design/"
  - "AstrSpringCurve, a Curve over evenly spaced samples with linear interpolation"
  - "astr_time_test.dart (values and drift against time-fit.json), token_mirror_test covers 'time'"
  - "check-docs.mjs timeDartChecks: Dart time tokens compared with scale.css and time-fit.json"
status: complete
commits: 4
plan_head_before: 241304e1f381a97d8265f027f73b751674d0450e
plan_head_after: ec572bd1032bff5c37245608fef9bc4e86e4bc88
key-files:
  created:
    - website/content/flutter/astr_time.dart
    - lib/core/design/astr_time.dart
    - test/core/design/astr_time_test.dart
  modified:
    - test/core/design/token_mirror_test.dart
    - website/scripts/check-docs.mjs
actuals:
  tokens: 30000
  tasks: 2
  commits: 4
---

# Phase quick-261108-kji Plan 16: AstrTime and AstrCurves Summary

The Dart side of the Time rules: `AstrTime` (six interface steps as `Duration`, `times`) and `AstrCurves` (three orbit `Cubic` curves, two spring `Curve`s that replay the 101 and 100 samples of `--ease-spring` and `--ease-spring-soft`, and `linear`), source in `website/content/flutter/`, mirrored byte for byte, proved against `time-fit.json` by a Dart test and by `npm run check`. Nothing uses them yet (plans 17 to 21 do).

## Commits

| Task | Hash | Kind | What |
| --- | --- | --- | --- |
| t161 | `303b40a` | app | AstrTime, `AstrCurves.orbitOut`, astr_time_test, token_mirror_test gains `'time'` |
| t161 | `bda095a` | website | `timeDartChecks()` for durations and orbitOut; the `timeChecks()` success message no longer says no Dart mirror is needed |
| t162 | `5222db8` | app | orbitIn, orbitInOut, `AstrSpringCurve`, spring, springSoft, linear; tests for every curve and spring |
| t162 | `ec572bd` | website | the check compares orbitIn, orbitInOut, both spring lists number for number (Dart vs scale.css vs time-fit.json) and `linear` |

App and website commits are separate. `git rev-list --count` from the plan base gives 4.

## Design notes

- `AstrSpringCurve(samples)` places samples evenly over 0 to 1 (`i / (n - 1)`), exactly how CSS `linear()` places points when it gives no positions: the bouncy spring is `transform(i / 100)` = sample i (101 samples), the soft spring `transform(i / 99)` = sample i (100 samples). The two lists are generated from `time-fit.json` `values`, written without trailing zero (`0`, `1`).
- The springs carry the doc line that they are valid only with `AstrTime.f89`.
- `AstrCurves.linear` is `Curves.linear` (allowed: `astr_time.dart` is the token home, exempt from the dart-motion guard).

## Verification

- `cmp website/content/flutter/astr_time.dart lib/core/design/astr_time.dart`: identical (after each task and at the end). `token_mirror_test` holds it.
- `flutter test test/core/design/astr_time_test.dart test/core/design/token_mirror_test.dart`: 16 passed (RED first: file missing, then compile failure, then green).
- dart-motion guard on both copies: ok (exempt home).
- Flutter gate (`post.sh flutter`), against the baseline (1355 analyzer findings, 1379 passing tests, 0 failing): t161: 1355 findings, 1384 run / 1384 passed / 12 skipped / 0 failing; t162: 1355 findings, 1394 passed / 12 skipped / 0 failing. No new finding, no failing test; `RESULT: flutter gates passed`, no NOT RUN, Flutter tree clean after each app commit. (Baseline passing count 1379 plus 5 and 15 new tests.)
- Website gate (`post.sh web`), scratch copy, all ten steps (tsc, lint, guarded sync, sync --check, static check incl. both `time dart` ok lines, webpack build, turbopack build, `check --http prod` on 3107, owner server and `.next` untouched): t161 and t162 both `RESULT: all website gates passed`, zero NOT RUN. Logs `baseline/gate-t161.txt` (overwritten by the web run: the Flutter figures above were read from the Flutter run's own output before that) and `baseline/gate-t162.txt` (web run; the Flutter log of t162 was read before the web run overwrote it).
- Negative tests (each restored, `cmp` identical afterwards, check green again): f21 changed to 97 in the website copy only, failure names `AstrTime.f21`; orbitOut last control point 0.99, failure names `AstrCurves.orbitOut`; one bouncy spring sample, one soft spring sample, orbitInOut last point and `linear` replaced by `Curves.ease`: each fails with a message naming the curve.
- Disk 12 to 13 GiB free (website floor 8, Flutter floor 2). No push, no Worker or production call, no `git add -A`; STATE.md, PAUSE-FOR-OWNER.md and the owner's `website/node_modules`, `.next` and dev server untouched; docs artifacts not committed.

## Deviations from Plan

1. **Helper steps skipped (plan text written before the owner's WIP was committed).** `check-docs.mjs` was tracked and clean at HEAD 241304e, so `snapshot`, edit records, `stage` and `audit` did not apply (as in plans 13 to 15); the file was added by explicit path. The diff of each website commit is additions only except the two lines of this plan's own code named below; verified by `git diff --cached --numstat` (34/1 for t161: the one message change; 25/2 for t162: see next point).
2. **Two lines of the plan's own t161 code were edited in t162** (not an existing owner assertion): the `for (const [name, kind] of [["orbitOut", "out"]])` header now lists the three orbit curves, and the `ok(...)` text above it says "the three AstrCurves.orbit* curves". The bodies of existing assertions are unchanged. Flagged for owner review as the plan asked.
3. **Stale comment left.** The comment above `timeChecks()` still says "There is no Dart comparison: the family has no Dart mirror yet, by design." The plan allowed changing only the success message, so the comment was not touched; it is now inaccurate and the owner may want to reword it.
4. **Task 2 app commit has three Flutter paths, not four**: `token_mirror_test.dart` did not change in task 2.
5. **`post.sh web t161` overwrote `gate-t161.txt`** that the Flutter run of the same task id had written (the script uses one log per task id). The Flutter figures in this summary were taken from the Flutter run's own output; the final state was reproduced by the t162 run.
6. **No `content/source` copy**: the manifest lists nine `astr_*` files but not `astr_time.dart` (nor `astr_spacing.dart`), and `sync --check` passes, so nothing needed syncing.

## Known Stubs

None.

## Threat Flags

None. No new endpoint, auth path or file access; no dependency added to pubspec; no install ran.

## Self-Check: PASSED

Files found: website/content/flutter/astr_time.dart, lib/core/design/astr_time.dart, test/core/design/astr_time_test.dart. Commits 303b40a, bda095a, 5222db8, ec572bd are ancestors of HEAD.
