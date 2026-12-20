---
phase: 16-per-family-observing-support
plan: "03"
subsystem: data
tags: [small-bodies, orbit-propagation, two-body, jpl-sbdb, horizons, cspice, photometry]

requires:
  - phase: 16-per-family-observing-support
    provides: 16-09 input ledger and approval A; 16-02 typed observing contract
  - phase: 11-astronomy-replacement
    provides: DE442s kernel, site/time/frame chain and certified event search
provides:
  - SmallBodyPropagator for elliptic, parabolic and hyperbolic perihelion elements
  - SmallBodyObserving with position, daily events and labelled magnitude behind ICatalogueObserving
  - IHeliocentricObservingEphemeris (sighting and daily events) on JplObservingEphemeris
  - SmallBodyOrbitInput elements, kind, quality and photometry fields
  - measured 365-day windows for asteroid, comet, near-parabolic and hyperbolic classes
affects: [16-05, 16-06, 16-07, 16-08, 18]

actuals:
  tokens: 43600
  tasks: 2
  commits: 4
plan_head_before: 03229c68ca2f3418e8ceca557f04f9342fb94988
plan_head_after: bbef8eec6581193a6508067bb7f225c46c0d9ce3

tech-stack:
  added: []
  patterns:
    - "Thresholds are committed before the first comparison; a test derives each window from the reference data and requires the product constant to equal it"
    - "Every refusal is a typed cause with a null computation; a kernel or calculation failure is not-computed, never a refusal"

key-files:
  created:
    - lib/core/engine/ephemeris/small_body_propagation.dart
    - lib/features/catalog/data/services/small_body_observing.dart
    - scripts/ephemeris/generate_small_body_reference.py
    - test/features/catalog/data/services/small_body_observing_test.dart
    - test/fixtures/ephemeris/small_body_conics_reference.json
    - docs/small-body-qualification.md
  modified:
    - lib/core/engine/ephemeris/topocentric.dart
    - lib/features/astronomy/data/jpl_observing_ephemeris.dart
    - lib/features/astronomy/domain/services/i_observing_ephemeris.dart
    - lib/features/catalog/domain/services/i_catalogue_observing.dart
    - lib/features/catalog/data/services/catalogue_observing_impl.dart
    - test/features/catalog/domain/identity/natural_satellite_observing_test.dart
    - docs/observing-reference-inputs.md
    - docs/catalogue-spec.md
    - docs/runtime-contracts.md
    - website/content/source (two mirrors)

key-decisions:
  - "Two-body motion is enough for the 0.5 degree bar inside 365 days of the element epoch for all four classes; no perturbation integration was built"
  - "The predeclared 1 au Jupiter refusal stays although it refuses 3I/ATLAS intervals where two-body error was under 0.1 degrees"
  - "A position carries no magnitude (NaN); brightness is only returned as a labelled estimate"
  - "Crossings slower than 0.1 degrees a minute, and absent events on grazing days, are indeterminate"

requirements-completed: []

coverage:
  - id: D1
    description: "Conic states, synthetic topocentric directions and rise/set agree with CSPICE for elliptic, both near-parabolic sides, exact parabola and hyperbolic orbits"
    requirement: CAT-07
    verification:
      - kind: integration
        ref: "test/features/catalog/data/services/small_body_observing_test.dart#CSPICE"
        status: pass
    human_judgment: false
  - id: D2
    description: "Seven real objects are within 0.029 degrees and 0.14 s of JPL Horizons inside their windows, and a close Earth approach is refused (local-only dataset)"
    requirement: CAT-07
    verification:
      - kind: integration
        ref: "test/features/catalog/data/services/small_body_observing_test.dart#real objects against JPL Horizons"
        status: pass
    human_judgment: false
  - id: D3
    description: "Stale, poorly determined, unsupported, sungrazing and close-approach inputs compute neither position nor rise/set and give one cause"
    requirement: CAT-07
    verification:
      - kind: unit
        ref: "test/features/catalog/data/services/small_body_observing_test.dart#limits fail closed"
        status: pass
    human_judgment: false
  - id: D4
    description: "JPL H, G and M1, K1 estimates are labelled and match Horizons to 0.002 mag; missing or mismatched parameters stay unknown"
    requirement: CAT-07
    verification:
      - kind: integration
        ref: "test/features/catalog/data/services/small_body_observing_test.dart#estimated brightness"
        status: pass
    human_judgment: false
  - id: D5
    description: "Acceptance of the coverage gap: many comets have JPL epochs years old and read unsupported today"
    verification: []
    human_judgment: true
    rationale: "A product decision on whether epoch-limited coverage satisfies CAT-07 or perturbation integration is needed."

duration: about 29 min
completed: 2026-12-19
status: complete
---

# Phase 16 Plan 03: Comet and asteroid calculation and qualification Summary

**Comets and asteroids now get a position, rise and set and a labelled brightness estimate from a JPL perihelion orbit, within 365 days of its epoch, with every other case refused with a reason.**

## Performance

- **Duration:** about 29 minutes
- **Started:** 2026-12-19T16:29Z
- **Completed:** 2026-12-19T16:58Z
- **Tasks:** 2 of 2

## Accomplishments

- Tracer: (4) Vesta from typed elements through the adapter, within 0.022 degrees and 0.2 s of Horizons.
- Window rule passed at 365 days for every class; largest errors 0.025 (asteroid), 0.026 (comet), 0.029 (near-parabolic) and 0.094 degrees (hyperbolic).
- CSPICE: states to 2.1e-15, directions to 1.3 arcsec, events to 0.14 s.

## Task Commits

0. **Preregistration:** `c2b668a` (docs) thresholds and cases, before any comparison
1. **Task 1 (tracer):** `40775f5` (feat)
2. **Task 2:** `3fb2af8` (feat)
3. **Website mirrors:** `bbef8ee` (docs)

No plan metadata commit: `.planning/` is never committed in this run.

Tracer feedback gate: automated-only verify, re-run after the Task 1 commit (19 passed); no checkpoint.

## Network and downloads

All cached in `data/reference-cache/` (git-ignored) with hash, address and time in `manifest.json`.

| What | Requests | Identified as |
| --- | --- | --- |
| JPL SBDB lookups | 7 | `Astr/1.0.0 (https://github.com/vansh-fyi/Astr)` |
| JPL Horizons element, sample and day tables | 23 | same |
| NAIF `naif0012.tls`, `pck00011.tpc`, `earth_620120_260806.bpc` | 3 | `Astr/1.0.0`; hashes match the repository pins |
| SpiceyPy 8.2.0, pyerfa 2.0.1.5, numpy 2.5.4 wheels (`pip download` of `scripts/ephemeris/requirements.txt`) | pip | pip's own; SpiceyPy and pyerfa hashes match the ledger |

The wheels were installed offline into a temporary venv. No production call, no personal detail.

## Verification run

| Check | Result |
| --- | --- |
| `flutter test --no-pub` (full) | 2880 passed, 12 skipped, 0 failed (baseline 2855 / 12 / 0) |
| New test file without the local dataset | 20 passed, 5 skipped |
| `flutter analyze --no-pub lib test integration_test` | 0 errors; no warning in a changed file |
| Ledger `--write-table`, `--self-test`, `--check-ledger` | passed |
| Website: `tsc`, lint, build, build:turbo, check, check `--http prod` | all passed |
| `sync-source.mjs --check` | 121 copies match |

**Not run:** web (`flutter build web`) or native compile, simulator, physical device, release build, visual review (no rendered excerpt changed).

## Decisions Made

See `key-decisions`.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] The solver did not converge for strong hyperbolas**
- **Found during:** Task 2, by a new energy and angular momentum test.
- **Issue:** eccentricity 6 or 50 far from perihelion threw; 3I/ATLAS has e = 6.1.
- **Fix:** an analytic root bound for each conic. **Commit:** `3fb2af8`

**2. [Rule 3 - Blocking] Files outside the plan's list**
- The heliocentric operations in `topocentric.dart`, `jpl_observing_ephemeris.dart` and `i_observing_ephemeris.dart`; element fields in `i_catalogue_observing.dart`; routing in `catalogue_observing_impl.dart`; the 16-02 test (elements are now required); the CSPICE fixture.
- **Commits:** `40775f5`, `3fb2af8`

**3. [Rule 2 - Accuracy] Stale statements and unpinned inputs**
- `catalogue-spec.md` and `runtime-contracts.md` said comets were unsupported; the ledger now pins the fetched files, which its own rule requires before use.

**4. Extra commits and branch**
- A separate preregistration commit and a website mirror commit. Commits are on `main`, as directed.

**Total deviations:** 1 bug fixed, 2 scope additions, 1 noted. No new app dependency.

## Issues Encountered

- **Coverage today is narrow for comets.** SBDB states one epoch per solution. On 2026-12-19 only 3 of the 7 reference objects (Vesta, Eros, 3I/ATLAS) are inside 365 days; 10P (epoch 2018), 2P, C/2025 A6 and C/2023 A3 read unsupported. Options: perturbation integration on DE442s (allowed by the plan if the model is judged inadequate), or a source of current-epoch elements (Horizons is declined at runtime). Needs a decision before 16-07 words the science page and before 16-08 accepts CAT-07.
- **Horizons API version.** Responses report signature version 1.2; the ledger rows are named 1.3 after the documentation page. Approval A named the service. Noted in the ledger.
- The orbit's own uncertainty is not evaluated; condition code and data arc stand in for it. Seven objects do not bound the population.

## Known Stubs

None.

## User Setup Required

None.

## Next Phase Readiness

- 16-05 and 16-06 build `SmallBodyOrbitInput` with `source: 'jpl-sbdb'`, `schemaVersion: 1`, elements in ecliptic J2000, `epoch` read in TDB, plus `condition_code`, `data_arc` and H, G or M1, K1. Check that the SBDB solution matches the object's identity there; this plan only checks the object ID.
- 16-07 owns the science page (0.5 degree bar, 365 days, the refusals) and the examples.
- CAT-07 stays open.

## Self-Check: PASSED

The six created files exist; `c2b668a`, `40775f5`, `3fb2af8` and `bbef8ee` are on `HEAD`.
