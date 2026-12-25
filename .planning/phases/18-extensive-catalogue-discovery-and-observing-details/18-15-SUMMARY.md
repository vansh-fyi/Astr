---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "15"
subsystem: design-system-guidance-card
tags: [flutter, react, guidance-card, naked-eye-verdict, accessibility, website-docs]

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: "18-11 scorer whose reasons (Not visible, Too cloudy, clear-sky estimate, unavailable causes) the card words; 18-17 finding that the one-line pill clips below 320 wide at 200 percent text; 18-14 search group as the page and test pattern"
provides:
  - "AppGuidanceCard and AstrGuidanceCard with six typed states (loading, rated, noWindow, cloudOnly, unavailable, unknownBrightness): mark and verdict, one reason line, one quiet info pill, an optional small Retry"
  - "Guidance card component page on the website (Preview, live 9-way Variants playground with Large text and Narrow column, one CodeTabs, API, tokens, Timing), route, nav, overview row and check-docs coverage"
  - "Eye, eye-off and clock glyphs in the web glyph set"
affects: [18-12, 18-13]

actuals:
  tokens: 20700
  tasks: 1
  commits: 2
plan_head_before: 1bf5e7fd7d0b0523d4e0b5d6033a8b99ac502470
plan_head_after: a30af895e82a469c49406e72c2b77606b10e4913

key-files:
  created:
    - website/content/components/guidance-card.mdx
    - website/src/components/app/app-guidance-card.tsx
    - website/src/components/app/guidance-example.tsx
    - website/src/app/components/guidance-card/page.tsx
    - website/content/flutter/astr_guidance.dart
    - lib/core/design/astr_guidance.dart
    - test/core/design/astr_guidance_test.dart
  modified:
    - website/src/components/app/app-icons.tsx
    - website/src/components/app/app-ui.css
    - website/src/components/app/component-playgrounds.tsx
    - website/src/lib/docs-nav.ts
    - website/content/components.mdx
    - website/scripts/check-docs.mjs
    - test/core/design/token_mirror_test.dart

key-decisions:
  - "State is typed, not inferred: the card never compares or rounds anything. The screen (18-12/18-13) builds verdict, reason and pill words from the 18-11 scorer; the card owns marks, layout, the placeholder and the Retry rule"
  - "No window and cloud-only are different states with different words and marks (eye-off, cloud); a rated verdict with the cloud forecast missing keeps its verdict and carries the one pill Clouds not included, with a Retry for the forecast"
  - "The pill is the wrapping info form only, never the one-line tag, so 18-17's clipping at 233 wide and 200 percent text cannot recur here (tested)"
  - "A cell with no verdict draws --:-- hidden from assistive technology and is read as No verdict; loading is read once by the spinner. The card is one labelled group and not a live region"
  - "Retry is offered only for rated (missing clouds) and unavailable (calculation); while it runs the pill reads busyText, a rated card keeps its verdict and an unavailable card shows the spinner beside --:--"
  - "The cloud-only mark is the cloud glyph. UI-SPEC names eye, clock and eye-off only; the cloud keeps Too cloudy distinct from Not observable (proposal)"

requirements-completed: [CAT-08]

coverage:
  - id: D1
    description: "Six distinct guidance states in React and Flutter with the same words, marks, one pill and one Retry; Not observable and Too cloudy never share words or mark"
    requirement: CAT-08
    verification:
      - kind: unit
        ref: "test/core/design/astr_guidance_test.dart (27 cases run, 5 opt-in captures skipped)"
        status: pass
      - kind: other
        ref: "cmp website/content/flutter/astr_guidance.dart lib/core/design/astr_guidance.dart"
        status: pass
      - kind: other
        ref: "npm run check (guidanceComponentChecks) and npm run check -- --http prod"
        status: pass
    human_judgment: false
  - id: D2
    description: "Card stays whole at 320 and 233 wide at 100 and 200 percent text, with one explanatory pill, a 55 Retry hit area, no sideways scroll"
    requirement: CAT-08
    verification:
      - kind: unit
        ref: "astr_guidance_test.dart#guidance card narrow and large text"
        status: pass
    human_judgment: false
  - id: D3
    description: "Look, Red Mode contrast of the quiet pill, glyph fidelity to the Tabler release, TalkBack and VoiceOver reading of the group, and the owner's judgement of the wording and marks"
    verification: []
    human_judgment: true
    rationale: "Only fixture screenshots (headless Chrome and a Flutter render with the real fonts) exist; no device, screen reader or owner review"

duration: "not clock-measured"
completed: 2026-12-26
status: complete
---

# Phase 18 Plan 15: Guidance card Summary

**The naked-eye guidance card is documented on the website first and mirrored byte for byte into Flutter: six typed states on plain glass (loading, rated, no window, cloud-only, unavailable, unknown brightness), a mark and verdict, one reason line that leads with the evidence and at most one wrapping info pill with a small Retry, with Not observable and Too cloudy kept as different outcomes.**

## Performance

- **Tasks:** 1 of 1
- **Commits:** 2 (website, then app), plus the plan metadata commits
- **Files:** 14 (7 created, 7 modified)

## Accomplishments

- API (both platforms): `AppGuidanceCard({ state, verdict, reason, note, spokenNote, mark, onRetry, retryLabel, retryBusy, busyText })` and `AstrGuidanceCard(state:, verdict:, reason:, note:, spokenNote:, mark:, onRetry:, retryLabel:, retryBusy:, busyText:)`. `AstrGuidanceState` is `loading, rated, noWindow, cloudOnly, unavailable, unknownBrightness`; `AstrGuidanceMark` is `eye, clock`.
- Marks: eye (rated), clock (best later), eye-off (no window), cloud (cloud-only); none for the three states with no verdict. The pill words of loading (`Loading guidance`) and unknown brightness (`Brightness unknown · No naked-eye verdict`) are component-owned; every other pill is the screen's words. Flutter asserts a verdict for the three verdict states and a note for unavailable.
- Website first: page with eight fixture previews (one at Large text and Narrow column), a nine-way Variants playground (adds Clouds not included, Best later and No position) with Large text and Narrow column toggles and React and Flutter code generated from one made-up table, API, tokens, Timing, prose with the state table, evidence rules, Retry rule, accessibility and Red Mode statements. Route, nav, overview row, `check-docs.mjs` page and label lists and a new `guidanceComponentChecks` (same six states in order, same words, one pill, one Retry, marks present in both, no inline style, mirror identical, page states the contract).
- Flutter mirror `lib/core/design/astr_guidance.dart` is byte-identical to `website/content/flutter/astr_guidance.dart`.
- 27 widget tests: every state's words, marks and pill count; three different outcomes for rated, no window and cloud-only; plain glass with no button or glow; asserts; one labelled group, `No verdict` reading, loading read once, spoken pill words, no live region; Retry only where recoverable, beside the pill, 55 hit area, gone while busy; all six states whole at 320 and 233 wide at 100 and 200 percent text and taller, never wider, at 200 percent; a long pill wraps at 233 wide and 200 percent.

## Task Commits

1. **Task 1 (website):** `c9751dc3` (docs) - page, React, CSS, glyphs, playground, route, nav, overview, check, Flutter source of record
2. **Task 1 (app):** `a30af895` (feat) - mirror, tests, token mirror list

**Plan metadata:** the SUMMARY and STATE commits follow this file.

## Verification Results (actual)

- `cmp website/content/flutter/astr_guidance.dart lib/core/design/astr_guidance.dart`: identical.
- `flutter analyze lib/core/design/astr_guidance.dart test/core/design/astr_guidance_test.dart test/core/design/token_mirror_test.dart`: No issues found.
- `flutter test --no-pub test/core/design/astr_guidance_test.dart test/core/design/token_mirror_test.dart`: all passed (the guidance file: 27 passed, 5 opt-in captures skipped without ASTR_CAPTURE_DIR).
- `node website/scripts/sync-source.mjs` and `--check`: 149 copies match (astr_guidance.dart and the card are not in the source manifest, so nothing changed).
- Website, in order, after the last website change: `npx tsc --noEmit` rc 0; `npm run lint` rc 0; `npm run build` rc 0 (route `/components/guidance-card` built); `npm run build:turbo` rc 0; `npm run check` rc 0 (includes the new guidance card line); `npm run check -- --http prod` rc 0 (all pages 200, Chrome console clean, server log clean). Builds were serialized; no other website process was running. A `next start` I started on port 3917 for screenshots was stopped afterwards.
- Not run: any device, TalkBack, VoiceOver, the website under the red overlay, any live provider or Worker call (all fixture-only; no network contact beyond localhost).

## Evidence captured (fixture, not device)

Scratchpad only, not committed, in `/private/tmp/claude-501/s/676086392110/scratchpad/shots15/`. Website: headless Chrome of `/components/guidance-card` at 1280 and 520 wide (`guidance-1280.png`, `guidance-520.png`). Flutter (real Satoshi, Inter and Tabler fonts, opt-in capture group in `astr_guidance_test.dart`: `ASTR_CAPTURE_DIR=<dir> flutter test test/core/design/astr_guidance_test.dart --plain-name "six guidance states"`): `flutter/guidance-390-100.png`, `guidance-320-100.png`, `guidance-320-200.png`, `guidance-233-200.png` and `guidance-320-200-red.png` (Red Mode multiply). Each shows loading, visible now, best at with the missing-cloud pill and Retry, no window, cloud-only, unavailable with Retry, and unknown brightness. I viewed the 390 wide set, the 320 wide 200 percent set, the Red Mode set and both website screenshots: the states read distinctly, the pill and verdict wrap, the card grows taller and never wider, and under Red Mode every word and mark remains.

## Deviations from Plan

**1. [Rule 3 - Blocking] The live playground is `component-playgrounds.tsx`, not `playground.tsx`.** As in 18-14 and 18-17, the configuration lives in `component-playgrounds.tsx`; `playground.tsx` and `mdx-components.tsx` needed no change (the page uses already-registered components and the config name).

**2. [Rule 2 - Missing critical] Three glyphs added to the web glyph set.** `eye`, `eye-off` and `clock` were missing from `app-icons.tsx` (the cloud glyph existed). The file states its path data is copied verbatim from Tabler 3.56.0, but no SVG source of the release is on this machine (the Flutter package carries only the icon fonts) and no network was used, so the three paths were written out from the Tabler outline shapes rather than copied from the release. They were compared by eye with the Flutter rendering of the real font glyphs (same shapes) but are not byte-verified. The file's "verbatim" comment is therefore not guaranteed for these three.

**3. [Rule 1 - Design] The cloud glyph marks Too cloudy.** UI-SPEC names the eye, clock and eye-off only; reusing the eye-off for Too cloudy would give Not observable and Too cloudy the same mark. The cloud (already a web glyph, `TablerIcons.cloud` in Flutter) keeps them distinct as D-16 requires. Proposal for the owner.

**4. [Rule 3 - Blocking] A Flutter test-font artefact shaped one test.** `flutter_test` draws every glyph a full em wide, so a real pill sentence wraps and pushes the Retry under it; the Retry-beside-the-pill test uses a short note. The real-font captures show the Retry beside the pill at 390 wide.

**Total deviations:** 4 (1 design, 1 missing critical, 2 blocking). **Impact:** none beyond the plan's files, except the three glyphs, which are in `app-icons.tsx` (listed in files modified by this commit but not in the plan's list).

## Known gaps and open items

- **Not wired:** no screen draws the card. The object detail's verdict cell is still the pending placeholder; 18-12 maps the 18-11 scorer onto the six states and the words (including the `Visible at {time}` date forms and the cloud-forecast-saved pill) and 18-13 places the card. The words on the page are made-up fixtures, not a prediction.
- **Red Mode contrast of the quiet info pill is low:** in the 320 wide 200 percent Red Mode capture the pill's muted words and stroke are dim against the card (readable but faint). That is the shared quiet pill role under the global multiply, not something this card sets; I did not change the pill. Owner review on hardware is still needed.
- **Glyph fidelity:** the eye, eye-off and clock path data are not verified against the Tabler 3.56.0 release (see deviation 2). Replace them from the release if byte accuracy matters.
- **Red Mode on the website** was not captured (the website has no overlay in this fixture); only the Flutter Red Mode capture exists.
- **`AstrListRow` `titleMaxLines` (open from 18-09)** is not in this plan's scope (the card has no list row) and was not touched.
- Manual TalkBack and VoiceOver runs, device screenshots and a real-sky comparison of any verdict were not done; the 200 percent evidence is a fixture render and the widget tests, not a device.
- Pre-existing, unchanged: the Popular-row overflow at 320 and 200 percent noted in 18-09, and the shared one-line pill's clipping below 320 wide at 200 percent noted in 18-17 (this card does not use that form).

## Threat flags

None beyond the plan's threat model. T-18-15 mitigated: tests assert one pill at most in every state, typed state words, the distinct no-window and cloud-only outcomes, and the narrow and 200 percent variants; the website check keeps both implementations equal. No new dependency (T-18-SC), no network.

## Self-Check

- All created files exist; commits `c9751dc3` and `a30af895` are ancestors of HEAD; `docs/next-steps.md` and `.planning/phases/19-*` untouched; `.planning` and root `CLAUDE.md` not staged in task commits.
- No stubs added in app code.

## Self-Check: PASSED
