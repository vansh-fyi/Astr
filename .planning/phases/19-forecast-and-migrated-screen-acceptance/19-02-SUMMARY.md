---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "02"
subsystem: design-system
tags: [flutter, design-system, list-row, icon-tile, pill, website-first]
status: complete

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: AstrListRow visibility slot, toned AstrPill, CatalogueVisibilityTag.tone
provides:
  - "AstrListRow.titleMaxLines (int?, default 1) and web AppListRow titleMaxLines with --title-lines and .is-full"
  - "AstrRowVisibility.tone (AstrTone?, default null) and web RowVisibility.tone"
  - "AstrGlassTile.decorative (bool, default false) and web AppIconTile decorative with .app-tile.is-decorative"
affects: [19-06 event row, 19-16 event list, Home events of today, Forecast upcoming events]

commits: 6
plan_head_before: bfd52a0bd8a65e8767b05eaf10d8454628cdb805
plan_head_after: 5acd71562930a98d21b78b4f530d610aab0ba8b8

actuals:
  tokens: 38000
  tasks: 3
  commits: 6

tech-stack:
  added: []
  patterns:
    - "Option extensions of existing components, documented on the page and playground first, then website/content/flutter, then mirrored byte for byte into lib/core/design"
    - "Every option defaults to today's behaviour, so no existing screen changes"

key-files:
  created: []
  modified:
    - lib/core/design/astr_list.dart
    - lib/core/design/astr_glass.dart
    - test/core/design/astr_list_test.dart
    - test/core/design/astr_glass_test.dart
    - website/content/flutter/astr_list.dart
    - website/content/flutter/astr_glass.dart
    - website/content/components/list-row.mdx
    - website/content/components/pill.mdx
    - website/content/components/icon-tile.mdx
    - website/src/components/app/app-foundations.tsx
    - website/src/components/app/app-icons.tsx
    - website/src/components/app/app-ui.css
    - website/src/components/app/component-playgrounds.tsx
    - website/src/components/app/playground.tsx

key-decisions:
  - "D-06/D-16: the three options are extensions of list-row, pill and icon-tile pages, not new components; no toast or calendar change."
  - "AstrRowVisibility adds no word-to-tone mapping: the caller supplies the tone from CatalogueVisibilityTag.tone."
  - "A decorative tile asserts it has no onPressed, draws no AstrPressable and sits in ExcludeSemantics; its label stays required but is not spoken."

requirements-completed: []  # UX-02 stays open: this plan supplies component options only; the screens are accepted by later plans

duration: 55 min
completed: 2026-12-28
---

# Phase 19 Plan 02: Event row option extensions Summary

Three option extensions to existing components, written website first: `AstrListRow.titleMaxLines` (an event name wraps in full), `AstrRowVisibility.tone` (the Objects toned tag in the row slot) and `AstrGlassTile.decorative` (a round non-button event-type mark), all defaulting to today's behaviour.

## What was built

1. **Task 1 (tracer), titleMaxLines.** `.app-row-copy > .app-heading` clamps to `--title-lines` (default 1) with an `.is-full` lift, as the subtitle does. `AppListRow` takes `titleMaxLines` (a disclosure row always shows its whole title). The list-row page has the prose, an API row and a Design tokens row, and the playground has a "Full title" toggle that generates both code tabs. `AstrListRow` replaces the hard-coded one-line title with the field; mirrored byte for byte.
2. **Task 2, AstrRowVisibility.tone.** `RowVisibility.tone` (PillTone) passes to `AppPill` in `RowVisibilityTag`; a quiet slot ignores it. `AstrRowVisibility.tone` passes to the slot's `AstrPill` (its existing assert limits the allowed tones). list-row.mdx documents it (prose, API row, tokens row) with a playground "Tag tone" control; pill.mdx has the one sentence that the slot takes the pill's tone and the Objects verdict mapping is the one source.
3. **Task 3, AstrGlassTile.decorative.** `AppIconTile decorative` renders a span hidden from assistive technology with `.app-tile.is-decorative` (pointer-events none, default cursor; no new colour or size). `AstrGlassTile` body extracted into `_body`; decorative returns it in `ExcludeSemantics` with no `AstrPressable`, no focus ring, no motion, at full strength; asserts no `onPressed`. icon-tile.mdx has an API row, a Design tokens row, a CSS excerpt selector and a "Decorative" playground state.

## Verification (real results)

- `cmp website/content/flutter/astr_list.dart lib/core/design/astr_list.dart` and the astr_glass pair: identical, no output.
- `flutter analyze` on the four changed lib and test files: No issues found. (`flutter analyze lib/core/design test/core/design` reports 5 pre-existing infos in other files, e.g. astr_opacity.dart and astr_type.dart, untouched by this plan.)
- `flutter test --no-pub test/core/design`: All tests passed (+498, 9 skipped evidence captures that need ASTR_CAPTURE_DIR). Existing list, glass and token_mirror tests pass unchanged.
- `node website/scripts/sync-source.mjs` and `--check`: 150 source copies match. No drift was refreshed (docs/data/catalogue-source-matrix.json did not change in this plan).
- website: `npx tsc --noEmit` ok, `npm run lint` clean, `npm run build` (webpack) exit 0, `npm run build:turbo` exit 0, `npm run check` no failures, `npm run check -- --http prod` ok (all pages 200, console clean, server log clean).
- Not run: a simulator or browser screenshot. The plan states the options are not used by a screen yet (19-06 and 19-16 look at them in the running app). The playground pages were checked by the website check and builds only, not looked at visually.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] icon-tile playground file name**
- **Found during:** Task 3
- **Issue:** The plan lists `component-playgrounds.tsx` for the icon-tile playground, but that playground lives in `website/src/components/app/playground.tsx` (`CONFIGS["icon-tile"]`).
- **Fix:** Edited `playground.tsx`; `component-playgrounds.tsx` was edited for the list-row playground (Tasks 1 and 2) only.
- **Commit:** 5acd7156

**2. [Notice, not a defect] Web title clamp default**
- The web list row previously wrapped a long title (no clamp); Flutter cut it at one line. The plan's default of 1 now clamps the web title to one line to match Flutter. Disclosure rows and `titleMaxLines={null}` still show every line. Worth a visual glance when a later plan puts a long title in a web example.

**3. [Notice] Quiet-ignores-tone test**
- The widget test for "a quiet slot ignores the tone" asserts the pill is quiet and info and that no container carries the tone fill. The assertion relies on the pill's own existing quiet-wins rule and could pass vacuously on the fill search; the `quiet` and `info` assertions are the real check.

## Known Stubs

None.

## Threat Flags

None. T-19-04 mitigated: every option defaults to today's behaviour and the existing list, glass and token tests ran unchanged and pass.

## Commits

- be6eaf3a feat(19-02): AstrListRow.titleMaxLines lets an event name wrap in full
- ce97345e docs(19-02): document titleMaxLines on the list row page, React and playground
- 4b3a1c52 feat(19-02): AstrRowVisibility.tone tints the row's visibility tag
- 346ecc5f docs(19-02): document the visibility tag tone on the list row and pill pages
- b98b4f47 feat(19-02): AstrGlassTile.decorative draws a non-button mark at full strength
- 5acd7156 docs(19-02): document the decorative icon tile on the icon tile page, React and playground

App and website changes are separate commits; no `.planning` or root `CLAUDE.md` file was staged.

## Self-Check: PASSED

All six commits are ancestors of HEAD; both mirror pairs are byte-identical; all named files exist.
