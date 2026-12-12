# Follow-up diagnosis of Astr’s limiting-magnitude bias

The published clear-sky verdict check missed its absolute-bias target. On the 1,887 gated reports, the observed chart number minus Astr’s prediction averaged **−0.491 magnitude** against an allowed absolute bias of **0.30**. This follow-up used the frozen inputs to trace the error and tried two candidate offsets on a separate sample. The offsets improved agreement, but the combined candidate still missed the target. [Published verdict check](verdict_validation.md)

## What contributed to the error

For each gated report, the follow-up separated the signed error into three terms. A negative value means Astr predicted that fainter stars would be visible.

| Contribution | How it was calculated | Mean, magnitudes |
| --- | --- | ---: |
| Brightness prediction | Limiting magnitude inferred from the meter minus limiting magnitude inferred from Astr’s predicted brightness | −0.330 |
| Meter-to-chart difference | Observer’s chart number minus limiting magnitude inferred from the meter | −0.211 |
| Aerosol extinction already in Astr | Magnitude deducted from Astr’s predicted limit by the existing extinction term | +0.049 |
| Total | Observer’s chart number minus Astr’s prediction | **−0.491** |

Astr’s predicted meter reading was 0.434 mag/arcsec² higher on average, corresponding to a darker sky than the meters measured. The first two rows are an arithmetic split of the error. They do not identify a physical cause or assign the second term entirely to Astr’s conversion. Globe at Night observers select an integer constellation chart, and Unihedron describes the meter-to-limiting-magnitude conversion as approximate. Cloud cover affects the verdict’s sky state and usable window. It does not enter the limiting magnitude in this model. [Globe at Night charts](https://globeatnight.org/magnitude-charts/), [Unihedron SQM-LL manual](https://unihedron.com/projects/darksky/cd/SQM-LL/SQM-LL_Users_manual.pdf#page=13), [Sky model](../scripts/astr_sky.py).

## What happened on separate reports

The candidate offsets were derived only from the original 1,887 gated reports. The brightness candidate reduced predicted SQM by its median residual of 0.3105 mag/arcsec². The conversion candidate reduced the predicted chart value by the mean meter-to-chart offset of 0.2106 mag.

The separate sample used July–December 2025 Globe at Night reports with a meter reading, chart number and reported clear sky. It applied the original Set A darkness and Moon cutoffs and excluded any report or H3 resolution-8 cell present in either published verdict sample. Of 5,660 dated rows, 4,634 lacked the required clear-sky meter-and-chart combination, 21 had invalid positions, 213 missed the Sun or Moon cuts, four duplicated another report and 393 had a previously used reading ID or cell. The 395 remaining reports covered 249 cells and seven regions. An H3 cell is a location proxy and adjacent cells may still share conditions.

| Check | Reports | Mean signed bias before | Mean signed bias with the tested offset |
| --- | ---: | ---: | ---: |
| Predicted sky brightness versus meter, mag/arcsec² | 395 | +0.586 | +0.276 |
| Predicted chart value using measured brightness, mag | 395 | −0.269 | −0.058 |
| Predicted limiting magnitude with matched cached aerosol, mag | 35 | −0.883 | **−0.473** |

Only 35 reports had a matching cached aerosol estimate for the same UTC hour and CAMS grid cell. They came from 30 H3 cells in three regions. None of the three zone bands reaches the original study’s minimum of 20 cells and three regions per band in that subset. Even so, the combined candidate’s absolute bias exceeds 0.30 on the available matched reports. Its error in zone bands 7–9 was −0.783 mag on 15 reports. These exploratory results cannot support a production correction.

The existing verdict, fixed zone release and preregistered evidence were left intact. A stronger test needs enough independent, clear, Moon-down observations with both meter and chart values and matched aerosol coverage. Evaluate brightness against the meter before fitting the chart conversion and freeze a fresh test set before evaluating any new candidate. Keep the 0.30 magnitude target for that comparison.

NASA’s AERONET offers a quality-assured nighttime aerosol product derived from lunar photometry. That source needs a visible Moon, so it cannot supply simultaneous measurements for the Moon-down test. A future direct-observation design would need a different instrument for that sample or a separately qualified aerosol estimate. No observation matching was performed against AERONET. [NASA AERONET nighttime data release](https://aeronet.gsfc.nasa.gov/?nav=Photometer)

## Reproduce

Run with the local Phase 14 data and Phase 14.1 caches already in place. The diagnostic verifies the frozen input hashes and reads only cached data. It does not overwrite the published results.

```sh
scripts/.venv/bin/python scripts/verdict_bias_diagnostic.py
scripts/.venv/bin/python scripts/verdict_check.py --check
```
