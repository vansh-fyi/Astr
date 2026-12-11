---
phase: 14-rebuilt-and-validated-zone-release
plan: "23"
subsystem: zone-calibration
tags: [preregistration, d-03b, vnl-2025, cross-validation, python, calibration-report]

requires:
  - phase: 14-22
    provides: "Committed preregistration version 2 (99b4385) with window.sensitivity [2025], window.reportOnlySlices [2024] and fallbackRecipe"
  - phase: 14-21
    provides: "zone_profiles.vnl_source registry, tiled vnl-2025.tif, calibration-report-2024.json at its versioned path"
provides:
  - "zone_validation.py takes gating slices, report-only slices, the fallback recipe and profile provenance from the committed preregistration"
  - "docs/data/zones/calibration-report.json for the 2025 input under preregistration version 2, with previousVintage against the 2024 report"
  - "docs/data/zones/comparator-benchmark.json for the 2025 input, with preregistrationVersion"
affects: [14-24, 14-25, 14-26, zone-release-builder]

actuals:
  tokens: 21853      # chars/4 over the 99b4385..db405bb diff (87,411 chars)
  tasks: 2
  commits: 3         # MEASURED: git rev-list --count 99b4385..HEAD
plan_head_before: 99b4385d5aee6865545be7a50b4f8cb022aad288
plan_head_after: db405bbcecc7ffc708812d96c4c85cdce562173c

tech-stack:
  added: []
  patterns:
    - "Every input-dependent rule in the evaluation comes from the committed preregistration: year slices, the fallback recipe, the VNL raster and its pinned hash"
    - "A previous-vintage report is parsed only after its SHA-256 matches a pinned value and the preregistration's declared value"

key-files:
  created: []
  modified:
    - scripts/zone_validation.py
    - scripts/test_calibrate_zones.py
    - docs/data/zones/calibration-report.json
    - docs/data/zones/comparator-benchmark.json

key-decisions:
  - "2025 input, preregistration version 2: the calibrated chain is NOT adopted (D-04). It failed the absolute held-out bias, held-out RMSE and improvement-margin conditions, the same three as 2024. The chain is legacy-ladder with recipe legacy-scatter-footprint-nearfield-v3, and the scale profile is astr-nine. This is a mechanical result, not a choice."
  - "The year step is isolated: the held-out station lists (130 and 167) and the legacy metrics are identical to the 2024 report"

patterns-established:
  - "Gating and report-only sensitivity slices live under separate report keys (referenceSensitivity and referenceSensitivityReportOnly). adoption_decision reads only the first."

requirements-completed: ["ZREL-01"]

coverage:
  - id: D1
    description: "Slices, fallback recipe, registry-based profile provenance, report lineage, previousVintage and the two-chain selfScatter are read from the preregistration (zone_validation.py)"
    requirement: "ZREL-01"
    verification:
      - kind: unit
        ref: "scripts/test_calibrate_zones.py#PreregDrivenEvaluationTest (10 tests); full suite 57 tests OK"
        status: pass
      - kind: other
        ref: "gsd-tools check tdd-red-evidence on the RED run: RED_EVIDENCE_OK (target test_version_two_gating_and_report_only_slices_come_from_the_window)"
        status: pass
    human_judgment: false
  - id: D2
    description: "2025 station profiles reproduce their hash (167 stations, all complete)"
    requirement: "ZREL-01"
    verification:
      - kind: other
        ref: "scripts/.venv/bin/python scripts/calibrate_zones.py profiles --check (exit 0, 167 stations, SHA-256 76d8a516...)"
        status: pass
    human_judgment: false
  - id: D3
    description: "2025 calibration report under preregistration version 2, descending from the version 2 commit, with previousVintage against the SHA-checked 2024 report"
    requirement: "ZREL-01"
    verification:
      - kind: other
        ref: "Task 2 report assertion printed: ok legacy-ladder False astr-nine {'130': True, '167': True} True"
        status: pass
      - kind: other
        ref: "git merge-base --is-ancestor <prereg commit> <report commit> and the 2024 report SHA-256 check printed: ok"
        status: pass
    human_judgment: true
    rationale: "Prohibition D-04 (a failed adoption must not be presented as success, and the 2024 result must not be hidden) is a judgment check on how the result is communicated downstream"
  - id: D4
    description: "2025 comparator benchmark with preregistrationVersion and unchanged layer blockers"
    requirement: "ZREL-01"
    verification: []
    human_judgment: true
    rationale: "No automated test asserts comparator-benchmark.json content. Layer blockers and claim suppression need reviewer confirmation."

duration: 5min
completed: 2026-12-09
status: complete
---

# Phase 14 Plan 23: 2025 calibration under preregistration version 2 Summary

**The 14-14 measurement was re-run on the VNL 2025 input under preregistration version 2 (99b4385). The calibrated chain is again NOT adopted. It failed absolute bias, RMSE and the improvement margin, so the release stays on legacy-ladder, recipe legacy-scatter-footprint-nearfield-v3, with nine zones. The held-out stations and legacy metrics are identical to 2024, so the only difference between the two runs is the input year.**

## Performance

- **Duration:** about 5 min
- **Started:** 2026-12-09T18:16:12Z
- **Completed:** 2026-12-09T18:21:07Z
- **Tasks:** 2 of 2
- **Files modified:** 4

## Measured Adoption Result (D-03, D-04)

The verdict was computed mechanically by the unchanged preregistered code paths. Folds, radius selection, amplitude fit, paired metrics, bootstrap, adoption conditions, dark-edge statistics and scale_decision were not changed.

| | 2024 (version 1, a9e20de) | 2025 (version 2, 99b4385) |
|---|---|---|
| Adopted | false | **false** |
| Chain | legacy-ladder | legacy-ladder |
| failedConditions | absolute held-out bias, held-out RMSE, held-out improvement margin | absolute held-out bias, held-out RMSE, held-out improvement margin |
| Scale profile | astr-nine | astr-nine |
| Required RMSE improvement | 0.101 | 0.101 |

`previousVintage.verdictChanged` is false and `scaleChanged` is false.

### Held-out metrics, pooled eligible bands 1-3 and 4-6 (130 stations, 84 groups)

| Metric (mag/arcsec²) | Candidate 2024 | Candidate 2025 | Difference | Legacy 2024 | Legacy 2025 |
|---|---|---|---|---|---|
| Bias | +0.147 | +0.149 | +0.002 | +0.087 | +0.087 |
| MAE | 0.450 | 0.451 | +0.000 | 0.537 | 0.537 |
| RMSE | 0.995 | 0.999 | +0.003 | 1.013 | 1.013 |
| Exact zone | 42.1% | 46.9% | +4.8 pts | 36.2% | 36.2% |
| Within one zone | 81.4% | 81.4% | 0 | 71.1% | 71.1% |

Targets: abs(bias) ≤ 0.10 (failed), RMSE ≤ 0.30 (failed), RMSE improvement ≥ 0.101 over legacy (failed: 1.013 − 0.999 = 0.014).

All scored stations, including band 7-9 (167 stations, 107 groups): candidate RMSE 1.105 (2024) and 1.106 (2025); legacy RMSE 1.139 in both years. Every stratum has equal candidate and legacy n (11 strata).

64 held-out stations have |bias| > 0.30 mag (66 in 2024). All are tagged "cause unconfirmed".

Final candidate refit, kept only as a record: k 0.0635, L 100 km, d0 1 km, beta 2, rmax 195 km, n 130. Outer folds chose 80 km twice and 195 km four times, as in 2024.

### Reference-atmosphere sensitivity

Gating (`referenceSensitivity`, read by adoption_decision):

| Scenario | Matched groups | Mean shift | 95% interval | Status |
|---|---|---|---|---|
| AOD ≤ 0.08 | 84 | −0.012 | [−0.025, −0.002] | supported |
| AOD ≤ 0.10 | 84 | −0.016 | [−0.036, +0.000] | supported |
| 2025 only (window.sensitivity) | 30 | +0.003 | [−0.005, +0.011] | supported |

Report-only (`referenceSensitivityReportOnly`, never gates):

| Scenario | Matched groups | Mean shift | 95% interval | Status |
|---|---|---|---|---|
| 2024 only (window.reportOnlySlices) | 48 | +0.001 | [−0.007, +0.012] | supported |

In 2024, under version 1, the gating "2024 only" slice had 48 groups, +0.001, supported. The 14-22 risk that the 2025 slice might have fewer than 20 groups did not happen: it has 30. Reference-atmosphere equivalence is not one of the failed conditions in either year.

Dark edge: 0 independent groups below 0.08, 0 above, 18 ambiguous (same as 2024). Every natural-sky scenario fails the dark-edge gate, so ten zones are not available.

### Previous vintage checks

- `heldOutStationsIdentical`: {"130": true, "167": true}. `heldOutStationDifferences` is empty.
- `legacyMetricsIdentical`: true. The legacy comparator reads the shipped release, so this is expected.
- The 2024 report was read only after its SHA-256 matched 651fcb5d…1163d6. It also matched the preregistration's `supersedes.resultsReport.sha256`.

## Branch outcome (Task 2)

None of the plan's checkpoint or stop branches fired:
- Station lists identical and legacy metrics identical, so there was no implementation-fault stop.
- adopted is false and the profile is astr-nine, so there is no calibrated or ten-zone checkpoint.
- Station lists are the same as 2024, so 14-25's same-stations precondition holds.

The report and benchmark were committed on the normal path.

## Accomplishments

- `sensitivity_reports` builds one gating "<year> only" scenario for each year in `window.sensitivity` and reports `window.reportOnlySlices` under `referenceSensitivityReportOnly`. There is no year literal left in the function. A version 1 plan still gives exactly the version 1 set: the AOD cutoffs plus "2024 only", with no report-only key.
- `adoption_record`: when adoption fails, the parameters come from `fallbackRecipe.parameters` and `adoption.recipe` from `fallbackRecipe.id`. Version 1 keeps the 14-14 constants (`LEGACY_CONFIGURATION`) and has no recipe key.
- `load_profiles` selects the tiled raster through `zone_profiles.vnl_source(inputs.vnlGzipSha256)`. It fails when the receipt's source hash differs, when its derived hash differs from the tiled file, or (version 2) when it differs from `inputs.vnlDerivedSha256`.
- The report carries `preregistrationVersion`, `supersedes` (version 1 commit and SHA-256, and the 2024 report path and SHA-256), `previousVintage`, and a two-chain `d06.selfScatter`. In selfScatter, the candidate is the kernel at true distances, unchanged. The fallback names `legacy-scatter-footprint-nearfield-v3`, the near-field rule and evaluation step F6, measured by 14-25. The benchmark gains `preregistrationVersion`.
- 2025 profiles: 167 stations, all with complete coverage, SHA-256 76d8a516c545dc0e1f9a2779abca80c30d20d0dc800143a251a878f3a37fc49b, reproduced by `--check`. The receipt records source 55cdc85d…, derived f90938fa…, and preregistration commit 99b4385.

## Task Commits

1. **Task 1 RED: failing tests for preregistered slices, fallback recipe and previous vintage:** `674d7de` (test)
2. **Task 1 GREEN: read slices and the fallback recipe from the preregistration:** `8495037` (feat)
3. **Task 2: record the 2025 calibration report and comparator benchmark:** `db405bb` (docs)

**Plan metadata:** not committed (commit_docs: false)

## TDD Gate Compliance

- RED `674d7de`: 10 new tests. 8 failed and 2 passed. The 2 that passed are the version 1 scenario test and the adoption-gating test, which guard behaviour that already existed. The target test `test_version_two_gating_and_report_only_slices_come_from_the_window` failed on its list assertion, because the code returned `2024 only` where `2025 only` was expected. That is the hard-coded slice. `gsd-tools check tdd-red-evidence` returned RED_EVIDENCE_OK (unittest format). Semantic assessment: the target ran and failed for the intended reason. It was not an import, fixture or syntax fault. The other failures were ImportErrors for the new helpers and the provenance error from the hard-coded 2024 TILED path.
- GREEN `8495037`: 57 tests OK. test_zone_legacy_centre.py, test_build_zone_release.py and test_zone_legacy_recipe.py also pass.
- No refactor commit was needed.

## Files Created/Modified

- `scripts/zone_validation.py`: year slices from the window, the report-only key, `adoption_record`, `report_lineage`, `self_scatter`, `previous_vintage`, registry-based `load_profiles`, and preregistrationVersion in the benchmark
- `scripts/test_calibrate_zones.py`: `PreregDrivenEvaluationTest` (10 tests) with synthetic plans, stations and a 2024-report fixture under a patched expected hash
- `docs/data/zones/calibration-report.json`: 2025 report under version 2
- `docs/data/zones/comparator-benchmark.json`: 2025 benchmark under version 2

## Decisions Made

None beyond the plan. The verdict and scale profile are mechanical outputs of the preregistered rule.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] The hard-coded "2024 only" slice in sensitivity_reports was fixed before any candidate run**
- **Found during:** pre-run follow-up recorded in the 14-22 SUMMARY (Task 1 of this plan)
- **Issue:** `sensitivity_reports` hard-coded `("2024 only", …)`. That would have gated adoption on the 2024 slice, contradicting frozen version 2 and the owner's choice.
- **Fix:** gating slices now come from `window.sensitivity` and report-only slices from `window.reportOnlySlices`, under a separate key that `adoption_decision` never reads. Tests were written first.
- **Files modified:** scripts/zone_validation.py, scripts/test_calibrate_zones.py
- **Verification:** the RED target failed for the right reason, then GREEN passed with 57 tests
- **Committed in:** 674d7de (RED), 8495037 (GREEN)
- Note: zone_validation.py is in this plan's files_modified, and Task 1 covers the change. It is recorded as Rule 3 because the orchestrator asked for that.

**2. [Rule 2 - Missing check] Two extra provenance checks**
- **Found during:** Task 1
- **Issue:** the plan asked load_profiles to fail on a differing source or derived hash, and previousVintage to check the pinned SHA-256. Neither tied the run to the preregistration's own declared values.
- **Fix:** for version 2, `load_profiles` also requires the receipt's derived hash to equal `inputs.vnlDerivedSha256`. `previous_vintage` also requires the preregistration's `supersedes.resultsReport.sha256` to equal the file's digest.
- **Files modified:** scripts/zone_validation.py
- **Committed in:** 8495037

**3. [Scope addition, reporting only] previousVintage reports a little more than the minimum**
- It also gives allScored metrics side by side, `heldOutStationDifferences` (empty this time) and a `legacyNote`. The plan's assertion keys are unchanged.

---

**Total deviations:** 2 auto-fixed (1 blocking, 1 missing check) and 1 reporting addition.
**Impact on plan:** these only add correctness and traceability. No preregistered evaluation logic changed.

## Issues Encountered

None. The RED evidence record is in `.planning/phases/14-rebuilt-and-validated-zone-release/.red/14-23-red.json` and is not committed.

## Constraints honoured

- No production calls.
- preregistration.json, calibration-report-2024.json and comparator-benchmark-2024.json are unchanged; `git diff --quiet HEAD` passes on all three.
- 14-12, website/content/zone-scale.mdx and .planning/ were not touched or staged.
- No rasters were staged; `git ls-files data/zones` prints nothing.
- No permission was denied.

## User Setup Required

None.

## Next Phase Readiness

- **14-24 and 14-25 can proceed.** The builder reads `adoption.chain` = legacy-ladder, `adoption.recipe` = legacy-scatter-footprint-nearfield-v3 and `adoption.parameters` = fraction 0.06, L 20 km, d0 10 km, beta 2.5, rmax 80 km. The scale profile is astr-nine. The 130 and 167 held-out station lists match 2024, so 14-25's same-stations precondition holds.
- Still on the 2024 `zone_profiles.TILED` alias: zone_legacy_centre.py, zone_fallback_evaluation.py and build_zone_release.py. The zone_profiles comment says plan 14-26 removes the alias once every importer selects its input through VNL_SOURCES. 14-25 (fallback evaluation, step F5 year change) has to switch zone_fallback_evaluation.py to the registry before it measures the 2025 field.
- The candidate's legacy comparison uses the shipped MAX-field baseline (legacy RMSE 1.013), as in 14-14. The release's measured limits come from the centre-evaluated fallback evaluation in 14-25, not from this report's legacy column.

---
*Phase: 14-rebuilt-and-validated-zone-release*
*Completed: 2026-12-09*

## Self-Check: PASSED

- FOUND: scripts/zone_validation.py, scripts/test_calibrate_zones.py, docs/data/zones/calibration-report.json, docs/data/zones/comparator-benchmark.json
- FOUND commits on HEAD: 674d7de, 8495037, db405bb
- Re-run: test_calibrate_zones.py 57 tests OK. profiles --check exit 0 with an identical hash. The report assertion printed ok. The descendant and 2024-hash check printed ok.
