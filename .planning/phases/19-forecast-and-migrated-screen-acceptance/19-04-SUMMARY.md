---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "04"
subsystem: events-domain
tags: [dart, events, domain, frame-ownership, dst, tdd]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: ObservingNight.frame, observingFrameOf and the AstronomyCoverageLimit vocabulary already in the repo
provides:
  - "EventType (nine D-02 members), EventKind, EventTarget (Body and Fixed), CelestialEvent with per-kind factories"
  - "EventSourceOutcome (EventsComputed, EventsDateUnsupported, EventsFailure), ICelestialEventSource, EventCoverage with supports and check"
  - "EventFrame, eventFrameFor, eventFrameContaining, upcomingFrameDates, EventFrameRole, eventFramesOf, eventsOwnedBy"
affects: [19-05 event source, 19-06 event row, Home events of today, Forecast upcoming events]

commits: 5
plan_head_before: 109ec6821e60e4a4e88a57d56c96d2c247a5749e
plan_head_after: e9e81477a94c2a1622ab3a5569f6f53cee50b0ef

actuals:
  tokens: 34000
  tasks: 3
  commits: 5

tech-stack:
  added: []
  patterns:
    - "Pure Dart domain under lib/features/events/domain with Equatable value types and no Flutter import"
    - "Night ownership reuses ObservingNight.frame; offsets are DateTime.utc(year, month, day + n), never Duration addition"

key-files:
  created:
    - lib/features/events/domain/entities/event_type.dart
    - lib/features/events/domain/entities/event_kind.dart
    - lib/features/events/domain/entities/event_target.dart
    - lib/features/events/domain/entities/celestial_event.dart
    - lib/features/events/domain/entities/event_source_outcome.dart
    - lib/features/events/domain/entities/event_coverage.dart
    - lib/features/events/domain/services/i_celestial_event_source.dart
    - lib/features/events/domain/logic/event_frames.dart
    - lib/features/events/domain/logic/event_ownership.dart
    - lib/features/events/index.dart
    - test/features/events/domain/event_ownership_test.dart
    - test/features/events/domain/event_frames_test.dart
    - test/features/events/domain/event_coverage_test.dart
  modified: []

key-decisions:
  - "D-01/D-02/D-18: the domain names no feed or catalogue, EventType is exactly the nine D-02 names, and a test pins that list."
  - "An event is owned by the half-open [local noon, next local noon) frame that holds its occurrence; a secondary listing is opt-in (includeOverlap, default false) and the evaluation, not the domain, drops frames with no opportunity."
  - "EventFrame carries isNoNight as a flag (EventFrame.fromNight maps NoNight), so a polar frame still exists and still owns informational events."
  - "EventCoverage.check tests the queried type before the span and throws ArgumentError for an empty or reversed span."

requirements-completed: []  # UX-01 and UX-02 stay open: this plan is the pure model only; the screens are accepted by later plans

duration: 25 min
completed: 2026-12-28
---

# Phase 19 Plan 04: Event domain model and frame ownership Summary

**Pure event model for Astr's on-device events: nine D-02 types, four event kinds, a source interface with declared coverage, and frame ownership that reuses `ObservingNight.frame` across midnight, DST, year end and polar frames.**

## What was built

- **Task 1 (tracer):** entities, `EventSourceOutcome`, `ICelestialEventSource` and `eventsOwnedBy`, proved with a fake source: a 01:30 after-midnight instant is owned by the night that began the previous evening, 11:59:59 and 12:00:00 fall in adjacent frames, and an empty period is `EventsComputed` with no events, distinct from `EventsDateUnsupported` and `EventsFailure`.
- **Task 2:** `CelestialEvent.informational | instantWindow | bounded | multiNight` hold the window rules in one place (plus or minus 12 hours, narrowed but never widened by supplied bounds); `eventFramesOf` returns the occurrence frame and every overlapped frame in civil-date order; `eventsOwnedBy(includeOverlap:)` lists a rateable event in an overlapped frame only when asked; `upcomingFrameDates` builds civil dates with `DateTime.utc(y, m, d + n)`.
- **Task 3:** `EventCoverage.supports` and `check` (`supported`, `dateUnsupported`, `typeNotDeclared`), the barrel `lib/features/events/index.dart`, and the D-18 pin test.

## Verification (real results)

- `flutter analyze lib/features/events test/features/events`: No issues found.
- `flutter test --no-pub test/features/events`: 43 tests, All tests passed (ownership 20 including kinds and overlap, frames 12, coverage 11, with the nine-name pin).
- `rg -c` of the nine member lines in `event_type.dart`: 9. `rg -n "package:flutter" lib/features/events`: no matches. `rg -n "Duration\(days" lib/features/events/domain`: no matches.
- `dart format --set-exit-if-changed` on the new files: no changes (all files are new, so formatting is allowed).
- Not run: no simulator capture (no screen changes in this plan), no whole-suite `flutter test` (the plan touches only new files under `lib/features/events` and `test/features/events`).

## TDD notes

Plan type is `execute` and `workflow.tdd_mode` is false, so the plan-level gate sequence does not apply; tasks 2 and 3 still carry RED then GREEN commits.

| Task | RED commit | GREEN commit | RED evidence |
|------|-----------|--------------|--------------|
| 2 | c044a223 | 2884cd5d | compile-level failure: `eventFrameFor`, `upcomingFrameDates`, `EventFrame`, the kind factories, `eventFramesOf` and `includeOverlap` undefined |
| 3 | bf224587 | e9e81477 | compile-level failure: `EventCoverageCheck`, `check` and `supports` undefined |

Semantic assessment: both RED runs failed because the planned symbols did not exist, not on a behavioural assertion, so they are weaker than an assertion-level RED and were not run through `gsd_run check tdd-red-evidence` (the Flutter reporter is not a supported format). The D-18 pin test passed in the RED run of Task 3 because `EventType` already held the nine members from Task 1; it is a regression pin, not a driver.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Plan error] Frame lengths named for the wrong civil dates**
- **Found during:** Task 2
- **Issue:** The plan says a frame on 2026-03-29 in Europe/London is 23 hours and one on 2026-10-25 is 25 hours. A frame is noon to the next noon, so the frame that holds the spring change starts on 2026-03-28 (noon GMT to noon BST, 23 hours) and the autumn one on 2026-10-24 (25 hours). The frames starting on 03-29 and 10-25 are 24 hours.
- **Fix:** Tests assert 23 hours for 2026-03-28, 25 hours for 2026-10-24, 24 hours for 2026-03-29, and Sydney 23 hours for 2026-10-03. The behaviour the plan intends (ownership uses the real interval) is covered, including a BST noon-boundary ownership test.
- **Files modified:** test/features/events/domain/event_frames_test.dart, test/features/events/domain/event_ownership_test.dart
- **Commit:** c044a223, 2884cd5d

**2. [Rule 1 - Plan error] Polar test instant**
- **Found during:** Task 2
- **Issue:** The real June 2026 solstice (08:24 UTC) is 10:24 local in Tromso, before noon, so it belongs to the 2026-06-20 frame, not 2026-06-21.
- **Fix:** The test uses a fixture instant at 22:00 UTC on 2026-06-21 (00:00 local on the 22nd), which does belong to the flagged 2026-06-21 frame. No real solstice date is asserted.
- **Files modified:** test/features/events/domain/event_frames_test.dart
- **Commit:** 2884cd5d

**3. [Rule 2 - Missing critical] Small additions beyond the listed symbols**
- `eventFrameContaining` (frame that holds an instant), `EventFrameEntry` typedef, `kInstantWindowHalfWidth`, `EventFrame.fromNight`, `EventFrame.contains` and `CelestialEvent.isRateable` were added because ownership, overlap and the polar flag need them. `eventFramesOf` always lists the occurrence frame even when narrowed bounds exclude it. `EventCoverage.check` takes an optional `type` and throws `ArgumentError` on an empty or reversed span.
- **Commit:** 2884cd5d, e9e81477

## Auth gates

None.

## Known Stubs

None. No stub, TODO or placeholder text in the new files.

## Threat Flags

None. No network endpoint, auth path or file access was added. T-19-11 is mitigated by the half-open frame tests (noon boundary, 23 and 25 hour frames, year-end offsets).

## Self-Check: PASSED

- All thirteen files in `files_modified` exist under `lib/features/events/` and `test/features/events/domain/`.
- Commits 4c292763, c044a223, 2884cd5d, bf224587 and e9e81477 are ancestors of HEAD.
