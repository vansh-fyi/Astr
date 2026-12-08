---
phase: quick-261108-kji
plan: "07"
subsystem: docs-site
tags: [d-03, docs-site, time-page, layout-audit, app-ui-css]
requires: ["06"]
provides:
  - Time page tables (duration ladder, Ease) on the shared table hook, plots and resonance drawing at scale 1, left aligned two column keys, centred duration lanes, equations as display aligned blocks
  - .app-stage narrow padding rule and playground rows that stay side by side down to the 377 breakpoint
  - layout/layout-report.md, layout-audit.md with every fix_plan 07 row FIXED
affects: [08, 09, 23, 24]
tech-stack:
  added: []
  patterns: [HookTable (data-stack, data-label, figcaption) written once in time-demos.tsx, scale-1 SVG viewBox, left aligned grid key]
key-files:
  created: []
  modified:
    - website/src/components/docs/demos/time-demos.tsx
    - website/src/components/docs/demos/time-demos-client.tsx
    - website/src/components/docs/docs.css
    - website/content/time.mdx
    - website/src/components/app/app-ui.css
decisions:
  - "L-12 collapses playground rows under the f377 breakpoint, not f610: the plan text asks for f610 and, in the same sentence, for rows to stay side by side at 448 to 609, which f610 cannot do"
  - "The Kepler equation was made display maths too (the audit named only the three-curve line) because it wrapped inside the formula at 500 in the same way"
  - "Both Time tables are written with a local HookTable (not DocTable) so the Ease table keeps its transposed layout with a row head and tokens stay whole"
metrics:
  duration: "about 2 hours"
  completed: 2026-11-08
status: complete
commits: 2
plan_head_before: fd9a57204d80cf9b351662f76ce98df1e517768c
plan_head_after: 671da8490d754c7d3af89b39e375072b8719c269
actuals:
  tokens: 14000
  tasks: 3
  commits: 2
---

# Phase quick-261108-kji Plan 07: Time page, app preview frames and the layout report Summary

The eight layout audit rows assigned to plan 07 are fixed in two commits plus one working tree edit: the Time page no longer has a table, plot, key, lane or formula that clips or scrolls sideways at 500 px, `.app-stage` and the playground rows follow the narrow-container rules of the docs frame, and `layout/layout-report.md` says page by page what was off, what changed and what remains for the owner.

## Commits

- `13b85b2` `fix(website): Time page tables, plots and demos fit a narrow article (kji 71/24)`: `time-demos.tsx`, `time-demos-client.tsx`, `docs.css`, `time.mdx` (all clean files, plain `git add`).
- `671da84` `fix(website): app preview frames match the older component pages (kji 72/24)`: `app-ui.css`, two hunks staged by the helper (`audit t72` ok, +4 -1).
- Working tree only (untracked owner page, never staged): `website/content/components/choice-group.mdx`, one attribute (see below).

## Per finding

- L-51 FIXED: `DurationTable` and `EaseTable` use a local `HookTable` with the same hook as `DocTable` (`data-stack`, `data-label` on every cell, caption in a figcaption outside the scroll box, `role` attributes). Tokens are one `docs-token` span so they never split. The Ease table keeps its transposed layout (8 columns would not fit at 1280) and its row head becomes the block heading when stacked (a new `th[scope=row]` rule in the stacked block of `docs.css`). The one-off `nowrap` rules are removed.
- L-55 FIXED: the three-curve equation is a display `aligned` block; the Kepler equation, which wrapped inside the formula at 500 the same way, got the same form. No prose or claim changed. Display blocks measure 448 of 448 px at 500, nothing scrolls.
- L-56 FIXED: plots use viewBox 377 (55 + 144 + 144 + 34, plot area 288 square) and the resonance drawing 377 (144 + 144 + 89, tracks 55, 89, 144): scale 1, labels 10 px, strokes 2 and 3, dots 3, 5, 8. Before: labels 12.2 px at 1.22, resonance at 2.88 with dots 8.6 to 23 px.
- L-57 FIXED: each key is a left aligned two column grid (f55 swatch column), block centred under the plot; line samples share one x per key (555, 541, 477, 525 at 1280; 3 to 4 distinct x per key before). Legend swatches are drawn in an f55 by f21 box at scale 1.
- L-58 FIXED: `.docs-time-lanes` fit-content and centred in its frame (label x 401 to 575 at 1280).
- L-12 FIXED with a deviation (below): playground rows collapse under the f377 breakpoint; at 500 the row is a 144 px label and a 291 px control; playground heights at 500 List row 886 to 791 px, Readout 708 to 633, Hourly 709 to 604, Screen 702 to 678.
- L-13 FIXED: `.app-stage` padding f21 f13 under the 610 container, as `.docs-preview`; component width in a 448 px stage 378 to 420 px; the Hourly forecast table 376 to 418 px.
- L-04 FIXED in the working tree: `<Gallery column>` to `<Gallery>` in the Preview of `choice-group.mdx`; group 608 px pinned left to 221 px centred. Recorded with its reason in `edits/t72__website__content__components__choice-group.mdx.json`.

## Probe numbers (owner dev server on 3001, read only)

- Time at 500: tables scrolling sideways 5 of 9 before plan 06, 1 after plan 06, 0 after plan 07 (`before06-`, `after06-`, `final-probe-time-500.json`); at 1280: 0, 0, 0. `scrollers` of kind `scrolls`: 7 before (5 tables, 2 pre), 0 now.
- Time at 500: display equation blocks 2, both 448 of 448 px (the previous display form scrolled 615 in 448).
- Plots: scale 1.22 and 2.88 to 1.0 on all four; text rendered 12.2 to 10 px.
- No document or article horizontal overflow on any of the 9 pages at 500 or 1280 (`final-probe-*`). No leaks outside the article, no clipped controls.
- Page heights: Time 500 20961 (before 06), 22822 (after 06), 24203 now; Time 1280 16757, 17554, 17458.

## Gates (post.sh web)

- `t71` after `13b85b2`: all 10 steps ran, website gate ok, no NOT RUN, owner-check ok (index empty, 36 untracked owner files intact, 25 tracked files match a recorded state).
- `t72` after `671da84`: same, ok. `audit t72 app-ui.css` ok.
- `t73` final tree: same, ok (tsc, lint, guarded sync, sync --check, static check, webpack build, turbopack build, `check --http prod` in the scratch copy; owner dev server pid 11835 untouched on 3001). Disk free 9.4 GiB (floor 8).
- `css-braces` ok on `docs.css` and `app-ui.css` after every edit. `tsc --noEmit` run locally with no output before the first commit.

## Deviations from Plan

**1. [Plan text contradiction] L-12 breakpoint.** The plan and audit row say "use the f610 breakpoint token ... so label and control stay side by side in the 448 to 609 range where they fit". A collapse under 610 would still stack every row at 500 (the defect: 886 versus 682 px). I used the f377 breakpoint (`max-width: 376px`, written the way `docs.css` writes 609, because a container query cannot read a token). If the owner wants f610, the change is `609px` in that one rule.

**2. [Rule 1 - Bug, same cause as L-55] Kepler equation.** Also made display maths; the audit named only the three-curve line. Verified by screenshot before the edit.

**3. [Rule 3 - Blocking] Edit record.** The first record for the second `app-ui.css` hunk repeated an unchanged context line, so `audit` failed once; the record was corrected to a pure insertion and `audit t72` then passed (commit unchanged).

**4. Plan verify scripts.** The Task 1 verify step ran the dev server probe on the whole page, as the plan says; the Task 3 verify used the probe's real booleans (`documentOverflows`, `articleOverflows`) because `pageOverflow` is a non-empty object and `not d.get('pageOverflow')` can never pass (same as plan 06). The Time page re-probe the orchestrator asked for (`tables[].scrollsSideways`, 0 at 500) is in the numbers above.

**5. Not done because no row asks for it:** the phone frame width (395 px at 500, fits) and the off-scale numbers of the time demo CSS (the probe finds none in the time demos; the only off-scale values are auto margins and the startup name's `-21px`, owned by the startup wrapper that plans 11, 12 and 23 delete). `documentation.tsx`, `time-demos` imports of `DocTable` and `mdx-components.tsx` untouched.

## Held, open or not done

- OWNER rows untouched: L-01, L-02, L-03, L-05, L-06, L-14, L-16, L-61, L-62, L-63 (options in `layout-audit.md`).
- L-09 prose inline code still needs a `code` mapping in `website/src/mdx-components.tsx` (owner-dirty).
- At 1280 the 6 and 5 column DocTable tables of the Startup and Adoption sections still break `--ease-orbit-out` and similar tokens over 2 or 3 lines (16 tokens at 1280, 4 at 500): the shared token rule meeting narrow columns in a 678 px article; plan 23 rewrites those tables.
- Container limit carried from plan 06: between 1144 and 1190 px windows the article is 593 to 609 px but the docs root container is wider, so a table that cannot fit there still scrolls (not measured).
- Not looked at: reduced motion, widths other than 1280 and 500, the Time page slices beyond the 15000 px capture cap, scrollbars in an ordinary browser, 376 px and below.

## Files edited in the working tree only

| file | why |
| --- | --- |
| `website/content/components/choice-group.mdx` (untracked owner page) | L-04, `<Gallery column>` to `<Gallery>` in the Preview so the group is centred like its playground; one attribute, no prose; never staged. The other four Layout and data pages are unchanged (`untracked-report`: no change). |

Plan 06's note stands: `261108-kji-post.sh` was changed by plan 06 (matches the success line by its start); not touched here.

## Known Stubs

None.

## Threat flags

None. Only GET requests to `localhost:3001` through the localhost-only Chrome tool; no install, no push, no Worker or production call. Owner dev server and `website/.next` untouched.

## Self-Check: PASSED

`13b85b2` and `671da84` are ancestors of HEAD; `git diff --cached` is empty; `git status --porcelain` still 146 entries as at the start; the two commits hold only the five named tracked files (`git show --name-only`); no deletions in either commit; owner-check ok; `layout/layout-report.md` and `layout-audit.md` exist and name each page.
