---
phase: 14-rebuilt-and-validated-zone-release
plan: "14"
subsystem: zone-calibration
tags: [python, rasterio, scipy, h3, viirs, sqm, cross-validation, preregistration]

# Dependency graph
requires:
  - phase: 14-13
    provides: "Frozen D-03b preregistration version 1 (a9e20de) and the require_committed_prereg guard"
  - phase: 14-09
    provides: "Uncensored total-brightness residuals and the treated ground station set (167 kept stations)"
provides:
  - "scripts/zone_profiles.py: tiled DEFLATE VNL preparation and authalic-sphere geodesic annulus profiles at res-8 cell centres"
  - "calibrate_zones.py profiles and candidate stages, both guarded by require_committed_prereg and preregistered input-hash checks"
  - "scripts/zone_validation.py: leave-one-region-out fit, nested radius choice, paired held-out metrics, adoption, dark-edge and scale decisions"
  - "docs/data/zones/calibration-report.json: measured verdict, calibrated chain NOT adopted, chain legacy-ladder, profile astr-nine"
  - "docs/data/zones/comparator-benchmark.json: common-station comparison and comparator layers marked unavailable or historical"
affects: [14-15, 14-16, zone-release-builder, zone-scale docs]

# Actuals (#2632)
actuals:
  tokens: 37887      # chars/4 over the d8507f0 diff (151,547 chars)
  tasks: 2
  commits: 1         # MEASURED: git rev-list --count a9e20de..d8507f0
plan_head_before: a9e20de71ace489a10f02cf104ed2395b1c04d05
plan_head_after: d8507f0bbb031b70a532495f76f7b2c1d2f01843

# Tech tracking
tech-stack:
  added: []
  patterns:
    - "Guard first: every calibration stage calls require_committed_prereg, then verifies every preregistered input hash before computing"
    - "Held-out results are sealed to data/zones/calibration/held-out.json and hashed before the final refit"
    - "Profiles are written in canonical H3 order and checked by hash on regeneration"

key-files:
  created:
    - scripts/zone_profiles.py
    - scripts/zone_validation.py
    - docs/data/zones/calibration-report.json
    - docs/data/zones/comparator-benchmark.json
  modified:
    - scripts/calibrate_zones.py
    - scripts/test_calibrate_zones.py

key-decisions:
  - "Calibrated chain NOT adopted (D-04): held-out candidate failed absolute bias, RMSE and the improvement margin; release chain is legacy-ladder (astr-zone-legacy-ladder-1) with production scatter fraction 0.06, L 20 km, d0 10 km, beta 2.5, 80 km"
  - "Scale decision is astr-nine: calibrated adoption failed and dark-edge evidence was thin (0 independent groups on either side of 0.08, 18 ambiguous)"
  - "No comparator layer supports a relative accuracy claim (comparativeClaimSupported false): Lorenz 2025 and lightpollutionmap sb_2025 numeric benchmarks unavailable, Falchi 2015 historical context only"
  - "Owner decision 2026-12-09 for 14-15: re-measure the centre-evaluated legacy fallback on the same 130 held-out stations and metrics and publish those as the release's measured limits; this report's adoption verdict stands"

patterns-established:
  - "Failed adoption is a published measured result: failedConditions, requiredRmseImprovement and both chains' metrics stay in the report"

requirements-completed: ["ZREL-01"]

coverage:
  - id: D1
    description: "Reproducible geodesic radial radiance profiles for every kept station from the pinned VNL raster"
    requirement: "ZREL-01"
    verification:
      - kind: unit
        ref: "scripts/test_calibrate_zones.py#test_geodesic_profiles_preserve_pixel_integral_and_hash"
        status: pass
      - kind: unit
        ref: "scripts/test_calibrate_zones.py#test_profile_stage_checks_preregistration_before_hashing_the_raster"
        status: pass
      - kind: other
        ref: "scripts/.venv/bin/python scripts/calibrate_zones.py profiles --check (run twice: 167 stations, SHA-256 52f9179d... both runs, exit 0)"
        status: pass
    human_judgment: false
  - id: D2
    description: "Leave-one-region-out candidate fit with paired candidate and legacy held-out metrics on the same 130 stations"
    requirement: "ZREL-01"
    verification:
      - kind: unit
        ref: "scripts/test_calibrate_zones.py#test_known_amplitude_and_independent_regions"
        status: pass
      - kind: other
        ref: "Task 2 report assertion (preregistrationCommit, chain, adopted, d06 keys) printed: ok legacy-ladder False"
        status: pass
    human_judgment: false
  - id: D3
    description: "Mechanical adoption verdict, dark-edge statistics and scale decision written to calibration-report.json"
    requirement: "ZREL-01"
    verification:
      - kind: unit
        ref: "scripts/test_calibrate_zones.py#test_adoption_and_dark_edge_gates"
        status: pass
    human_judgment: true
    rationale: "Prohibition 'a failed adoption must not be presented as success or omitted (D-04)' is a judgment check on how the result is communicated downstream"
  - id: D4
    description: "Comparator benchmark publishing common-station metrics and explicit blockers for each comparator layer"
    requirement: "ZREL-01"
    verification: []
    human_judgment: true
    rationale: "No automated test asserts comparator-benchmark.json content; layer blockers and claim suppression need reviewer confirmation"

# Metrics
duration: 2min (close-out only; original execution time not recorded)
completed: 2026-12-09
status: complete
---

# Phase 14 Plan 14: Preregistered Candidate Calibration Summary

**The candidate kernel was measured on held-out regions under the frozen preregistration (a9e20de) and was NOT adopted. On 130 held-out stations it failed the absolute-bias, RMSE and improvement-margin conditions, so the release uses the legacy-ladder chain (astr-zone-legacy-ladder-1) with the nine-zone profile.**

## Performance

- **Duration:** 2 min (safe-resume close-out: verification and SUMMARY only. The original execution time was not recorded.)
- **Started:** 2026-12-09T12:50:51Z
- **Completed:** 2026-12-09T12:52:22Z
- **Tasks:** 2 (both already committed in d8507f0)
- **Files modified:** 6

## Measured Adoption Result (D-04)

The calibrated chain was **not adopted**. The verdict comes mechanically from the preregistered rule. It covers pooled, out-of-fold predictions for the eligible bands 1-3 and 4-6: 130 stations in 84 resolution-4 groups. Candidate and legacy were scored on the same station IDs.

| Metric (mag/arcsec²) | Candidate | Legacy | Preregistered target | Result |
|---|---|---|---|---|
| Bias | +0.147 | +0.087 | abs(bias) ≤ 0.10 | **FAILED** |
| RMSE | 0.995 | 1.013 | ≤ 0.30 | **FAILED** |
| RMSE improvement over legacy | 0.017 | n/a | ≥ max(0.05, 10% of legacy) = 0.101 | **FAILED** |
| MAE | 0.450 | 0.537 | not a gate | n/a |
| Exact zone | 42.1% | 36.2% | not a gate | n/a |
| Within one zone | 81.4% | 71.1% | not a gate | n/a |

- `adoption.failedConditions`: "absolute held-out bias", "held-out RMSE", "held-out improvement margin".
- `adoption.chain` = `legacy-ladder`, `modelVersion` = `astr-zone-legacy-ladder-1`. Builder parameters: fraction 0.06, L 20 km, d0 10 km, beta 2.5, rmax 80 km.
- `scaleDecision.profile` = `astr-nine` (edges 0.32 … 40.96, implicit upper bound 0.32). Reasons: adoption failed, and the dark edge failed on groups per side, regional support, sensitivity, specificity, lower confidence bound and natural-sky sensitivity.
- Dark-edge evidence is thin: 0 independent groups below 0.08 and 0 above. 18 groups are ambiguous (Europe 5, North America 8, Oceania 5).
- Across all 167 scored stations, including band 7-9, the candidate RMSE is 1.105 and the legacy RMSE is 1.139.
- 66 held-out stations have |bias| > 0.30 mag. All 66 are tagged "cause unconfirmed". That tag is the preregistered fallback when no local evidence supports a specific cause.
- Final candidate refit, kept only as a record (not used by the release): k 0.0664, L 100 km, d0 1 km, beta 2, rmax 195 km, n 130. The held-out results were sealed before the refit (`heldOutSha256BeforeRefit` c9986f23…).

## Accomplishments

- Station radial profiles come from the pinned VNL raster. The source gz SHA-256 is 3ca90702… and was verified. It was converted to a tiled DEFLATE GeoTIFF; derived SHA-256 8595c20a…. Distances are great-circle distances on the authalic sphere, pixel areas vary with latitude, and each profile is evaluated at the res-8 cell centre. All 167 kept stations have complete coverage.
- Leave-one-region-out fit of the single amplitude k with scipy `least_squares` (soft_l1, f_scale 0.3). L, d0 and beta are fixed by preregistration v1. Each fold chose between 80 km and 195 km by nested inner region folds on its training stations only. 80 km won 2 folds and 195 km won 4.
- `calibration-report.json` records:
  - the preregistration commit and the verified input hashes
  - the profile and derived-raster hashes
  - the folds
  - held-out metrics per stratum (11 strata, equal candidate and legacy n in each) and overall
  - the D-06 results
  - notValidatedBands ["7-9"]
  - exclusions (none)
  - failing stations, the adoption verdict and the scale decision
- `comparator-benchmark.json` publishes the common-station comparison. Lorenz 2025 and lightpollutionmap sb_2025 are marked "numeric benchmark unavailable" and Falchi 2015 "historical context". `comparativeClaimSupported` is false.

## Task Commits

1. **Task 1: Station radial profiles from the pinned raster (true geodesic annuli)**: `d8507f0` (feat)
2. **Task 2: Leave-one-region-out fit, D-06 variants, adoption verdict and the calibration report**: `d8507f0` (feat)

**Plan metadata:** not committed (commit_docs: false; .planning is not committed in this project)

## Files Created/Modified

- `scripts/zone_profiles.py`: tiled raster preparation (8 GiB free-space guard, source and derived hash receipt), `geodesic_km`, `radial_profile`, `collect_profiles`
- `scripts/zone_validation.py`: region folds, amplitude fit, nested radius selection, paired grouped metrics, bootstrap intervals, adoption, dark-edge and scale decisions, report and benchmark writers
- `scripts/calibrate_zones.py`: `verify_prereg_inputs`, the `profiles` stage (with `--check`), and a `candidate` stage that now runs the evaluation
- `scripts/test_calibrate_zones.py`: CandidateTest (geodesic integral and hash, known amplitude and independent regions, adoption and dark-edge gates) and a test that the profiles stage checks the preregistration first
- `docs/data/zones/calibration-report.json`: measured verdict and builder parameters
- `docs/data/zones/comparator-benchmark.json`: comparator protocol results and blockers

## Verification (close-out re-run, 2026-12-09)

| Check | Result |
|---|---|
| Precondition: VNL gz SHA-256 = 3ca90702…84971 | PASS (shasum match) |
| Precondition: at least 8 GiB free | PASS (19 GiB available) |
| `scripts/.venv/bin/python scripts/test_calibrate_zones.py` | PASS: 10 tests OK |
| `calibrate_zones.py profiles --check`, run 1 | PASS: exit 0, 167 stations, 167 complete, SHA-256 52f9179d06ec17af0e56d0a86375f40091008b6ac8d17db74bfa9ccc91af6314 |
| `calibrate_zones.py profiles --check`, run 2 | PASS: exit 0, 167 stations, same SHA-256 |
| Station count = feasibility.json `stationCount` (167) | PASS |
| Task 2 report assertion | PASS: printed `ok legacy-ladder False` |
| preregistrationCommit = `git log -1 --format=%H -- docs/data/zones/preregistration.json` (a9e20de) | PASS |
| `git merge-base --is-ancestor a9e20de d8507f0` | PASS |
| `git ls-files data/zones` prints nothing | PASS |
| heldOut candidate and legacy n equal (130 and 130, shared station list; every stratum equal) | PASS |
| adoption names the chain and lists failedConditions when adopted is false | PASS |
| d06 has rmax, selfScatter, latitudeDistortion, elevation, blueBlindness, maxAccumulator | PASS |

## Decisions Made

- The release chain is legacy-ladder by the preregistered fallback rule. This is a measured failure of the candidate, not a choice.
- The release uses the nine-zone profile. Ten zones would need calibrated adoption plus passing dark-edge evidence, and neither holds.

## Deviations from Plan

### Process Deviations

**1. [Process] Both tasks landed in one commit, so the per-task atomic commit rule was not met**
- **Found during:** Safe-resume close-out
- **Issue:** Task 1 (profiles) and Task 2 (fit, verdict, report) were committed together in `d8507f0`, not one commit per task. `d8507f0` also has the same author timestamp (2026-12-09 18:08:16 +0530) as the 14-15 preflight commit `8582c04`. So the 14-14 work was committed in the same session as the next plan's preflight, and history cannot show when one task ended and the next began.
- **Fix:** None. The owner chose a safe-resume close-out, so no history rewrite and no re-implementation. Every acceptance criterion and the plan verification were re-run against the committed files.
- **Files modified:** none
- **Committed in:** d8507f0

### Observations (not failures of acceptance criteria)

- **Run time granularity:** must_haves truth 1 asks the report to record "the run time". The report has `createdOn: 2026-12-09`, which is what the Task 2 action specifies, but it is a date with no time of day.
- **Behaviour tests not present:** Three `<behavior>` bullets have no dedicated test: seed determinism of the fold builder, an assertion that variant choice uses only fold-training stations, and failure tags on synthetic failing stations. The code paths exist: `select_radius` receives only `training`, and tags come from the preregistered fallback. The acceptance criteria tests (shared spatial groups rejected, equal paired n, thin, failed and passed dark-edge branches) are present and pass.
- **Fixed shape parameters:** The action text says "fit k, L, d0 and beta". Preregistration v1 freezes `freeParameters: ["k"]` with L 100 km, d0 1 km, beta 2 fixed. The implementation follows the preregistration, which the action says governs. This also matches the truth "one identifiable fitted amplitude".
- **D-06 selfScatter** is reported as "fixed in candidate" (the same kernel applied to the centre pixel-footprint mean), not as a tested variant comparison.

---

**Total deviations:** 1 process deviation (combined commit). No auto-fixes, and no code or data changed during close-out.
**Impact on plan:** Traceability only. The artifacts and verdict are unchanged and verified.

## Issues Encountered

None during close-out. The second `profiles --check` run reproduced the profile hash exactly.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness

- **Ready for 14-15, under the owner decision of 2026-12-09.** The 14-15 preflight (`docs/data/zones/build-pilot.json`, status `blocked-before-global-pilot`) found a problem with this report's legacy fallback metrics: they were measured on the shipped MAX-valued field. When the same scatter recipe is evaluated at H3 cell centres, 26 of the 130 held-out ladder labels change and 3 sparse classifications change. The owner chose to re-measure the centre-evaluated fallback in 14-15 on the same held-out stations and metrics, and to publish those numbers as the release's measured limits.
- **This report's adoption verdict stands.** The candidate failed the absolute targets regardless of the baseline: bias +0.147 against ≤ 0.10, and RMSE 0.995 against ≤ 0.30. Only the improvement-margin condition depends on the legacy baseline. The legacy numbers in this report (bias +0.087, RMSE 1.013) are the MAX-field baseline and must not be published as the release's limits.
- The builder reads `adoption.chain` = legacy-ladder and `adoption.parameters` from calibration-report.json. The scale profile is astr-nine.
- Plan 14-12 is unrelated to this plan and is untouched.

---
*Phase: 14-rebuilt-and-validated-zone-release*
*Completed: 2026-12-09*

## Self-Check: PASSED

- FOUND: scripts/zone_profiles.py, scripts/zone_validation.py, scripts/calibrate_zones.py, scripts/test_calibrate_zones.py
- FOUND: docs/data/zones/calibration-report.json, docs/data/zones/comparator-benchmark.json
- FOUND: commit d8507f0 (ancestor of HEAD)
- No changes since d8507f0 to the plan's committed artifacts or preregistration.json. website/content/zone-scale.mdx (owner edits) untouched.
