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

## 1. What this is and is not

The aurora chance is a readout for the selected place and time: how likely it is that the northern or southern
lights could be seen from there tonight. It is a chance, never a promise.

- It is **one row of the Atmospherics sheet**, in the same readout grid as air quality and haze. There is no
  Home card and no new component.
- It is **never part of the sky verdict or the best window.** The aurora code does not import the sky model, and
  the sky model does not read the aurora code. A clear sky with a high aurora chance is still a clear sky, and a
  cloudy sky is cloudy whatever the aurora does.
- Every number, wording and threshold traces to NOAA SWPC, IGRF or the cited papers. None comes from another
  app.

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
- This version has no chance model, no Kp source and no user words: until they land, an eligible place shows
  the row with `--` and a short pill saying space weather is not available.
