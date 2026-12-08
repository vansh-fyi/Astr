---
phase: quick-261108-kji
plan: "08"
subsystem: docs-site
tags: [d-02, motion, time-ladder, app-ui-css, interactive-components]
requires: ["07", "01"]
provides:
  - Button, icon tile, toggle, text field, pressable (working tree), list row and nav bar tab motion on var(--time-f*) and var(--ease-orbit-*)
  - motion/probe-computed.js and motion/check-computed.py (computed and declared motion probe)
  - motion/after08.md (before and after table, reduced motion proof)
affects: [09, 13, 23, 24]
tech-stack:
  added: []
  patterns: [component copy measured outside .docs-root to separate component rules from the docs reduced-motion catch-all]
key-files:
  created: []
  modified:
    - website/src/components/app/app-ui.css
decisions:
  - "Reduced-motion guards that only removed colour or glow feedback (text field, nav bar tab) are deleted, not rewritten: nothing in those components moves, and A-02 keeps colour and glow at f21"
  - "The compact toggle thumb is a new rule (.app-toggle.is-sm .app-toggle-thumb, f13) and the reduced-motion guard names both thumb selectors, because the compact rule has higher specificity than the base"
metrics:
  duration: "about 1 hour 45 minutes"
  completed: 2026-11-08
status: complete
commits: 2
plan_head_before: 671da8490d754c7d3af89b39e375072b8719c269
plan_head_after: 1cdda21657ea07bbac0c02dd4f612ce10aad6019
actuals:
  tokens: 9000
  tasks: 3
  commits: 2
---

# Phase quick-261108-kji Plan 08: Interactive component motion on the Time ladder Summary

Every transition of the button, icon tile, toggle, text field, pressable, list row and nav bar tab in `app-ui.css` now names a Time step and an orbit curve (lift and squeeze f13, glow, border and colour f21, toggle thumb f21 or f13 on the compact size), proved in a real browser on seven component pages with motion on and with reduced motion emulated.

## Commits

- `34ae6a4` `feat(website): button and icon tile motion on the Time ladder and orbit curves (kji 81/24)`: tile and button transitions, their reduced-motion guard (transform transition gone, glow kept at f21), and the pressed-state duration override deleted. `app-ui.css`, 4 hunks staged by the helper (`audit t81` ok, +3 -6).
- `1cdda21` `feat(website): interactive component motion on the Time ladder (kji 82/24)`: toggle track and thumb, compact thumb rule, text field, nav bar tab label, and the three guards. `app-ui.css`, 6 hunks (`audit t82` ok, +8 -7).
- Working tree only, never staged: the three OWNER-LINE edits below.

## Per map row

- M-001 (lift, squeeze): tile, button and pressable `transform` from `0.4s cubic-bezier(0.215, 0.61, 0.355, 1)` to `var(--time-f13) var(--ease-orbit-out)`. Reduced motion removes the transform transition and the hover and pressed transform as before.
- M-002 (glow): `box-shadow 0.4s` (ease) to `var(--time-f21) var(--ease-orbit-out)` on tile, button, pressable. The guard for tile and button now keeps this transition under reduced motion (A-02).
- M-003 (pressed override): `transition-duration: 0.1s` deleted for button, tile, toggle track (HEAD) and pressable (owner line). Press and release are symmetric; no spring (A-03).
- M-004 (toggle thumb): `left 0.3s` to f21 on `--ease-orbit-in-out`, f13 on `.app-toggle.is-sm` (A-04). Reduced motion: no thumb travel, colour kept.
- M-005 (toggle colour and glow): track background, border-color, box-shadow and thumb background to f21 on orbit-out.
- M-006 (text field): border-color and box-shadow to f21 on orbit-out; guard deleted so colour and glow keep their duration (A-02, A-05).
- M-007 (nav tab label): color to f21 on orbit-out; guard deleted (A-02). The nav tiles and the centre action follow the tile rows.

## Gate results (post.sh web, scratch copy builds, owner server untouched on 3001)

- `t81` after `34ae6a4`: all gates passed, no NOT RUN, owner-check ok. `css-braces` ok after each edit.
- `t82` after `1cdda21`: all gates passed, no NOT RUN, owner-check ok (3 owner-line records at the end, see below), `css-motion --head` on the plan 08 selectors clean.
- `t83` (final tree, Task 3): all gates passed, no NOT RUN, owner-check ok. Disk free 9 GiB at the last reading (floor 8).
- `css-motion` on the plan 08 selectors (working tree): ok, 0 findings. Whole `app-ui.css`: 54 findings before the plan, 34 after; all 34 belong to plans 09 to 11 (cloud bar fill, spinner, startup, NOW pulse). `tsx-motion` on the four plan 08 TSX files: ok, no edit needed (they hold no motion); over `components/app`, `components/docs`: 2 findings, the two copy-confirmation timers (`code-block.tsx`, `color-chip.tsx`, excluded by A-13).
- Computed probe (`check-computed.py`): exit 0 on `/components/` button, icon-tile, toggle, text-field, nav-bar, pressable and list-row, motion on and reduced motion (14 runs). Values read: 0.047 s and 0.096 s on orbit curves; the compact thumb 0.047 s. Table in `motion/after08.md`.

## OWNER-LINE edits (working tree only, listed for the owner; `owner-line-report`)

All in `website/src/components/app/app-ui.css`, the owner's `.app-pressable` rules (task `t82`):

1. The `.app-pressable` rule: `transition: transform 0.4s cubic-bezier(0.215, 0.61, 0.355, 1), box-shadow 0.4s;` to `transition: transform var(--time-f13) var(--ease-orbit-out), box-shadow var(--time-f21) var(--ease-orbit-out);`.
2. The `.app-pressable:enabled:active` rule: `transition-duration: 0.1s;` removed.
3. The pressable reduced-motion guard: `.app-pressable { transition: none; }` to `.app-pressable { transition: box-shadow var(--time-f21) var(--ease-orbit-out); }`.

No edit was held (nothing committed depends on them). The still-spinner rule (W-066) belongs to plan 09 and was not touched.

## Deviations from Plan

**1. [Rule 3 - Blocking] Probe design.** The reduced-motion catch-all in `docs.css` (`.docs-root *`, `transition-duration: 0.01ms !important`, plan 09 / A-12) overrides every component transition inside the docs, so a plain computed read under emulated reduced motion shows `1e-05s` for everything and cannot tell whether the component rule is right. `probe-computed.js` therefore also measures a copy of each component outside `.docs-root` (scope "outside") and also reads the declared text of every matching rule (including hover, pressed and `@media` rules); `check-computed.py` tolerates exactly the docs 0.01 ms value under reduced motion, counts it in its output (`docs-catch-all-0.01ms=N`) and requires the outside copy and all declared text to be on the ladder. Result to know: inside the docs preview, glow and colour feedback is instant under reduced motion until plan 09 replaces the catch-all.

**2. [Plan text] Task 1 verify scope.** The button page also renders toggles (not yet rewritten in Task 1), so the Task 1 check ran as `check-computed.py --only .app-tile,.app-button`. Task 2 and 3 checks ran without `--only`.

**3. [Rule 1 - Bug in own tooling] Edit record.** The first `owner-line-edit` call used fragment strings and aborted at `stage`; I corrected the record to whole lines, re-registered, and removed the two stale fragment entries from `owner/OWNER_LINES.json` (helper state, not repository content).

**4. Reduced-motion guards.** The plan says to keep every reduced-motion rule; the signed decisions (A-02) say colour and glow keep their duration, so the text field and nav tab guards (which only removed colour and glow) were deleted and the tile, button, pressable and toggle guards were narrowed to remove movement only.

## Not covered

- Hover and pressed states were not forced in the browser (no pseudo-class forcing in the CDP script); their declared text was checked instead.
- Flutter mirrors (plan 17) and the Timing sections on the pages (plans 12 to 14) are not part of this plan.

## Known Stubs

None.

## Threat flags

None. GET requests to `localhost:3001` only; no install, push, Worker or production call; `website/.next` and the dev server untouched; no owner hunk staged (`audit` ok on both commits, index empty after each).

## Self-Check: PASSED

`34ae6a4` and `1cdda21` are ancestors of HEAD; `git rev-list --count 671da84..HEAD` is 2; each commit holds only `website/src/components/app/app-ui.css` and no deletion; index empty; 146 dirty or untracked paths as at the start; `after08.md`, `probe-computed.js`, `check-computed.py` exist.
