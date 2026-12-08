---
phase: quick-261108-kji
plan: "04"
subsystem: layout-audit
tags: [d-03, audit, probe, docs-site]
requires: ["03"]
provides:
  - in-page layout probe (layout/probe.js) and two read-only helper probes (probe-tables.js, probe-code.js)
  - 16 probe results and 51 slice images of eight pages at 1280 and 500 px
  - audit-A.md with findings L-01 to L-16, all OPEN
affects: [05, 06, 07]
tech-stack:
  added: []
  patterns: [DOM probe plus screenshot audit through the localhost-only Chrome tool]
key-files:
  created:
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/layout/probe.js
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/layout/probe-tables.js
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/layout/probe-code.js
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/layout/audit-A.md
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/layout/ (probe-<slug>-<width>.json, probe-tables-*.json, probe-code-*.json, slice PNGs, crops/)
  modified: []
decisions:
  - "Findings are numbered L-01..L-16 with a fix class; two are owner decisions with options (L-01 Screen structure, L-14 card inside stage), one more is a measure decision (L-16)"
  - "Layout and data pages are clean on scale (type, spacing, radius): the off-putting impression comes from content shape and from a few shared table and code presentation defects, not from off-scale values"
metrics:
  duration: "about 60 minutes"
  completed: 2026-11-08
status: complete
commits: 0
plan_head_before: a8875bd609c8da9927aec459e7b4859a71ffc4d2
plan_head_after: a8875bd609c8da9927aec459e7b4859a71ffc4d2
actuals:
  tokens: 60000
  tasks: 2
  commits: 0
---

# Phase quick-261108-kji Plan 04: Layout audit A (Layout and data pages) Summary

The five pages of the sidebar group "Layout and data" (Screen, List row, Choice group, Readout, Hourly forecast) and the comparators Button, Nav bar and Pill were captured at 1280 and 500 px from the owner's dev server, read only, measured with an in-page probe, and audited against `website/AGENTS.md`. Sixteen numbered findings, none fixed. Nothing in the repository changed and nothing was committed (HEAD still a8875bd, index empty, watch check passes).

## What ran

- Task 1: `watch.sh record p04` (75 paths); `layout/probe.js` written (measurement groups: viewport, shell, pageOverflow, scrollers, leaks, tables, fontSizes, offSizeText, offScale, sections, frames, proseLines, viewportTiedRules, controls, rhythm, tightGaps, duplicatePreview, playground, stages); all 8 pages shot at 1280 (slice 2400) and 500 (slice 2000) and probed at both widths: 16 `probe-<slug>-<width>.json`, 51 slice PNGs; one extra probe on Screen at 500 with reduced motion (`probe-screen-500-reduced.json`, `reducedMotion: true`, same layout as without). The probe was first run on Button at 500 as a smoke test, then (after adding the rhythm, duplicate preview and playground groups) all 16 were re-run so every file comes from the same probe.
- Task 2: `audit-A.md` written. Two extra read-only probes were added to find root causes (`probe-tables.js` on six pages at 500 and Screen at 1280, `probe-code.js` on all 16 page and width pairs). The source MDX of the eight pages and the relevant lines of `docs.css`, `app-ui.css`, `documentation.tsx` and `source.tsx` were read to name root causes.
- Verify lines of both tasks passed: 16 probe files and slice images exist, the probe returns the six required groups, port 3001 still listens, `audit-A.md` parses (16 rows, all with a fix class and OPEN), the watch check passes.

## Findings in brief (full text, evidence and root causes in `layout/audit-A.md`)

- Screen (L-01, L-02): 12266 px tall (2.1 times Button, 4.8 times Pill); Variants alone is 4075 px, holding two playgrounds, five paragraphs up to 1852 characters, an 8-row timeline table; Preview holds two components; a loose Dart excerpt sits outside the one CodeTabs. Owner decision: where the startup specification lives (relevant before plans 11 and 12).
- List row, Choice group, Readout, Hourly forecast: Preview is identical to the playground default (L-03, also Pill); sections have no lead description unlike Button and Nav bar (L-05); app-behaviour text is body prose, no `DocNote` (L-06). Choice group Preview is left-pinned and stretched while its playground centres it (L-04).
- Shared causes: tables with plain-text unbreakable identifiers scroll sideways at 500 and cut the last column (L-07; Screen tokens also at 1280, L-08); tokens wrap inside the token (L-09); `CssExcerpt` prints one-line owner rules so half the lines overflow (L-10) and generated Variant one-liners are cut (L-11); the playground collapses at a `38rem` literal, not the f610 breakpoint (L-12); `.app-stage` keeps f34 padding at narrow widths while `.docs-preview` drops it (L-13); viewport units in docs chrome dialogs (L-15).
- Owner decisions: card inside the ink stage, a box in a box (L-14); reading measure 76ch measured at 84 to 96 characters per line on all pages (L-16).
- Well formed (list in the audit): no page overflow, no leak, no clipped control, every font size on a type step, no off-scale padding, margin, gap or radius on the five pages, regular f21 and f55 rhythm, shared frame classes, correct five-section structure.

## Deviations from Plan

None in scope. Notes:

1. The plan caps zoomed slices at six: six crops were made (`layout/crops/`), five were viewed, `hourly-forecast-500-tokens.png` was created but not viewed.
2. `probe.js` was extended once after the first Button smoke run (rhythm, duplicate preview, playground groups) and all 16 probe files were regenerated afterwards, so the audit does not mix two probe versions. The `probe-tables.js` and `probe-code.js` helpers are additions beyond the plan, created inside `layout/` only.
3. The capture browser hides scrollbars, so whether scrolling tables and code blocks show a scrollbar in an ordinary browser is not measured (stated in the audit).

## Not run

- Images not looked at (numbers only): Nav bar 1280, Pill 500, the full Choice group and Readout 1280 slices (their top crops were viewed), slices 3 and higher of every page.
- Widths other than 1280 and 500; real devices; the Time page (plan 05).

## Known Stubs

None.

## Auth gates

None.

## Threat flags

None. The only network access was GET requests to `localhost:3001` through the localhost-only Chrome tool; no server was stopped or built into; Chrome processes and temp profiles were cleaned up after every run (no `astr-kji-cdp` process or directory remained).

## Self-Check: PASSED

`audit-A.md`, `probe.js`, 16 probe JSON files and 51 slice PNGs exist; HEAD is a8875bd, `git diff --cached` is empty, `bash 261108-kji-watch.sh check p04` passes (75 paths, source hash unchanged); the owner's dev server (pid 11835) still listens on port 3001; `commits: 0` as the plan requires.
