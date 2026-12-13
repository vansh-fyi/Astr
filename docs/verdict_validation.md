# Verdict validation report: the end-to-end check of the sky model against Globe at Night

Status: **one preregistered gate FAILED**. The Set A absolute-bias gate failed at 0.491 mag against a limit of 0.30 mag; it is published as a measured limit and nothing was changed to improve it. The share-within-1.0-mag gate and both paired comparisons passed. No natural term was switched off (`adoption.switchOff` is empty: 0 entries), so there is no post-hoc re-run. Set B is reported only, with no gate, and its agreement is far weaker.

This report is a Phase 14.1 deliverable (D-28, NSKY-04). Every table is generated from `docs/data/verdict/verdict-check.json` by a throwaway script, and every figure in the prose is read from the same file or from `docs/data/verdict/acquisition-receipts.json`. It shows agreement and scatter between the model and observers' reports. It does not show the accuracy of any single night, and it cannot validate aurora (see [What this check cannot say](#what-this-check-cannot-say)).

## 1. What was checked and why (D-28)

The full Python reference model (`scripts/astr_sky.py` with `scripts/astr_zone.py`) was run for each Globe at Night report with archived forecast weather, a CAMS aerosol optical depth, the solar flux and the live zone release's value at the place, and its limiting magnitude was compared with the observer's chart number. The outcome is the error `e = limitingMag - NELM_pred` (chart value minus the model's limiting magnitude), so a negative bias means the model predicts a fainter limiting magnitude (a darker, clearer sky) than observers reported.

The question the check answers is narrow and was fixed before any data was acquired: does the model agree with observers' reports within gates committed in advance, and does the adopted natural term (solar-cycle airglow) make that agreement worse than the Phase 13 model, in which the natural term is 1.0.

## 2. Preregistration

The thresholds, sets, mappings, band rule, margin, gates and variants were committed in `docs/data/verdict/preregistration.json` before any historical input was acquired and before any statistic was computed. Created on 2026-12-12; commit hash **`df9fb5aef09664f7e467614828c3be11f90a7849`**. The check refuses to compute unless that file is committed and unmodified, and it was not changed after the results existed. A change would have been a new, separately reported preregistration.

- Results file: `docs/data/verdict/verdict-check.json`, label `preregistered`, version 1; code commit `2565034284792c08d61c7fa746f5136e3693260f`.
- Model hashes recorded in the results (SHA-256, first 12 characters): `docs/data/natural/natural-term-decisions.json` 4525bc757294, `scripts/astr_sky.py` 3da19d3aa851, `scripts/astr_zone.py` 3893d3fb1b5d, `test/fixtures/astr_sky_model.vectors.json` 59a3b391081a.
- Input hashes: `verdict-inputs.csv` 87278534a9d2, `exclusions-acquisition.json` 0d185141aef6, `ground-inputs.csv` 442b34b52ddb, `regions.json` 7375d0b7fd49.
- Model constants in force: `AOD_REFERENCE` 0.05, `AOD_TESTED_MAX` 0.5, `F_REF` 129.0, `GAMMA_MAG_PER_SFU` 0.0028, `NATURAL_ENABLE_AIRGLOW` True, `NATURAL_ENABLE_STARLIGHT` False, `NATURAL_ENABLE_ZODIACAL` False, `NATURAL_MIN` 0.5, `SUN_ALTITUDE_DARK` -18.0.

## 3. The sets, the counts and the exclusions

Every table below states its band basis (the live release's zone at the place, implicit zone 1 included, never the legacy dataset's zone) and carries `n` (reports), stations (distinct H3 resolution-8 cells) and regions (the seven regions of `docs/data/zones/regions.json`).

- **Set A**, frozen globe at night rows: every row of the frozen ground-readings.csv (clear as reported, Moon at or below -1 degrees, Sun at or below -18.5 degrees, SQM present, year window 2023-01-01 to 2025-06-30). It isolates zone, aerosol and natural sky, and cannot test cloud or the Moon (clear and moon-down by construction).
- **Set B**, seeded stratified capped sample of the raw 2023 to 2025 reports: a seeded (seed 20261212) sample across 48 strata of cloud class, Moon state, hemisphere and zone band. It retains all four cloud classes and Moon-up nights. It is reported only, with no gate.

### Exclusions by reason (none defaulted)

An excluded report is counted under one reason and never given a default value.

| Reason | Set A | Set B |
|---|---:|---:|
| chart-missing | 7 | 0 |
| aod-missing | 185 | 0 |
| weather-hour-missing | 0 | 0 |
| flux-missing | 0 | 0 |
| elevation-missing | 0 | 0 |
| no-zone | 0 | 0 |
| outside-coverage | 0 | 0 |
| sun-above-minus-18 | 0 | 0 |
| duplicate | 14 | 0 |
| hour-not-covered | 0 | 0 |
| request-failed | 0 | 0 |
| **total excluded** | **206** | **0** |

Set A reconciles: 2,099 frozen reports, 206 excluded at acquisition (aod-missing 185, chart-missing 7, duplicate 14), 1,893 kept and analysed. At run time 0 further Set A reports and 0 Set B reports were excluded.

Set B reconciles: 49,748 raw reports, of which 12,397 were filtered out for an invalid chart value, 2,053 for invalid coordinates and 10,939 for a Sun above the model's own gate (`SUN_ALTITUDE_DARK`, -18.0 degrees) (these are Set B filters, not exclusions), leaving 24,359 that passed. Before selection 666 duplicates and 14 reports outside the zone coverage were removed, leaving 23,679; 1,555 were selected and 1,555 kept, with 0 excluded after selection. The request cap (1,500 location units per API) bound, so the per-stratum target of 40 shrank to 37 in every stratum; a stratum with fewer reports keeps all of them. The cap counts location units, not reports (1,570 units at the target of 40, 1,469 at the target used). The achieved count and population of each of the 48 strata are in the results file (`exclusions.acquisition.setB.strata`).

Overlap: 43 kept Set B reports are also kept Set A rows (56 selected Set B reports are Set A reports). Each set is analysed on its own.

Aerosol above the tested range (AOD over 0.5, flagged and never clamped): 10 Set A and 64 Set B reports.

Acquisition: 4,182 requests (cams-global 1,254, era5 1,464, historical-forecast 1,464), 0 failed, 0 cache hits; run 2026-12-12T15:14:01.642503Z to 2026-12-12T16:00:17.818912Z.

## 4. Headline statistics

`e` is the chart value minus the model's limiting magnitude. Robust scatter is the median absolute deviation times 1.4826. Basis for the set rows: all analysed reports.

| Set | n (reports) | stations | regions | within 0.5 | within 1.0 | bias | robust scatter | RMSE |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| A | 1,893 | 829 | 7 | 0.539 | 0.827 | -0.490 | 0.514 | 0.959 |
| B | 1,555 | 1,065 | 7 | 0.123 | 0.235 | -2.028 | 1.642 | 2.599 |

Set A SQM-space residual (the model's SQM minus the measured SQM, n 1,893): bias +0.435, robust scatter 0.474, RMSE 1.039, within 0.5 0.596, within 1.0 0.826.

## 5. The gates (D-38, committed before the run)

RESEARCH A11, committed here as an assumption and replaced only by a new preregistration. The gates are loose relative to the measured observer scatter (SD 0.27 about NELM(SQM)); the check reports agreement and scatter, it does not claim accuracy of any single night.

| Gate | Meaning | n | Value (mag or share) | Threshold | Verdict |
|---|---|---:|---:|---:|---:|
| `setA.minShareWithin1Mag` | Set A rows whose limiting cause is none or light: share within 1.0 mag, at least | 1,887 | 0.827 | 0.80 | passed |
| `setA.maxAbsBias` | Set A rows whose limiting cause is none or light: absolute bias, at most | 1,887 | 0.491 (signed -0.491) | 0.30 | **FAILED** |
| `pairedComparison.overall` | RMSE of the full model minus RMSE of the baseline, overall, not above | 1,893 | -0.0121 | 0.0972 | passed |
| `pairedComparison.causeNoneOrLight` | the same difference on rows with cause none or light, not above | 1,887 | -0.0122 | 0.0971 | passed |
| Set B | reported only, no gate | 1,555 |  |  | not gated |

**The absolute-bias gate failed.** The Set A bias on cause none or light rows is -0.491 mag, an absolute value of 0.491 mag against a preregistered limit of 0.30 mag, over 1,887 reports. This is published as a measured limit of the model. The gate was not relaxed, the threshold was not changed, no row was removed and nothing was refit to improve it. It did not switch anything off, because the preregistered adoption rule switches a natural term off only when the paired comparison fails, and the paired comparison passed (section 9).

Reading the failure (interpretation, not a tested decomposition): the model predicts fainter limiting magnitudes than observers report in every zone band and in the none and light causes (the haze slice has 6 reports). The chart-minus-NELM(SQM) offset measured in this run is -0.211 mag (n 1,893, assumption A10: chart number n taken as a limiting magnitude of n), which is part of the same sign; the SQM-space residual (model minus measured) has bias +0.435 mag. This report does not decide how much of the bias is the model and how much is the chart convention.

## 6. Per band, cause, hemisphere and regime

**Band basis: the live release's zone at the place (implicit zone 1 included), never the legacy zone.** A band is labelled **not validated** when it has fewer than 20 stations or fewer than 3 regions (the Phase 14 feasibility rule). A band below it is reported with its counts and labelled, not scored as a pass or a fail. The label appears in the `status` column. No band fell below the rule, so none carries the label.

### Set A by zone band (live release's zone at the place)

| Band (status) | n (reports) | stations | regions | within 0.5 | within 1.0 | bias | robust scatter | RMSE |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 1-3 (validatable) | 490 | 297 | 6 | 0.602 | 0.949 | -0.435 | 0.225 | 0.620 |
| 4-6 (validatable) | 821 | 306 | 6 | 0.672 | 0.861 | -0.329 | 0.312 | 0.750 |
| 7-9 (validatable) | 582 | 226 | 7 | 0.297 | 0.675 | -0.763 | 0.953 | 1.370 |

### Set B by zone band (live release's zone at the place)

| Band (status) | n (reports) | stations | regions | within 0.5 | within 1.0 | bias | robust scatter | RMSE |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 1-3 (validatable) | 424 | 291 | 7 | 0.203 | 0.354 | -2.050 | 2.100 | 2.802 |
| 4-6 (validatable) | 539 | 365 | 7 | 0.119 | 0.208 | -2.128 | 1.679 | 2.629 |
| 7-9 (validatable) | 592 | 409 | 7 | 0.069 | 0.176 | -1.920 | 1.269 | 2.414 |

### Set A by the measured-SQM band (second basis: `zone_from_ratio(ratio_from_sqm(measured SQM))`)

| Band (status) | n (reports) | stations | regions | within 0.5 | within 1.0 | bias | robust scatter | RMSE |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 1-3 (validatable) | 328 | 218 | 7 | 0.552 | 0.942 | -0.225 | 0.229 | 0.629 |
| 4-6 (validatable) | 833 | 379 | 7 | 0.737 | 0.951 | -0.166 | 0.302 | 0.491 |
| 7-9 (validatable) | 732 | 294 | 7 | 0.307 | 0.634 | -0.976 | 0.811 | 1.389 |

The model agrees least with observers in the brightest zone band on both bases.

### Set A by limiting cause (the model's own attribution)

A cause is the model's own attribution; it is never confirmed against the observer and is reported as such. A cause with no reports is shown with its zero count and is not scored.

| Cause | n (reports) | stations | regions | within 0.5 | within 1.0 | bias | robust scatter | RMSE |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| none | 319 | 224 | 6 | 0.429 | 0.959 | -0.522 | 0.093 | 0.668 |
| light | 1,568 | 600 | 7 | 0.561 | 0.800 | -0.485 | 0.472 | 1.008 |
| haze | 6 | 6 | 4 | 0.500 | 0.667 | +0.021 | 0.825 | 1.188 |
| cloud | 0 | 0 | 0 | no reports |  |  |  |  |
| moon | 0 | 0 | 0 | no reports |  |  |  |  |

### Set B by limiting cause (the model's own attribution)

A cause is the model's own attribution; it is never confirmed against the observer and is reported as such. A cause with no reports is shown with its zero count and is not scored.

| Cause | n (reports) | stations | regions | within 0.5 | within 1.0 | bias | robust scatter | RMSE |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| none | 93 | 81 | 5 | 0.172 | 0.505 | -1.861 | 1.049 | 2.595 |
| light | 670 | 521 | 7 | 0.143 | 0.237 | -1.841 | 1.501 | 2.345 |
| haze | 11 | 9 | 4 | 0.182 | 0.273 | -2.125 | 1.617 | 2.866 |
| cloud | 671 | 479 | 7 | 0.082 | 0.186 | -2.322 | 1.639 | 2.874 |
| moon | 110 | 84 | 6 | 0.200 | 0.291 | -1.499 | 1.987 | 2.258 |

### Set A by hemisphere (north is latitude 0 or greater)

| Hemisphere | n (reports) | stations | regions | within 0.5 | within 1.0 | bias | robust scatter | RMSE |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| north | 1,697 | 693 | 6 | 0.541 | 0.823 | -0.487 | 0.512 | 0.961 |
| south | 196 | 136 | 4 | 0.520 | 0.862 | -0.517 | 0.302 | 0.944 |

### Set B by hemisphere (north is latitude 0 or greater)

| Hemisphere | n (reports) | stations | regions | within 0.5 | within 1.0 | bias | robust scatter | RMSE |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| north | 863 | 592 | 6 | 0.130 | 0.240 | -2.064 | 1.736 | 2.659 |
| south | 692 | 473 | 4 | 0.114 | 0.230 | -1.982 | 1.575 | 2.523 |

### Set A by natural-sky regime (galactic latitude)

| Regime | n (reports) | stations | regions | within 0.5 | within 1.0 | bias | robust scatter | RMSE |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| absolute galactic latitude 40 degrees or more | 393 | 242 | 7 | 0.575 | 0.873 | -0.420 | 0.478 | 0.911 |
| below 40 degrees | 1,500 | 660 | 7 | 0.529 | 0.815 | -0.508 | 0.532 | 0.972 |

### Set B by natural-sky regime (galactic latitude)

| Regime | n (reports) | stations | regions | within 0.5 | within 1.0 | bias | robust scatter | RMSE |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| absolute galactic latitude 40 degrees or more | 376 | 277 | 7 | 0.125 | 0.258 | -1.983 | 1.694 | 2.551 |
| below 40 degrees | 1,179 | 852 | 7 | 0.122 | 0.228 | -2.042 | 1.623 | 2.614 |

The zodiacal regime is not reported: the zodiacal term is not adopted (`applies` is false).

### Set B by observer cloud class and by Moon state

| Observer cloud class | n (reports) | stations | regions | within 0.5 | within 1.0 | bias | robust scatter | RMSE |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| clear | 444 | 386 | 7 | 0.223 | 0.392 | -1.414 | 1.524 | 2.031 |
| 1/4 of sky | 422 | 335 | 7 | 0.118 | 0.225 | -2.067 | 1.539 | 2.564 |
| 1/2 of sky | 359 | 275 | 7 | 0.070 | 0.148 | -2.364 | 1.412 | 2.841 |
| over 1/2 of sky | 330 | 259 | 7 | 0.052 | 0.133 | -2.437 | 1.489 | 3.015 |

| Moon state | n (reports) | stations | regions | within 0.5 | within 1.0 | bias | robust scatter | RMSE |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| down (at or below 0 degrees) | 819 | 611 | 7 | 0.116 | 0.228 | -2.276 | 1.774 | 2.790 |
| up (above 0 degrees) | 736 | 536 | 7 | 0.130 | 0.243 | -1.751 | 1.592 | 2.368 |

Set B is far worse than Set A. Its limiting magnitude is a clear-sky quantity: cloud acts on the state and the window and not on `nelm`, while Set B reports include cloud. The bias grows with the observer's cloud class, from -1.414 (clear, n 444) to -2.437 (over 1/2 of sky, n 330), which fits that explanation. It is not the whole of it: the bias is -1.414 even where the observer reported clear, and it is larger with the Moon down (-2.276) than up (-1.751). The check did not isolate the other contributions, and Set B carries no gate for that reason.

## 7. Verdict comparison (observed state against predicted state)

Observed states come from the chart number through the preregistered mapping (A10); sending chart numbers of about 3 and below to `tooMuchLight` is part of the reported scatter. Rows are observed, columns are predicted; the states are in the model's own order.

### Set A

| observed \ predicted | milkyWayVisible | starrySkies | planetsVisible | fewStars | cloudy | tooMuchLight |
|---|---:|---:|---:|---:|---:|---:|
| milkyWayVisible | 5 | 4 | 5 | 1 | 0 | 1 |
| starrySkies | 396 | 366 | 27 | 11 | 0 | 5 |
| planetsVisible | 14 | 129 | 346 | 21 | 0 | 1 |
| fewStars | 3 | 6 | 252 | 84 | 0 | 12 |
| cloudy | 0 | 0 | 0 | 0 | 0 | 0 |
| tooMuchLight | 2 | 8 | 86 | 87 | 0 | 21 |

Pairs 1,893; non-cloudy pairs (neither state cloudy) 1,893; exact share 0.434; within one position (cloudy excluded) 0.924. Cloudy: no report in this set was observed cloudy (0), so there is no hit or miss rate; 0 were predicted cloudy.

### Set B

| observed \ predicted | milkyWayVisible | starrySkies | planetsVisible | fewStars | cloudy | tooMuchLight |
|---|---:|---:|---:|---:|---:|---:|
| milkyWayVisible | 4 | 2 | 3 | 3 | 4 | 0 |
| starrySkies | 52 | 38 | 18 | 7 | 27 | 1 |
| planetsVisible | 19 | 26 | 44 | 13 | 35 | 0 |
| fewStars | 11 | 24 | 50 | 30 | 58 | 2 |
| cloudy | 8 | 19 | 46 | 59 | 195 | 3 |
| tooMuchLight | 27 | 54 | 166 | 179 | 309 | 19 |

Pairs 1,555; non-cloudy pairs (neither state cloudy) 792; exact share 0.170; within one position (cloudy excluded) 0.602. Cloudy: 195 of 330 observed-cloudy reports were predicted cloudy (hit rate 0.591, miss rate 0.409); 433 reports were predicted cloudy that observers did not call cloudy.

No gate applies to the verdict comparison. The model's cause is its own attribution and is never confirmed against the observer.

## 8. Paired comparison against the Phase 13 baseline

Paired comparison over 1,893 identical rows (every row with both models computable), Set A. The baseline is the Phase 13 model: the same code with natural term 1.0. The failure test is `RMSE_full - RMSE_baseline > max(0.05 mag, 0.10 * RMSE_baseline)`, with margin max(0.05 mag, 0.1 of the baseline RMSE).

| Variant | n | RMSE | bias | robust scatter | within 0.5 | within 1.0 |
|---|---:|---:|---:|---:|---:|---:|
| Baseline (natural term 1.0) | 1,893 | 0.9716 | -0.516 | 0.521 | 0.514 | 0.822 |
| Full model (airglow adopted) | 1,893 | 0.9594 | -0.490 | 0.514 | 0.539 | 0.827 |
| Ablation, airglow off | 1,893 | 0.9716 | -0.516 | 0.521 | 0.514 | 0.822 |

| Slice | n | RMSE baseline | RMSE full | difference | threshold | failed |
|---|---:|---:|---:|---:|---:|---:|
| causeNoneOrLight | 1,887 | 0.9708 | 0.9586 | -0.0122 | 0.0971 | no |
| overall | 1,893 | 0.9716 | 0.9594 | -0.0121 | 0.0972 | no |

The full model is better than the baseline by 0.0121 mag of RMSE overall, well inside the failure margin of 0.0972. The airglow ablation equals the baseline, as preregistered: with airglow the only adopted term, switching it off is the baseline model. This is non-worsening. It is not evidence that the term is right, because effects below about 0.3 mag of limiting magnitude cannot be resolved by naked-eye reports (D-17, D-21).

## 9. Adoption outcome: nothing switched off

If the paired comparison fails, the result is published as a measured limit and the offending natural term is switched off through its documented constant (NATURAL_ENABLE_AIRGLOW, NATURAL_ENABLE_ZODIACAL or NATURAL_ENABLE_STARLIGHT), identified by the preregistered single-term ablation runs. A switch-off is followed by a labelled post-hoc re-run and never by a changed gate or threshold. The paired comparison did not fail (`pairedFailed` is false), the failed-slice list is empty (0 entries) and `adoption.switchOff` is empty (0 entries). No constant, vector, decisions file, specification sentence or website number was changed because of the result, and **no post-hoc re-run exists**. If a term had been switched off, this report would name it, say why and show the re-run labelled post hoc. The Set A gates were not all met (`setAGatesMet` is false); A gate that is not met is reported as not met with its counts; no gate or threshold is changed afterwards.

Tagging a miss: the preregistered failure tags are `aurora or polar noise`, `archived forecast not actual`, `integer chart rounding`, `observer experience`, `coordinate placement`, `no data`, `cause unconfirmed`. The rule is: tag a miss only when supported by local evidence; otherwise cause unconfirmed. No local evidence was gathered for any individual miss, so no miss is tagged; every miss stays `cause unconfirmed`. The per-report records (`reportColumns`, `reports` in the results file) support tagging later.

## 10. Observer scatter (a limit of the check, D-29)

The measures are reported as a limit of the check (D-29): it sets the floor below which no model difference can be resolved. Three measures:

| Measure | Value | n |
|---|---:|---:|
| Integer rounding of the chart number (uniform error of width 1) | 0.289 | - |
| Chart minus NELM(SQM), Set A: SD (mean -0.211) | 0.268 | 1,893 reports |
| Two reports at the same H3 cell on the same UTC night: SD of the difference divided by sqrt 2 | 0.708 | 2,200 pairs, 230 cells, 3,405 reports used (both sets, deduplicated by reading) |

The same-night pair SD is larger than the other two because those pairs mix observers, cloud and Moon conditions. Observers vary, and the gates are loose relative to the 0.27 SD about NELM(SQM).

## 11. ERA5 sensitivity (Set B)

The primary run uses the archived forecast cloud. The sensitivity run replaces it with ERA5 reanalysis cloud for the same hours (1,555 reports, 0 excluded). The limiting-magnitude statistics are identical (differences: bias 0.000, RMSE 0.000), because cloud does not enter `nelm`. The predicted state is the same for 78.8 percent of reports. Non-cloudy exact share moves from 0.170 to 0.168, within-one from 0.602 to 0.612, and the cloudy hit rate from 0.591 to 0.530.

## What this check cannot say

In plain words:

1. **It cannot validate aurora.** Aurora never enters the model under test (D-34), and the reports are not checked for it. The aurora chance is documented in `docs/astr_aurora_chance.md` and is not tested by this check.
2. **It cannot resolve natural-term effects below about 0.3 mag of limiting magnitude** (D-17, D-21). The size of the airglow term (specification section 2) is below what naked-eye reports can resolve. The natural terms are supported by the cited references (Patat 2008, Noll et al. 2012), by the regression vectors shared by the three implementations, and by the non-worsening result in section 8, not by this check measuring them.
3. **It shows agreement and scatter, not the accuracy of any single night.** A verdict for one place and night can be wrong by more than any figure here.
4. **The inputs are archived forecasts, not observed weather.** Cloud is the Open-Meteo Historical Forecast API's archived model output for the hour containing the report; ERA5 is a reanalysis sensitivity column; the CAMS aerosol optical depth is CAMS global through Open-Meteo's archive of forecasts, not a reanalysis. Every historical input is unverified, archived model output.
5. **The chart number is an integer with an assumed meaning (RESEARCH A10).** The Globe at Night chart number n is taken as a limiting magnitude of n. The field documentation could not be retrieved; the measured offset to NELM(SQM) supports it as a working definition and does not prove it.
6. **Observers vary.** The integer-rounding SD is 0.289, the measured SD of chart minus NELM(SQM) is 0.268, and the same-station same-night pair SD is 0.708 (section 10). Reports are also not independent: 1,893 Set A reports come from 829 stations.
7. **The gates are assumptions (RESEARCH A11),** committed in advance, and loose relative to the observer scatter. Passing a gate is not a statement of accuracy.
8. **Cloud and Moon are only tested in Set B, which has no gate** and agrees far less well; the check did not isolate why (section 6). Set A is clear and moon-down by construction.
9. **A cause is the model's own attribution,** never confirmed against the observer. The Set A haze slice has 6 reports at 6 stations, below the 20-station size the band rule uses, so it is shown with its count and not scored; cloud and Moon have no Set A reports.
10. **Licence of the data used (RESEARCH OQ10, flagged, not solved).** The Open-Meteo free tier is for non-commercial use. This validation run is research use of that tier, and nothing from it ships in the app. The app's own use of the free tier in a store release is a pre-existing licensing question for the owner and is outside this phase. Attribution: All users of Open-Meteo data must provide a clear attribution to CAMS ENSEMBLE data provider as well as a reference to Open-Meteo.

The report's own wording, from the results file: aurora cannot be validated | chart number n taken as a limiting magnitude of n (A10) | gates are assumptions (A11) | observer scatter | archived forecast cloud is not observed cloud | The check cannot validate aurora and says so; aurora never enters the model under test (D-34). | natural-term effects below about 0.3 mag of NELM cannot be resolved | The gates are loose relative to the measured observer scatter (SD 0.27 about NELM(SQM)); the check reports agreement and scatter, it does not claim accuracy of any single night. | historical inputs are archived, unverified model output

## Reproduction

```text
python3 scripts/verdict_prereg.py --check
python3 scripts/zone_ground/verdict_inputs.py --check
python3 scripts/verdict_check.py --check
```

`verdict_check.py --check` re-runs the whole check in memory and requires the committed results file to be byte identical. It refuses to run if the preregistration is not committed and unmodified, if the model files do not hash to the recorded values, or if the acquired inputs do not match their receipts. `verdict_inputs.py --check` verifies the acquisition receipts without any network call. The check itself makes no network call.

Related: `docs/astr_sky_synthesis.md` sections 13 and 14, and the validation section of `website/content/sky-brightness.mdx`.

## Later decision: a calibration was applied (2026-12-13)

Every figure in this report describes the uncalibrated model at commit `50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6`, the commit before the change, and none of it is edited. On 2026-12-13 the owner decided to apply the two confirmed offsets (SQM `0.3104864043054718` mag/arcsec², chart `-0.21063229299089667` mag) as a calibration to Globe at Night reports, not a physical explanation. The three `--check` commands above exit 0 at that commit and refuse on the calibrated tree by design, because the model files no longer hash to the preregistered values. The calibrated before/after on the same frozen reports is a separate post-hoc result, `docs/calibration_before_after.md`; it never replaces the preregistered results. On the same frozen reports it moves the state agreement on the five-state ladder (non-cloudy pairs) from 0.434 to 0.574 exact and from 0.924 to 0.948 within one on Set A (n 1,893), and from 0.170 to 0.217 exact and from 0.602 to 0.684 within one on Set B (n 792); Set A is in-sample for the offsets. The post-hoc re-run of this check on the calibrated model is `docs/data/verdict/verdict-check-after.json`; its cause column is not comparable to the preregistered one.

