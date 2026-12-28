---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "18"
subsystem: events-map-control
tags: [dart, flutter, go_router, events, sky-map, toast, website, docs]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: "EventsOfToday, eventRowContent, eventGlyph (19-16); AstrEventRow with onShowOnMap (19-06)"
provides:
  - "eventMapTarget, eventMapTargetOf, openMapTarget, openEventOnMap: the map control's target and action"
  - "eventRowWidget: the one function that turns EventRowContent into AstrEventRow, with the map control, for Home and Forecast"
  - "EventRowContent.mapTarget carried by eventRowContent"
affects: [19-23 (Forecast must draw rows through eventRowWidget), 19-19, 19-20 (new event types reuse the first-target rule)]

commits: 4
plan_head_before: b3e0d42c2db2b270c18394fbd93cb26eb445c0dd
plan_head_after: 1d54904e2f987358b57bdb49ca063c3b310988be

actuals:
  tokens: 9000   # chars/4 over the realized diff (new and changed lines)
  tasks: 3
  commits: 4

tech-stack:
  added: []
  patterns:
    - "Capability is read from the Sky Map's own skyMapHolds, never from a list of event types"
    - "Row content carries its map target, so every screen that draws rows gets the same control"

key-files:
  created:
    - lib/features/events/presentation/widgets/event_map_target.dart
    - test/features/events/presentation/event_map_target_test.dart
  modified:
    - lib/features/events/presentation/widgets/event_row_model.dart
    - lib/features/events/presentation/widgets/events_of_today.dart
    - lib/features/events/index.dart
    - test/features/events/presentation/events_of_today_test.dart
    - website/content/components/event-row.mdx
    - website/content/components/toast.mdx
    - docs/runtime-contracts.md
    - .planning/phases/19-forecast-and-migrated-screen-acceptance/19-OWNER-DECISIONS.md

key-decisions:
  - "Owner took the UI-SPEC defaults (OPEN-4, OPEN-4b, OPEN-6, OQ-8): glyphs unchanged from plan 19-16, a conjunction opens its first-named object, a meteor shower radiant has no control, the toast says Sky Map, the live-time limitation is accepted."
  - "The map target is the event's first target when it is a Solar System body; a fixed direction or no target gives no control. Equinoxes and solstices target the Sun, so they get a control (the event-row page's own example is Show on Sky Map, Equinox)."
  - "The toast message is the UI-SPEC proposed pattern with the object's catalogue type: `{Satellites|Planets|...} are not supported by Sky Map` (CelestialType.displayName)."
  - "The catalogue object for a body is built in event_map_target.dart (name and type are all skyMapHolds reads), not read from the async repository, so the control is synchronous."

requirements-completed: []  # UX-02 stays open: Forecast (19-23) and the remaining acceptance plans are later

duration: about 1 h 30 min
completed: 2026-12-28
---

# Phase 19 Plan 18: Map control and not-supported toast on event rows Summary

**Tapping an event row's map button opens the Sky Map at the event's first Solar System body through the existing `/sky-map?find=<name>` route when `skyMapHolds` says the Map holds it, says `Satellites are not supported by Sky Map` (and goes nowhere) when it does not, and draws no button for an event with no object or a meteor-shower radiant.**

## What was built

- **Task 1 (decision), 9f6ed4cd.** The owner's `defaults` answer was recorded as OPEN-4, OPEN-4b, OPEN-6 and OQ-8 in `19-OWNER-DECISIONS.md` (table format kept).
- **Task 2 (tracer), 86da2ddb.** `event_map_target.dart`: `eventMapTarget(event)` is the first target when it is a `BodyEventTarget`; `eventMapTargetOf(object)` refuses a name that is empty, untrimmed or over 80 characters; `openMapTarget(context, target)` pushes `/sky-map?find=<name>` (built with `Uri(queryParameters)`) when `skyMapHolds(target.object)` is true, else `showAstrToast`; `openEventOnMap(context, event)` composes them. `eventRowContent` now carries `mapTarget`, and `eventRowWidget(context, content)` passes `onShowOnMap` only for a row with a target; `EventsOfToday` draws its rows through it, so Forecast gets the identical control by calling the same function. `eventGlyph` is unchanged (the owner chose the candidates; its comment now says so). No per-event supported list exists, and Sky Map and the router are untouched.
- **Task 3 (website and contract), fb629b60 and 1d54904e.** `event-row.mdx` app-uses-today cells name the control, its behaviour, the radiant exception, the live-time limitation and the owner's glyph mapping (new row); `toast.mdx` names the not-supported message and the owner's Sky Map wording; `docs/runtime-contracts.md` (Events section) states the control and the OQ-8 limitation.

## Verification (real results)

- `flutter analyze lib/features/events test/features/events`: No issues found.
- `flutter test --no-pub test/features/events test/features/dashboard/presentation/pages/home_screen_test.dart`: 259 passed. `event_map_target_test.dart` has 13 cases: first-named object of a conjunction, Moon and Sun targets, objectless event, radiant gives none, every `CelestialBody` is held by `skyMapHolds`, the 80-character bound and the `Uri` encoding (a text cannot add a parameter), a real GoRouter tap on the control opens `/sky-map?find=Jupiter` with no toast, a satellite object shows the toast `Satellites are not supported by Sky Map` with no navigation, no control for an objectless event, the accessible name `Show on Sky Map, <event>`, and `openEventOnMap` for none and for a conjunction. `events_of_today_test.dart` gained one case (control present for a conjunction row, absent for an object-less informational row).
- Mutation check (reverted): inverting the `skyMapHolds` condition failed 3 of the map-target tests.
- Whole repository `flutter test --no-pub`: 4373 passed, 44 skipped, 0 failed (the known flaky `input_recovery_provider_test` did not fail in this run; no other flaky name seen).
- Website: `node website/scripts/sync-source.mjs --check` ok (147 copies), `npx tsc --noEmit` ok, `npm run lint` clean, `npm run build` exit 0, `npm run build:turbo` exit 0, `npm run check` exit 0 (39 ok lines), `npm run check -- --http prod` exit 0 (pages 200, console and server log clean).
- Acceptance greps: `skyMapHolds` is present in `event_map_target.dart`; `rg "Color\(0x|Colors\.|fontSize:|fontWeight:" lib/features/events/presentation/widgets` returns nothing.

## Looking at the running app (CLAUDE.md)

Not the full app: it would call the production Worker, which is forbidden. Instead a temporary entry point inside the repo (deleted, never committed) drew the real `eventRowWidget` rows, `eventGlyph`, `eventMapTarget` and `openMapTarget` on the real `AstrScreen`, theme and `RedModeOverlay`, on the iPhone 17 Pro simulator (iOS 26.5, UDID AFE4A784-B300-4835-9042-C6F733A02EE2) with made-up events, a stub `/sky-map` page and timers that fired the real actions. Screenshots (PNGs are gitignored, local only):

- `/Users/hp/Desktop/Work/Repositories/Astr/.planning/ui-reviews/phase-19/astr-19-18-event-map-phone.png` (plain: rows and glyphs)
- `/Users/hp/Desktop/Work/Repositories/Astr/.planning/ui-reviews/phase-19/astr-19-18-event-map-phone-red.png` (Red Mode with the not-supported toast showing)

What I saw: all eight type glyphs (moon, circlesRelation, meteor, sunMoon, moon2, planet, arrowsLeftRight, calendarStar) are legible at the tile's glyph size; the Perseids radiant row and the object-less June solstice row draw no button; every other row draws the map button; the conjunction's action opened the stub Sky Map with `find=Mars` (first-named); the satellite target showed `Satellites are not supported by Sky Map` and stayed on the list; under Red Mode the rows, tags, glyphs and the toast read by their words.

**Not looked at:** a physical finger tap (the actions were fired by timers, not touch; the tap path is covered by widget tests with a real router); the real Sky Map screen opening at the object (a stub page stood in, and Sky Map behaviour is unchanged); the plain-mode toast (captured under Red Mode only); the control inside the real Home screen with live data; a narrow-width capture. The fixture list had no screen padding (the fixture's, not the app's).

## Deviations from Plan

None to the plan's rules. Notes:

- Task 1 was already answered by the owner (`defaults`); no checkpoint was returned.
- The plan listed `openEventOnMap(BuildContext, CelestialEvent)` as the one action; I added `openMapTarget(BuildContext, EventMapTarget)` and `eventMapTargetOf(CelestialObject)` beside it so the not-supported toast path (which no event reaches while every event object is a body) is testable without a fake event, and so `EventRowContent` can carry a precomputed target for `eventRowWidget`.
- `lib/features/events/index.dart` exports the new symbols (it was in the plan's file list).

## Known Stubs

None. Both the toast path and the radiant exception are intentional and resolved by the owner's defaults; the toast is reachable by tests and by any future event type whose first target is not held by the Map.

## Threat Flags

None new. T-19-24 mitigated and tested (Uri-built query, 80-character bound, no new route parameter, encoded special characters). T-19-SC: nothing installed.

## Notes for later plans

- Forecast (19-23) must draw event rows with `eventRowWidget(context, eventRowContent(row, observer, now))`, not `AstrEventRow` directly, so the control and toast stay identical.
- 19-19 and 19-20 (new finders): the map target is `event.targets.first`; a lunar or solar eclipse that carries `BodyEventTarget(moon/sun)` gets a control automatically. A meteor shower carrying a `FixedEventTarget` gets none until the Map can hold a radiant.
- Sky Map opens at its live or previewed time for an Upcoming event (OQ-8); a time parameter would need a Sky Map route change.
- Moon phase rows now draw a map button (target Moon) and equinox/solstice rows one (target Sun), since the events carry those targets; if the owner prefers informational rows without one, change `eventMapTarget`'s rule, not the finders.

## Self-Check: PASSED

Created files present (`event_map_target.dart`, `event_map_target_test.dart`, this summary); commits 9f6ed4cd, 86da2ddb, fb629b60 and 1d54904e are ancestors of HEAD; the temporary fixture directory is gone and `git status` was clean before this summary.
