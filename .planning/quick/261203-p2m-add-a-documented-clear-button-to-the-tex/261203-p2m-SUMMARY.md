---
phase: quick-261203-p2m
plan: "01"
subsystem: design-system (website Text field, Flutter AstrGlassTextField, docs shell)
status: complete
tags: [text-field, clear-button, icon-tile, hit-target, docs-search, check-docs]
requires: [AppIconTile, AppHitTarget, AstrGlassTile, AstrHitTarget]
provides: [AppTextField clearable, AppTextFieldClear, escapeClears, AstrGlassTextField clearable/clearIcon, check-docs one-off clear rule]
affects: [website/src/components/docs/docs-shell.tsx SearchField]
tech-stack:
  added: []
  patterns: [caller-supplied glyph (clearIcon, as AstrSheet.closeIcon), div root with label htmlFor]
key-files:
  created: []
  modified:
    - website/src/components/app/app-text-field.tsx
    - website/src/components/app/app-ui.css
    - website/src/components/app/playground.tsx
    - website/content/components/text-field.mdx
    - website/content/flutter/astr_glass.dart
    - lib/core/design/astr_glass.dart
    - test/core/design/astr_glass_test.dart
    - website/src/components/docs/docs-shell.tsx
    - website/src/components/docs/docs.css
    - website/src/components/docs/docs-mobile.css
    - website/scripts/check-docs.mjs
decisions:
  - "Clear control is the small icon tile (34, space grey, close glyph, named Clear) inside the 55 hit target; AppButton needs a visible label"
  - "Clear offered only on single-line, default-size fields (web draws nothing otherwise; Flutter asserts)"
  - "AppTextField root changed from <label> to <div> with <label htmlFor>"
  - "Flutter takes the glyph from the caller as clearIcon"
duration: 9m
completed: 2026-12-03
estimate:
  tokens: 115000
  tasks: 3
actuals:
  tokens: 12752
  tasks: 3
  commits: 3
plan_head_before: c8f563b996dec50b7772b11fa8c6a750e19551cb
plan_head_after: ea8046d7f14215fc0636d6a70bf46f76cefd1c38
---

# Phase quick-261203-p2m Plan 01: Documented clear button on the Text field Summary

The Text field now has an optional clear button, built from the documented parts: the small icon tile in space grey with the close glyph, named Clear, inside the 55 hit target. It is on AppTextField (web) and AstrGlassTextField (Flutter, byte-identical mirror). The docs search uses it, and check-docs now fails on any one-off `-clear` class in the docs shell.

## Commits

| Task | Commit | Files |
| --- | --- | --- |
| 2 (app, A1) | d0e531c feat(design): AstrGlassTextField clear tile, Escape clears first, focus returns | lib/core/design/astr_glass.dart, test/core/design/astr_glass_test.dart |
| 1 (website, W1) | ad9ea2a docs(website): documented clear button on the Text field (icon tile in the 55 hit target) | app-text-field.tsx, app-ui.css, playground.tsx, text-field.mdx, content/flutter/astr_glass.dart |
| 3 (website, W2) | ea8046d docs(website): docs search uses the documented clear button; check fails on a one-off clear class | docs-shell.tsx, docs.css, docs-mobile.css, check-docs.mjs |

Each commit message ends with the Co-Authored-By line. Nothing under .planning, .gitignore, android/, docs/ or the root CLAUDE.md was staged.

## What was built

- **Web** (`app-text-field.tsx`, now `"use client"`):
  - `AppTextField({ clearable })` tracks its text, whether controlled or uncontrolled.
  - It draws `AppTextFieldClear` only when the field is single-line, default size, enabled and not empty.
  - The root is a `div` with a `<label htmlFor>`. A press on the control's padding or glyph still focuses the input.
  - `escapeClears(event, text, clear)` and `AppTextFieldClear({ onClear, field })` are exported.
- **CSS** (`app-ui.css`):
  - `.app-field svg` became `.app-field-control > svg`, plus its small twin, so the tile's glyph keeps its own colour.
  - New `.app-field-clear`: block margin `-f1`, inline margin `(f34 - f55) / 2`. The 55 hit target sits inside the 55 control without growing it.
  - New `.app-field.is-clearable input::-webkit-search-cancel-button { appearance: none }`.
- **Flutter** (`AstrGlassTextField`):
  - It is now stateful (`_AstrGlassTextFieldState`), with an owned controller when none is passed, an owned FocusNode and a controller listener.
  - New `clearable` and `clearIcon`. The suffix is `AstrHitTarget(AstrGlassTile sm, spaceGrey, 'Clear')`, constrained to the touch target.
  - Escape on a field with text is handled by the FocusNode. Otherwise it is ignored and reaches the ancestor DismissIntent.
  - Two asserts guard misuse.
  - Nothing changes when `clearable` is false.
- **Page** (`text-field.mdx`): all six sections updated: preview, a "Clear button" paragraph after the playground, React and Flutter usage, excerpts (`AppTextFieldClear`, `escapeClears`, `_AstrGlassTextFieldState`, the three new CSS selectors), the API row, the two token rows and the two timing rows.
- **Playground:** a "Clear button" toggle (on by default). For single-line, Medium fields only, it adds a sample value, `clearable defaultValue` in the React code, and `controller` / `clearable` / `clearIcon` in the Flutter code.
- **Docs search:** uses `AppTextFieldClear` and `escapeClears`, and `inputRef` is now required. The one-off rules are gone from docs.css (the rule and its :hover) and from docs-mobile.css (the svg fill rule and its comment).

## Gate results (in the order run)

1. Task 1 tracer verify: tsc PASS, lint PASS, brace balance PASS, greps PASS, static check-docs PASS, `npm run build` (webpack) PASS. Tracer verified end to end before expanding.
2. Task 2 RED: the new 'text field clear' group failed to compile against the old widget (no `clearable` parameter).
3. Task 2 GREEN:
   - `flutter analyze lib/core/design/astr_glass.dart test/core/design/astr_glass_test.dart`: No issues found.
   - Scoped tests (astr_glass, token_mirror, token_guard): 54 passed, including the 9 new tests.
   - `cmp` of the two copies: identical.
   - Full `flutter test`: **1609 passed, 12 skipped, 0 failed**. That is the baseline of 1600 plus the 9 new tests.
4. Check-rule negative runs:
   - docs.css with `.docs-probe-clear {}` appended exits 1 with `FAIL: src/components/docs/docs.css styles a one-off clear (docs-probe-clear): use AppTextFieldClear, the Text field's documented clear button`.
   - docs-shell.tsx with `docs-probe-clear` added to the SearchField root className exits 1 with `FAIL: src/components/docs/docs-shell.tsx has a one-off clear class (docs-probe-clear): use AppTextFieldClear, the Text field's documented clear button`.
   - Both files were restored from a mktemp backup and confirmed with cmp. The real tree exits 0.
5. `node website/scripts/sync-source.mjs` copied 91 files, and `--check` passed (91 match). `git status --porcelain website/content/source` was empty.
6. `npx tsc --noEmit` PASS.
7. `npm run lint` PASS.
8. `npm run build` (webpack) PASS.
9. `npm run build:turbo` PASS, with one Turbopack warning: "Dynamic filesystem access causes tracing of the whole project" (web-source.ts). It comes from the existing quotable-source loader, not from this change.
10. `npm run check` PASS (exit 0).
11. `npm run check -- --http prod` PASS: all pages 200, headless Chrome console clean, server log clean. Nothing was left on :3107.
12. Probe `p2m-web-probe.mjs` (own `next start -p 3111`): **27 PASS, 0 FAIL**, exit 0. At 1440 and 520 it confirmed:
    - Clear is present and not inside a label, and the input's only label is "Search objects".
    - The tile is 34x34, and the control stays 55 tall with and without the tile.
    - A tile click clears and keeps focus, and typing M31 brings Clear back.
    - A click 21 below the tile centre, inside the 55 area but outside the tile, clears and keeps focus.
    - Escape clears and keeps focus.
    - In the docs search, Clear appears with "tile" typed. At 520, Escape empties the query and the menu stays open, and a second Escape closes the menu.
    - Chrome, its temporary profile and the :3111 server were all stopped. :3000 (pid 54172, the owner's) was never touched.

## Screenshots viewed (`shots/`)

- **text-field-1440.png:** The Preview gallery. The "Search objects" field holds "Jupiter" with the small dark-grey tile and a light close cross at the right end. The tile is inside the control's padding, vertically centred, and the control is the same height as the Location field above it. No browser search cross appears beside the tile, and the cross is light space grey, not the muted field-glyph grey. The sidebar search is empty and shows no tile.
- **text-field-520.png:** The narrow layout with the phone header (store tiles and menu tile). The same Jupiter field and tile sit at the right end of the control, the same height as the other fields. Nothing overlaps.
- **search-1440.png:** The sidebar search holds "tile", with the clear tile inside the tinted docs-search control, and the nav is filtered to Actions / Icon tile. The field keeps its height and the cross is light, not tinted.
- **search-520.png:** The open menu sheet with "tile" in its search. The clear tile sits at the right end of the focused control (deep space border and ring), the list is filtered to Actions / Icon tile, and the header tile shows the close cross. Nothing overlaps.

## Owner-review items (planner's design calls, implemented as planned)

1. **Small tile in a big hit area.** The clear tile is drawn at 34 (AstrTileSize.sm / `is-sm`) inside a 55 hit target. On the web the hit target is set into the 55 control by negative margins.
2. **Narrow scope.** Clear is offered only on single-line, default-size fields. On the web, `clearable` on a small or multiline field draws nothing and leaves Escape alone. In Flutter it asserts.
3. **Root element change.** AppTextField's root changed from `<label>` to `<div>` with `<label htmlFor>`.
4. **Caller-supplied glyph.** In Flutter the glyph is `clearIcon`, supplied by the caller (the design layer imports no icon packages), and its absence asserts.
5. **Accessible name.** The name is exactly "Clear". The docs search's clear changed from "Clear search" to "Clear".

## Deviations from Plan

None that change behaviour. Small implementation choices:

- The "pointer-down" handler that focuses the field from its padding or glyph is `onMouseDown`. Chrome does not reliably stop focus moving when only `pointerdown` is prevented.
- `suffixIconConstraints` is set whether or not the tile is shown. It has no effect without a suffix.
- The playground's sample values are "Jupiter" (search), "observer@example.com" (email) and "Kielder Forest" (text).

## Known Stubs

None.

## Threat Flags

None. No new endpoints or trust-boundary surface.

## Self-Check: PASSED

- All 11 modified files exist.
- Commits d0e531c, ad9ea2a and ea8046d are on HEAD; `git rev-list --count c8f563b..HEAD` = 3.
- The four screenshots exist in `shots/`.
- The website and app copies of astr_glass.dart are byte-identical.
