---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "11"
subsystem: events-engine
tags: [dart, ephemeris, events, oppositions, greatest-elongation, cspice, horizons]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: EventFinder, findCrossings, scan_refine.dart, JplEventSource and defaultEventFinders (19-07), SolarSystemGeometry (19-30), the verified CSPICE environment (19-03)
provides:
  - "OppositionFinder: Mars, Jupiter, Saturn, Uranus, Neptune, Pluto at opposition (instantWindow, planet target)"
  - "GreatestElongationFinder: Mercury and Venus at greatest eastern or western elongation (instantWindow, planet target)"
  - "scripts/ephemeris/generate_event_geometry_reference.py: CSPICE reference (spkezr longitudes, gfsep elongation maxima) with limits declared first, plus a Horizons spot check that records not run on failure"
  - "docs/data/events-geometry-reference.json: 16 oppositions, 23 elongations, kernel hashes, limits, spot check"
  - "scripts/ephemeris/validate_events_geometry.dart: largest difference per type, non-zero exit on a miss, extra or limit breach"
affects: [19-conjunction and eclipse event plans (extend the generator), Home and Forecast event lists]

commits: 2
plan_head_before: 79b027f104a3192c664c307f292381efbc9f1fa8
plan_head_after: 968db3e8cfe699d1026509717703fdd42ecfb606

actuals:
  tokens: 20300
  tasks: 2
  commits: 2

tech-stack:
  added: []
  patterns:
    - "Finders reuse findCrossings (oppositions) or an epoch-anchored daily local-maximum scan with refineExtremum (elongations); both give the same instant and id whatever span asked"
    - "Reference generator declares its limits first in the output, then compares; a different-convention spot check has its own limit and subtracts the estimator's own bias"

key-files:
  created:
    - lib/features/events/data/finders/opposition_finder.dart
    - lib/features/events/data/finders/elongation_finder.dart
    - scripts/ephemeris/generate_event_geometry_reference.py
    - scripts/ephemeris/validate_events_geometry.dart
    - docs/data/events-geometry-reference.json
    - test/features/events/data/opposition_finder_test.dart
    - test/features/events/data/elongation_finder_test.dart
  modified:
    - lib/features/events/data/jpl_event_source.dart
    - test/features/events/data/jpl_event_source_test.dart
    - docs/celestial-events.md
    - .gitignore

key-decisions:
  - "Oppositions use light-time-only longitudes without aberration, the convention of the CSPICE reference; the difference to a published (apparent) time is measured by the Horizons spot check, not removed."
  - "The Horizons comparison is Horizons-estimate minus CSPICE-estimate from one quadratic fit at the same instants, so the estimator's own bias (190 s for the flat Mercury maximum) is not counted as a convention difference."
  - "Reference events after the source's coverage end (2027-07-01) are kept in the fixture and counted, not compared."

requirements-completed: []  # UX-01 and UX-02 stay open: engine slice only, no screen changes

duration: about 45 min
completed: 2026-12-28
---

# Phase 19 Plan 11: Oppositions and greatest elongations Summary

**The JPL event source now finds oppositions of the six outer bodies and greatest elongations of Mercury and Venus; against an independent CSPICE reference on the same kernel they agree to 15.6 s (limit 60 s) and 0.2 s (limit 120 s), and a JPL Horizons spot check shows the aberration-convention difference at 12 to 14 minutes for oppositions (limit 1800 s).**

## What was built

1. **Oppositions (Task 1, tracer).** `OppositionFinder` scans the planet's ecliptic longitude of date minus the Sun's with `SolarSystemGeometry` at daily steps, targets 180 degrees through `findCrossings`, refines to 0.5 s and names events `<Planet> at opposition`. Mars to Pluto use the DE442s system barycentres (NAIF 4 to 9). It is registered in `defaultEventFinders`. The CSPICE generator, the validator, the reference file and the tests were produced on this slice before anything was added.
2. **Greatest elongations (Task 2).** `GreatestElongationFinder` scans the Sun-planet angle daily on an epoch-anchored grid, takes each sample larger than both neighbours as a bracket, refines with `refineExtremum` and names events `<Planet> at greatest eastern|western elongation` (side from the sign of planet minus Sun longitude). Mercury and Venus use NAIF 199 and 299. Registered in `defaultEventFinders`.
3. **Reference.** The generator brackets oppositions from hourly CSPICE samples (`spkezr`, ECLIPJ2000, observer EARTH, `LT`) and bisects to 0.1 s; elongation maxima come from `gfsep` `LOCMAX`, each checked against the separation an hour either side. The limits block (60 s, 120 s, 1800 s) is the first key of the file. Kernels are pinned by SHA-256 through the existing `require_pinned`; no package was installed.
4. **Horizons spot check.** Two events of each type (Mars and Jupiter oppositions, Mercury and Venus elongations), geocentre `500@399`, quantity 31, 10 minute steps, planet and Sun separately; each request's URL, retrieval time, byte count and SHA-256 (response and data block) are in the fixture. Failure or missing columns would write `not run` with a reason.
5. **Documentation.** `docs/celestial-events.md` gained the two types, their conventions, the limits and reasons, the result tables, the convention difference, the barycentre bound and the reproduction commands.

## Verification (real results)

`dart run scripts/ephemeris/validate_events_geometry.dart assets/ephemeris/de442s.bsp docs/data/events-geometry-reference.json`, exit 0:

```
Horizons spot check: Mars opposition 2027-02-19T15:38:51.600Z differs by 723.5 s (limit 1800 s)
Horizons spot check: Jupiter opposition 2026-01-10T08:27:42.643Z differs by 867.0 s (limit 1800 s)
Horizons spot check: Mercury elongation 2026-02-19T17:41:08.629Z differs by 0.0 s (limit 1800 s)
Horizons spot check: Venus elongation 2026-08-15T06:31:47.029Z differs by -13.4 s (limit 1800 s)
Oppositions: compared 7, largest difference 15.6 s (Mars 2027-02-19 15:38:51.600Z), 9 references outside coverage not compared
Greatest elongations: compared 11, largest difference 0.2 s (Mercury western 2026-11-20 23:31:17.579Z), 12 references outside coverage not compared
```

- `flutter analyze lib/features/events test/features/events`: No issues found.
- `flutter test --no-pub test/features/events` (157 tests, includes the new opposition and elongation suites and the updated source suite): All tests passed.
- Timing in the VM test runner (a desktop figure, not a phone figure): the whole 2000 to 2027-07-01 span took 0.9 s for oppositions and 0.5 s for elongations; a one month span, 4 ms for both.
- Offline regeneration (`--no-spot-check`) gives byte-identical `oppositions`, `elongations`, `kernels`, `limits`, `reference` and `targets` sections to the committed file; only `horizonsSpotCheck` differs.
- The 15.6 s opposition difference is the ecliptic frame (of date in the app, ECLIPJ2000 in the reference) acting on a planet off the ecliptic: an ad hoc recomputation with ERFA's precession-nutation matrices in the reference environment gave 15.5 s for the Mars opposition. That check was not kept in the repository.

Not run: no simulator or device (no screen changed); no frame-budget measurement on a phone (Phase 20); no comparison of events after 2027-07-01 (outside the declared coverage, kept in the fixture and counted); the Horizons spot check covers four events, not a sweep, and the Horizons response header carries the request time so the whole-response hash is not repeatable (the data block hash is). No Swiss Ephemeris involved.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] The reference file is ignored by `.gitignore`**
- **Found during:** Task 1 commit (`docs/data/*` is ignored except for a whitelist, the same as in 19-07).
- **Fix:** Added `!docs/data/events-geometry-reference.json` to `.gitignore`.
- **Files modified:** `.gitignore`
- **Commit:** 94a25b51

**2. [Rule 1 - Plan statement] "Negligible" barycentre offset**
- **Found during:** documenting Task 2. The plan says the Mars to Pluto system-barycentre offset is "bounded below 60 arcseconds, negligible for event timing". 60 arcsec is only the declared target; the measured bound in `docs/data/barycentre-offset-bound.json` is at most 0.12 arcsec, which at an opposition is about 3 seconds of time. The docs and the finder comment state that number rather than "negligible".

**3. [Rule 1 - Test] Registered-finders source test expected only the Moon and the seasons**
- **Found during:** Task 1. Neptune's opposition (2026-09-26) falls in the span `2026-09-18` to `28` that `jpl_event_source_test.dart` pins, and the declared coverage test listed three types. Both tests were updated to the new registered set; no behaviour was changed.

**4. [Plan wording] Generator inputs and the spot-check estimator**
- The generator takes the kernel, the leap-seconds kernel and the constants kernel (three pinned NAIF files), not the Earth-orientation kernel the topocentric generators also load: no Earth rotation is involved in a geocentric longitude. The Horizons event time is estimated from the 10 minute rows by a quadratic fit and compared with the same fit applied to CSPICE rows, so only the convention difference is judged against 1800 s. This is stated in the docs.

**Total deviations:** 4 (1 blocking, 2 plan-statement corrections, 1 plan wording). **Impact:** none changes an owner decision or a declared limit; no limit was widened.

## Known Stubs

None.

## Threat Flags

None beyond the plan's register. T-19-14 is mitigated as planned: every Horizons request is geocentric for a fixed planet and the Sun, no site or coordinate is sent, the User-Agent is generic, each response is recorded with URL, retrieval date and SHA-256, and a failed request writes `not run`. T-19-SC: no package was installed (the existing venv was used; NAIF kernels were fetched and matched their pinned SHA-256 before use).

## Notes for later plans

- **Coverage edge:** a finder reports only events whose occurrence is inside the covered range. For an instantWindow type, an opposition or elongation within 12 hours after 2027-07-01 whose window reaches in is not listed (documented in `docs/celestial-events.md`).
- **Extending the generator:** the conjunction and eclipse plans can add sections to `generate_event_geometry_reference.py` and `validate_events_geometry.dart`; the `limits` block must stay first and be declared before comparison. `lonlat`, `bisect`, `parse_utc` and the spot-check helpers are reusable.
- `scripts/ephemeris/README.md` does not yet list the new generator (outside this plan's file list); the reproduction commands are in `docs/celestial-events.md`.
- Rating: the registry already maps oppositions and elongations to the composite object rule; this plan did not change it, and no rating was exercised here.

## Self-Check: PASSED

Created files exist (both finders, generator, validator, fixture, two test files); commits 94a25b51 and 968db3e8 are ancestors of HEAD.
