---
phase: 14-rebuilt-and-validated-zone-release
plan: "16"
subsystem: zone-validation
tags: [recheck, zrel-02, reference-locations, ground-truth, h3, formula-parity, python, tdd]

requires:
  - phase: 14-05
    provides: "reference-locations.json (landmark coordinates and pinned cells) and failure-investigation.json"
  - phase: 14-15
    provides: "zr-20261210-legacy-1 release binary and manifest"
provides:
  - "scripts/validate_zones_db.py: 25-place recheck through zone_release_format.lookup; measured, atlas-only and no-data rows; parity runner; --check byte comparison"
  - "docs/data/zones/recheck-25.json: per-place values for both releases, accuracy per release, historical failures, labelled atlas comparison, ground-evidence links, parity record"
affects: [14-17, 14-18, 14-19, 14-20, website-zone-scale, zone-validation]

actuals:
  tokens: 30287      # chars/4 over the a43b96e..HEAD diff (validate_zones_db.py, test_validate_zones_db.py, recheck-25.json)
  tasks: 2
  commits: 2         # MEASURED: git rev-list --count a43b96e..HEAD
plan_head_before: a43b96e7870161ec3d52d3d0ebd65c36e4f9d847
plan_head_after: d0752c9763ed5feb3dd8a9d409240c39b119cea9

tech-stack:
  added: []
  patterns:
    - "Expected zones come only from kept ground stations within a declared match radius; places without one are atlas-only and never count"
    - "Archived-file guard reads the forbidden strings from the manifests and reports themselves, so the script names none of them"
    - "--check rebuilds from the releases recorded in the committed file and carries createdOn and the parity record"

key-files:
  created:
    - scripts/test_validate_zones_db.py
    - docs/data/zones/recheck-25.json
  modified:
    - scripts/validate_zones_db.py

key-decisions:
  - "Match radius 2 km (or the same res-8 cell), the plan's proposal, fixed as a constant before the recheck ran"
  - "Release zones are compared on the common astr-nine ladder; a stored ASTR v2 r is compared in float32, as the release checks do"
  - "Investigation outcome is 'fixed' only when the investigation marks the cause fixable and the recheck applies the fix (landmark coordinate); otherwise 'limit'"
  - "Ground evidence also links fallback-nearfield-evaluation.json, the held-out score of the released chain, to report continuous (F6), serialized (F7) and client-convention (F8) results separately"

patterns-established:
  - "Recheck output: provenance, rows, accuracy, historicalFailures, atlasComparisonSummary, parity, groundEvidence"

requirements-completed: ["ZREL-02"]

coverage:
  - id: D1
    description: "Recheck script reads both releases through the shared reader and labels each place measured, atlas-only or no-data"
    requirement: "ZREL-02"
    verification:
      - kind: unit
        ref: "scripts/test_validate_zones_db.py (23 tests: edge-equal, within-one, atlas-only, no-data, implicit, determinism, ties, guard, CLI check)"
        status: pass
    human_judgment: false
  - id: D2
    description: "recheck-25.json published: 25 rows in reference order, accuracy for both releases, historical failures closed out, parity separate"
    requirement: "ZREL-02"
    verification:
      - kind: other
        ref: "scripts/.venv/bin/python scripts/validate_zones_db.py --check --out docs/data/zones/recheck-25.json (rows 25, identical, exit 0)"
        status: pass
      - kind: other
        ref: "plan Task 2 verify 2 printed 'ok 0'; verify 3 (archived-file grep) printed 'ok'"
        status: pass
    human_judgment: false
  - id: D3
    description: "Judgment on the Singapore 'fixed' and Reykjavik/Ushuaia 'limit' outcomes and on the zero-measured result"
    requirement: "ZREL-02"
    verification: []
    human_judgment: true
    rationale: "Whether a coordinate-placement fix counts as 'fixed by the rebuild' when no ground measurement exists is an interpretation the owner should confirm"

duration: 12 min
completed: 2026-12-10
status: complete
---

# Phase 14 Plan 16: 25-place recheck of the rebuilt release Summary

**All 25 reference places were rechecked against zr-20261210-legacy-1 and the shipped legacy release. None has a kept ground station within 2 km, so 24 are atlas-only, McMurdo is no-data and no accuracy figure is reported. Reykjavik and Ushuaia remain limits tagged "cause unconfirmed". Singapore's coordinate-placement cause is fixed. All four parity commands exit 0, and the output says parity is not accuracy.**

## Performance

- **Duration:** about 12 min
- **Started:** 2026-12-10T15:10:42Z
- **Completed:** 2026-12-10T15:22:16Z
- **Tasks:** 2 of 2
- **Files modified:** 3

## Before and after

| | Before (Phase 2) | After (this recheck) |
|---|---|---|
| What was counted | Release zone against the Lorenz-atlas expectation, at the old test coordinates | Release zone against measured ground data within 2 km of the landmark |
| Result | 22 of 25 "pass" | **0 measured places, so no accuracy figure**: 24 atlas-only, 1 no-data |

The nearest kept station is 43 km away (Cape Town), then 64 km (New York). Most places are hundreds or thousands of km from one. Of the 167 kept stations, none falls in any landmark's cell or radius.

For comparison only (atlasComparisonSummary, not accuracy), on the common astr-nine ladder at the 24 landmark cells inside coverage:

| Release | Same zone as atlas | Within one zone |
|---|---|---|
| zr-20261210-legacy-1 | 17 of 24 | 20 of 24 |
| legacy-unversioned | 16 of 24 | 19 of 24 |

Atlas values are model output, and some Phase 2 expectations were edited to match the data (Pitfall 9). These counts are not accuracy.

## Historical failures (D-08)

| Place | Rebuilt | Legacy | Atlas (comparison) | Outcome |
|---|---|---|---|---|
| Reykjavik | 8 | 9 | 7 | Limit, "cause unconfirmed" (cause unresolved). Uncertainty: the expectation is atlas-derived; ground data and source-date radiance are needed |
| Singapore | 9 | 9 | 9 | Fixed: the cause was coordinate placement, removed by using the cited landmark. Not an accuracy claim, because there is no ground station |
| Ushuaia | 5 | 5 | 7 | Limit, "cause unconfirmed", same uncertainty |

Each row links docs/data/zones/failure-investigation.json.

## Ground evidence linked (held-out stations, not the 25 places)

Released chain (fallback-nearfield-evaluation.json, 130 stations, 84 groups):

| Result | Step | Bias | RMSE | Exact | Within one |
|---|---|---|---|---|---|
| Continuous model | F6 | +0.129 | 1.013 | 40.1% | 78.0% |
| Serialized (float32) | F7 | +0.129 | 1.013 | 40.1% | 78.0% |
| Client convention (omitted = r 0) | F8 | +0.151 | 1.015 | 40.1% | 78.0% |

- The released chain does not meet its targets (|bias| at most 0.1 mag, RMSE at most 0.3 mag). Bands 7 to 9 are not validated.
- The calibrated candidate was not adopted.
- The dark edge keeps astr-nine.
- No comparator claim is supported.
- Links: calibration-report.json and comparator-benchmark.json (preregistration version 2).

## Formula parity (separate from accuracy)

| Command | Exit | Result |
|---|---|---|
| `python3 scripts/test_astr_zone.py` | 0 | OK |
| `flutter test --no-pub test/core/utils/astr_zone_scale_test.dart` | 0 | +9, all passed |
| `(cd website && npx --no-install tsc --noEmit)` | 0 | no output |
| website vector assertions (`assertAstrVectors` from src/lib/sky-vectors.ts, compiled by the local tsc into a temporary directory, run by node) | 0 | assertAstrVectors passed |

All four ran on 2026-12-10.

## Accomplishments

- `validate_zones_db.py` was rewritten:
  - it takes `--release PATH[=MANIFEST]` (repeatable; without a manifest it finds one by SHA-256), `--out`, `--check`, `--run-parity` and `--created-on`;
  - every binary must hash to its manifest's SHA-256;
  - `ZONE_THRESHOLDS` and `radiance_to_zone` are removed;
  - `TEST_LOCATIONS` and `lat_lon_to_h3` are kept, and zone_reference_locations.py still imports `TEST_LOCATIONS`.
- Each row records:
  - coverage and kind;
  - for each release, zone, ladder zone, r (with rUpperBound for implicit cells) and the implicit flag;
  - the measured block or null, the nearest kept station distance, the labelled atlas comparison, withinOne, failureTag and the investigation.
- The accuracy block for each release counts measured rows only. It keeps three results apart: stored-cell point prediction, implicit interval and client convention (r = 0).
- The archived-file guard reads the strings it must reject from the manifests' supersededReport, the legacy manifest's sources, the reports' supersedes and previousVintage, and the removed input hash in the reference and investigation provenance. The script names none of them.

## Task Commits

1. **Task 1: rewrite the recheck around the shared reader** - `2d5b821` (feat; tests and code together, RED recorded first)
2. **Task 2: run the recheck and record parity** - `d0752c9` (feat; recheck-25.json plus a 3-line statement-wording change in the script)

**Plan metadata:** not committed (commit_docs: false)

## TDD Gate Compliance

- **RED:** all 23 tests errored on `AttributeError: module 'validate_zones_db' has no attribute 'LEGACY_RELEASE_ID'`. Record: `.planning/phases/14-rebuilt-and-validated-zone-release/red-evidence/14-16-task1-red.txt`.
- **GREEN:** 23 OK.
- **Dependent suites:** test_zone_reference_locations 2 OK; test_zone_release 6 OK.

## Files Created/Modified

- `scripts/validate_zones_db.py`: the recheck, ground-evidence links, archived-file guard and parity runner
- `scripts/test_validate_zones_db.py`: 23 tests on synthetic v1 and v2 releases and stations
- `docs/data/zones/recheck-25.json`: published recheck, SHA-256 292b0537…

## Decisions Made

- I used the plan's proposed 2 km radius unchanged. An exploratory scan out to 10 km, run while reading the inputs, also found no kept station, so the radius does not change the result.
- Zone classes for both releases are compared on the same declared ladder (astr-nine). For the legacy release this is the ladder zone of its legacy ratio; its stored threshold zone is reported beside it.
- The rebuilt release's provenance names its VNL 2025 source from the manifest. The legacy release is identified by its manifest path and SHA-256 only.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing critical] No-install guard on npx**
- **Found during:** Task 2
- **Issue:** if `npx tsc` cannot find a local tsc, it may download a package. The threat register says no installs (T-14-SC).
- **Fix:** the parity commands run `npx --no-install`, and the recorded command text says so.
- **Commit:** 2d5b821

**2. [Rule 2 - Missing critical] Archived-reference guard**
- **Found during:** Task 1
- **Issue:** the release manifest, the legacy manifest and the input provenance all carry archived names or the removed input hash. Copying any of their blocks would leak them.
- **Fix:** the guard fails the run if any of those strings appear in the output. It is tested.
- **Commit:** 2d5b821

**3. [Scope note] Extra ground-evidence link**
- **What:** besides the two required reports, the output links fallback-nearfield-evaluation.json, which the manifest records as fallbackEvaluationSha256.
- **Why:** it is the only file holding the continuous, serialized and client-convention results of the released chain on the audited sample.
- **Archived files:** it is current, and no archived file is linked.

**Total deviations:** 2 auto-fixed (Rule 2), 1 scope note.
**Impact on plan:** none on the results. The outputs and the gate are as specified.

## Issues Encountered

- No reference place has measured ground data within 2 km. This is the plan's explicit empty edge case, so ZREL-02's accuracy evidence for the 25 places is "zero measured places". The only measured accuracy available is the station-level held-out result in the linked files.

## Known Stubs

None.

## Threat Flags

None. T-14-34 is mitigated: there are three kinds, atlas values are never counted, parity is a separate block with its own note, and inputs are hashed. T-14-SC: nothing was installed.

## Constraints honoured

- No production call, upload or deploy, and no package install.
- Not modified: the manifest, the bundle, preregistration.json, the calibration reports and the fallback evaluations.
- No .planning plan file was edited. Plan 14-12 and website/content/zone-scale.mdx were not touched.
- Nothing under data/zones was staged (`git ls-files data/zones` is empty).
- No permission was denied.

## User Setup Required

None.

## Next Phase Readiness

- 14-17 to 14-20 can use recheck-25.json.
- Website copy that cites "22 of 25" (website/content/data/validation-25.json and check-docs.mjs) still describes Phase 2. It should present the recheck's result instead when the website plan runs.

---
*Phase: 14-rebuilt-and-validated-zone-release*
*Completed: 2026-12-10*

## Self-Check: PASSED

- FOUND: scripts/validate_zones_db.py, scripts/test_validate_zones_db.py, docs/data/zones/recheck-25.json
- FOUND on HEAD: 2d5b821, d0752c9 (git rev-list --count a43b96e..HEAD = 2)
- Re-run: test_validate_zones_db 23 OK. `--check` reported rows 25 and identical, exit 0, twice. Verify 2 printed "ok 0". The archived-file grep printed "ok", and recheck-25.json contains no "2024" at all.
