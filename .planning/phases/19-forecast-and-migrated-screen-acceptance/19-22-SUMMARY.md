---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "22"
subsystem: event-engine
tags: [dart, events, meteor-showers, owner-gate, rights, synthetic-fixture, docs]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: findCrossings and SeasonFinder.sunLongitudeDegrees (19-30, 19-02), the event visibility rules registry and the shared CatalogueVisibility result (19-14, 19-20), the Phase 18 scorer words
provides:
  - "MeteorShowerTable (loader with whole-file validation and provenance), MeteorShower, MeteorShowerProvenance, MeteorMonthDay: one violation rejects the file; size at most 64 KiB, at most 200 showers, unique codes, finite coordinates in range, real month-and-day dates, a complete provenance block, an equinox convention the finder converts"
  - "MeteorShowerFinder (EventType.meteorShower, multiNight): peak solar longitude to an instant per year with the Sun's apparent longitude of date (the SeasonFinder root); window is the peak plus or minus 12 hours (OQ-4B); kMeteorShowersShipped is false so defaultEventFinders() and the declared coverage omit it"
  - "MeteorShowerRule registered for EventType.meteorShower: radiant altitude (20 degrees) and dark sky (limiting magnitude 5.0) share of the window's dark time, tiers at 75, 50, 25 and 10 percent, shared CatalogueVisibility words"
  - "Synthetic table test/fixtures/events/meteor_showers_test_table.json (invented, marked synthetic, never bundled)"
  - "Owner rows D-03-SOURCE (not cleared) and OQ-4B (peak-night-only plus the labelled proposals); docs/catalogue-owner-gates.md section D-03 meteor shower source; docs/celestial-events.md section Meteor showers"
affects: [19-35, 19-23, Home events of today, Forecast upcoming events]

commits: 3
plan_head_before: 0dce43c304b0e14a7d45a4a2d76ebf92eb4edec4
plan_head_after: e207e447f06e4ddef3b304429923fcd2faf7db53

actuals:
  tokens: 22000   # chars/4 over the added lines (88341 chars across the 3 task commits)
  tasks: 3
  commits: 3

key-files:
  created:
    - lib/features/events/data/meteor_shower_table.dart
    - lib/features/events/data/finders/meteor_shower_finder.dart
    - lib/features/events/domain/logic/meteor_shower_rule.dart
    - test/fixtures/events/meteor_showers_test_table.json
    - test/features/events/data/meteor_shower_table_test.dart
    - test/features/events/data/meteor_shower_finder_test.dart
    - test/features/events/domain/meteor_shower_rule_test.dart
  modified:
    - lib/features/events/data/jpl_event_source.dart
    - lib/features/events/domain/logic/event_visibility_rules.dart
    - test/features/events/domain/event_visibility_rules_test.dart
    - docs/celestial-events.md
    - docs/catalogue-owner-gates.md
    - .planning/phases/19-forecast-and-migrated-screen-acceptance/19-OWNER-DECISIONS.md

key-decisions:
  - "D-03-SOURCE (owner): not cleared. The IMO Working List (Arlt and Rendtel 2006) was named but no terms, permission, attribution or file were supplied, so no table ships, nothing is read from memory or another app, and kMeteorShowersShipped stays false."
  - "OQ-4B (owner): peak night only; the window is the peak instant plus or minus 12 hours. Accepted proposals: radiant at least 20 degrees up, limiting magnitude 5.0, shares 75, 50, 25 and 10 percent of the dark time for Excellent, Good, Fair and Poor."
  - "A rejected or unreadable table makes the finder offer no shower (it logs and returns empty); it does not raise an EventFinderException, so a table defect cannot take the other events down. A shipped table is parsed by a test, so a bad one cannot reach a release."
  - "Only the equinox convention apparent-of-date is converted. A table stating another (for example J2000.0) is rejected on load rather than converted with an untested precession step."
  - "The share is of the dark time inside the window (peak plus or minus 12 hours, within the night), not of the whole night, so a window that holds only part of the night is rated on what it holds."

patterns-established:
  - "A data-gated feature: the engine is built and tested on a clearly synthetic fixture, a const flag keeps it out of the default finder list, and a test ties the flag to the asset's existence and to pubspec.yaml."

requirements-completed: []  # UX-02 stays open: this plan adds a rule and a finder that offer nothing; the screens that list events are accepted by later plans

completed: 2026-12-28
---

# Phase 19 Plan 22: Meteor showers behind the rights gate Summary

**The meteor shower engine (validated table loader, peak-night finder by solar longitude, radiant-altitude and dark-sky rule) is built and tested on an invented table and offers nothing, because the owner recorded the IMO Working List as not cleared (D-03-SOURCE) and no cleared source exists.**

## What was built

- **Task 1 (checkpoint:human-action, owner answer: not cleared), 68d80e1e.** The owner answered the dialog with "not cleared" and supplied no permission, licence or paper. `D-03-SOURCE` is in `19-OWNER-DECISIONS.md`, and `docs/catalogue-owner-gates.md` gained the section "D-03 meteor shower source" with the source named, the empty terms, attribution and file fields, the decision date, the four sources examined and found uncleared (as the plan lists them) and what clearing needs. Outcome: no table ships; plan 19-35 records that plainly.
- **Task 2 (checkpoint:decision, owner answer: peak-night-only with the labelled proposals), 68d80e1e.** Row `OQ-4B` records peak night only (window = peak plus or minus 12 hours), minimum radiant altitude 20 degrees, limiting magnitude 5.0 and shares 75, 50, 25, 10 percent. The owner wrote no custom numbers, so the plan's proposals are the owner's accepted proposals.
- **Task 3 (tracer), 1d91bdb9 (app and tests) and e207e447 (docs).**
  - `MeteorShowerTable.parse` validates the whole document and throws `FormatException` on the first violation; `load(AssetBundle)` checks the size from the bytes before decoding; `shared()` reads once and does not cache a failed load.
  - `MeteorShowerFinder` converts each shower's peak solar longitude to an instant in every year of the span with `SeasonFinder.sunLongitudeDegrees` and `findCrossings`; the event is `multiNight`, looks at its radiant as a `FixedEventTarget`, carries the zenithal hourly rate as `detail`, has id `meteor-<code>-<instant>` and the window peak plus or minus 12 hours. `kMeteorShowersShipped` is `false`, and `defaultEventFinders()` (now a non-const list) includes the finder only when it is true.
  - `MeteorShowerRule` takes the radiant's altitude from the geometry the provider already supplies for a `FixedEventTarget` (`fixedTrajectory`, no provider change needed), counts the dark hours of the window whose limiting magnitude reaches 5.0 with the radiant at least 20 degrees up, and rates that share of the window's dark time. Usable forecast cloud over every qualifying hour is Too cloudy, cloud over some lowers the share, a missing forecast is the clear tier with the clouds not included, no qualifying hour is Not visible, a passed night is Ended. Registered in `kEventVisibilityRules`.
  - Tests: 22 table tests (valid parse, rejection of an oversized file, a count over the bound, a non-finite coordinate, out-of-range values, a duplicate code, bad dates, a window of no length, a missing or blank provenance field, a bad hash or date, an unconverted equinox convention, unknown fields, the load and shared paths, and the flag-versus-asset consistency check), 10 finder tests, 30 rule tests.

## Verification (real results)

- `flutter analyze lib/features/events test/features/events`: No issues found.
- `flutter test --no-pub test/features/events`: 398 tests, all passed (22 table, 10 finder, 30 rule among them).
- Independent check of the real part (the conversion of a solar longitude to an instant): a table of longitudes 0, 90, 180 and 270 degrees peaks within the fixture's declared 90 s of the four USNO equinox and solstice times of 2026 (`docs/data/events-usno-moon-seasons.json`); every other longitude is checked by reading the Sun's longitude back at the peak (under 1e-4 degrees) in 2026 and 2027; a longitude of 0 degrees (the 0/360 wrap) is found once per year and never doubled across spans.
- Acceptance: `rg -n "meteor_showers_test_table" pubspec.yaml` returns no matches; `rg -n "kMeteorShowersShipped" lib/features/events` shows the constant (`meteor_shower_finder.dart`) and its use in the default finder list (`jpl_event_source.dart`).
- Whole project `flutter test --no-pub --reporter expanded`, two runs. First run: 4523 passed, 93 skipped, 1 failed; I had filtered the output to its tail and did not capture the failing test's name, so I cannot say which test it was (the known flaky `input_recovery_provider_test` is the likely one but this is not confirmed). Second run, full output kept: 4524 passed, 93 skipped, 0 failed (All tests passed). The failure did not reproduce, and no meteor test was in the failed set that I could see; treat it as one unnamed flaky test.
- Not run: no simulator or device (no screen changed, and no shower row can reach one); no comparison of any shower value with a source (none exists, by owner decision); the conversion is not checked against a shower's published maximum (no table); the rate-altitude factor is unverified and not applied; no phone-timing measurement (Phase 20); no website `npm run check` (no mirrored file changed).

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Test] An existing test pinned the meteor type to the unmodelled rule**
- **Found during:** Task 3. `test/features/events/domain/event_visibility_rules_test.dart` asserted `eventVisibilityRuleFor(EventType.meteorShower)` is `UnmodelledEventRule`, which stops being true when the plan registers `MeteorShowerRule`.
- **Fix:** the test now asserts the new registration, asserts that no event type is left on the unmodelled rule, and calls `UnmodelledEventRule` directly for the "never rated with a star rule" behaviour it was protecting. File outside the plan's `files_modified`.
- **Commit:** 1d91bdb9.

**2. [Plan wording] The not-cleared path**
- The plan's Task 3 builds the engine either way; Task 1's "not cleared" needed no engine change. Only the recording (owner row, the owner-gates section and the documents) differs, and plan 19-35 owns the "none ships" statement in the declared coverage. `docs/celestial-events.md` already says it here so the document is truthful now.

**3. [Design choice, stated] A bad table offers no shower instead of failing the events**
- The plan says one violation rejects the file and no shower is offered. The finder implements that as an empty answer with a debug log, not an `EventFinderException`, so a defect in one data file cannot turn the whole Upcoming events list into a failure. Safe because a test parses the real asset whenever it ships.

**4. [Design choice, stated] Only `apparent-of-date` is converted**
- The research flagged that IMO longitudes may be on J2000.0 (about 0.36 degrees, 8.6 hours, away). No source is read, so the convention is unknown. Rather than write an untested precession conversion, the loader rejects any other convention. If a cleared source states J2000.0, plan 19-35 or a follow-up must add and test the conversion before it ships.

**Total deviations:** 4 (1 test fix outside the file list, 1 plan wording, 2 stated design choices). **Impact:** none changes an owner decision.

## Known Stubs

None. The synthetic table is a deliberate test fixture, never bundled, and the finder is intentionally absent from the default list (`kMeteorShowersShipped` is false); this is the owner-decided outcome (D-03-SOURCE), not a stub.

## Threat Flags

None beyond the plan's register. T-19-19 mitigated: the file size (checked from the bytes before decoding) and the shower count are bounded, one violation rejects the whole file, the tests cover an oversized file, a non-finite value (read as infinity or rejected as invalid JSON), a duplicate code and a missing provenance field, and the table is plain JSON with no executable content and no unknown field accepted. T-19-SC: nothing was installed; no network request was made.

## Notes for later plans

- **19-35:** the owner row is `D-03-SOURCE` = not cleared. Leave `assets/events/meteor_showers.json` absent and `kMeteorShowersShipped` false, and write in `docs/celestial-events.md` (under the declared coverage) and `docs/catalogue-owner-gates.md` that showers are not supported, why, which sources were examined and what clearing needs. `docs/catalogue-owner-gates.md` already carries the section and `docs/celestial-events.md` the "Meteor showers" section, so 19-35 only has to confirm and cross-reference them. The consistency test (`kMeteorShowersShipped` equals the asset's existence, pubspec lists it when shipped) is already in `meteor_shower_table_test.dart`; 19-35's extension for the shipped case (NOTICE, provenance equals the recorded terms) is the part that stays unwritten.
- **Display:** a shower would be listed under the night holding its peak, but its window of the peak plus or minus 12 hours can overlap two observing frames; like a Moon phase or an opposition it can then be a secondary occurrence of the next frame, listed there only if rated. `kOccurrenceNightOnlyTypes` was not extended (the plan asked for "same behaviour as other instant events"). If the owner wants strictly one row per shower, add `EventType.meteorShower` to that set in `event_ownership.dart` and update its pinned test.
- **Map control:** none for a shower (OPEN-4b, plan 19-18); the existing `eventMapTarget` already returns null for a fixed target.
- **Provider:** `event_visibility_provider.dart` needed no change: it already samples a `FixedEventTarget` through `fixedTrajectory` and passes the sky hours and cloud hours to every rule.
- UX-01, UX-02 and UX-03 were not marked complete.

## Self-Check: PASSED
