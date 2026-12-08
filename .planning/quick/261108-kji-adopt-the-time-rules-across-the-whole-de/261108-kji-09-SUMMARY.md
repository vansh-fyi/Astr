---
phase: quick-261108-kji
plan: "09"
subsystem: docs-site
tags: [d-02, motion, time-ladder, app-ui-css, docs-shell]
requires: ["08"]
provides:
  - Cloud bar fill, spinner turn and graph NOW pulse on var(--time-f*) and var(--ease-orbit-*)
  - Docs shell transitions on the ladder, local --docs-ease removed, reduced-motion catch-all replaced by movement guards
  - motion/after09.md and the extended motion/probe-computed.js
affects: [10, 11, 13, 18, 23, 24]
tech-stack:
  added: []
  patterns: [copy-confirmation timers and demo custom properties carry motion-allow markers]
key-files:
  created: []
  modified:
    - website/src/components/app/app-ui.css
    - website/src/components/docs/docs.css
    - website/src/components/docs/code-block.tsx
    - website/src/components/docs/color-chip.tsx
decisions:
  - "Spinner and pulse are single periods (f89 linear, f144 orbit-in-out): A-07 and A-08 decided the 1:2:4 loop rule does not apply, so the plan's calc multiples were not used"
  - "The docs reduced-motion catch-all is replaced by explicit movement guards (A-12): lift and zoom stop, the bento shadow and all colour feedback keep f21"
status: complete
commits: 2
plan_head_before: 1cdda21657ea07bbac0c02dd4f612ce10aad6019
plan_head_after: dc5997a009924df0989f4d6220b708c1541fa13d
actuals:
  tokens: 5000
  tasks: 3
  commits: 2
---

# Phase quick-261108-kji Plan 09: Indicator, graph and docs shell motion on the Time ladder Summary

The cloud bar fill (f55, orbit-out), spinner turn (f89 linear), graph NOW pulse (f144, orbit-in-out) and every docs shell transition (f13 lifts and zoom, f21 colour and shadow, orbit-out) now name Time tokens, with the shell's local curve and its 0.01 ms reduced-motion catch-all removed, proved in a real browser with motion on and with reduced motion emulated.

## Commits

- `df5a44f` `feat(website): indicator and graph motion on the Time ladder (kji 91/24)`: `app-ui.css`, 3 hunks staged by the helper (`audit t91` ok, +3 -3). Cloud bar fill M-008, spinner M-009, pulse M-010.
- `dc5997a` `feat(website): docs shell transitions on the Time ladder (kji 92/24)`: `docs.css`, `code-block.tsx`, `color-chip.tsx` (all tracked and clean before the edit; plain `git add` of the three paths). M-025 to M-029, M-031, A-13 markers.
- Task 3 (probe, record) wrote only planning files; nothing to commit.

## Per map row

- M-008: `.app-cloudbar-fill` `width 1s cubic-bezier(...)` to `width var(--time-f55) var(--ease-orbit-out)`. Guard (`transition: none`) kept.
- M-009: `.app-spinner` `app-spin 1s linear infinite` to `app-spin var(--time-f89) linear infinite`. Guard kept. `.app-spinner.is-still { animation: none; }` (W-066, OWNER-LINE by position) carries no duration or curve, so there was nothing to rewrite and no owner-line record was made.
- M-010: `.app-pulse` `2s ease-in-out` to `var(--time-f144) var(--ease-orbit-in-out)`. Guard kept. The owner's `@keyframes app-pulse` (W-046) has no timing and is untouched.
- M-025: sidebar link, outline link and search result colour, background and shadow to f21 on orbit-out.
- M-026: colour chip and tile lift, bento tile lift: f13 on orbit-out. M-027: bento photo zoom 700 ms to f13. M-028: bento shadow 400 ms to f21.
- M-029: `.docs-root *` catch-all (`transition-duration: 0.01ms !important`) replaced by a block that sets `transition: none` on chip, tile and bento photo, keeps `box-shadow` at f21 on the bento tile, and sets hover `transform: none` on all four.
- M-031: `--docs-ease` removed; no other file used it.
- A-13: the two copy-confirmation timers (2000 ms, 1600 ms) are not retimed and carry `motion-allow:` markers. M-030: the two demo lines (`--docs-time-dur`, `--docs-time-ease`, set inline from ladder tokens) carry markers so the guard lists them as audited exceptions.
- The four TSX files named in the plan (`app-graphs.tsx`, `app-object-graph.tsx`, `graph-pill.tsx`, `app-feedback.tsx`) hold no motion value; no edit.
- Not touched: all `.app-startup*` rules, the loader and startup keyframes (plans 10 and 11), the logo spinner shape, the toast expiry timer (A-13).

## Gate and check results

- `post.sh web t91`, `t92`, `t93`: each printed `RESULT: all website gates passed`, no NOT RUN, ten steps (tsc, lint, guarded sync, sync --check, static check, scratch refresh, webpack build, turbopack build, `check --http prod`, dev server untouched), `owner-check` ok (index empty, 36 untracked owner files intact, 25 tracked files match, 3 owner-line records present). Disk free was 9 GiB throughout (floor 8). Owner server on 3001 untouched; `website/.next` not built into.
- `css-braces`: ok on `app-ui.css` and `docs.css` straight after editing.
- `css-motion` on the plan 09 selectors of `app-ui.css`: ok, 0 findings. Whole `app-ui.css`: 29 findings (34 before), all HEAD-LINE and all in the startup group (`baseline/guards-after09.txt`). Whole `docs.css`: ok, 2 marked exceptions.
- `tsx-motion` over `components/app/*.tsx` and `components/docs/*.tsx`: ok, 2 marked exceptions (copy timers).
- Computed probe (`check-computed.py`): exit 0 on 20 runs (`/`, `/colour-stops`, `/components`, spinner, cloud-bar, conditions-graph, sky-hero, visibility-card, cloud-cover-graph, object-graph; motion on and reduced). Values: fill 0.408 s orbit-out, spinner 0.84 s linear, pulse 1.728 s orbit-in-out, docs links 0.096 s, bento 0.047 and 0.096 s. Under reduced motion the spinner and pulse show no animation, the fill no transition, and the docs chrome keeps 0.096 s colour feedback (the 0.01 ms catch-all count is 0). Table in `motion/after09.md`.

## OWNER-LINE and held edits

None made by this plan. The three records registered by plan 08 (`.app-pressable` transition, pressed rule, reduced-motion guard in `app-ui.css`, working tree only) remain and are listed by `owner-line-report`. No edit is held.

## Deviations from Plan

**1. [Plan text] 1:2:4 periods.** The plan says periods are written as `calc(var(--time-f*) * 2)` and `* 4` where the map says so. The map and the signed decisions A-07 and A-08 say the loop rule is not applied to the spinner or the pulse, so each is a single ladder period; no calc multiple appears.

**2. [Plan text] Task 2 verify.** The plan's verify skips `css-motion` on `docs.css` when `DEFERRED` appears anywhere in the decisions file; that word appears in the file's header, so the check would be skipped for the wrong reason. I ran `css-motion` on `docs.css` explicitly. It reported two demo custom-property uses (`--docs-time-dur`, `--docs-time-ease`, M-030, already on the ladder) and, to leave the guard clean for plan 24, I marked them with `motion-allow:` comments (two comment lines in `docs.css`).

**3. [Rule 3 - Blocking] Edit record.** The first edit record used line fragments and `stage` refused it; I rewrote it with whole lines (as plan 08 did) and staged again, nothing was staged in between.

**4. Ledger file.** `.git/gsd-plan-head-before-quick-09` pre-existed from an older task; I used a distinct ledger name (`gsd-plan-head-before-261108-kji-09`) for the measured commit count.

## Not covered

- Hover and pressed states were not forced in the browser; declared rule text was checked.
- `.docs-tile > span:first-child` has no visible instance on the probed pages (its rule text passes the declared-text check).
- Flutter counterparts (F-028 to F-037) are plan 18.

## Known Stubs

None.

## Threat flags

None. GET requests to `localhost:3001` only; no install, push, Worker or production call; no owner hunk staged (`audit t91` ok, index empty after each commit).

## Self-Check: PASSED

`df5a44f` and `dc5997a` are ancestors of HEAD; `git rev-list --count 1cdda21..HEAD` is 2; index empty; 146 dirty or untracked paths as at the start; `after09.md`, `baseline/guards-after09.txt` and the probe exist; no file deleted in either commit.
