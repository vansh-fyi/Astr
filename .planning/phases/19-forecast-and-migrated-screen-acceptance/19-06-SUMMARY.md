---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "06"
subsystem: design-system
tags: [flutter, design-system, event-row, list-row, website-first]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: "19-02 options AstrListRow.titleMaxLines, AstrRowVisibility.tone, AstrGlassTile.decorative"
provides:
  - "AstrEventRow (Flutter, astr_event.dart) and AppEventRow (React, app-event.tsx): the shared static event row"
  - "event-row.mdx page, playground event-row, check-docs event row checks, nav and overview entries"
  - "Web AppListRow.leading slot (Flutter already had leading) and the Tabler map glyph on the web"
affects: [19-16 event list, Home events of today, Forecast upcoming events]

commits: 3
plan_head_before: fa54c77986d015d31bf212c7b833c055c9338eb9
plan_head_after: 81ab10ccfe4e441f8e769d7e24f6602cebb9e7ca

actuals:
  tokens: 36000
  tasks: 2
  commits: 3

tech-stack:
  added: []
  patterns:
    - "New component written website first (roles, React, Flutter source, page, playground, registration, check), then mirrored byte for byte into lib/core/design, then tests"
    - "A control inside a static merged row keeps its own semantics container so the row is never merged into a button"

key-files:
  created:
    - website/content/components/event-row.mdx
    - website/src/components/app/app-event.tsx
    - website/src/app/components/event-row/page.tsx
    - website/content/flutter/astr_event.dart
    - lib/core/design/astr_event.dart
    - test/core/design/astr_event_test.dart
  modified:
    - website/src/components/app/app-ui.css
    - website/src/components/app/app-foundations.tsx
    - website/src/components/app/app-icons.tsx
    - website/src/components/app/component-playgrounds.tsx
    - website/src/lib/docs-nav.ts
    - website/scripts/check-docs.mjs
    - website/content/components.mdx
    - website/content/components/list-row.mdx
    - test/core/design/token_mirror_test.dart

key-decisions:
  - "OPEN 3: a rateable row does not show when the phenomenon occurs, only its tag and viewing window (owner answered defaults)."
  - "OPEN 5: every event time is 24-hour (owner answered defaults)."
  - "AstrEventRow takes either time (informational) or visibility (rateable), asserted never both; a null time shows the name alone."
  - "The glyph is a parameter; the page previews use moon, calendar and planet as examples only. OPEN 4 stays for plan 19-16."

requirements-completed: []  # UX-02 stays open: this plan supplies the shared row; the screens that use it are accepted by later plans

duration: 95 min
completed: 2026-12-28
---

# Phase 19 Plan 06: Event row Summary

The shared event row, built website first from existing parts: a decorative round mark, the event name wrapping in full, then one line (the 24-hour time, or the toned visibility tag and viewing window), and a trailing map button only when the event has an object.

## Owner decisions (Task 1, checkpoint resolved)

The owner chose `defaults` in the 19-06 decision dialog: OPEN-3 occurrence not shown, OPEN-5 24-hour times. Both rows are in `19-OWNER-DECISIONS.md` (commit b0fe6ffd) and the component, page examples and tests obey them.

## What was built (Task 2, tracer)

1. **Roles.** `.app-event-row` (width and the round mark: `.app-event-row .app-row-lead > .app-tile` takes `--radius-full`) and `.app-row-lead` (a 55 square for a non-glyph leading mark). Tokens only.
2. **React.** `AppEventRow({ name, glyph, time | visibility, hasMap, onMap, mapLabel })` composes `AppListRow` (titleMaxLines null, subtitleMaxLines null), a decorative `AppIconTile`, and, when `hasMap`, `AppHitTarget` around a size sm map tile named "Show on Sky Map, {name}". A union type forbids time and visibility together.
3. **Flutter.** `AstrEventRow(name, glyph, time, visibility, onShowOnMap, mapLabel)` composes `AstrListRow` (no callback), `AstrGlassTile(round, decorative)` as leading, and, only with a callback, `AstrHitTarget` + sm `AstrGlassTile(TablerIcons.map)` as trailing. Source in `website/content/flutter/astr_event.dart`, mirrored byte for byte to `lib/core/design/astr_event.dart`; `event` added to the `token_mirror_test` name list.
4. **Page.** `event-row.mdx` with Preview (six examples including a long name at the narrow column and at large text), Variants playground, the one CodeTabs (React, Flutter and CSS), API reference, Design tokens and Timing. It states the OPEN 3 and OPEN 5 answers.
5. **Registration.** Route page, sidebar entry, Components overview row, `check-docs.mjs` page and label lists and a new `eventRowComponentChecks` (mirror byte equality, one list row, null title clamp, decorative round mark, the row has no press handler, same words and glyph in both, no inline style or colour literal, the page states the contract).
6. **Tests.** `astr_event_test.dart`, 15 cases: informational (time, no tag, no time, both refused), rateable (tag, window, note once; tone reaches the pill; pending quiet info), map control (absent with no object; present as one named button that calls once; 55 hit area and a margin tap calls once; custom label), mark and row semantics (round decorative not a button; row not a button; only one pressable), and a long name at 200 percent text, at 320 wide and at both with no overflow, no clipping and no sideways run.

## Verification (real results)

- `cmp website/content/flutter/astr_event.dart lib/core/design/astr_event.dart`: identical.
- `flutter analyze` on `lib/core/design/astr_event.dart`, `test/core/design/astr_event_test.dart` and `test/core/design/token_mirror_test.dart`: No issues found.
- `flutter test --no-pub test/core/design`: All tests passed (+513, 9 skipped evidence captures that need ASTR_CAPTURE_DIR); `astr_event_test.dart` ran 15 cases.
- `rg "Color\(0x|Colors\.|fontSize:|fontWeight:" lib/core/design/astr_event.dart`: no matches.
- `node website/scripts/sync-source.mjs` and `--check`: 150 source copies match.
- website: `npx tsc --noEmit` ok, `npm run lint` clean, `npm run build` exit 0 (lists /components/event-row), `npm run build:turbo` exit 0, `npm run check` exit 0 including the new event row check, `npm run check -- --http prod` ok (pages 200, console clean, server log clean). Run after the final edit to every file in the commits.
- Looked at the page in headless Chrome at 1400 wide and at 500 wide. All states read correctly. The worst case (long name, large text, 233 wide narrow column) wraps the name mid-word in a very narrow text column; nothing clips and nothing scrolls sideways, so the stress example was split into a narrow column and a large text example.
- Not run: an in-app simulator capture. The plan defers it to plan 19-16, when a screen first uses the row.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] The row merged into one button for assistive technology**
- **Found during:** Task 2 (first test run; a debug dump of the semantics tree)
- **Issue:** With the map button inside the static row, the whole row became a single `isButton` node whose label read the name, then "Show on Sky Map, name", then the tag (T-19-05 requires the row to be not a button with one named control).
- **Fix:** The trailing is wrapped in `Semantics(container: true)`, so the map button keeps its own node; the tests assert exactly one button node, the row is not a button and the name is heard once in the row's text.
- **Files modified:** website/content/flutter/astr_event.dart, lib/core/design/astr_event.dart, test/core/design/astr_event_test.dart
- **Commit:** 632a4949 and 81ab10cc

**2. [Rule 3 - Blocking] A web leading slot and the map glyph**
- **Found during:** Task 2
- **Issue:** The web `AppListRow` had only a `glyph` slot (Flutter already has `leading`), so a round tile could not lead the row, and the web icon set had no `map` glyph for the map button.
- **Fix:** `AppListRow.leading` (a node in the `.app-row-lead` 55 square; `glyph` wins when both are given; the visibility slot indents past either), the list-row API row now says so, and the Tabler 3.56.0 outline `map` glyph was added to `GlyphName`. The `map` path data was typed from the Tabler release (no copy of the release is in node_modules to diff against); it matches the shape of the existing `map-star` glyph.
- **Files modified:** website/src/components/app/app-foundations.tsx, app-icons.tsx, app-ui.css, website/content/components/list-row.mdx
- **Commit:** 632a4949

**3. [Notice] File list differences**
- `website/src/mdx-components.tsx` needed no change: no new MDX element was introduced (the page uses ComponentPreview, Playground and the excerpt components that already exist), so nothing to register there.
- The playground and its made-up fixtures live in `component-playgrounds.tsx` (no separate example file).
- The plan named `.app-event-row` as the CSS role; it also needed `.app-row-lead` for the web leading slot.
- `AstrEventRow` omits `size: AstrTileSize.md` because that is the tile's default and the analyzer rejects a redundant argument; the page and doc comment say the mark is the default 55.

## Known Stubs

None.

## Threat Flags

None new. T-19-05 mitigated and tested (decorative mark excluded from semantics, map button named with the event name, row not a button, one control per row). T-19-SC: nothing was installed.

## Commits

- b0fe6ffd docs(19-06): record the owner's event row answers OPEN-3 and OPEN-5
- 632a4949 docs(19-06): document the event row, website first
- 81ab10cc feat(19-06): AstrEventRow, the shared event row, mirrored byte for byte

Website and app changes are separate commits; no root `CLAUDE.md` file was staged.

## Self-Check: PASSED

All three commits are ancestors of HEAD; the mirror pair is byte-identical; all named files exist.
