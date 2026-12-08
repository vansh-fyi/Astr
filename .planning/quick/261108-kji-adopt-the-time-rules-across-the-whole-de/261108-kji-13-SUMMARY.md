---
phase: quick-261108-kji
plan: "13"
subsystem: docs-site
tags: [d-02, d-04, timing, doc-timing, components]
requires: ["12"]
provides:
  - "DocTiming: the one way a component page states its timing; steps and curves in, milliseconds read from the Time port"
  - "Timing sections (last in the page and in its outline) on Button, Icon tile, Toggle, Theme, Pressable, Focus and hit targets, Screen, List row, Choice group, Readout and Hourly forecast"
status: complete
commits: 3
plan_head_before: 0aba69f9f0d46324c32de7b55b7749c08c737188
plan_head_after: f80d0bd4d0ced188e92ca179ef65af1ac657a094
key-files:
  modified:
    - website/src/components/docs/documentation.tsx
    - website/src/mdx-components.tsx
    - website/content/components/button.mdx
    - website/content/components/icon-tile.mdx
    - website/content/components/toggle.mdx
    - website/content/components/theme.mdx
    - website/content/components/pressable.mdx
    - website/content/components/focus-and-hit-targets.mdx
    - website/content/components/screen.mdx
    - website/content/components/list-row.mdx
    - website/content/components/choice-group.mdx
    - website/content/components/readout.mdx
    - website/content/components/hourly-forecast.mdx
actuals:
  tokens: 28000
  tasks: 3
  commits: 3
---

# Phase quick-261108-kji Plan 13: DocTiming and the Timing sections of eleven component pages Summary

A shared `DocTiming` server component renders a Timing table from a step and a curve per row, reading the millisecond figure from `durationMs` of the Time port (no number is typed on a page), and eleven component pages now carry a Timing section, last in the page and in its outline.

## Commits

| Task | Hash | Files | What |
| --- | --- | --- | --- |
| t131 | `7102a92` | `documentation.tsx`, `mdx-components.tsx`, `button.mdx` | DocTiming, registered beside DocTable; Button page is the tracer |
| t132 | `c7f362e` | `icon-tile.mdx`, `toggle.mdx` | Timing sections |
| t133 | `f80d0bd` | `theme`, `pressable`, `focus-and-hit-targets`, `screen`, `list-row`, `choice-group`, `readout`, `hourly-forecast` (`.mdx`) | Timing sections |

All website files were tracked and clean at HEAD 0aba69f (the owner's work in progress was committed earlier), so the plan's "untracked owner pages, working tree only" handling did not apply: the eight former owner pages are committed with whole-file explicit `git add`. Task 3's "no commit" and the plan's "three commits" became three commits of whole files (t131, t132, and the other eight pages as t133).

## DocTiming

Props: `rows` (`moves`, `step` f13 to f144, `curve` one of orbit-in, orbit-out, orbit-in-out, spring, spring-soft, linear), optional `reduced` sentence, optional `note` sentence above the table, and `none` for a component that does not move. A table shows What moves, Step (for example `f21, 96 ms, --time-f21`), Curve (`--ease-orbit-out`) and Dart (`AstrTime.f21, AstrCurves.orbitOut`), then the reduced-motion sentence and a link to the Time page rules. `none` renders one sentence and says reduced motion changes nothing. The spring curves throw at build time at any step but f89. It is built on `DocTable`, so no CSS was added (`docs.css` untouched; the plan listed it only as a conditional).

## What each page says (all milliseconds from the port)

| Page | Timing |
| --- | --- |
| Button, Icon tile | Hover lift and press squeeze, and release: f13 (47 ms), orbit-out. Glow, border, fill: f21 (96 ms), orbit-out. Reduced motion removes lift and squeeze, keeps the glow |
| Toggle | Thumb travel f21 (f13 compact), orbit-in-out. Track colour, glow, thumb colour f21 orbit-out. Reduced motion removes thumb travel, keeps colour and glow |
| Pressable | The Time page line (f13 or f21 on orbit-out; reduced motion removes movement and keeps the glow), the same two rows, and "the focus ring itself is drawn at once" |
| List row | Static without a callback; with a callback it follows Pressable (same two rows) |
| Choice group | Group does not move, selection shows at once; each choice follows Button (same two rows) |
| Screen | The Time page line (introduction ends 1752 ms, exit ends 2160 ms at the earliest) plus 12 ladder rows: logo fade f55, dip f21, spring release f89, ring grow f89, ring Mag fade f89 linear, wordmark f55, status in f55 / out f55 orbit-in, exit f55 orbit-in-out, hand-off f55, logo loader rise and settle f89, turn f55 |
| Theme, Focus and hit targets, Readout, Hourly forecast | `none`: nothing moves (focus ring and hit target drawn at once; meter drawn at its value) |

## Deviations from Plan

1. **[Rule 1 - Bug] Stale statements on the Toggle page.** The new Timing section would have contradicted two sentences that plan 08 made untrue for the web: the Implementation note "Reduced motion removes the track and thumb transitions" and the tokens row "0.3s, off with reduced motion". Edited in `toggle.mdx` (commit c7f362e): the note now says the web keeps colour and glow and removes thumb travel, and that Flutter still removes both until its toggle moves onto the Time steps; the CSS cell of the Motion row now names `--time-f21` / `--time-f13`. The Dart cells (`Duration(milliseconds: 300)`) are left, they describe Flutter today; plan 17 changes them.
2. **[Rule 3 - Blocking] Gate scratch copy was damaged.** The first `post.sh web t131` failed at step 7 with `Cannot find module '@swc/helpers/_/_interop_require_default'`: `@swc/helpers/package.json` was missing in the scratch `node_modules` clone under `$TMPDIR/astr-kji-gate` (directory modified 03:35, not by this plan; likely the disk clean-up). I deleted only the gate's own `node_modules.lock.sha256` file so the gate script's own logic re-cloned `node_modules` into the scratch copy (copy on write, owner's `website/node_modules` untouched). All later gate runs passed.
3. **Plan-text differences.** The plan's `docs.css` file was not needed. Task 2 and 3 handling of "untracked owner pages" (`untracked-snapshot`, never stage) did not apply (orchestrator note); the watch baseline `p13` was recorded for this plan (the `wip` baseline was already in use). The plan's output line names a `12` summary; this file is the 13 summary.

## Verification

- Website gate (`post.sh web`), scratch copy, all ten steps, `RESULT: all website gates passed`, zero NOT RUN: t131 (`baseline/gate-t131.txt`, passed on the second run after deviation 2), t132 (`gate-t132.txt`), t133 (`gate-t133.txt`). Gate steps: tsc, lint, guarded sync, sync --check, static check, scratch refresh, webpack build, turbopack build, `check --http prod` on port 3107, dev server and `.next` untouched.
- `page-timing` guard: ok on all 11 pages (button, icon-tile, toggle, theme, pressable, focus-and-hit-targets, screen, list-row, choice-group, readout, hourly-forecast). `css-braces` ok on `docs.css` (unchanged).
- Browser (owner's dev server, GET only, via the CDP script): all 11 pages return 200 with `#timing` the last section and `Timing` the last outline link; figures read 47, 96, 408, 840, 1752, 2160 ms where rows exist; Button and List row screenshots looked at at 1280 and 500 px (table and stacked layout read fine). The Screen page screenshot is capped at 15000 px and did not reach the Timing section; its content was read through the DOM instead.
- `owner-check` ok after each task; `watch check p13` ok after the last commit; index empty; no deletions in any commit.

## Notes for the owner

- The Dart column names `AstrTime` and `AstrCurves` from the naming contract. They do not exist until plan 16 (the Time page says the same); the pages are consistent once plans 16 to 18 land.
- The layout finding L-01/L-02 (Screen page structure) was not touched: only Timing sections were added. The Screen Timing table is long (12 rows); that is a content choice for the owner to shorten.
- Spinner (existing Timing line), Dialog, Sheet, Status, Toast, Text field, Nav bar, Cloud bar and the others are plans 14 and 15.

## Known Stubs

None.

## Threat Flags

None. The plan's threat register (T-kji-34, -35) concerned owner hunks and untracked pages; none remained, and `owner-check` passed throughout.

## Self-Check: PASSED

Commits `7102a92`, `c7f362e`, `f80d0bd` are ancestors of HEAD; `documentation.tsx` contains `DocTiming`; all 11 pages contain `DocTiming` and `id: "timing"`.
