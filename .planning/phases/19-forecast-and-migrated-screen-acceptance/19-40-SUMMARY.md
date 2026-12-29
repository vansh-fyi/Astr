---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "40"
subsystem: ui
tags: [flutter, design-system, responsive, website, container-query, real-fonts]
requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: "19-37 owner rows GAP2-3.3 (two rows of two) and GAP2-3.4 (stack the cards)"
provides:
  - "AstrEventTimes stands the four rise and set cells two by two when a quarter cell cannot hold MOONRISE, on the web and in the app"
  - "AstrCardPair keeps each card at least 144 wide at the text size and stacks VISIBILITY above MOON when two do not fit; 165 is the least height"
  - "test/helpers/real_fonts.dart: the app's Satoshi and Inter files for a widget test"
  - "Home proved at 320 wide / 200 percent and 390 wide / 150 percent in four scenes"
affects: [phase-19-verification, UX-02, 19-41]
actuals:
  tokens: 52000
  tasks: 3
  commits: 4
plan_head_before: 8d3381c826ef9d27871ceaa547062c875576d15b
plan_head_after: fd815d9dd06bea6d23664e9f7ef9f5eb68ddfdde
commits: 4
tech-stack:
  added: []
  patterns:
    - "A component adapts its structure, not its sizes: LayoutBuilder plus a TextPainter measurement with the ambient text scaler"
    - "A container query with a literal width derived in a comment from tokens and a measured label (233 + 34 = 267)"
key-files:
  created:
    - test/helpers/real_fonts.dart
  modified:
    - website/content/components/conditions-card.mdx
    - website/content/components/visibility-card.mdx
    - website/content/components/moon-card.mdx
    - website/src/components/app/app-ui.css
    - website/src/components/app/app-widgets.tsx
    - website/content/flutter/astr_widgets.dart
    - lib/core/design/astr_widgets.dart
    - test/core/design/astr_widgets_test.dart
    - test/features/dashboard/presentation/pages/home_screen_states_test.dart
key-decisions:
  - "Branch two-rows (GAP2-3.3) and branch stack (GAP2-3.4), both the owner's recommended answers"
  - "Switch for the cells: a quarter cell must hold MOONRISE (52.64 in Satoshi Medium at step -2, measured in Chrome and in Flutter alike) plus 2 x (3 + 1); four cells and three f8 gaps need 266.56, so the web rule is under 267 (233 + 34)"
  - "Least card width for the pair is 144 at the person's text size; VISIBILITY and the widest pill already fit a 144 head (label slot 58.46 against the 47.02 word), so no wider token sum was needed"
requirements-completed: [UX-02]
duration: ~90min
completed: 2026-12-29
status: complete
coverage:
  - id: D1
    description: "Finding 3.3: the four rise and set cells stand two by two when a label does not fit; every label whole; a row that fits and a row of two are unchanged"
    requirement: UX-02
    verification:
      - kind: unit
        ref: "test/core/design/astr_widgets_test.dart#with the real faces (plan 19-40)"
        status: pass
    human_judgment: true
    rationale: "The owner judges the look of the two-row form on a phone"
  - id: D2
    description: "Finding 3.4: VISIBILITY above MOON at the full width when two cards at least 144 wide do not fit; 144 by 165 alone and side by side at 360+ unchanged"
    requirement: UX-02
    verification:
      - kind: unit
        ref: "test/core/design/astr_widgets_test.dart#with the real faces (plan 19-40)"
        status: pass
    human_judgment: true
    rationale: "The owner judges the look of the stacked form on a phone"
  - id: D3
    description: "Home reports no overflow with whole time labels and VISIBILITY at 320/200 percent and 390/150 percent in four scenes"
    requirement: UX-02
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/pages/home_screen_states_test.dart#Home at"
        status: pass
    human_judgment: false
---

# Phase 19 Plan 40: Narrow-phone and enlarged-text forms for the time cells and the card pair Summary

The four rise and set cells stand in two rows of two, and VISIBILITY stands above MOON at full width, when a narrow phone or enlarged text leaves no room for whole words; at normal text on a phone 360 wide or wider nothing moves.

## Branches taken

- **GAP2-3.3, branch two-rows.** Page rule first (conditions-card.mdx, a note and a token row), then `.app-event-times` as a container with `@container (width < 267px)` giving the four-cell `.app-cells` two equal columns (a row of two is left out by `:nth-child(4):last-child`), then `AstrEventTimes` in Flutter: a `LayoutBuilder` plus a `TextPainter` of the widest label in `AstrText.labelSm` with the ambient text scaler and direction; two `IntrinsicHeight` rows when it exceeds a quarter cell less 3 + 1 on both sides. Nothing made smaller, tighter or shorter.
- **GAP2-3.4, branch stack.** `_AstrMiniCard` keeps its 144 width and gets 165 as its least height (an `IntrinsicHeight` bounds its `Expanded` children); `AstrCardPair` measures with a `LayoutBuilder` and stands the pair side by side (equal height, `IntrinsicHeight` row) when `2 x textScaler.scale(144) + 13` fits, otherwise stacks the cards, f13 apart, each the full width. Web: `.app-card-pair` wraps, flex basis and min width f144, mini card height became a least height. The moon card's "open question for the owner" is replaced by the decision.

## Measured

- Label widths in Satoshi Medium at step -2, scale 1: SUNRISE 41.33, SUNSET 37.62, MOONRISE 52.63, MOONSET 48.92, VISIBILITY 47.02 (Chrome measured 52.64 for MOONRISE; the two agree to a hundredth). Default test font: MOONRISE about 80.
- Rectangles before the change, 390 row: cells 91.5 wide, f8 apart, 55 high (asserted unchanged). Switch: two rows at 266.5, one row at 267.
- Chrome page check on the built CSS: rows of 250 and 266 stand two by two; 267 and 349 one row with whole labels; a row of two is one row; the pair stacks at 278 and 300 and is side by side at 301 and 377.

## Deviations from Plan

**1. [Rule 3 - Blocking] The existing test of AstrEventTimes (astr_widgets_test.dart, 377 wide) saw two rows in the default font.** It now calls `loadRealFonts` first; no expectation changed. Loading in the middle of the file keeps the faces for the rest of the file; the whole file passes. conditions_card_test.dart and celestial_detail_sheet_test.dart passed unchanged and needed nothing. atmospherics_sheet_test.dart was not touched.

**2. Commit granularity.** Tasks 1 and 2 touch the same website files (`app-ui.css`, `app-widgets.tsx`, `astr_widgets.dart`), so their website work is one commit (af4a55bc) and their app work one commit (21b2773a), instead of one per task. Task 3 is its own commit (fd815d9d). A small chore commit (47cfcf34) tidies two analyzer notes.

**3. Commits on `main`.** The executor's protected-branch assertion reports `main` as protected; the orchestrator pinned this run to `main` (branching_strategy none), as plans 19-37 to 19-39 did, so commits were made there.

**4. Captures.** Running the opt-in capture group also rewrote the git-ignored astr-19-24-* pictures; they are not tracked.

## Verification (real results)

- `cmp` of the two widget files: identical. `token_guard_test` and `token_mirror_test` pass (inside test/core/design).
- `flutter test --no-pub test/core/design test/features/dashboard` : 1661 passed, 63 skipped, 0 failed. Earlier run of `test/core/design test/features/dashboard/presentation test/features/catalog/presentation`: all passed except `input_recovery_provider_test` ("recovers by itself when the connection returns" / "leaving the foreground...") which failed in two parallel full runs and passes alone (19 of 19) and in the dashboard run; I judge it a timing flake in code this plan did not touch.
- The new Home tests fail against the previous component (8 of 8, an overflow of 57 px bottom and labels 60 high instead of 30) and pass now.
- `flutter analyze --no-fatal-infos lib/core/design`: no warnings or errors (5 pre-existing infos).
- Website: `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check` and `npm run check -- --http prod` all passed, run after each of the two website steps. Braces of app-ui.css balance (504/504). The owner's `next dev` seen by pgrep belongs to another repository (tapforce); the Astr `.next` was free.

## What was not done or not claimed

- **Native simulator look at Home (task 3 asks for it): not done.** The fakes that drive Home live in test files (they import flutter_test) and the real app would call the production Worker, which is forbidden; no temporary entry point was built. Home was looked at in the widget-rendered captures only: `.planning/ui-reviews/phase-19/astr-19-40-home-data-{narrow,narrow-200,phone-150}[-red].png` (data scene, git-ignored). The first two were opened: at 320 normal the cells are two by two with whole labels and VISIBILITY sits above MOON; at 320 and 200 percent the same forms hold with no reported overflow. The Red Mode and 390 / 150 percent pictures were written but not opened. The two pages were checked in Chrome on the built CSS, not as the live page.
- Owner's human check (150 percent on a phone) is open.
- Per-label MOONRISE/MOONSET at 320 and 200 percent in the two-per-row form: whole in the Home tests (no exclusion was needed).

## New finding for the owner (not redesigned)

- At 320 wide and 200 percent the conditions card's compact **Explore** button shows its label cut at the bottom (the button is a fixed 34 high) and "Cloud Cover 10%" wraps onto two lines. No layout error is reported (the label is clipped, not overflowing), so the new tests do not catch it. Widget: `AstrConditionsCard` header Explore (`AstrGlassButton(compact: true)`), seen in astr-19-40-home-data-narrow-200.png.

## Known Stubs

None.

## Threat Flags

None.

## Self-Check: PASSED

Created and present: test/helpers/real_fonts.dart, this summary. Commits af4a55bc, 21b2773a, 47cfcf34, fd815d9d are ancestors of HEAD.
