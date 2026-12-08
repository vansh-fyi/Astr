---
phase: quick-261108-kji
plan: "01"
subsystem: design-system-motion
tags: [motion, time-rules, inventory, d-02, read-only]
requires: []
provides:
  - web motion inventory (113 rows)
  - Flutter motion inventory (57 rows)
  - motion map M-001 to M-031 with the page table and the startup rows
  - ambiguity list A-00 to A-17 and decision log (all OPEN except A-00)
  - check-map.py coverage check and the no-OPEN precondition
affects: [08, 09, 10, 11, 12, 13, 14, 15, 17, 18, 20, 21, 23]
tech-stack:
  added: []
  patterns: [inventory rows read in their own rule, one map row per motion shared by web and Dart]
key-files:
  created:
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/motion/inventory-web.tsv
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/motion/inventory-flutter.tsv
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/motion/motion-map.md
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/motion/AMBIGUITIES.md
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/motion/motion-map-decisions.md
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/motion/PAUSE-FOR-OWNER.md
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/motion/check-map.py
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/motion/CHECKPOINT.md
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/motion/disk.txt
  modified: []
decisions:
  - "A-00 line-class policy is a default delegated by the owner; every other ambiguity is OPEN until the owner answers"
  - "A line the owner moved or re-added inside a dirty hunk counts as OWNER-LINE even when its text is also in HEAD (the still spinner rule moved from line 138 to 549)"
metrics:
  duration: "about 18 minutes"
  completed: 2026-11-08
status: complete
commits: 0
plan_head_before: a8875bd
plan_head_after: a8875bd
actuals:
  tokens: 31000
  tasks: 3
  commits: 0
---

# Phase quick-261108-kji Plan 01: Motion inventory and map Summary

Read-only inventory of every web and Flutter motion in the design system (113 web rows, 57 Flutter rows), one motion map (31 rows) that fixes a ladder step and orbit curve per motion for both platforms, a drafted Timing statement for all 33 component pages, and 17 open ambiguities for the owner.

## What was produced

All files are in the task dir under `motion/`; nothing in the repository was written, staged or committed.

| File | Content |
| --- | --- |
| `inventory-web.tsv` | 113 rows: 73 in `app-ui.css`, 15 in `docs.css`, 25 in the TSX (timers, hooks, class uses, inline vars). 105 HEAD-LINE, 8 OWNER-LINE (W-046, W-063 to W-068, W-103). Groups: startup 49, component 37, docs-chrome 12, docs-demo 11, timer 4. |
| `inventory-flutter.tsv` | 57 rows over `astr_glass`, `astr_list`, `astr_nav`, `astr_feedback`, `astr_graph`, `astr_widgets`, `astr_screen`, each with the tests that assert or pump through it and its web counterpart. All 15 `website/content/flutter/astr_*.dart` files are byte identical to `lib/core/design/` (cmp). Three more animation sites outside `lib/core/design` (page route transitions) are noted, not listed. |
| `motion-map.md` | 31 map rows (M-001 to M-031), the rules with worked arithmetic, the D-01 startup timeline in ladder terms, the 33-page table with Timing drafts, git state and editing plan, the Dart naming contract, 7 exclusions. |
| `AMBIGUITIES.md` | A-00 (line-class default) and A-01 to A-17, each with a recommended option A. |
| `motion-map-decisions.md` | One row per ambiguity; A-00 reads `DEFAULT (owner-delegated)`, the other 17 read `OPEN`. |
| `PAUSE-FOR-OWNER.md` | What to show the owner, the DISK note, and `OWNER-SIGNATURE: PENDING` (not written or edited by the executor). |
| `check-map.py` | Coverage check, `--no-open` precondition (no OPEN row and a matching sha256 signature), and `--selectors <plan> <file-substring>`. |

Counts: 22 of the 31 map rows are flagged REVIEW; 9 are settled by the rules or D-01. Pages: 14 untracked owner pages, 9 owner-dirty, 10 clean; editing plans 12 (Actions, Interface primitives, Layout and data: 11 pages), 13 (Feedback, Forms, Navigation, Indicators: 11 pages) and 14 (Cards and Graphs: 11 pages).

## Findings worth knowing before the owner reads the list

- Following the distance rule, every hover lift (2 or 3 units) and press squeeze (under 3 units) lands on the f13 floor, 47 ms, where they take 400 ms and 100 ms today (A-01).
- The web has 12 free durations (0.1 s to 2 s and 200 to 700 ms) and 3 free cubic-beziers besides the `ease` keywords; `box-shadow 0.4s` and the toggle colour transitions name no curve at all, so the browser default `ease` applies (10 rows).
- The reduced-motion guards at `app-ui.css:379`, 468, 519, 614 and 674, and the Dart `Duration.zero` paths, remove colour and glow transitions too, which the Time rules say to keep (A-02).
- The Dart toast under reduced motion removes only the slide; its 300 ms fade still runs (A-09).
- The plan expected the toggle align to be Flutter-only; both platforms animate it (A-04). The only spring site is the startup release; no press uses a spring (A-03).
- The Dart tests that assert times and will change with the rewrites: `astr_graph_test.dart:38-52` (2 s pulse), `astr_widgets_test.dart:236-252` (1 s star), and the startup tests in `astr_screen_test.dart` (1450, 1750, 150, 450, 750 ms).
- Fixed by D-01 although the distance rule alone would differ: the dip (f21 against f34) and the ring (f89 against f144); the map says so in its reason column.

## Deviations from Plan

None - plan executed as written, with these two interpretations (neither changes the repository):

- **Line class for moved lines.** The plan defines OWNER-LINE as "not a line of the HEAD blob" but its own example (the still spinner rule) is a line the owner moved from line 138 to 549 with identical text. I classed a line as OWNER-LINE when it lies inside an owner hunk even if the same text exists elsewhere in HEAD, because an edit through the HEAD blob cannot reach it at its new place. This is recorded in A-00 and in the row note.
- **Extra rows.** Beyond the declarations the plan lists, the web inventory includes the state rules that trigger a transition (`.is-ready`, `.is-still`), reduced-motion guard declarations, the `--docs-ease` curve definition, class uses of `app-pulse` and `app-spinner`, the startup timers and hooks, the Time page demo timers and the inline `--docs-time-*` variables, so every id maps to one motion or to a stated exclusion.

## What was run and what was not

Run: the three task verify commands (coverage assertions on both inventories; `check-map.py` passes; `check-map.py --no-open` fails as intended with 17 OPEN rows and a PENDING signature; no new dirty path outside `.planning/` and an unchanged hash of `website/content/source`); a regeneration of both inventories at the end, which came out identical, so no owner edit changed a line during the run; negative tests of the checker (a missing id, a duplicated id, a missing page each reported).

Not run (out of scope for a read-only plan): `bash $G_WEB`, `bash $G_FLUTTER`, any build, `flutter analyze`, `flutter test`, the dev server on port 3001, any Worker or production call. The helper scripts named in COMMON (`H`, `POST`, `GUARD`, `WATCH`) do not exist yet (plans 02 and 03 create them); plan 01 uses none of them. Line numbers in the inventory are working-tree lines at inventory time, for orientation only.

## Authentication gates

None.

## Known Stubs

None. The Timing statements in the page table are drafts by design (proposals pending the owner's answers), not stubs in code.

## Threat Flags

None. No network, auth path or schema was touched.

## Self-Check: PASSED

- Files present in `motion/`: `inventory-web.tsv`, `inventory-flutter.tsv`, `motion-map.md`, `AMBIGUITIES.md`, `motion-map-decisions.md`, `PAUSE-FOR-OWNER.md`, `check-map.py`, `CHECKPOINT.md`, `disk.txt`.
- `git rev-parse --short HEAD` is a8875bd before and after; `commits: 0`.
- `git status --porcelain` outside `.planning/` is identical to the recorded baseline (75 paths) and the `website/content/source` hash is unchanged.
