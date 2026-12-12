# Astr Aurora Chance: Specification

**Version:** 0.1 (draft for owner review; Phase 14.1, eligibility part only)
**Status:** This version states **where the aurora row exists**. The chance model, the Kp source and the words
shown to users are added by later plans of the phase. Values marked **(proposal)** are starting points to tune.
**Reference implementations:** `scripts/astr_aurora.py` (Python), `lib/core/utils/astr_aurora_model.dart` (Dart),
`website/src/lib/astr-aurora.ts` (TypeScript)
**Test vectors:** `test/fixtures/astr_aurora.vectors.json`, run by `python3 scripts/test_astr_aurora.py`,
`flutter test test/core/utils/astr_aurora_model_test.dart` and the website build

Items marked **(unverified)** were not checked against a primary source.

---

## 1. What the chance describes

The aurora chance is a readout for the selected place and time: how likely it is that the northern or southern
lights could be seen from there tonight. It is a chance, never a promise.

- It is **one row of the Atmospherics sheet**, in the same readout grid as air quality and haze. There is no
  Home card and no new component.
- It is **never part of the sky verdict or the best window.** The aurora code does not import the sky model, and
  the sky model does not read the aurora code. The six sky states, best window, Forecast list rating and
  Atmospherics DARKNESS value are unaffected.
- The Astrospheric review (D-39) informed the research questions. Astr derived its constants, wording,
  thresholds, Kp lines and source choices independently from the public references and the owner's decisions.

## 2. Where the row exists

**The row exists if and only if the absolute value of the geomagnetic latitude of the selected place is at least
45.0 degrees.** The test is inclusive: exactly 45.0 degrees is eligible, 44.999999 is not.

    eligible(lat, lon)  =  | dipole_latitude(lat, lon) |  >=  45.0

This is a **static property of the place.** It is decided by a pure function of latitude and longitude, before
and independent of any fetch, any date, any hour, any forecast and the viewing conditions. Because of that:

- The row cannot flicker in and out across nights. There is no hysteresis because there is nothing to smooth.
- An outage cannot hide the row where aurora is possible: an eligible place with no answer from any source still
  shows the row, with `--` and one short pill saying why.
- An outage cannot create the row where aurora is impossible: an ineligible place shows nothing.
- The latitude is never rounded before the test.

**For an ineligible place the app shows no aurora cell, no placeholder, no pill, no "not available" and no hint
that the feature exists.** It builds nothing, requests nothing and credits nothing about aurora there, and no
aurora credit or word appears anywhere for that place. Worked examples shown to users appear for eligible places
only. Mumbai and Bali are the owner's examples of places with no row; Tromso and Norway are examples of places
with one.

### 2.1 Why 45 degrees

NOAA's Space Weather Scales name the geomagnetic latitude down to which aurora "has been seen" at each storm
level (SWPC, NOAA Space Weather Scales, geomagnetic storms):

| Level | Kp | Aurora has been seen as low as (typically) | Frequency |
|---|---|---|---|
| G2 | 6 | New York and Idaho, 55 degrees geomagnetic | 600 per cycle (360 days) |
| G3 | 7 | Illinois and Oregon, 50 degrees geomagnetic | 200 per cycle (130 days) |
| G4 | 8, including 9- | Alabama and northern California, 45 degrees geomagnetic | 100 per cycle (60 days) |
| G5 | 9 | Florida and southern Texas, 40 degrees geomagnetic | 4 per cycle (4 days) |

The row exists at the **G4 level, 45 degrees** (proposal). G4 happens on about 60 days of an 11 year cycle,
roughly 1.5 percent of days, so for a place at the line the aurora is rare but real in the lifetime of the app.

- **Not 40 degrees (G5):** it happens on about 4 days per cycle. A row at 40 degrees would read "very unlikely"
  on more than 99.9 percent of nights, which is the routine non-answer this feature avoids.
- **Not 50 degrees (G3):** it would remove Hobart and Dunedin (dipole latitude -49.6 and -49.3), which sit near
  -53 degrees in corrected coordinates, well inside the oval's reach at G3. If the owner prefers fewer rows,
  50 degrees is the alternative, at that cost.

The NOAA table cannot say which coordinate system its latitudes are in: over North America the dipole and
corrected coordinates agree within about 1 degree. That is a limit of the source, stated here rather than hidden.

## 3. The geomagnetic latitude

The geomagnetic latitude is the **centred dipole** of the IGRF-14 field, degree 1 coefficients at epoch 2025.0.
It is closed form, five lines of arithmetic with three constants, and identical in Python, Dart and TypeScript.

    sin(phi_m) = sin(phi) sin(phi_p) + cos(phi) cos(phi_p) cos(lambda - lambda_p)
    B0         = sqrt(g10^2 + g11^2 + h11^2)
    phi_p      = asin(-g10 / B0)
    lambda_p   = atan2(h11, g11) + 180 degrees

| Constant | Value | Meaning |
|---|---|---|
| `g10` | -29350.0 nT | IGRF-14, epoch 2025.0 |
| `g11` | -1410.3 nT | IGRF-14, epoch 2025.0 |
| `h11` | 4545.5 nT | IGRF-14, epoch 2025.0 |
| `B0` | 29733.365 nT | derived |
| pole latitude | 80.789 N | derived |
| pole longitude | 72.763 W (287.237 E) | derived |

The sine is clamped to plus or minus 1 before the arcsine, so rounding can never produce a domain error.

The [published IAGA IGRF-14 coefficient table](https://www.ngdc.noaa.gov/IAGA/vmod/coeffs/igrf14coeffs.txt)
confirms all three 2025.0 coefficients used in the research and shared vectors. The dipole is decisive near
45 degrees, where one degree of uncertainty in the pole shifts a place's geomagnetic latitude by at most one
degree, within the grey band below.

**Epoch.** The model is pinned to epoch 2025.0. The pole drifts about 0.2 degrees per five years (80.59 N in
2020, 80.79 N in 2025, 80.99 N in 2030 on IGRF-14), so the dipole latitude of any place moves by at most 0.21
degrees per five years. The boundary therefore only moves with an Astr release.

## 4. How good the dipole is: the grey band

The aurora literature uses corrected geomagnetic coordinates (AACGM-v2), which need spherical harmonic tables
and field line tracing and cannot be held to the same vectors in three languages. The centred dipole is a
**stated approximation**. Measured on a 2.5 by 5 degree global grid of absolute latitude 30 degrees and above,
at 110 km, against AACGM-v2 2.7.1 (research session, 12 December 2026):

| Dipole minus AACGM-v2 | Value |
|---|---|
| median absolute difference | 2.9 degrees |
| 90th / 95th percentile / maximum | 5.7 / 7.0 / 12.7 degrees |
| eligibility disagreement at 45 degrees | 6.9 percent of grid points |
| eligibility disagreement at 50 degrees | 6.1 percent of grid points |

**So the boundary is a plus or minus 5 degree grey band, not a line.** The dipole overstates the latitude over
Europe and southern South America and understates it over Australia and New Zealand. Named cases:

- Edinburgh: dipole 58.1, AACGM-v2 53.1. London: 53.4 against 47.7. Madrid: 43.1 against 33.4 (the dipole is
  10 degrees high; Madrid is correctly not eligible either way).
- Hobart: dipole -49.6, AACGM-v2 -53.7 (the dipole is 4 degrees low; eligible either way).
- Melbourne and Wellington are not eligible by the dipole (-44.8, -44.2) and would be by AACGM-v2 (-48.6,
  -47.6). Ushuaia is eligible by the dipole (-45.6) and not by AACGM-v2 (-42.3).

Southern Patagonia (53 to 55 degrees south) is **not reliably eligible**, although it is at a higher geographic
latitude than Hobart: it sits at 41 to 46 degrees geomagnetic. That is physically correct.

## 5. Worked places

Dipole latitude is IGRF-14 at epoch 2025.0. The AACGM-v2 column is **informational**: it was computed once in the
research session, is recorded in the vectors file and is never asserted by any test.

| Place | Latitude, longitude | Dipole | AACGM-v2 (info) | Eligible |
|---|---|---|---|---|
| Tromso | 69.65, 18.96 | 67.49 | 67.3 | yes |
| Reykjavik | 64.15, -21.94 | 68.82 | 64.2 | yes |
| Fairbanks | 64.84, -147.72 | 65.66 | 65.2 | yes |
| Edinburgh | 55.95, -3.19 | 58.12 | 53.1 | yes |
| Minneapolis | 44.98, -93.27 | 53.49 | 54.2 | yes |
| New York | 40.71, -74.01 | 49.92 | 48.9 | yes |
| Denver | 39.74, -104.99 | 47.32 | 48.1 | yes |
| London | 51.51, -0.13 | 53.36 | 47.7 | yes |
| Hobart | -42.88, 147.33 | -49.59 | -53.7 | yes |
| Launceston | -41.44, 147.14 | -48.19 | -52.2 | yes |
| Dunedin | -45.87, 170.50 | -49.35 | -53.1 | yes |
| Christchurch | -43.53, 172.64 | -46.73 | -50.3 | yes |
| Ushuaia | -54.80, -68.30 | -45.61 | -42.3 | yes (grey band) |
| Melbourne | -37.81, 144.96 | -44.84 | -48.6 | no (grey band) |
| Wellington | -41.29, 174.78 | -44.21 | -47.6 | no (grey band) |
| Punta Arenas | -53.16, -70.91 | -43.95 | -40.7 | no (grey band) |
| Auckland | -36.85, 174.76 | -39.86 | -43.1 | no |
| Madrid | 40.42, -3.70 | 43.12 | 33.4 | no |
| Mumbai | 19.08, 72.88 | 11.41 | 15.5 | no, **no row** |
| Bali (Denpasar) | -8.65, 115.22 | -17.77 | -18.1 | no, **no row** |

No worked place is within 0.05 degrees of the 45 degree line, so none depends on the last digit of a constant.
The inclusive boundary itself is tested on the latitude level function at 45.0 and 44.999999, for both
hemispheres.

## 6. What is not built

**Forecast driven eligibility is not built.** NOAA reports that G4 and G5 storms reach 35 to 45 degrees, and
the 10 May 2024 storm produced aurora at 30 to 60 degrees geomagnetic. A row that appeared at those latitudes
only while a storm is forecast would make the row's existence depend on a fetch, which this rule forbids, and
would be an alert, which is outside this phase (backlog). Day ahead Kp forecasts are also weak (storms are
over-forecast; Sharpe and Murray 2017, Space Weather 15, 1383).

**If the owner later asks for it,** the rule to use is: show the row for 35 <= |phi| < 45 degrees only while the
covering 3 hour Kp bin is at least 8, decided in the same fetch as the value, so that an outage hides it again.

Century scale storms (1859, 1872) put aurora near 10 to 23 degrees geomagnetic. "Possible" here means NOAA scale
storm frequencies, not the physical extreme, or Mumbai would qualify.

## 7. Limits

- The dipole is an approximation with a plus or minus 5 degree grey band at the boundary (section 4). A place
  inside the band may be shown a row it cannot expect to use, or not shown one it could.
- NOAA's table does not say which coordinate system its latitudes are in (section 2.1).
- The IGRF constants are fixed at epoch 2025.0 (section 3).
- The 45 degree threshold is a proposal and an owner visible choice; 50 degrees is the recorded alternative.
- Solar-wind observations typically give only about 30 to 60 minutes of lead time from upstream monitors.
  Day-ahead Kp forecasts are uncertain. Sharpe and Murray evaluated Met Office forecasts and found
  overforecasting of storms. The Phase 14.1 research also found preliminary evidence of overforecasting for
  SWPC forecasts above Kp 3. The latter finding is unverified. [Sharpe and Murray (2017)](https://arxiv.org/abs/1804.02985)
- The model uses a global geomagnetic index and a latitude approximation. Local visibility and the timing and
  shape of a display can vary within one bin. The chance levels and viewing-note thresholds are unverified
  proposals. This phase has no sightings-based validation.

## 8. Kp and the chance

The [Kp latitude reference](data/aurora/kp-latitude-reference.json) supplies the thresholds and the five NOAA
rows, checked on 12 December 2026. G1 names high-latitude sightings without a numerical latitude. The four
numerical reference rows are G2 (55°, Kp 6), G3 (50°, Kp 7), G4 (45°, Kp 8) and G5 (40°, Kp 9).
These latitudes describe places where observers have seen aurora. [NOAA Space Weather Scales](https://www.spaceweather.gov/noaa-scales-explanation)

Let `φ` be the centred-dipole geomagnetic latitude in degrees and `K_need` the Kp threshold used for the
chance. The NOAA rows fix the first defined segment. The ramp is **cited**, based on Carbary's equatorward
fit at 00 magnetic local time. The corrected geomagnetic UV boundary in that fit is
`67.22° − 1.89° × Kp`. Its inverse gives Kp 6.47 at 55°, within 1 Kp of NOAA's G2 value. At Kp 0 the
fit gives 67.22°, within 3° of the 66° reference. An open reproduction of Starkov's diffuse boundary gives
6.28 and 65.94° for the same tests. Carbary fits the boundary directly to Kp.
[Carbary (2005), Table 1](https://doi.org/10.1029/2005SW000162) · [Sigernes et al., equations 1–3](https://aurora.unis.no/doc/Sigernes_Oval.pdf)

| Absolute latitude | `K_need` |
|---|---|
| Less than 40° | Undefined |
| 40° to 55° inclusive | `(85 − abs(φ)) / 5` |
| Strictly between 55° and 66° | `min(6, (67.22 − abs(φ)) / 1.89)` |
| 66° or more | 0 |

The cap keeps the segment continuous and non-increasing at 55°. The separate quiet-zone rule steps from a
left limit of about 0.646 to zero at 66°. A fixed magnetic local time and applying the fit to dipole latitude
are Astr approximations even though the relation is cited.

The selected hour uses its containing three-hour UTC bin, including its start and excluding its end.
The feed marks bins observed or estimated for the past and present and predicted for the future. The chance
uses Kp in thirds internally. The readout shows a word and whole Kp, for example **Possible, Kp 5** for
Edinburgh with Kp 5. The info dialog gives the bin's source status as observed, estimated or forecast and
shows its valid time in the selected place's time zone.

| Margin `m = Kp_bin − K_need` | Chance |
|---|---|
| `m ≥ 2` | Likely |
| `0 ≤ m < 2` | Possible |
| `−1 ≤ m < 0` | Unlikely |
| `m < −1` | Very unlikely |

The bands are unverified proposals. The words express a Kp margin in the model. Astr displays no percentage.

## 9. Viewing notes

The first applicable condition supplies one note in the info pill. Each condition leaves the chance and
eligibility unchanged. A missing input contributes no note. Moon requires both altitude and illumination.

| Order | Condition | Words |
|---|---|---|
| 1 | Sun altitude strictly above −12° | Daylight hides it |
| 2 | Cloud fraction strictly above 0.70 | Cloud covers it |
| 3 | Moon altitude strictly above 0.0° and illuminated fraction at least 0.5 | Bright Moon dims it |
| 4 | Astr zone 7 or higher | City lights dim it |

All four cuts are unverified proposals from the research (A7, A8 and the existing cloud cutoff). A strong
display can remain visible with a bright Moon. The Moon note expresses the loss of visibility of fainter
aurora. Artificial sky glow likewise reduces the contrast of faint aurora. Zone comes last because it stays
fixed at the place while the other conditions change. The research found no cited quantitative
aurora-visibility relation to set the Moon or zone cut.

## 10. Source, cache and availability

Astr reads NOAA's three-day Kp forecast directly from SWPC. The research snapshot had 81 rows and was about
6.9 KB. Validation accepts a body of at most 64 KB and a JSON array of 40 to 200 objects. The `time_tag`
values are timezone-free UTC stamps, strictly increasing in three-hour steps. The numeric `kp` is finite and
in 0–9. The `observed` field is one of `observed`, `estimated`, `predicted`. The first 2026 service notice
changed this product from a quoted table to objects with numeric values.
[Kp product](https://services.swpc.noaa.gov/products/noaa-planetary-k-index-forecast.json) · [NWS SCN 26-21](https://www.weather.gov/media/notification/pdf_2026/scn26-21_Data_Format_Changes_Impacting_SWPC_Products.pdf)

The app refreshes Kp from 60 minutes after the last success and accepts a cached forecast through age 6
hours. Both times are proposals. For missing, failed or expired data the readout shows `--` with an info
button and one `Space weather not available` pill. Past the forecast coverage it shows
`No space weather that far ahead` in the pill. Retry appears only when a new fetch can help. An hour outside
coverage has no Retry. The fallback withholds the Kp and chance, including any previous value.

The Worker stays unchanged. OVATION and upstream solar wind are outside this phase. The research snapshots
were about 920 KB and 1.7 to 2.9 MB respectively, with a 10 ms CPU budget per request on the Worker Free plan
at the time of the research. The legacy solar-wind endpoints were removed in 2026 and the monitor support
changed. [NWS SCN 26-21](https://www.weather.gov/media/notification/pdf_2026/scn26-21_Data_Format_Changes_Impacting_SWPC_Products.pdf) ·
[NWS SCN 26-66](https://www.weather.gov/media/notification/pdf_2026/scn26-66_Display_Product_NOAA_SOLAR-1_and_NASA_IMAP_In-Situ_Instruments_T2O.pdf)

The eligible row's info dialog, the Accreditation page and NOTICE carry this credit:

> Space weather data: NOAA Space Weather Prediction Center (spaceweather.gov). The aurora chance is Astr's own estimate based on NOAA SWPC data. It is not a NOAA product and NOAA does not endorse it.

The worked places above are developer evidence. The website examples use eligible places only.
