# Plan 19-41 evidence: the final tree of plans 19-36 to 19-40

Date: 2026-12-29. Every command in section 1 was run on this date, on branch `main`, at commit `eab8c286a8ebf144a7ad4005ac899361110ad3ce` (plan 19-40's close-out), with `git status --short` showing only `.planning/state.json` (orchestrator tracking) before the run. Tools: Flutter 3.35.1 (stable), Dart 3.9.0, Node v25.8.2, npm 11.11.1, macOS 27.2.1. Output is real; where it is trimmed that is said. Raw logs of the runs are in the session scratchpad. No production Astr service was called (no Worker, no `/health`). No device was used; nothing in this file is a device result.

## 1. Commands and real results (Task 1)

### 1.1 `flutter test --no-pub` (the whole suite, one run)

```
02:06 +4656 ~126: All tests passed!
EXIT=0
```

Started 08:17:31Z, ended 08:19:38Z. **4656 passed, 126 skipped, 0 failed**, in one run. The baseline of plan 19-29 was 4555 passed, 121 skipped, 0 failed.

- The three files that failed once at random before (`input_recovery_provider_test`, `iss_objects_route_test`, `sky_path_test`) all passed in this run, so no file had to be re-run alone to separate a failure. The orchestrator reported that `sky_path_test` ("search, preview, move through midnight, aim, restore live time and change site") failed in its wave-2 full run and passed alone twice, and that plan 19-40's executor saw `input_recovery_provider_test` fail in a parallel run and pass alone. **Neither failure reproduced here.** They remain unproven flakes (open finding 3.17): one passing run does not show that the cause is gone, and a failing run was not seen on this tree, so no cause is claimed.
- Skip count, 126 against 121: the un-skipped plus 10 test in `atmospherics_sheet_test.dart` (open finding 19-24-F1) takes one off, and plan 19-40 added three scenes (`narrow`, `narrow-200`, `phone-150`) to the opt-in capture group of `home_screen_states_test.dart`, each plain and under Red Mode, which adds six skipped captures (they skip unless `ASTR_CAPTURE_DIR` is set). 121 - 1 + 6 = 126. Checked: running that file alone reports `+21 ~30` with the skip reason "set ASTR_CAPTURE_DIR to write the screenshots", and the diff of `test/` against `497837bd` adds no other `skip:`. The expected one-lower count was therefore not met, for a reason that is stated and accounted for to the test.
- Passed count, 4656 against 4555: 101 more, from the tests added by plans 19-36 to 19-40 (19 test files changed, 1549 lines added against 144 removed in `git diff 497837bd..HEAD -- test`).

### 1.2 `flutter analyze --no-pub lib`

`573 issues found.`, exit 1. By severity: **0 errors, 22 warnings, 551 infos.** Baseline (plan 19-29): 572 findings, 0 errors, 22 warnings, 550 infos. So the warnings are unchanged (22), and there is one more info.

`git blame` was run on every one of the 573 lines against the commits since `497837bd`. Two findings sit on a line written by a plan 19-36 to 19-40 commit, both on the same line and both infos:

| File | Line | Rule | Commit |
| --- | --- | --- | --- |
| `lib/features/profile/presentation/providers/user_locations_provider.dart` | 36 | `always_specify_types`, `only_throw_errors` | `901969f0` (plan 19-39, the `throw` of the read failure that makes a failed read an error) |

No warning and no error is new. The net count is +1 against the baseline of 572 (two infos are new, so one older info is gone; which one was not identified, because no per-finding list of the baseline exists). They are left as they are (this plan changes no code); recorded as finding 3.25 in section 4.

### 1.3 Mirrors and source sync

- `cmp` of every `website/content/flutter/astr_*.dart` against `lib/core/design/`: 22 identical, 0 different, 0 without an app copy.
- `node website/scripts/sync-source.mjs --check`: `ok   145 source copies match the repository (0 originals not present)`, exit 0.

### 1.4 Website, in the order of `website/AGENTS.md` (each run once, status captured)

| Step | Result |
| --- | --- |
| `npx tsc --noEmit` | exit 0, no output |
| `npm run lint` | exit 0 |
| `npm run build` | exit 0, every route prerendered as static |
| `npm run build:turbo` | exit 0, every route prerendered as static |
| `npm run check` | exit 0; the last lines are `ok` lines (content/data zone accuracy, journey markers, vectors, Dart files confined to content/flutter); no line begins `FAIL` |
| `npm run check -- --http prod` | exit 0: `ok   prod: all pages return 200 with the expected content, icon.png is 200`, `ok   prod: headless Chrome console is clean`, `ok   prod: server log is clean`. This serves the local build on 127.0.0.1 (port 3107, a `next start` that the script started and that ended with it); no production service was called |

Precondition: `pgrep -fl "next dev"` printed one process, pid 70642. Its working directory is `/Users/hp/Desktop/Work/Repositories/tapforce`, a different project; no process used Astr's `website/.next`. It was not touched, and the two builds and the HTTP check were run.

### 1.5 Not run

- The three-port visibility and sky checks (`scripts/astr_sky.py`, the Dart model tests as a port check, the website TypeScript port as a port check): no scorer or model changed in plans 19-36 to 19-40. The whole Flutter suite ran the Dart model tests.
- The three event validators and the Python reference generators: no event finder or reference changed in plans 19-36 to 19-40.
- Whole-repository `flutter analyze` (the plan's command is for `lib`): its 4458 errors under `website/` and `archive/` (plan 19-29, 1.2) are known and not a baseline.
- Any physical-device run.
