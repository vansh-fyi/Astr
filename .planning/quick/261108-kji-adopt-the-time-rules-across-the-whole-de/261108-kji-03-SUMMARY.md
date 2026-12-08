---
phase: quick-261108-kji
plan: "03"
subsystem: tooling
tags: [staging-helper, motion-guards, headless-chrome, owner-state, d-04, d-03]
requires: ["02"]
provides:
  - staging helper extended for untracked owner files, Flutter paths, owner-line and held edits, wip backups
  - motion and stylesheet guards that strip comments (css-motion, dart-motion, tsx-motion, css-braces, page-timing)
  - headless Chrome tool (shot, eval) locked to localhost and GET
  - post.sh, the standard last line of every task's verify
  - recorded owner state (25 tracked ORIGINAL copies, 36 untracked sha256 entries) and starting guard counts
affects: [04, 05, 06, 07, 08, 09, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24]
tech-stack:
  added: []
  patterns: [HEAD blob plus recorded edits only, comment-stripping scanner with an explicit marker for exceptions, DevTools protocol over Node's global WebSocket]
key-files:
  created:
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/261108-kji-stage-mine.py
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/261108-kji-stage-selftest.py
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/261108-kji-guards.py
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/261108-kji-guards-selftest.py
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/guards-fixtures/ (16 fixture files)
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/261108-kji-cdp.cjs
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/261108-kji-post.sh
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/owner/ (MANIFEST.json, 25 ORIGINAL__ copies)
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/baseline/ (stage-selftest-output.txt, guards-selftest-output.txt, guards-before.txt, untracked-owner.sha256, status-start-03.txt, paths-p03.txt, source-p03.sha, cdp-selftest-*.png)
  modified: []
decisions:
  - "owner-line-edit checks the record's old text against the task snapshot or the working file (the plan text says working file only, which can never hold the old text after the edit)"
  - "tsx-motion treats a bare 0 timer delay as immediate (reduced motion), every other numeric literal is a finding"
  - "css-motion flags a var() that is not --time-f* or --ease-* (an unknown token can hide a raw literal)"
  - "original-all excludes website/content/source as the plan says, so website/content/source/manifest.json is covered by the watch hash, not by an ORIGINAL"
metrics:
  duration: "about 70 minutes"
  completed: 2026-11-08
status: complete
commits: 0
plan_head_before: a8875bd609c8da9927aec459e7b4859a71ffc4d2
plan_head_after: a8875bd609c8da9927aec459e7b4859a71ffc4d2
actuals:
  tokens: 31500
  tasks: 3
  commits: 0
---

# Phase quick-261108-kji Plan 03: Helper, guards and browser tools Summary

Four tools and the owner-state record for every later plan, all inside the task dir. No repository file was edited, nothing was staged or committed (HEAD still a8875bd, index empty, `git status --porcelain` hash equal to the saved start status).

## Task 1: staging helper (`261108-kji-stage-mine.py`)

Derived from the proven fvd helper; every old subcommand and rule is kept (original, snapshot, stage with printed patch and added/removed gate and post-stage re-check, committed, audit, replay, resume-aware snapshot rules). Forbidden paths are now only `.planning/` and files named AGENTS.md or CLAUDE.md; task ids must be `t<integer>`.

New: `original-all`, `classify`, `created`, `baseline-untracked`, `untracked-snapshot`, `untracked-report`, `clean-check`, `owner-check [--flutter-clean]`, `owner-line-edit`, `owner-line-report`, `wip-save`, `wip-status`, `wip-verify`; `snapshot` and `stage` refuse an owner-dirty file with no ORIGINAL (unless it is saved wip); `stage` builds the blob from HEAD plus only the entries that are not `owner_line` and not `hold` (it reverts those changes at diff-opcode level in an "effective working file", prints `SKIPPED (owner-line|held ...)`, and aborts with `OWNER-LINE` if a staged entry's old text is not in HEAD); `audit` ignores skipped records, so a leak into a commit fails; `owner-check` also fails if any registered owner-line text has gone missing; `status` shows the new records.

Self-test (`261108-kji-stage-selftest.py`, scratch repos under the session scratchpad, never the real repo or index): 127 PASS, 0 FAIL, saved to `baseline/stage-selftest-output.txt`. It covers the old fvd cases plus every new subcommand and these failure cases: tracked path to untracked-snapshot, ignored and missing paths, second untracked snapshot for one task, unrecorded edit to an untracked owner file, untracked owner file gone, unrecorded new file under components/lib, dirty Flutter path under `--flutter-clean`, staged file at owner-check, unattributable change to a tracked owner file, owner-line entry whose old text is in HEAD, a staged entry whose old text is not in HEAD (OWNER-LINE abort, index untouched), stage that skips an owner-line record and a held record while staging the HEAD-line records, `wip-verify` failing after a change, `classify` failing on an owner-dirty file without ORIGINAL, `original-all` scope.

Real repository, run before any edit: `baseline-untracked` recorded 36 untracked files (`baseline/untracked-owner.sha256`, `shasum -a 256 -c` passes); `original-all` recorded 25 ORIGINAL copies. The 25 equal the planning-time list exactly: the ten `components/app` files (app-ui.css, app-widgets.tsx, app-foundations.tsx, app-icons.tsx, app-feedback.tsx, app-graphs.tsx, app-object-graph.tsx, graph-pill.tsx, playground.tsx, tokens.ts), `mdx-components.tsx`, `docs-nav.ts`, `styles.css`, `check-docs.mjs`, `components.mdx`, `graphs.mdx` and the nine pages. No difference. `app-toggle.tsx`, `app-text-field.tsx`, `app-nav-bar.tsx`, `docs.css` and the Flutter tree classify `clean`. `owner-check --flutter-clean` passes on the untouched tree.

## Task 2: guards (`261108-kji-guards.py`)

Five subcommands, comment-stripping scanner (string-aware, so `//` in a URL is not a comment), exceptions only through `motion-allow: <reason>` on the same line or the line before (a marker with no reason is ignored and noted; used exceptions are listed with their reason). `css-motion` supports `--selectors`, `--head` (HEAD blob) and `--classify` (HEAD-LINE or OWNER-LINE per finding, count per class, exit 0) and refuses `scale.css`. Self-test with 16 fixtures plus a scratch git repo for `--head`/`--classify`: 45 PASS, 0 FAIL (`baseline/guards-selftest-output.txt`).

Starting numbers (`baseline/guards-before.txt`, expected non-zero):

| File or set | Result |
| --- | --- |
| css-braces app-ui.css, docs.css, styles.css, globals.css, scale.css | all balanced |
| css-motion app-ui.css (working tree) | HEAD-LINE 50, OWNER-LINE 4 (all four on lines 538 and 541: the owner's `.app-pressable` rule and its pressed rule) |
| css-motion app-ui.css (`--head`) | 50 |
| css-motion docs.css | HEAD-LINE 23, OWNER-LINE 0 |
| css-motion styles.css, globals.css | 0 |
| dart-motion website/content/flutter | feedback 7, glass 12, graph 2, list 3, nav 2, screen 11, widgets 5 (42 total; `lib/core/design` mirrors them) |
| dart-motion rest of lib/ | informational, many non-interface timeouts and ephemeris durations (listed per file) |
| tsx-motion website/src (104 files) | 2 files: docs/code-block.tsx (2000 ms copy timer), docs/color-chip.tsx (1600 ms copy timer) |

## Task 3: Chrome tool and post script

`261108-kji-cdp.cjs`: starts the installed Chrome headless with a temporary profile and its own debugging port (read from `DevToolsActivePort`), kills only its own process group and removes the profile on every exit path (verified: no `astr-kji-cdp` process or temp directory after any run). Refuses any host but `localhost` and `127.0.0.1` (and any scheme but http(s)) before Chrome starts (exit 2; tested with example.com, `localhost.evil.com`, `127.0.0.1.evil.com`, `file:`, `ftp:`), and intercepts every request the page makes: non-local or non-GET requests are failed (tested from inside the page: a fetch to an `.invalid` host and a PUT both came back `blocked`). `shot` writes viewport-sized slices with a clip (width 1280 and 500 both tested on `/components/button`: 5 and 7 slices, image read and correct), and uses the inner scroller's height if the document itself does not scroll. `eval` awaits promises, runs scripts with top-level await, and reports exceptions (exit 1). `--reduced-motion` verified (`matchMedia` true with it, false without).

`261108-kji-post.sh web|flutter|none <taskid> [watch-name]`: gate into `baseline/gate-<taskid>.txt`, fails on a missing success line, NOT RUN or non-zero exit; `flutter` adds `owner-check --flutter-clean`; every mode ends with `owner-check`; an optional watch baseline name runs `watch.sh check`. `none` was run against the real tree (passes). The `web` and `flutter` modes were tested with stub gate scripts (`KJI_GATE_WEB`, `KJI_GATE_FLUTTER` overrides): ok, NOT RUN, missing success line, exit 3, wrong success line all behave; the owner-check failure path (staged file) was tested in a scratch repo copy.

## Deviations from Plan

**1. [Rule 1 - Bug in plan text] `owner-line-edit` old-text check.** The plan says the old text must be "in the working file"; after the edit it no longer is. The helper accepts old text found in the task snapshot (the working tree before the edit) or in the working file, still requires it NOT in the HEAD blob for an `owner_line` entry, and requires the new text to be in the working file.

**2. [Rule 2 - Missing detail] `tsx-motion` bare 0.** `setTimeout(fn, calm ? 0 : STARTUP_EXIT_MS)` in `app-widgets.tsx` is the reduced-motion immediate case, not a duration, so a literal `0` delay is allowed; every other numeric literal is a finding. Limit: a raw millisecond constant declared elsewhere (`STARTUP_EXIT_MS`) is not seen by this guard; plans 09 and 10 must catch it from the MAP inventory.

**3. [Judgement] `css-motion` flags any `var()` that is not `--time-f*` or `--ease-*`** (for example `var(--docs-ease)` in docs.css), because an unknown token can hide a raw duration. These count in the 23 docs.css findings; the rewrite plans replace them.

**4. [Plan consequence] `website/content/source/manifest.json`** is owner-dirty but `original-all` excludes `website/content/source` as the plan states, so it has no ORIGINAL; `watch.sh` (source hash) covers it.

**5. Untracked baseline holds a build artefact.** `android/build/reports/problems/problems-report.html` is among the 36 untracked files; a Gradle run would change it and make `owner-check` fail. Nothing in this task runs Gradle; if it changes, treat it as an owner build artefact and re-baseline deliberately.

No git commands that modify the real index or tree were run; the only writes are inside the task dir, the session scratchpad and the OS temp dir (Chrome profiles, removed).

## Auth gates

None.

## Known Stubs

None.

## Not run

- The real ten-step website gate and the real Flutter gate through `post.sh` (only stub gates; plan 02 owns the real gate runs, and `post.sh none` ran against the real tree).
- A live check that the Chrome tool survives `SIGKILL` of its parent (the exit paths tested were normal exit, thrown error, refused URL, timeout is untested).
- `shot` against a page where only an inner element scrolls (no such page was met; the code path exists but is untested).

## Notes for later plans

- Pages that load remote images (for example `/` loads six `cdn.jsdelivr.net` WebPs) show those images blank through the Chrome tool; the blocked requests are listed on stderr.
- Pass `--reduced-motion` for final-state screenshots; default `--wait` is 500 ms for `shot` and 300 ms for `eval` after network idle.

## Self-Check: PASSED

All created files exist (helper, guards, Chrome tool, post script, self-tests, fixtures, baselines, owner manifest); the three task verify lines exit 0; HEAD is a8875bd, `git diff --cached` is empty, `git status --porcelain` hash equals the saved start status; the owner's dev server (pid 11835, port 3001) still listens; `commits: 0` as the plan requires.
