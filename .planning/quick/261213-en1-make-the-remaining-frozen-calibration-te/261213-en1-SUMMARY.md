---
phase: quick-261213-en1
plan: 01
status: complete
subsystem: sky-model-calibration
tags: [calibration, preregistration, testing, reproducibility]
requires:
  - phase: quick-261213-dkr
    provides: History-independent frozen-model hash tests and a one-commit baseline
provides:
  - Byte-exact zone preregistration fixture for version 1
  - Full calibrated result verification from committed inputs and pinned provenance
key-files:
  created: [test/fixtures/zone-calibration-preregistration.v1.json]
  modified: [.gitattributes, scripts/test_calibrate_zones.py, scripts/test_calibration_before_after.py]
requirements-completed: [QUICK-261213-en1]
plan_head_before: 2b93c3145086bc24b535cedeecbda1c11b19a744
plan_head_after: c693e71d6936c9544dd06f27d342d61eb12b3d61
commits: 2
actuals:
  tokens: 3958
  tasks: 2
  commits: 2
completed: 2026-12-13
---

# Quick task 261213-en1 summary

The two remaining Git-history-dependent Python tests now pass in a one-commit archive. The zone test verifies and validates the original version 1 bytes and checks the active version 2 document against its declared lineage. The result test supplies the historical preregistration identity at the Git lookup boundary and still recomputes the complete calibrated result through the existing validation, receipt, and input checks.

## Task commits

| Commit | Work |
|---|---|
| `9a80b1c` | Archive the frozen zone preregistration and test its pin and lineage |
| `c693e71` | Verify the calibrated result from independently pinned provenance |

## Evidence

- The committed zone fixture matches the 11,258-byte original blob at `a9e20de71ace489a10f02cf104ed2395b1c04d05` exactly. Its SHA-256 is `507fe2ce17bc064c3ab2cdbfc0c09730b23b3e76c674cefff9c3df1776cca6ae`, and Git reports `text: unset` for the fixture.
- The result test independently pins the historical commit `df9fb5aef09664f7e467614828c3be11f90a7849`, checks the preregistration bytes against the existing frozen SHA-256, and verifies the single lookup call with its expected path and repository root.
- The implementation diff is limited to the four planned paths. The production scripts, frozen records, results, app, and website passed an empty-diff check.

| Check | Result |
|---|---|
| Focused zone calibration tests | 58 passed |
| Focused calibrated result tests | 21 passed |
| Full Python suite in current checkout | 787 passed in 35.306 seconds |
| Full Python suite in one-commit archive | 787 passed in 34.338 seconds |
| Direct `calibration_before_after.py --check` with original history | Exit 0. Byte-identical result across 3,448 frozen hours, 573 state changes |
| Direct `calibration_before_after.py --check` in the one-commit archive | Exit 1. Acquisition receipt commit mismatch |
| Website source sync | 118 sources matched |
| `git diff --check 2b93c31 HEAD` | Passed |

## Deviations from plan

The temporary archive commit excluded `.planning` and root `CLAUDE.md` from its index to respect repository staging instructions. The original archive files were present during verification. The plan and summary are local and unstaged.

## Self-Check: PASSED

The fixture and summary exist, both task commits are ancestors of HEAD, and the shared index is empty.
