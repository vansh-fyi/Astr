---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "34"
subsystem: event-engine
tags: [dart, python, events, solar-eclipse, local-circumstances, reference-fixture, cspice, erfa, daytime-rule]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: SolarEclipseFinder and the global solarEclipses reference (19-21), EclipseVisibilityRule, OQ-6 and OQ-4C (19-20), the Earth-rotation extension JplOperationCoverage.rotationEndUtc (19-09)
provides:
  - "solarEclipseLocal(kernel, event, ObservingSite, {timeLimit}): SolarEclipseLocal (C1, C2 and C3 when central, C4, maximum, magnitude, obscuration, Sun altitude at C1/max/C4), SolarEclipseLocalAbsent (no local eclipse) or SolarEclipseLocalUnsupported(limit) past the qualified range"
  - "EclipseVisibilityRule rates a solar eclipse on the observable share of the place's local window (EventVisibilityInput.localWindow), no night, daytime cloud, registered for EventType.solarEclipse"
  - "SolarEclipseFinder registered in defaultEventFinders(); the coverage test declares solarEclipse"
  - "event_visibility_provider: solarEclipseLocalizerProvider and a solar path that localizes inside the shared gate, needs no night and no sky hour (fixes the polar-day and ready-sky gaps for a daytime event)"
  - "kOccurrenceNightOnlyTypes includes solarEclipse (OQ-4C applied by analogy)"
  - "docs/data/events-eclipse-reference.json solarEclipses.localCircumstances: Reykjavik, Madrid, Sydney x 9 eclipses; generator --local-only; validator local section"
  - "docs/celestial-events.md section Solar eclipses"
affects: [Home events of today, Forecast upcoming events, 19-35]

commits: 2
plan_head_before: 0a7472f8622670c1017dd29bb4a8912f0ebe3aae
plan_head_after: 81cd3cddf23c8ff52a186f1d31a61bbe5df898af

actuals:
  tokens: 25500   # chars/4 over the added lines, excluding the generated reference JSON (340 lines)
  tasks: 2
  commits: 2

key-files:
  created:
    - lib/features/events/data/solar_eclipse_local.dart
    - test/features/events/data/solar_eclipse_local_test.dart
  modified:
    - lib/features/events/data/jpl_event_source.dart
    - lib/features/events/data/finders/solar_eclipse_finder.dart
    - lib/features/events/domain/logic/eclipse_visibility_rule.dart
    - lib/features/events/domain/logic/event_visibility_rules.dart
    - lib/features/events/domain/logic/event_ownership.dart
    - lib/features/events/presentation/providers/event_visibility_provider.dart
    - scripts/ephemeris/generate_event_eclipse_reference.py
    - scripts/ephemeris/validate_events_eclipse.dart
    - docs/data/events-eclipse-reference.json
    - docs/celestial-events.md
    - test/features/events/domain/eclipse_visibility_rule_test.dart
    - test/features/events/domain/event_ownership_test.dart
    - test/features/events/presentation/event_visibility_provider_test.dart
    - test/features/events/data/jpl_event_source_test.dart

key-decisions:
  - "The Sun uses the owner's single minimum altitude, kEclipseMinAltitudeDegrees (5 degrees). OQ-6 states it for the eclipsed Moon and records no other; the plan says 'the owner's minimum altitude'. This is the one interpretation for the owner to confirm; it is one constant."
  - "OQ-4C (greatest-night) is applied to solar eclipses (kOccurrenceNightOnlyTypes), as the plan says. The owner decided it for lunar eclipses; a solar eclipse's global span (up to 6.5 h) can cross a place's noon, where a frame begins, so overlap frames would list one eclipse twice."
  - "solarEclipseLocal takes the qualified-time check as a required timeLimit function. JplOperationCoverage imports Flutter, so importing it would stop the validator running under plain `dart run`; the app passes JplOperationCoverage.qualifiedTimeWindow(...).limit, so the Earth-rotation end stays that class's alone."
  - "Local limits declared in the generator before any comparison: contacts 10 s (the plan's), maximum 10 s, magnitude 0.001 and obscuration 0.001 (added for quantities the plan names without a number)."
  - "The solar provider path computes the localization inside EventVisibilityGate.run with the cloud hours of the whole global span in the key (the local window lies inside it), so the work is bounded and cached like every other event."

requirements-completed: []  # UX-02 stays open: this plan adds the per-site half of one event type to the engine; the screens that list it are accepted by later plans

completed: 2026-12-28
---

# Phase 19 Plan 34: Local solar eclipse circumstances and the solar rule Summary

**Local contacts, maximum, magnitude and obscuration of a solar eclipse at a site on the qualified topocentric chain, equal to an independent CSPICE and ERFA implementation within 0.05 s at Reykjavik, Madrid and Sydney, rated on the observable share of the place's own window with daytime cloud, and listed only now that the rule exists.**

## What was built

- **Task 1 (auto), bb5094ea.**
  - `solarEclipseLocal` (`lib/features/events/data/solar_eclipse_local.dart`) reads the app's own `TopocentricFrame` for the Sun (10) and the Moon (301) at each instant (reception light time, stellar plus diurnal aberration, WGS84 site, IAU 2006/2000B with UT1 = UTC), gets the angular radii from the OQ-6 constants over the topocentric distances, scans the global penumbral span padded by 5 minutes every 2 minutes for the separation's one minimum, refines it by golden section, then bisects C1/C4 (separation = sum of radii) and, when the minimum is under the difference, C2/C3 to 0.01 s. A site whose separation never falls under the sum is `SolarEclipseLocalAbsent`. The qualified-time check is a `timeLimit` function over the whole padded span: an eclipse past `rotationEndUtc` (or the verified leap-second limit), or straddling it, is `SolarEclipseLocalUnsupported(limit)` and the search never runs.
  - `EclipseVisibilityRule` now rates `EventType.solarEclipse` too (`_evaluateSolar`, sharing the new `_rate` tail with the lunar path): the window is `EventVisibilityInput.localWindow` (C1 to C4), no night is intersected, the Sun's altitude gives the observable share (5 degrees) against the whole local window, and the forecast cloud decides Too cloudy exactly as for a lunar eclipse. No local window with no cause is Not visible; no local window with a geometry cause (Date not supported, calculation failed) is unavailable with its limit.
  - `event_visibility_provider.dart`: `solarEclipseLocalizerProvider` (a function a test can script; the app's reads the bundled kernel) and `_solarEclipseVisibility`, which localizes, reads the Sun's altitude over exactly the local window and runs the rule inside `EventVisibilityGate.run`. The night is still read, only for the frame's reference instant; a polar-day frame no longer returns `noNight` before the rule for a solar eclipse, and no ready sky set is needed.
  - Reference: `generate_event_eclipse_reference.py` gained `LocalSky` (CSPICE `spkezr` barycentric states, an iterated delay, `stelab`, ERFA `nut00b`, `pfw06`, `fw2m`, `gst06`, `gd2gc`, UT1 = UTC) and `solarEclipses.localCircumstances` for the three fixed public sites and every eclipse before the Earth-rotation end (9), with `--local-only` to rewrite only that block (no network). Limits declared first. `validate_events_eclipse.dart` compares them.
- **Task 2 (auto), 81cd3cdd.** `SolarEclipseFinder` is in `defaultEventFinders()`; `jpl_event_source_test.dart` declares `solarEclipse`. `eclipse_visibility_rule_test.dart` has the solar cases built from the reference's own local contacts; `docs/celestial-events.md` has the Solar eclipses section.

## Verification (real results)

- `flutter analyze lib/features/events test/features/events scripts/ephemeris/validate_events_eclipse.dart`: No issues found.
- `flutter test --no-pub -r failures-only test/features/events`: 336 tests, all passed. Whole project `flutter test --no-pub -r expanded`: 4484 passed, 93 skipped, 0 failed (the known flaky `input_recovery_provider_test` passed this run; no flaky name to record).
- `dart run scripts/ephemeris/validate_events_eclipse.dart assets/ephemeris/de442s.bsp docs/data/events-eclipse-reference.json`, exit 0. Lunar and global solar lines unchanged from plans 19-20 and 19-21. New line:

| Comparison | Compared | Largest difference | Limit |
| --- | --- | --- | --- |
| Local C1, C2, C3 or C4 against CSPICE and ERFA | 13 visible cases at 3 fixed sites | 0.045 s | 10 s |
| Local maximum | 13 | 0.040 s | 10 s |
| Local magnitude | 13 | 0.000005 | 0.001 |
| Local obscuration | 13 | 0.000005 | 0.001 |
| Sites with no local eclipse | 14 | all agree (nearest miss: Madrid 2027-02-06, 58 arcsec short of C1) | agree |

  Only one visible case is inside the total phase (Reykjavik 2026-08-12, totality about 68 s), so C2 and C3 are checked on one case. The other 12 are partial. Plausibility checked by hand: Reykjavik 2025-03-29 has magnitude 0.74 (the widely reported 73 to 74 percent partial), Madrid 2026-08-12 has magnitude 0.9995 (just outside totality).
- Not run: no simulator or device (no screen changed); no website build or `npm run check` (no website file changed, `catalogue_visibility.dart` untouched); no phone timing (the local search ran in tens of milliseconds per call (the whole 27-case test takes about 2 s) on the macOS Dart VM, not a phone measurement, Phase 20); no comparison with published local circumstances (none exist for 2026 to 2028, see below); no comparison with an observation or a second ephemeris; the NASA and USNO global cross-checks were not re-fetched (they are plan 19-21's, read from the fixture). The agreement is model comparison on one kernel and one convention, not an observation of the sky. No Swiss Ephemeris involved. No production service was called; the generator `--local-only` ran with no network.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] The qualified-time check is an injected function, not a `JplOperationCoverage` argument**
- **Found during:** Task 1 validator run. `JplOperationCoverage` imports `bundled_kernel.dart` (Flutter), so a file that imports it cannot run under the plan's `dart run scripts/ephemeris/validate_events_eclipse.dart`.
- **Fix:** `solarEclipseLocal(kernel, event, site, {required SolarTimeLimit timeLimit})`; the provider and tests pass `JplOperationCoverage.qualifiedTimeWindow(from, to).limit`; the validator passes the fixture's declared `rotationEndUtc`, which a test asserts equals `JplOperationCoverage.rotationEndUtc`.
- **Files:** `solar_eclipse_local.dart`, `event_visibility_provider.dart`, the validator. **Commit:** bb5094ea.

**2. [Rule 3 - Blocking] The ownership rule had to include `solarEclipse`**
- The plan says the event shows under the night OQ-4C recorded and asserts it with `eventsOwnedBy`. `eventsOwnedBy(includeOverlap: true)` lists an overlapped frame unless the type is in `kOccurrenceNightOnlyTypes`, and a solar eclipse's global span crosses local noon routinely. Files outside the plan list: `event_ownership.dart` and `event_ownership_test.dart` (its set assertion). **Commit:** bb5094ea.

**3. [Rule 2 - Missing critical functionality] The provider's polar-day and ready-sky gaps for a daytime event**
- 19-20 and 19-21 left `event_visibility_provider.dart` returning `noNight` for polar day before any rule runs and requiring a ready sky set. Both would hide every daytime solar eclipse, so the solar path skips both (the plan lists the provider file). The night is still read for the reference instant, so Home and Forecast read the same instant for the same frame. **Commit:** bb5094ea.

**4. [Plan wording] Three limits added**
- The plan declares only the 10 s contact limit. `localMaximumSeconds` 10, `localMagnitude` 0.001 and `localObscuration` 0.001 were declared in the generator before any comparison, for the quantities the plan names without a number. None was changed afterwards (the differences are four orders of magnitude below).

**5. [Plan wording] `localCircumstances` lives under `solarEclipses`**
- So the existing `--solar-only` regenerate also rewrites it, and `--local-only` rewrites it alone. `generate_event_eclipse_reference.py` gained `import erfa` (the plan's named ERFA, installed by plan 19-03).

**6. [Plan wording] The Sun's minimum altitude is the owner's one altitude**
- See Open findings, item 1.

**7. [Doc comment only] `solar_eclipse_finder.dart`**
- Its comment said the finder was not registered; updated to say plan 19-34 registered it. Outside the plan's list, no code change.

**Total deviations:** 7 (2 blocking fixes, 1 missing-functionality fix, 4 plan wording or comment). **Impact:** none changes an owner decision or a declared plan limit.

## Open findings and owner confirmations

1. **Confirm: the Sun's minimum altitude is 5 degrees.** OQ-6 records "Moon minimum altitude 5 degrees" and no Sun value. The plan reads "the owner's minimum altitude", so the rule reuses `kEclipseMinAltitudeDegrees`. If the owner wants another Sun value it is the one constant (and the tier shares are unchanged).
2. **Confirm: OQ-4C applies to solar eclipses.** The owner decided greatest-night for lunar eclipses; this plan applies it to solar ones, as written.
3. **A solar eclipse is listed under its global greatest-eclipse frame only.** A site whose local window falls in the next frame (greatest eclipse just before local noon, contacts after it) still reads the window in the frame that lists it; the other frame never lists it. The rating uses the whole local window either way.
4. **The Home and Forecast daytime event.** Whether a daytime event may appear in the Home "Events of today" list (which is night-framed) is a screen question for the plans that list events; this plan only makes the rating work without a night.
5. **Only one visible local case is inside the total phase**, so C2 and C3 have one reference case; the three public sites were fixed by the plan. A fourth site on a central path would strengthen it, but the plan's hygiene test fixes the sites at three.
6. **Between 2027-05-20 and 2027-07-01** the event source lists events but a local window is Date not supported; no solar eclipse falls in that interval.
7. **No eye-safety wording is added anywhere.** The plan says none; none is needed for the rating.

## Known Stubs

None.

## Threat Flags

None beyond the plan's register. T-19-17 mitigated as planned: the only coordinates in the fixture are the three public sites (Reykjavik, Madrid, Sydney) named in `localCircumstances.sites`; a test asserts exactly those three, with exact values, and that no other key anywhere in the block holds a coordinate; no coordinate was sent to any host (the generator `--local-only` makes no request). The provider passes the observer's own site to an on-device function only. T-19-SC: no package was installed (the reference environment spiceypy 8.2.0, numpy 2.5.4, pyerfa 2.0.1.5 from 19-03 was used).

## Notes for later plans

- **Cost:** `solarEclipseLocal` takes tens of milliseconds per eclipse and site on the macOS Dart VM and runs synchronously on the calling isolate, once per evaluation (then cached by the gate). A phone is slower; Phase 20 should measure it. It runs only for a solar eclipse (2 to 4 a year).
- **Fixture hygiene:** `scripts/ephemeris/README.md` still does not list the eclipse generator (outside this plan's list); the reproduction commands are in `docs/celestial-events.md`.
- **Regenerate the local block:** `/tmp/astr-spice-validation/bin/python scripts/ephemeris/generate_event_eclipse_reference.py assets/ephemeris/de442s.bsp <naif0012.tls> <pck00011.tpc> docs/data/events-eclipse-reference.json --local-only` (the two NAIF text kernels, pinned by SHA-256 in the script).
- UX-01, UX-02 and UX-03 were not marked complete.

## Self-Check: PASSED

Created files exist (`solar_eclipse_local.dart`, `solar_eclipse_local_test.dart`); modified files exist; commits bb5094ea and 81cd3cdd are ancestors of HEAD.
