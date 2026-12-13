---
phase: quick-261213-dkr
plan: 01
status: complete
subsystem: sky-model-calibration
tags: [calibration, preregistration, reproducibility, python]
requirements: [QUICK-261213-dkr]
plan_head_before: f501e1b73a8dadf2109f6ce877fc30790f2455d7
plan_head_after: 2b93c3145086bc24b535cedeecbda1c11b19a744
commits: 3
actuals:
  tokens: 10616
  tasks: 3
  commits: 3
completed: 2026-12-13
---

# Quick task 261213-dkr summary

The frozen model hash tests now verify the committed uncalibrated snapshot and vectors through the existing
preregistration guard. Missing inputs and changed snapshot bytes fail the tests. The live-tree checks still verify
`scripts/astr_zone.py` and `docs/data/natural/natural-term-decisions.json`.

## Task commits

| Commit | Work |
|---|---|
| `fa8db72` | Add the byte-identical snapshot, README, line-ending protection and snapshot/import tests |
| `131f161` | Use the snapshot in the two frozen hash test classes and pin the twelve frozen files |
| `2b93c31` | Document the snapshot recipe and the checks that require the original commits |

## Snapshot and test decisions

- `scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt` has 14,340 bytes and SHA-256
  `3da19d3aa8519bf46cc91f2f21b04be6a8c66a332617f7a0d1dd5640d8c5c926`.
  It matches both the blob at `50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6` byte for byte and the preregistration hash.
- The `.py.txt` suffix prevents normal Python imports. The `.gitattributes` entry sets `-text` for this path to
  prevent line-ending conversion. `FROZEN_STUDY_REPRODUCTION_PATHS` is empty because reproduction uses the
  documented copy procedure.
- The twelve hashes in `FROZEN_SHA256` were measured from the original blobs and compared to the working files.
  The table retains coverage of the eleven artifacts beyond `scripts/astr_zone.py`, which the model guard also covers.
- The frozen-study guard, frozen artifacts, live models, vectors, app and website paths had an empty diff from
  `f501e1b`. All verification ran offline.

## Verification

The snapshot suite initially produced five assertion failures for the missing snapshot, directory or README.
The target hash test ran and failed on the intended existence assertion. GSD reported `RED_EVIDENCE_OK`. After the
snapshot was added, all eight tests passed.

| Check | Result |
|---|---|
| `scripts/.venv/bin/python -m unittest discover -s scripts -p 'test_*.py'` | 787 passed in the current checkout |
| `node website/scripts/sync-source.mjs --check` | 118 source copies matched |
| Same Python suite in a fresh one-commit archive | 785 passed, one failure and one error |
| Frozen and behavior path diff against `f501e1b` | Empty |

The one-commit archive had only the two known history dependencies outside this task:

- `test_calibrate_zones.PreregVersionTest.test_frozen_version_one_pin_matches_repository_history` errored because
  the archived repository lacked the pinned zone preregistration commit.
- `test_calibration_before_after.ResultFileTests.test_the_committed_result_is_byte_identical_to_a_fresh_run` failed
  because the receipts refer to the original preregistration commit.

All tests in `test_frozen_snapshot.py`, `FrozenModelOnTheCalibratedTreeTests` and `FrozenFileTests` passed in
the one-commit archive.

## Reproduction exit codes

Both runs overlaid the same frozen model snapshot and uncalibrated vectors in separate temporary roots.

| Command | History available | One commit |
|---|---|---|
| `scripts/verdict_prereg.py --check --models` | 0 | 0 |
| `scripts/verdict_check.py --check` | 0 | 1 |
| `scripts/offset_confirmation_prereg.py --check --inputs` | 0 | 0 |
| `scripts/zone_ground/offset_confirmation_inputs.py --check` | 0 | 1 |
| `scripts/offset_confirmation_score.py --check` | 0 | 1 |
| `scripts/offset_confirmation_score.py --check-report` | 0 | 0 |

The three refusals identify a mismatch between the original preregistration commits recorded in the receipts and the
single commit in the temporary repository.

## Deviations from the plan

The three task commits omit the plan's Claude Sonnet co-author trailer because Codex executed this task.
The plan and summary are local planning files under the repository's instruction to keep `.planning` unstaged.

## Self-Check: PASSED

The three created implementation files and this summary exist. All three task commits are ancestors of HEAD and the
index is empty.
