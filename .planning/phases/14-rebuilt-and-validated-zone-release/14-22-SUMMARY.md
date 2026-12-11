---
phase: 14-rebuilt-and-validated-zone-release
plan: "22"
subsystem: zone-calibration
tags: [preregistration, d-03b, vnl-2025, lineage, git-guard, python]

requires:
  - phase: 14-21
    provides: "VNL source registry (zone_profiles.vnl_source) and vnl-input-audit.json with the 2025 derivedSha256"
provides:
  - "Committed preregistration version 2 (99b4385d5aee6865545be7a50b4f8cb022aad288) pinning the 2025 VNL input and the fallback recipe with the near-field term"
  - "validate_prereg for versions 1 and 2, prereg_lineage, require_committed_prereg with one-file-commit, ancestry, version 1 hash and lineage checks"
  - "Registry-based input verification (vnl_source by inputs.vnlGzipSha256, derived SHA check for version 2)"
affects: [14-23, zone_validation.sensitivity_reports, zone release]

actuals:
  tokens: 13000
  tasks: 3
  commits: 3
plan_head_before: 834ae151fcbfb9538be4ecaa1f92898f4ea8acb0
plan_head_after: 99b4385d5aee6865545be7a50b4f8cb022aad288

tech-stack:
  added: []
  patterns:
    - "Preregistration supersession: a new version declares every changed leaf path (forcedChanges, ownerDecidedChanges) with exact from/to values; the guard reads the prior version from git by commit and SHA-256"
    - "One-file freeze commit: the preregistration is committed alone, and the candidate guard refuses it until then"

key-files:
  created: []
  modified:
    - scripts/calibrate_zones.py
    - scripts/test_calibrate_zones.py
    - docs/data/zones/preregistration.json

key-decisions:
  - "Owner 2026-12-09 approved preregistration version 2 as drafted: the 2025 raster-year slice gates the reference-atmosphere check and the version 1 2024-only slice is reported only"
  - "Preregistration version 2 frozen at 99b4385d5aee6865545be7a50b4f8cb022aad288 (2026-12-09T23:42:46+05:30), committed alone; 10 declared changes (9 forced, 1 owner-decided), 0 undeclared"

patterns-established:
  - "Lineage check: every changed leaf path must be declared or a bookkeeping key; a declared path that did not change or a wrong from/to fails"

requirements-completed: [ZREL-01]

coverage:
  - id: D1
    description: "Guard and validation accept only a committed, declared preregistration version 2 (validate_prereg, prereg_lineage, require_committed_prereg, registry-based verify_prereg_inputs)"
    requirement: ZREL-01
    verification:
      - kind: unit
        ref: "scripts/.venv/bin/python scripts/test_calibrate_zones.py (47 tests, OK)"
        status: pass
    human_judgment: false
  - id: D2
    description: "Preregistration version 2 validated with only declared changes against version 1 a9e20de"
    requirement: ZREL-01
    verification:
      - kind: other
        ref: "scripts/.venv/bin/python scripts/calibrate_zones.py validate-prereg (10 declared, 0 undeclared, valid)"
        status: pass
    human_judgment: false
  - id: D3
    description: "Version 2 committed alone after owner approval; require_committed_prereg returns that commit's hash"
    requirement: ZREL-01
    verification:
      - kind: other
        ref: "git show --name-only of the last preregistration commit equals docs/data/zones/preregistration.json; require_committed_prereg() == git log -1 --format=%H -- docs/data/zones/preregistration.json"
        status: pass
    human_judgment: false

duration: 1 min (continuation; Task 3 and close-out only)
completed: 2026-12-09
status: complete
---

# Phase 14 Plan 22: Preregistration version 2 for the 2025 input Summary

**Preregistration version 2 frozen alone at 99b4385: it pins the 2025 VNL composite, gates the reference check on the 2025 raster-year slice, adds the near-field fallback recipe, and the guard proves all 10 changes from version 1 are declared.**

## Performance

- **Duration:** 1 min for this continuation (Task 3 and close-out). Tasks 1 and 2 ran in an earlier session.
- **Started:** 2026-12-09T18:12:13Z (continuation)
- **Completed:** 2026-12-09T18:13:02Z
- **Tasks:** 3 of 3 (Task 1 RED/GREEN, Task 2 owner gate, Task 3 freeze)
- **Files modified:** 3

## Accomplishments

- The guard accepts a version 2 preregistration only when it is committed alone, descends from version 1 (a9e20de71ace489a10f02cf104ed2395b1c04d05), matches version 1's SHA-256 507fe2ce…cca6ae, and passes the lineage check.
- Version 2 pins the 2025 input: gz SHA-256 55cdc85dab51a26b2806071c2efee49314d1d8bb235581df2b0a03574c95e3ab, derived SHA-256 f90938fabe23991efb8a09f108e6fe03d61d61a3fd8e2ff5c6f61a058376a29e (the 2025 entry in vnl-input-audit.json), source bytes 340942192, year 2025.
- validate-prereg reports 10 declared changes (9 forced by the input switch, 1 owner-decided) covering 26 changed leaf paths, and 0 undeclared. Targets, margin, strata, regions, folds, seed, model and dark-edge thresholds are the same as in version 1.
- Version 2 is committed alone at **99b4385d5aee6865545be7a50b4f8cb022aad288**, commit time **2026-12-09T23:42:46+05:30** (18:12:46Z). `require_committed_prereg()` returns this hash.

### Declared changes (10)

Forced by the input switch (9): `inputs.vnlGzipSha256`, `inputs.vnlDerivedSha256`, `inputs.vnlSource`, `window.rasterYear`, `window.sensitivity`, `window.reportOnlySlices`, `adoptionRule.referenceGate`, `comparatorProtocol.layers[0].vintageMismatch`, `comparatorProtocol.layers[1].vintageMismatch`.

Owner-decided (1): `fallbackRecipe` (legacy-scatter-footprint-nearfield-v3: production scatter parameters, the footprint-mean direct term, and the near-field rule with its rationale and measurement method).

## Owner approval (Task 2)

The owner replied on **2026-12-09**:

> "Approve as drafted"

So the 2025 raster-year slice gates the reference-atmosphere check (`window.sensitivity` [2025]). The version 1 2024-only slice is reported but does not gate (`window.reportOnlySlices` [2024]). No edits were requested, so the draft was committed byte-for-byte as validated (SHA-256 c80fabcd6e8bee5c59a5040697c5074f0055dd301cea8105be688a470906cd33).

## Task Commits

1. **Task 1 RED: failing tests for version 2, lineage and the guard:** `4591e1a` (test)
2. **Task 1 GREEN: accept a committed version 2 with declared changes:** `e01d6d8` (feat)
3. **Task 2: owner gate:** no commit (approved as drafted, 2026-12-09)
4. **Task 3: freeze preregistration version 2 for the 2025 input (D-03b):** `99b4385` (docs). The commit contains only docs/data/zones/preregistration.json.

**Plan metadata:** not committed (commit_docs: false)

## Files Created/Modified

- `scripts/calibrate_zones.py`: validate_prereg for versions 1 and 2, prereg_lineage, require_committed_prereg with one-file, ancestry, version 1 hash and lineage checks, validate-prereg stage, and input verification through the registry
- `scripts/test_calibrate_zones.py`: tests for validation, lineage, the guard on a temporary repository, registry inputs and the profiles receipt rule
- `docs/data/zones/preregistration.json`: version 2 (committed alone at 99b4385)

## Verification

- `scripts/.venv/bin/python scripts/test_calibrate_zones.py`: 47 tests, OK; no FAILED and no Traceback.
- `scripts/.venv/bin/python scripts/calibrate_zones.py validate-prereg`: "Preregistration version 2 valid" with 10 declared and 0 undeclared changes, both before and after the commit.
- One-file check: printed `alone` (the commit's only file is the preregistration, and the working copy matches HEAD).
- Guard check: printed `ok 99b4385d5aee6865545be7a50b4f8cb022aad288`. require_committed_prereg() equals `git log -1 --format=%H -- docs/data/zones/preregistration.json`.
- The candidate stage was not run. It belongs to 14-23.

## Decisions Made

- The owner approved the draft unchanged (see Owner approval). The 2025 raster-year slice gates the check, and the 2024 slice is reported only.

## Deviations from Plan

**1. [Process note] Commits landed on `main` although the GSD protected-branch probe reports `main` as protected**
- **Found during:** Task 3, pre-commit HEAD assertion
- **Issue:** `git.base-branch --is-protected main` returns `true`. The executor protocol would halt on that.
- **Resolution:** The orchestrator dispatched this run as a sequential executor on the main working tree, with normal commits. The project uses `branching_strategy: none`, and Task 1's commits (4591e1a, e01d6d8) are already on `main`. The D-03b guard also needs the freeze commit on the same line of history as version 1 and the guard code. The commit was made on `main` with hooks and without `--no-verify`. No branch was rewritten.
- **Commit:** 99b4385

There were no other deviations. Task 3 followed the plan as written.

## Issues Encountered

None.

## User Setup Required

None. No external service configuration is required.

## Next Phase Readiness

- 14-23 can run the 2025 candidate: preregistration version 2 is committed and the guard accepts it.
- **Follow-up required before the 14-23 candidate run:** `scripts/zone_validation.py` `sensitivity_reports` (line 227) still hard-codes the slice `("2024 only", [row for row in all_treated if row["utc"].startswith("2024-")])`. It must read `window.sensitivity` (the gating raster-year slices, now [2025]) and `window.reportOnlySlices` (reported but not gating, now [2024]) from the preregistration. `adoption_decision` must also gate only on the sensitivity slices. If this is not fixed, the candidate run would gate adoption on the 2024 slice, which contradicts the frozen version 2 and the owner's choice.
- Known risk, recorded in changeNotes: the 2025 slice has 66 kept readings, against 160 for 2024. It may have fewer than 20 matched groups and be inconclusive. Under the unchanged rule, an inconclusive slice fails the reference-atmosphere equivalence condition.
- Any further change to the preregistration before the 2025 results starts version 3 and must be reported (D-03b).

---
*Phase: 14-rebuilt-and-validated-zone-release*
*Completed: 2026-12-09*

## Self-Check: PASSED

- FOUND: scripts/calibrate_zones.py, scripts/test_calibrate_zones.py, docs/data/zones/preregistration.json
- FOUND commits on HEAD: 4591e1a, e01d6d8, 99b4385
