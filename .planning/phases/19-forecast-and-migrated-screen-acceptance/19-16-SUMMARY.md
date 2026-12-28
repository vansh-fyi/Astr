---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "16"
subsystem: home-events
tags: [dart, flutter, riverpod, events, home, deletion, website, docs]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: "eventsOfTodayStateProvider and EventNight (19-15), AstrEventList and AstrEventRow (19-06, 19-08), event visibility evaluation (19-14)"
provides:
  - "EventsOfToday: Home's Events of today widget over the shared AstrEventList"
  - "eventRowContent, eventGlyph, eventTimeLine: one EvaluatedEvent as the content of AstrEventRow"
  - "kCatalogueNotVisibleTag: the one Not visible tag, so event code types no label word"
  - "test/helpers/observer_fixture.dart: the shared Observer, dehradun and delhi fixture"
  - "the Tonight's highlights stack deleted, with website excerpts, mirrors and documents updated"
affects: [19-18 (glyph set and map control), 19-23 (Forecast reuses eventRowContent and the list)]

commits: 4
plan_head_before: 75a238e79e2fea5279b89b90a8964afb08d8ea25
plan_head_after: 8a6e45a1897779fade60ee754f14e22f341bdbe6

actuals:
  tokens: 15500   # chars/4 over the realized diff, new and changed lines only (deleted files not counted)
  tasks: 3
  commits: 4

tech-stack:
  added: []
  patterns:
    - "Row content mapping is pure (EvaluatedEvent + observer + now -> EventRowContent), so Forecast calls the same function"
    - "A shared word that two consumers need is exported as a constant from its owner (kCatalogueNotVisibleTag), never re-typed"

key-files:
  created:
    - lib/features/events/presentation/widgets/events_of_today.dart
    - lib/features/events/presentation/widgets/event_row_model.dart
    - test/features/events/presentation/events_of_today_test.dart
    - test/helpers/observer_fixture.dart
  modified:
    - lib/features/dashboard/presentation/home_screen.dart
    - lib/features/events/index.dart
    - lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart
    - test/features/dashboard/presentation/pages/home_screen_test.dart
    - test/features/astronomy/data/fixed_sky_observing_test.dart
    - test/features/astronomy/data/jpl_observing_ephemeris_test.dart
    - test/features/catalog/presentation/providers/object_input_state_test.dart
    - website/content/graphs.mdx
    - website/content/components/highlights.mdx
    - website/content/components/event-row.mdx
    - website/content/components/event-list.mdx
    - website/content/components/list-row.mdx
    - website/content/components/icon-tile.mdx
    - website/content/source/manifest.json
    - docs/runtime-contracts.md
    - docs/next-steps.md
    - docs/phase-10-reconciliation.md
  deleted:
    - lib/features/dashboard/domain/logic/highlights_logic.dart
    - lib/features/dashboard/presentation/providers/tonight_highlights_provider.dart
    - lib/features/dashboard/domain/entities/tonight_highlights.dart
    - lib/features/dashboard/presentation/widgets/highlights_feed.dart
    - test/features/dashboard/domain/logic/highlights_logic_test.dart
    - test/features/dashboard/presentation/providers/tonight_highlights_provider_test.dart
    - test/features/dashboard/presentation/widgets/highlights_feed_test.dart
    - website/content/source/lib/features/dashboard/domain/logic/highlights_logic.dart
    - website/content/source/lib/features/dashboard/presentation/providers/tonight_highlights_provider.dart
    - website/content/source/lib/features/dashboard/presentation/widgets/highlights_feed.dart

key-decisions:
  - "Informational time is the bare 24-hour time (OPEN-5), with no prefix word: OPEN-3 recorded that a rateable row shows no occurrence, and the event-row page and its tests use a bare time. D-14's reference text At 8:02 AM is not copied."
  - "A rateable event with no verdict (a frame with no night) is its name alone; a rateable event whose window never meets the night is Not visible from kCatalogueNotVisibleTag; every other rating is the tag projectCatalogueVisibility words."
  - "Event glyphs are the UI-SPEC section 1 candidates in one function (eventGlyph); the map control is not drawn. OPEN 4, 4b, 6 and OQ8 stay with plan 19-18."
  - "The Home tests keep eventsOfTodayStateProvider pending (like the air-quality override): without it the real JPL source loads the bundled kernel inside Home widget tests."

requirements-completed: []  # UX-02 and UX-03 stay open: Home is migrated and the stack is gone, but Forecast (UX-01/02) and the owner's glyph/map answers (19-18) are later plans

duration: about 2 h 30 min
completed: 2026-12-28
---

# Phase 19 Plan 16: Events of today on Home, and the highlights stack deleted Summary

**Home's Events of today is the selected night's keyed events in the shared list and row (informational rows give a 24-hour time in the observed zone, rateable rows give the Phase 18 tag, tone and window from the one projection), and Tonight's highlights is deleted in the same plan after a caller proof.**

## What was built

- **Task 1 (tracer), 5e2c12f0.** `EventsOfToday` reads `eventsOfTodayStateProvider` and `astrContextProvider`. Loading is the header with a spinner; a valid empty period is `No events tonight`; a source failure is the existing load-failure pill with Retry only when `EventNight.canRetry` (it calls `retryEventsOfNight` for the selected frame); an unsupported date is `Date not supported`; a no-night frame keeps informational rows under `The sky does not get dark enough tonight`. `eventRowContent` maps an event to glyph, name, time or visibility: the tag comes from `projectCatalogueVisibility`, the tone from `CatalogueVisibilityTag.tone`, a pending rating is `Checking visibility`, an unreadable one is the Objects `Guidance calculation unavailable` words, and the no-opportunity case uses the new `kCatalogueNotVisibleTag` (a constant extracted in `catalogue_visibility_provider.dart`, behaviour unchanged). Home replaces the feed in the same place with the same `AstrSpace.f34` gap.
- **Task 2, 59da1319.** Caller proof, fixture relocation, deletion (below).
- **Task 3, f402ffb1 (website) and 8a6e45a1 (docs).** Excerpts, manifest entries and mirrors removed; pages and documents updated; Home looked at.

### Caller proof (Task 2)

`rg -l "HighlightsFeed|TonightHighlights|tonightHighlights|HighlightsLogic" lib test` listed exactly the stack's own seven files and nothing else (home_screen.dart absent):

```
lib/features/dashboard/presentation/widgets/highlights_feed.dart
test/features/dashboard/presentation/widgets/highlights_feed_test.dart
lib/features/dashboard/domain/entities/tonight_highlights.dart
test/features/dashboard/presentation/providers/tonight_highlights_provider_test.dart
lib/features/dashboard/presentation/providers/tonight_highlights_provider.dart
test/features/dashboard/domain/logic/highlights_logic_test.dart
lib/features/dashboard/domain/logic/highlights_logic.dart
```

The path search (`highlights_logic|tonight_highlights|highlights_feed`) additionally showed the three suites that import the shared fixture (`fixed_sky_observing_test`, `jpl_observing_ephemeris_test`, `object_input_state_test`); they were re-pointed to `test/helpers/observer_fixture.dart` (Observer, dehradun, delhi, moved unchanged) before the provider test was deleted. After deletion the same searches return nothing. `celestial_detail_sheet.dart` stays and `sky_map_screen.dart` still imports it; `AstrHighlights`, `highlights.mdx` and React `AppHighlights` stay.

`flutter analyze lib test`: 1543 issues before the deletion and 1531 after, all pre-existing infos, 0 errors both times (`flutter analyze lib/features/dashboard` shows 45 infos, none in a file this plan touched).

## Verification (real results)

- Task 1: `flutter analyze` on the events, catalogue provider, home screen and their tests: No issues found. `flutter test --no-pub test/features/events test/features/dashboard/presentation/pages/home_screen_test.dart test/features/catalog`: all passed. `events_of_today_test.dart` has 17 cases (real providers: informational row, rateable tag and tone, Not visible, empty, recoverable failure and Retry asking the source again, new place and new date loading in the same frame; scripted state: observed-zone time, loading, empty, both failures, unsupported, no-night, the forty-row text-scale-2.0 320-wide test; content mapping).
- Mutation checks (each reverted): dropping the tone made the rateable and Not visible tests fail; dropping the loading guard made the new-place and loading tests fail.
- Task 2: `flutter test --no-pub test/features/dashboard test/features/astronomy test/features/catalog/presentation/providers/object_input_state_test.dart test/features/sky_map`: 1167 passed.
- Task 3: `rg` for the snake-case names under website content, scripts and src: none. `node website/scripts/sync-source.mjs` and `--check`: ok, 147 copies. `npx tsc --noEmit` ok, `npm run lint` clean, `npm run build` exit 0, `npm run build:turbo` exit 0 (the one existing Turbopack tracing warning), `npm run check` exit 0, `npm run check -- --http prod` exit 0 (pages 200, console clean, server log clean).
- Whole repository `flutter test --no-pub`: 4278 passed, 30 skipped, 0 failed in three of four runs. One run reported 2 failures that I could not capture (the failing names were not logged) and could not reproduce in three later full runs; I do not know which tests they were.
- Looked at the running app: see below.

## Acceptance greps

- `const EventsOfToday()` appears once in home_screen.dart; no highlights import. PASS.
- No `Color(0x`, `Colors.`, `fontSize:` or `fontWeight:` under `lib/features/events/presentation/widgets`. PASS.
- The forty-row large-text test and the observed-zone time test exist and pass. PASS.
- The label-word search under `lib/features/events` finds only two prose comments in `events_provider.dart` (written in plan 19-15: `Too cloudy`, `Not visible`); there is no label word or tone literal in code. I left those comments alone; read literally, the criterion matches them.

## Looking at the running app (CLAUDE.md)

I did not run the full app on the simulator: it would call the production Astr Worker for the zone and the other services, which the orchestrator's rules forbid. I looked at the section instead through a temporary fixture-only entry point (a file outside `lib`, deleted before this commit and never committed) that draws the real `EventsOfToday` on the real `AstrScreen` and theme on the iPhone 17 Pro simulator (iOS 26.5, UDID AFE4A784-B300-4835-9042-C6F733A02EE2, chosen because two simulators share the name), with scripted events rated by the real scorer for a Dehradun observer. Screenshots (PNG files are gitignored in this folder, so they exist locally only):

- `/Users/hp/Desktop/Work/Repositories/Astr/.planning/ui-reviews/phase-19/astr-19-16-home-events-phone.png`
- `/Users/hp/Desktop/Work/Repositories/Astr/.planning/ui-reviews/phase-19/astr-19-16-home-events-phone-red.png`

What they show: round glyph marks, wrapping names, one line of time or tag plus window (`Excellent until 05:30 tomorrow`, `Fair`, `Too cloudy`, `Not visible`), the per-row `Clouds not included` note where the fixture had no cloud forecast, and nothing clipped at the phone width. Under Red Mode every tag still reads by its words. Not looked at: the full Home screen (hero, cards, then the section) in the running app, a narrow-width capture, and the loading, failure and no-night states on the device (these are covered by widget tests only). The spacing above the section is asserted by the Home spacing test, not by eye.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing critical] The Not visible tag had no importable source**
- **Found during:** Task 1
- **Issue:** An event whose allowed window never meets the night has no science to project, so its Not visible tag could only be typed in event code, which the plan forbids.
- **Fix:** `kCatalogueNotVisibleTag` is a public constant in `catalogue_visibility_provider.dart`; the existing projection now uses it too (same words, same tone).
- **Files modified:** `lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart` (not in the plan's file list), its website mirror under `website/content/source`.
- **Commit:** 5e2c12f0 (app), f402ffb1 (mirror)

**2. [Rule 3 - Blocking] Home tests would run the real kernel scan**
- **Found during:** Task 1. The first Home run loaded `BundledKernel`, because the real source was now reachable from Home. The three Home test setups override `eventsOfTodayStateProvider` to pending.
- **Commit:** 5e2c12f0

### Plan wording adjusted

- Small edits outside the listed files, all to keep documents matching the active path (D-08): `website/content/components.mdx`, `sky-states.mdx`, `sky-hero.mdx` (a stale clause about the highlights feed's en dash and a spacing row naming the feed) and a doc comment in `website/src/components/app/app-widgets.tsx`; the mirrors of `home_screen.dart` and `catalogue_visibility_provider.dart` were refreshed by the sync.
- The OPEN-3 and D-14 wording gives no prefix word, so the informational line is the bare time (see key decisions).
- Two dated measurement records, `docs/data/execution-baseline.json` and `docs/data/reliability-checkpoint.json`, still name the deleted feed test file; they are historical captures and were left as recorded, so the plan's broad `rg` over `docs` still lists them.
- The Retry for a failure that has no night value at all (an unexpected thrown error) uses `CurrentInput.retryable`, as `retryEventsOfNightIn` does.

## Known Stubs

None. The glyph set is a stated candidate set awaiting OPEN 4, not a stub.

## Threat Flags

None new. T-19-25 mitigated and tested (loading in the same frame for a new place and for a new date; old rows never drawn). T-19-26 mitigated (caller proof first, same search empty afterwards, suites and website build green). T-19-SC: nothing installed.

## Notes for later plans

- 19-18 decides the glyph set (OPEN 4), the conjunction map target (OPEN 4b), the toast wording (OPEN 6) and OQ8; the map control is one `onShowOnMap` argument in `EventsOfToday._rowOf`, and `eventGlyph` is the one place to change a glyph.
- 19-23 (Forecast) should call `eventRowContent(row, observer, now)` and the same `AstrEventList`; the date-column cells of the event-list page still say Not used by a screen yet and need updating then.
- The pre-existing comments in `events_provider.dart` that name `Too cloudy` and `Not visible` would trip a literal word search; reword them if that check is ever automated.
- Physical-device runs and a full-Home look in the running app remain for later (Phase 20 or the owner).

## Self-Check: PASSED

Created files present (`events_of_today.dart`, `event_row_model.dart`, `events_of_today_test.dart`, `observer_fixture.dart`); commits 5e2c12f0, 59da1319, f402ffb1 and 8a6e45a1 are ancestors of HEAD; the seven deleted app files and three deleted mirrors are absent.
