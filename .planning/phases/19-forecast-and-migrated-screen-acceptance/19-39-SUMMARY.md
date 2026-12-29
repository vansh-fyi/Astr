---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "39"
subsystem: ui
tags: [flutter, riverpod, locations, objects, responsive, error-states]
requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: "19-37 (Add location and Locations tests this plan extends)"
provides:
  - "A failed read of the saved places is an AsyncError: Locations says Locations unavailable, the location sheet says Saved locations unavailable"
  - "Objects status and spinner scroll instead of overflowing; unchanged position where they fit"
affects: [phase-19-verification, UX-02]
actuals:
  tokens: 12000
  tasks: 2
  commits: 5
plan_head_before: 574be950114585e6af0f479fd296222ddfe99915
plan_head_after: d98f40d64cae3c9a214a6560804a622617bc5625
commits: 5
tech-stack:
  added: []
  patterns:
    - "Real notifier over a scripted repository (ScriptedLocationRepository) instead of an overridden notifier"
    - "_inView: LayoutBuilder + SingleChildScrollView with the nav-bar room as its own padding, child centred in a minHeight box"
key-files:
  created: []
  modified:
    - lib/features/profile/presentation/providers/user_locations_provider.dart
    - lib/features/profile/presentation/providers/user_locations_provider.g.dart
    - lib/features/profile/presentation/screens/add_location_screen.dart
    - lib/features/catalog/presentation/screens/catalog_screen.dart
    - test/features/profile/presentation/screens/locations_states_test.dart
    - test/features/context/presentation/widgets/location_sheet_test.dart
    - test/features/catalog/presentation/screens/objects_acceptance_states_test.dart
    - website/content/source/lib/features/catalog/presentation/screens/catalog_screen.dart
key-decisions:
  - "No Retry for a failed read of the saved places (flagged assumption of the plan, unchanged): opening the screen again reads again."
  - "T-19-48 accepted: while the read fails the duplicate check cannot run, so a save is never refused because of it."
requirements-completed: [UX-02]
duration: 55min
completed: 2026-12-29
status: complete
coverage:
  - id: D1
    description: "A failed read of the saved places says Locations unavailable on Locations and Saved locations unavailable in the sheet, never No saved locations"
    requirement: UX-02
    verification:
      - kind: unit
        ref: "test/features/profile/presentation/screens/locations_states_test.dart#A failed read of the saved places"
        status: pass
      - kind: unit
        ref: "test/features/context/presentation/widgets/location_sheet_test.dart#a failed read of the saved places says so"
        status: pass
    human_judgment: false
  - id: D2
    description: "Add location saves once by manual entry while the read fails (duplicate check reads valueOrNull)"
    requirement: UX-02
    verification:
      - kind: unit
        ref: "test/features/profile/presentation/screens/locations_states_test.dart#Add location still saves a place by manual entry, once, while the read fails"
        status: pass
    human_judgment: false
  - id: D3
    description: "Objects status and spinner overflow nothing at 320 wide, 200 percent text, heights 568/700/844/1000/1200; centre unchanged (511.5) where they fit"
    requirement: UX-02
    verification:
      - kind: unit
        ref: "test/features/catalog/presentation/screens/objects_acceptance_states_test.dart#overflows nothing / where the status fits / where the status does not fit"
        status: pass
    human_judgment: false
  - id: D4
    description: "Running-app look of Locations, the sheet and Objects (No connection) at phone width"
    verification: []
    human_judgment: true
    rationale: "Looked at on the iPhone 17 Pro simulator (UDID AFE4A784) with fake sources; a person confirms the look"
---

# Phase 19 Plan 39: Failed read of saved places and Objects status overflow Summary

**A failed read of the saved places now throws from `_loadLocations` so Locations and the location sheet say "unavailable" instead of "No saved locations", and the Objects one-status/spinner body scrolls (nav-bar room as scroll padding) instead of overflowing, unmoved where it fits.**

## Performance

- **Duration:** about 55 min
- **Tasks:** 2 (Task 1 tracer, Task 2 tdd)
- **Files modified:** 8

## Accomplishments

- `_loadLocations` Left arm throws the failure; `findByCoordinates`, pinned and stale lists unchanged. `.g.dart` changed by its hash only (build_runner with a build filter for that one file).
- Add location duplicate check reads `valueOrNull`, so a failed read does not turn a save into "Invalid coordinates".
- `_inView` in `catalog_screen.dart` scrolls when its child does not fit; the 390x844 centre of status and spinner is 511.5 before and after.
- Tests: real `UserLocationsNotifier` over `ScriptedLocationRepository` (Locations, sheet, recovery after invalidate, save while failing); 20 overflow cases (3 statuses and spinner x 5 heights), a scroll-to-end case at 568 and two position cases.

## Task Commits

1. **Task 1 RED** - `768117e8` (test)
2. **Task 1 GREEN** - `901969f0` (feat)
3. **Task 2 RED** - `76dd1b3d` (test)
4. **Task 2 GREEN** - `6f9ecc8f` (feat; catalog_screen.dart and the test only)
5. **Website synced copy** - `d98f40d6` (docs; the one synced file only)

## Verification run

- Task 1: `flutter test --no-pub test/features/profile test/features/context` all passed (231, 4 skipped capture groups); analyzer on `lib/features/profile`: the four baseline warnings (three `strict_raw_type`, one unused import in the provider), no new warning or error.
- Task 2: `flutter test --no-pub test/features/catalog/presentation/screens` all passed (160); analyzer on `catalog_screen.dart`: no issues; `sync-source.mjs` and `--check` ok (145 copies); `tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check` and `npm run check -- --http prod` exited 0 (the turbopack "dynamic filesystem access" warning in `src/lib/web-source.ts` is pre-existing).
- Running app (iPhone 17 Pro, UDID AFE4A784-B300-4835-9042-C6F733A02EE2, fake sources through a temporary entry point `tmp_19_39/main.dart`, deleted, never committed): Locations with a failing repository reads "Locations unavailable"; the sheet reads "Saved locations unavailable" with the Current Location row intact; Objects "No connection" is centred in the free space at normal text and at 200 percent, no stripe. The Objects text was injected through the field's own controller and `onChanged` (no keyboard). Not run: Objects at 320 wide in the simulator (the simulator is 393 wide; 320 is covered by widget tests only).

## Decisions Made

None beyond the plan. Flagged assumption kept: no Retry for a failed read of the saved places.

## Deviations from Plan

**1. [Fact differing from the plan] The status overflow fails at height 844, not 700.** The plan expected the new overflow tests to fail at least at 700. After typing, the focused field hides the category tabs, so at 700 the free space fits; "No results found" and "Couldn't search right now" failed at 320 by 844 (35 and 87 px) before the change and pass after. The 700 overflow seen first came from the screen's own "Loading objects" body in the first frames (see Deferred Issues). RED was therefore two status cases at 844 plus the scroll case.

**2. [Rule 3 - test harness] Spinner cases cut off the never-answering service.** The repository's 8 second timer is run out with `pump(9s)` before the test ends, and what the screen draws after the timeout is set aside (it is the status cases' subject).

**Total deviations:** 2 (both test-side). **Impact:** none on the code.

## Deferred Issues (out of scope, not fixed)

- At 320 wide, 200 percent text and height 700, the "Loading objects" body (`AstrStatus` placed directly in `_body`) overflows by 114 px in the first frames (free space about 11 px, category tabs still shown). Plan scope: only `_inView`; "no other body". Not fixed; the new tests set the loading frames aside with a comment.

## Known Stubs

None.

## Threat Flags

None. T-19-47 mitigated (failure thrown, real-notifier tests). T-19-48 accepted as planned. T-19-SC: nothing installed.

## Issues Encountered

Two simulators share the name iPhone 17 Pro; selected by UDID. A `next dev` process was running but belongs to another repository (tapforce), not `website/.next`, so the precondition held.

## Self-Check

Files present, commits `768117e8 901969f0 76dd1b3d 6f9ecc8f d98f40d6` verified in `git log`; `git status` shows no temporary entry point and no other generated file.

## Self-Check: PASSED
