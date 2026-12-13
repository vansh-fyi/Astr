# Confirmatory test of the two frozen verdict offsets

Astr's clear-sky verdict missed its absolute-bias target on the frozen reports, and the [follow-up diagnosis](verdict_bias_diagnostic.md) tried two constant offsets on a separate sample. That test was exploratory. This one fixed the design, the two constants and the 0.30 mag gate before the missing aerosol data was fetched, scored the 395 held-out reports once, and publishes the result as measured.

## Result

Gate result: pass. The absolute mean signed error is 0.201 mag over 395 scored reports (249 H3 cells, 7 regions) against the 0.30 mag gate; the mean signed error is -0.201 mag with a 95% cell-bootstrap interval of -0.280 to -0.124 mag.

The preregistered gate is passed on the 395 held-out reports taken together: the absolute mean is 0.201 mag, below the 0.30 mag limit. The mean is still negative, so with both offsets applied Astr's predicted limiting magnitude remains above the observers' charts by about a fifth of a magnitude on average. The gate is a statement about the overall set only, and it does not hold in every slice. Zone band 7-9 is validated (113 reports, 73 H3 cells, 6 regions) and its absolute mean is 0.301 mag, which is above 0.30; its 95% interval runs from -0.494 to -0.126. Zone band 1-3 has an absolute mean of 0.251 mag and an interval reaching -0.417. Five of the seven regions are not validated because each holds fewer than 20 H3 cells. This result does not support a production correction, and none is made or proposed.

## What was tested and why

Two constants were fitted on the frozen Set A reports only, never on the held-out reports:

- an SQM offset of 0.3104864043054718 mag per square arcsecond, the median of the model's SQM minus the measured SQM, subtracted from the predicted SQM before it is converted to a limiting magnitude;
- a chart offset of -0.21063229299089667 mag, the mean of the observer's chart value minus the limiting magnitude inferred from the measured SQM.

Both were fitted on the 1,887 gated frozen reports whose limiting cause is none or light. Each held-out report was then scored as `chart - nelm_from_sqm(predicted_sqm - sqm_offset) + aerosol_loss_mag(aod) - chart_offset`, in magnitudes, positive when the observer's chart is above the model's prediction. The gate is that the absolute value of the mean of this error over all scored reports is no greater than 0.30 mag. The 0.30 figure is unchanged from the original verdict check.

The held-out reports are the 395 July to December 2025 Globe at Night reports left after the diagnostic's selection: clear sky, an SQM between 14 and 23 and a chart value, a valid position, Sun at or below -18.5 degrees and Moon at or below -1 degree, no exact duplicate, and no reading or H3 resolution-8 cell already in the frozen reports. They cover 249 cells and 7 regions. The earlier exploration had CAMS aerosol for only 35 of them. This test fetched the aerosol for the rest, so all 395 reports were scored. Nothing was excluded and no aerosol value was filled in.

An H3 cell is a location proxy, and adjacent cells may still share conditions. A slice is labelled not validated when it has fewer than 20 H3 cells or, for a zone band or the overall set, fewer than 3 regions. A single-region slice is judged on its 20 cells alone, because one region is always fewer than three. A not-validated slice is shown with its counts and is not scored as a pass or a fail.

## Tables

### Overall and zone bands

| Slice | Reports | H3 cells | Regions | Mean signed error (mag) | 95% interval (mag) | RMSE (mag) | Within 1.0 mag | Status |
| --- | ---: | ---: | ---: | ---: | --- | ---: | ---: | --- |
| Overall | 395 | 249 | 7 | -0.201 | -0.280 to -0.124 | 0.754 | 90.9% | gate: pass |
| Zone band 1-3 | 105 | 86 | 5 | -0.251 | -0.417 to -0.115 | 0.827 | 91.4% | validated; absolute mean within 0.30 |
| Zone band 4-6 | 177 | 90 | 4 | -0.107 | -0.194 to -0.011 | 0.549 | 96.6% | validated; absolute mean within 0.30 |
| Zone band 7-9 | 113 | 73 | 6 | -0.301 | -0.494 to -0.126 | 0.938 | 81.4% | validated; absolute mean above 0.30 |

### Regions

| Region | Reports | H3 cells | Regions | Mean signed error (mag) | 95% interval (mag) | RMSE (mag) | Within 1.0 mag | Status |
| --- | ---: | ---: | ---: | ---: | --- | ---: | ---: | --- |
| africa-and-middle-east | 3 | 3 | 1 | +1.157 | -0.623 to +2.486 | 1.746 | 33.3% | not validated (3 cells, fewer than 20) |
| east-asia | 6 | 6 | 1 | +0.039 | -0.451 to +0.553 | 0.637 | 83.3% | not validated (6 cells, fewer than 20) |
| europe | 33 | 25 | 1 | +0.001 | -0.109 to +0.125 | 0.313 | 100.0% | validated |
| latin-america | 7 | 6 | 1 | -0.739 | -2.229 to +0.033 | 1.665 | 85.7% | not validated (6 cells, fewer than 20) |
| north-america | 327 | 192 | 1 | -0.222 | -0.309 to -0.139 | 0.755 | 90.8% | validated |
| oceania | 18 | 16 | 1 | -0.302 | -0.496 to -0.156 | 0.470 | 88.9% | not validated (16 cells, fewer than 20) |
| south-and-southeast-asia | 1 | 1 | 1 | +0.106 | +0.106 to +0.106 | 0.106 | 100.0% | not validated (1 cells, fewer than 20) |

### Descriptive extras (not gates)

| Slice | Reports | H3 cells | Regions | Mean signed error (mag) | 95% interval (mag) | RMSE (mag) | Within 1.0 mag | Status |
| --- | ---: | ---: | ---: | ---: | --- | ---: | ---: | --- |
| Same reports, neither offset applied | 395 | 249 | 7 | -0.617 | -0.697 to -0.540 | 0.954 | 80.3% | descriptive only |
| Matched reports excluding those whose aerosol had been viewed | 360 | 222 | 6 | -0.175 | -0.256 to -0.094 | 0.736 | 91.4% | descriptive only |

The mean signed error is the observer's chart minus Astr's prediction, so a negative number means Astr predicted fainter stars than the observers charted. The 95% interval resamples H3 cells with replacement (10,000 replicates, fixed seed) and does not change the gate verdict. The two descriptive extras were declared in advance and are not gates. Without either offset the same reports average -0.617 mag. Without the 35 reports whose aerosol had already been viewed, the mean is -0.175 mag over 360 reports.

### Exclusions

Stage 1, the fixed holdout selection from GaN2025.csv:

| Reason | Code | Reports |
| --- | --- | ---: |
| Exact duplicate of an earlier report | duplicate | 4 |
| Kept: the holdout | kept | 395 |
| Not clear sky, no SQM between 14 and 23, or no chart value | notClearWithMeterAndChart | 4634 |
| Invalid position or 0,0 | position | 21 |
| Reports dated 2025-07-01 or later | secondHalfRows | 5660 |
| Reading or H3 cell already in the frozen reports | seenReadingOrCell | 393 |
| Sun above -18.5 or Moon above -1 degrees | sunOrMoon | 213 |

Stage 2, the CAMS aerosol hour for each kept report:

| Outcome | Code | Reports |
| --- | --- | ---: |
| Matched from the earlier acquisition cache | cache | 35 |
| Matched from this run's requests | fetched | 360 |
| Response arrived, no value for the hour | aod-missing | 0 |
| No response for the report's grid-day key | request-failed | 0 |

The acquisition used 83 HTTP requests (cap 400) and 235 location units (cap 600), all against air-quality-api.open-meteo.com.

## Partial prior exposure

This is a confirmatory test with partial prior exposure, weaker than an untouched set. While the offsets were being explored, the SQM and chart parts on all 395 reports were viewed (predicted SQM bias +0.586 before and +0.276 with the offset; chart given meter -0.269 before and -0.058 with the offset). The end-to-end result on the 35 aerosol-matched reports was viewed (-0.883 before and -0.473 with both offsets), and so were the counts of reports, cells and regions per zone band. Nothing else about these reports was viewed. The offsets were fitted on frozen Set A only.

## Limits

- Partial prior exposure, as above. The end-to-end error on the other 360 reports had not been viewed.
- The matched number is the full 395 reports, but it is small in some slices. Five regions are not validated: africa-and-middle-east (3 cells), east-asia (6 cells), latin-america (6 cells), oceania (16 cells) and south-and-southeast-asia (1 cell). Only europe (25 cells) and north-america (192 cells) are validated regions, and north-america holds 327 of the 395 reports, so the overall result is mostly a North American result.
- The held-out reports come from the same observer population and the same release as the frozen reports. They are separate readings and cells, not an independent source.
- No claim is made about future reports or about every city.
- The offsets are a calibration to these reports, not a physical explanation of where the error comes from.
- There is drift in the error. The 2025 error is larger than the 2023 to 2024 error: the diagnostic measured -0.564 against -0.491 overall, and an SQM bias of +0.586 against +0.434. A constant fitted on older reports may not follow it.
- The aerosol is an archive of forecasts, not a reanalysis.
- The chart value is an integer chosen by an observer.

## What was not changed

The two constants, the 0.30 gate, the filters, the row set and the caps were not changed after any data was fetched or scored, and nothing was re-scored with different values. No model, constant, test vector, app, website or Worker file was changed. The aerosol acquisition made 83 HTTP requests and used 235 location units against air-quality-api.open-meteo.com, within the preregistered caps of 400 and 600, and needed no retry. No production correction follows from this result and none is proposed.

## Commits and reproduction

| Step | Commit |
| --- | --- |
| Preregistration, committed alone before any fetch | `c9008504fbc001ba3e1cdeef516eec507c1a4139` |
| Acquisition script and tests | `159ae8b5f7605ea4f9577503820d7dd9b0b490a9` |
| Aerosol receipt | `9ec20506986415e55610d05cebd0ea6744a5121a` |
| Scoring script and tests | `165119132eca23f440356d33ce22ff744133776f` |
| Results | `0706e20543697c868db7b38ae9b513df6cc4a365` |

With the local Globe at Night file, the zone release and the aerosol cache in place, each of these exits 0 and reproduces the published files without any network call:

```sh
scripts/.venv/bin/python scripts/offset_confirmation_prereg.py --check --inputs
scripts/.venv/bin/python scripts/zone_ground/offset_confirmation_inputs.py --check
scripts/.venv/bin/python scripts/offset_confirmation_score.py --check
scripts/.venv/bin/python scripts/offset_confirmation_score.py --check-report
```

The design is [offset-confirmation-prereg.json](data/verdict/offset-confirmation-prereg.json), the receipt is [offset-confirmation-aerosol.json](data/verdict/offset-confirmation-aerosol.json) and the result is [offset-confirmation-results.json](data/verdict/offset-confirmation-results.json).

## Later decision: the offsets were applied as a calibration (2026-12-13)

The sentences above stand as written: "This result does not support a production correction, and none is made or proposed" and "No production correction follows from this result and none is proposed" describe what this test alone could support. On 2026-12-13 the owner decided to apply the two constants to the sky model as a calibration, with the evidence and the limits above, behind one switch (`CALIBRATION_ENABLED`, see [the sky synthesis](astr_sky_synthesis.md#calibration)). **It is a calibration to Globe at Night reports, not a physical explanation.** About 17 percent of observer report hours change state, and a zone 3 place and a zone 5 place change state at their representative ratios.

The results in this document describe the uncalibrated model at commit `50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6`, the commit before the change. The four reproduction commands above exit 0 at that commit. They do not run on the calibrated tree, where their model-hash guard refuses by design. The calibrated before/after on the same frozen reports is published as a separate post-hoc result, `docs/calibration_before_after.md`, and replaces none of the frozen files. Of the 3,448 frozen report hours, 573 change state and the usable flag flips on 130; the reported limiting magnitude falls by 0.425 mag on average. The chart offset alone changes the state of 2 of 3,448 constructed report nights and moves the best window on 149 (4.3 percent).
