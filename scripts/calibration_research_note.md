# Research scripts and the sky model calibration

Written with quick task 261213-2ex (owner decision, 2026-12-13). This note lives beside the scripts and not inside the
hash-pinned ones, because `scripts/verdict_bias_diagnostic.py` is pinned by
`docs/data/verdict/offset-confirmation-prereg.json` (`inputs.ruleSource`) and must never be edited.

## The rule

`scripts/astr_sky.py` now applies two offsets, the SQM offset and the chart offset, behind one switch,
`CALIBRATION_ENABLED` (shipped `True`). It is a calibration to Globe at Night reports, not a physical explanation. See
`docs/data/verdict/calibration-decisions.json` and `docs/offset_confirmation.md`.

Any research or verdict script that calls `scripts/astr_sky.py` and wants the UNCALIBRATED model must do exactly one of:

1. Run it through the existing context manager, which sets the constant for the run and restores it afterwards:

   ```python
   with verdict_check.constants({"CALIBRATION_ENABLED": False}):
       ...  # model_hour, hour_quality, sqm_effective and why now behave exactly as before the calibration
   ```

2. Work at the uncalibrated commit, `50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6` (the commit that
   `uncalibratedModelCommit` in `docs/data/verdict/calibration-decisions.json` names), for example in a temporary
   `git worktree`. The preregistered results describe that model.

With the switch off every offset behaves as 0 and the brightness factor as 1, no code path adds a zero, and the result
is bit-identical to the pre-change model. A script that calls the model with the switch on gets the calibrated numbers
(the SQM offset is subtracted once on the raw ratios; the reported limiting magnitude carries the chart offset).

## Why the pinned diagnostic needs this

`scripts/verdict_bias_diagnostic.py` reaches the model in two places:

- `fit_offsets` calls `verdict_check.model_hour`. With the switch on, the model's reported limiting magnitude already
  carries the chart offset, so `decompose` cannot reconstruct the error and `fit_offsets` raises `ValueError`.
- `build_holdout` calls `astr_sky.sqm_effective(resolved.r, natural=astr_sky.natural_term(flux))` directly. With the
  switch on the predicted SQM is lower by exactly `SQM_OFFSET_MAG` (0.3104864043054718), so the holdout would be scored
  against an already offset prediction and the offsets would be fitted a second time on top of themselves.

The diagnostic has no model-hash guard of its own. The scorers that import it (`offset_confirmation_prereg.py`,
`offset_confirmation_score.py`, `zone_ground/offset_confirmation_inputs.py`) refuse first, on the model hash they check,
so on the calibrated tree they stop before reaching it. That refusal is by design.

`scripts/test_calibration_guards.py` runs both predicted-SQM paths with the switch on and off and fails if the switch-on
output equals the uncalibrated output, and fails if the diagnostic differs from its preregistered hash. It does not edit
the diagnostic.

## What reproduces where

| Study | At the uncalibrated commit | On the calibrated tree |
|---|---|---|
| `scripts/verdict_prereg.py --check --models` | exit 0 | refuses (model file hash) |
| `scripts/verdict_check.py --check` | exit 0 | refuses (model file hash) |
| `scripts/offset_confirmation_prereg.py --check --inputs` | exit 0 | refuses (model file hash) |
| `scripts/offset_confirmation_score.py --check` | exit 0 | refuses (model file hash) |
| `scripts/zone_ground/offset_confirmation_inputs.py --check` | exit 0 | exit 0 |
| `scripts/offset_confirmation_score.py --check-report` | exit 0 | exit 0 |

The refusals pin the BYTES of `scripts/astr_sky.py` and `test/fixtures/astr_sky_model.vectors.json`, which a switch
cannot satisfy. To reproduce the preregistered studies, make a worktree of the uncalibrated commit (outside the
repository, removed afterwards), link the ignored `data/` directory into it, and run the commands there:

```bash
TMP=$(mktemp -d); WT=$TMP/base
trap 'rm -f "$WT/data"; git worktree remove --force "$WT"; git worktree prune; rm -rf "$TMP"' EXIT
git worktree add --detach "$WT" 50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6
ln -s "$PWD/data" "$WT/data"        # the acquired raw inputs are ignored by git and read only
cd "$WT" && "$OLDPWD/scripts/.venv/bin/python" scripts/verdict_check.py --check
```

The calibrated numbers on the same frozen inputs are published as new, labelled post-hoc files
(`docs/data/verdict/calibration-before-after.json`, `docs/data/verdict/verdict-check-after.json`,
`docs/calibration_before_after.md`); they never replace a preregistered result.
