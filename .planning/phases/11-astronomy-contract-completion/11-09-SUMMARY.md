---
phase: 11-astronomy-contract-completion
plan: "09"
subsystem: ui
tags: [flutter, riverpod, nextjs, design-system, astronomy, moon-card, celestial-sheet, accessibility, motion]

requires:
  - phase: 11-04
    provides: dayEventSlotsStateProvider, ConditionsCard.eventCells/timesNote/timesRetryable/retryTimes, the time-cell and info-pill owner rules
  - phase: 11-14
    provides: qualified JPL boundary, Earth-rotation range to 2027-02-27, recoverable kernel retry
provides:
  - Shared AstrEventTimes / AppEventTimes (the four cells, the note and the Retry), used by the conditions card and the celestial detail sheet
  - Celestial detail sheet RISE AND SET bound to the typed daily events, not to the object graph's markers
  - Moon card loading (spinner, pulsing decorative waning crescent, "Loading…") and unavailable (dimmed new moon, --%, short pill with spoken full meaning, Retry on the moon for a recoverable failure)
  - AstrPill / AppPill spoken (words drawn, full meaning heard)
  - moonPhaseResultProvider keeps the typed engine failure and marks an unsupported date as missing coverage
affects: [11-05, 11-10, 11-13, verify-work 11]

actuals:
  tokens: 30225
  tasks: 2
  commits: 10
plan_head_before: ca59ffd4449c6705c83b51d85005d9f4f7c8000a
plan_head_after: c8f563b996dec50b7772b11fa8c6a750e19551cb

tech-stack:
  added: []
  patterns:
    - "A screen that lists the day's rise and set times uses AstrEventTimes with the conditions card's helpers, so the two never disagree"
    - "A stand-in artwork in a value slot (loading crescent, dimmed new moon) is decorative and sits exactly where the real value does"
    - "Short visible pill words with a spoken full meaning (AstrPill.spoken, .app-sr-only)"
    - "Loading pulse: two Mag steps, f144 each way on orbit in-out, still at the middle step under reduced motion"

key-files:
  created: []
  modified:
    - website/content/flutter/astr_widgets.dart
    - lib/core/design/astr_widgets.dart
    - lib/features/dashboard/presentation/widgets/moon_mini_card.dart
    - lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart
    - lib/features/dashboard/presentation/providers/home_facts_provider.dart
    - test/core/design/astr_widgets_test.dart
    - test/features/dashboard/presentation/widgets/celestial_detail_sheet_test.dart
    - test/features/dashboard/presentation/widgets/moon_mini_card_test.dart
    - website/src/components/app/app-widgets.tsx
    - website/src/components/app/app-foundations.tsx
    - website/src/components/app/app-ui.css
    - website/src/components/app/playground.tsx
    - website/content/components/moon-card.mdx
    - website/content/components/conditions-card.mdx
    - website/content/components/pill.mdx

key-decisions:
  - "The celestial sheet's RISE AND SET reads dayEventSlotsStateProvider through the conditions card's helpers in the shared AstrEventTimes; it no longer reads the visibility graph's markers"
  - "The Moon card has no event rows; its local cause is the geocentric phase's own typed failure. The phase never needs height and never waits for the place's Moon day"
  - "Owner round 1: loading pulses the waning crescent Mag 3 to Mag 1, f144 each way on orbit in-out (Mag 2 under reduced motion); unavailable dims the new moon to Mag 2, the system's disabled rule, not the owner's first guess of 20%"
  - "The in-card Retry stays, on the dimmed moon: Home pull-to-refresh reruns the phase only for a re-acquired current or last-known place, never a chosen one (owner approved keeping it)"
  - "Owner approval round: Loading… on the phase name's line in the name's style, single ellipsis character as in Search…, hidden from semantics so the spinner announces loading once"

patterns-established:
  - "AstrEventTimes: cells, note and Retry as one shared part; parents place it"
  - "AstrMoonPulse: an opacity loop built only from AstrTime, AstrCurves and Mag"

requirements-completed: [AST-01]

coverage:
  - id: D1
    description: "Celestial sheet RISE AND SET from the typed day: certified times in the place's zone, pending loading cells, a certified moonrise beside an indeterminate moonset, and the production adapter's Tokyo moonrise with a confirmed absent moonset"
    requirement: AST-01
    verification:
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/celestial_detail_sheet_test.dart#rise and set from the typed day"
        status: pass
    human_judgment: false
  - id: D2
    description: "Sheet local causes and current input: unsupported Moon day beside the certified Sun, date past the qualified range, verified-height requirement, whole failed day, recoverable failure through one busy Retry, new date and new place cleared at once with late replies dropped"
    requirement: AST-01
    verification:
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/celestial_detail_sheet_test.dart#local causes, Retry and current input"
        status: pass
    human_judgment: false
  - id: D3
    description: "Moon card phase independence and its own cause on Home's real providers and the production engine: phase kept beside unsupported, height-limited and failed Moon days; 15 March 2027 phase supported while events are not; date past verified time data Not supported with no Retry; kernel-read failure recovered by Retry"
    requirement: AST-01
    verification:
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/moon_mini_card_test.dart#the phase beside the typed Moon day"
        status: pass
    human_judgment: false
  - id: D4
    description: "Shared components: AstrEventTimes, AstrMoonCard loading pulse values and loop, reduced motion, slot alignment with the data state, Loading… on the name line with one announcement, dimmed new moon at Mag 2, pill words and spoken text, Retry on the moon; mirror byte-identical"
    verification:
      - kind: unit
        ref: "test/core/design/astr_widgets_test.dart#AstrEventTimes and AstrMoonCard loading and unavailable"
        status: pass
      - kind: unit
        ref: "test/core/design/token_mirror_test.dart"
        status: pass
    human_judgment: false
  - id: D5
    description: "Website pages, playground and visual fit"
    verification:
      - kind: other
        ref: "cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod"
        status: pass
    human_judgment: true
    rationale: "The owner approved the website design. App simulator, Red Mode, device screen reader and 200% text in the fixed 144 by 165 card were not captured."

duration: 48 min of execution (11:42Z to 12:31Z), plus two owner review rounds
completed: 2026-12-03
status: complete
---

# Phase 11 Plan 09: Moon card and celestial detail sheet typed events Summary

**The celestial sheet's rise and set times now come from the typed daily events through a shared AstrEventTimes, so a certified moonrise stays beside an absent or indeterminate moonset with one plain note. The Moon card keeps its geocentric phase apart from the place's Moon day. While loading it pulses a decorative crescent with "Loading…"; when the phase is missing it dims the new moon and says "Not available" or "Not supported" in one pill.**

## Performance

- **Duration:** 48 min of execution (2026-12-03T11:42:39Z to 12:31:05Z), plus two owner review rounds at the tracer checkpoint
- **Started:** 2026-12-03T11:42:39Z (ledger base ca59ffd)
- **Completed:** 2026-12-03T12:31:05Z
- **Tasks:** 2 of 2 (Task 1 tracer with owner round 1 and the approval change; Task 2)
- **Files modified:** 18 across the plan

## Accomplishments

- **Celestial sheet.** RISE AND SET now reads `dayEventSlotsStateProvider` through `ConditionsCard.eventCells`, `timesNote`, `timesRetryable` and `retryTimes`, inside the new shared `AstrEventTimes`.
  - It uses the same key, words and Retry as Home's conditions card.
  - The times no longer wait for, or follow, the object's graph.
- **Shared component.** `AstrEventTimes` / `AppEventTimes` was extracted from the conditions card, which looks the same after the change (screenshot checked). The CSS role is `.app-event-times`.
- **Moon card.**
  - **Loading:** the spinner stays. The waning crescent sits in the moon's slot, decorative, and its opacity pulses:
    - range `--mag-3`/`Mag.m3` (25.12%) to `--mag-1`/`Mag.m1` (63.1%);
    - `--time-f144`/`AstrTime.f144` each way, alternating, on `--ease-orbit-in-out`/`AstrCurves.orbitInOut`;
    - still at `--mag-2`/`Mag.m2` under reduced motion.

    "Loading…" sits on the phase name's line in the name's style (`.app-label-md`/`AstrText.labelMd`). It is hidden from assistive technology so the spinner announces loading once.
  - **Unavailable:** `--%` stays. The new moon is drawn at `--mag-2`/`Mag.m2`, the design system's disabled rule ("Disabled is the magnitude-two opacity", used by `.app-button[disabled]`, tiles, toggles, fields, list rows and `AstrPressable`).

    The pill sits on the name's line with short words that a screen reader hears in full:
    - "Not available" is heard as "Moon phase not available";
    - "Not supported" is heard as "Moon phase not supported for this date".

    A recoverable failure has a Retry centred on the dimmed moon.
- **Pill.** `AstrPill.spoken` / `AppPill.spoken` added and documented. On the web it uses `.app-sr-only`, which shares a rule with `.app-busy-note`.
- **Provider.** `moonPhaseResultProvider` keeps the typed `AstroDateUnsupportedFailure` and marks it `Availability.missingCoverage`.
- **Playground and docs.**
  - The playground shows Data, Loading, Date not supported, Failed recoverable (Retry works) and Failed not recoverable, with a Retry-in-progress toggle.
  - The Moon card, Conditions card and Pill pages are updated: API, tokens, timing, the cited tokens, and the recovery-path analysis.

## Task Commits

1. **Task 1: Trace a qualified Moon event into its card and celestial sheet (tracer)**
   - `46a0020` (feat, app) and `4ddc71e` (docs, website)
   - Owner round 1: `ea89aa9` (fix, app) and `4f54daf` (docs, website). Loading pulse, dimmed new moon, short pill with spoken meaning.
   - Owner approval change: `d560b8b` (fix, app) and `5fe8921` (docs, website). "Loading…" on the name's line.
2. **Task 2: Prove that Moon details retain valid facts through coverage and selection changes**
   - `c8f563b` (test, app)

The measured count from the ledger is 10 commits (`git rev-list --count ca59ffd..HEAD`). 7 of them are this plan's. 3 are the owner's own, made during the session: `35fedfc` store badges, `47056b1` and `a7653eb` ground colour and docs shell check.

**Plan metadata:** not committed. `commit_docs` is false and `.planning` stays uncommitted by owner rule.

## Files Created/Modified

- `website/content/flutter/astr_widgets.dart`, mirrored byte for byte to `lib/core/design/astr_widgets.dart`: `AstrEventTimes`, `AstrMoonCard` (loading, unavailable, Retry), `AstrMoonPulse`, `AstrPill.spoken`
- `website/src/components/app/app-widgets.tsx`: `AppEventTimes` and `AppMoonCard`
- `website/src/components/app/app-foundations.tsx`: `AppPill` `spoken`
- `website/src/components/app/app-ui.css`: these roles:
  - `.app-event-times`
  - `.app-moon-body > *`
  - `.app-moon-img.is-dim`
  - `.app-moon-img.is-pulse` and `@keyframes app-moon-pulse`
  - `.app-moon-name.is-note`
  - `.app-sr-only`
- `website/src/components/app/playground.tsx`: Moon card states, code for both tabs, and a working Retry
- `website/content/components/moon-card.mdx`, `conditions-card.mdx` and `pill.mdx`: documentation
- `lib/features/dashboard/presentation/widgets/moon_mini_card.dart`: `ConsumerWidget`, plus `phaseNote` (words and spoken text), `phaseRetryable` and `retryPhase`
- `lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart`: typed RISE AND SET through `AstrEventTimes`
- `lib/features/dashboard/presentation/providers/home_facts_provider.dart`: moon phase availability, and the `DayEvents` comment
- Tests:
  - `test/core/design/astr_widgets_test.dart`: 9 Moon card and event times tests
  - `celestial_detail_sheet_test.dart`: 16 tests
  - `moon_mini_card_test.dart`: 13 tests
- `website/content/source/...`: three synced copies

## Decisions Made

- **Scope of the Moon card.** The Moon card has no event rows. The plan's "Moon event rows" are the celestial sheet's MOONRISE and MOONSET cells, which are already on the conditions card.
  - The card's local cause is its own typed phase failure.
  - The phase is geocentric, so it never shows a height requirement.
- **Tokens, cited from the Time and Opacity ladder pages.**
  - Pulse: f144 is the ambient step, and orbit in-out is the curve for a change between two resting states.
  - Reduced motion: the middle step in magnitudes, Mag 2.
  - Dimmed new moon: Mag 2, the documented disabled rule.
- **Retry kept on the dimmed moon.** There is no other recovery path for a place chosen by hand, and the owner approved keeping it.
- **Ellipsis.** "Loading…" uses the single ellipsis character, matching "Search…" on the site.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2: missing critical] AstrPill/AppPill `spoken`**
- **Found during:** owner round 1
- **Issue:** The owner asked for short pill words that a screen reader still hears in full. The shared pill had no way to do that.
- **Fix:** Added an optional `spoken` prop to both pills. On the web it renders an `.app-sr-only` span with the words `aria-hidden`; in Flutter it is the text's `semanticsLabel`. Documented on the Pill page.
- **Files modified:** app-foundations.tsx, app-ui.css, astr_widgets.dart, pill.mdx
- **Commits:** ea89aa9, 4f54daf

**2. [Scope] Files outside the plan's list**
- `conditions-card.mdx` and `pill.mdx` document the shared components that changed.
- `test/core/design/astr_widgets_test.dart` holds the widget tests that AGENTS.md requires for changed shared widgets.

**3. [Scope] Lint fix in a touched file**
- The TIMEZONE readout in `celestial_detail_sheet.dart` now uses an `if` element (`prefer_if_elements_to_conditional_expressions`).

**Total deviations:** 1 auto-fixed (accessibility) and 2 scope notes. **Impact:** no scope creep beyond the documented component contract.

## Verification (final, actual results)

- **Scoped tests:**
  - `moon_mini_card_test`: 13 passed.
  - `celestial_detail_sheet_test` plus `conditions_card_test`: 49 passed.
  - `astr_widgets_test` plus `moon_mini_card_test` plus `token_mirror_test`: 104 passed. This was the round run, with the then-current Moon tests.
- **Scoped `flutter analyze`:** no issues in lib and design files. One info remains in `celestial_detail_sheet_test.dart`: `StateNotifierProviderRef` is deprecated. That override was already there before this plan.
- **Other checks:** `git diff --check` is clean. `node website/scripts/sync-source.mjs` plus `--check` reports 91 copies matching.
- **Website gates, in order, final run:** `npx tsc --noEmit` 0, `npm run lint` 0, `npm run build` 0, `npm run build:turbo` 0, `npm run check` 0, `npm run check -- --http prod` 0 (all pages 200, Chrome console clean, server log clean).
  - Earlier in the session `npm run check` failed only on rules about the owner's new docs shell. The owner's commit `a7653eb` resolved that; it was not caused by this plan.
- **Full `flutter test`:** 1600 passed, 12 skipped, 0 failed.
- **Servers:** the check's `:3107` server and my `:3111` server were stopped. The owner's `:3000` was left alone.

## Screenshots reviewed

All taken with headless Chrome over CDP against my own `next start` on 127.0.0.1:3111.

- **Moon card preview at 1440 and 520:** the eight phases, loading, Not supported and Not available. The stand-in moons line up with the phase moons, and "Loading…" and the pills sit on the name line.
- **Loading at 1440 and 520:** "Loading…" in the name style with `aria-hidden="true"`. Measured pulse opacities were 0.25, 0.48, 0.54 and 0.62 at different moments.
- **Reduced motion:** opacity 0.3981, animation none.
- **Failed recoverable:** the Retry on the dimmed moon, with `aria-describedby` set to the pill id, spoken text "Moon phase not available", and image alt empty.
- **Retry busy:** dimmed, pill unchanged.
- **Recovered:** the moon and 85% return.
- **Date not supported at 520.**
- **Not captured:** app simulator, Red Mode, device screen reader, and the website at 200% text.

## Issues Encountered

- **Name line height.** The pill (26 px) is taller than the name line (23.2 px). To keep the dimmed moon in the moon's slot, the pill is positioned on that line: a `Stack` sized by a `labelMd` line in Flutter, and an absolutely centred pill in `.app-moon-name.is-note` on the web.
- **MDX nesting.** A first webpack build failed because a `DocNote` held block paragraphs on its opening line. Fixed by putting the content on its own lines.

## Known Stubs

None. The playground's recovered phase is a documented example reply.

## Next Phase Readiness

- **Celestial sheet readouts.** TRANSIT and SET still read the untyped object events and say "Times unavailable". Plan 11-05 owns the typing of `rise_set_provider`.
- **Atmospherics sheet.** It still reads the `DayEvents` projection; plan 11-10 moves it.
- **Owner open question.** The fixed 144 by 165 mini card cannot grow at large text.

---
*Phase: 11-astronomy-contract-completion*
*Completed: 2026-12-03*

## Self-Check: PASSED

- All 15 key files exist on disk.
- All 7 plan commits are on `HEAD`: 46a0020, 4ddc71e, ea89aa9, 4f54daf, d560b8b, 5fe8921, c8f563b.
- The ledger count is 10, which includes the 3 owner commits.
