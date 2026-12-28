---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "23"
subsystem: forecast-upcoming-events
tags: [dart, riverpod, forecast, events, event-list, website, docs]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: upcomingEventsStateProvider and retryEventsOfNight (19-15), eventRowContent and eventRowWidget (19-16, 19-18), AstrEventList with the date column (19-08), the night-keyed Forecast rows (19-19)
provides:
  - "UpcomingEventsSection: the events of the seven nights after Home's selected night, as dated groups, on the Forecast screen"
affects: [19-26, 19-29]

commits: 4
plan_head_before: 2da9de50951518ef382a4cc34c11d229ed84ea57
plan_head_after: 20fe7b9eeaa6cd4fb79418bcdd1221fbbb9e914f

actuals:
  tokens: 26000   # chars/4 over the realized diff (lib, test, website prose, docs; generated mirror excluded)
  tasks: 2
  commits: 4      # measured before this SUMMARY's own commit

key-files:
  created:
    - lib/features/forecast/presentation/widgets/upcoming_events_section.dart
    - test/features/forecast/presentation/upcoming_events_section_test.dart
  modified:
    - lib/features/forecast/presentation/forecast_screen.dart
    - test/features/forecast/presentation/forecast_screen_test.dart
    - test/features/forecast/presentation/forecast_night_rows_test.dart
    - docs/runtime-contracts.md
    - docs/astr_sky_synthesis.md
    - docs/next-steps.md
    - website/content/components/event-list.mdx
    - website/content/components/forecast-day-row.mdx
    - website/content/source/lib/features/forecast/presentation/forecast_screen.dart

key-decisions:
  - "Any pending date shows the whole section loading (header and spinner, no rows); the dates are drawn only when all seven are settled. A new place or date is therefore loading in the same frame, and a Retry that is pending never leaves a half list."
  - "A computed date with no event draws no group; only when all seven are like that is it the one caption No events in these seven nights. A date with no darkness is always drawn (its pill), so an all-empty period with a no-night date shows groups, not the empty caption."
  - "A failed date is its own dated group: the existing failure pill as the group's note and, only when that date can recover, the existing AstrBusyAction replay tile in the group's rows slot (accessible name Retry, <full date>). No design-system file was changed."

requirements-completed: []  # UX-01 stays open: screen acceptance at 320 and the full state matrix is plan 19-26

completed: 2026-12-28
---

# Phase 19 Plan 23: Upcoming events on Forecast Summary

**Forecast now lists the events of the seven nights after the selected one as dated groups under the day rows, every row built by Home's own `eventRowContent` and `eventRowWidget`, with an empty period, a per-date failure, an unsupported date and a no-night date kept distinct.**

## What was built

- **Task 1 (tracer), `62ad70f0`, `6bba77bb`.** `UpcomingEventsSection` (a `ConsumerWidget` over `upcomingEventsStateProvider`, `astrContextProvider` and the observer clock) draws `AstrEventList(title: 'Upcoming events')` with one `AstrEventGroup` per date in date order (weekday, day, month from the frame's civil date; the group labelled with the full date). Rows go through `eventRowWidget(context, eventRowContent(...))`, so glyph, words, map control and toast are Home's. Forecast draws it after the seven day rows with an `AstrSpace.f21` gap (OPEN-1, days first). Tests: seven dates across the 2026-10-25 daylight-saving change in order with the date column once per date (and the times 23:00 before, 22:00 after), the four states, per-date Retry asking only that date again, a place change and a date change loading in the same frame, a date past the weather keeping its event with `Clouds not included`, the same event on Home and on Forecast, 320 wide at text scale 2.0 with 21 rows, and the beside and stacked date forms.
- **Task 2 (`1eedf812`, `20fe7b9e`).** The event-list page's date-column cells now name Forecast, Upcoming events (the six `Not used by a screen yet` cells), the Home-only cells also name Forecast, one paragraph says how a failed, unsupported or empty date reads on Forecast; the forecast-day-row page says the rows sit above Upcoming events; `runtime-contracts.md` has the Upcoming events bullet, `astr_sky_synthesis.md` and `next-steps.md` say built, with 19-26 accepting it.

## Verification (real results)

- `flutter analyze lib/features/forecast lib/features/events` and with `test/features/forecast`: no issues.
- `flutter test --no-pub test/features/forecast test/features/events`: 451 passed, 0 failed (13 new cases in `upcoming_events_section_test.dart`, one new and one changed case in the Forecast screen tests).
- Full `flutter test --no-pub`: 4538 passed, 93 skipped, 0 failed. No flaky failure seen, including `input_recovery_provider_test`.
- Acceptance greps: `eventRowContent` present in the section, which draws no row of its own; no `Color(0x|Colors.|fontSize:|fontWeight:` in `lib/features/forecast`.
- Website: `node scripts/sync-source.mjs` and `--check` (145 copies match), `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check` (exit 0) and `npm run check -- --http prod` (served locally, not the production site; exit 0). The manifest needed no change (the new widget is not quoted by a page).

## Looked at in the running app

Drawn from fixtures on the iPhone 17 Pro simulator (UDID AFE4A784-B300-4835-9042-C6F733A02EE2, 402 points wide) through a temporary entry point in `lib/` (deleted, never committed, `git status` clean). The fixtures scripted the night states and `upcomingEventsStateProvider` (no real ephemeris, event source or weather ran, and no production service was called). Screenshots (gitignored, local) under `.planning/ui-reviews/phase-19/`: `astr-19-23-forecast-phone.png` (day rows including the four rows beyond coverage and the head of Upcoming events), `astr-19-23-forecast-phone-events.png` (the rest of Upcoming events), and the same two with Red Mode: `astr-19-23-forecast-phone-red.png`, `astr-19-23-forecast-phone-events-red.png`.

Seen at the phone width, Red Mode off and on: the seven day rows with `--:--` and one pill beyond coverage; Upcoming events after them with the date column once per date (Wed 11, Thu 12, Sat 14, Sun 15, Mon 16, Tue 17); an informational row (time only), a rateable row with Not visible and the map control, a rateable row Checking visibility, Date not supported alone, the failure pill with the small Retry tile under it, the no-night pill above an informational row, and a three-line name that wraps in full. The 13 November group is correctly absent (a computed empty date). Under Red Mode every state reads by its words.

**Not looked at:** the 320 width and large text on the simulator (widget-tested only; plan 19-26 owns the narrow acceptance), a finger tap on Retry or the map control, a rated row (`Good`, `Excellent`, a window, `Clouds not included`; the fixtures could only give Not visible, Checking visibility and informational rows, so rated rows are tested with the real chain but were not seen on the simulator), the real chain with real events and weather, the +10 night with real weather, Home after a tap, any physical device.

## F1 (19-24): the +10 night and the range edge

Weather windows were not changed. Upcoming events computes by astronomy, not weather, so a date past or partly past Forecast's weather keeps its events. In `upcoming_events_section_test.dart` (the rig's weather covers 9 to 14 October; the selected night is 11 October, so the upcoming dates 16 and 17 October have none) a rateable conjunction on the 16th lists with the existing per-row note `Clouds not included` and the name, never an empty list. The Upcoming window is the seven nights after the selected night, so selecting a night near +10 puts dates beyond +10 into the section; they are listed exactly the same way and nothing is cut at the range edge.

## Deviations from Plan

**1. [Rule 3 - Blocking] `forecast_night_rows_test.dart` edited (not in the plan's file list).** Two existing tests counted every `AstrSpinner` on the screen; the new section's own loading spinner added one. They now count the spinners inside `AstrForecastDayRow`; the new-place test also asserts the Upcoming events section is loading, with no row. Commit `62ad70f0`.

**2. [Judgement] `forecast_screen_test.dart` overrides `upcomingEventsStateProvider` with one scripted date** so those screen tests stay hermetic; the section itself is tested in its own file.

**3. [Judgement] The failed date's Retry sits under its pill, not beside it.** `AstrEventGroup` has a note pill and a rows slot but no retry slot, and the plan lists no design-system change, so the existing `AstrBusyAction` is placed in the group's rows slot. If the owner wants it beside the pill as in the list-level failure state, `AstrEventGroup` needs an `onRetry` (website first).

**4. [Judgement] The retry tile's accessible name is `Retry, <full date>` (an accessible name only, like the map control's `Show on Sky Map, <name>`), so seven Retry tiles are told apart.

**Total deviations:** 1 Rule 3 (blocking), 3 judgements. **Impact:** none on scope; one extra test file touched.

## Findings for the owner and later plans

- **Day-offset words on Forecast rows.** The window words of a rateable row come from the shared Objects projection, which counts days from the observer's selected night: the same event on the night after the selected one reads `from 23:00 tomorrow`, and three nights later `in 3 days`, next to a date column that already names the date (a value in two places). Not changed here (it is the shared projection); the test documents it. Plan 19-26 should decide.
- **Retry keeps its pill until the answer.** A same-key reload is quiet (`settledForKey`), so after Retry is pressed the failure pill and the Retry tile stay until the source answers, on Forecast and on Home alike; the `AstrBusyAction` doc promises it disappears at once. Pre-existing, not changed.
- **Any pending date blanks the section.** A Retry (or a new date) therefore shows the list loading until all seven settle; the six unchanged dates are not shown meanwhile. Chosen over a partly drawn list.
- **Meteor showers are not shipped (`kMeteorShowersShipped` false)**, so none appear.

## Authentication gates

None.

## Known Stubs

None. The temporary preview entry point and its fixtures were deleted.

## Self-Check: PASSED
