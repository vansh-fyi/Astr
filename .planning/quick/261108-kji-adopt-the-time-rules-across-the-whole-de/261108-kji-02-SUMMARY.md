---
phase: quick-261108-kji
plan: "02"
subsystem: verification-gates
tags: [gates, website, flutter, baseline, d-04]
requires: ["01"]
provides:
  - website gate (10 steps, builds in a scratch copy)
  - Flutter gate (compare with baseline)
  - watch script (record/check dirty-path set and website/content/source hash)
  - baselines of both gates on the untouched tree
affects: [03, 04, 05, 06, 07, 08, 09, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24]
tech-stack:
  added: []
  patterns: [build in a scratch copy of website/ with a copy-on-write node_modules clone, baseline-multiset comparison for the analyzer]
key-files:
  created:
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/261108-kji-verify-website.sh
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/261108-kji-verify-flutter.sh
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/261108-kji-watch.sh
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/baseline/ (gate-before.txt, flutter-analyze-before.txt, flutter-test-failing-before.txt, flutter-test-before.json, paths-before.txt, source-before.sha, next-dev-before.txt, next-buildid-before.txt, disk-start-02.txt, flutter-record-run.txt)
  modified: []
decisions:
  - "KJI_MIN_FREE_GIB can only raise the 8 GiB floor, never lower it"
  - "Flutter gate counts hidden non-success test results (loading failures, setUpAll) as failures, so a compile error in a test file cannot hide"
  - "Both gates run their cleanup before the verdict line, so the verdict is the last output line"
metrics:
  duration: "about 25 minutes"
  completed: 2026-11-08
status: complete
commits: 0
plan_head_before: a8875bd609c8da9927aec459e7b4859a71ffc4d2
plan_head_after: a8875bd609c8da9927aec459e7b4859a71ffc4d2
actuals:
  tokens: 14000
  tasks: 2
  commits: 0
---

# Phase quick-261108-kji Plan 02: Gate scripts and baselines Summary

Two gate scripts (website, Flutter) and a watch script, plus baselines of both gates on the untouched tree. Nothing in the repository changed; all output is inside the task dir.

## Website gate (`261108-kji-verify-website.sh`)

Ten numbered steps, success line is the last line. Steps 1 to 5 (tsc, lint, guarded sync, sync --check, static check) run in the real tree and never touch any `.next`. Steps 6 to 9 (refresh scratch copy, webpack build, turbopack build, `check --http prod` on port 3107) run in `${TMPDIR}/astr-kji-gate/website`; `node_modules` is a `cp -cR` clone, re-cloned only when the hash of `package-lock.json` changes. Step 10 asserts the same process still listens on port 3001.

Guards, all tested: a wrong scratch folder (`GATE_DIR=/tmp/not-ours`, a folder inside the repository, `/`) is refused before any work; `KJI_MIN_FREE_GIB=1000000` prints `NOT RUN: free disk space below ... GiB` and exits 1; port 3107 busy prints NOT RUN and exits 1 (code path, not exercised); the guarded sync refuses with `NOT RUN: the sync would overwrite an owner file` if a differing copy is dirty or untracked (code path, not exercised: the copies matched, so the sync wrote nothing). The scratch `.next` is deleted after every run (trap and explicit); the lock directory is in the task dir.

Baseline run on the untouched tree (`baseline/gate-before.txt`): all ten steps ran, zero NOT RUN lines, `RESULT: all website gates passed`, exit 0. Free space at start 10 GiB (floor 8 GiB); the scratch build output was deleted afterwards, the owner's `website/.next/BUILD_ID` (mtime 1794121196, size 21) is unchanged, and the owner's dev server (pid 11835) still listens on 3001.

## Flutter gate (`261108-kji-verify-flutter.sh`)

Runs `flutter analyze lib test website/content/flutter` and `flutter test --reporter json`; fails on any normalised analyzer finding (severity, message, path, rule; no line or column) beyond the baseline multiset and on any failing test name not in the baseline list; disk floor 2 GiB; removes only `build/` and `.dart_tool/` entries it created (it removes `build/native_assets`, `build/test_cache`, `build/unit_test_assets` after each run).

Baseline on the untouched tree: 1355 analyzer findings (1317 info, 38 warning, 0 errors), 1379 tests run, 1379 passed, 12 skipped, 0 failing (Flutter 3.35.1). The normal mode passes against its own baseline (`RESULT: flutter gates passed (1355 analyzer findings and 0 failing tests, all in the baseline)`), run three times. The failure path (a new finding or a new failing test) was not exercised.

## Verification

- Task 1 verify line: passed (gate output, watch check, both refusals, no scratch `.next`, port 3001 listening).
- Task 2 verify line: passed.
- Watch check `before`: no new dirty or untracked path outside `.planning/` (75 baseline paths), `website/content/source` hash unchanged.
- Index empty, `git status --porcelain -- lib test website/content/flutter` empty, HEAD still a8875bd.
- Free disk: 11269096 KiB (about 10.7 GiB) before, 11119776 KiB (about 10.6 GiB) after; the difference is the scratch copy (about 478 MB in `${TMPDIR}/astr-kji-gate`, kept so later gate runs stay fast).

## Deviations from Plan

**1. [Rule 1 - Bug] Flutter gate verdict was not the last line.** The first version printed the verdict, then the artifact-removal lines from its cleanup trap, which would fail the plan's `tail -3 | grep RESULT` verify. Cleanup now runs before the verdict. Not committed (task dir only).

Otherwise: plan executed as written. The hash in `source-before.sha` is sha256 over a sha256 listing (plan 01's `source-start-01.sha` uses a different format and is not compared).

## Known Stubs

None.

## Not run

- Busy-port-3107 refusal and the guarded-sync refusal (code paths only).
- Flutter gate failure path against a deliberately changed baseline.

## Self-Check: PASSED

All three scripts and the baseline files exist; no repository commits were made (commits: 0, as the plan requires).
