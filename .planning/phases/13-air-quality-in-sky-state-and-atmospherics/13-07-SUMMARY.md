---
phase: 13-air-quality-in-sky-state-and-atmospherics
plan: "07"
subsystem: ui
tags: [design-system, flutter, react, pill, readout, list-row, website]

requires:
  - phase: 13-air-quality-in-sky-state-and-atmospherics
    provides: UI-SPEC contracts 1, 3 and 4 (toned pill, readout placeholder, list-row subtitle lines)
provides:
  - AppPill tone and AstrPill tone (deep space, aurora green, sodium airglow, oxygen airglow)
  - AppReadout placeholder and AstrReadout placeholder (opt-in dash in the unavailable value slot)
  - AppListRow subtitleMaxLines and AstrListRow subtitleMaxLines (default 2, null shows every line)
  - TONE_INK and PillTone in tokens.ts; palette 50 stops kept alive in styles.css
  - Pill, readout and list-row pages and playground controls for the new options
affects: [13-08, 13-09, 13-10, 13-11]

actuals:
  tokens: 8900
  tasks: 3
  commits: 3
plan_head_before: ca410e87cee66167ed72895d4a3f2668b49e698f
plan_head_after: 1878e88fca49665e6f99a0b523dbcfc32fa01db3

tech-stack:
  added: []
  patterns:
    - "Optional tone on an existing component, never a second badge component (prime rule 4)"
    - "Opt-in placeholder keeps every default look unchanged"

key-files:
  created: []
  modified:
    - website/src/components/app/app-foundations.tsx
    - website/src/components/app/tokens.ts
    - website/src/components/app/app-ui.css
    - website/src/app/styles.css
    - website/content/flutter/astr_widgets.dart
    - website/content/flutter/astr_list.dart
    - website/content/components/pill.mdx
    - website/content/components/readout.mdx
    - website/content/components/list-row.mdx
    - website/src/components/app/component-playgrounds.tsx

key-decisions:
  - "Pill tone stroke is the tone stop, fill is that stop at Mag.m4, words are the tone palette 50; quiet wins; null and deep space keep the accent look"
  - "Readout placeholder is opt-in; with it the unavailable state keeps the head badge and draws no detail, meter or bars"
  - "Web list rows now clamp the subtitle to two lines by default, matching the Flutter default; subtitleMaxLines null lifts it"
  - "Three per-task commits instead of the single website commit the plan's closing note names"

patterns-established:
  - "Tone ink map (TONE_INK) beside TONE_STOP; run-time stops are listed in styles.css"
  - "Playground controls generate both React and Flutter tabs for every new option"

requirements-completed: ["AIR-04", "AIR-05"]

coverage:
  - id: D1
    description: "Toned pill in the React twin, CSS role and Flutter source; quiet wins; null keeps today's look"
    requirement: "AIR-04"
    verification:
      - kind: unit
        ref: "cd website && npx tsc --noEmit && npm run lint"
        status: pass
      - kind: other
        ref: "dart analyze website/content/flutter/astr_widgets.dart"
        status: pass
      - kind: other
        ref: "website: npm run build, npm run build:turbo, npm run check, npm run check -- --http prod"
        status: pass
    human_judgment: true
    rationale: "Tint legibility and the composited 4.5 to 1 text contrast are not measured here; the widget test in plan 09 measures contrast. A screenshot was reviewed by the executor, the owner has not seen it."
  - id: D2
    description: "Readout placeholder and list-row subtitleMaxLines in the React twin, CSS and Flutter source, with unchanged defaults"
    requirement: "AIR-05"
    verification:
      - kind: other
        ref: "dart analyze website/content/flutter/astr_list.dart"
        status: pass
      - kind: other
        ref: "website: npm run build, npm run build:turbo, npm run check, npm run check -- --http prod"
        status: pass
    human_judgment: true
    rationale: "The web subtitle clamp is new on the web (Flutter already clamped to two lines); the owner should confirm that parity is wanted. No Flutter widget test exists yet (plan 09)."
  - id: D3
    description: "Pill, readout and list-row pages and playground controls generating both tabs"
    requirement: "AIR-04"
    verification:
      - kind: other
        ref: "website: npm run check (page sections, one CodeTabs, excerpt symbols) and --http prod"
        status: pass
    human_judgment: false

duration: 35min
completed: 2026-12-08
status: complete
---

# Phase 13 Plan 07: Toned Pill, Readout Placeholder and List-Row Lines Summary

**An optional four-tone AppPill/AstrPill, an opt-in `--` placeholder on AppReadout/AstrReadout and a `subtitleMaxLines` on AppListRow/AstrListRow, landed website first (React twin, CSS roles, pages, playgrounds) and in the Flutter source of truth, with every default look unchanged.**

## Performance

- **Duration:** about 35 min (start time was not captured at launch; this is an estimate)
- **Completed:** 2026-12-08T14:39Z
- **Tasks:** 3
- **Files modified:** 10 (plus 4 synced source copies left unstaged, see Issues)

## Accomplishments

- Toned pill (UI-SPEC contract 1): `AppPill tone` sets `--tone` and `--tone-ink` and adds `is-toned` only when not quiet; `.app-zone-pill.is-toned` draws stroke in the tone stop, fill at `--mag-4`, words in the palette 50 stop. `AstrPill.tone` asserts the four allowed tones and uses `AstrTone.color`, `Mag.m4` and a small private palette-50 map. `TONE_INK` and `PillTone` are in `tokens.ts`; the four palette 50 stops are listed in `styles.css` as the check demands.
- Readout placeholder (contract 3): with `placeholder` set and state unavailable the value slot draws it at the title step, the badge stays, and no detail, meter or bars are drawn. With it absent nothing changes.
- List-row lines (contract 4): `subtitleMaxLines` (default 2, null for no limit) on both twins, plus `.is-full` and `--subtitle-lines` CSS on the web.
- Pages and playgrounds: pill (tone rule, contrast statement of at least 4.5 to 1, `US AQI 42` with spoken `US AQI 42, Good`, Toned token row), readout (placeholder, AIR QUALITY and HAZE cells and states), list-row (`subtitleMaxLines`); playground controls tone, placeholder, Full subtitle generate both tabs; extra previews added for the toned pills, the unavailable placeholder readout and the full subtitle row.

## Task Commits

1. **Task 1: Toned pill (React twin, CSS, tokens, Flutter source)** - `42559cb` (feat)
2. **Task 2: Readout placeholder and list-row subtitle lines** - `4495f01` (feat)
3. **Task 3: Component pages and playgrounds** - `1878e88` (feat)

**Plan metadata:** committed separately (docs: complete plan)

## Files Created/Modified

- `website/src/components/app/app-foundations.tsx` - AppPill tone, AppReadout placeholder, AppListRow subtitleMaxLines
- `website/src/components/app/tokens.ts` - TONE_INK, PillTone, palette 50 stop names
- `website/src/components/app/app-ui.css` - `.is-toned` roles, subtitle clamp and `.is-full`
- `website/src/app/styles.css` - keeps the four palette 50 stops alive (no stop edited)
- `website/content/flutter/astr_widgets.dart` - AstrPill tone (adds the `astr_colors.dart` import)
- `website/content/flutter/astr_list.dart` - AstrReadout placeholder, AstrListRow subtitleMaxLines
- `website/content/components/pill.mdx`, `readout.mdx`, `list-row.mdx` - the new options documented
- `website/src/components/app/component-playgrounds.tsx` - tone, placeholder and Full subtitle controls

## Decisions Made

- Tint mapping, `--` default, and number-only cloud badge remain the UI-SPEC open items for owner review; nothing here decides them.
- Quiet wins at the markup level: a quiet pill never gets `is-toned` or the custom properties.
- Checked reading of the diff (acceptance criterion): with no new prop the AppReadout, AstrReadout and AstrListRow output is unchanged, and AppPill adds no class or style attribute (`tone` undefined gives `toned` false). AppListRow with no new prop keeps identical markup but now clamps its subtitle to two lines through CSS (see Deviations).

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Mismatch with plan assumption] The web list row had no subtitle clamp**
- **Found during:** Task 2
- **Issue:** The plan said "default 2 meaning today's clamp", but only Flutter clamped; the web showed every line.
- **Fix:** Added a CSS clamp of two lines by default (`--subtitle-lines`, `.is-full` lifts it) so the twins agree. Markup is unchanged for the default; a subtitle of three or more lines is now cut on the web, as in Flutter. Existing page examples use short subtitles.
- **Files modified:** `website/src/components/app/app-ui.css`, `website/src/components/app/app-foundations.tsx`
- **Committed in:** `4495f01`

**2. [Rule 3 - Blocking] Palette 50 stops in `StopName` and `styles.css`**
- **Found during:** Task 1
- **Issue:** `check-docs.mjs` requires every stop named in `tokens.ts` to be listed in `styles.css`.
- **Fix:** Listed the four palette 50 stops there (no stop value touched).
- **Committed in:** `42559cb`

**3. [Process] Three commits rather than one**
- The plan's closing note names a single website commit; the executor protocol commits per task, so there are three website commits. No file outside the plan's list was staged.

**Added beyond the list:** extra Preview entries in the pill, readout and list-row pages (toned pills, unavailable readout with placeholder, full-subtitle row) so the new states are seen and reviewed, and `website/src/app/styles.css` (touched for the stop listing above, not in the plan's `files_modified`).

**Total deviations:** 3 (1 plan-assumption fix, 1 blocking, 1 process). **Impact:** none on scope; the web subtitle clamp is the one visible change for the owner to confirm.

## Verification (each step run, results)

- `node scripts/sync-source.mjs`: run, copied 97 files.
- `npx tsc --noEmit`: run, pass.
- `npm run lint`: run, pass.
- `npm run build` (webpack): run, pass.
- `npm run build:turbo`: run, pass.
- `npm run check`: run, pass (97 source copies match, 35 timing sections, no raw colour or pixel values in app-ui.css).
- `npm run check -- --http prod`: run, pass (all pages 200, headless Chrome console clean, server log clean).
- `dart analyze website/content/flutter/astr_widgets.dart website/content/flutter/astr_list.dart`: run, no issues.
- Screenshots (headless Chrome, 1440 and 500 wide) of pill, readout and list-row: run and reviewed. Toned pills (all three tones plus quiet grey), the readout with `--` and its Zone badge, and the full-subtitle row all render without overflow at 500 wide. The info pill and the compact toned form were not separately screenshotted. The owner has not reviewed them.
- Composited text contrast of the toned pill: **not measured** (plan 09 widget test).
- Flutter widget tests: not run (no widget test exists yet for the new options; plan 09).
- Acceptance greps: no hex, `rgb(`, pixel literal, `Colors.`, numeric `EdgeInsets` or `fontSize` added; `globals.css`, `check-docs.mjs`, vectors and the colour stops unchanged.

## Issues Encountered

- The plan-mandated `sync-source.mjs` also refreshed four synced copies under `website/content/source/` (`api_config.dart`, `astr_sky_model.dart`, `astr_sky.py`, the sky-model vectors) because earlier phase 13 app commits changed their originals. They are left modified and unstaged, as the plan says not to stage source copies here; `npm run check` passes only with them in sync, so they need their own website commit after the app commits.
- No dev server was running; the prod server started for screenshots was stopped afterwards.

## Known Stubs

None.

## Threat Flags

None. No new endpoint, auth path or file access; no package added.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness

- Plan 08 (cloud-bar foot, hero notes) can use `AppPill tone` and `AstrPill(tone:)` and `AstrListRow(subtitleMaxLines:)` as documented.
- Plan 09 must mirror `astr_widgets.dart` and `astr_list.dart` byte for byte into `lib/core/design/` (they now differ from the mirror), add widget tests (toned pill states, contrast measurement at least 4.5 to 1, readout placeholder, row lines) and run `flutter analyze`.
- Owner review items unchanged: oxygen airglow tint also colours errors; `--` default for all readouts; number-only badge.

## Self-Check: PASSED

- Files modified exist: all 10 listed paths found.
- Commits `42559cb`, `4495f01`, `1878e88` are ancestors of HEAD.

---
*Phase: 13-air-quality-in-sky-state-and-atmospherics*
*Completed: 2026-12-08*
