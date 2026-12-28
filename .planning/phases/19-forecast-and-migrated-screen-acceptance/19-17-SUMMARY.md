---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "17"
subsystem: event-engine
tags: [dart, python, events, conjunctions, cspice, reference-fixture, docs]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: scan_refine and findCrossings (19-30), the geometry reference generator and validator (19-11), the event visibility rules (19-14)
provides:
  - "ConjunctionFinder (EventType.conjunction, instantWindow) registered in defaultEventFinders(): the Moon with Mercury to Neptune and each planet with each later planet, equal ecliptic longitude, geocentric"
  - "ConjunctionFinder.eventFor, the one place a conjunction event is built (both bodies as BodyEventTarget, first named first)"
  - "events-geometry-reference.json sections conjunctions and conjunctionConvention, limits moonPairLikeForLikeSeconds 60 and planetPairLikeForLikeSeconds 600 declared before comparison"
  - "validate_events_geometry.dart compares Moon pairs and planet pairs at their own limits"
  - "conjunction_visibility_test.dart: the common-window rule proved from reference instants"
  - "docs/celestial-events.md: the OQ-5 convention, limits, Moon parallax caveat, reference results and Horizons spot check"
affects: [19-20, 19-21, 19-22, Home events of today, Forecast upcoming events]

commits: 3
plan_head_before: 795742fe2ec7f0d3a6df50a496c6084427ff39d9
plan_head_after: 46b3a3c537a2ca259c819f8bf12af1e86b7bb771

actuals:
  tokens: 12950   # chars/4 over the added lines, excluding the generated reference JSON (1471 lines, about 9800 tokens more)
  tasks: 3
  commits: 3

key-files:
  created:
    - lib/features/events/data/finders/conjunction_finder.dart
    - test/features/events/data/conjunction_finder_test.dart
    - test/features/events/data/conjunction_visibility_test.dart
  modified:
    - lib/features/events/data/jpl_event_source.dart
    - scripts/ephemeris/generate_event_geometry_reference.py
    - scripts/ephemeris/validate_events_geometry.dart
    - docs/data/events-geometry-reference.json
    - docs/celestial-events.md
    - test/features/events/data/jpl_event_source_test.dart
    - .planning/phases/19-forecast-and-migrated-screen-acceptance/19-OWNER-DECISIONS.md

key-decisions:
  - "OQ-5 (owner, via the orchestrator dialog): equal ecliptic longitude, geocentric. The owner wrote no limits or body list, so the plan's labelled proposals stand as the owner's accepted proposals: 5 degrees for the Moon with a planet, 3 degrees for two planets, bodies Mercury to Neptune and the Moon (Pluto and the Sun are not in the list)."
  - "Planet pair limit declared at 600 s, ten times the Moon pair's 60 s, because a planet pair's relative motion is slow (Saturn against Neptune 12 arcsec an hour); the largest measured planet pair difference is 53 s."
  - "A pair that includes the Moon is scanned every 3 hours and a planet pair every day; the reference scans every pair every 3 hours so a double crossing inside a day would appear as a missing or extra event. None did."
  - "The finder takes an optional evaluationProbe (null in the app) as a test seam so a seven-night span's scan cost is asserted, not assumed."

requirements-completed: []  # UX-01 and UX-02 stay open: this plan adds an event type to the engine; Home and Forecast screens that list it are accepted by later plans

completed: 2026-12-28
---

# Phase 19 Plan 17: Conjunctions Summary

**Moon-with-planet and planet-with-planet conjunctions at equal geocentric ecliptic longitude (owner decision OQ-5), found within 2.1 s (Moon pairs) and 53 s (planet pairs) of an independent CSPICE reference, with the common-window rule proved from the reference instants.**

## What was built

- **Task 1 (owner decision), 5a6afd51.** The orchestrator put OQ-5 to the owner; the answer (`longitude`, plus the accepted proposals) is the row OQ-5 in `19-OWNER-DECISIONS.md`.
- **Task 2 (tracer), 872b2d00.** `ConjunctionFinder` scans every pair of the Moon and Mercury to Neptune on the epoch-anchored grid with `findCrossings` (3 hours for a pair with the Moon, 1 day for two planets), refines to 0.5 s, keeps a crossing only when the angular separation there is within the qualifying limit, and builds the event through `ConjunctionFinder.eventFor` (instant with a 12 hour window, both bodies as targets, the Moon first). It is registered in `defaultEventFinders()`, so the source's declared coverage grows by `conjunction` with nothing else changed. The generator gained a `conjunctions` section (3 hour samples of the wrapped longitude difference, bisected to 0.1 s, kept inside the separation limit by `vsep`), the `conjunctionConvention` record, and a Horizons spot check of two events; the validator compares each pair class at its own declared limit and fails on a missing or extra event. The tracer gate (interactive, end-of-phase mode, automated-only verify) re-ran the verify command after the commit: analyze clean, 32 tests pass, validator exit 0.
- **Task 3, 46b3a3c5.** The planet pair class in `conjunction_finder_test.dart` (600 s limit read from the fixture), `conjunction_visibility_test.dart` (first Moon pair and first planet pair read from the fixture, events built through `eventFor`, altitudes and sky scripted, evaluated through `evaluateEventVisibility`: common window only, disjoint windows Not visible, a target below the horizon Not visible, both up all night ends at the allowed window), and the docs.

## Verification (real results)

- `flutter analyze lib/features/events test/features/events`: No issues found.
- `flutter test --no-pub test/features/events`: 213 tests, all passed (includes 13 in `conjunction_finder_test.dart`, 10 in `conjunction_visibility_test.dart`, and the updated source suite).
- `dart run scripts/ephemeris/validate_events_geometry.dart assets/ephemeris/de442s.bsp docs/data/events-geometry-reference.json`, exit 0, kernel `54d97562...323c`:

| Type | Compared | Largest difference | Limit |
| --- | --- | --- | --- |
| Oppositions | 7 | 15.6 s (Mars 2027-02-19) | 60 s |
| Greatest elongations | 11 | 0.2 s (Mercury western 2026-11-20) | 120 s |
| Moon conjunctions | 85 | 2.1 s (Moon and Neptune 2027-02-10) | 60 s |
| Planet conjunctions | 23 | 53.0 s (Saturn and Neptune 2026-02-20) | 600 s |

  Reference events after 2027-07-01 (68 Moon pairs, 20 planet pairs) are outside the source's declared coverage and are counted, not compared. No event was missing or extra on the first run.
- Horizons spot check (geocentric apparent, quantity 31, two events, run): Moon and Jupiter 2026-01-03 differs by -0.7 s, Venus and Mars 2026-01-08 by +0.6 s, against 1800 s. The four earlier opposition and elongation checks re-ran with identical data-block hashes.
- Offline regeneration (`--no-spot-check`) reproduces every section byte for byte except `horizonsSpotCheck`.
- The NAIF leap-seconds and constants kernels were fetched fresh and matched their pinned SHA-256 (`678e32bd...a039b`, `3dff7b1d...b1`) before the generator accepted them.
- Not run: no simulator or device (no screen changed); no frame-budget measurement on a phone (Phase 20); the whole-project test suite and whole-project analyze (only `lib/features/events` and `test/features/events`); no comparison after 2027-07-01; the Horizons spot check is two events, not a sweep. The agreement is model comparison on one kernel, not an observation of the sky. No Swiss Ephemeris involved.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Test] Registered-finder source tests assumed no conjunctions**
- **Found during:** Task 2. The declared-coverage set, the quiet day 2026-09-12 (a Moon and Mercury conjunction falls on it) and the 2026-09-18 to 28 list (a Moon and Neptune conjunction falls before the Full Moon) no longer held.
- **Fix:** The coverage set includes `conjunction`, the quiet day moved to 2026-09-16 to 17 (no windowed event and no instant event), the list gained Moon and Neptune conjunction. No behaviour changed.
- **Files modified:** `test/features/events/data/jpl_event_source_test.dart`
- **Commit:** 872b2d00

**2. [Plan wording] Only the chosen convention is implemented in the generator**
- The plan's action describes a branch for each of the three conventions. The owner chose longitude, so the right-ascension and `gfsep` minimum-separation branches were not written; the separation at the event is still taken with `vsep`. Choosing another convention later means regenerating the reference and the tests, as Task 1's context said.

**3. [Plan wording] Planet pairs landed in Task 2's commit**
- The finder scans every pair with one loop, and the generator writes both classes together, so the planet pair events, their reference and the validator's second class are in the Task 2 commit; Task 3 added their test class, the visibility proof and the docs.

**4. [Plan wording] Python is run without `-I`**
- The generator imports a sibling script, which Python's isolated mode cannot find. The docs say to run it by path.

**Total deviations:** 4 (1 test fix, 3 plan-wording). **Impact:** none changes an owner decision or a declared limit; no limit was widened.

## Known Stubs

None.

## Threat Flags

None beyond the plan's register. T-19-15 is mitigated as planned: coarse steps (3 hours and 1 day), refinement capped by `scan_refine`, work awaits between slices of 120 steps, and a test asserts a seven-night span costs under 1500 evaluations. The Horizons requests are geocentric for fixed bodies with a generic User-Agent, no site or coordinate. T-19-SC: no package was installed; the existing reference environment was used and the NAIF kernels matched their pinned hashes.

## Notes for later plans

- **Names and ids:** `Moon and Jupiter conjunction`, `Mars and Jupiter conjunction`; ids `conjunction-moon-jupiter-20260103T225425Z`. The Moon is always first, planets from Mercury outwards. No `detail` is set.
- **Geocentric, not topocentric:** the listed instant can differ from the view at a site by hours for the Moon (parallax up to about 1 degree). The row's viewing window is the 12 hours either side, rated through the common-window rule; a screen must not claim the pair looks closest at the listed instant from where the person stands.
- **Volume:** the reference holds 153 Moon pair conjunctions in 36 months (about 4 a month) and 43 planet pair ones, so a seven-night span typically holds about one. The Events lists (19-20, 19-21) should expect more rows than before.
- **Nearest to a limit:** the closest qualifying separation to its limit is Moon and Neptune 2027-04-06 at 4.98 degrees (outside the covered range); a time error of a minute moves the separation by under 0.003 degrees, so no listing flips from numerical noise.
- `scripts/ephemeris/README.md` still does not list the geometry generator (outside this plan's file list); the reproduction commands are in `docs/celestial-events.md`.
- UX-01 and UX-02 were not marked complete.

## Self-Check: PASSED

Created files exist (`conjunction_finder.dart`, `conjunction_finder_test.dart`, `conjunction_visibility_test.dart`); commits 5a6afd51, 872b2d00 and 46b3a3c5 are ancestors of HEAD.
