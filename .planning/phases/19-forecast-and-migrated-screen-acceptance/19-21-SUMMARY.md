---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "21"
subsystem: event-engine
tags: [dart, python, events, solar-eclipse, gamma, reference-fixture, nasa-catalogue, usno]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: LunarEclipseFinder constants and the OQ-6 record (19-20), the eclipse reference generator and validator (19-20), scan_refine and findCrossings (19-30), MoonPhaseFinder new-moon scan (19-04)
provides:
  - "SolarEclipseFinder (EventType.solarEclipse, bounded), NOT registered in defaultEventFinders(): finds every new moon's shadow-axis geometry, gamma (signed), penumbral and umbral radii at the fundamental plane, greatest eclipse at minimum gamma, kind partial/annular/total/hybrid, and the global span of the penumbra on Earth; findEclipses returns SolarEclipse values, eventFor builds the event (Sun target)"
  - "docs/data/events-eclipse-reference.json section solarEclipses: 20 reference eclipses 2023 to 2031 (6 in the plan's 2026 to 2028), the convention, sensitivity runs, the NASA solar catalogue cross-check and the USNO list cross-check"
  - "generate_event_eclipse_reference.py --solar-only: rewrites only solarEclipses and the limits block, leaving the lunar section and its PDF check untouched"
  - "validate_events_eclipse.dart compares type, signed gamma, greatest eclipse and penumbral contacts for solar eclipses, then the NASA and USNO tables"
affects: [19-34 (local contacts, solar rating, daytime cloud rule, registration of the finder)]

commits: 1
plan_head_before: 7d4d5697ec4bacf8a7f0abda2b746f365e560f14
plan_head_after: 21c751d236386ba6ad0f21308d06fcc298e4c020

actuals:
  tokens: 16100   # chars/4 over the added lines, excluding the generated reference JSON (731 lines)
  tasks: 1
  commits: 1

key-files:
  created:
    - lib/features/events/data/finders/solar_eclipse_finder.dart
    - test/features/events/data/solar_eclipse_finder_test.dart
  modified:
    - scripts/ephemeris/generate_event_eclipse_reference.py
    - scripts/ephemeris/validate_events_eclipse.dart
    - docs/data/events-eclipse-reference.json

key-decisions:
  - "Constants are exactly the owner's OQ-6 values reused from the lunar finder (Sun 695700 km, Earth equatorial 6378.1366 km, Moon radius k = 0.2724880); no new constant was chosen. The solar catalogue pages publish no numeric Sun radius either."
  - "The shadow axis uses the same two places as the lunar plan (Moon geometric, Sun apparent: light time and annual aberration). Leaving the aberration out moves greatest eclipse by up to 45.5 s and gamma by 0.00065 (recorded in the fixture)."
  - "Earth is a sphere of one equatorial radius for the penumbral contacts and for classification limits; flattening is not modelled and the limit is stated in the code and fixture."
  - "The finder is not registered; plan 19-34 does that once the rule that rates a solar eclipse exists."

requirements-completed: []  # UX-02 stays open: this plan adds a global event type to the engine; the screens that list it and its rating come later

completed: 2026-12-28
---

# Phase 19 Plan 21: Global solar eclipses Summary

**Global solar eclipses (gamma, umbral and penumbral radii at the fundamental plane, type, greatest eclipse at minimum gamma and the global span of the penumbra) found on the JPL chain under the owner's OQ-6 constants, equal to an independent CSPICE and numpy reference to 0.07 s, to the NASA Five Millennium Catalog of Solar Eclipses within 1.9 s and 0.00005 in gamma, and to the USNO list by date and type; the finder stays unregistered until plan 19-34 adds the rule that rates it.**

## What was built

- **Task 1 (auto), 21c751d2.**
  - `SolarEclipseFinder` finds each new moon with the Moon-phase scan (`MoonPhaseFinder.elongationDegrees`, so the new-moon scan runs on `SolarSystemGeometry`), then the instant gamma is least within 6 hours (`refineExtremum`, 0.1 s), and the first and last instant the penumbra touches Earth (`refineRoot` on `gamma - (1 + l1)`). Geometry is read straight from the kernel as the lunar finder does: the axis runs through the Moon's centre and the Sun's apparent centre, `zeta` is the Moon's height above the fundamental plane, `l1 = (zeta tan f1 + Rm / cos f1) / Re` and `l2 = (Rm / cos f2 - zeta tan f2) / Re`. Gamma is signed north or south through the projection of the pole of date (`precessionNutationMatrix`). Classification: none when gamma is at least `1 + l1`; partial when it is at least `1 + |l2|`; total when `l2 >= 0`; otherwise hybrid if `l2 + sqrt(1 - gamma^2) tan f2 > 0`, else annular. The event is bounded: occurrence at greatest eclipse, window the global penumbral span (`windowMargin` 4 hours; the widest half-span in the reference is 3.04 hours), the Sun the one target, named Total, Annular, Hybrid or Partial Solar Eclipse. No eye-safety wording and no UI copy was added.
  - The reference (`generate_event_eclipse_reference.py`, a different code path from the app: CSPICE `spkezr`, numpy vectors, `pxform` for the pole, a derivative-sign search, an outward walk and bisection) writes `solarEclipses`. Limits were written into the generator first: `solarGlobalGreatestSeconds` 30 and `publishedGreatestSeconds` 120 and `publishedGamma` 0.01 as the plan says, plus two I added for the quantities the plan names but did not number, `solarGlobalContactSeconds` 30 and `solarGlobalGamma` 0.001. `--solar-only` rewrites only that section and the limits, so the lunar section kept its pinned-PDF record.
  - `validate_events_eclipse.dart` and `solar_eclipse_finder_test.dart` compare the finder with the reference (type, signed gamma, greatest eclipse, both penumbral contacts), failing on a missing or extra eclipse, then with the published tables.

## Verification (real results)

- `flutter analyze lib/features/events test/features/events`: No issues found.
- `flutter test --no-pub test/features/events/data/solar_eclipse_finder_test.dart`: 15 tests, all passed. `flutter test --no-pub -r expanded test/features/events`: 299 tests, all passed. The whole project suite was not run for this plan (only the event tree and the validator, because only that tree changed).
- `dart run scripts/ephemeris/validate_events_eclipse.dart assets/ephemeris/de442s.bsp docs/data/events-eclipse-reference.json`, exit 0 (kernel `54d97562...323c`). The lunar lines are unchanged (greatest 0.04 s, contacts 0.07 s, catalogue 2.6 s). The solar lines:

| Comparison | Compared | Largest difference | Limit |
| --- | --- | --- | --- |
| Finder against CSPICE, greatest eclipse | 20 | 0.06 s | 30 s |
| Finder against CSPICE, signed gamma | 20 | under 0.000005 (prints 0.00000) | 0.001 |
| Finder against CSPICE, first or last penumbral contact | 20 | 0.07 s | 30 s |
| NASA solar catalogue, greatest eclipse (TD on the uniform scale) | 20 | 1.9 s | 120 s |
| NASA solar catalogue, signed gamma | 20 | 0.00005 | 0.01 |
| NASA solar catalogue, type | 20 | all equal (2 hybrid, 7 annular, 5 total, 6 partial) | equal |
| USNO list, date and type | 6 (2026 to 2028) | all equal | equal |

  None missing or extra against the reference, the NASA rows or the USNO list. The reference holds 20 eclipses from 2023-01-01 to 2031-12-31. The plan named 2026 to 2028, which holds only the three annular and three total eclipses (no partial or hybrid), so I widened the reference span to cover the hybrids of 2023-04-20 and 2031-11-14 and six partials; `inPlanSpan` marks the six plan-year eclipses. Nine of the 20 are inside the source's coverage (to 2027-07-01: 2023 to 2026 and 2027-02-06); the other 11 are an algorithm check only and the app never lists them.
- Published sources (read live 2026-12-28; no coordinate or identifier sent, generic User-Agent): NASA `https://eclipse.gsfc.nasa.gov/SEcat5/SE2001-2100.html` 127736 bytes `a9c08f5b...acf9e` and key page `SEcatkey.html` 14821 bytes `714d4d35...9113`, both pinned in the generator and matched; credit line re-read from the live copyright page (`SEpubs/copyright.html`, 3717 bytes, `a89ef488...5968`): "Eclipse map/figure/table/predictions courtesy of Fred Espenak, NASA/Goddard Space Flight Center, from eclipse.gsfc.nasa.gov." USNO `https://aa.usno.navy.mil/api/eclipses/solar/year?year=` for 2026 (331 bytes, `f2189138...c8f1`), 2027 (327 bytes, `958c0420...2e41`) and 2028 (328 bytes, `c381db39...17d5`). The USNO response carries a date and a type name only, no time, so USNO is compared by date and type; timing is compared against NASA only.
- Sensitivity (fixture `solarEclipses.sensitivity`, nothing here is an owner choice): Sun radius 696000 km moves a penumbral contact by at most 2.0 s and nothing else; the Moon radius alternatives 0.2722810 and 0.2725076 move a contact by at most 3.4 s and no classification; dropping the Sun's aberration moves greatest eclipse by up to 45.5 s, gamma by 0.00065 and a contact by 47.6 s, which is why the aberration stays in.
- Cost: `SolarEclipseFinder.findEclipses` over a seven-day span with one eclipse took 21 ms (first call) and 3 ms warm, and with no eclipse 1 to 3 ms, on the macOS Dart VM; not a phone measurement (Phase 20).
- Not run: no simulator or device (no screen changed); no whole-project test run and no whole-tree analyze; no website build (no website file changed); no local contacts, magnitude at a site or daytime-sky rule (plan 19-34); no comparison with an observation or a second ephemeris; no published local circumstances were available to compare. The NASA solar catalogue publication PDF (the Canon's Moon radii) was not read, so the sensitivity run states the two alternative Moon radii as alternatives only. The agreement is model comparison on one kernel and one convention, not an observation of the sky. No Swiss Ephemeris involved.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing critical verification] The reference span is wider than the plan's 2026 to 2028**
- **Found during:** Task 1. Those three years contain only annular and total eclipses, so the hybrid and partial branches of the classification would have been untested against any reference or published type.
- **Fix:** the reference and the NASA comparison span 2023-01-01 to 2031-12-31 (20 eclipses, including two hybrids and six partials); `inPlanSpan` flags the plan's own six. The USNO comparison stays 2026 to 2028 as the plan states. The test and validator count inside-coverage and beyond-coverage eclipses separately.
- **Files:** `docs/data/events-eclipse-reference.json`, `generate_event_eclipse_reference.py`, test, validator. **Commit:** 21c751d2.

**2. [Plan wording] Two limits were added**
- The plan declares the greatest-eclipse (30 s) and published (120 s, 0.01) limits and names gamma and the penumbral contacts as compared quantities without a number. I declared `solarGlobalContactSeconds` 30 and `solarGlobalGamma` 0.001 in the generator before any comparison; no limit was changed afterwards (the observed differences are far below both).

**3. [Plan wording] Hybrid classification is a stated convention, not an independent finding**
- The reference and the finder use the same hybrid rule (the umbral radius changes sign within the central line's height), so their agreement is not evidence for the rule. The NASA catalogue's two hybrid rows (2023-04-20, 2031-11-14) agree with it, which is the only external check, on two eclipses.

**4. [Plan wording] A partial eclipse is where the umbra misses Earth, not where the axis misses Earth's disc**
- A non-central total or annular eclipse (axis just outside the disc, umbra still touching) would be classed by the rule above as total or annular, as NASA does ("Central" and "non-central" are one type letter there). None is in the reference; Earth is a sphere here (limit 0.003 stated in the code and fixture).

**5. [Plan wording] The window margin is 4 hours**
- The plan asks for a `windowMargin` covering the global penumbral span without a number; the finder's is 4 hours, checked in the validator and the test against the widest penumbral half-span (3.04 h in the reference), not the lunar finder's 3 hours.

**Total deviations:** 5 (1 added verification, 4 plan wording). **Impact:** none changes an owner decision, a declared plan limit or the constants; no file outside the plan list was touched.

## Known Stubs

None.

## Threat Flags

None beyond the plan's register. T-19-36 mitigated as planned: fixed public URLs only (NASA `eclipse.gsfc.nasa.gov`, USNO `aa.usno.navy.mil`, NAIF `naif.jpl.nasa.gov` for the two pinned text kernels); each response recorded with URL, retrieval time, bytes and SHA-256; the NASA pages are pinned and a mismatch turns the section into `not run`; the credit line was read from the live copyright page on the fetch date; nothing typed by hand (every number is generated); no coordinate, identifier or key was sent. T-19-SC: no package was installed (the reference environment spiceypy 8.2.0, numpy 2.5.4, pyerfa 2.0.1.5 from 19-03 was used).

## Notes for later plans

- **19-34 (local contacts, rule, registration):** `SolarEclipseFinder` is not in `defaultEventFinders()` (`rg SolarEclipseFinder lib/features/events/data/jpl_event_source.dart` returns nothing). Register it there and extend the coverage assertion in `jpl_event_source_test.dart` in that plan. The event's window is the global penumbral span (up to about 6 hours), so local first and last contacts at a site are a separate computation. `SolarEclipse` exposes `gamma`, `penumbralRadius`, `umbralRadius` and the span for it. `SolarEclipseFinder.elementsAt`, `gammaAt` and `classify` are public statics. `docs/celestial-events.md` has no solar section yet (not in this plan's file list); 19-34 appends it. The regenerate command for this section is `/tmp/astr-spice-validation/bin/python scripts/ephemeris/generate_event_eclipse_reference.py assets/ephemeris/de442s.bsp <naif0012.tls> <pck00011.tpc> docs/data/events-eclipse-reference.json --solar-only` (the two NAIF text kernels, pinned by SHA-256 in the script, must be fetched first; they were in a scratch directory, not `/tmp`).
- **Provider gaps from 19-20 are unchanged** (`event_visibility_provider.dart` returns `noNight` for polar day before any rule and needs a ready sky set even for the eclipse rule). A solar eclipse is a daytime event, so 19-34 will hit both: a rule for a daytime event must not depend on a night frame.
- **Volume:** 2 to 4 solar eclipses a year, so a seven-night span rarely holds one; `EventType.solarEclipse` already has the `sunMoon` glyph in `event_row_model.dart`.
- The known flaky `input_recovery_provider_test` was not run in this plan (no whole-project run), so no flaky name is recorded.
- UX-01, UX-02 and UX-03 were not marked complete.

## Self-Check: PASSED

Created files exist (`solar_eclipse_finder.dart`, `solar_eclipse_finder_test.dart`); modified files exist (`generate_event_eclipse_reference.py`, `validate_events_eclipse.dart`, `events-eclipse-reference.json`); commit 21c751d2 is an ancestor of HEAD.
