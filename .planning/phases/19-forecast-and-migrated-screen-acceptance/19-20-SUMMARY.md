---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "20"
subsystem: event-engine
tags: [dart, python, events, lunar-eclipse, cspice, reference-fixture, nasa-catalogue, docs]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: scan_refine and findCrossings (19-30), the event visibility rules and registry (19-14), the geometry reference pattern (19-11, 19-17)
provides:
  - "LunarEclipseFinder (EventType.lunarEclipse, bounded) registered in defaultEventFinders(): P1, U1, U2, U3, U4, P4 and greatest eclipse under the NASA catalogue's Danjon convention; LunarEclipseFinder.findEclipses returns every contact, eventFor builds the event"
  - "EclipseVisibilityRule, registered for lunarEclipse: rated on the observable share of the fixed contact interval, with kEclipseMinAltitudeDegrees and the four tier shares as labelled proposals"
  - "CatalogueVisibilityClassification.projected: an additive factory so a rule can supply its own answer in the shared CatalogueVisibility words"
  - "kOccurrenceNightOnlyTypes: a lunar eclipse is listed under its greatest-eclipse night only (OQ-4C)"
  - "docs/data/events-eclipse-reference.json, generate_event_eclipse_reference.py, validate_events_eclipse.dart: an independent CSPICE reference with declared limits and the NASA catalogue cross-check"
  - "docs/celestial-events.md section Lunar eclipses; owner rows OQ-6 and OQ-4C"
affects: [19-21, Home events of today, Forecast upcoming events]

commits: 5
plan_head_before: cecc1ec8b71af51ca179179fc50002dfeea49680
plan_head_after: 978e3e23fc2e4880e2ff1ce475a570b23a569bc9

actuals:
  tokens: 30500   # chars/4 over the added lines, excluding the generated reference JSON (571 lines) and the website mirror
  tasks: 3
  commits: 5

key-files:
  created:
    - lib/features/events/data/finders/lunar_eclipse_finder.dart
    - lib/features/events/domain/logic/eclipse_visibility_rule.dart
    - scripts/ephemeris/generate_event_eclipse_reference.py
    - scripts/ephemeris/validate_events_eclipse.dart
    - docs/data/events-eclipse-reference.json
    - test/features/events/data/lunar_eclipse_finder_test.dart
    - test/features/events/domain/eclipse_visibility_rule_test.dart
  modified:
    - lib/features/events/data/jpl_event_source.dart
    - lib/features/events/domain/logic/event_visibility_rules.dart
    - lib/features/events/domain/logic/event_ownership.dart
    - lib/features/catalog/domain/services/catalogue_visibility.dart
    - docs/celestial-events.md
    - test/features/events/data/jpl_event_source_test.dart
    - test/features/events/domain/event_ownership_test.dart
    - website/content/source/lib/features/catalog/domain/services/catalogue_visibility.dart
    - .planning/phases/19-forecast-and-migrated-screen-acceptance/19-OWNER-DECISIONS.md

key-decisions:
  - "OQ-6 (owner): match the NASA GSFC Five Millennium Catalog of Lunar Eclipses: Danjon's enlargement Rp = 1.01 Pm + Ss + Ps, Ru = 1.01 Pm - Ss + Ps, k = 0.2724880, contacts as tangencies, greatest eclipse at the Moon centre's minimum distance from the axis. Accepted proposals: Moon at least 5 degrees up, shares 90, 60, 30, 10 percent."
  - "OQ-4C (owner): greatest-night. An eclipse straddling two nights is listed under its greatest-eclipse night only, implemented in the ownership function, not by narrowing the event's window."
  - "The catalogue publishes no numeric Sun radius or Earth radius. They are the pinned NAIF pck00011.tpc values (695700 km, 6378.1366 km), read back by the generator; the effect is at most 2.7 s on an ordinary eclipse (32.6 s on the grazing 2027-07-18 one), measured and recorded."
  - "The shadow axis uses the Sun's apparent direction (light time and annual aberration), the Moon geometric. Without the 20.5 arcsec the catalogue's contacts are 38 s off; with it they agree within 2.6 s (greatest) and 6.4 s (implied contacts)."
  - "The catalogue's greatest eclipse is compared on the uniform dynamical scale, not on its extrapolated delta T (75 s against about 69 s), so 6 s of time-scale extrapolation is not mistaken for geometry."

requirements-completed: []  # UX-02 stays open: this plan adds an event type and its rating to the engine; the Home and Forecast screens that list it are accepted by later plans

completed: 2026-12-28
---

# Phase 19 Plan 20: Lunar eclipses Summary

**Lunar eclipses with all six contacts found on the JPL chain under the NASA catalogue's Danjon convention (owner decisions OQ-6 and OQ-4C), within 0.07 s of an independent CSPICE reference and within 2.6 s (greatest eclipse) of the published catalogue, rated on the observable share of the fixed contact interval and listed under the greatest-eclipse night only.**

## What was built

- **Task 1 (owner decision), 2b27e006.** The orchestrator put OQ-6 and OQ-4C to the owner: `nasa-convention` with `greatest-night`, the labelled proposals accepted. Rows OQ-6 and OQ-4C are in `19-OWNER-DECISIONS.md`; OQ-6 records the constants read from the catalogue and which ones the catalogue does not publish.
- **Task 2 (tracer), 37b13042.** `LunarEclipseFinder` finds every full moon with the Moon-phase scan, then the instant of greatest eclipse (golden-section search on the Moon centre's angular distance from the shadow axis) and each contact by bisection on the margin between that distance and the shadow radii, all to 0.1 s; the event is bounded (occurrence at greatest eclipse, window U1 to U4, or P1 to P4 for a penumbral eclipse, the Moon the one target) and registered in `defaultEventFinders()` with a 3 hour window margin. `generate_event_eclipse_reference.py` is a separate code path (CSPICE `spkezr`, numpy, derivative-sign search for greatest eclipse, an outward walk then bisection for contacts); limits (10 s, 180 s, 120 s, 0.01) are written first. It reads the NASA catalogue pages, pins each by SHA-256, reads the credit line from the live copyright page, records the published rows for 2026 to 2028 and recomputes every contact under Chauvenet's enlargement and a different Sun radius to record how far a convention moves them. `validate_events_eclipse.dart` compares finder, reference and catalogue. The tracer gate (interactive, end-of-phase mode, automated-only verify) re-ran analyze, tests and the validator end to end after the commit and passed.
- **Task 3, d77101f9 and 77d13c18.** `EclipseVisibilityRule` rates the part of the contact interval that is inside the night and has the Moon at least 5 degrees up, against the whole interval (90, 60, 30, 10 percent for Excellent to Poor, else Very poor), with the scorer's own usable cloud limit when a forecast covers every observable hour (Too cloudy only then) and the clear tier with clouds not included when it does not. The result is a shared `CatalogueVisibility` inside the shared science object; no word is typed and no scorer constant added. `kOccurrenceNightOnlyTypes` makes `eventFramesOf` return the occurrence frame only for a lunar eclipse. `docs/celestial-events.md` gained the section Lunar eclipses.
- **Website mirror, 978e3e23.** `catalogue_visibility.dart` is in the website source manifest, so `npm run sync` copied it (`npm run check` exits 0).

## Verification (real results)

- `flutter analyze lib/features/events test/features/events lib/features/catalog/domain/services`: No issues found.
- `flutter test --no-pub test/features/events test/features/catalog/domain`: 607 tests, all passed. Whole project `flutter test --no-pub`: 4412 passed, 44 skipped, 1 failed: `input_recovery_provider_test` ("weather that failed offline recovers by itself when the connection returns"), the known flaky test, not touched by this plan. No other flaky name.
- `dart run scripts/ephemeris/validate_events_eclipse.dart assets/ephemeris/de442s.bsp docs/data/events-eclipse-reference.json`, exit 0, kernel `54d97562...323c`:

| Comparison | Compared | Largest difference | Limit |
| --- | --- | --- | --- |
| Finder against CSPICE, greatest eclipse | 8 | 0.04 s | 10 s |
| Finder against CSPICE, any contact | 8 | 0.07 s (P4, 2028-12-31) | 10 s |
| Catalogue, greatest eclipse | 8 | 2.6 s (2027-08-17) | 120 s |
| Catalogue, implied contacts | 8 | 62.8 s (2027-07-18 grazing eclipse), about 6.4 s for the other 7 | 180 s |
| Catalogue, magnitudes | 8 | 0.0004 | 0.01 |

  The fixture holds 8 eclipses from 2026-01-01 to 2028-12-31 (2 total, 3 partial, 3 penumbral); 3 are inside the source's coverage (to 2027-07-01) and the other 5 are compared as a check of the algorithm only. None missing or extra; every type agrees with the reference and with the catalogue.
- The NASA pages were read live on 2026-12-28 and matched their pins: `shadow.html` 18980 bytes `95b466d6...841f`, `figure.html` 23211 bytes `550e5238...5430`, `LEcatkey.html` 12756 bytes `84013fdc...08b4`, `LE2001-2100.html` 78017 bytes `0f640913...2792`; the catalogue PDF (14477450 bytes, `c21e3d13...fee60`) was read with `pdftotext` and states `k=0.2724880` (`--catalogue-pdf`, `verifiedThisRun: true`). The NAIF `naif0012.tls` and `pck00011.tpc` matched their pinned digests before the generator accepted them.
- Convention sensitivity (fixture `conventionSensitivity`): under Chauvenet's 1/50 enlargement every contact of the 7 ordinary eclipses moves by 94 to 171 s at most per eclipse (umbral contacts by up to 70 s) and the grazing eclipse's penumbral contacts by 21 minutes; under the Sun radius 696000 km the ordinary eclipses move by at most 2.7 s. No classification changes in either case.
- Cost: `LunarEclipseFinder.findEclipses` over a seven-day span took 19 ms (one eclipse, first call) and 2 to 4 ms (no eclipse, or warm) on the macOS Dart VM; this is not a phone measurement (Phase 20).
- Not run: no simulator or device (no screen changed); no whole-project analyze (only the touched trees; the whole-tree analyze reports 88 pre-existing infos in `lib/features/catalog`); no comparison with an observation or a second ephemeris; no comparison after 2027-07-01 inside the app; no local circumstances (a site's contact times); the website `npm run check` was run (exit 0) but no website page was changed beyond the mirror. The agreement is model comparison on one kernel and one convention, not an observation of the sky. No Swiss Ephemeris involved.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] The scorer's classification had no way to carry a rule's own answer**
- **Found during:** Task 3. The plan says the rule builds a `CatalogueVisibility` and wraps it in the shared science object, but `CatalogueVisibilityScience.classified` needs a `CatalogueVisibilityClassification`, whose constructor and layers are private to `catalogue_visibility.dart`. A row's words (`projectCatalogueVisibility`) read the science, not the visibility alone, so an eclipse could not be worded without it.
- **Fix:** an additive factory `CatalogueVisibilityClassification.projected({nightStart, nightEnd, projection})`; `at()` returns the projection when one is set. `classify`, the thresholds and the three-implementation vectors are untouched; the whole catalog suite (1515 tests) passes.
- **Files modified:** `lib/features/catalog/domain/services/catalogue_visibility.dart`, its website mirror. Both are outside the plan's `files_modified`.
- **Commits:** d77101f9, 978e3e23.

**2. [Rule 3 - Blocking] OQ-4C is implemented in the ownership function, not by the finder's window**
- The plan says to "set the finder's declared allowed window accordingly". The window must stay the whole contact interval for the rating's denominator and for the "bounded" kind, so greatest-night is a type rule in `eventFramesOf` (`kOccurrenceNightOnlyTypes`), which also makes `eventsOwnedBy(includeOverlap: true)` skip the overlap frames for a lunar eclipse. Files outside the plan list: `lib/features/events/domain/logic/event_ownership.dart` and its test.
- **Commit:** d77101f9.

**3. [Plan wording] Contacts are catalogue-implied, not published**
- The plan says the catalogue "supplies published times for contacts". It lists the time of greatest eclipse and the durations of the penumbral, partial and total phases, not contact clock times. The cross-check derives contacts as greatest minus and plus half each duration, which assumes symmetry (the reference's own asymmetry is 0.3 to 8.2 s per eclipse) and is stated as such.

**4. [Plan wording] The credit line differs from the plan's**
- The plan names "Eclipse Predictions by Fred Espenak, NASA/GSFC Emeritus". The live copyright page (dated 2016 Aug 27) asks for "Eclipse map/figure/table/predictions courtesy of Fred Espenak, NASA/Goddard Space Flight Center, from eclipse.gsfc.nasa.gov." and the catalogue key page carries an older "Eclipse Predictions by Fred Espenak and Jean Meeus (NASA's GSFC)". The fixture and the docs use the live line and note the other.

**5. [Plan wording] Sun radius**
- The owner's answer said the Sun radius and the Moon-to-Earth ratio come from the NASA convention. The catalogue pages and publication state the Moon-to-Earth ratio (`k = 0.2724880`) but publish no numeric Sun radius or Earth radius (their formulas use angles). They are the pinned NAIF `pck00011.tpc` values, the effect of the choice is measured (at most 2.7 s on an ordinary eclipse), and the owner row says so. See "Notes for later plans".

**6. [Plan wording] The like-for-like validator compares every eclipse in the fixture span, not only those inside coverage**
- Only 3 of the 8 eclipses are inside the source's coverage, so the 5 later ones are compared as an algorithm check and counted separately; the test file compares only the 3 inside coverage.

**7. [Rule 1 - Test] Scripted altitudes in my own tests**
- The first run of `eclipse_visibility_rule_test.dart` had three script mistakes (whole-second altitude steps off by under a second, a share written the wrong way round, and an assertion on `visibility` of a no-opportunity result, which carries no science by design); fixed in the test, no rule change.

**Total deviations:** 7 (2 blocking fixes outside the file list, 1 test fix, 4 plan wording). **Impact:** none changes an owner decision or a declared limit; no limit was widened.

## Known Stubs

None.

## Threat Flags

None beyond the plan's register. T-19-16 mitigated as planned: the credit line is read from the live copyright page on the fetch date and stored with its digest, each page is pinned and a mismatch turns the published section into `not run`, and the values are stored as facts. T-19-SC: no package was installed; the existing reference environment (spiceypy 8.2.0, numpy 2.5.4, pyerfa 2.0.1.5) was used. The only network requests were to `eclipse.gsfc.nasa.gov` and `naif.jpl.nasa.gov`, both named by the plan, with a generic User-Agent and no site, coordinate or identifier.

## Notes for later plans

- **19-21 (solar eclipses):** reuse `LunarEclipseFinder.earthEquatorialRadiusKm` (6378.1366) and `sunRadiusKm` (695700) and the Moon's `moonRadiusEarthRadii` (0.2724880). The Sun radius is the open point: the NASA catalogue does not publish one, so if the owner wants Espenak's own value (the solar canon is likely to state 696000 km, not read here) the effect on a lunar eclipse is at most 2.7 s, and the constant is in one place.
- **Provider gaps (not changed, outside the plan):** `event_visibility_provider.dart` returns `noNight` for polar day and requires a ready sky set before it reaches any rule, so a lunar eclipse also reads Weather or sky unavailable when only the Zone or hourly sky fails, although the rule itself needs no sky. If that matters for Home and Forecast, the provider can skip the sky for a type that needs none.
- **Row words:** the eclipse row reads "Excellent/Good/... from hh:mm" or "until hh:mm" through `projectCatalogueVisibility`; the detail-card guidance text (`Magnitude null`) would be wrong for an eclipse, but no event screen shows the guidance card today. No row, glyph or screen was changed or looked at.
- **Volume:** 8 eclipses in 36 months, so a seven-night span rarely holds one; the existing `eventGlyph` already maps `lunarEclipse` to `moon2`.
- `scripts/ephemeris/README.md` still does not list the geometry or the eclipse generator (outside this plan's file list); the reproduction commands are in `docs/celestial-events.md`.
- UX-01 and UX-02 were not marked complete.

## Self-Check: PASSED

Created files exist (`lunar_eclipse_finder.dart`, `eclipse_visibility_rule.dart`, `generate_event_eclipse_reference.py`, `validate_events_eclipse.dart`, `events-eclipse-reference.json`, `lunar_eclipse_finder_test.dart`, `eclipse_visibility_rule_test.dart`); commits 2b27e006, 37b13042, d77101f9, 77d13c18 and 978e3e23 are ancestors of HEAD.
