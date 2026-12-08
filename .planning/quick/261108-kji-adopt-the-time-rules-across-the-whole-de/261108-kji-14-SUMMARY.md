---
phase: quick-261108-kji
plan: "14"
subsystem: docs-site
tags: [d-02, d-04, timing, doc-timing, components]
requires: ["13"]
provides:
  - "Timing sections (last in the page and in its outline, made with DocTiming) on Status, Toast, Dialog, Cloud bar, Sky hero, Spinner, Text field, Nav bar, Sheet, Pill and Rating bars"
status: complete
commits: 3
plan_head_before: f80d0bd4d0ced188e92ca179ef65af1ac657a094
plan_head_after: 7f509be2bcef1048ba8d2c933298051e180ea14c
key-files:
  modified:
    - website/content/components/status.mdx
    - website/content/components/toast.mdx
    - website/content/components/dialog.mdx
    - website/content/components/cloud-bar.mdx
    - website/content/components/sky-hero.mdx
    - website/content/components/spinner.mdx
    - website/content/components/text-field.mdx
    - website/content/components/nav-bar.mdx
    - website/content/components/sheet.mdx
    - website/content/components/pill.mdx
    - website/content/components/rating-bars.mdx
actuals:
  tokens: 9000
  tasks: 3
  commits: 3
---

# Phase quick-261108-kji Plan 14: Timing sections of eleven component pages Summary

Eleven more component pages (Feedback, Forms, Navigation and Indicators groups) now carry a Timing section made with `DocTiming`, last in the page and in its outline, stating the approved step and curve from the motion map or that the component does not move; 22 of the 33 component pages have one.

## Commits

| Task | Hash | Files | What |
| --- | --- | --- | --- |
| t141 | `3720e6c` | status, toast, dialog, cloud-bar, sky-hero (`.mdx`) | Timing sections; Cloud bar description corrected |
| t142 | `b57e1b2` | spinner, text-field, nav-bar (`.mdx`) | Timing sections |
| t143 | `7f509be` | sheet, pill, rating-bars (`.mdx`) | Timing sections |

All eleven files were tracked and clean at HEAD f80d0bd (the owner's work in progress was committed earlier), so, as in plan 13, the "owner-dirty" and "untracked, working tree only" handling did not apply: whole files were added by explicit path, `snapshot` and `untracked-snapshot` were not needed, and t143 is a commit, not a working-tree edit (the plan said no commit). Cached lists equalled the expected files each time (5, 3, 3); no deletions in any commit.

## What each page says

| Page | Timing |
| --- | --- |
| Status | `none`: does not move; busy action carries the Button timing, loading mark is the Spinner |
| Toast | Flutter arrival (fade and slide up of about 23) f21 `orbit-out`; web appears at once; expiry (3 s info, 5 s error) stated as reading time, not a movement, no step; reduced motion shows it at once |
| Dialog | Flutter dialog and scrim appear f55 `orbit-out`, leave f55 `orbit-in`; web native dialog opens and closes at once; reduced motion at once |
| Cloud bar | Fill growth f55 `orbit-out` (the ceiling for a surface the user waits for); compact moves nothing extra; reduced motion shows the value at once |
| Sky hero | `none`: static; busy action is a Button, loading state is the Spinner |
| Spinner | Ring turn f89 `linear`; logo rise f89, settle f89, turn f55, all `orbit-in-out`; cycle 2088 ms; reduced motion holds both still |
| Text field | Border colour and focus glow f21 `orbit-out`; Flutter field does not animate; reduced motion keeps colour and glow |
| Nav bar | Tab label colour f21 `orbit-out`; action tile lift and squeeze f13, glow f21, `orbit-out` (follows Icon tile); reduced motion removes lift and squeeze, keeps colour and glow |
| Sheet | Snap between shares f55 `orbit-in-out` (the line the Time page proposed); Flutter open f55 `orbit-out`, close f55 `orbit-in`; dragging has no duration; web sheet opens at once |
| Pill, Rating bars | `none`: static (checked: no animation or press code in `AstrPill`, `AstrRatingBars`, no motion CSS) |

The milliseconds in the tables are read from the Time port by `DocTiming` (f13 47, f21 96, f55 408, f89 840). Where a page notes Flutter ("does not use these steps yet") it states today's Flutter behaviour truthfully (Toast 300 ms ease-out, Cloud bar a second, Nav bar label 300 ms, Dialog and Sheet framework default, Spinner platform ring); plans 16 to 18 and 20 will make those notes stale and should update them.

## Deviations from Plan

1. **[Rule 1 - Bug] Stale statement on the Cloud bar page.** The meta description said the fill "animates to the new value over a second", which the new Timing contradicts (plan 09 moved the web fill to f55). Changed to "animates to the new value in step f55" in t141. No other page needed a statement fix (Spinner's old Timing line was already gone after plan 12; Toast, Dialog, Status, Sky hero, Text field, Nav bar, Sheet, Pill and Rating bars stated no motion figure).
2. **Plan-text differences.** The plan's per-file handling (helper `stage`, `audit`, edit records, `untracked-snapshot`, `untracked-report`) did not apply, as above. The `watch` baseline `p13` was reused (`watch check p13` ok at the end); the gates ran through `post.sh web` without a watch argument, since the baseline cannot hold a task's own dirty website paths. The plan's output line names a `13` summary; this file is the 14 summary.
3. **Scratch gate was healthy** this time; the `node_modules.lock.sha256` workaround of plan 13 was not needed.

## Verification

- Website gate (`post.sh web`), scratch copy, all ten steps (tsc, lint, guarded sync, sync --check, static check, scratch refresh, webpack build, turbopack build, `check --http prod` on port 3107, owner dev server and `.next` untouched), `RESULT: all website gates passed`, zero NOT RUN: t141 (`baseline/gate-t141.txt`), t142 (`gate-t142.txt`), t143 (`gate-t143.txt`). `owner-check` ok after each; `watch check p13` ok at the end; index empty after each commit.
- `page-timing` guard: ok on all 11 pages (before each gate).
- Browser (owner's dev server on 3001, GET only, via `261108-kji-cdp.cjs`): all 11 pages return 200 with `#timing` the last section and `Timing` the last outline link; the Nav bar page was screenshotted at 500 px (`shots-p14/`): the table stacks and reads fine. Spinner, Cloud bar, Sheet and the rest were read through the DOM, not screenshotted.
- Disk 13 GiB free before and after (floor 8 GiB). No push, no Worker or production call, no `git add -A`, STATE.md and PAUSE-FOR-OWNER.md untouched.

## Notes for the owner and later plans

- The Time page section "Timing lines proposed for pages this task did not edit" (time.mdx around lines 289 to 300) still lists Pressable, Sheet and Screen as unedited, and lists Dialog, Toast, Status as left untouched. Pressable and Screen were done in plan 13 and Sheet in this plan, so that section is stale; it is not on this plan's pages, so it was not edited. A Time page plan (23 or 24) should rewrite it.
- The Dart column names `AstrTime` and `AstrCurves`, which exist only after plan 16 (as on the plan 13 pages).
- Layout finding L-01/L-02 was not touched.

## Known Stubs

None.

## Threat Flags

None. T-kji-37 and T-kji-38 (owner hunks, untracked pages) did not arise: no file had owner hunks and none was untracked; `owner-check` passed throughout. T-kji-39: Toast's expiry is stated as not a movement and has no step.

## Self-Check: PASSED

Commits `3720e6c`, `b57e1b2`, `7f509be` are ancestors of HEAD; all 11 pages contain `DocTiming` and `id="timing"` (guard ok).
