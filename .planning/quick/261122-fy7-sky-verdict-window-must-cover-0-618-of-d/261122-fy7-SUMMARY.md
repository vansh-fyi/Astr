---
phase: quick-261122-fy7
plan: "01"
subsystem: sky-model
tags: [sky-model, night-state, window-share, dart, python, typescript, docs]
status: complete
requires: []
provides:
  - "AstrSkyModel.windowShareMin (0.618) and the whole-night fallback in nightState, mirrored in Python and TypeScript"
  - "SkyVerdict.windowStart and windowEnd are null in the whole-night fallback (plan B relies on this)"
affects: [sky_verdict, sky-states page, astr_sky_synthesis spec]
key-files:
  created:
    - .planning/quick/261122-fy7-sky-verdict-window-must-cover-0-618-of-d/fy7-check-gate.mjs
    - .planning/quick/261122-fy7-sky-verdict-window-must-cover-0-618-of-d/fy7-scratch-gate.sh
  modified:
    - docs/astr_sky_synthesis.md
    - website/content/sky-states.mdx
    - lib/core/utils/astr_sky_model.dart
    - lib/features/dashboard/domain/logic/sky_verdict.dart
    - scripts/astr_sky.py
    - scripts/test_astr_sky.py
    - website/src/lib/astr-sky.ts
    - website/src/lib/sky-vectors.ts
    - test/fixtures/astr_sky_model.vectors.json
    - test/core/utils/astr_sky_model_test.dart
    - test/features/dashboard/domain/logic/sky_verdict_test.dart
    - website/content/source/lib/core/utils/astr_sky_model.dart
    - website/content/source/scripts/astr_sky.py
    - website/content/source/test/fixtures/astr_sky_model.vectors.json
decisions:
  - "D-01: the best window speaks for the night only at n_window / n_dark >= 0.618; otherwise state and cause come from all dark hours and the window is null"
  - "Test place encoded with the ten listed hourly values (5 of 10 = 0.5, Cloudy)"
plan_head_before: 32b7d58efe3df7e4e340f893576f1505e651d5e4
plan_head_after: 929b8ea94959ae8c0f94743cf7929544eb496e4c
commits: 4
actuals:
  tokens: 10250
  tasks: 3
  commits: 4
---

# Phase quick-261122-fy7 Plan A: Window share rule Summary

The night state now uses the best window only when it covers at least 0.618 of the dark hours; otherwise the state, the cause and the (absent) window come from the mean over all dark hours, in Dart, Python and TypeScript from one shared vector set.

## Commits

| Id | Hash | Message | Files |
|----|------|---------|-------|
| R0 | 7bb7352 | docs(spec): the best window speaks for the night only when it covers 0.618 of the dark hours | docs/astr_sky_synthesis.md |
| W1 | bd41adc | docs(website): Sky states describes the 0.618 window share rule | website/content/sky-states.mdx |
| R1 | 83bba24 | feat(sky): rule change, the night state uses the best window only above the golden share (shared vectors updated by owner decision, not to hide a failure) | astr_sky_model.dart, sky_verdict.dart, astr_sky.py, test_astr_sky.py, vectors.json, astr_sky_model_test.dart, sky_verdict_test.dart |
| W2 | 929b8ea | docs(website): port the window share rule to TypeScript and sync the three changed source copies | astr-sky.ts, sky-vectors.ts, three content/source copies |

R1 contains no website path; W2 contains website paths only. Order followed D-03: docs, then model and mirrors, then tests.

## What was done

- Spec section 7 and 9 and the Sky states page state the rule, symbols (`n_window`, `n_dark`), the share formula, the worked example (5 of 10, 72.4 percent mean cloud, Cloudy) and mark 0.618 as a proposal. The page also lists it under Limits and proposals.
- `AstrSkyModel.windowShareMin = 0.618`; `nightState` returns null on zero dark hours before any division, keeps the window at `>= 0.618`, otherwise uses all dark hours and a null window. Python (`WINDOW_SHARE_MIN`, `night_state`) and TypeScript (`WINDOW_SHARE_MIN`, `nightState`) are identical in behaviour.
- `SkyVerdictCalculator.compute` needed no logic change (comments only); the Test place verdict test proves the cause and window times follow.
- Vectors (owner-approved rule change, stated in the R1 message): the two `night_state` cases "cloud gap" (3 of 6) and "ties" (2 of 5) now expect window null with the same state; new `best_window` section (4 cases); new cases 5 of 8 (kept, window [3,8]), 3 of 5 (null, Starry sky) and the Test place (null, Cloudy). Anchor and every other vector untouched.
- Tests: Dart model tests (vector-driven `best_window`, `windowShareMin == AstrLayout.major`, Test place, 5 of 8, 3 of 5, zero dark hours), three Dart verdict tests, three new Python tests, TypeScript loop over `best_window` in `sky-vectors.ts`.
- Source copies: the three files copied one by one with `cp`; `sync-source.mjs` and `npm run sync` were never run.

## Test results

| Check | Before | After |
|-------|--------|-------|
| `flutter analyze` on the changed Dart files (lib and test) | No issues found | No issues found |
| `python3 scripts/test_astr_sky.py` | 10 tests OK | 13 tests OK |
| flutter test: astr_sky_model_test, sky_verdict_test, sky_verdict_provider_test | all passed (baseline per plan) | 45 passed, 0 failed |
| `npm --prefix website exec -- tsc --noEmit` | clean | clean |
| `npm --prefix website run lint` | clean | clean |
| fy7-check-gate.mjs (check-docs) | baseline failure (source-copy drift only) | baseline failure unchanged: only owner-drifted copies differ, none of this plan's three |
| fy7-scratch-gate.sh: build, build:turbo, check --http prod (scratch copy, port 3107) | not run | all passed (RESULT line printed; scratch `.next` deleted; owner dev server untouched) |
| home_screen_test.dart (pages/) | 4 failing (documented) | 4 failing, the same four |
| hourly_forecast_list_test.dart | 1 failing (documented) | 1 failing |
| token_mirror_test.dart | 1 failing at widgets (documented, opacity experiment) | 1 failing, the same |

The remaining failures are the pre-existing owner-experiment ones; none was touched or fixed. The full `flutter test` suite and any app launch were not run.

## Deviations from Plan

**1. [Rule 3 - Blocking, drift list] Source-copy drift is six files, not five.**
- **Found during:** Task 1 baseline.
- **Issue:** check-docs now lists `lib/features/dashboard/presentation/widgets/hourly_forecast_list.dart` as differing in addition to the five files named in the plan. The owner has modified that file since planning (it is named in the execution constraints as owner work in progress).
- **Fix:** `fy7-check-gate.mjs` accepts any subset of the six known owner files and fails on any other file; it still treats this plan's three copies as must-match. Case B reports the actual count.
- **Files:** `.planning` helper only (not committed).

**2. [Process] Tests written after the implementation.** The plan puts the code in Task 2 and the tests in Task 3 (D-03), so no separate red run against pre-change code was made; the new and renamed vector cases were exercised against the new rule only. The old-rule expectations for the two changed vector cases were not separately observed failing.

No stubs were introduced. No design-system component, hero or screen file was touched.

## Open question for the owner (carried from the plan, not resolved)

The example in the request says "dark hours 19:00 to 04:00 (9)" with "5 of 9" but lists ten hourly values. This plan encodes the ten listed values (5 of 10 = 0.5, mean cloud 72.4 percent, Cloudy). Over nine hours the mean would be 69.6 percent, which is Planets visible, not Cloudy. Please confirm the intended sample set. Also reported, not fixed: check-docs cannot go fully green until the owner reconciles the six drifted copies; the sky science calculator and night strip (`science.tsx`) follow the rule through the TypeScript port with no code change.

## Threat Flags

None.

## Self-Check: PASSED

- Commits 7bb7352, bd41adc, 83bba24, 929b8ea are ancestors of HEAD; `git rev-list --count 32b7d58..HEAD` is 4.
- Owner experiments (for example `lib/core/design/astr_widgets.dart`) are still modified and uncommitted; nothing was reverted, stashed or reformatted.
- No file deletions in any commit.
