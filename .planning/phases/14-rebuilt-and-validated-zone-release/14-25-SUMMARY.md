---
phase: 14-rebuilt-and-validated-zone-release
plan: "25"
subsystem: zone-calibration
tags: [fallback-evaluation, near-field, vnl-2025, preregistration-v2, d-04, legacy-ladder, python, tdd]

requires:
  - phase: 14-23
    provides: "2025 calibration report (752a98de…), not adopted: chain legacy-ladder, recipe legacy-scatter-footprint-nearfield-v3, previousVintage.heldOutStationsIdentical true for 130 and 167"
  - phase: 14-24
    provides: "Recipe.near own-block, station_near_field and the near-aware station_field; builder ALGORITHM_VERSION astr-release-builder-3"
provides:
  - "zone_fallback_evaluation.py version 3 only: STEPS_V3 (F1, F5 not run), registry-selected 2025 raster, hash-cited v1 and v2, preregistrationDeviation, createdOn-insensitive --check, production_scatter(recipe, raster) with a per-raster cache"
  - "docs/data/zones/fallback-nearfield-evaluation.json: the release field's measured limits on 2025 and the step decomposition, stationValues SHA-256 23964cc5…"
  - "zone_legacy_centre.py reads the raster named in each work item, selected through zone_profiles.vnl_source"
affects: [14-26, zone-release-builder, 14-15-gate]

actuals:
  tokens: 75263      # chars/4 over the 59578d4..c6023c2 diff (301,052 chars; most of it is the artifact JSON)
  tasks: 2
  commits: 2         # MEASURED: git rev-list --count 59578d4..HEAD
plan_head_before: 59578d4d3dcd464f1539ff793963ecd029721d34
plan_head_after: c6023c25ade5a20909ecec28b17bb4a753fe5a8b

tech-stack:
  added: []
  patterns:
    - "A step table can hold notRun rows: they carry a reason and no metrics, and every measured row is compared with the nearest earlier measured step"
    - "--check compares the regenerated document with the committed one after copying the committed createdOn, so only the date may differ"
    - "The production-scatter cache is keyed per raster (first 16 hex of its SHA-256), so caches for different inputs never overwrite each other"

key-files:
  created:
    - scripts/test_zone_fallback_evaluation.py
    - docs/data/zones/fallback-nearfield-evaluation.json
  modified:
    - scripts/zone_fallback_evaluation.py
    - scripts/zone_legacy_centre.py
    - scripts/build_zone_release.py

key-decisions:
  - "Owner decision 2026-12-10, quoted: \"Drop the 2024 map entirely.\" No code path in zone_fallback_evaluation.py or zone_legacy_centre.py opens, hashes or compares against the 2024 raster or its tiled derivative. The version 1 and version 2 modes were removed; their artifacts are cited by SHA-256 and unchanged."
  - "Owner decision 2026-12-10, quoted: \"Record F5 as not run.\" Preregistration version 2 (99b4385) stays frozen. F1 and F5 carry status notRun with the reason \"not run: owner removed the 2024 input on 2026-12-10\", and preregistrationDeviation quotes fallbackRecipe.measurement verbatim. There is no version 3 preregistration."
  - "Release field measured limits on 2025 (F8, 130 stations, 84 groups): bias +0.151, MAE 0.508, RMSE 1.015, exact 40.1%, within one 78.0%. meetsTargets is false. The legacy chain is released with measured limits (D-04); this plan does not judge the numbers."
  - "The near-field step (F6 against F4) changes 7 labels among the 130 held-out stations (11 of 167), every one up by one zone, and no sparse status. On the held-out set it moves bias by -0.011 and RMSE by -0.003."

patterns-established:
  - "An evaluation that cannot measure a preregistered step records it as notRun with the owner's reason and quotes the preregistered text verbatim in a preregistrationDeviation block; the preregistration itself is not edited"

requirements-completed: ["ZREL-01"]

coverage:
  - id: D1
    description: "Version 3 evaluation: STEPS_V3 with F1 and F5 not run, notRun-aware decomposition and changed_stations (F6 attributed to nearField), pinned inputs with named failures, the shipped check before any write, preregistrationDeviation, createdOn-insensitive --check, per-raster production_scatter"
    requirement: "ZREL-01"
    verification:
      - kind: unit
        ref: "scripts/test_zone_fallback_evaluation.py (26 tests OK)"
        status: pass
      - kind: other
        ref: "gsd-tools check tdd-red-evidence: RED_EVIDENCE_OK (target test_no_centre_pixel_or_footprint_mode_remains)"
        status: pass
      - kind: other
        ref: "2024-raster grep gate over zone_fallback_evaluation.py and zone_legacy_centre.py printed: ok"
        status: pass
    human_judgment: false
  - id: D2
    description: "zone_legacy_centre.sample_group opens the raster named in its work item; main selects it through vnl_source and checks derivedRasterSha256"
    requirement: "ZREL-01"
    verification:
      - kind: unit
        ref: "scripts/test_zone_fallback_evaluation.py#LegacyCentreRasterTest; scripts/test_zone_legacy_centre.py (1 test OK)"
        status: pass
    human_judgment: false
  - id: D3
    description: "build_zone_release.plan() passes config.raster to production_scatter"
    requirement: "ZREL-01"
    verification:
      - kind: unit
        ref: "scripts/test_build_zone_release.py (31 tests OK)"
        status: pass
    human_judgment: false
  - id: D4
    description: "fallback-nearfield-evaluation.json (version 3) with the nine-step table, F1 and F5 not run, the deviation block and the calibration report's station lists; v1, v2, preregistration and both calibration reports unchanged"
    requirement: "ZREL-01"
    verification:
      - kind: other
        ref: "scripts/.venv/bin/python scripts/zone_fallback_evaluation.py --check (exit 0, identical except createdOn)"
        status: pass
      - kind: other
        ref: "Plan Task 2 artifact assertion printed: ok 0.151 1.015 0.401 0.78"
        status: pass
      - kind: other
        ref: "Plan Task 2 hash and unchanged-file gate printed: ok"
        status: pass
    human_judgment: true
    rationale: "The owner reviews the preregistration deviation (F1 and F5 not run) and the measured limits at the 14-15 gate. Whether the deviation is acceptable is the owner's call, not a test."

duration: 8min
completed: 2026-12-10
status: complete
---

# Phase 14 Plan 25: Fallback evaluation v3 on the 2025 input Summary

**The legacy-ladder release field (footprint-mean D, production scatter S and the own-block near-field term N, float32 r, sparse omission) is now measured on the 2025 input only, on the calibration report's 130 held-out and 167 scored stations. Measured limits: bias +0.151, RMSE 1.015, exact 40.1%, within one 78.0%. The near-field term has its own step (F6 against F4). F1 and F5 are recorded as not run because the owner removed the 2024 input, and the deviation from preregistration version 2 is written into the artifact.**

## Owner decisions applied (2026-12-10, quoted)

- "Drop the 2024 map entirely." No step reads, hashes, compares against or recomputes from the 2024 VNL raster or its tiled derivative. The raster is selected only through `zone_profiles.vnl_source(report inputHashes.vnlGzipSha256)`.
- "Record F5 as not run." Preregistration version 2 is unchanged (`git diff --quiet` passes). F5 and F1 carry `status: notRun`, the reason "not run: owner removed the 2024 input on 2026-12-10", and a `preregistrationDeviation` block quotes `fallbackRecipe.measurement` verbatim. No version 3 preregistration was written.

## Performance

- **Duration:** about 8 min
- **Started:** 2026-12-10T04:21:54Z
- **Completed:** 2026-12-10T04:30Z
- **Tasks:** 2 of 2
- **Files modified:** 5 (2 created, 3 modified)
- **Measurement run:** 27 s, including the 2025 production-scatter FFT. `--check` reused the per-raster cache.

## Measured limits (F8, release field, 2025 input)

Held-out set, pooled eligible bands 1-3 and 4-6: 130 stations, 84 resolution-4 groups, bootstrap seed 14013.

| Metric (mag/arcsec²) | Value | Group-bootstrap 95% |
|---|---|---|
| Bias | +0.151 | [-0.036, +0.372] |
| MAE | 0.508 | [0.353, 0.713] |
| RMSE | 1.015 | [0.525, 1.466] |
| Exact zone | 40.1% | [30.2%, 50.1%] |
| Within one zone | 78.0% | [69.5%, 85.7%] |

- Targets: abs(bias) ≤ 0.10 and RMSE ≤ 0.30. `meetsTargets` is false. `notValidatedBands` is ["7-9"]. The plan does not judge the numbers: the legacy chain is released with measured limits (D-04).
- Paired against the shipped field F0 on the same 130 stations: release minus shipped bias [+0.040, +0.089], RMSE [-0.032, +0.037], exact [-0.028, +0.109], within one [+0.022, +0.123].
- All scored stations, including band 7-9 (167 stations, 107 groups): bias +0.261, MAE 0.633, RMSE 1.140, exact 37.1%, within one 79.3% (shipped: RMSE 1.139, exact 34.0%, within one 73.4%).
- `shippedReproducesCalibrationReport` is true. F0 reproduces `heldOut.overall.legacy` and all 11 strata's legacy metrics.
- 80 of 167 stations have |bias| > 0.30 mag (all "cause unconfirmed"). The float32 edges agree with zone_from_ratio for every stored cell. No station's scatter window wraps the antimeridian.
- `stationValues.sha256` (F8, `<u8 h3, <f4 radiance, <f4 r>`): 23964cc5adf0bab4e89408c0f2eb9520373cb2309c1fef6aa4cca24b9de67555. This is the parity reference for the 14-26 builder pilot. Each station also records D, S, N, radiance, r, stored and zone.

## Decomposition on 2025 (held-out 130)

Each measured row is compared with the nearest earlier measured step.

| Step | Name | Bias | MAE | RMSE | Exact | Within one | Change from previous (bias / RMSE / exact / within one) | Labels changed 130 / 167 | Sparse changed 130 / 167 |
|---|---|---|---|---|---|---|---|---|---|
| F0 | shipped | +0.087 | 0.537 | 1.013 | 36.2% | 71.1% | — | — | — |
| F1 | implementation | not run | | | | | | | |
| F2 | centreSampling (vs F0) | +0.135 | 0.512 | 1.020 | 36.6% | 78.0% | +0.047 / +0.008 / +0.4 pts / +6.9 pts | 29 / 35 | 6 / 6 |
| F3 | numerics (vs F2) | +0.135 | 0.512 | 1.020 | 36.6% | 78.0% | 0.000 / 0.000 / 0 / 0 | 0 / 0 | 0 / 0 |
| F4 | footprint (vs F3) | +0.139 | 0.508 | 1.017 | 41.1% | 79.8% | +0.005 / -0.004 / +4.6 pts / +1.8 pts | 14 / 20 | 4 / 4 |
| F5 | inputYear | not run | | | | | | | |
| F6 | nearField (vs F4) | +0.129 | 0.503 | 1.013 | 40.1% | 78.0% | -0.011 / -0.003 / -1.0 pts / -1.8 pts | 7 / 11 | 0 / 0 |
| F7 | quantization (vs F6) | +0.129 | 0.503 | 1.013 | 40.1% | 78.0% | 0.000 / 0.000 / 0 / 0 | 0 / 0 | 0 / 0 |
| F8 | sparseOmission (vs F7) | +0.151 | 0.508 | 1.015 | 40.1% | 78.0% | +0.022 / +0.001 / 0 / 0 | 0 / 0 | 0 / 0 |

- The F2 row records `changeFromShippedIncludes: ["implementation", "inputYear", "centreSampling"]`. The F0-to-F2 change combines all three and cannot be split.
- F7 to F8 changes no label and no sparse status, because sparse status is already judged on float32 r from F7. Omitted cells score as r = 0 instead of their small r, and that moves bias by +0.022.
- 30 of 167 stations differ in label or sparse status between F0 and F8 (`changedStations`).

### Not-run rows and the preregistration deviation

- **F1 implementation:** status notRun, reason "not run: owner removed the 2024 input on 2026-12-10". Separating the re-implementation from the shipped field needs the shipped field's own input.
- **F5 inputYear:** status notRun, same reason. The 2024-to-2025 change cannot be measured without the 2024 input.
- `preregistrationDeviation`, as written in the artifact:
  - `preregistrationCommit` 99b4385d5aee6865545be7a50b4f8cb022aad288, `preregistrationVersion` 2, `measurementPath` fallbackRecipe.measurement
  - `measurementText` (verbatim): "Measured by scripts/zone_fallback_evaluation.py on the calibration report's heldOut (130 stations) and allScored (167 stations) sets, with the same resolution-4 groups, strata and bootstrap seed (cv.seed) as the calibration report, in steps F0 to F8. The input-year change (F5) and the near-field term (F6) are separate steps."
  - `notRun` ["F1", "F5"]; `ownerDecision` {date 2026-12-10, statement "Drop the 2024 map entirely", recordedAs "Record F5 as not run"}; `preregistrationUnchanged` true
  - `attribution`: "The change from F0 (shipped) to F2 (centreSampling) combines the implementation, input year and centre sampling changes and cannot be split. Steps F2 to F8 are each measured on the 2025 input."

The owner sees this deviation from preregistration version 2 at the 14-15 gate.

### Near-field term N (F6 against F4)

- N over the 167 stations: minimum 0.000, median 0.046, maximum 3.625 nW/cm²/sr. N > 0 at 136 stations.
- Labels changed: 7 of 130 held-out (11 of 167). Sparse status changed: 0. Every change is up by one zone: 6 north-america 4-6, 1 europe 1-3 and 4 north-america 7-9 (the 7-9 stations are outside the held-out set).

## Accomplishments

- `zone_fallback_evaluation.py` measures version 3 only. The version 1 (centre-pixel) and version 2 (footprint-mean) modes, `STEPS`, `STEPS_V2`, `MODES`, `--direct`, `preflight_comparison`, `centre_pixel_comparison`, `implementationCheck` and `PREFLIGHT_COMMIT` are gone. The docstring explains why the earlier versions cannot be regenerated.
- `verify_inputs` checks, naming each item on failure: the 2025 report SHA-256, preregistration version 2 and its commit through `require_committed_prereg`, the registry gz (size and SHA-256), the tiled file and its receipt against `derivedRasterSha256` and `inputs.vnlDerivedSha256`, chain legacy-ladder, `fallbackRecipe.id` equal to the v3 `describe()` id, the v1 and v2 artifact hashes and v2 `stationValues.sha256`, and `previousVintage.heldOutStationsIdentical` for 130 and 167.
- `check_shipped` runs before anything is written. `publish` writes, or with `--check` compares while ignoring only `createdOn`.
- `production_scatter(recipe, raster, raster_sha256=None)` caches `production-scatter-<16 hex>.npy` per raster. Its key uses the v1 description (centre pixel, near none), so own-block recipes no longer raise. The 2025 cache is `data/zones/calibration/production-scatter-f90938fabe23991e.npy` (untracked).
- `build_zone_release.plan()` calls `production_scatter(config.recipe, config.raster)`.
- `zone_legacy_centre.py` no longer imports the 2024 tiled alias. `sample_group` opens the path in its work item, and `main` selects the raster through `vnl_source` and checks `derivedRasterSha256`.

## Task Commits

1. **Task 1: version 3 of the fallback evaluation on 2025 alone:** `93c9ca3` (feat; tests in the same commit, as the plan's commit message specifies)
2. **Task 2: record the near-field release field's measured limits on 2025:** `c6023c2` (test)

**Plan metadata:** not committed (commit_docs: false)

## TDD Gate Compliance

The plan is `type: execute` with a `tdd="true"` task, and its commit protocol names one feat commit for code and tests together, as in 14-24. There is no separate `test(...)` RED commit. That is intended, not a gate violation.

- **RED:** 26 tests ran, all failing (2 failures, 24 errors). The target `test_no_centre_pixel_or_footprint_mode_remains` failed on its planned assertion (`True is not false : MODES`), because the version 1 and version 2 modes still existed. The errors were the missing `STEPS_V3`, `load_stations`, `publish`, `scatter_key` and related names. `gsd-tools check tdd-red-evidence` returned RED_EVIDENCE_OK (unittest). Semantic assessment: the target ran and failed for the intended reason, with no import, syntax or fixture fault. Record: `.planning/phases/14-rebuilt-and-validated-zone-release/.red/14-25-red.json` (not committed).
- **GREEN:** test_zone_fallback_evaluation.py 26 OK, test_build_zone_release.py 31 OK, test_zone_legacy_recipe.py 20 OK, test_zone_legacy_centre.py 1 OK, test_calibrate_zones.py 57 OK, test_zone_release.py 6 OK.
- No refactor commit was needed.

## Files Created/Modified

- `scripts/zone_fallback_evaluation.py`: version 3 only (constants, registry raster selection, input checks, notRun-aware steps, deviation, nearField summary, publish/--check)
- `scripts/test_zone_fallback_evaluation.py`: 26 tests on synthetic step tables, patched hashes and tiny synthetic rasters
- `scripts/zone_legacy_centre.py`: raster path carried in each work item, registry selection in main
- `scripts/build_zone_release.py`: the `production_scatter` call in `plan()` passes `config.raster`
- `docs/data/zones/fallback-nearfield-evaluation.json`: the version 3 artifact

## Decisions Made

- Every decomposition row has `status` ("measured" or "notRun"). Measured rows also record `previous` and `heldOut130ChangeFromPrevious`, so the change from the previous measured step can be read without recomputation.
- The F8 station values use the recipe's own letters D, S and N, with a `fields` legend and the near-field rule text next to them.
- `ownerDecision` in the artifact also carries `recordedAs: "Record F5 as not run"`, the second owner decision, next to the plan's statement "Drop the 2024 map entirely".

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing check] Two extra pins in verify_inputs**
- **Found during:** Task 1
- **Issue:** the plan pins the report's gz hash through the registry and the recipe id through the preregistration. It does not tie the report's gz hash to the preregistration's `inputs.vnlGzipSha256`, or the report's `adoption.recipe` to the recipe id.
- **Fix:** both must match, or `CalibrationError` names the item. The preregistration's own `version` must also be 2.
- **Files modified:** scripts/zone_fallback_evaluation.py
- **Committed in:** 93c9ca3

**2. [Rule 2 - Correctness] D, S and N are checked against the release radiance per station**
- **Found during:** Task 1
- **Issue:** the stored D, S and N come from separate station-path calls (`station_footprint`, `station_scatter`, `station_near_field`). Nothing guaranteed that they recombine to the radiance `station_field` returns.
- **Fix:** `field_steps` raises unless `float32(combine(D, S + N))` equals the release radiance. It held for all 167 stations.
- **Committed in:** 93c9ca3

### Process note (not a code deviation)

- The executor's protected-branch assertion reports `main` as protected. The orchestrator stated that commits on main are expected for this sequential run (branching_strategy none), and 14-23 and 14-24 committed on main the same way. The two commits went to main through normal hooks, without --no-verify.

---

**Total deviations:** 2 auto-fixed (both Rule 2), adding checks only.
**Impact on plan:** none on the measured field or method. No scope creep.

## Issues Encountered

None.

## Known Stubs

None.

## Threat Flags

None. T-14-54 (pinned inputs, F0 reproduction and previous-vintage identity, nothing written on mismatch), T-14-55 (ordered decomposition, F6 against F4, F2 attribution) and T-14-59 (notRun rows, verbatim measurement text, preregistration unchanged) are implemented and tested. There is no new endpoint, auth path or trust-boundary surface.

## Constraints honoured

- No production calls and no package installs.
- No step read the 2024 raster. The 2024 grep gate printed ok. The artifact contains neither 2024 raster hash.
- preregistration.json, calibration-report.json, calibration-report-2024.json and the comparator benchmarks are unchanged. fallback-centre-evaluation.json (56a4a1eb…) and fallback-footprint-evaluation.json (e14ae4d6…) are byte-unchanged.
- No .planning plan file was edited. Plan 14-12, website/content/zone-scale.mdx and .planning/ were not staged. No rasters were staged (`git ls-files data/zones` is empty).
- No permission was denied.

## User Setup Required

None.

## Next Phase Readiness

- **14-26:** `zone_fallback_evaluation.OUTPUT` is now the v3 file, and `CALIBRATION_REPORT_SHA256` is the 2025 report. `config_from_report` still reads the 2024 aliases (`zone_profiles.TILED`, `VNL`) and its error text says "14-14". Its raster selection is 14-26 Task 1, so `build_zone_release.py plan|pilot|build` should not run before that task. Once it uses the registry raster, its recipe comparison should pass: the v3 artifact's `recipe` is the builder's default own-block `describe()`.
- **Orchestrator cleanup after 14-26:** the old unprefixed `data/zones/calibration/production-scatter.npy` and `.json` (a 2024 derivative) are no longer read by any code and can be deleted with the 2024 rasters.
- **14-15 gate:** the owner should see the `preregistrationDeviation` block and the measured limits above.

---
*Phase: 14-rebuilt-and-validated-zone-release*
*Completed: 2026-12-10*

## Self-Check: PASSED

- FOUND: scripts/zone_fallback_evaluation.py, scripts/test_zone_fallback_evaluation.py, scripts/zone_legacy_centre.py, scripts/build_zone_release.py, docs/data/zones/fallback-nearfield-evaluation.json, this SUMMARY
- FOUND commits on HEAD: 93c9ca3, c6023c2 (evaluation-scope resolves both for 14-25)
- Re-run: all four Task 1 suites OK; 2024 gate ok; `--check` exit 0; artifact assertion "ok 0.151 1.015 0.401 0.78"; hash and unchanged-file gate ok; 11 strata reproduced
