---
phase: 14-rebuilt-and-validated-zone-release
plan: "24"
subsystem: zone-release-builder
tags: [near-field, self-scatter, d-06, preregistration-v2, legacy-ladder, release-builder, python, tdd]

requires:
  - phase: 14-22
    provides: "Committed preregistration version 2 (99b4385) with fallbackRecipe.id legacy-scatter-footprint-nearfield-v3 and fallbackRecipe.nearField.rule"
  - phase: 14-23
    provides: "2025 calibration report: not adopted, so the release chain is legacy-ladder with recipe legacy-scatter-footprint-nearfield-v3"
provides:
  - "zone_legacy_recipe: NEAR_RULES, NEAR_RECIPE_ID, NEAR_FIELD_RULE (verbatim preregistration text), Recipe.near, Recipe.kernel_at, block_of, block_pixel_centres, the shared per-cell near_field helper, station_near_field, and near-aware station_field and describe"
  - "build_zone_release: BuildConfig.near (default own-block), legacy_near_fields in the tile path, a near-aware live bound, planning_live and production coarse means for plan(), nearField in cell_components, ALGORITHM_VERSION astr-release-builder-3"
affects: [14-25, 14-26, zone-release-builder, zone-fallback-evaluation]

actuals:
  tokens: 14759      # chars/4 over the db405bb..59578d4 diff (59,036 chars)
  tasks: 2
  commits: 2         # MEASURED: git rev-list --count db405bb..HEAD
plan_head_before: db405bbcecc7ffc708812d96c4c85cdce562173c
plan_head_after: 59578d4d3dcd464f1539ff793963ecd029721d34

tech-stack:
  added: []
  patterns:
    - "One per-cell helper (near_field) on (s*s,) arrays in ascending (row, column) order, called by both the station path and the tile path, so float32 identity holds by construction"
    - "The tile path reads each block's values and pixel centres once and reuses them, but calls the helper once per cell. Distance and kernel arithmetic is not batched across cells."
    - "Planning arithmetic is split into planning_live(config, grid, blockmax, coarse, scatter), so it can be tested on synthetic arrays without the production raster"

key-files:
  created: []
  modified:
    - scripts/zone_legacy_recipe.py
    - scripts/test_zone_legacy_recipe.py
    - scripts/build_zone_release.py
    - scripts/test_build_zone_release.py

key-decisions:
  - "The release builder's default field is now legacy-scatter-footprint-nearfield-v3 (BuildConfig.near = own-block). v1 and v2 stay exactly reproducible with near = none, and their descriptions are byte-identical to the committed evaluation recipe blocks."
  - "The live bound adds fraction * C (C = the block's float64 coarse mean of max(v, 0)) to the scatter. With fraction <= 1 the block maximum already dominates N, so the term only matters for fraction > 1. A synthetic fraction-30 test proves the bound keeps a block that only the near field makes live."
  - "cell_components reports nearField as the station_near_field value under own-block and as None under near none, because the term is not part of that field"

patterns-established:
  - "Existing tests that assert v2 values pass near=\"none\" explicitly. Tests that only compare the builder against itself or the station path run on the default release field."

requirements-completed: ["ZREL-01", "ZREL-03"]

coverage:
  - id: D1
    description: "Near-field term in the recipe and station path, equal to the preregistered rule; v1 and v2 descriptions byte-identical; v3 id and nearField equal the committed preregistration"
    requirement: "ZREL-01"
    verification:
      - kind: unit
        ref: "scripts/test_zone_legacy_recipe.py#NearFieldTest, NearFieldDescriptionTest (11 tests); suite 20 tests OK"
        status: pass
      - kind: other
        ref: "Plan Task 1 verify one-liner printed: ok legacy-scatter-footprint-nearfield-v3"
        status: pass
      - kind: other
        ref: "gsd-tools check tdd-red-evidence: RED_EVIDENCE_OK (target test_v3_description_matches_the_committed_preregistration)"
        status: pass
    human_judgment: false
  - id: D2
    description: "Tile path identical to station path in float32 at seams, block edges, leftover row and column, antimeridian and latitude 70; exhaustive small area stores exactly the live centres; serial, parallel and resumed builds give identical bytes under own-block"
    requirement: "ZREL-03"
    verification:
      - kind: unit
        ref: "scripts/test_build_zone_release.py (31 tests OK, including 6 new near-field tests)"
        status: pass
      - kind: other
        ref: "gsd-tools check tdd-red-evidence: RED_EVIDENCE_OK (target test_release_field_defaults_to_the_near_field_rule)"
        status: pass
    human_judgment: false
  - id: D3
    description: "check_release and _audit unchanged (owner decision #4)"
    requirement: "ZREL-03"
    verification:
      - kind: other
        ref: "Source SHA-256 of check_release + _audit = fead2b067ddd50fa9955d69a37623121875040045abe4701d0be58b3aa128211 (printed: ok unchanged)"
        status: pass
    human_judgment: false

duration: 11min
completed: 2026-12-10
status: complete
---

# Phase 14 Plan 24: Near-field term in the legacy fallback field Summary

**The release field now adds the near-field term N from preregistration version 2. N is the production kernel at each native pixel's true geodesic distance from the H3 centre, summed over the centre's own 12 x 12 coarse block and divided by 144, with E = float32(D) + float32(max(S + N, 0)). Both evaluation paths call one per-cell helper, and the builder's live bound adds fraction times the block's coarse mean. With near = none, the v1 and v2 fields and their descriptions are unchanged.**

## Performance

- **Duration:** about 11 min
- **Started:** 2026-12-10T03:55:01Z
- **Completed:** 2026-12-10T04:06Z
- **Tasks:** 2 of 2
- **Files modified:** 4

## Accomplishments

- `zone_legacy_recipe.NEAR_FIELD_RULE` is a verbatim copy of `fallbackRecipe.nearField.rule`, and a test compares it with the committed preregistration. `describe()` under own-block has id `legacy-scatter-footprint-nearfield-v3`, `nearField` set to the rule, and the planned combine text. Every other key equals the v2 recipe block.
- `Recipe.kernel_at` evaluates the production formula in float64 at true distances, with no 0.5 km exclusion and no truncation. `near_field` uses `zone_profiles.geodesic_km` and sums K * max(v, 0) one element at a time in ascending (row, column) order. It then divides by s squared.
- `station_near_field` reads the clamped block with `read_native`, so nodata fails closed. `station_field` adds N to S before `combine`.
- The builder's `legacy_near_fields` reads each block once and calls `near_field` once per cell. `legacy_cell_values` adds N to the scatter exactly as `station_field` does. `TileFields`, `evaluate_cells`, `station_value` and `_audit` follow automatically.
- `legacy_live_blocks` adds `fraction * coarse_means(core, s)`, taken from the core it already reads, to the scatter bound. `LIVE_MARGIN` is unchanged.
- `global_block_maximum` also returns production float32 coarse means from the same pass and the same raster. `plan()` uses the new `planning_live`, which adds `fraction * coarse` under own-block.
- `cell_components` reports `nearField` and keeps all its other fields.

## Task Commits

1. **Task 1: near-field term in the recipe and the station path:** `fa41f51` (feat; tests in the same commit, as the plan's commit protocol requires)
2. **Task 2: near-field term in the tile path, the live bound and the plan estimate:** `59578d4` (feat; tests in the same commit)

**Plan metadata:** not committed (commit_docs: false)

## TDD Gate Compliance

This plan is `type: execute` with `tdd="true"` tasks. Its commit protocol puts tests in the same commit as the code and puts the RED evidence here, so there are no separate `test(...)` commits. That is intended, not a gate violation.

- **Task 1 RED:** 20 tests ran: 9 passed (existing) and 11 failed (9 failures, 2 errors). The target `test_v3_description_matches_the_committed_preregistration` failed on its first planned assertion (`None != <rule text>`) because NEAR_FIELD_RULE did not exist. The other near-field tests failed on the setUp guard "Recipe has no near-field rule". The 2 errors were the `near` keyword and attribute missing from Recipe. The classifier returned RED_EVIDENCE_OK (unittest). Semantic assessment: the target ran and failed for the intended reason, with no import, syntax or fixture fault. Record: `.planning/phases/14-rebuilt-and-validated-zone-release/.red/14-24-task1-red.json`.
- **Task 1 GREEN:** 20 tests OK. All 25 tests in test_build_zone_release.py and test_zone_release.py also passed.
- **Task 2 RED:** 31 tests ran: 15 passed and 16 failed (2 failures, 14 errors). The target `test_release_field_defaults_to_the_near_field_rule` failed on `'astr-release-builder-2' != 'astr-release-builder-3'`. The exhaustive test failed on its planned assertion, because the dark-footprint cell was not lifted while the field was still v2. The 14 errors were the missing `near` keyword or attribute and the missing `nearField` component. The classifier returned RED_EVIDENCE_OK. Semantic assessment: intended failures only. Record: `.red/14-24-task2-red.json`.
- **Task 2 GREEN:** 31 + 6 + 20 tests OK, and the check_release/_audit hash is unchanged.
- No refactor commit was needed.

## Files Created/Modified

- `scripts/zone_legacy_recipe.py`: the near-field rule, helper and station path, plus near validation in Recipe
- `scripts/test_zone_legacy_recipe.py`: NearFieldDescriptionTest (3) and NearFieldTest (8). The test has its own brute-force reference, with a haversine and the K formula written out, so it does not depend on near_field.
- `scripts/build_zone_release.py`: BuildConfig.near, legacy_near_fields, the near-aware live bound, planning_live, coarse means in global_block_maximum, nearField in cell_components, and builder version 3
- `scripts/test_build_zone_release.py`: 6 new tests. Existing v2-value tests now pass near="none" explicitly, the parity test asserts it runs under own-block, and the fingerprint test adds a near variant (6 distinct prints).

## Decisions Made

- BuildConfig rejects `near = own-block` with `direct = centre-pixel` (BuildError), matching Recipe's ValueError.
- `cell_components` reports `nearField: None` when the field has no near term, instead of a value that the stored radiance does not contain.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] plan() passes a near-none recipe to production_scatter**
- **Found during:** Task 2
- **Issue:** `zone_fallback_evaluation.production_scatter` calls `dataclasses.replace(recipe, direct="centre-pixel")` internally. With an own-block recipe that now raises ValueError, because own-block requires the footprint mean.
- **Fix:** `plan()` calls `production_scatter(dataclasses.replace(config.recipe, near="none"))`. The scatter does not depend on the near rule, the function and its signature are unchanged, and zone_fallback_evaluation.py was not edited.
- **Files modified:** scripts/build_zone_release.py
- **Commit:** 59578d4

**2. [Rule 2 - Testability under the owner's no-2024 rule] Planning arithmetic extracted into planning_live; global_block_maximum returns coarse means**
- **Found during:** Task 2
- **Issue:** `plan()` calls `production_scatter`, which reads `zone_profiles.TILED` (the 2024 raster). A test of the plan estimate through `plan()` would read the 2024 raster, which the owner decision of 2026-12-10 forbids.
- **Fix:** the estimate lives in `planning_live(config, grid, blockmax, coarse, scatter)`. `global_block_maximum` computes the production float32 coarse means in the pass it already makes over the configured raster. The test runs both on a synthetic raster. No new code reads the 2024 raster.
- **Files modified:** scripts/build_zone_release.py, scripts/test_build_zone_release.py
- **Commit:** 59578d4

**3. [Owner decision 2026-12-10] All new tests use synthetic rasters**
- No task needed the 2024 raster. Nothing new reads `zone_profiles.TILED` or `VNL`. The diff contains no TILED or VNL reference except a test comment that states the rule.

---

**Total deviations:** 2 auto-fixed (1 blocking, 1 testability) and the owner's no-2024 constraint, applied with no substitution needed.
**Impact on plan:** none on the field definition. check_release and _audit are unchanged.

## Issues Encountered

None.

## Follow-ups for 14-25 and 14-26 (no code changed here)

- **`config_from_report` will refuse the default config.** It compares `fallback-footprint-evaluation.json`'s recipe (v2) with `config.recipe.describe()`, which is now v3. It also still pins `CALIBRATION_REPORT_SHA256` and reads `zone_profiles.TILED` and `VNL` (2024). The release path is blocked until 14-25 writes the v3 evaluation and 14-26 moves input selection to the 2025 registry. This is expected, but nothing outside the plan should run `build_zone_release.py plan|pilot|build`.
- **`zone_fallback_evaluation.py` lines 119 and 181** derive a centre-pixel recipe with `dataclasses.replace(recipe, direct="centre-pixel")`. For an own-block recipe they must also set `near="none"`, or they raise ValueError.
- **`plan()` still reaches the 2024 raster** through the unchanged `production_scatter` call. 14-25 is changing that signature.
- **Cost:** the near field adds one 144-element geodesic, kernel and sequential sum per candidate cell, plus one 12 x 12 read per distinct block. It has not been measured on real data. The 14-26 pilot's per-tile seconds will show it.

## Known Stubs

None.

## Threat Flags

None. The threat register's T-14-51 (bound), T-14-52 (path identity) and T-14-53 (recipe drift) mitigations are implemented and tested. No new endpoints, file access or trust-boundary surface.

## Constraints honoured

- No production calls. No package installs.
- preregistration.json, calibration-report*.json and comparator-benchmark*.json are unchanged (`git diff --quiet HEAD` passes).
- Plan 14-12, website/content/zone-scale.mdx and .planning/ were not staged. No .planning plan file was edited. No rasters were staged.
- No permission was denied.

## User Setup Required

None.

## Next Phase Readiness

- 14-25 can measure step F6 with `Recipe.from_parameters(parameters, direct="footprint-mean", near="own-block")` and `station_field`. Its description equals the preregistered fallbackRecipe.
- 14-26 builds the default config with near own-block. The check_release audit compares the station path with stored records under the same field.

---
*Phase: 14-rebuilt-and-validated-zone-release*
*Completed: 2026-12-10*

## Self-Check: PASSED

- FOUND: scripts/zone_legacy_recipe.py, scripts/test_zone_legacy_recipe.py, scripts/build_zone_release.py, scripts/test_build_zone_release.py, this SUMMARY
- FOUND commits on HEAD: fa41f51, 59578d4
- Re-run: test_build_zone_release.py 31 OK, test_zone_release.py 6 OK, test_zone_legacy_recipe.py 20 OK, test_calibrate_zones.py 57 OK, test_zone_legacy_centre.py 1 OK. The Task 1 recipe check printed ok. The check_release/_audit hash printed ok unchanged.
- `git ls-files data/zones` prints nothing (no rasters tracked).
