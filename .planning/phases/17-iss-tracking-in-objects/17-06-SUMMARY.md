---
phase: 17-iss-tracking-in-objects
plan: "06"
subsystem: ui
tags: [iss, disclosure, list-row, readout, accessibility, flutter, react, website]

requires:
  - phase: 17-iss-tracking-in-objects
    provides: viewing intervals, reasons and clipping of 17-05, which the examples show
provides:
  - AstrDisclosureRow and AppDisclosureRow, one disclosure contract in both languages
  - AstrListRow expanded and spokenSubtitle; AstrReadout wrap, spokenValue and spokenDetail
  - made-up ISS pass row and readout states on the List row and Readout pages
affects: [17-08, 17-09]

estimate:
  tokens: 18000
actuals:
  tokens: 13700
  tasks: 3
  commits: 4
plan_head_before: 2fb8c841af072a0c7a664acf17cb3af626423d0b
plan_head_after: faacb1ee1fae86bb2cd80b2a36361ff650a2f628

tech-stack:
  added: []
  patterns:
    - a disclosure is the shared list row plus its details and one note; the caller owns the expanded state
    - one made-up object drives an example's preview and both generated code tabs

key-files:
  created: []
  modified:
    - website/content/flutter/astr_list.dart
    - lib/core/design/astr_list.dart
    - test/core/design/astr_list_test.dart
    - website/src/components/app/app-foundations.tsx
    - website/src/components/app/app-ui.css
    - website/src/components/app/app-icons.tsx
    - website/src/components/app/component-playgrounds.tsx
    - website/content/components/list-row.mdx
    - website/content/components/readout.mdx

key-decisions:
  - "17-06: a pass row is AstrDisclosureRow (AstrListRow plus details and one note); it is named Show or Hide with what opens, draws its own chevron, cuts no text and animates nothing on expand"
  - "17-06: ISS loading uses the Readout Loading variant (a spinner in each cell) with one Loading ISS data pill, not --:-- with a single shared spinner as the UI-SPEC words it; the owner's standing rule wins"
  - "17-06: a row whose pass start is unknown reads --:-- in its title and is named by its peak time, so two clipped rows do not share a name"

requirements-completed: []  # Plan lists ISS-02, ISS-03 and ISS-04. Not marked complete, on the dispatch's instruction.

coverage:
  - id: D1
    description: "One disclosure per pass reports the expanded state, keeps focus and cuts no text"
    requirement: ISS-03
    verification:
      - kind: unit
        ref: "test/core/design/astr_list_test.dart#AstrDisclosureRow"
        status: pass
      - kind: automated_ui
        ref: "headless Chrome accessibility node: name Show/Hide, expanded false/true, focus kept after Enter and Space"
        status: pass
    human_judgment: false
  - id: D2
    description: "Row and readout states on the two component pages, with generated code in both languages"
    requirement: ISS-03
    verification:
      - kind: manual_procedural
        ref: "captures at 1440 and 500 px, reviewed by the executor"
        status: pass
    human_judgment: true
    rationale: "The tracer task asked for a human check; no person has reviewed the renders, layout or wording"
  - id: D3
    description: "A screen reader announces the row, its state and the spoken forms sensibly"
    requirement: ISS-03
    verification: []
    human_judgment: true
    rationale: "No VoiceOver or TalkBack run; only the semantics tree and the browser's accessibility node were read"

duration: 23min
completed: 2026-12-20
status: complete
---

# Phase 17 Plan 06: ISS pass disclosure components Summary

**The design system now has a disclosure row for ISS passes, in Flutter and React, with the pass and readout states shown on the List row and Readout pages from made-up values. No app screen uses it yet.**

## Performance

- **Duration:** about 23 min
- **Started:** 2026-12-20T18:28:51Z
- **Completed:** 2026-12-20T18:51:10Z
- **Tasks:** 3 of 3
- **Files changed:** 9 (744 insertions, 56 deletions)

## Accomplishments

- `AstrDisclosureRow` / `AppDisclosureRow`: the whole row is one control, named Show or Hide with what opens, with the expanded state reported, a chevron whose shape carries the state, the details in place and one info pill for `--:--`.
- `AstrListRow` can be a disclosure and take a spoken subtitle. `AstrReadout` can wrap every line and take spoken forms. Rows and readouts that use none of these behave as before.
- List row page: likely visible, partly in shadow, very low, clipped and visibility unknown rows.
- Readout page: live position, next pass, mixed (position known, visibility not checked), clipped, withheld and loading.
- Both playgrounds have large text and narrow column controls for these states.

## Task Commits

1. **Task 1, one expandable pass (tracer):** `4f9591c` (app), `57bad8a` (website)
2. **Task 2, variants and website checks:** `8c3b135` (website)
3. **Task 3, mirror and state semantics:** `faacb1e` (app, tests)

No metadata commit, as instructed. Nothing was pushed. No requirement was marked complete.

## Documentation and copies

| Surface | Change |
|---|---|
| Specification | none; no science or screen behaviour changed |
| Component/API pages | `list-row.mdx`, `readout.mdx` |
| Code | `astr_list.dart`, `app-foundations.tsx`, `app-ui.css`, `app-icons.tsx`, `component-playgrounds.tsx` |
| Mirror | `lib/core/design/astr_list.dart`, byte-identical to the website source |
| Manifest copies | none; no quoted app source changed |

## Verification (on the final content)

| Check | Result |
|---|---|
| `flutter analyze lib/core/design/astr_list.dart` | no issues |
| `flutter analyze` on the test file | one import-order info, on a line that was already there |
| `cmp` website source and mirror | identical |
| `astr_list_test.dart` | 59 passed |
| `test/core/design` | 405 passed |
| Whole Flutter suite | 3119 passed, 12 skipped |
| `sync-source.mjs` and `--check` | 130 copies match |
| `tsc`, `lint`, `build`, `build:turbo`, `check`, `check -- --http prod` | all exit 0 |
| Generated Flutter code of 15 pass variants | compiled with no errors or warnings and built in a temporary test, then removed |

The generated React snippets are text shown on the pages and were not compiled.

## Visual review

Headless Chrome on the built site at 1440 and 500 px. A script checked every row and readout state for page or stage overflow and clipped text (none) and for console errors (none). I looked at a selection of the captures: collapsed, expanded, focus, the gallery, clipped, partly shadowed, mixed, withheld, loading, large and narrow, and a red multiply overlay. That overlay is a stand-in in the test browser, not the app's Red Mode. The server and browser the script started are stopped.

The Flutter row was also rendered with the app's fonts in a temporary widget test at 320, 320 with 200 percent text, 233 with 1.618 times text, and 610.

Captures are under `/private/tmp/claude-501/s/052942791630/scratchpad/17-06` (`shots-t1`, `shots-t2`, `shots-t3`, `flutter-shots`), which a reboot or cleanup can remove.

## Provenance

All pass, position and weather values in the examples and tests are made up, labelled on the page as not a prediction, and derive from no orbit, place or provider. No network request to any provider or Astr endpoint.

## Deviations from Plan

**1. [Rule 3] Files beyond the list** (`4f9591c`, `57bad8a`). The List row and Readout playgrounds live in `component-playgrounds.tsx`, not `playground.tsx`, which is unchanged. `app-icons.tsx` gained `chevron-down` and `chevron-up`.

**2. [Rule 2] Readout additions** (`4f9591c`). `wrap`, `spokenValue` and `spokenDetail` were needed for complete text at large sizes and for degrees and compass points spoken in full.

**3. [Rule 1] `--:--` split across two lines** (`8c3b135`). Seen on the web at narrow width with large text. The row title now moves the placeholder to the next line whole. The Flutter renders did not show the fault.

**4. Loading follows the owner's rule, not the UI-SPEC wording.** See the decisions above. No Retry is shown; the UI-SPEC names none for these states.

**5. Tracer gate not paused.** Task 1 carries a `<human-check>`. The plan is `autonomous: true` and the dispatch asked for every task, so execution continued, as in 17-02 and 17-05.

**6. Task 3 is a test commit only.** The mirror was updated in Task 1, before its tests could run.

**7. Commits on `main`**, as the dispatch directed.

**Total deviations:** 3 auto-fixed, 4 other.

## Open gates

- No person has reviewed the renders, the row design or the wording. The clipped title and its "peak 19:02" name are not in the UI-SPEC.
- Device or simulator, VoiceOver, TalkBack and the app's Red Mode overlay: not run.
- ISS-02, ISS-03 and ISS-04 stay unchecked in REQUIREMENTS.md.
- The earlier gates stand: no element-age limit is measured, so the app computes no ISS position or pass.

## Next Phase Readiness

17-08 and 17-09 use `AstrDisclosureRow(title, subtitle, spokenSubtitle, detailsName, expanded, onExpandedChanged, details, note)`. Give each row a key from a stable pass identity and hold `expanded` by that identity. Pass `wrap: true` to the detail readouts. The screen still has to supply the site-local times with their zone context, the spoken forms, the forecast cloud line and "Brightness unknown", and keep focus on the scope control when it removes an expanded row.

## User Setup Required

None.

## Known Stubs

None. The made-up values are page examples, not app data.

---
*Phase: 17-iss-tracking-in-objects*
*Completed: 2026-12-20*

## Self-Check: PASSED

Commits 4f9591c, 57bad8a, 8c3b135 and faacb1e are on the branch and the listed files exist.
