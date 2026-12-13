# The calibrated sky model against the uncalibrated one: a post-hoc before and after

> **POST HOC. This document never replaces a preregistered result.** The preregistered verdict check
> (`docs/verdict_validation.md`) and the offset confirmation (`docs/offset_confirmation.md`) describe the
> **uncalibrated** model at commit `50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6`. Their result files are byte-identical to
> that commit and are not edited. Everything below is a new, labelled measurement made afterwards on the same frozen
> inputs.

On 2026-12-13 the owner decided to apply the two confirmed offsets (SQM `0.3104864043054718` mag/arcsec², chart
`-0.21063229299089667` mag) as a calibration to Globe at Night reports, not a physical explanation. The model keeps the
switch `CALIBRATION_ENABLED` (see `docs/astr_sky_synthesis.md`, section 8). This document measures what the switch
changes. The figures are read from `docs/data/verdict/calibration-before-after.json`, written by
`scripts/calibration_before_after.py`, and the preregistered re-run on the calibrated model is
`docs/data/verdict/verdict-check-after.json`.

## Definitions

- **Frozen hours.** The 3,448 reports that survive the preregistered run-time exclusions (Set A 1,893, Set B 1,555),
  each at the place and the archived hour of the report, as `docs/data/verdict/verdict-inputs.csv` holds them.
- **Before** is the model with `verdict_check.constants({"CALIBRATION_ENABLED": False})`, **after** is the shipped model,
  both through `verdict_check.model_hour`. The model is imported and called, never re-implemented.
- **Zone band.** The report's stored zone: 1 to 3, 4 to 6, 7 to 9.
- **Usable.** The hour is dark, cloud is at most 0.70 and the reported limiting magnitude is at least 3.5. A flip is a
  change of that flag.
- **Limiting magnitude change.** The calibrated reported limiting magnitude minus the uncalibrated one, per hour.
- **State agreement.** The share of non-cloudy (observed, predicted) pairs whose state is equal (exact) or at most one
  step apart (within one) on the five-state ladder Milky Way visible, Starry sky, Planets visible, Few stars, Too much
  light. The observed state is the preregistered one from the chart number.
- **Limiting magnitude error.** The chart number minus the model's limiting magnitude. After the calibration the model's
  value is the reported one, which carries the chart offset.
- **Night measures.** `night_state` and `best_window` with the real chart offset against `CHART_OFFSET_MAG` patched to 0.0,
  with the calibration on in both. A night with no astronomical night is counted and left out. Transitions run from the
  offset-0 state to the real one. A best window moves when its start or end differs, or a window appears or disappears.

## Hour states: how many change

| | n | change state | share |
|---|---:|---:|---:|
| All frozen hours | 3,448 | 573 | 16.6 percent (about 17 percent) |
| Set A | 1,893 | 391 | 20.7 percent |
| Set B | 1,555 | 182 | 11.7 percent |
| Zone band 1 to 3 | 914 | 208 | 22.8 percent |
| Zone band 4 to 6 | 1,360 | 132 | 9.7 percent |
| Zone band 7 to 9 | 1,174 | 233 | 19.8 percent |

| Transition (before to after) | Hours |
|---|---:|
| Planets visible to Few stars | 218 |
| Milky Way visible to Starry sky | 192 |
| Starry sky to Planets visible | 118 |
| Few stars to Too much light | 45 |

The usable flag flips on **130** hours (all 130 lose it, none gains it). The reported limiting magnitude falls by **0.425
mag on average** (range -0.494 to -0.357).

## Agreement with the observed state

| Share of non-cloudy pairs | Before | After |
|---|---:|---:|
| Set A (n 1,893) exact | 0.434 | 0.574 |
| Set A within one | 0.924 | 0.948 |
| Set B (n 792) exact | 0.170 | 0.217 |
| Set B within one | 0.602 | 0.684 |

The cloudy hit rate of Set B is the same before and after (195 of 330 observed cloudy hours; the calibration does not
touch cloud).

## Limiting magnitude error

| | Bias before | Bias after | Within 1.0 mag before | Within 1.0 mag after |
|---|---:|---:|---:|---:|
| Set A (n 1,893) | -0.490 | -0.072 | 0.827 | 0.867 |
| Set B (n 1,555) | -2.028 | -1.594 | 0.235 | 0.292 |

Set B is the stratified set with the archived cloud forecast and its error stays large; the calibration is not a fix
for it, and no claim is made that it is. The Set B bias moves by about 0.43 mag, which is what a uniform shift of
the reported limiting magnitude does.

## Night states: how much the chart offset alone moves a night

The chart offset never reaches an hour's state. It lowers the reported limiting magnitude the usable cutoff reads, usable
hours decide the best window, and the window's mean ratios set the night state. So it can move a night. Two sets
measure how often.

**N1 is the estimate.** The frozen data holds one archived hour per report, so a real observed night cannot be formed.
For each of the 3,448 kept reports a night is constructed at the real place and date: 24 hourly samples from 12 hours
before to 11 hours after the report's whole UTC hour, with the Sun and Moon altitudes from the airless screening model
the acquisition already uses (`scripts/zone_ground/sun_moon.py`), and the Moon's illumination, cloud, aerosol,
elevation, stored zone ratio and flux held at the report hour's values.

**N2 is a probe, not a rate.** A synthetic per-zone stress set: the nine representative zone ratios, natural 1.0 and 1.2,
Moon illumination 1.0 and 0.5, aerosol 0.05 and 0.3 and cloud 0.0 and 0.5 held constant, each a 10-hour dark night with
the Moon down for hours 0 to 3 and up at 30 degrees for hours 4 to 9. It deliberately puts hours near the usable cutoff
so the worst-case reach is visible.

| | N1 (estimate) | N2 (probe) |
|---|---:|---:|
| Nights built | 3,448 | 144 |
| No astronomical night (excluded) | 0 | 0 |
| Nights measured | 3,448 | 144 |
| Night state changes | 2 (0.06 percent) | 0 |
| Best window moves | 149 (4.3 percent) | 30 (20.8 percent) |
| The window that speaks for the night moves | 92 (2.7 percent) | 26 (18.1 percent) |
| Usable-hour count changes | 157 (4.6 percent) | 30 (20.8 percent) |
| Usable hours lost | 628 of 82,752 (0.8 percent) | 188 of 1,440 (13.1 percent) |
| Hours whose state, `r_art`, `b_moon` or `r_eq` differ | 0 | 0 |

No night in N1 lacks an astronomical night, because every kept report is dark at its own hour by the Sun gate. The last
row is asserted, not observed: the script stops with an error if any hour differs between the two settings, so the
chart offset is proved on data never to enter a ratio or a state.

The two N1 nights whose state changes both go from Few stars to Planets visible, and they improve rather than worsen.
Checked by hand on both: the offset pushes the reported limiting magnitude of a poor hour at the end of the window
(3.4 mag, against a cutoff of 3.5) below the cutoff, so the window is cut short of it and its mean is taken over better
hours. That is what the
usable cutoff does, and it is stated here because it points the opposite way to the hour-state changes above, where the
SQM offset makes the sky read worse. In short: on real places and dates the chart offset changes about 1 night in 1,700
by state and about 1 in 23 by best window; in the stress set, which sits on the cutoff, a fifth of the nights lose
part of their window and none changes state.

## Limits

- **Set A is in-sample.** Both offsets were fitted on its gated rows, so the Set A improvement is expected, not evidence.
  Set B was not used in the fit and is the fairer read of the shift, but it is a different population (stratified, with
  cloud) and its absolute error stays large.
- The offsets come from the same observer population and the same release as the frozen reports. This is not an
  independent source.
- The 2025 error is larger than the 2023 to 2024 one (-0.564 against -0.491 mag), so a fixed constant may not follow it.
- Constructed nights hold cloud and aerosol at the report hour's values; a real night changes them. The N1 figures are an
  estimate of the chart offset's reach, not a forecast for any night.
- State agreement is a share of reports, not the accuracy of a single night. The observer chart number is an integer.
- The Sun and Moon altitudes are the airless screening model, not refracted altitudes.
- **The cause column of `docs/data/verdict/verdict-check-after.json` is NOT comparable to the preregistered cause
  column.** The frozen `scripts/verdict_check.py` (unedited) passes the raw zone ratio to `why()` while `r_eq` is the
  calibrated ratio, so its cause is a hybrid of the two. Do not compare it with the preregistered cause column and do
  not use it to stratify against the preregistered slices (`causeNoneOrLight`). The counts happen to be equal here (haze
  6, light 1,568, none 319 on Set A); that is a coincidence of this data, not a guarantee.

## The preregistered re-run on the calibrated model

`scripts/verdict_check.py --run --post-hoc` wrote `docs/data/verdict/verdict-check-after.json` (labelled post-hoc, it
records the preregistered file's commit and hash and changes no gate, threshold, set or mapping). With the calibrated
model the Set A gates read: within 1.0 mag 0.868 (gate 0.80) and bias -0.073 (gate 0.30 in absolute value), both met
on the same 1,887 gated rows the offsets were fitted on, so again this is expected rather than independent evidence.
By zone band (Set A, all rows) the bias moves from -0.435, -0.329 and -0.763 to -0.063, +0.090 and -0.307; band 7 to 9
is still the largest, in line with its 0.301 mag figure in the confirmation. The paired comparison of the full model
against the Phase 13 baseline does not fail, and no switch-off is identified.

## Reproducing

The result file is deterministic: `scripts/.venv/bin/python scripts/calibration_before_after.py --check` re-runs in
memory and requires it byte for byte. `scripts/.venv/bin/python scripts/verdict_check.py --check --post-hoc` does the same
for the preregistered re-run.

The preregistered studies require the uncalibrated model bytes. Their model-hash guard refuses on
the calibrated tree, by design. To reproduce them, make a worktree of
`50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6` outside the repository, link the ignored `data/` directory into it and
run the commands there (`scripts/calibration_research_note.md` has the recipe). At that commit
`scripts/verdict_prereg.py --check --models`, `scripts/verdict_check.py --check`,
`scripts/offset_confirmation_prereg.py --check --inputs`, `scripts/zone_ground/offset_confirmation_inputs.py --check`,
`scripts/offset_confirmation_score.py --check` and `scripts/offset_confirmation_score.py --check-report` all exit 0. On the
calibrated tree the first, second, third and fifth refuse on the model hash; the fourth and the last exit 0 because
they do not read the model.

You can also reproduce the original model bytes in a throwaway copy by copying
`scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt` to `scripts/astr_sky.py` and
`test/fixtures/astr_sky_model.uncalibrated.vectors.json` to `test/fixtures/astr_sky_model.vectors.json`.
All six checks pass with the original history. If a squash merge drops that history, the snapshot still satisfies
`scripts/verdict_prereg.py --check --models`, `scripts/offset_confirmation_prereg.py --check --inputs` and
`scripts/offset_confirmation_score.py --check-report`. The receipt checks in `scripts/verdict_check.py --check`,
`scripts/zone_ground/offset_confirmation_inputs.py --check` and `scripts/offset_confirmation_score.py --check`
require the original preregistration commits. See the [snapshot recipe](../scripts/calibration_research_note.md#what-reproduces-where).

**The preregistered results describe the uncalibrated model at commit `50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6`.**
