---
phase: 14-rebuilt-and-validated-zone-release
plan: "26"
subsystem: zone-release-builder
tags: [release-builder, vnl-2025, registry, near-field, pilot, deletion-readiness, python, tdd]

requires:
  - phase: 14-24
    provides: "Near-field term in the builder's tile path (legacy_near_fields), BuildConfig.near own-block, ALGORITHM_VERSION astr-release-builder-3"
  - phase: 14-25
    provides: "fallback-nearfield-evaluation.json (v3, stationValues SHA-256 23964cc5…), CALIBRATION_REPORT_SHA256 pinned to the 2025 report, production_scatter per raster"
provides:
  - "config_from_report built only from the pinned 2025 inputs: registry raster by the report's gz hash, tiled file and receipt against derivedRasterSha256, preregistration version 2, adoption.recipe mapped to the direct and near rules, v3 evaluation checked"
  - "publish() names sources.vnl from the registry {name, year, bytes, sha256} and adds preregistrationVersion and supersededReport to the calibration block"
  - "Measured near-field cost: nearFieldCells and nearFieldSeconds per tile, resources.nearField in the budget"
  - "2024 VNL input removed from the registry and from every tracked script; deletion-readiness gate passes"
  - "docs/data/zones/build-pilot.json: the 2025 near-field pilot (pilot-failed on holes, 10 cells) with parity, station parity, budget and the replaced pilot"
affects: [14-15, 14-20, zone-release-builder, orchestrator-2024-deletion]

actuals:
  tokens: 46312      # chars/4 over the c6023c2..d16d69d diff (185,248 chars; 64,452 of them in scripts)
  tasks: 3
  commits: 3         # MEASURED: git rev-list --count c6023c2..HEAD
plan_head_before: c6023c25ade5a20909ecec28b17bb4a753fe5a8b
plan_head_after: d16d69d448db7da82d24b4f02672b09a4bd298f8

tech-stack:
  added: []
  patterns:
    - "Release inputs resolve through zone_profiles.vnl_source(report gz hash) and verify_source; no script names a raster path"
    - "Timing is measured into tile metadata only (nearFieldSeconds); records, checkpoint validation and the fingerprint never see it"
    - "A failed pilot names every failed condition in blockingFinding, including those outside check_release"
    - "An archived report's year is pinned next to its SHA-256 instead of looked up in the input registry"

key-files:
  created: []
  modified:
    - scripts/build_zone_release.py
    - scripts/test_build_zone_release.py
    - scripts/zone_profiles.py
    - scripts/zone_validation.py
    - scripts/test_calibrate_zones.py
    - scripts/zone_reference_locations.py
    - scripts/apply_skyglow.py
    - docs/data/zones/build-pilot.json

key-decisions:
  - "Owner decision 2026-12-10, quoted: \"Drop the 2024 map entirely.\" zone_profiles has no VNL or TILED alias and VNL_SOURCES holds only the 2025 record. No tracked script under scripts, cloudflare, lib, test, website/src or website/scripts contains the 2024 gz or tiled hash, file names or byte count."
  - "Owner decision 2026-12-09 #4 kept: holes stays a hard check. The 2025 pilot failed holes with 10 cells and is recorded as pilot-failed with blockingFinding; check_release and _audit are byte-unchanged (fead2b06…)."
  - "previous_vintage takes the archived report's year from PREVIOUS_REPORT_YEAR = 2024, pinned next to PREVIOUS_REPORT_SHA256, and the current year from inputHashes.vnlSource.year. The committed previousVintage block is reproduced exactly."
  - "The near-field term costs 16.9 us per candidate cell and 65% of measured tile seconds, so the global wall-time estimate at 6 workers rose from 207 s to 698 s (range 181 to 1064 s)."

patterns-established:
  - "Pilot provenance: previousPilot cites the replaced record by SHA-256 and the commit that last wrote it, labels its field from its recipe id or its algorithm, and copies no raster hash"

requirements-completed: ["ZREL-01", "ZREL-03"]

coverage:
  - id: D1
    description: "config_from_report from the pinned 2025 inputs (registry raster, receipt, prereg v2, recipe mapping, v3 evaluation), refusing each mismatch; default field accepted"
    requirement: "ZREL-01"
    verification:
      - kind: unit
        ref: "scripts/test_build_zone_release.py#ReleaseInputsTest (8 config_from_report tests); suite 46 tests OK"
        status: pass
      - kind: other
        ref: "Builder grep gate (alias import, NPP 2024, calibration-report-2024) printed: ok"
        status: pass
    human_judgment: false
  - id: D2
    description: "publish() names sources.vnl from the registry by the provenance hash, refuses an unregistered hash before moving anything, and adds preregistrationVersion and supersededReport without opening the archived report"
    requirement: "ZREL-03"
    verification:
      - kind: unit
        ref: "scripts/test_build_zone_release.py#test_publish_names_the_source_from_the_registry_and_points_to_the_superseded_report, #test_publish_refuses_an_unregistered_source_before_moving_the_release"
        status: pass
    human_judgment: false
  - id: D3
    description: "Near-field cost measured per tile and summed into resources.nearField; pilot record names the v3 evaluation, stores recipe and vnlYear, and cites the replaced pilot"
    requirement: "ZREL-03"
    verification:
      - kind: unit
        ref: "scripts/test_build_zone_release.py#test_tile_metadata_and_resource_budget_measure_the_near_field_cost, #test_pilot_identity_stores_recipe_and_vnl_year, #test_previous_pilot_record_cites_the_replaced_pilot_and_revisits_its_holes_on_the_new_field, #test_station_parity_method_names_the_v3_evaluation"
        status: pass
      - kind: other
        ref: "check_release + _audit source SHA-256 printed: ok unchanged; test_release_checks_are_unchanged"
        status: pass
    human_judgment: false
  - id: D4
    description: "2024 input removed from the registry and every script; previous_vintage without a registry lookup; zone_reference_locations requires --vnl-sha256"
    requirement: "ZREL-01"
    verification:
      - kind: unit
        ref: "scripts/test_calibrate_zones.py (58 tests OK, incl. test_registry_holds_only_the_2025_input, test_previous_vintage_takes_the_archived_year_from_its_pin_not_the_registry)"
        status: pass
      - kind: other
        ref: "Task 2 registry gate printed: ok registry 2025 only; importer/--help/docs-data gate printed: ok"
        status: pass
      - kind: other
        ref: "Deletion-readiness gate printed: deletion-ready"
        status: pass
    human_judgment: false
  - id: D5
    description: "2025 representative pilot record (same four tiles) with byte parity, every release check, station parity 167/167, budget with the near-field cost, and the replaced pilot; pilot-failed on holes (10 cells) with a per-cell diagnosis"
    requirement: "ZREL-03"
    verification:
      - kind: other
        ref: "Plan Task 3 pilot assertion printed: ok pilot-failed 10 6 16.94 us/cell"
        status: pass
      - kind: other
        ref: "git ls-files data/zones empty and the pilot commit holds only build-pilot.json: ok"
        status: pass
    human_judgment: true
    rationale: "The pilot failed the hard holes check. Whether to accept the 10 hole cells, change the field, or change a check is the owner's decision at 14-15 Task 2; no test can make it."

duration: 12min
completed: 2026-12-10
status: complete
---

# Phase 14 Plan 26: Builder on the 2025 inputs, 2024 input retired, 2025 pilot Summary

**The release builder now resolves every input from the pinned 2025 calibration report through the VNL registry and names its source from that registry. The 2024 input is gone from the registry and from every tracked script, and the deletion-readiness gate passes. The four-tile pilot on the 2025 near-field field has identical bytes across serial, parallel and resumed runs and 167/167 station parity, but fails the hard holes check with 10 cells (the replaced pilot had 4). It is recorded as pilot-failed and blocks the global build until the owner decides at 14-15 Task 2.**

## Performance

- **Duration:** about 12 min
- **Started:** 2026-12-10T04:32:17Z
- **Completed:** 2026-12-10T04:44Z
- **Tasks:** 3 of 3
- **Files modified:** 8
- **Planning pass:** 41.9 s. **Pilot:** 73.7 s wall (exit 1, pilot-failed, a recorded outcome)

## Pilot result (docs/data/zones/build-pilot.json)

Status: **pilot-failed**. Recipe legacy-scatter-footprint-nearfield-v3, vnlYear 2025, algorithm astr-release-builder-3, fingerprint e0b289f4…, tiles t000-040, t006-021, t018-071, t020-062 (the replaced pilot's list).

### Every check

| Check | Result | Detail |
|---|---|---|
| header | pass | version 2, 184,988 records, 3,699,776 bytes |
| sorted | pass | |
| records | pass | 0 invalid, 0 non-zero padding |
| coverage | pass | 0 outside |
| holes | **fail** | 10 cells; 22,091 absent neighbours |
| perimeter | pass | 22,091 evaluated, 0 violations, max absent r 0.32000 (below the edge) |
| audit | pass | 345 sampled, 0 mismatches |

blockingFinding: "Pilot failed (holes: 10 absent in-coverage cells have 5 or more stored neighbours whose minimum r reaches the next edge; 10 have a zero centre pixel and 10 a zero footprint mean; evaluated r 0.2173 to 0.3152; near-field term N 0.0153 to 0.0710; the perimeter check evaluated every absent neighbour below the edge). Full generation is blocked pending an owner decision; no check is relaxed."

### Holes: 10 now against the replaced pilot's 4

- **The replaced pilot's four cells are all fixed.** On the 2025 near-field field all four are stored (zones 2, 2, 2, 3; r 0.416 to 0.853), and none is a hole. Each had a zero centre pixel but a lit footprint (footprint D 0.097 to 0.518), so the 2025 input and N lift them over the edge.
- **Ten new cells.** Each has a zero centre pixel and a zero footprint mean: all 4 to 9 pixels whose centres lie in the cell are 0 in the 2025 composite. Its radiance is scatter plus near field only (S 0.141 to 0.232, N 0.015 to 0.071), giving r 0.217 to 0.315, below the 0.32 sparse edge. Its stored neighbours have minimum r 0.672 to 1.384, which reaches the next edge. By tile: 7 in t000-040 (northern Norway, about 70 N, the Hammerfest site) and 3 in t006-021 (New England and upstate New York, the New York site). One of the ten (882a36c5bdfffff) is stored in the shipped release as zone 3. Extrapolated to the globe: about 2,614 such cells.

Per-cell diagnosis (station path on the 2025 near-field field; same columns as holesDiagnosis):

| h3 | lat | lon | centreDirect | footprintDirect | pixelsInCell | maxPixelInCell | scatter S | nearField N | radiance | r | storedBySparseEdge | storedNeighbours | minNeighbourR | storedInRelease | shippedStored | shippedZone |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 8801200c85fffff | 70.8546 | 24.3601 | 0 | 0 | 7 | 0 | 0.1778 | 0.0284 | 0.2062 | 0.2647 | false | 5 | 1.1572 | false | false | — |
| 8801200eb7fffff | 70.8382 | 24.2798 | 0 | 0 | 6 | 0 | 0.1694 | 0.0526 | 0.2220 | 0.2839 | false | 5 | 1.3845 | false | false | — |
| 8801255163fffff | 70.2860 | 22.8455 | 0 | 0 | 9 | 0 | 0.1451 | 0.0226 | 0.1677 | 0.2173 | false | 6 | 0.9133 | false | false | — |
| 8801258f27fffff | 70.2403 | 21.3120 | 0 | 0 | 8 | 0 | 0.1617 | 0.0428 | 0.2045 | 0.2625 | false | 6 | 1.0332 | false | false | — |
| 880125c415fffff | 70.2346 | 21.8533 | 0 | 0 | 7 | 0 | 0.1531 | 0.0153 | 0.1684 | 0.2183 | false | 5 | 0.7788 | false | false | — |
| 880125c947fffff | 70.1553 | 22.7583 | 0 | 0 | 8 | 0 | 0.1414 | 0.0710 | 0.2124 | 0.2721 | false | 5 | 1.1999 | false | false | — |
| 8808e926ddfffff | 70.0215 | 21.6393 | 0 | 0 | 7 | 0 | 0.1909 | 0.0518 | 0.2427 | 0.3088 | false | 6 | 0.7337 | false | false | — |
| 882a36c5bdfffff | 43.8756 | -71.6217 | 0 | 0 | 5 | 0 | 0.1666 | 0.0384 | 0.2050 | 0.2632 | false | 5 | 0.6932 | false | true | 3 |
| 882b8d0f4dfffff | 43.5896 | -73.2150 | 0 | 0 | 4 | 0 | 0.2317 | 0.0164 | 0.2481 | 0.3152 | false | 5 | 0.6723 | false | false | — |
| 882baba60bfffff | 44.3639 | -71.5698 | 0 | 0 | 5 | 0 | 0.1683 | 0.0331 | 0.2014 | 0.2588 | false | 6 | 0.8840 | false | false | — |

### Parity

- Serial (1 worker, one process per tile, 8.86 s), parallel (4 workers, 6.34 s) and interrupted/resumed outputs are byte-identical: SHA-256 0326ee99…, 184,988 records, index 0100cc01…, CRC 1bc4eca0….
- Interrupted resume: the subprocess was SIGKILLed with t000-040 and t020-062 valid and the other two missing. One byte was appended to t000-040. The resume rebuilt t000-040, t006-021 and t018-071 and reused t020-062, exactly the expected set (onlyInvalidRepeated true, 6.35 s). No scratch files were left.

### Station parity

167 of 167 stations are float32-identical (radiance and r) between the builder's tile path and the station values in fallback-nearfield-evaluation.json (sha256 ba7eb20d…, stationValues 23964cc5…). Both stations inside the pilot tiles match the evaluation's stored status and values.

### Histogram and record count against the replaced pilot

| Zone | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | Records |
|---|---|---|---|---|---|---|---|---|---|
| Replaced (2024, footprint v2) | 37,948 | 35,242 | 34,458 | 31,392 | 20,300 | 11,210 | 3,296 | 290 | 174,136 |
| 2025 near-field | 40,858 | 37,591 | 35,622 | 32,390 | 21,614 | 12,510 | 3,982 | 421 | 184,988 |

Records rose by 6.2% (ratio 1.0623). Scaling the replaced global estimate by that ratio gives 47,723,029; the budget's own conservative estimate is 48,357,495 (replaced 44,923,441).

### Resource budget (resources)

- Recommended workers: 6 (8 CPUs, 16 GiB; workers x per-tile peak RSS <= 50% of RAM, two cores free). Per-tile peak RSS 366.6 MB; maximum RAM 2.20 GB at 6 workers.
- Global: 2,016 tiles, 1,139 with live blocks, 2,689,374 live blocks.
- Serial seconds: estimate 1,463 (low 381, high 2,231). **Wall seconds at 6 workers: estimate 698 (low 181, high 1,064).** The replaced pilot estimated 207 (85 to 307). Measured parallel efficiency 0.35 (speedup 1.40 on 4 tiles).
- Merge estimate 5.4 s; check estimate 1,079 s; planning 41.4 s.
- Scratch peak 1.95 GB (shards 967 MB + merge temporary 967 MB + 6 x 3.4 MB worker scratch); estimated release 967 MB.
- Disk free before 13.89 GB, after 13.86 GB; pilot scratch 22.2 MB, removed after the run.

### Near-field cost (resources.nearField)

| cells | seconds | seconds per cell | share of tile seconds |
|---|---|---|---|
| 271,805 | 4.60 | 16.9 us | 65.1% (of 7.07 tile seconds) |

The share applied to the global estimates is 952 s of the 1,463 serial seconds and 454 s of the 698 wall seconds at 6 workers. The near field roughly triples per-tile time on dense tiles (t006-021: 3.86 of 5.77 s), so most of the rise in the global wall-time estimate from 207 s to 698 s is the near-field term. The rest comes from the 2025 input having more live blocks and records.

## Deletion readiness

The gate printed **deletion-ready**:
- `git grep` over scripts, cloudflare, lib, test, website/src and website/scripts finds none of: the 2024 gz SHA-256 prefix, the 2024 tiled SHA-256 prefix, the 2024 gz file name, the 2024 tiled file name, or the 2024 gz byte count.
- zone_profiles has no VNL or TILED attribute and no year-2024 record.
- preregistration.json, calibration-report-2024.json, comparator-benchmark-2024.json, fallback-centre-evaluation.json and fallback-footprint-evaluation.json are unchanged. calibration-report.json, comparator-benchmark.json and fallback-nearfield-evaluation.json are also unchanged across this plan's commits.

Untracked files the orchestrator may delete. This plan deleted and moved nothing:

| File | Bytes |
|---|---|
| `VNL NPP 2024 Global Masked Data.tif.gz` (repository root) | 328,397,352 |
| `data/zones/vnl/vnl-2024.tif` | 357,669,278 |
| `data/zones/vnl/vnl-2024.json` (its receipt) | 314 |
| `data/zones/calibration/production-scatter.npy` (unprefixed 2024 scatter cache; nothing reads it after 14-25) | 80,640,128 |
| `data/zones/calibration/production-scatter.json` (its receipt) | 1,193 |

Out of this gate: the website mirror of apply_skyglow.py under website/content still holds the old usage line until plan 14-20 re-syncs it.

## Accomplishments

- `config_from_report` reads the raster through `registered_source(report inputHashes.vnlGzipSha256)` (vnl_source plus verify_source). It checks the receipt and the tiled hash against `derivedRasterSha256` and preregistration `inputs.vnlDerivedSha256`. It requires preregistration version 2 in both the report and the committed preregistration, and maps `adoption.recipe` through `RECIPE_RULES` (three ids; an unknown id fails). It also checks that the v3 evaluation belongs to this report and this field. Provenance adds vnlName, vnlYear and preregistrationVersion. The real configuration resolves to `data/zones/vnl/vnl-2025.tif` with the default field (footprint-mean, own-block).
- `publish()` builds `sources.vnl` {name, year, bytes, sha256} from the registry and keeps `derivedRasterSha256`. The calibration block gains `preregistrationVersion` and `supersededReport`, copied from calibration-report.json `supersedes.report` {path, sha256}; the archived report is never opened. An unregistered hash fails before the file is moved. The bundle directory is the module constant `BUNDLE_ROOT`.
- `legacy_cell_values` takes an optional cost dict, and `compute_tile` records `nearFieldCells` and `nearFieldSeconds` in each tile's metadata. `resource_budget` writes `resources.nearField`. Timing enters neither the record bytes, checkpoint validation nor the fingerprint (tested: an edited nearFieldSeconds keeps a shard valid).
- Pilot: `station_parity_method` names the v3 evaluation. `pilot_identity` adds recipe, vnlYear and preregistrationVersion at the top level. `previous_pilot_record` cites the replaced pilot by SHA-256 and the commit that last wrote it (90c0ddd1…), with status, fingerprint, algorithm and a field label (legacy-scatter-footprint-v2 from astr-release-builder-2), and copies no raster hash. Its four hole cells are re-evaluated with cell_components, including nearField.
- Task 2: no 2024 alias or registry record. `previous_vintage` uses PREVIOUS_REPORT_YEAR. Test fixtures use the synthetic hash `"7e57" * 16`. `zone_reference_locations.py` requires `--vnl-sha256` and resolves it through the registry. The apply_skyglow usage line reads `--tif PATH_TO_VNL_GZ`.

## Task Commits

1. **Task 1: build from the 2025 inputs and name the source from the registry** - `84737fa` (feat; tests in the same commit, as the plan's commit message specifies)
2. **Task 2: remove the 2024 VNL input from the registry and scripts** - `52a9ca9` (refactor; tests in the same commit)
3. **Task 3: re-run the representative pilot on the 2025 input** - `d16d69d` (test; build-pilot.json only)

**Plan metadata:** not committed (commit_docs: false)

## TDD Gate Compliance

This is a `type: execute` plan with `tdd="true"` tasks, and its commit messages put tests and code in one commit per task, as in 14-24 and 14-25. There are no separate `test(...)` RED commits; that is intended, not a gate violation.

- **Task 1 RED:** 46 tests ran: 32 passed, 1 failed, 13 errored (14 failing tests). The target `test_tile_metadata_and_resource_budget_measure_the_near_field_cost` failed on its planned assertion (`'nearFieldCells' not found` in the tile metadata). The errors were the missing `BUNDLE_ROOT`, `station_parity_method` and `previous_pilot_record` names. Classifier: RED_EVIDENCE_OK (unittest). Semantic assessment: the target ran and failed for the intended reason, with no import, syntax or fixture fault. Record: `.planning/phases/14-rebuilt-and-validated-zone-release/.red/14-26-task1-red.json` (not committed).
- **Task 1 GREEN:** test_build_zone_release 46 OK, test_zone_release 6 OK, test_calibrate_zones 57 OK, test_zone_fallback_evaluation 26 OK.
- **Task 2 RED:** 58 tests ran: 1 failure, 2 errors. The target `test_registry_holds_only_the_2025_input` failed on its planned assertion (the registry list still held the 2024 record). The errors were the missing `PREVIOUS_REPORT_YEAR` and the registry lookup of the synthetic previous hash. Classifier: RED_EVIDENCE_OK. Semantic assessment: intended failures only. Record: `.red/14-26-task2-red.json`.
- **Task 2 GREEN:** test_calibrate_zones 58 OK, test_zone_reference_locations 2 OK, test_build_zone_release 46 OK, test_zone_fallback_evaluation 26 OK, test_zone_legacy_centre 1 OK, test_zone_legacy_recipe 20 OK, test_zone_release 6 OK.
- No refactor commit was needed.

## Files Created/Modified

- `scripts/build_zone_release.py`: registry- and report-driven configuration, registered_source, RECIPE_RULES, BUNDLE_ROOT, registry-named manifest source, near-field cost, pilot identity and provenance helpers
- `scripts/test_build_zone_release.py`: ReleaseInputsTest (13 tests on patched pins and synthetic rasters), the near-field cost test and the release-checks hash test
- `scripts/zone_profiles.py`: 2025-only registry, no aliases
- `scripts/zone_validation.py`: PREVIOUS_REPORT_YEAR and vintage_year from inputHashes.vnlSource
- `scripts/test_calibrate_zones.py`: synthetic previous-vintage hash, the 2025-only registry test and the pinned-year test
- `scripts/zone_reference_locations.py`: required `--vnl-sha256` through the registry
- `scripts/apply_skyglow.py`: generic usage line
- `docs/data/zones/build-pilot.json`: the 2025 pilot record

## Decisions Made

- `resources.nearField` also records `tileSeconds`, `globalSerialSeconds`, `globalWallSecondsAtRecommended` and its method, so the near-field effect on the global wall-time estimate can be read from the record.
- `vintage_year` keeps the registry as the fallback for a report without inputHashes.vnlSource. Only the archived report skips it.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing check] Two extra pins in config_from_report**
- **Found during:** Task 1
- **Issue:** the plan pins the gz through the registry and the tiled file against derivedRasterSha256, but does not tie them to the committed preregistration's inputs, or the built recipe id to adoption.recipe.
- **Fix:** the report's gz hash must equal preregistration `inputs.vnlGzipSha256`, the tiled hash must equal `inputs.vnlDerivedSha256`, and `config.recipe.describe()["id"]` must equal `adoption.recipe`. This matches zone_fallback_evaluation.select_raster.
- **Files modified:** scripts/build_zone_release.py
- **Committed in:** 84737fa

**2. [Rule 2 - Correctness] publish verifies the report before copying supersedes.report**
- **Found during:** Task 1
- **Issue:** supersededReport is copied from calibration-report.json at publish time, but nothing tied that file to the report the build was configured from.
- **Fix:** publish refuses unless calibration-report.json hashes to provenance `calibrationReportSha256`. Both refusals run before the release file is moved.
- **Committed in:** 84737fa

**3. [Rule 2 - Correctness] blockingFinding names every failed pilot condition**
- **Found during:** Task 1
- **Issue:** a pilot that failed byte parity, the resume or station parity, but passed check_release, would have been pilot-failed with no blockingFinding. The holes text also always claimed the perimeter check passed.
- **Fix:** the pilot's own conditions are listed in blockingFinding. The perimeter sentence appears only when perimeter passed, and the N range of the hole cells is added. No check changed.
- **Committed in:** 84737fa

**4. [Rule 3 - Testability] Pilot and publish helpers extracted**
- **Found during:** Task 1
- **Issue:** pilot() needs the production raster and a subprocess build, and publish() wrote into the repository's cloudflare/releases, so neither could be tested on synthetic inputs.
- **Fix:** station_parity_method, pilot_identity, previous_pilot_record, last_commit and registered_source are separate functions, and the bundle directory is BUNDLE_ROOT. pilot() calls them; its behaviour is unchanged apart from the planned fields.
- **Committed in:** 84737fa

---

**Total deviations:** 4 auto-fixed (3 Rule 2, 1 Rule 3), adding checks and testability only.
**Impact on plan:** none on the field, the checks or the pilot procedure. No scope creep.

## Issues Encountered

- The pilot failed the hard holes check (10 cells). This is a recorded outcome, not a fault: pilot exited 1 as designed, and the record carries the diagnosis above.
- `zone_reference_locations.py --check` now also needs `--vnl-sha256`, because the plan makes the argument required. The committed reference-locations.json and failure-investigation.json were not regenerated.

## Known Stubs

None.

## Threat Flags

None. T-14-56 (registry-named source, unregistered hash refused), T-14-57 (check source hash pinned in a test and the verify step), T-14-58 (5 GiB guard, measured near-field cost, scratch removed) and T-14-60 (2024-free registry and deletion gate) are implemented and tested. There is no new endpoint, auth path or trust-boundary surface.

## Constraints honoured

- No production call (Worker, R2, D1) and no package install. No global build, upload or manifest.
- No raster deleted, moved or staged; `git ls-files data/zones` is empty. No step read the 2024 raster.
- preregistration.json, calibration-report*.json, comparator-benchmark*.json and the v1, v2 and v3 fallback evaluations are unchanged. No aerosol term entered the build.
- No .planning plan file edited. Plan 14-12, website/content/zone-scale.mdx and .planning/ were not staged.
- The executor's protected-branch assertion flags `main`. The orchestrator stated that commits on main are expected (branching_strategy none), as in 14-23 to 14-25. All three commits went through normal hooks, without --no-verify.
- No permission was denied.

## User Setup Required

None.

## Next Phase Readiness

- **Orchestrator:** the five untracked 2024 files listed under Deletion readiness can be deleted; no tracked script depends on them.
- **14-15 Task 2 (owner pilot gate):** decide on the 10 hole cells. Each is a cell whose footprint pixels are all zero in the 2025 composite and whose S + N leaves r just below 0.32, surrounded by stored neighbours at r >= 0.67. The budget to approve is 6 workers, 2.2 GB RAM, 1.95 GB scratch and an estimated 698 s wall (181 to 1,064 s). The owner should also see the 14-25 preregistration deviation (F1 and F5 not run).
- **14-15 Task 3 (global build, manifest and bundle):** blocked until the owner decides. `build_zone_release.py build` would fail its own check_release on the same holes rule.
- **14-20:** re-sync the website mirror of apply_skyglow.py.

---
*Phase: 14-rebuilt-and-validated-zone-release*
*Completed: 2026-12-10*

## Self-Check: PASSED

- FOUND: all 7 modified scripts, docs/data/zones/build-pilot.json and this SUMMARY
- FOUND commits on HEAD: 84737fa, 52a9ca9, d16d69d (git rev-list --count c6023c2..HEAD = 3)
- Re-run: test_build_zone_release 46 OK, test_zone_release 6 OK, test_calibrate_zones 58 OK, test_zone_fallback_evaluation 26 OK, test_zone_reference_locations 2 OK, test_zone_legacy_centre 1 OK, test_zone_legacy_recipe 20 OK. The builder grep gate printed ok, the check source hash printed ok unchanged, the registry gate printed ok registry 2025 only, the importer gate printed ok, the pilot assertion printed "ok pilot-failed 10 6 16.94 us/cell", the scratch/commit gate printed ok, and the deletion-readiness gate printed deletion-ready.
- The SUMMARY metadata commit was not made: the gsd-tools commit call was denied by the permission classifier, and commit_docs is false.
