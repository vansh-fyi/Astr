---
phase: quick-261108-kji
plan: "05"
subsystem: layout-audit
tags: [d-03, audit, probe, docs-site, time-page, consolidation]
requires: ["04"]
provides:
  - audit-B.md, the Time page audit (findings L-50 to L-63, all OPEN)
  - layout-audit.md, the consolidated audit of plans 04 and 05 with a fix plan, rule and files per row
  - Time page probes and slices at 1280 and 500 (whole page), the two sibling pages Spacing and Typography
affects: [06, 07]
tech-stack:
  added: []
  patterns: [DOM probe plus screenshot audit through the localhost-only Chrome tool, a tall-page copy of the tool for pages over 15000 px]
key-files:
  created:
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/layout/audit-B.md
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/layout/layout-audit.md
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/layout/ (probe-time-*.json, probe-spacing-*.json, probe-typography-*.json, probe-time.js to probe-time4.js and their results, cdp-tall.cjs, time-*, spacing-*, typography-* slice PNGs)
  modified: []
decisions:
  - "30 findings (L-01..L-16, L-50..L-63) consolidate to 25 rows: 06 gets 7, 07 gets 8, owner gets 10; no SPLIT NEEDED"
  - "L-02, L-03, L-05, L-06 reassigned from 07 to owner (content decisions, plan 07 must not rewrite prose); L-10, L-11 and the Time code lines fixed once in CodeBlock; L-12 and L-13 go to 07 because they live in app-ui.css"
  - "The Time page is clean on scale and framing; what is off is table and token handling at 500, plot text scale, and page length and subject mix"
metrics:
  duration: "about 70 minutes"
  completed: 2026-11-08
status: complete
commits: 0
plan_head_before: a8875bd609c8da9927aec459e7b4859a71ffc4d2
plan_head_after: a8875bd609c8da9927aec459e7b4859a71ffc4d2
actuals:
  tokens: 17500
  tasks: 3
  commits: 0
---

# Phase quick-261108-kji Plan 05: Layout audit B (Time page) and the consolidated audit Summary

The Time page was captured whole at 1280 and 500 px from the owner's dev server (read only), probed, compared with Spacing and Typography and audited against `website/AGENTS.md`: 14 findings, none fixed. They were then merged with the 16 findings of plan 04 into one table of 25 rows, each assigned to plan 06, plan 07 or the owner, with the rule, the AGENTS.md rule it restores and the files to touch with their git state. Nothing in the repository changed and nothing was committed (HEAD still a8875bd, index empty, watch check `p05` passes).

## What ran

- Task 1: `watch.sh record p05` (75 paths). `probe.js` evaluated on `/time` at 1280 and 500, on `/spacing` and `/typography` at both widths, and on `/time` at 500 with reduced motion. All slices of the Time page: 7 at 1280 (page 16757 px) and 11 at 500 (page 20961 px). The shared Chrome tool caps a page at 15000 px, which would have cut the last 1757 and 5961 px, so a copy with the cap raised by an environment variable was used (`layout/cdp-tall.cjs`; the plan 03 tool was not changed, same localhost and GET only guards). Also: whole page at 500 with reduced motion (11 slices), a 1280 shot after a 2 s wait, four targeted clips of the startup example at waits of 700, 1000, 1300 and 1900 ms with a montage, and the first three slices of Spacing and Typography at both widths. Four Time specific read-only probes were written (display maths, plot scale, frames, legends, lanes, phone frame, captions, cell widths, code that wraps inside a token, characters per line).
- Task 2: `audit-B.md` written (L-50 to L-63, with a list of what is well formed). Source read: `time.mdx`, `time-demos.tsx`, `time-demos-client.tsx`, `docs.css` (table, caption, code, plot, legend, lane and KaTeX rules), `documentation.tsx`, `code-block.tsx`, `source.tsx`, `scale-source.tsx`, `app-startup-timeline.tsx`.
- Task 3: `layout-audit.md` written: 25 rows, fix_plan on every row, files with clean, owner-dirty or untracked state, a rule per shared finding, a sizing note.
- All three verify lines were run and pass: probe and slice files exist, port 3001 still listens (pid 11835), `audit-B.md` parses (14 findings, every one with class and OPEN), `layout-audit.md` parses (25 rows, each with `06`, `07` or `owner`, `fix_plan` and `sizing` present), the watch check passes.

## Time page findings in brief (full evidence in `layout/audit-B.md`)

- Five of nine tables scroll sideways at 500 and cut off their last column: the duration ladder 531, the Ease table 575, the spring table 465, the startup timeline 576, the adoption table 530 (the Timing lines table is 449); four of the five captions are cut mid sentence. At 1280 all nine fit. The siblings have no sideways table (L-50 merged into L-07, L-52).
- Code tokens break inside the token: `--ease-orbit-in-out` over 3 lines at 1280 and 5 at 500, `--fill` split, `--` over `time-fN` in prose, a spring table column of 59 px with one word per line (L-54 merged into L-09).
- The duration ladder and Ease table are hand-made tables that a shared fix will not reach (L-51); the one wide equation wraps inside the formula at 500 because a one line `$$` renders as inline maths and the display scroll rule never applies (L-55).
- The plots are drawn in a 309 unit viewBox shown at 377 px, so labels render at 12.2 px (not a type step) and strokes at 3.66 and 2.44 px (L-56); the keys are ragged centred rows (L-57); the lanes hug the left at 1280 (L-58); KaTeX draws at 19.36 px (L-59); captions run 126 to 143 characters per line at 1280 (L-53); the `scale.css` excerpt has two single lines of 6423 and 6314 px (L-60 merged into L-10).
- Owner decisions: the page is 3.5 times the height of Spacing and Typography with ten sections and nine tables (L-61); the startup and adoption sections are 28.8 percent of the page and D-01 and plan 23 rework them (L-62); the startup example's Home mock is replaced by D-01 (L-63).
- Well formed: no page overflow at either width (also with reduced motion), no leak or clipped control, every non-maths text on a type step, no off-scale padding, margin, gap or radius, regular rhythm, ten declared sections equal ten rendered and ten in the outline, one `CodeTabs` with two panels, shared demo frames with the narrow padding rule.

## Consolidated list (full text in `layout/layout-audit.md`)

- 06 (7 rows): L-07 tables stack as label and value pairs below the narrow container and long tokens break only at the cell edge (merges L-08, L-50); L-09 identifiers are atomic code (merges L-54); L-10 `CodeBlock` wraps long lines with a hanging indent (merges L-11, L-60); L-15 viewport units in docs chrome (the full height menu drawer is kept and reported); L-52 captions never wider than the visible column; L-53 captions capped by `--measure`; L-59 KaTeX base size to a type step. Files: `docs.css`, `documentation.tsx`, `code-block.tsx` (all clean).
- 07 (8 rows): L-51 Time tables take the shared table hook; L-55 the wide equation as display maths; L-56 plots drawn at scale 1; L-57 left aligned keys; L-58 lanes centred; L-12 playground collapse at the f610 token; L-13 `.app-stage` narrow padding; L-04 Choice group Preview gallery. Files: `time-demos.tsx`, `time-demos-client.tsx`, `docs.css`, `time.mdx` (clean), `app-ui.css` (owner-dirty, helper), `choice-group.mdx` (untracked, working tree only).
- owner (10 rows): L-01 Screen structure; L-02 Screen second playground and loose excerpt; L-03 duplicate Preview; L-05 section lead lines; L-06 notes for app facts; L-14 card inside the ink stage; L-16 reading measure; L-61 Time page length; L-62 startup and adoption sections; L-63 startup example Home mock (recommend leave to D-01).
- Sizing: plan 06 is 7 rows, 3 files, 2 working tasks of 3 and 1 files; plan 07 is 8 rows, 6 files, 2 working tasks of 4 and 2 files. `SPLIT NEEDED: no`; nothing was trimmed to fit.

## Deviations from Plan

**1. [Rule 3 - Blocking] The Chrome tool cannot capture a page over 15000 px.** The Time page is 16757 and 20961 px tall, so the plan 03 tool capped it and would have silently dropped the end of the page (the Usage section). A copy `layout/cdp-tall.cjs` raises the cap through an environment variable and adds an optional single clip; the original tool is untouched. The first capture (cap 15000) was replaced by the full capture; no truncated file remains.

**2. Four findings reassigned from the default mapping** (documented in the first section of `layout-audit.md`): L-02, L-03, L-05, L-06 go to `owner` instead of 07 because plan 07 may not author prose or restructure untracked owner pages beyond mechanical corrections; L-10 and L-11 are fixed once in `CodeBlock` (plan 06) instead of in `playground.tsx` and `source.tsx`.

**3. Plan file lists are wider than the findings need.** Plan 06 names `demo-controls.tsx`, `code-tabs-client.tsx` and `code-tabs.tsx`, plan 07 names four Layout and data pages besides `choice-group.mdx`; no finding touches them, and the consolidated audit tells the plans to touch only the files named in their rows.

## Not run

- Images not looked at (numbers only): `time-500-reduced-*` (the reduced motion probe is identical in layout and widths), the other `time-1280-t2000-*` slices, Spacing at 1280, Spacing 500 slices 2 and 3, Typography 500 and Typography 1280 slices 2 and 3.
- A shot at a precise time of the startup sequence: the sequence starts at page mount and the waits are counted after network idle, so the clips are only a rough sample (700 ms: the brand held; 1000, 1300, 1900 ms: after the exit).
- Whether a scrolling table or code block draws a scrollbar in an ordinary browser (the capture browser hides scrollbars).
- Widths other than 1280 and 500; real devices; any fix (this plan fixes nothing).

## Known Stubs

None.

## Auth gates

None.

## Threat flags

None. The only network access was GET requests to `localhost:3001` through the localhost-only Chrome tool (and its tall copy, which keeps the same guards); one page at a time, no server stopped or built into; no Chrome process or temp profile remained.

## Self-Check: PASSED

`audit-B.md`, `layout-audit.md`, `cdp-tall.cjs`, the five required probe files (`probe-time-1280`, `probe-time-500`, `probe-spacing-1280`, `probe-spacing-500`, `probe-typography-500`) and 11 and 7 Time slices at 500 and 1280 exist; HEAD is a8875bd and `git diff --cached` is empty; `bash 261108-kji-watch.sh check p05` passes; the owner's dev server (pid 11835) still listens on port 3001; `commits: 0` as the plan requires.
