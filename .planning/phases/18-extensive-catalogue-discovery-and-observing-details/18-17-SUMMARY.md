---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "17"
subsystem: design-system-list-row
tags: [flutter, react, list-row, visibility-tag, accessibility, website-docs]

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: "18-11 scorer (five tiers, from/until window, reasons) whose words the slot displays; 18-09 Objects rows with magnitude pill and chevron"
provides:
  - "AppListRow.visibility (RowVisibility) and AstrListRow.visibility (AstrRowVisibility): one tag pill, a separate local from/until window and an optional note, on a line under the identity"
  - "Live list-row playground variants and source-backed React and Flutter examples, documented on the List row and Pill pages"
affects: [18-12, 18-13]

actuals:
  tokens: 36000
  tasks: 1
  commits: 2
plan_head_before: 504125fce8fb242b80abc5a7a2ba6b43bdd8b192
plan_head_after: f9d411789b99cf87999613fd5f173d1f9f863c63

key-files:
  created: []
  modified:
    - website/content/components/list-row.mdx
    - website/content/components/pill.mdx
    - website/src/components/app/app-foundations.tsx
    - website/src/components/app/app-ui.css
    - website/src/components/app/component-playgrounds.tsx
    - website/content/flutter/astr_list.dart
    - lib/core/design/astr_list.dart
    - test/core/design/astr_list_test.dart

key-decisions:
  - "The slot is a value object (RowVisibility / AstrRowVisibility: label, window, note, quiet, spoken), so the row stays presentational and 18-12 maps the scorer output onto it"
  - "The slot sits on its own line as wide as the row, indented past the leading mark, not inside the copy column: with a magnitude pill and chevron at 200 percent the copy column was about 95 px at 320 wide, which cut the pill and broke the info pill word by word"
  - "The tag takes no tone; rated and reason tags use the plain known pill, and a state with no verdict (pending, unavailable) is the quiet info pill, whose words wrap"
  - "One spoken name: the drawn words are hidden from assistive technology and the row hears label, window and note once, joined with commas, or an explicit spoken string"
  - "Title ellipsis (titleMaxLines) is not in this plan's scope and stays an open item"

requirements-completed: [CAT-08]

coverage:
  - id: D1
    description: "Optional visibility slot on the shared list row in React and Flutter, with the same labels, keeping magnitude, chevron and a single spoken row target"
    requirement: CAT-08
    verification:
      - kind: unit
        ref: "test/core/design/astr_list_test.dart (AstrListRow visibility slot, 10 cases)"
        status: pass
      - kind: other
        ref: "cmp website/content/flutter/astr_list.dart lib/core/design/astr_list.dart"
        status: pass
      - kind: other
        ref: "npx tsc --noEmit; npm run lint; npm run build; npm run build:turbo; npm run check; npm run check -- --http prod"
        status: pass
    human_judgment: false
  - id: D2
    description: "Look and feel of the slot on a device, with TalkBack and VoiceOver, and the owner's judgement of the tag styling"
    verification: []
    human_judgment: true
    rationale: "Only fixture screenshots (headless Chrome and a Flutter widget test render) exist; no device or screen reader was used"

duration: "not clock-measured"
completed: 2026-12-26
status: complete
---

# Phase 18 Plan 17: Objects visibility tag slot Summary

**The shared list row gains an optional visibility slot, documented on the website first and mirrored byte for byte into Flutter: one text tag in the shared pill, a separate local from/until window and an optional note, on a wrapping line that never narrows or hides the magnitude pill and chevron, heard once as part of the row's single name.**

## Performance

- **Tasks:** 1 of 1
- **Commits:** 2 (website, then app), plus the plan metadata commit
- **Files modified:** 8

## Accomplishments

- API (both platforms): `visibility: { label, window, note, quiet, spoken }` on `AppListRow` and `AstrRowVisibility(label, window:, note:, quiet:, spoken:)` on `AstrListRow`. Seven rated or reason labels (Excellent, Good, Fair, Poor, Very poor, Not visible, Too cloudy) draw the plain known pill; the window ("from 21:40", "until 04:02") is label text beside it, never inside the pill; `Clouds not included` is a note beside the window; pending and unavailable states are the quiet info pill.
- Website first: List row page (preview gallery, 11-way Visibility tag playground with Magnitude and chevron, Large text and Narrow column toggles, React and Flutter code generated from one made-up table, API row, tokens row, timing line, prose), Pill page paragraph, and the "app uses today" cells stating the app does not draw it yet. CSS roles `.app-list-row.has-visibility`, `.app-row-visibility`, `.is-indented`, `.app-row-visibility-words`, all on tokens.
- Flutter mirror `lib/core/design/astr_list.dart` is byte-identical to `website/content/flutter/astr_list.dart` (checked with `cmp`).
- Tests (10 new cases): a legacy row draws no slot; tag in the shared pill and window as separate text under the subtitle with magnitude and chevron kept and no tone; all five tiers and both reasons; quiet statement pills and the clouds-not-included note; one spoken name containing state and time once, one button node; static row and `spoken` override; 320 wide at 100 and 200 percent text and 233 wide at golden-ratio text keep tag, window, note, magnitude and chevron whole inside the row; taller at large text; selected row keeps its press target.

## Task Commits

1. **Task 1 (website):** `fe0feee8` (docs) - pages, React, CSS, playground, Flutter source
2. **Task 1 (app):** `f9d41178` (feat) - mirror and tests

**Plan metadata:** the SUMMARY and STATE commit follows this file.

## Verification Results (actual)

- `cmp website/content/flutter/astr_list.dart lib/core/design/astr_list.dart`: identical.
- `flutter analyze lib/core/design/astr_list.dart test/core/design/astr_list_test.dart`: No issues found.
- `flutter test --no-pub test/core/design/astr_list_test.dart`: 69 passed, 4 skipped (the opt-in evidence captures, skipped without ASTR_CAPTURE_DIR); 10 are new.
- `node website/scripts/sync-source.mjs` and `--check`: 149 copies match (astr_list.dart is not in the source manifest, so nothing changed).
- Website, in order, after the last website change: `npx tsc --noEmit` rc 0, `npm run lint` rc 0, `npm run build` rc 0, `npm run build:turbo` rc 0, `npm run check` rc 0, `npm run check -- --http prod` rc 0 (all pages 200, Chrome console clean, server log clean). No other website process was running; builds were serialized.
- Not run: any device, TalkBack, VoiceOver, any live provider or Worker call (all fixture-only; no network contact).

## Evidence captured (fixture, not device)

Scratchpad only, not committed. Website: headless Chrome of `/components/list-row` at 1280 and 520 wide (`/private/tmp/claude-501/s/676086392110/scratchpad/shots17/list-row-1280.png`, `list-row-520.png`). Flutter (real Satoshi and Tabler fonts, opt-in capture group in `astr_list_test.dart`: `ASTR_CAPTURE_DIR=<dir> flutter test test/core/design/astr_list_test.dart --plain-name "visibility rows"`): `.../shots17/flutter/rows-390-100.png`, `rows-320-100.png`, `rows-320-200.png`, `rows-320-200-red.png` (Red Mode multiply). I viewed the website gallery at both widths, the 390 wide Flutter set and the 320 wide 200 percent Red Mode set: tags and windows read correctly, wrap and keep the magnitude and chevron; under Red Mode every word and the info mark remain.

## Deviations from Plan

**1. [Rule 3 - Blocking] The live playground is `component-playgrounds.tsx`, not `playground.tsx`.** The plan lists `website/src/components/app/playground.tsx`; the list-row playground configuration lives in `component-playgrounds.tsx`, so that file was edited. `playground.tsx` (the shared engine and the Objects search example) was not changed. The Objects search example there does not draw the slot because no row is wired to a score yet (18-12).

**2. [Rule 1 - Design] Slot on its own full-width line, not inside the copy column.** First built inside the copy column under the subtitle; at 320 wide and 200 percent text with a magnitude pill and chevron the column was about 95 px, which cut `Too cloudy` and broke `Checking visibility` letter by letter (measured). Moved under the whole identity line, indented past the leading mark. Still below the subtitle. Commits fe0feee8, f9d41178.

**3. [Rule 3 - Blocking] The excerpt tool cannot cut a TypeScript `type`.** The page excerpts `RowVisibilityTag` (a function) for the React tab; the field contract is in its doc comment and in the Flutter class doc.

**Total deviations:** 3 (1 design correction found by measurement, 2 blocking). **Impact:** no scope creep; same API as the plan's artifacts line.

## Known gaps and open items

- **Row title ellipsis (from 18-09) is not addressed.** `AstrListRow` still draws the title on one line; at 320 wide and 200 percent text with a magnitude pill and chevron it reads `Androm...` (visible in `rows-320-200.png`). The fix is a `titleMaxLines` prop through the same pipeline; not in this plan's scope. On the web the title wraps and, with `overflow-wrap: anywhere`, can split mid-word at large text (visible in the narrow gallery example).
- **Narrower than 320 at 200 percent:** a rated tag is one non-wrapping pill. At 233 wide and 200 percent text the longest tags (`Not visible`, `Too cloudy`) are wider than the line and are clipped by the pill; at 320 and 200 percent, and at 233 with the golden-ratio large text, they stay whole (tested). Not fixed here; fixing it needs a wrapping option on the shared pill.
- **Not wired:** nothing draws the slot yet. 18-12 maps the scorer (`catalogue_visibility.dart`) onto `AstrRowVisibility` and applies the label rules (from before start, until while active, Clouds not included for incomplete weather); the playground labels are made-up values, not a prediction.
- Manual TalkBack and VoiceOver runs, device screenshots and Red Mode review on hardware were not done (fixture captures only). Red Mode contrast of the tag is the app's global multiply and was only viewed in a fixture.
- Web `.app-row-visibility.is-indented` assumes a 55 wide mark, as the web glyph mark is; Flutter indents by the icon or mark width of its own row (the web and Flutter leading-icon widths already differ, pre-existing).
- Deferred and pre-existing, unchanged: the Popular-row overflow at 320 and 200 percent noted in 18-09.

## Threat flags

None beyond the plan's threat model. T-18-17 mitigated: wrapping, single spoken target and local clock labels are tested in the Flutter widget tests and shown in both component examples; no new dependency (T-18-SC), no network.

## Self-Check

- Modified files present; website and app commits fe0feee8 and f9d41178 are ancestors of HEAD.
- No stubs added; `docs/next-steps.md` and `.planning/phases/19-*` untouched; `.planning` and root `CLAUDE.md` not staged in task commits.

## Self-Check: PASSED
