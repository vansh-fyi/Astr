---
phase: 17-iss-tracking-in-objects
plan: "05"
subsystem: science
tags: [iss, visibility, earth-shadow, twilight, sgp4, de442s, flutter, website]

requires:
  - phase: 17-iss-tracking-in-objects
    provides: ISS identity (17-02) and the verified observer height (17-03)
  - phase: 16-per-family-observing-support
    provides: SatelliteObserving, SGP4 geometry and its independent pass vectors
provides:
  - IssPassVisibility, viewing intervals and reasons on top of the qualified geometric passes
  - SatelliteObserving.track, passes bounded by the 10-day cap, element age and verified time data
  - ISunObservingEphemeris.sunOver, the Sun at any instant of one qualified interval
  - shared independent vectors and a TypeScript companion of the classification
affects: [17-08, 17-09, 17-10]

estimate:
  tokens: 18000
actuals:
  tokens: 27200
  tasks: 2
  commits: 4
plan_head_before: 297eccccad6dc4499ecda899e10193f2ee9840d3
plan_head_after: 5bad1e55edfe3ee0072be1704603ffa077b3fd28

tech-stack:
  added: []
  patterns:
    - classification is a pure function of three signals, so made-up controls and real geometry share one path
    - the shadow reference is a ray to the solar limb, the app an angle test

key-files:
  created:
    - lib/features/catalog/data/services/iss_pass_visibility.dart
    - test/features/catalog/data/services/iss_pass_visibility_test.dart
    - scripts/ephemeris/generate_iss_visibility_reference.py
    - test/fixtures/ephemeris/iss_visibility.json
    - website/src/lib/astr-iss-visibility.ts
    - website/src/components/app/iss-visibility-example.tsx
    - website/content/flutter/iss_visibility_example.dart
    - website/scripts/check-iss-visibility.mjs
  modified:
    - lib/features/catalog/data/services/satellite_observing.dart
    - lib/features/astronomy/domain/services/i_observing_ephemeris.dart
    - lib/features/astronomy/data/jpl_observing_ephemeris.dart
    - docs/catalogue-spec.md
    - website/content/planets-sky.mdx

key-decisions:
  - "17-05: sunlit means any part of the solar disc is clear of a sphere of the WGS84 equatorial radius; no atmosphere or flattening; penumbra counts as sunlit (product choice, not measured)"
  - "17-05: the 10 degree rule reads the geometric peak alone, so a likely viewing interval may lie wholly below 10 degrees; the examples show the altitude reached while viewing"
  - "17-05: the prediction window ends at the earliest of the 10-day cap, element age (inclusive), verified time data (exclusive) or an earlier requested end, and names which"

requirements-completed: []  # Plan lists ISS-02 and ISS-03. Not marked complete, on the dispatch's instruction.

coverage:
  - id: D1
    description: "SGP4 passes and the DE442s Sun give viewing start, peak and end in UTC on one Earth-fixed frame"
    requirement: ISS-02
    verification:
      - kind: integration
        ref: "test/features/catalog/data/services/iss_pass_visibility_test.dart#SGP4 geometry and the DE442s Sun against the independent chain"
        status: pass
    human_judgment: false
  - id: D2
    description: "Likely intervals, reasons, exact thresholds, clipping, unknown Sun and zero passes"
    requirement: ISS-03
    verification:
      - kind: unit
        ref: "iss_pass_visibility_test.dart#the vectors shared with the web port; when the Sun cannot be had; how far predictions reach (D-08)"
        status: pass
      - kind: unit
        ref: "node website/scripts/check-iss-visibility.mjs"
        status: pass
    human_judgment: false
  - id: D3
    description: "The science page section and its live examples at desktop and narrow width"
    requirement: ISS-03
    verification:
      - kind: manual_procedural
        ref: "headless Chrome captures at 1440 and 500 px, reviewed by the executor"
        status: pass
    human_judgment: true
    rationale: "The tracer task asked for a human check; no person has reviewed the renders or the wording"
  - id: D4
    description: "That the shadow and twilight rules describe what a person would actually see"
    requirement: ISS-03
    verification: []
    human_judgment: true
    rationale: "No interval was compared with a sighting; atmosphere, flattening, cloud and brightness are not modelled"

duration: 35min
completed: 2026-12-20
status: complete
---

# Phase 17 Plan 05: ISS viewing intervals Summary

**The app can now say which ISS passes are likely to be seen: viewing intervals where the station is sunlit and the Sun is at least 6 degrees down, on passes that reach 10 degrees, with a reason for every other pass. No screen shows it yet, and the app as shipped still refuses all predictions because no element-age limit is measured.**

## Performance

- **Duration:** about 35 min
- **Started:** 2026-12-20T17:52:44Z
- **Completed:** 2026-12-20T18:27:49Z
- **Tasks:** 2 of 2
- **Files changed:** 21 (7,448 insertions, 61 deletions; most are the fixture and source copies)

## Accomplishments

- `IssPassVisibility.predictions` annotates the passes of `SatelliteObserving` and leaves the geometry unchanged, including when visibility is unknown.
- Station and Sun are compared on the same Earth-fixed axes at the same instants, for the same site and verified height.
- Predictions end at the earliest of 10 days, element age and verified time data, and name which.
- Planets and the sky explains the rules, with a live TypeScript playground and a Flutter readout of the same schema.

## Task Commits

1. **Task 1, classify one geometric pass:** `f32fcff` (app), `52f1b05` (website)
2. **Task 2, clipped and short intervals, reasons and bound:** `d1d1d4b` (app), `5bad1e5` (website)

No metadata commit, as instructed. Nothing was pushed.

The app test imports the Flutter example from `website/content/flutter`, so at `f32fcff` alone that test does not compile; it does from `52f1b05` on. This follows the website rule that the website commit comes after the app commit.

## Documentation and copies

| Surface | Change |
|---|---|
| Specification | `docs/catalogue-spec.md` section 9, "ISS viewing intervals" |
| Science page | `website/content/planets-sky.mdx` |
| Component/API pages | none; the examples compose the existing card, readout and pill |
| Source copies | manifest gains `iss_pass_visibility.dart` and `iss_visibility.json`; `satellite_observing.dart`, `i_observing_ephemeris.dart` and `jpl_observing_ephemeris.dart` resynced |
| `lib/core/design` mirrors | none changed |

## Verification (on the final content)

| Check | Result |
|---|---|
| `generate_iss_visibility_reference.py --check`, plain `python3` | 21 signal and orbit cases match; reference cases not recomputed (no `erfa`/`spiceypy`) |
| The same under a venv from the pinned cached wheels | 21 cases match; reference cases recomputed and matching |
| `check-iss-visibility.mjs` | parity on 21 cases; refuses a moved time, rule and word |
| `flutter analyze` on the new and changed Dart files | clean, except one info already present in `i_observing_ephemeris.dart` (line 101) |
| Visibility and satellite tests | 67 passed |
| Whole Flutter suite | 3111 passed, 12 skipped |
| `sync-source.mjs` and `--check` | 130 copies match |
| `tsc`, `lint`, `build`, `build:turbo`, `check`, `check -- --http prod` | all exit 0 |

Controls shown to fail when a rule moves: darkness -6 to -6.00001, `<=` to `<`, 10 to 9.99999, and Earth radius +100 km. The four-second interval failed in both implementations before the turning-point search.

Measured against CSPICE and ERFA: viewing times within 0.011 s, Sun direction within 0.0001 degrees, station within 0.00001 km, against predeclared 1 s, 0.01 degrees and 0.01 km. This is agreement between two calculations, not an observation.

A 10-day prediction (61 passes) took 107 to 171 ms in a desktop test run, about 20 ms of it geometry. It runs on the calling isolate; no phone timing was taken.

## Visual review

Headless Chrome on the built site at 1440 and 500 px, all 14 shown cases, reviewed by the executor; no horizontal overflow and no console errors. The server and browser it started are stopped. Three faults found in captures were fixed and recaptured: a wrong case label, prose touching the example box, and a card that showed only the 87.6 degree pass maximum for viewing that peaks at 5.3 degrees. No person has reviewed the renders. Captures are in `/private/tmp/claude-501/s/052942791630/scratchpad/issvis-final`, which a reboot or cleanup can remove.

## Provenance

- Inputs are made up, or published (Vallado case 06251 and the Phase 16 passes) or the Phase 16 synthetic ISS-like elements. No captured CelesTrak data is in the fixture.
- DE442s (bundled, pinned), `naif0012.tls` (pinned), SpiceyPy 8.2.0 and pyerfa 2.0.1.5 installed offline from `data/reference-cache/python-wheels` into a scratchpad venv.
- No network request to any provider or Astr endpoint.

## Decisions Made

- Sphere of 6378.137 km for the shadow and 695,700 km solar radius (IAU 2015 nominal, marked unverified on the page).
- A low pass reads `Very low` alone; the Sun is not asked about it.
- A pass cut by the window is judged on the part inside it.
- Altitudes are shown rounded down, so a pass under 10 degrees never reads 10.0.

## Deviations from Plan

**1. [Rule 3] Files beyond the plan's list** (`f32fcff`, `d1d1d4b`). The classifier needs the station's position, the site and the trust bound, which only `SatelliteObserving` holds, so it gained `track` (and its search helpers became public). The Sun at arbitrary instants needed `sunOver` on the JPL adapter. `geometricPasses` behaves as before.

**2. [Rule 2] Website files beyond the list** (`52f1b05`, `5bad1e5`): the React example, the Flutter example, their registration, and a call to the new script from `check-docs.mjs` so `npm run check` holds the port.

**3. Source tabs quote no TypeScript classifier.** `web-source.ts` allows only components and Flutter files to be quoted. The allowlist was left alone; the tabs show the Dart service, the Flutter readout and the React example.

**4. Readout schema.** A "Highest while viewing" cell was added to likely passes. The UI-SPEC does not name it; 17-09 should decide whether the app's pass row shows it.

**5. Tracer gate not paused.** Task 1's tracer carries a `<human-check>`, which the executor rules would stop on. The plan is `autonomous: true` and the dispatch asked for every task, so execution continued, as in 17-02.

**6. Commits on `main`**, as the dispatch directed.

**Total deviations:** 2 auto-fixed, 4 other. No change to what the app does today.

## Open gates

- No element-age limit is measured, so the app computes no ISS position or pass (17-01, 17-07).
- The shadow model has no atmosphere or flattening, and no interval was compared with a sighting.
- The shadow and twilight rules, the card wording and the extra cell need an owner review.
- Device or simulator, Red Mode, large text, reduced motion and screen reader: not run.
- The turning-point search assumes each signal turns at most once a minute. That holds for the ISS; it is not a claim for other inputs.
- ISS-02 and ISS-03 stay unchecked in REQUIREMENTS.md.

## Next Phase Readiness

17-08 builds `IssPassVisibility` from `satelliteObservingProvider` and `jplObservingEphemerisProvider`, passes `IssSiteQualified.site`, and leaves `until` empty for the trusted horizon. It should keep identity and ownership checks itself: the service does not check that the object is the ISS. Unknown visibility carries no cause, so a Retry for a recoverable kernel failure would need one added.

## User Setup Required

None.

## Known Stubs

None.

---
*Phase: 17-iss-tracking-in-objects*
*Completed: 2026-12-20*

## Self-Check: PASSED

The eight created files and commits f32fcff, 52f1b05, d1d1d4b and 5bad1e5 exist.
