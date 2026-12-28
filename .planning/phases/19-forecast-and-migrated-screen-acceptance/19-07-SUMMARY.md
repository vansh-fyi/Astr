---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "07"
subsystem: events-engine
tags: [dart, ephemeris, events, usno, moon-phases, seasons]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: SolarSystemGeometry and scan_refine.dart (19-30), ICelestialEventSource and CelestialEvent (19-04), the DE442s chain
provides:
  - "EventFinder contract, findCrossings (bounded slices, epoch-anchored grid), eventIdInstant, EventFinderException"
  - "JplEventSource with declared coverage (2000-01-01 to LeapSeconds.verifiedUntil) and distinct unsupported, empty and failure outcomes; defaultEventFinders"
  - "MoonPhaseFinder (informational, OQ-4A) and SeasonFinder (equinox, solstice)"
  - "docs/data/events-usno-moon-seasons.json: USNO reference times with provenance and the 90 s tolerance declared before comparison"
  - "SolarSystemGeometry aberrated option (apparent direction)"
affects: [19-08 and later event finder plans (register in defaultEventFinders), Home and Forecast event lists]

commits: 5
plan_head_before: 871c7993f066133e8ccded5bbc4b2c22ad40b6e5
plan_head_after: 1858fc90c5fe30e108f1793b6c325a304aa9e4af

actuals:
  tokens: 22300
  tasks: 3
  commits: 5

tech-stack:
  added: []
  patterns:
    - "Finders scan on a grid anchored to the Unix epoch so a crossing refines to the same instant (and id) whatever span asked"
    - "Scan work runs on the main isolate in 120-step slices that await a zero-length delay between slices"
    - "Independent reference fixture: stdlib fetch script, raw bodies beside SHA-256, tolerance declared in the script before any comparison, offline --check"

key-files:
  created:
    - lib/features/events/data/event_finder.dart
    - lib/features/events/data/jpl_event_source.dart
    - lib/features/events/data/finders/moon_phase_finder.dart
    - lib/features/events/data/finders/season_finder.dart
    - scripts/ephemeris/fetch_usno_event_reference.py
    - scripts/ephemeris/validate_events_astronomical.dart
    - docs/data/events-usno-moon-seasons.json
    - test/features/events/data/moon_phase_finder_test.dart
    - test/features/events/data/season_finder_test.dart
    - test/features/events/data/jpl_event_source_test.dart
  modified:
    - lib/core/engine/ephemeris/solar_system_geometry.dart
    - test/core/engine/ephemeris/solar_system_geometry_test.dart
    - docs/celestial-events.md
    - docs/astronomy-replacement.md
    - .gitignore
    - .planning/phases/19-forecast-and-migrated-screen-acceptance/19-OWNER-DECISIONS.md

key-decisions:
  - "OQ-4A (owner, 2026-12-28): Moon phases are informational, time only. Recorded in 19-OWNER-DECISIONS.md."
  - "Phase and season times use the apparent longitude (annual aberration applied). The USNO reference exposed that the geometric elongation misses by up to 130 s (Full Moon) and 517 s (seasons); the tolerance was not widened, the geometry was corrected."
  - "SolarSystemGeometry gains an optional aberrated flag (default false); getMoonPhaseInfo keeps its geometric elongation and is untouched."
  - "Events before the covered range are reported as EventsDateUnsupported(earthRotation); after it, utcTai; a kernel gap, kernel."

requirements-completed: []  # UX-01 and UX-02 stay open: this plan is the first slice of the event engine, no screen changes

duration: about 1 h
completed: 2026-12-28
---

# Phase 19 Plan 07: First slice of the on-device event engine Summary

**Moon phases, equinoxes and solstices are now found on the JPL DE442s chain through `JplEventSource`, and agree with independent USNO times to 41.3 s, 18.8 s and 30.4 s at most against a declared 90 s tolerance.**

## What was built

1. **Owner decision (Task 1).** The owner chose `informational` for OQ-4A. Row appended to `19-OWNER-DECISIONS.md`. A Moon phase is built with `CelestialEvent.informational`: no window, no rating. Equinoxes and solstices are informational in both options.
2. **Finder contract and source (Task 2).** `EventFinder` declares types, kind, `windowMargin` and `find`. `findCrossings` scans in 120-step slices, awaits a zero-length delay between slices, brackets with `findRoots` and refines with `refineRoot` to 0.5 s, sampling the quantity once per grid instant however many targets there are. `JplEventSource` declares coverage as the union of the finders' types over 2000-01-01 to `LeapSeconds.verifiedUntil`, widens each finder's span by its margin, applies the half-open overlap rule, sorts, and returns `EventsDateUnsupported`, `EventsComputed` (possibly empty) or `EventsFailure` as distinct values.
3. **Fixture and validator (Task 2).** `fetch_usno_event_reference.py` is stdlib only and sends a year and nothing else. It records URL, retrieval instant, byte count and SHA-256 per response, keeps each raw body in the file, declares `TOLERANCE_SECONDS = 90` before any comparison, exits non-zero on any error, and has an offline `--check`. `validate_events_astronomical.dart` loads the kernel and fixture and exits non-zero beyond the declared tolerance.
4. **Seasons, tests and docs (Task 3).** `SeasonFinder` scans the Sun's apparent longitude daily. `season_finder_test.dart` pins four per year in order and every reference inside coverage within tolerance. `docs/celestial-events.md` gained a "Finding events" section (types, coverage, the three non-answers, overlap rule and identity, conventions, reference with hashes and result, rights); `docs/astronomy-replacement.md` links to it.

## Validator output (real)

`dart run scripts/ephemeris/validate_events_astronomical.dart assets/ephemeris/de442s.bsp docs/data/events-usno-moon-seasons.json`, exit 0:

```
Moon phases: compared 74, largest difference 41.3 s (First Quarter 2026-10-18 16:12:00.000Z), 75 references outside coverage not compared
Equinoxes: compared 3, largest difference 18.8 s (March Equinox 2027-03-20 20:25:00.000Z), 3 references outside coverage not compared
Solstices: compared 3, largest difference 30.4 s (June Solstice 2026-06-21 08:24:00.000Z), 3 references outside coverage not compared
```

USNO publishes minute-resolution UT1 times, so each reference carries up to 30 s of rounding; the agreement is with another program's computation of the same definition, not an accuracy claim against the sky. References from 2027-07-01 on (the rest of 2027 and all of 2028) are outside the declared coverage and are not compared; the source reports them `EventsDateUnsupported`. Events from 2000 to 2025 are produced by the same code but have no reference in the fixture.

## Verification (real results)

- `python3 scripts/ephemeris/fetch_usno_event_reference.py --check docs/data/events-usno-moon-seasons.json`: `OK: 6 responses, 149 phases, 12 season events, tolerance 90 s`. A copy with a changed byte count failed with a non-zero exit, as intended.
- `flutter analyze lib/features/events`, plus the new tests, the validator and `solar_system_geometry.dart`: No issues found.
- `flutter test --no-pub test/features/events test/features/astronomy test/core/engine/ephemeris`: 359 tests, All tests passed. This includes `jpl_astro_engine_test.dart` (no commit in this plan touches it, so `getMoonPhaseInfo` is guarded unchanged), `scan_refine_test.dart` and the ephemeris boundary test that forbids Swiss Ephemeris.
- `rg -n "SolarSystemGeometry" lib/features/events/data/finders/moon_phase_finder.dart` returns matches; `rg -n "equinox|solstice" lib/features/events/data/jpl_event_source.dart` returns the doc comment naming the registered types.

Not run: no simulator or device run (no screen changed); no frame-budget measurement of the scan on a phone (Phase 20, as the plan states). The scan of 27 years of phases and seasons took about 2 s in the Dart VM validator; that is a desktop figure, not a phone figure.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] The geometric elongation and longitude miss the USNO reference**
- **Found during:** Task 2, first validator run, before any tolerance question arose.
- **Issue:** Using `getMoonPhaseInfo`'s elongation and the Sun's light-time corrected longitude gave 9 of 74 phases outside 90 s (all Full Moons, up to 129 s) and all six seasons off by 477 to 517 s. Cause: annual aberration. The Sun's position without it is the geometric one (20.5 arcsec, about 8 minutes at an equinox), and the Moon and Sun are displaced in opposite senses at Full Moon (41 arcsec, 80 to 130 s). USNO publishes apparent times, which is the convention the plan names for the seasons.
- **Fix:** Added an optional `aberrated` flag (default false) to `SolarSystemGeometry.at` and `atUtc`, applying the existing `stellarAberration` with the Earth's barycentric velocity to the ecliptic angles only. The finders use it. Default callers, including `JplAstroEngine`, are byte for byte unchanged. The tolerance was not changed.
- **Files modified:** `lib/core/engine/ephemeris/solar_system_geometry.dart`, `test/core/engine/ephemeris/solar_system_geometry_test.dart` (three new tests: distances and phase angle unchanged, the Sun moves by 20.5 arcsec within the eccentricity, the Moon moves with opposite sign at Full Moon)
- **Commit:** 1aac9bec

**2. [Rule 3 - Blocking] The fixture is ignored by `.gitignore`**
- **Found during:** Task 2 commit. `docs/data/*` is ignored except for a whitelist.
- **Fix:** Added `!docs/data/events-usno-moon-seasons.json` to `.gitignore`.
- **Commit:** 28fa81ac

**3. [Rule 3 - Blocking] The validator cannot import `JplEventSource`**
- **Issue:** `dart run` cannot compile the source (it reaches `BundledKernel`, which imports Flutter). The existing validators import only pure core files.
- **Fix:** The validator drives the finders directly with the source's declared start (2000-01-01) and `LeapSeconds.verifiedUntil`. The source itself is covered by `jpl_event_source_test.dart`.

**4. [Plan wording] Fixture fetched once for both types; Task 2 and Task 3 commit boundaries**
- The plan has Task 2 fetch the Moon phases and Task 3 extend the script and fixture with the seasons by a second run. One write-mode run (one retrieval instant, one set of hashes) fetched all six responses, and `SeasonFinder` was registered in `defaultEventFinders` in the same commit as the source because the source's tests and coverage need it. Commit 28fa81ac therefore holds the season finder and the fetch of both types; the Task 3 commit holds `season_finder_test.dart` and the documents. Nothing in the plan's done criteria is missed by this.

**5. [Plan wording] The rateable-window source test**
- The plan's source test ("a full Moon 6 hours before the span start ... is returned while one 13 hours before is not, when OQ-4A recorded rateable") applies only if the answer were rateable. The answer is informational, so the overlap rule is pinned with fake finders of the instant-with-window kind (6 hours returned, 13 hours not, a window ending exactly at the start not), and with the real Moon finder an informational phase 1 hour before the span is not returned.

None of the deviations changes a decision the owner made.

## Known Stubs

None. No placeholder values or empty data sources in the files created.

## Threat Flags

None beyond the plan's register. T-19-12 is mitigated as planned: fixed public URLs, a year and nothing else is sent, every response is hashed and stored, the script exits non-zero on any error, and the tolerance is declared before comparison. T-19-SC: no package was installed.

## Notes for later plans

- `kEventVisibilityRules` still maps `EventType.moonPhase` to `CompositeObjectEventRule`. It is not reached for an informational event, because `evaluate` returns the informational result when the event is not rateable. A later plan can drop the entry; it is outside this plan's files and was left alone.
- A finder only reports events whose occurrence lies inside the covered range, so an event just beyond 2027-07-01 whose window reaches in is not listed. Irrelevant for informational types; a later window-kind finder must decide how to treat it.
- The USNO fixture holds 2028 times so the source's unsupported answer past 2027-07-01 can be shown against real dates; extending the supported range (19-09) means they can start being compared.

## Self-Check: PASSED

Created files exist (event_finder.dart, jpl_event_source.dart, both finders, fetch script, validator, fixture, three tests); commits 36b45c7b, 1aac9bec, 28fa81ac, b834d2ea and 1858fc90 are ancestors of HEAD.
