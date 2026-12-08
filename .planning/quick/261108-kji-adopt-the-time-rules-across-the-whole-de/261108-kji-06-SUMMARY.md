---
phase: quick-261108-kji
plan: "06"
subsystem: docs-shell
tags: [d-03, docs-site, tables, code-block, katex, layout-audit]
requires: ["05"]
provides:
  - DocTable that stacks rows as label and value pairs below the narrow container, with identifiers as code made of unbroken pieces and the caption outside the scrolling box
  - CodeBlock lines that wrap with a hanging indent instead of being cut
  - docs.css viewport units replaced, captions capped by the measure, KaTeX base size on a type step
affects: [07]
tech-stack:
  added: []
  patterns: [data-label plus data-stack table hook, tokenPieces with wbr, figure and figcaption for table captions]
key-files:
  created: []
  modified:
    - website/src/components/docs/documentation.tsx
    - website/src/components/docs/code-block.tsx
    - website/src/components/docs/docs.css
decisions:
  - "Stack rows under the docs root container (f610) like every other docs rule; not the article, because making the article a container would change what every existing container rule inside it measures"
  - "Identifiers break only between pieces (after a dot, bracket, slash, or a dash that follows a letter or digit), so a table that fits shows tokens whole and one that does not breaks them at structural points"
  - "The caption of a DocTable moves to a figcaption outside the scrolling wrapper"
metrics:
  duration: "about 3 hours across two sessions"
  completed: 2026-11-08
status: complete
commits: 2
plan_head_before: a8875bd609c8da9927aec459e7b4859a71ffc4d2
plan_head_after: fd9a57204d80cf9b351662f76ce98df1e517768c
actuals:
  tokens: 21000
  tasks: 3
  commits: 2
---

# Phase quick-261108-kji Plan 06: Shared docs components and docs.css Summary

The seven shared findings of the layout audit are fixed once in the shared docs components and `docs.css`, in two commits, with no page touched. No audited page overflows horizontally at 500 or 1280, and no DocTable table on the eight component pages scrolls sideways at either width.

## Commits

- `c5bcc48` `fix(website): shared docs components and shell styles from the layout audit, tables reflow on a narrow article (kji 61/24)`: `documentation.tsx`, `code-block.tsx`, `docs.css`.
- `fd9a572` `fix(website): docs shell framing and spacing match the older component pages (kji 62/24)`: `docs.css` only.

## Per finding

- L-07 (merges L-08, L-50) FIXED: `DocTable` writes the column head on every cell (`data-label`) and marks the table `data-stack`; under the f610 container the shell stacks rows as label and value pairs (head visually hidden, roles kept), cell text is wrapped in one `.docs-cell` so the pair stays two columns. `overflow-wrap: break-word` on cells. Hand-written tables (no `data-stack`) keep their old `min-width` and wrapping rule until plan 07 moves them to the hook.
- L-09 (merges L-54) PARTLY FIXED: in cells any `--token`, `Astr...` name or `Class.member` becomes code even without backticks, made of pieces that never break inside; `calc(var(--time-f144) * 2)` breaks only at its spaces. OPEN: inline code in running prose, because MDX writes a plain code element and the hook is a `code` mapping in `website/src/mdx-components.tsx` (owner-dirty, not a plan 06 file).
- L-10 (merges L-11, L-60) FIXED: `.docs-code-text` wraps with `pre-wrap` beside the line number gutter; text, numbers and the Copy text are unchanged.
- L-15 FIXED: `.docs-dialog` top f89 and max-height f610, results f377, mobile dialog width `min(f377, 100% less f34)`. The full height drawer (`height: 100dvh`, `docs.css` 55 and 1035) is kept and reported, as the audit says. `top: 16vh` was also replaced (not listed in the row, same rule).
- L-52 FIXED for DocTable (caption is a `figcaption` outside the wrapper); hand-written tables keep the caption inside until plan 07 L-51.
- L-53 FIXED: captions of demos, DocTable and legacy tables capped at `--measure` (about 479 px at 10 px).
- L-59 FIXED: unlayered `.katex` size is a type step (20 in body, 16 in cells and notes, 13 in captions); Time at 1280 went from 19.36 (527 nodes) to 20.

## Probe numbers (owner dev server, live, read only; `layout/before06-probe-*`, `layout/after06-probe-*`, summary by `layout/sum06.py`)

- Document and article horizontal overflow: false before and after on all 9 pages at both widths.
- Tables that scroll sideways, eight component pages (17 tables): 500 px 10 before, 0 after; 1280 px 1 before (Screen tokens), 0 after.
- Time page: 500 px 5 of 9 tables scrolled before, 1 after (the hand-written duration ladder, plan 07 L-51); 1280 px 0 and 0.
- Code scrollers (pre and code lines): 2 to 8 per page before, 0 after on all audited pages; Time 1280 had two lines of 6423 and 6314 px.
- Leaks outside the article: 0 before and after. Controls clipped: 0 and 0.
- Wrapped table cells on Time at 500: 197 before, 83 after.
- Page heights grow because rows stack and code wraps instead of scrolling: Screen 500 13893 to 18664, Readout 500 4380 to 5098, Time 500 20961 to 22822; at 1280 +2 to +15 percent (Time 16757 to 17554).

## Gates (post.sh web)

- `t61` (after c5bcc48): all 10 steps ran and the gate printed its success line, but post.sh rejected it (see deviation 1). The log was `baseline/gate-t61.txt`.
- `t62` (after fd9a572): website gate ok, no NOT RUN, owner-check ok (index empty, 36 untracked owner files intact, 25 tracked files match a recorded state, 0 owner-line records). tsc, lint, guarded sync, sync --check, static check, webpack build, turbopack build and `check --http prod` all ran in the scratch copy.
- `t63` (final tree, with watch baseline `p06`): website gate ok, no NOT RUN, owner-check ok, watch ok. Owner dev server pid 11835 still listens on 3001. Disk free was 9.7 GiB (floor 8).
- `css-braces` ok after every stylesheet edit.

## Deviations from Plan

**1. [Rule 3 - Blocking] post.sh web demanded an exact success line.** The gate prints `RESULT: all website gates passed (builds ran in a scratch copy; ...)`; post.sh matched with `grep -qxF`, so every `web` run would fail even when the gate passed (the Flutter branch already matched by prefix; the stub tests of plan 03 never used the real gate). Changed the check in `261108-kji-post.sh` to match the line by its start. No assertion of any gate or check script was weakened. Later plans benefit; the orchestrator should know the file changed.

**2. Task 3 verify script.** `d.get('pageOverflow')` is always a non-empty dict, so as written it can never pass. Replaced by the probe's own booleans (`documentOverflows`, `articleOverflows`): all false.

**3. Plan file list vs rows.** `demo-controls.tsx`, `code-tabs-client.tsx`, `code-tabs.tsx` were not touched (no row names them).

**4. Mid-task fix, not committed separately.** The first stacked layout put each child of a cell in its own grid row; wrapped cell content in `.docs-cell` before the first commit (seen in a screenshot).

## Held, open or not done

- L-09 prose inline code (needs `mdx-components.tsx`, owner-dirty).
- Container limit of the stack rule: between 1144 and 1190 px windows the article is about 593 to 609 px while the root container is not under f610, so a table that cannot fit there still scrolls as before (not measured).
- Hand-written tables (Time ladder and Ease, ratio, layout, ladder, sky tables) keep the old rule until moved to the hook (plan 07 for Time).
- Not looked at: Screen 500 slices beyond the capture cap, other audited pages' slices beyond those viewed (Readout 500 API tokens and Variant, List row 1280 code, Time 500 spring), reduced motion, widths other than 1280 and 500, scrollbars in an ordinary browser.
- 14 px KaTeX script size (from 13.55) is a fraction KaTeX computes, as the audit said.

## Known Stubs

None.

## Threat flags

None. Only GET requests to `localhost:3001` through the localhost-only Chrome tool; no install, no push, no Worker or production call.

## Self-Check: PASSED

`c5bcc48` and `fd9a572` are ancestors of HEAD; the two commits hold only `website/src/components/docs/` files; index empty; `git status --porcelain -- lib test website/content/flutter` empty; owner untracked files unchanged; `layout-audit.md` updated (7 rows marked, L-09 partly).
