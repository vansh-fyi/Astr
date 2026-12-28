---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "15"
subsystem: events-state
tags: [dart, riverpod, events, staleness, night-keyed, docs]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: JplEventSource and defaultEventFinders (19-07, 19-11), eventVisibilityFamily and its four-at-a-time gate (19-14), night-keyed night and sky families (19-10), frame ownership and upcomingFrameDates (19-04)
provides:
  - "celestialEventSourceProvider: the one construction of JplEventSource in lib"
  - "EventNight (computed, dateUnsupported, sourceFailure, noNight flag), EvaluatedEvent, UpcomingDate, UpcomingEvents"
  - "eventsOfNightInputKeyFamily, eventSourceOutcomeFamily, eventsOfNightFamily, eventsOfNightStateFamily"
  - "eventsOfTodayStateProvider (the selected member) and upcomingEventsStateProvider (seven dates)"
  - "retryEventsOfNight and retryEventsOfNightIn (recoverable source failure only)"
  - "docs/runtime-contracts.md, Events section"
affects: [19-16 (Home events of today), 19-23 (Forecast upcoming events), later event finder plans (register in defaultEventFinders)]

commits: 2
plan_head_before: 89a76bf66a7c5415bb70109c01f7d04dc583f033
plan_head_after: 6c136d106d376c3c706a515245141833fd669bcd

actuals:
  tokens: 18500   # chars/4 over the realized diff (lib, tests, docs)
  tasks: 2
  commits: 2

tech-stack:
  added: []
  patterns:
    - "A night-keyed FutureProvider.family plus a settledForKey wrapper, as the sky verdict and night providers"
    - "The source scan is its own keyed provider, so a rating change re-reads ratings and never scans again"

key-files:
  created:
    - lib/features/events/domain/entities/event_night.dart
    - lib/features/events/presentation/providers/event_source_provider.dart
    - lib/features/events/presentation/providers/events_provider.dart
    - test/features/events/presentation/events_provider_test.dart
    - test/features/events/presentation/upcoming_events_test.dart
  modified:
    - lib/features/events/index.dart
    - docs/runtime-contracts.md

key-decisions:
  - "Assumption-delta decision (promote) carried out: the observing night is the identity. Home's Events of today is eventsOfNightStateFamily at the selected frame; there is no Home-only or Forecast-only events path."
  - "The source call is a separate family (eventSourceOutcomeFamily). The first version put it inside eventsOfNightFamily and a tick test showed the source asked twice, because eventVisibilityFamily rebuilds when the sky settles and the events family watches it. Splitting it keeps one scan per place and date."
  - "Members are keyed by place and date, so selecting the next night reuses the six upcoming dates already settled and asks the source for one date. Only a distant night or another place makes all seven pending."
  - "An overlap candidate is listed only when rated or Too cloudy; Not visible, no night, ended, unscored and unreadable are dropped (the plan said rated or Too cloudy only)."

requirements-completed: []  # UX-01 and UX-02 stay open: provider state only, Home and Forecast screens consume it in 19-16 and 19-23

duration: about 1 h
completed: 2026-12-28
---

# Phase 19 Plan 15: Events of today and Upcoming events as night-keyed state Summary

**Home's Events of today and Forecast's seven Upcoming dates are one night-keyed provider family over the JPL source and the plan 14 visibility evaluation, with a valid empty period, an unsupported date, a source failure and a no-night frame kept apart and no row ever shown under another place or date.**

## What was built

- **Task 1 (tracer), 6e9f1f64.** `event_night.dart` holds `EventNightState`, `EvaluatedEvent`, `EventNight`, plus `UpcomingDate` and `UpcomingEvents`. `celestialEventSourceProvider` builds the one `JplEventSource` over `BundledKernel.shared` and `defaultEventFinders()`. `eventsOfNightFamily` reads its key before any await, takes the source's answer, reads the night for the no-night flag, applies `eventsOwnedBy(includeOverlap: true)`, starts every candidate's `eventVisibilityFamily` (the shared four-at-a-time gate) and awaits them one by one, keeps an overlap candidate only when rated or Too cloudy, and sorts by time then id. `eventsOfNightStateFamily` is the `settledForKey` wrapper; it re-reads each row through `eventVisibilityStateFamily` so a clock tick moves the words (Ended) and asks nothing. `retryEventsOfNight` invalidates the source member only after a recoverable source failure.
- **Task 2, 6c136d10.** Test suite for the seven dates and the Home delegate, and the Events section of `docs/runtime-contracts.md`. The providers `eventsOfTodayStateProvider` and `upcomingEventsStateProvider` and the aggregate entities were written with Task 1 (see the commit boundary deviation).

## Tracer gate

Task 1 was `type="tracer"` in interactive mode with `human_verify_mode` end-of-phase and an automated-only verify, so the verify was re-run before expanding: `flutter analyze lib/features/events test/features/events` clean, `events_provider_test.dart` plus `test/features/events/domain` 87 cases passed. Task 2 followed.

## Verification (real results)

- `flutter analyze lib/features/events test/features/events`: No issues found.
- `flutter test --no-pub test/features/events`: 190 passed, 0 failed (19 cases in `events_provider_test.dart`, 14 in `upcoming_events_test.dart`; the rest are the existing events suites).
- Whole repository `flutter test --no-pub`: 4222 passed, 30 skipped (the pre-existing FFI skips), 0 failed (4114 before this plan).
- `node website/scripts/sync-source.mjs --check`: ok, 150 source copies match. `cd website && npm run check`: all ok. No website file changed.
- Mutation checks (each reverted, `git status` clean afterwards): replacing `settledForKey` in `eventsOfNightStateFamily` with the raw value made "a new place is pending in the same frame" fail; making `UpcomingEvents.isEmptyPeriod` ignore failures and unsupported dates made the "six empty and one failed" and "one unsupported date" tests fail.
- `rg -n "JplEventSource\(" lib` shows `event_source_provider.dart:16` (the one construction) and the class's own constructor declaration in `jpl_event_source.dart:43`.
- Not run: no simulator or device run (no screen changed; Home and Forecast are looked at by 19-16 and 19-23). The real source and real kernel are not exercised by these provider tests (the source is scripted; the real source is covered by plans 19-07 and 19-11). No frame-budget measurement of seven nights on a phone (Phase 20). No production service was called.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] The source was asked again whenever a rating changed**
- **Found during:** Task 1, first test run ("a minute tick keeps the settled rows and asks the source for nothing" saw two source calls).
- **Issue:** `eventsOfNightFamily` awaited the source and also watched `eventVisibilityFamily(...).future`; the sky settling rebuilds the latter, which rebuilt the whole night and scanned again.
- **Fix:** the source call moved to `eventSourceOutcomeFamily` (same key), which `eventsOfNightFamily` watches. Retry invalidates that member. The tick tests now pass with one call.
- **Files modified:** `events_provider.dart` (new family, not in the plan's symbol list).
- **Commit:** 6e9f1f64

### Plan wording adjusted (not bugs)

- **Commit boundary.** The plan assigns `eventsOfTodayStateProvider`, `upcomingEventsStateProvider`, `UpcomingEvents` and `UpcomingDate` to Task 2. They were written with the same files as Task 1 and shipped in 6e9f1f64; commit 6c136d10 holds their tests and the contract. Nothing in the done criteria is missed.
- **"A new selected night makes every date pending."** The plan says a new selected night or place makes every date pending in the same frame. A place change does. For a new selected night, members are keyed by place and date (the promoted noun), so the six dates that stay in the window keep their settled rows, which are correct for that place and date, and only the new date is pending; a night more than seven days away makes all seven pending. Both are tested. No other place's or date's rows are ever shown.
- **Shape of a failure.** A source failure or unsupported date is `CurrentInput.ready` carrying an `EventNight` whose `state` says which; `CurrentInput.failed` is reserved for an unexpected thrown error. Availability is `missingCoverage` or `unavailable` accordingly.
- **Evaluation not scripted.** The plan suggests a scripted `eventVisibilityFamily` override. The tests use the real family over the shared `VisibilityRig` (real scorer, scripted ephemeris, weather and clock) and script only the event source, which exercises the real key and staleness chain.
- **Retry signature.** `retryEventsOfNight(WidgetRef, frameDate)` plus `retryEventsOfNightIn(ProviderContainer, frameDate)` for tests and non-widget callers, as the air quality Retry does.

## Known Stubs

None.

## Threat Flags

None beyond the plan's register. T-19-23 is mitigated as planned: every member carries the place-and-frame key and is read through `settledForKey`; a new place or date is pending in the same frame; a late reply for a superseded key is dropped; tests cover place change, date change and a late reply. T-19-SC: nothing was installed.

## Notes for later plans

- 19-16 (Home) reads `eventsOfTodayStateProvider`; 19-23 (Forecast) reads `upcomingEventsStateProvider` and calls `retryEventsOfNight(ref, date)` for a date whose `value.canRetry` is true. Neither should render an empty period unless `UpcomingEvents.isEmptyPeriod` (or `EventNight.isEmptyPeriod` for one night).
- A row's `visibility` is a `CurrentInput<EventVisibility>` already projected at the current reference; a row in a no-night frame has status `noNight`, an informational one `informational`.
- An event finder added later is registered in `defaultEventFinders()`; the source's coverage, this family and the docs follow with no change here. Eclipses and meteor showers still resolve to `UnmodelledEventRule` (unavailable) until their plans add a rule, so they would be listed on their occurrence night as unavailable and dropped as overlap candidates.
- `docs/runtime-contracts.md` is in the website source mirror check only through `sync-source`; it was edited and `--check` still passes.

## Self-Check: PASSED

Created files present (`event_night.dart`, `event_source_provider.dart`, `events_provider.dart`, both test files); commits 6e9f1f64 and 6c136d10 are ancestors of HEAD.
