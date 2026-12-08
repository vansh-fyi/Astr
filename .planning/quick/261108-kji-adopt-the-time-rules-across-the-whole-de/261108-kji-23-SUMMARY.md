---
phase: quick-261108-kji
plan: "23"
subsystem: website-docs
tags: [docs, time-rules, check-docs, motion]
status: complete
commits: 3
plan_head_before: 5349664e6ce55094661ad0339ac0ac553e689f3b
plan_head_after: 217e61b
requirements: [D-01, D-02, D-04]
actuals:
  tasks: 3
  commits: 3
key-files:
  modified:
    - website/content/time.mdx
    - website/content/components/cloud-bar.mdx
    - website/content/components/spinner.mdx
    - website/content/components/sheet.mdx
    - website/content/components/text-field.mdx
    - website/scripts/check-docs.mjs
---

# Phase quick-261108-kji Plan 23: Docs reconciliation and the permanent Time checks Summary

The pages now say what the code does (the Dart mirror, the ladder startup, the compact cloud bar, the logo spinner, the f55 modal style are mirrored; the screens' work is stated as not done), and `npm run check` gained `motionTokenChecks` and `timingPageChecks` (additions only, 388 lines, none removed).

## Commits (website only, no app change)

| Task | Hash | Subject |
| --- | --- | --- |
| t231 | 14d7824 | docs(website): pages describe the finished Time work (Time, Cloud bar, Spinner pages) |
| t232 | 78d617b | docs(website): component pages state the Flutter motion on the Time ladder (Sheet, Text field) |
| t233 | 217e61b | feat(website): the check enforces the Time rules (check-docs.mjs only) |

All three were tracked and clean before the edit (the tree was clean), so plain explicit-path `git add` was used; the staging helper's `snapshot`, edit records and `audit` were not needed (no owner hunks exist), `owner-check` ran inside POST and passed. `committed` was not recorded with the helper.

## What was reconciled, per page

The sweep (every hit and its resolution) is in `motion/stale-statements.txt`.

- **time.mdx** (14d7824): the top note (no Dart mirror, "app does not use it yet") now says the rule is adopted, AstrTime and AstrCurves exist and are checked, and the screens have not moved yet; the Rules note (Dart mirror "does not exist yet") now describes the mirror (constants, curves, springs, the byte-for-byte copy, the two checks, the raw-duration rule); "mirror into a Dart Duration later" fixed; the adoption list is four steps marked done with where, plus steps 5 to 7 (component motion, logo spinner and compact cloud bar, f55 modal style with the sheet-slide limit stated honestly) and step 8, the screens' work not done (router plain 300 ms Home fade, no screen composes AstrStartupHandoff, nothing chooses the logo shape, AstrConditionsCard never passes compact); the "Timing lines proposed ... owner's uncommitted pages" block now says they are applied; "Left untouched: Toast, Dialog and Status" removed (all have Timing sections); a Flutter sentence added to the logo loader section.
- **cloud-bar.mdx**: the compact row's "App widget today" says AstrConditionsCard does not pass compact, so no screen shows it. The page already described the compact mirror.
- **spinner.mdx**: the API and Logo size rows say AstrStartupHandoff is not composed by any screen and no screen uses the logo shape.
- **sheet.mdx** (78d617b): the row "A snap between shares, f55, orbit-in-out" was false for Flutter (`DraggableScrollableSheet(snap: true)` sets no `snapAnimationDuration`, so the snap is the framework's own simulation). Row removed, the note says so. Found by comparing every Timing row with the code.
- **text-field.mdx**: the generated Dart column names AstrTime.f21 for a field that does not animate (decision A-05); the note now says the column names the token the web row would map to and the field does not use it.
- **screen.mdx, toggle, nav-bar, icon-tile, pressable, dialog, toast and the rest**: already true after plans 12 to 22b; no edit (screen.mdx already states the 2160 ms earliest end, the router's 300 ms fade and that the startup route does not compose AstrStartupHandoff). The plan's "owner untracked pages" case did not arise: every page is tracked and clean.

## Guards added (check-docs.mjs, flagged for owner review)

Inserted before the "static" section, with two call lines after `timePageChecks();`. A JS port of `T/261108-kji-guards.py`:

- `motionTokenChecks()`: strips comments and fails on a time literal, hand-written bezier, `linear()` list, step function, plain ease keyword, or a var()/calc() that is not a `--time-f*`/`--ease-*` token in `transition`/`animation` (and their duration, delay, timing-function, iteration-count longhands) in `app-ui.css` and `docs.css`; on an inline style time literal, hand-written easing or a numeric `setTimeout`/`setInterval` delay (a `TIME.f*` delay or a bare 0 is fine) in the 50 `.tsx` files under `src/components/app` and `src/components/docs`; and on a raw `Duration(`, `Curves.`, `Cubic(` or numeric `milliseconds:`/`seconds:` in the 15 `.dart` files in `content/flutter` other than `astr_time.dart`. A `motion-allow: <reason>` comment on the same or previous line is the exception; all 15 in use are printed (7 app-ui.css, 2 docs.css, 2 TSX copy timers, 4 Dart toast reading times counted per pattern). Unlike the Python guard, a marker without a reason is a failure, not a note.
- `timingPageChecks()`: each of the 33 `content/components/*.mdx` needs `timing` in its meta section list and a `DocSection id="timing"` containing a `DocTiming`.
- Both functions' header comment records that the existing comment above `timeChecks()` ("no Dart comparison: no Dart mirror yet") is out of date; it was NOT edited because the plan forbids changing any existing line (verified: `git show` of the commit has zero removed lines).

### Negative tests (in the gate's scratch copy `$TMPDIR/astr-kji-gate/website`, never the owner's tree; each restored and `cmp`-verified)

| Break | Result |
| --- | --- |
| `transition: transform 300ms ease` appended to app-ui.css | FAIL naming app-ui.css:658, time literal and plain keyword |
| `animation: x 1s cubic-bezier(...)` appended to docs.css | FAIL naming docs.css:1626 |
| `Curves.easeOut` appended to astr_glass.dart | FAIL naming astr_glass.dart:823 |
| `Duration(milliseconds: 300)` appended to astr_glass.dart | FAIL naming astr_glass.dart:823 (two patterns) |
| inline `transition: "transform 300ms"` and `setTimeout(..., 250)` in app-toggle.tsx | FAIL naming app-toggle.tsx:41 and :42 |
| toast.mdx `DocSection id="timing"` renamed | FAIL: no DocSection id="timing" |
| toast.mdx `<DocTiming` renamed | FAIL: the Timing section holds no DocTiming |

The clean run passed after each restore. (The exit code is not shown in the log because it was read through a pipe; every failing case printed `FAIL:`, which the script's `fail()` follows with `process.exit(1)`.)

## Gates

| Gate | Result |
| --- | --- |
| Website gate (`bash POST web t233`, `baseline/gate-t233.txt`), run once on the final committed tree | steps 1 to 10 all ran, zero NOT RUN, `RESULT: all website gates passed`; owner-check ok (index empty, owner files intact). Step 5 printed the two new ok lines. |
| Flutter gate | Not run: no Flutter file changed (plan 23 is website-only), baseline stays 1355 findings / 1451 passing / 12 skipped |
| Disk | 13 GiB free before, 12 GiB after (floors 8 and 2) |
| Owner dev server (port 3001, pid 11835) | untouched; port 3107 free after the gate |

Deviation from the per-task gate: the gate was run once after the third commit, not after each of the three (builds in the scratch copy are slow). The static `node scripts/check-docs.mjs` ran before each commit and passed.

## Deviations from Plan

- **[Rule 1 - Bug]** Sheet page row claimed an f55 orbit-in-out snap for Flutter that the code does not do; removed and stated (78d617b).
- **[Rule 1 - Bug]** Text field page Dart column implied a Flutter animation that does not exist; note added (78d617b).
- Task 2's scope shrank to those two pages: no Screen, Toggle, Nav bar or Icon tile hit remained; the sweep file records it.
- The plan text says "owner untracked pages, never committed" and "stage with the helper"; neither applied because the tree was clean and every page tracked.
- Plan's summary filename says `22-SUMMARY`; written as `23-SUMMARY` as instructed.

## Items for the owner (not changed here)

- `website/src/components/app/tokens.ts:62` comment "There is no Dart mirror yet, by design" and the comment above `timeChecks()` in check-docs.mjs are out of date (comments only; outside this plan's files or forbidden by additions-only).
- Code gap behind the removed sheet row: the Flutter sheet's snap between shares is not on the ladder (`snapAnimationDuration` unset in `astr_feedback.dart`); the sheet slide curve is the framework's (Flutter 3.35 limit).
- Screens' work (listed on the Time page step 8 and in `motion/screens-outside-scope.md`).

## Known Stubs

None.

## Self-Check: PASSED

Commits 14d7824, 78d617b and 217e61b exist and each holds only the files listed; `git diff --cached` is empty; `stale-statements.txt` has no UNRESOLVED; the check-docs.mjs commit has no removed line.
