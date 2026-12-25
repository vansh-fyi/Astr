---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "03"
subsystem: design-system-text-field
tags: [flutter, react, text-field, keyboard-search, design-system, website-docs]

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: 18-02 scoped search (the later plans that submit through this field)
provides:
  - AstrGlassTextField.onSubmitted and AstrGlassTextField.textInputAction, with Search as the default keyboard action when onSubmitted is set; the field keeps focus and text on submit
  - AppTextField.onSubmit on the web, with the Search enter key hint, Enter submitting once, no repeat, no submit while composing and none on a multiline field
  - Text field page section, API row, usage and a live submit example, and a Submit action playground toggle
affects: [18-04, 18-05, 18-06, 18-07, 18-13]

actuals:
  tokens: 9000
  tasks: 1
  commits: 2

plan_head_before: 82c902c9d5e23a443ea870c1439872ae36c8db95
plan_head_after: ad50327246140fcb34225a25e8e219684441fd8d

tech-stack:
  added: []
  patterns:
    - "A supplied onEditingComplete replaces Flutter's default unfocus for Search, Done and Go, so a submit keeps the keyboard up"
    - "New optional field parameters default to null, and asserts guard only the new parameter, so existing callers compile and behave unchanged"

key-files:
  created: []
  modified:
    - lib/core/design/astr_glass.dart
    - test/core/design/astr_glass_test.dart
    - website/content/flutter/astr_glass.dart
    - website/content/components/text-field.mdx
    - website/src/components/app/app-text-field.tsx
    - website/src/components/app/playground.tsx
    - website/src/mdx-components.tsx

key-decisions:
  - "textInputAction is left null by default and becomes Search only when onSubmitted is set; a caller's own value always wins, so a field without onSubmitted keeps the platform key exactly as before"
  - "Submit keeps focus by passing an empty onEditingComplete whenever onSubmitted is set; the new widget test fails if it is removed (mutation checked)"
  - "onSubmitted on a multiline field asserts in Flutter and is ignored on the web; Enter there stays a new line"
  - "The web twin has no separate action prop: onSubmit sets enterKeyHint to search, and textInputAction stays Flutter-only"

patterns-established:
  - "A documented example component (TextFieldSubmitExample) drives the real handler so a page shows submission, not a static picture"

requirements-completed: [CAT-04]

coverage:
  - id: D1
    description: "AstrGlassTextField submits through the keyboard Search action once, keeps focus and text, submits nothing on typing or Clear, cannot submit when disabled, and leaves callers without onSubmitted unchanged"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/core/design/astr_glass_test.dart#text field submit"
        status: pass
    human_judgment: false
  - id: D2
    description: "The website Text field page, API table, code tabs, playground and live submit example document the same behaviour for React and Flutter, and the Flutter mirror is byte-identical"
    requirement: CAT-04
    verification:
      - kind: other
        ref: "cmp website/content/flutter/astr_glass.dart lib/core/design/astr_glass.dart"
        status: pass
      - kind: other
        ref: "npm run check && npm run check -- --http prod (website)"
        status: pass
    human_judgment: true
    rationale: "Normal, narrow and 200% text views of the field in both implementations were not looked at (no screenshot was taken), and the web Enter behaviour was not driven in a real browser"

duration: about 30 min
completed: 2026-12-25
status: complete
---

# Phase 18 Plan 03: Keyboard Search on the shared text field Summary

**The shared glass text field submits from the keyboard Search key on both platforms: `onSubmitted` plus `textInputAction` in Flutter, `onSubmit` plus the Search enter key hint on the web, with focus and text kept and existing callers untouched.**

## Performance

- **Duration:** about 30 min (the start time was not captured; estimated)
- **Completed:** 2026-12-25T16:20Z
- **Tasks:** 1
- **Files modified:** 7

## Accomplishments

- `AstrGlassTextField` takes `onSubmitted` and `textInputAction`. With `onSubmitted` set and no explicit action the keyboard key is Search. Pressing it calls the callback once with the text; the field keeps focus and text, Clear still keeps focus, typing and clearing submit nothing, and a disabled field cannot submit.
- `AppTextField` takes `onSubmit`: Enter on a single-line field calls it once (no held repeat, no submit while an input method is composing), sets `enterKeyHint="search"`, and a multiline field keeps Enter as a new line.
- The Text field page documents the Submit action, adds the API row (React `onSubmit`, Flutter `onSubmitted` and `textInputAction`), the usage in both tabs, a live `TextFieldSubmitExample` in the preview, a `Submit action` playground toggle with code for both tabs, and notes that no app screen sets it yet.
- The site's Flutter source was edited first, then mirrored byte for byte into `lib/core/design/astr_glass.dart`.

## Task Commits

1. **Task 1: Document and mirror submit support on the existing field**
   - `4306787` feat(18-03): add keyboard Search submit to the glass text field (app: `lib/core/design/astr_glass.dart`, `test/core/design/astr_glass_test.dart`)
   - `ad50327` docs(18-03): document keyboard Search submit on the text field (website files)

**Plan metadata:** committed separately (docs: complete plan)

## Files Created/Modified

- `lib/core/design/astr_glass.dart` - the byte-identical mirror with `onSubmitted`, `textInputAction`, `_keepFocus`
- `test/core/design/astr_glass_test.dart` - eight cases in `text field submit` (Search default, caller action wins, no submit means no change, once with focus and text kept, typing submits nothing, Clear then submit, disabled, multiline assert)
- `website/content/flutter/astr_glass.dart` - the site's Flutter source of record
- `website/content/components/text-field.mdx` - Submit action prose, API row, usage lines, live example, excerpt symbols, "app uses today" note
- `website/src/components/app/app-text-field.tsx` - `onSubmit`, `submitsOn`, `enterKeyHint`
- `website/src/components/app/playground.tsx` - `TextFieldSubmitExample`, the Submit action toggle and generated code
- `website/src/mdx-components.tsx` - registers `TextFieldSubmitExample`

## Decisions Made

See `key-decisions`. No third-party dependency was added and no network or provider call was made.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Registered the new example in `website/src/mdx-components.tsx`**
- **Found during:** Task 1
- **Issue:** The plan lists no `mdx-components.tsx` change, but a page can only use `TextFieldSubmitExample` once it is registered (the "real example submission" the action asks for).
- **Fix:** Added the import and the registry entry.
- **Files modified:** `website/src/mdx-components.tsx`
- **Verification:** `npx tsc --noEmit`, both builds and `npm run check` pass.
- **Committed in:** `ad50327`

---

**Total deviations:** 1 auto-fixed (1 blocking). **Impact on plan:** one extra file in the website commit; no scope creep.

## Issues Encountered

- A lint-style analyzer note (`prefer_const_constructors`) appeared in the new test; fixed before the commit.
- The first `npm run build` result was read from its route table output; its exit code was not captured because the command was piped. The route table prints only on success, and the following `build:turbo`, `check` and `check -- --http prod` runs all exited 0.

## Verification Results

| Command | Result |
| --- | --- |
| `cmp website/content/flutter/astr_glass.dart lib/core/design/astr_glass.dart` | identical |
| `flutter analyze lib/core/design/astr_glass.dart test/core/design/astr_glass_test.dart` | no issues |
| `flutter test --no-pub test/core/design/astr_glass_test.dart` | 56 passed, including 8 new |
| Wider run: `test/core/design`, `add_location_screen_test.dart`, `iss_objects_route_test.dart` | 468 passed |
| Mutation check: set `onEditingComplete: null` | the Search focus test fails; restored |
| `node website/scripts/sync-source.mjs` and `--check` | 133 copies match |
| `npx tsc --noEmit`, `npm run lint` | clean |
| `npm run build` | completed, route table printed (exit code not captured, see above) |
| `npm run build:turbo` | exit 0 |
| `npm run check` | exit 0 |
| `npm run check -- --http prod` | exit 0; pages 200, console and server log clean |

## Not Run

- The human check: normal, narrow and 200% text field examples in both implementations were not reviewed, and no screenshot was taken. The web Enter behaviour was not driven in a headless browser; it is covered by the type check, builds and the page check only, with no React unit test (the website has no component test runner for this folder). The Flutter 200% text case has no new test.
- These are carried to `/gsd-verify-work` with the field examples on the Text field page.

## User Setup Required

None - no external service configuration required.

## Threat Flags

None. T-18-03 is mitigated: a test proves one submit for the enabled field and none for a disabled field, typing or Clear. No dependency was added (T-18-SC).

## Next Phase Readiness

Plans that need to submit a search (the Objects screen and the Map search) can pass `onSubmitted` and rely on Search keeping focus. No app screen sets it yet.

---
*Phase: 18-extensive-catalogue-discovery-and-observing-details*
*Completed: 2026-12-25*
