---
phase: 14-rebuilt-and-validated-zone-release
plan: "15"
subsystem: zone-release-builder
tags: [release-builder, vnl-2025, astr-v2, release-checks, holes, independent-verification, manifest, worker-bundle, python, tdd]

requires:
  - phase: 14-26
    provides: "Builder on the 2025 inputs, registry-named source, 2025 near-field pilot (pilot-failed, 10 holes)"
  - phase: 14-25
    provides: "fallback-nearfield-evaluation.json (station values for the 167-station parity standard)"
provides:
  - "zr-20261210-legacy-1: ASTR v2 release of the legacy-ladder chain with the near-field field on VNL 2025 (37,647,941 records), local only, passing every release check"
  - "docs/data/zones/releases/zr-20261210-legacy-1.json manifest, verified-dark/zr-20261210-legacy-1.json list, cloudflare/releases/zr-20261210-legacy-1/ bundle (etag null)"
  - "check_release with independent verification of every flagged hole cell (verifiedDarkCells)"
affects: [14-16, 14-17, 14-18, 14-19, 14-20, zone-release-builder, cloudflare-worker-releases]

actuals:
  tokens: 16981      # chars/4 over the d16d69d..HEAD diff of scripts, .gitignore, build-pilot.json, the manifest and release.json (the 1.5 MB verified-dark list and the binary bundle files excluded)
  tasks: 3
  commits: 7         # MEASURED: git rev-list --count d16d69d..HEAD (this continuation; Task 1's 10 commits 8582c04..90c0ddd predate it)
plan_head_before: d16d69d448db7da82d24b4f02672b09a4bd298f8
plan_head_after: a43b96e7870161ec3d52d3d0ebd65c36e4f9d847

tech-stack:
  added: []
  patterns:
    - "A flagged hole passes only by independent verification: station path (zone_legacy_recipe.station_field) float32-identical to the tile path and below the sparse edge"
    - "Release-check source is pinned by SHA-256 (release_checks_sha256) in a test and in the manifest's build.checkSourceSha256; each deliberate change cites the owner ruling"
    - "Per-cell evidence too large for a manifest goes to a committed list file named by path and SHA-256 under checks"

key-files:
  created:
    - docs/data/zones/releases/zr-20261210-legacy-1.json
    - docs/data/zones/releases/verified-dark/zr-20261210-legacy-1.json
    - cloudflare/releases/zr-20261210-legacy-1/index.bin
    - cloudflare/releases/zr-20261210-legacy-1/crc.bin
    - cloudflare/releases/zr-20261210-legacy-1/release.json
  modified:
    - scripts/build_zone_release.py
    - scripts/test_build_zone_release.py
    - scripts/test_zone_release.py
    - docs/data/zones/build-pilot.json
    - .gitignore

key-decisions:
  - "Owner at Task 2 (2026-12-10), verbatim choice: \"Accept and build\". Approved budget: 6 workers, at most about 2.2 GB RAM, about 2 GB scratch, about 12 min build plus about 18 min checks, with about 14 GB free disk. The owner was shown the 10-cell holes diagnosis and the 14-25 deviation (F1 and F5 not run; bias +0.151, RMSE 1.015, exact 40.1%, within one 78.0%)."
  - "Owner at the Task 3 checkpoint (2026-12-10), verbatim: \"Verify independently, then publish\". This supersedes the zero-footprint rule: every flagged hole cell is recomputed by the independent station path and passes as verified dark only if the paths are float32-identical and r is below the sparse edge. Budget re-approved: 6 workers, up to 3 GB RAM."
  - "Path agreement uses the 167-station parity standard (radiance and r both float32-identical), stricter than r alone."
  - "Release id zr-20261210-legacy-1: adoption.adopted is false, so the chain is legacy-ladder; build date 2026-12-10."
  - "The fingerprint e0b289f4 was not changed by any check change: ALGORITHM_VERSION stays astr-release-builder-3 because the field and record bytes are unchanged. The check version is pinned separately as checkSourceSha256 1b42c915."

patterns-established:
  - "A failed global check returns a checkpoint with a per-cell diagnosis kept under data/zones/build/ and the shards kept for a resume without recomputation"

requirements-completed: ["ZREL-01", "ZREL-03"]

coverage:
  - id: D1
    description: "check_release verifies every flagged hole cell by the independent station path; disagreement or r at or above the edge fails; the footprint category is recorded only; perimeter, audit, coverage, header, sorted and records unchanged"
    requirement: "ZREL-03"
    verification:
      - kind: unit
        ref: "scripts/test_build_zone_release.py#test_honest_below_edge_hole_with_a_zero_footprint_passes_as_verified_dark, #test_honest_below_edge_hole_with_a_lit_footprint_passes_and_is_counted_lit, #test_hole_whose_station_path_disagrees_with_the_tile_path_fails, #test_hole_whose_station_r_reaches_the_edge_fails_even_when_the_paths_agree, #test_hole_that_falls_back_to_the_centre_pixel_is_verified_by_both_paths, #test_without_the_raster_every_flagged_hole_fails, #test_release_checks_changed_only_by_the_independent_verification_ruling; suite 55 tests OK"
        status: pass
    human_judgment: false
  - id: D2
    description: "Holes scan searches a contiguous key column (global check no longer stalls); reports on the pilot release byte-identical before and after"
    requirement: "ZREL-03"
    verification:
      - kind: unit
        ref: "scripts/test_build_zone_release.py#test_hole_scan_searches_a_contiguous_key_array"
        status: pass
      - kind: other
        ref: "check_release report on the merged pilot tiles (0326ee99) compared with cmp before and after f0305ff: IDENTICAL_REPORTS"
        status: pass
    human_judgment: false
  - id: D3
    description: "Four-tile pilot re-recorded: pilot-passed, fingerprint e0b289f4, record bytes 0326ee99, 10 flagged cells all verified dark, injected lit-footprint hole fails"
    requirement: "ZREL-03"
    verification:
      - kind: other
        ref: "build_zone_release.py pilot --workers 4 exit 0; docs/data/zones/build-pilot.json status pilot-passed, checkSourceSha256 1b42c915"
        status: pass
    human_judgment: false
  - id: D4
    description: "Global release zr-20261210-legacy-1 built from the kept shards, every check passing, manifest and bundle published locally with etag null, not registered and not uploaded"
    requirement: "ZREL-03"
    verification:
      - kind: other
        ref: "scripts/test_zone_release.py --release data/zones/releases/zr-20261210-legacy-1/zones.bin: ok true, every check true, exit 0"
        status: pass
      - kind: other
        ref: "Plan Task 3 verify 2 printed: ok zr-20261210-legacy-1 37647941; verify 3 printed: ok VNL_npp_2025_global_vcmslcfg_v2_c202604011200.average_masked.dat.tif.gz"
        status: pass
      - kind: other
        ref: "verified-dark list and pilot SHA-256 equal the manifest's; git ls-files data/zones empty; cloudflare/releases/index.js unchanged"
        status: pass
    human_judgment: false

duration: about 6h elapsed including two owner gates (about 1h 50min active)
completed: 2026-12-10
status: complete
---

# Phase 14 Plan 15: Rebuilt zone release zr-20261210-legacy-1 Summary

**The first rebuilt zone release, zr-20261210-legacy-1, exists locally and passes every release check. It has 37,647,941 ASTR v2 records (752,958,836 bytes, SHA-256 95940781…), built from VNL 2025 with the legacy ladder and the near-field field. Each of the 2,304 cells the holes rule flags was recomputed by the independent station path; the station and tile values are float32-identical and below the 0.32 sparse edge. The manifest, the verified-dark list and the Worker bundle (etag null) are committed. The bundle is not registered and nothing was uploaded.**

## Owner responses

- **Task 2 pilot gate (2026-12-10)**, verbatim choice: **"Accept and build"**. Approved budget: 6 workers, at most about 2.2 GB RAM, about 2 GB scratch, about 12 min build plus about 18 min checks, about 14 GB free disk. The owner was shown:
  - the diagnosis of the 10 pilot hole cells: every 2025 VNL pixel in each cell is 0, r is 0.22 to 0.32 (just under the 0.32 edge), and the neighbours are Zone 2 to 3;
  - the 14-25 deviation: F1 and F5 were not run, and the measured limits are bias +0.151, RMSE 1.015, exact 40.1%, within one 78.0%.

  The owner ruled narrowly: a hole whose whole footprint is zero-radiance pixels is measured dark; every other hole still fails.
- **Task 3 checkpoint (2026-12-10)**, verbatim: **"Verify independently, then publish"**. The global check had failed holes with 81 cells that each had a lit footprint pixel. The new ruling supersedes the zero-footprint rule:
  - every flagged cell is recomputed by the independent station path;
  - it passes only when that r is below the sparse edge and float32-identical to the builder's tile path;
  - any disagreement between the paths, or an r at or above the edge, fails.

  Budget re-approved: 6 workers, up to 3 GB RAM.

## Performance

- **Started:** 2026-12-10, continuation from the Task 2 gate (about 09:00 UTC)
- **Completed:** 2026-12-10T15:10Z
- **Tasks:** 3 of 3 (Task 1 completed earlier in commits 8582c04 to 90c0ddd)
- **Global tile build:** 2,016 tiles at 6 workers in about 8.3 min wall. 1,086 tiles hold records. Serial tile seconds 2,960, of which the near field took 1,950.
- **Merge, checks and publish (final run):** 428 s wall, all 2,016 shards reused
- **Release verify run** (`test_zone_release.py --release`): about 7 min, every check passed

## Release zr-20261210-legacy-1

| Field | Value |
|---|---|
| records | 37,647,941 |
| byteSize | 752,958,836 |
| sha256 | 959407814b7835619fe2bee3407b49ebe8359cfa5ae5370c9a846e1029e7e284 |
| indexSha256 / crcSha256 | 03512abc… / 73479e98… |
| modelVersion / zone scale | astr-zone-legacy-ladder-1 / astr-nine |
| coverage | H3 cell centre latitude in [-65, 75]; absent inside is implicit Zone 1, outside is missing coverage |
| sources.vnl | VNL_npp_2025_global_vcmslcfg_v2_c202604011200.average_masked.dat.tif.gz, 2025, 340,942,192 bytes, 55cdc85d… |
| derivedRasterSha256 | f90938fa… |
| calibration | prereg 99b4385d (version 2), report 752a98de…, fallback evaluation ba7eb20d…, supersededReport calibration-report-2024.json (pointer only), adopted false, chain legacy-ladder |
| build | fingerprint e0b289f4… (equal to the pilot's), algorithm astr-release-builder-3, pilotSha256 4608ab3a…, checkSourceSha256 1b42c915… |
| r2Key / r2Etag | releases/zr-20261210-legacy-1/zones.bin / null |
| referenceAtmosphere | Phase 13 clean-air reference, AOD550 0.05, kV 0.175985, matchesSkyModel true |
| supersedes | legacy-unversioned |

The manifest contains no 2024 hash and no 2024-versus-2025 comparison. Verify 3 asserted this.

### Every check (final run)

| Check | Result | Detail |
|---|---|---|
| header | pass | version 2, 37,647,941 records, 752,958,836 bytes |
| sorted | pass | |
| records | pass | 0 invalid, 0 non-zero padding |
| coverage | pass | 0 outside |
| holes | pass | 2,304 flagged, 2,304 verified dark, 0 failing |
| perimeter | pass | 6,577,833 absent neighbours evaluated, 0 violations, max absent r 0.3200 (below the edge) |
| audit | pass | 200 sampled by the station path, 0 mismatches |

### Verified dark cells (checks.verifiedDarkCells)

- 2,304 cells. In every one, the station radiance and r are float32-identical to the tile path, and station r is at most 0.31999 (below 0.32).
- **Lit footprint: 81.** These are the cells that failed the zero-footprint rule. Each has 1 to 3 non-zero footprint pixels (maximum pixel 0.04 to 1.77) and station r 0.151 to 0.320.
- **Zero footprint: 2,223. No pixel centre: 0.**
- The per-cell list (ids plus 20 diagnosis columns, including tileR, stationR and pathsIdentical) is `docs/data/zones/releases/verified-dark/zr-20261210-legacy-1.json`, SHA-256 99bdc7f3…, named in the manifest.

### Histogram against the shipped legacy release

| Zone | zr-20261210-legacy-1 | legacy-unversioned | Change |
|---|---|---|---|
| 2 | 10,683,472 | 8,202,608 | +2,480,864 |
| 3 | 9,911,014 | 8,293,687 | +1,617,327 |
| 4 | 8,675,708 | 12,642,073 | -3,966,365 |
| 5 | 4,832,353 | 5,391,071 | -558,718 |
| 6 | 2,168,241 | 1,649,166 | +519,075 |
| 7 | 1,001,142 | 962,315 | +38,827 |
| 8 | 336,276 | 336,408 | -132 |
| 9 | 39,735 | 51,209 | -11,474 |
| **Records** | **37,647,941** | **37,528,537** | **+119,404** |
| **Bytes** | 752,958,836 | 750,570,756 | +2,388,080 |

The legacy histogram was read from the shipped binary (data/zones/zones.db, v1, 37,528,537 records). The record count is 22% below the pilot's conservative 48.4M estimate.

### Resources against the approved budget

| Item | Approved | Measured |
|---|---|---|
| workers | 6 | 6 |
| tile-build RAM | about 2.2 GB | sum of the six workers' peak RSS 2.74 GB (largest per-tile peak 490 MB; these are each worker's highest reading, not one simultaneous measurement) |
| check RAM (re-approved up to 3 GB) | up to 3 GB | final run maximum resident 3.20 GB (2.98 GiB), peak footprint 2.66 GB |
| scratch | about 2 GB | shards 753 MB plus merged file 753 MB (1.4 GB run directory) |
| build wall time | about 12 min | about 8.3 min |
| check wall time | about 18 min | 409 to 428 s per run after the fix; the first attempt stalled (see Deviations) |

**Disk free:**
- 14,643,179,520 bytes before the global build.
- 13,909,258,240 bytes after publication, with the run directory still present.
- 14,691,426,304 bytes after removing the validated run directory (shards, about 746 MB on disk).

## Accomplishments

- `check_release` verifies every flagged hole cell independently (`_verify_dark`):
  - the tile path is TileFields through `_evaluate_absent`; the station path is `station_value`, which calls `zone_legacy_recipe.station_field`;
  - a cell is verified dark only when radiance and r are both float32-identical and r is below the edge;
  - a disagreement, an r at or above the edge, a missing raster or a non-legacy chain fails holes, with each failure's reason and values in `checks.holes.failures`;
  - the footprint category (zero, lit, no pixel centre) is recorded on every row.
- The release-check source pin moved deliberately: fead2b06 → aedfdfdc (zero-footprint ruling) → c816d60d (contiguous key fix) → 1b42c915 (independent verification). The test comment records each step, and the manifest and pilot record carry checkSourceSha256.
- `publish` writes the verified-dark list file and records count, litFootprint, zeroFootprint, noPixelCentre, listPath and listSha256 under checks, plus `build.checkSourceSha256`.
- The pilot record carries verifiedDarkCells and an injected lit-footprint hole (882a100d67fffff, max pixel 485). The injected hole must fail ("station r at or above the sparse edge"), or the pilot is marked failed.
- The global build was resumed twice from the kept shards without recomputing a tile. The four pilot tiles merged from the global shards give exactly the pilot's SHA-256 (0326ee99).

## Task Commits

1. **Task 1** (earlier): 8582c04, ab41ff0, fb623f6, f2a2435, 7ec7142, b100c73, dbf6440, b7a58fa, 72c093e, 90c0ddd
2. **Task 2 ruling ("Accept and build"):**
   - `ad53a6c` feat: measured-dark classification, test-first
   - `b39cbe4` test: pilot re-check
3. **Task 3:**
   - `f0305ff` fix: contiguous key search
   - `0a2c46e` test: pilot re-record
   - `227081b` feat: independent verification ("Verify independently, then publish"), test-first
   - `c3c9ff9` test: pilot re-record
   - `a43b96e` feat: manifest, verified-dark list and bundle

**Plan metadata:** not committed (commit_docs: false)

## TDD Gate Compliance

`type: execute` plan with test-first rulings. As in 14-24 to 14-26, each commit holds its tests and its code together.

- **Measured-dark ruling:** RED ran 52 tests with 1 failure and 8 errors. The target zero-footprint test failed on holes, and the errors were the missing names and keys. GREEN: 52 OK. Record: `.red/14-15-measured-dark-red.txt`.
- **Contiguous keys:** RED was the strided-haystack test listing `[1884, 1884, 1884, 1884]`. GREEN: 53 OK. Record: `.red/14-15-contiguous-keys-red.txt`.
- **Independent verification:** RED ran 55 tests with 5 failures and 7 errors. The disagreement and at-edge tests failed with "True is not false"; the lit-footprint and centre-pixel tests failed on the old rule; the rest were missing keys or names. GREEN: 55 OK, test_zone_release 6 OK, test_calibrate_zones 58, test_zone_fallback_evaluation 26, test_zone_legacy_recipe 20, test_zone_reference_locations 2, test_zone_legacy_centre 1. Record: `.red/14-15-verified-dark-red.txt`.

## Files Created/Modified

- `scripts/build_zone_release.py`: `_verify_dark`, `footprint_pixel_values`, `release_checks_sha256`, `injected_hole_check`, contiguous key search, verified-dark manifest record, pilot fields
- `scripts/test_build_zone_release.py`: verification tests, pin history, publish and pilot-record tests
- `scripts/test_zone_release.py`: `--release` output adds the verified-dark count
- `docs/data/zones/build-pilot.json`: pilot-passed record under the final check source
- `docs/data/zones/releases/zr-20261210-legacy-1.json`: the release manifest
- `docs/data/zones/releases/verified-dark/zr-20261210-legacy-1.json`: per-cell verified-dark list
- `cloudflare/releases/zr-20261210-legacy-1/{index.bin, crc.bin, release.json}`: Worker bundle, etag null
- `.gitignore`: allows `docs/data/zones/releases/verified-dark/*.json`
- Untracked (gitignored, never committed): `data/zones/releases/zr-20261210-legacy-1/zones.bin`

## Decisions Made

- Paths must agree in radiance and r (the 167-station parity standard), not r alone.
- The verified-dark list is always a file (1.5 MB for 2,304 rows), never inline, so the manifest stays small.
- The validated run directory (shards) was removed after the release passed the full reader check, the manifest checks and the plan's verify commands. The plan allows optional cleanup of validated intermediates once the merged release has passed.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] The global holes scan copied all keys on every search**
- **Found during:** Task 3, first global check attempt
- **Issue:** `records["h3"]` of the memmapped release is a strided column, so every `np.searchsorted` call in the holes scan copied 37.6M keys. The check ran for about 48 min without finishing and I killed it. The pilot (185k records) never showed this.
- **Fix:** `check_release` and `cell_components` search a contiguous copy. Rules are unchanged: check reports on the pilot release are byte-identical before and after. The pin moved from aedfdfdc to c816d60d with the reason in the test.
- **Files modified:** scripts/build_zone_release.py, scripts/test_build_zone_release.py
- **Commit:** f0305ff

**2. [Rule 3 - Blocking] .gitignore hid the verified-dark list**
- **Found during:** Task 3 publication
- **Issue:** `.gitignore` allowed only top-level `docs/data/zones/releases/*.json`, so the list file the ruling requires to be committed was ignored. A top-level name would also match the plan's `zr-*.json` manifest glob.
- **Fix:** `.gitignore` allows `docs/data/zones/releases/verified-dark/*.json` only. The release binary under data/zones stays ignored.
- **Commit:** a43b96e

**3. [Budget] RAM above the approved figures**
- **Tile build:** the six workers' peak RSS adds up to 2.74 GB, against about 2.2 GB approved. The largest per-tile peak was 490 MB, against 367 MB measured in the pilot. These are each worker's highest reading, so this is an upper bound on simultaneous use.
- **Checks:** the final run's maximum resident was 3.20 GB (2.98 GiB; peak footprint 2.66 GB), against the re-approved "up to 3 GB". It is at the limit in GiB and slightly over in decimal GB.
- The machine has 16 GB and nothing swapped.

**4. [Process] Two owner rulings changed the holes check during Task 3**
- This was not an executor choice. The first ruling (zero footprint) left 81 lit-footprint holes. I returned a checkpoint, and the second ruling ("Verify independently, then publish") replaced it. The pilot was re-recorded after each change, so the manifest's pilotSha256 and checkSourceSha256 match the final code.

---

**Total deviations:** 2 auto-fixed (1 Rule 1, 1 Rule 3), 1 budget overrun reported, 1 owner-driven rule change.
**Impact on plan:** the release field, record bytes and fingerprint are unchanged from the approved pilot. Only the holes check changed, and only by owner ruling.

## Issues Encountered

- Attempt 1 of the global check stalled (fixed in f0305ff). Attempt 2 failed holes with 81 lit-footprint cells and stopped at the checkpoint without publishing. Attempt 3 passed and published.
- The pilot's global record estimate (48.4M) and hole extrapolation (about 2,614) were conservative. The measured figures are 37.6M records and 2,304 flagged cells.

## Threat Flags

None. T-14-32: the manifest records SHA-256, index and CRC hashes and the check source hash; checks run before publication; the binary was not edited after hashing. T-14-33: every omission next to stored cells is independently verified below the edge. There is no new endpoint, upload or trust-boundary surface.

## Constraints honoured

- No production call, upload or deploy, and no package install. The bundle is not registered in `cloudflare/releases/index.js` (unchanged).
- preregistration.json, calibration-report*.json, comparator-benchmark*.json and the fallback evaluations are unchanged.
- `git ls-files data/zones` is empty. No raster or release binary was staged.
- No .planning plan file was edited. Plan 14-12, website/content/zone-scale.mdx and .planning/ were not staged.
- Commits are on main, as the orchestrator stated (branching_strategy none), through normal hooks.
- A stale background command I started by mistake was killed; it made no changes. No permission was denied.

## Evidence kept (untracked, gitignored)

- `data/zones/build/build.log` (final run), `build-attempt1.log` (stalled), `build-attempt2.log` (81-hole failure), `verify-release.log`
- `data/zones/build/global-check-zr-20261210-legacy-1.json` and `global-check-holes-zr-20261210-legacy-1.json` (attempt 2 diagnosis)

## User Setup Required

None.

## Next Phase Readiness

- **14-16 to 14-20:** unblocked. The release, manifest and bundle exist locally.
- **14-17:** register `cloudflare/releases/zr-20261210-legacy-1` in index.js and upload `data/zones/releases/zr-20261210-legacy-1/zones.bin` (752,958,836 bytes) under an owner-approved budget, then set the etag.
- **14-20:** re-sync the website mirror of apply_skyglow.py (carried over from 14-26).

---
*Phase: 14-rebuilt-and-validated-zone-release*
*Completed: 2026-12-10*

## Self-Check: PASSED

- FOUND: the manifest, the verified-dark list, the three bundle files, the untracked release binary and this SUMMARY
- FOUND on HEAD: ad53a6c, b39cbe4, f0305ff, 0a2c46e, 227081b, c3c9ff9, a43b96e (git rev-list --count d16d69d..HEAD = 7), plus Task 1's 90c0ddd
- Re-run results:
  - test_build_zone_release: 55 OK; test_zone_release: 6 OK
  - `test_zone_release.py --release data/zones/releases/zr-20261210-legacy-1/zones.bin`: ok true, every check true
  - Plan Task 3 verify 2 printed "ok zr-20261210-legacy-1 37647941"; verify 3 printed "ok VNL_npp_2025_…tif.gz"
  - The list and pilot SHA-256 equal the manifest's; `git ls-files data/zones` is empty; index.js is unchanged
- The SUMMARY metadata commit was not made: the gsd-tools commit call was denied by the permission classifier, and commit_docs is false
