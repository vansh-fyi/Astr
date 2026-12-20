---
phase: 16-per-family-observing-support
plan: "01"
subsystem: astronomy
tags: [proper-motion, hipparcos, sofa, fixed-sky, riverpod]

requires:
  - phase: 16-per-family-observing-support
    provides: 16-09 input ledger, cached SOFA archive, cleared Hipparcos and OpenNGC records
  - phase: 11-astronomy-replacement
    provides: typed site-qualified observing service, date and height limits
provides:
  - FixedSkyInput and fixedSkyDirectionAt, applied by TopocentricFrame.fixedSky in position, day-event and curve paths
  - IFixedSkyObservingEphemeris companion and JplAstroEngine.getFixedSkyPositionForSite
  - the ten listed stars moving with their proper motion in Object detail events and graph
  - SOFA reference fixture and generator, fixed-sky qualification record
affects: [16-07, 16-08]

actuals:
  tokens: 46600
  tasks: 2
  commits: 4
plan_head_before: 76bf48077897b905dee2ebdb34a28551a3fe864c
plan_head_after: 61cfdd9759105bdfcfb834038a4d2e2904c276f9

tech-stack:
  added: []
  patterns:
    - "Catalogue records are looked up by seed object id; events and graph share one lookup"
    - "An ephemeris without the companion interface serves the stored direction"

key-files:
  created:
    - lib/core/engine/ephemeris/fixed_sky_astrometry.dart
    - lib/features/catalog/data/repositories/fixed_sky_seed_inputs.dart
    - scripts/ephemeris/generate_fixed_sky_reference.py
    - test/features/astronomy/data/fixed_sky_observing_test.dart
    - test/fixtures/ephemeris/fixed_sky_sofa_reference.json
    - docs/fixed-sky-qualification.md
  modified:
    - lib/core/engine/ephemeris/topocentric.dart
    - lib/features/astronomy/data/jpl_observing_ephemeris.dart
    - lib/features/astronomy/data/jpl_astro_engine.dart
    - lib/features/astronomy/data/jpl_operation_coverage.dart
    - lib/features/astronomy/domain/services/i_observing_ephemeris.dart
    - lib/features/catalog/presentation/providers/rise_set_provider.dart
    - lib/features/catalog/data/services/visibility_service_impl.dart
    - docs/astronomy-replacement.md
    - docs/runtime-contracts.md
    - docs/observing-reference-inputs.md
    - website/content/planets-sky.mdx
    - website/content/components/object-graph.mdx

key-decisions:
  - "Listed stars use Hipparcos I/239 position and proper motion from the pinned bright.bin; parallax and radial velocity stay unknown"
  - "Deep-sky centres and constellations keep their stored directions, whose source is unrecorded"
  - "The committed SOFA fixture uses UT1 = UTC and no polar motion, so it embeds no IERS rows"
  - "Linear space motion only: binary orbits (Sirius, Procyon) are a documented limit"

requirements-completed: []

coverage:
  - id: D1
    description: "A record gives the same direction in position, day events and altitude curve, matching IAU SOFA"
    requirement: CAT-07
    verification:
      - kind: integration
        ref: "test/features/astronomy/data/fixed_sky_observing_test.dart#independent SOFA reference"
        status: pass
    human_judgment: false
  - id: D2
    description: "The ten listed stars' events and graph use their records through the app's providers; deep-sky, date-limit and late-answer cases"
    requirement: CAT-07
    verification:
      - kind: integration
        ref: "test/features/astronomy/data/fixed_sky_observing_test.dart#listed objects"
        status: pass
    human_judgment: false
  - id: D3
    description: "Changed prose on the Planets and sky and object graph pages"
    verification:
      - kind: other
        ref: "website: tsc, lint, build, build:turbo, check, check --http prod; screenshots at 1440 and 500 wide"
        status: pass
    human_judgment: false
  - id: D4
    description: "Rise, set and graph of a listed star on a real device"
    verification: []
    human_judgment: true
    rationale: "No simulator or device run was made."

duration: 18min
completed: 2026-12-19
status: complete
---

# Phase 16 Plan 01: Fixed-sky astrometry Summary

**The ten listed stars now move with their Hipparcos proper motion in Object detail rise, set and graph, through one evaluator that agrees with IAU SOFA within 0.029 arcseconds.**

## Performance

- **Started:** 2026-12-19T15:51Z
- **Completed:** 2026-12-19T16:09Z
- **Tasks:** 2 of 2

## Task Commits

1. **Task 1 (tracer):** `b62516e` (feat), `f290a8c` (website mirrors)
2. **Task 2:** `624a1f1` (feat), `61cfdd9` (website prose and mirrors)

No plan metadata commit: `.planning/` is never committed in this run.

Tracer feedback gate: automated-only verify, re-run after the Task 1 commit (astronomy data tests and mirror check), passed; no checkpoint.

## Verification run

| Check | Result |
| --- | --- |
| `flutter test --no-pub` (full) | 2835 passed, 12 skipped, 0 failed (baseline 2819 / 12 / 0) |
| Task 2 focused files | 53 passed |
| `flutter analyze --no-pub lib test integration_test` | 0 errors; no warning in a changed file |
| `sync-source.mjs --check` | 121 copies match |
| Website chain after Task 2 | all six commands exit 0 |
| Visual review | Planets and sky, object graph page, at 1440 and 500 wide |
| Ledger `--check-ledger`, `--self-test` | passed |
| SOFA fixture generated twice | byte-identical on this host |

Measured against SOFA (limits fixed first: 0.1 arcsec, 1 s): 272 positions at most 0.029 arcsec; 44 rise and set crossings at most 0.033 s; 49 curve samples within limit. This is model agreement, not catalogue or observational accuracy.

**Not run:** simulator, physical device, release build, CSPICE regeneration of the Phase 11 fixtures, any comparison against an observation or a binary orbit solution, `flutter analyze` over `website/`.

## Network requests

- OpenNGC v20260501 `NGC.csv` and `addendum.csv`: HTTP 200, hashes match the ledger, cached with a manifest entry.
- CDS I/239 extract: VizieR answered 404, TAPVizieR did not connect. One request each, nothing kept.
- All sent `User-Agent: Astr/1.0.0`. No production service, no JPL or CelesTrak call.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Files outside the plan's list**
- `topocentric.dart` gained `fixedSky` (the evaluator needs the frame's observer position); `jpl_operation_coverage.dart` names the record in provenance; the SOFA fixture was added under `test/fixtures/ephemeris/`.

**2. [Rule 2 - Documentation agreement] Statements made false by the change**
- `docs/runtime-contracts.md`, `website/content/planets-sky.mdx` and `website/content/components/object-graph.mdx` said stars use a stored direction. Updated.

**3. [Rule 3] Ledger note**
- `docs/observing-reference-inputs.md` records the OpenNGC fetch and the two failed CDS requests.

**4. Branch**
- Commits are on `main`, as the coordinator directed and the branching strategy `none` allows.

**Total deviations:** 3 auto-fixed, 1 noted. No new dependency.

## Issues Encountered

- **Parallax not extracted** (CDS unavailable). The stars keep unknown distance; effect under 0.8 arcsec.
- **Deep-sky centres have no recorded source.** Differences from OpenNGC: M31 13 arcsec, M42 35 arcsec, M45 6.6 arcmin. The plan keeps the stored values; the must-have "documented source" is met only as "source unrecorded, compared".
- **Sirius and Procyon** are binaries; straight-line motion leaves an expected error of a few arcseconds, unverified.

## Known Stubs

None.

## User Setup Required

None.

## Next Phase Readiness

16-02 can start. For 16-07, the planets page already carries the fixed-sky formula and symbol key. For 16-08, the named case `16-01 Task 2 (listed star)` passed with real records; the parallax extract is the one input still unpinned. CAT-07 stays open.

## Self-Check: PASSED

The six created files exist; `b62516e`, `f290a8c`, `624a1f1` and `61cfdd9` are on `HEAD`.
