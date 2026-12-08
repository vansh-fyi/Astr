---
phase: 11-astronomy-contract-completion
plan: "04"
subsystem: ui
tags: [flutter, riverpod, nextjs, design-system, astronomy, conditions-card, retry, accessibility]

requires:
  - phase: 11-14
    provides: qualified observing boundary (dailyEvents typed outcomes), recoverable kernel retry (failed memoised attempt dropped), Earth-rotation range to 2027-02-27
  - phase: 11-03
    provides: typed DailyAstronomyEvents slots (crossings, absent, indeterminate, whole-day state)
provides:
  - Home Conditions card bound to typed Sun and Moon daily events (dayEventSlotsStateProvider), keyed by place, IANA zone, effective WGS84 height and source, and civil date
  - Four always-present time cells showing only a time or --:--, with one quiet info pill under them stating every missing event and confirmed answer
  - Local times Retry beside the pill for recoverable failures only (busy, single activation, quiet recovery)
  - AstrConditionsCard/AppConditionsCard onTimesRetry and timesRetryBusy; AppButton/AppBusyAction describedBy; AstrPill/AppPill info form; AstrTimeValue/AppTimeValue with spoken words
affects: [11-05, 11-06, atmospherics sheet, celestial detail sheet, verify-work 11]

actuals:
  tokens: 47869
  tasks: 2
  commits: 8
plan_head_before: c811b6c715792b8ff3f3958ab9f575263839fc9a
plan_head_after: c712d49fab68282b446af741f4b1c93a81b32257

tech-stack:
  added: []
  patterns:
    - "Same-key Retry: invalidate only the region's result provider; settledForKey keeps the settled value, and the result provider's isLoading is the busy state"
    - "Retry offered from typed outcome recoverability (AstronomyFailure.recoverable), never for deterministic outcomes"
    - "Pill plus action: a centred wrapping row (.app-times-note / Wrap) with the busy action described by the pill"

key-files:
  created: []
  modified:
    - lib/core/design/astr_widgets.dart
    - lib/features/dashboard/presentation/providers/home_facts_provider.dart
    - lib/features/dashboard/presentation/widgets/conditions_card.dart
    - test/features/dashboard/presentation/widgets/conditions_card_test.dart
    - test/core/design/astr_widgets_test.dart
    - website/content/flutter/astr_widgets.dart
    - website/content/components/conditions-card.mdx
    - website/content/components/pill.mdx
    - website/content/components/status.mdx
    - website/content/components/button.mdx
    - website/src/components/app/app-widgets.tsx
    - website/src/components/app/app-feedback.tsx
    - website/src/components/app/app-icons.tsx
    - website/src/components/app/app-ui.css
    - website/src/components/app/playground.tsx

key-decisions:
  - "Owner rule: a time cell shows only a time or --:--; every reason and confirmed answer goes in one quiet info pill under the cells; the card never swaps the cells for a status block"
  - "Owner rule: the times Retry sits beside the pill (wrapping under it at large text), never inside a cell; only recoverable failures get it"
  - "Retry reruns only dayEventSlotsResultProvider for the same key; the JPL boundary's dropped kernel attempt makes the rerun read the kernel again"
  - "Verified-height requirement kept as a tested edge case through the real Home route with an overridden non-ground site (production ground sites assume 0 m)"
  - "AppButton/AppBusyAction gained describedBy so the web Retry is described by the pill"

patterns-established:
  - "Times note composition: ConditionsCard.timesNote names missing cells in cell order, then each body's confirmed fact, joined with a middle dot in one pill"
  - "Retry eligibility helper on the screen widget (ConditionsCard.timesRetryable) derived from typed outcomes"

requirements-completed: [AST-01]

coverage:
  - id: D1
    description: "Certified rise stays beside an explicitly indeterminate set on the real Home route (production JPL adapter); a fully certified missing set reads as confirmed absence"
    requirement: AST-01
    verification:
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/conditions_card_test.dart#an independently certified rise stays beside an indeterminate set from the production adapter"
        status: pass
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/conditions_card_test.dart#a fully certified missing set reads as a confirmed absence for that date"
        status: pass
    human_judgment: false
  - id: D2
    description: "Unsupported date, verified height, whole-operation failure and mixed outcomes keep the four cells with one note; independent facts, weather and selected date stay"
    requirement: AST-01
    verification:
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/conditions_card_test.dart#an unsupported date keeps the date and every independent fact, with no Retry"
        status: pass
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/conditions_card_test.dart#a site without a verified height needs one on the real route, with no Retry"
        status: pass
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/conditions_card_test.dart#a whole failed operation keeps four --:-- cells with one note, and the cloud stays"
        status: pass
    human_judgment: false
  - id: D3
    description: "Recoverable failure: one Retry beside the pill, busy and single-activation, re-reads the kernel for the same key, recovers quietly; deterministic outcomes have no Retry"
    requirement: AST-01
    verification:
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/conditions_card_test.dart#a recoverable failure offers one Retry beside the pill that reloads the kernel and recovers quietly"
        status: pass
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/conditions_card_test.dart#one body with a recoverable failure keeps its sibling during Retry, and they reflow at 200% text"
        status: pass
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/conditions_card_test.dart#deterministic outcomes offer no Retry"
        status: pass
      - kind: unit
        ref: "test/core/design/astr_widgets_test.dart#a Retry sits beside the note, centred with it, and wraps under it at 200% text"
        status: pass
    human_judgment: false
  - id: D4
    description: "Superseded place, date and effective height: pending at once, late replies dropped"
    requirement: AST-01
    verification:
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/conditions_card_test.dart#a new effective height is a new key: pending at once, and the superseded reply is dropped"
        status: pass
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/conditions_card_test.dart#a new place replaces the times and facts in its first frame and rejects the late reply"
        status: pass
    human_judgment: false
  - id: D5
    description: "Website component page, live playground (recoverable failure with working Retry) and byte-identical Flutter mirror"
    verification:
      - kind: other
        ref: "cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod"
        status: pass
      - kind: unit
        ref: "test/core/design/token_mirror_test.dart (astr_widgets mirror)"
        status: pass
    human_judgment: true
    rationale: "Visual fit on device (app simulator), Red Mode, VoiceOver/TalkBack and the f13 pill-to-Retry gap are owner judgments; only website screenshots and widget tests were run"

duration: 5h 18m (plan wall time incl. two owner correction rounds; Task 2 continuation about 12 min)
completed: 2026-12-03
status: complete
---

# Phase 11 Plan 04: Typed event slots and local recovery on the Home Conditions card Summary

**Home's Conditions card now reads the typed Sun and Moon days: four cells that only ever show a time or --:--, one plain info pill under them for every missing event and confirmed answer, and a busy, single-shot Retry beside the pill only when a failure is recoverable.**

## Performance

- **Duration:** 5h 18m plan wall time (05:40Z ledger base to 10:58Z), including the owner's two correction rounds; Task 2 continuation 10:48Z to about 11:00Z
- **Started:** 2026-12-03T05:40:43Z (ledger base c811b6c)
- **Completed:** 2026-12-03T10:58:21Z
- **Tasks:** 2 of 2 (Task 1 tracer plus two owner correction rounds, Task 2)
- **Files modified:** 25 across the plan (Task 2: 14)

## Accomplishments

- Task 1 (tracer): `dayEventSlotsStateProvider` keyed by place, IANA zone, effective WGS84 height and source, and civil date; the production JPL adapter drives a certified sunrise beside an indeterminate sunset, and Tokyo 2026-07-24 drives a certified moonrise with a confirmed absent moonset.
- Owner rounds 1 and 2: cells show only a time or `--:--` (confirmed answers are heard through `AstrTimeValue.none(spoken)`); `ConditionsCard.timesNote` writes one info pill such as "Sunset unavailable today · The Moon doesn't set today"; the card never replaces its cells with a status block, including whole-card failure and unsupported dates.
- Task 2: `AstrConditionsCard`/`AppConditionsCard` take `onTimesRetry` and `timesRetryBusy`; the shared busy action sits beside the pill in a centred wrapping row (f13 gap) and wraps under it at large text. `ConditionsCard.timesRetryable` offers it only for a recoverable body failure. `ConditionsCard.retryTimes` reruns only `dayEventSlotsResultProvider` for the same key, and a press while it reloads does nothing.
- Real-route coverage: kernel-read failure through the production adapter (Retry, busy "In progress", second press ignored, quiet recovery, night provider not rerun). Also covered: one body's recoverable failure keeping its sibling during Retry at 200% text in a 320-wide surface, a verified height on the real route with an overridden non-ground site, deterministic outcomes with no Retry, and a superseded effective-height key whose late reply is dropped.
- Website: `.app-times-note`; `AppButton`/`AppBusyAction` `describedBy`; playground "Failed, recoverable" with a working Retry (busy, then an example reply after `TIME.f144`), "Failed, not recoverable" and a "Retry in progress" toggle. The conditions-card page (API, outcome table split by recoverability, tokens, DocNote, Timing), the Status page and the Button page are updated.

## Task Commits

1. **Task 1: Trace a daily event into the Home Conditions card** - `3ffea09` (feat, app), `1eb2731` (docs, website)
   - Owner round 1: `6251364` (fix, app), `9fbc332` (docs, website): `--:--` in missing cells with one info note below
   - Owner round 2: `0903ea3` (fix, app), `89cf652` (docs, website): four always-present cells, every answer in the one pill
2. **Task 2: Bounded disclosure and local recovery in Home** - `e11c130` (feat, app), `c712d49` (docs, website)

**Plan metadata:** not committed (commit_docs false; .planning stays uncommitted by owner rule)

## Files Created/Modified (Task 2)

- `website/src/components/app/app-ui.css`: `.app-times-note` replaces the pill-only alignment rule
- `website/src/components/app/app-widgets.tsx`: `AppConditionsCard` `onTimesRetry`/`timesRetryBusy`
- `website/src/components/app/app-feedback.tsx`, `app-icons.tsx`: `describedBy` on `AppBusyAction`/`AppButton`
- `website/src/components/app/playground.tsx`: live recoverable failure preview and code generation
- `website/content/components/conditions-card.mdx`, `status.mdx`, `button.mdx`: documentation
- `website/content/flutter/astr_widgets.dart` and its byte mirror `lib/core/design/astr_widgets.dart`: `AstrConditionsCard` Retry in a `Wrap`
- `lib/features/dashboard/presentation/widgets/conditions_card.dart`: `timesRetryable`, `retryTimes`, busy wiring
- `website/content/source/.../conditions_card.dart`: synced copy
- `test/features/dashboard/presentation/widgets/conditions_card_test.dart`: 5 new Home-route tests and a fake with gate and height
- `test/core/design/astr_widgets_test.dart`: 2 new shared-card Retry tests

## Decisions Made

- Retry eligibility comes from typed recoverability (`AstronomyFailure.recoverable`). The JPL boundary marks only kernel-read errors that are not `FormatException`/`UnsupportedError` as recoverable, so calculation failures, an unsupported date, a height requirement, indeterminate slots and escaped exceptions never show Retry (T-11-09).
- Busy state is the same-key reload of `dayEventSlotsResultProvider` (as in the visibility graph). No widget state is needed: the settled value, `--:--` cells and the note stay in place while it runs.
- Pill-to-Retry gap is f13 (the card gap) in both directions. The cloud bar's f21 rule applies to its inline text Retry, not this busy button. This is open to owner review.
- The web Retry is described by the pill through a new `describedBy` prop. Flutter has no describedby, so the pill is read just before the Retry in traversal order.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing critical] describedBy on AppButton/AppBusyAction**
- **Found during:** Task 2
- **Issue:** pill.mdx requires the Retry beside the pill to be described by it, but the shared button had no way to set aria-describedby.
- **Fix:** Added an optional `describedBy` prop, documented on the Button and Status pages.
- **Files modified:** website/src/components/app/app-icons.tsx, app-feedback.tsx, button.mdx, status.mdx
- **Verification:** headless Chrome showed `aria-describedby` equal to the pill id. tsc, lint, both builds and the check passed.
- **Committed in:** c712d49

**2. [Scope] Shared-component widget tests added to test/core/design/astr_widgets_test.dart**
- This file is not in the plan's file list. AGENTS.md requires a widget test for a changed shared widget, and the plan's verify command runs this file.

**Total deviations:** 1 auto-fixed (missing critical, accessibility), 1 scope note. **Impact:** no scope creep beyond the documented component contract.

## Verification (Task 2, actual results)

- `flutter test --no-pub test/features/dashboard/presentation/widgets/conditions_card_test.dart`: 33 passed
- `flutter test --no-pub test/core/design/astr_widgets_test.dart test/core/design/token_mirror_test.dart`: 87 passed (mirror included)
- `flutter analyze` on the 6 changed Dart files: no issues
- `git diff --check`: clean
- `node website/scripts/sync-source.mjs && --check`: 91 copies match
- Website gates: `npx tsc --noEmit` 0, `npm run lint` 0, `npm run build` (webpack) 0, `npm run build:turbo` 0, `npm run check` 0, `npm run check -- --http prod` 0 (local next start; all pages 200, Chrome console clean, server log clean)
- Full `flutter test`: 1572 passed, 12 skipped, 5 failed. All 5 failures come from the owner's own uncommitted edits made mid-session (2026-12-03 16:23 local) to `lib/core/design/astr_theme.dart` and `lib/core/design/astr_screen.dart`, which switch the ground from deep space 950 to space grey 950. These files are no longer byte mirrors of `website/content/flutter`. The failing tests are `astr_theme_test` (2), `astr_screen_test` (1), `token_mirror_test` (1: theme and screen mirror differ; `astr_widgets` matches) and `home_screen_test` "uses AstrScreen ground" (1). This plan did not touch or stage those files or `website/src/components/docs/docs.css`. The same mirror test passed earlier in this session, before the owner's edit.

## Screenshots reviewed

I captured these with headless Chrome over CDP against my own local `next start` on 127.0.0.1:3111 (since stopped; the owner's dev server on :3000 was left alone). Each was taken on the conditions-card Variants playground at 1440 and 520 wide:
- Failed, recoverable: four `--:--` cells; the pill "Rise and set times unavailable today" and Retry centred side by side under the cells at both widths. Retry is described by the pill.
- Retry busy: Retry dimmed and disabled in place, label kept, "In progress" live note present, pill unchanged.
- Recovered: the times 06:12, 18:47, 21:30 and 08:02 replace the note; no pill, no Retry, no success message.
- Failed, not recoverable, and Date not supported: pill only, no Retry.
- Not captured: app simulator, Red Mode, reduced motion, keyboard focus ring, screen reader, and the website at 200% text. 200% reflow is covered by Flutter widget tests only.

## Issues Encountered

- In the Flutter test font (wide glyphs), the long note fills the line so the Retry wraps under it. The Home-route test asserts "beside or under, never over". The shared-card test asserts "beside" with a short note and "under" at 200%.

## Known Stubs

None. The playground's recovered day is a documented example reply, not app data.

## Next Phase Readiness

- The Atmospherics and celestial detail sheets still read the `DayEvents` compatibility projection (see home_facts_provider.dart). Their own Phase 11 plans move them to `DayEventSlots`.
- Owner review: the f13 pill-to-Retry gap, and device or simulator evidence (Red Mode, VoiceOver/TalkBack) for `/gsd-verify-work 11`.
- The owner's in-progress ground colour change needs its website `content/flutter` counterpart before the mirror and theme tests pass again.

---
*Phase: 11-astronomy-contract-completion*
*Completed: 2026-12-03*

## Self-Check: PASSED
