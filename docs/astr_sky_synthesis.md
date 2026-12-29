# Astr Sky Synthesis: Specification

**Version:** 1.3 (draft for owner review; calibration applied 2026-12-13)
**Status:** The method and the moonlight model are settled. The threshold values marked **(proposal)** are
starting points to tune. Decisions D1 (zone ladder) and D2 (hero shows the best window plus a "right now" chip)
are applied.
**Reference implementations:** `scripts/astr_sky.py` (Python), `lib/core/utils/astr_sky_model.dart` (Dart)
**Test vectors:** `test/fixtures/astr_sky_model.vectors.json`, run by `python3 scripts/test_astr_sky.py` and
`flutter test test/core/utils/astr_sky_model_test.dart`
**Depends on:** [astr_zone_scale.md](astr_zone_scale.md)

Items marked **(unverified)** were not checked against a primary source.

---

## 1. What this layer does

It turns four ingredients into a verdict for each hour and for the night:

- the **place**: how much artificial light there is (the zone ratio `r`, from the zone spec),
- the **sky**: cloud cover and air clarity from a forecast,
- the **moon**: how much scattered moonlight there is,
- the **Sun**: whether it is dark at all.

The verdict is one of six sky states, plus a plain statement of **what is limiting the sky** (cloud, moon, light
pollution or nothing). The same quantities feed the graphs and per-object visibility. The implemented Sky Map has its own rendering and star-density controls. See [Sky Map](catalogue-spec.md#13-interactive-sky-map).

## 2. Units and the one equation

Everything is in **natural units**: 1.0 is the natural zenith sky brightness (22.0 mag/arcsec², 174 µcd/m²).

| Symbol | Meaning |
|---|---|
| `r` | artificial brightness / natural brightness (the zone quantity) |
| `b_moon` | scattered moonlight / natural brightness |
| `n` | the natural term: the natural sky as a deviation from the 22.0 convention, `1` when nothing is known |
| `total` | `n + r + b_moon` |

    SQM_eff  = 22.0 - 2.5 log10(n + r + b_moon)
    NELM_eff = 7.93 - 5 log10(10^(4.316 - SQM_eff/5) + 1)

With `n = 1` this is the equation of versions 1.0 and 1.1, `1 + r + b_moon`, unchanged.

Luminances add, magnitudes do not, which is why the sum is taken in natural units and converted afterwards.
`NELM` is the empirical SQM-to-limiting-magnitude relation of the Unihedron/AAVSO fit
([source](https://en.wikipedia.org/wiki/Limiting_magnitude)).

The Sun's twilight contribution is not modelled in v1. The model is gated to astronomical night (§6).

### Calibration to observer reports (2026-12-13)

The equation above is the model before the calibration. Two constants, fixed in advance and tested once on held-out
reports ([offset_confirmation.md](offset_confirmation.md)), are applied on top of it by one switch,
`CALIBRATION_ENABLED` (shipped on). **It is a calibration to Globe at Night reports, not a physical explanation** of
where the earlier overestimate of the limiting magnitude came from. Its evidence and its limits are in §8
("Calibration") and §13.

| Symbol | Meaning |
|---|---|
| `o_sqm` | the SQM offset, `0.3104864043054718` mag/arcsec² |
| `G` | the brightness factor of that offset, `10^(0.4 o_sqm)`, about 1.331 |
| `o_chart` | the chart offset, `-0.21063229299089667` mag, on the reported limiting-magnitude scale only |
| `r_art`, `b_cal` | the calibrated artificial and moon ratios the states are chosen from |

The SQM offset is a brightness factor on the **total** brightness, natural + artificial + moon + twilight:

    SQM_eff  = 22.0 - 2.5 log10(n + r + b_moon) - o_sqm
    r_art    = G (n + r) - n                       (the calibrated artificial ratio)
    b_cal    = G b_moon                            (the calibrated moon ratio)
    r_eq     = G (n + r + b_moon) - 1              (the calibrated total ratio, no haze)
    r_eq     = ratio_from_sqm(sqm_from_nelm(NELM_eff))   (with haze; NELM_eff from the SQM_eff above, never the chart-shifted one)

`r_eq` equals `r_art + b_cal + (n - 1)`, so it carries the natural deviation as before. With `n = 1` these are
`G (1 + r) - 1` and `G (1 + r + b_moon) - 1`. The calibrated ratios are what the six states of §8 are read from; the
state thresholds, the zone edges, the stored zone of each place, the zone release and the cloud thresholds are **not
changed**. `NELM_eff` is computed from the calibrated `SQM_eff` as before, minus the haze loss (§5). The chart offset
is added once, to the reported limiting magnitude only (§7), and is never an input to `r_art`, `b_cal`, `r_eq` or any
state. With the switch off every offset is 0 and `G` is 1, and the model is the one above, bit for bit.

### Natural sky (Phase 14.1)

The constant `1` in the equation above is the convention, not a measurement: the zone scale takes the natural
zenith sky to be 22.0 mag/arcsec² always. The real natural sky changes with the solar cycle, the zodiacal light and
the Milky Way. Phase 14.1 replaces the constant `1` with a natural term `n`, and it does so as a **deviation from
the 22.0 convention**, never as an absolute brightness added on top of it. The zone, its dataset and `r` are not
touched, and the average natural sky is already inside the convention, so adding the full natural brightness again
would count it twice (decisions D-18 and D-20). By construction `n` averages 1.0 over the reference ensemble, and
`n = 1` reproduces every earlier result bit for bit.

    n         = max(0.5, 1 + δ_airglow)
    δ_airglow = 10^(0.4 γ (F30 - F_REF)) - 1

| Symbol | Meaning | Value |
|---|---|---|
| `F30` | trailing 30-day mean of NOAA's 10.7 cm solar flux, in sfu | input |
| `F_REF` | reference flux, the mean of solar cycles 19 to 23 (Noll 2012) | 129 sfu **(unverified)** |
| `γ` | airglow slope in mag per sfu | 0.0028 **(unverified)**, plus or minus 40 percent |
| `δ_airglow` | the airglow deviation from the convention | 0 at `F_REF`, so `n` is exactly 1.0 there |

**The model is airglow only.** The solar-cycle airglow is the one natural term the evidence adopts. The zodiacal
light and the integrated starlight were evaluated and are dropped under D-21 (see "Terms evaluated in Phase 14.1"
below): the table they need (Leinert et al. 1998, A&A Suppl. 127, 1, doi:10.1051/aas:1998105) could not be obtained
lawfully, and a table is never digitised, typed from memory or replaced by a stand-in. The attempt log and the
outcome (both tables unavailable) are in `docs/data/natural/leinert-source.json`. Neither term is in `n`, in the
state ladder or in any result. If the owner places a lawful copy of the tables in the repository, the evidence step
can be re-run and the decision revisited; until then nothing in this document or in the app depends on them.

**Inputs.** The airglow term needs one input, `F30` (see "Solar flux input" below). It needs no place and no time
geometry, so the natural term is the same for every place on the night. **Unavailable input.** A flux that is
missing, too old, malformed or past the bundled table is never zero: the term uses `F_REF`, so `n` is exactly 1.0,
and the result records the provenance `reference` (or `estimated`, see below).

**Reference ensemble.** `n` is a deviation from the convention, so its mean over the reference ensemble is 1.0 by
construction. The ensemble, as committed in `docs/data/natural/natural-term-evidence.json`, is: latitude within 65
degrees, the Sun at or below -18 degrees, weighted by the cosine of latitude (equal area), one year, and
`F = F_REF`. For airglow `δ_airglow` is 0 at `F_REF`, so the ensemble mean of `n` is exactly 1.0 without any
recorded constant. The two ensemble means that a table-based term would have needed, `Z_MEAN` and `I_MEAN`, are
**not recorded** (null, with the reason "no lawful table (D-21)"), and the S10(V) zero point 27.78 used by the table
path of the evidence script is **unverified** and affects no shipped result.

- **The 30-day mean is the input** because Patat 2008 (A&A 481, 575) found the trailing mean of the 10.7 cm flux
  correlates best with the airglow brightness. A single day's flux is not used.
- **The slope is a proposal between two published values.** Patat 2008 (Table 4) gives about 0.0017 mag per sfu in
  V and Noll 2012 (A&A 543, A92, Table 5) a model that gives about 0.0044. `γ = 0.0028` is the central value and
  `F_REF = 129` sfu the mean flux of cycles 19 to 23, and **both are unverified**: neither has been checked against a
  measurement made with Astr data. They are single named constants (`GAMMA_MAG_PER_SFU` and `F_REF` in Python and
  TypeScript, `gammaMagPerSfu` and `fRef` in Dart), asserted by the shared vectors, so they can be changed in one
  place.
- **The sensitivity is real.** The smallest sky change worth acting on is 0.13 mag, the measured between-night
  scatter of 0.1304 mag (`docs/data/zones/preregistration.json`); 0.13 mag is a **proposal** that uses that scatter
  as a proxy for what the model can resolve (**unverified** as a proxy). The 90th percentile of the absolute airglow
  deviation, from NOAA's monthly flux (`docs/data/natural/natural-term-evidence.json`), is 0.161 mag over the 49
  predicted months 2026-12 to 2030-12 and 0.168 mag over the 266 observed months 2004-10 to 2026-11 at the central
  slope; at Patat's slope 0.0017 it is 0.098 and 0.102 mag (below the resolution) and at Noll's slope 0.0044 it is
  0.253 and 0.264 mag. The term is therefore adopted at the central and upper slopes and would not be at Patat's.
- **A missing flux is the reference, never zero flux.** With no value `n` is exactly 1.0, the same as the model
  without the term, and the result must say that the natural term was not measured.
- **Floor.** `n` never falls below 0.5 (proposal), so no input can make the sky better than half the convention.
- **The state ladder sees it.** The transparency-equivalent ratio becomes
  `r_eq = max(0, r + b_moon + (n - 1))` (without an aerosol loss; with one, `r_eq` already carries it through
  `SQM_eff`), so a night near a ladder edge can move by one state. The three losses in §8 are measured against the
  hour's own natural sky.
- **Stated limit.** The Atmospherics DARKNESS value does not use this model, so the natural term cannot reach it.
  Phase 19 did not change it (still open at the end of Phase 19), and nothing legacy is patched here. The Home verdict
  and the Atmospherics reading can therefore differ by a few tenths of a magnitude. (The Forecast star rating that shared this limit was removed
  in Phase 19 plan 19-19: the Forecast rows now read the night's state from this model.)
- **No new readout.** The natural term is folded into the verdict. The sheet's MPSAS value and its bars are the
  zone's and are unchanged by it, and no natural-sky readout or pill is added (D-35).

### Terms evaluated in Phase 14.1

Every candidate natural term was held to one rule, committed before the evidence was computed and stored verbatim in
`docs/data/natural/natural-term-decisions.json`: **adopt a term when (a) a peer-reviewed reference gives its form and
size, (b) the 90th percentile of its absolute SQM deviation over the app's domain (latitude -70 to 70, every
astronomically dark hour, 2026 to 2030, measured from the model's own reference mean) is at least 0.13 mag, and (c) it
can be held to shared vectors in three languages; otherwise document it and leave it out (D-21).** The table below is
generated from that file, not typed from memory: the decision, the reason and the citation are the file's own words.

| Term | Decision | Reason | Citation |
|---|---|---|---|
| `airglowSolarCycle` | **adopt** | R1(b): the 90th percentile of the absolute SQM deviation is 0.161 mag at the central slope 0.0028 mag/sfu over the predicted months 2026-12 to 2030-12 and 0.168 mag over the observed months 2004-10 to 2026-11, against a resolution of 0.13 mag. Sensitivity: at 0.0017 mag/sfu (Patat) it is 0.098 (predicted) and 0.102 (observed), which is below the resolution; at 0.0044 mag/sfu (Noll) it is 0.253 and 0.264. R1(a): Patat 2008 and Noll 2012 give the form and size. R1(c): held to shared vectors in three languages by plan 14.1-01. The slope is the stated sensitivity of this term, not a fitted value. | Patat 2008, A&A 481, 575 (arXiv:0801.2270) Table 4 and section 4.1: V full-cycle excursion 0.30 mag over 80 to 240 sfu (0.0017 mag/sfu), 30-day mean flux correlates best; Noll et al. 2012, A&A 543, A92 (arXiv:1205.2003) Table 5 and section 4.3.2: model V 22.0, 21.8, 21.6 mag at 90, 130, 180 sfu (0.0044 mag/sfu), reference flux 129 sfu. Central slope 0.0028 mag/sfu is a proposal between them (RESEARCH A3, unverified). |
| `zodiacal` | **drop** | no lawful table (D-21): the Leinert et al. 1998 table could not be obtained lawfully (docs/data/natural/leinert-source.json), and a table is never digitised, typed from memory or replaced by a stand-in, so the term is left out and the model ships airglow only. | Leinert et al. 1998, A&A Suppl. 127, 1, doi:10.1051/aas:1998105 (form: brightness against ecliptic latitude and helioecliptic longitude); size: 27.5% of mean zenith V flux at 40N, larger near the Equator (Masana et al. 2021, MNRAS 501, 5443, Table 4 and section 8.2); about 50% of the moonless V sky at Paranal, 1 sigma variation about 0.1 mag (Noll et al. 2012, sections 3.3 and 5.2). |
| `starlight` | **drop** | no lawful table (D-21): the Leinert et al. 1998 table could not be obtained lawfully (docs/data/natural/leinert-source.json), and a table is never digitised, typed from memory or replaced by a stand-in, so the term is left out and the model ships airglow only. | Leinert et al. 1998, A&A Suppl. 127, 1 (integrated starlight, Pioneer based); size: up to 1 mag at the zenith near the Galactic centre, about 0.4 mag elsewhere in the plane, negligible for \|b\| >= 40 deg (Alarcon et al. 2021, ApJ, arXiv:2105.01066, section 3.2.3); 21.7% + 2.9% of mean zenith flux at 40N (Masana et al. 2021, Table 4). |
| `airglowSeasonal` | **drop** | Sites disagree on the semiannual oscillation and its amplitude of about 0.1 mag is below the 0.13 mag resolution. Documented as a limit of 0.1 mag. | Patat 2008, section 5 (semiannual oscillation, maxima Apr-May and Oct); Alarcon et al. 2021, section 5.3 (0.1 mag amplitude, brightening near the equinoxes); Benn and Ellison 1998 as quoted by Patat 2008 section 5 (dark-of-moon sky does not vary significantly, 0.1 mag or less, with season at La Palma). |
| `airglowLatitude` | **drop** | Not quantified in any source read, so no form and size exist (R1(a) is not met). Documented. | Noll et al. 2012, section 5.2, citing Davis and Smith 1965 (continuum depends significantly on geographic latitude); Masana et al. 2021, section 6 (geomagnetic latitude for the [OI] 630 nm line); no formula read. |
| `airglowNightDecay` | **drop** | No evidence for a systematic darkening in the first hours of the night (the Walker effect); the reported decay is compatible with insufficient zodiacal subtraction. | Alarcon et al. 2021, section 6 (no evidence for systematic darkening during the first hours of the night, compatible with insufficient zodiacal subtraction). |
| `airglowShortTerm` | **not-modelled** | Variability of up to 20% in tens of minutes and 10 to 50% over a night cannot be predicted from place and time. It is reported as irreducible scatter of about 0.13 to 0.14 mag, which sets the floor of any verdict agreement. | Alarcon et al. 2021, section 3.3.1 (up to 20% in tens of minutes); Krisciunas et al. 2007, section 4 (10 to 50% on a night). |
| `aodDependenceDiffuse` | **omit** | A constant extinction factor cancels in the normalisation and no AOD dependence of the diffuse terms is added in this version. Stated as a limit. | Noll et al. 2012, section 3.3 (zodiacal light has an effective extinction factor f_ext of at most about 0.75, so it is attenuated less than a star). |
| `auroraBrightening` | **drop** | No cited relation between Kp or auroral power and zenith V brightness was found and aurora is storm-driven, not smooth in place and time. No size is claimed. Aurora never changes the verdict (D-34); the limit is tagged in the text. | No cited relation between Kp or auroral power and zenith V brightness was found (RESEARCH, Aurora and the natural term, Q4); D-24 and D-34 keep aurora out of the verdict. |

Nothing in the table is validated against the sky. The evidence for the one adopted term is the cited references and
the regression vectors shared by the three implementations; the sizes of the dropped terms are the cited authors'
figures and no number of Astr's own was computed for them (**unverified** here).

**No aurora term enters the sky model.** Aurora never changes the verdict (D-34). The only aurora wording in this
document is the dropped-term row above and its tagged limit, which the decisions file stores as: "At geomagnetic
latitudes where aurora is possible the natural sky can be brighter than modelled during auroral activity; this is not
modelled."

### Solar flux input

The airglow term needs a trailing 30-day mean of the 10.7 cm solar flux that is never missing and never silent
(decision D-22). The runtime side (cache, box, provenance, tests) is in
[runtime-contracts.md](runtime-contracts.md#solar-flux-input-phase-141). This section is the rule set. The refresh
interval, the age limits, the validation bounds and the 12-month table rule are **proposals**, not measurements; the
flux source, cache and bundled table are specified here and are built in later plans of this phase.

| Rule | Value | Basis |
|---|---|---|
| Product | NOAA SWPC `products/10cm-flux-30-day.json`, 30 daily values (about 1.4 KB), read directly from `services.swpc.noaa.gov`, never through the Worker | Smallest product that carries a trailing window; Patat 2008 §4.1 found the 30-day mean correlates better than the previous day's flux |
| Input | the mean of the 30 values, `F30` | |
| Refresh due | 24 hours after the last success **(proposal)** | Flux is a daily product and the monthly mean moves by a median 3.9 sfu per month |
| Too old | 30 days **(proposal)**: an older cached value is not used and the bundled table is | Month to month, the monthly mean F10.7 changed by a median 3.9, 90th percentile 18.5, 95th percentile about 22.7 and at most 48.9 sfu over 266 months (2004 to 2026; 22.6 by linear interpolation of the same file). 22.7 sfu is 0.063 mag at the central slope, half the 0.13 mag resolution |
| Shape validation | an array of 20 to 40 objects; `time_tag` a naive UTC stamp, strictly increasing; `flux` finite and within 50 to 400; newest stamp within 3 days of the fetch; body at most 64 KB. Anything else is rejected, the previous good value is kept or the fallback is used, and nothing is zero-filled | NOAA changed the shape of this very file on 2026-03-31 (SCN 26-21), so a parser must fail loudly and not guess |
| Bundled table | `assets/data/solar_cycle_predicted.json`, built from NOAA's predicted solar cycle at release time; the build refuses a table whose last month is less than 12 months after the release date | NOAA's file ends 2030-12 today, 49 months ahead |
| Beyond the table | the airglow term uses `F_REF` (`δ_airglow = 0`) and the result counts as estimated | A missing month is never zero flux |

Accuracy of the fallback: the predicted monthly flux minus the observed one for 2026-06 to 2026-11 was -10.1, -10.5,
+7.1, +16.7, +12.7 and +10.8 sfu, which is at most 0.047 mag at the central slope and 0.073 mag at the upper slope,
below the 0.13 mag resolution. The bundled table is a **refresh at each app release** (a release step that the build
enforces), not an in-app refresh.

**Provenance.** The flux that reaches the model is one of three: `live` (a usable cached 30-day mean), `estimated`
(the bundled table's value for the month) or `reference` (`F_REF`, counted as estimated). A flux is never missing.

**When "estimated" is shown (D-36).** The estimated label is disclosed to the user only when the value came from the
bundled table or the reference **and** the airglow term's own size, in magnitudes, is at least the resolution:

    |γ (F - F_REF)| ≥ 0.13 mag     (F ≤ 82.57 sfu or F ≥ 175.43 sfu at γ = 0.0028 and F_REF = 129)

The two bounds are `129 ∓ 0.13 / 0.0028`, that is 82.57 and 175.43. A flux from the live source is never disclosed as
estimated, and at the reference the term is 0 so it is never shown. The rule is in magnitude space because the
resolution is a magnitude. The natural-unit form quoted in the research, `|10^(0.4 γ (F - F_REF)) - 1| ≥ 0.128` with
`F ≤ 83` or `F ≥ 175`, is a rounded approximation of this rule and is replaced by it. The 0.13 mag value is a
**proposal** (see the sensitivity bullet above). When the label is not disclosed the fallback is still recorded in the
result's provenance and in these documents. The label joins the existing note on the verdict's inputs; no new pill or
readout is added (D-35). For scale, a flux of 110 sfu shifts the sky by 0.053 mag, which is silent.

## 3. Inputs per hour

| Input | Source | Used for |
|---|---|---|
| 30-day solar flux `F30` | NOAA SWPC 10.7 cm flux, or the bundled predicted table, or `F_REF` (provenance `live`, `estimated` or `reference`) | the natural term `n` (§2), one value for the night |
| Sun altitude | ephemeris | `dark` = at or below -18° |
| Moon altitude, azimuth, illuminated fraction | ephemeris | `b_moon` |
| Total cloud cover | forecast (Open-Meteo `cloud_cover`) | cloud fraction `c` = percent / 100 |
| Aerosol optical depth at 550 nm (AOD) | forecast (CAMS through Open-Meteo Air Quality, domain `cams_global`) or the documented default 0.05 **(proposal)** | extinction `k_V` for moonlight, and the stellar loss (§5) |
| Elevation | forecast response or elevation model | extinction `k_V` |
| `r` | zone data: `ratio_from_sqm(cell.sqm)`, or `r` directly after calibration | artificial light |

US AQI is fetched from the same service for display only. It is a health index, it is **not an input** to this layer,
and nothing below reads it (§5, aerosols).

Each sample stands for one hour. Cloud cover is **not calculated by Astr**: it is a model output, a grid-cell
fraction of sky covered (about 11 km cells), so it says how much of the sky is covered, not whether a given
star is hidden.

## 4. Moonlight

The scattered moonlight at a point of the sky follows Krisciunas & Schaefer (1991), "A model of the brightness
of moonlight" (PASP 103, 1033). The model is an empirical fit to 33 photometric measurements in the V band and
agrees with data at the 8% to 23% level, as reported by its authors. The formulas below were checked against the
published reference implementation
([specsim](https://specsim.readthedocs.io/en/latest/api/specsim.atmosphere.krisciunas_schaefer.html)).

Let `α` be the phase angle in degrees (0 at full moon, 180 at new), `ρ` the angular distance between the moon and
the sky position, `Z` and `Z_m` the zenith distances of the sky position and the moon, and `k` the V-band
extinction coefficient.

    m      = -12.73 + 0.026 |α| + 4e-9 α^4                       (eq. 9, moon magnitude)
    I*     = 10^(-0.4 (m + 16.57))                                (eq. 8, illuminance)
    f(ρ)   = 10^5.36 (1.06 + cos² ρ) + 10^(6.15 - ρ/40)           (eq. 21, scattering function)
    X(Z)   = (1 - 0.96 sin² Z)^(-1/2)                             (eq. 3, scattering airmass)
    B_moon = f(ρ) I* 10^(-0.4 k X(Z_m)) (1 - 10^(-0.4 k X(Z)))    (nanoLamberts)
    V      = (20.7233 - ln(B_moon / 34.08)) / 0.92104             (Garstang 1986, eq. 19, mag/arcsec²)
    b_moon = 10^(0.4 (22.0 - V))                                  (natural units; 0 when Z_m >= 90°)

The illuminated fraction `i` from the ephemeris converts to a phase angle with `α = acos(2 i - 1)`.

**Anchor.** The reference implementation documents one worked value: `Z = 20°`, `Z_m = 70°`, `ρ = 50°`, `α = 45°`,
`k = 0.15` gives **19.855 mag/arcsec²**. Both implementations reproduce it to 0.0005.

**Which sky position.** For the sky-quality verdict the position is the **zenith** (`Z = 0`, `ρ = Z_m`). For an
object's visibility graph it is the **object's direction**, with `ρ` from `angular_separation(alt, az)` between
the moon and the object.

**Caveats.** The fit is in the V band while an SQM meter is broader. It ignores moonlight reflected from
clouds and the sky's dependence on the observer's altitude. The model around it carries the solar-cycle airglow only
(§2); the other airglow variations and the zodiacal light are not modelled (§13).

## 5. Extinction and aerosols

    k_V = 0.1057 (P / P0) + 0.016 + 1.0857 AOD_550

The first term is Rayleigh scattering scaled by station pressure (`P / P0` from the international standard
atmosphere at the station elevation), the second ozone, the third aerosol (`1.0857 = 2.5 log10 e` converts an
optical depth to magnitudes: light through a column of optical depth `tau` is dimmed by `e^(-tau)`, which is
`2.5 log10(e) tau` magnitudes per airmass). The IAC page on atmospheric extinction and aerosol optical depth states
that the optical depth is often used as equivalent to the extinction and that aerosol scattering is the most
variable component under clear skies ([IAC](https://iac.es/en/observatorios-de-canarias/sky-quality/sky-quality-parameters/atmospheric-extinction-and-aerosol-optical-depth)).
Using the 550 nm value as the V-band value is an approximation **(unverified** over the whole band).

The two constants are not individually verified **(unverified)**. As a whole-formula check, a site at 2400 m with
an AOD of 0.03 gives `k_V = 0.127`, against a measured median of 0.130 mag per airmass for the Roque de los
Muchachos observatory on clear nights (IAC, as above). This check is **clear sky only**: it supports the formula at
an AOD of about 0.03 and says nothing about haze. It is not a hazy-sky validation.

### Aerosols (Phase 13)

AOD reaches the verdict by two separate physical paths. Moonlight is light the air scatters toward the observer.
Starlight is light the air takes away on its way to the eye. Both use `k_V`, but they are different physics, so
using `k_V` in both is not counting it twice.

1. **Moonlight.** The real `k_V`, with the hour's AOD included, goes into the Krisciunas and Schaefer (1991) term
   of §4 (PASP 103, 1033), so a night with the Moon up responds to haze.
2. **Stars.** At the zenith the limiting magnitude loses `1.0857` times the optical depth above a reference
   atmosphere, and only the excess is charged:

       AOD_ref       = 0.05                                           (proposal)
       aerosol_loss  = 1.0857 max(AOD - AOD_ref, 0)                   (mag; the function aerosol_loss_mag)
       NELM_eff      = NELM(SQM_eff) - aerosol_loss    (§2 defined NELM_eff before this loss;
                                                        from here on it includes it, as in the code)

   Why only the excess: the zone is defined for a clear night with a standard atmosphere, and the NELM fit is
   empirical over observers under whatever air they had, so charging the full `1.0857 AOD` would count the
   reference atmosphere twice. Below the reference nothing is gained (the loss is 0), so a clean site is never
   scored better than the reference. The reference value and the choice to charge only the excess are **proposals**,
   not measurements.

**Sky brightness is not dimmed.** `SQM_eff` stays the physical sky brightness, because a sky meter does not read
fainter because of extinction. Haze is taken off at the limiting magnitude only.

**How the loss reaches the state ladder.** The six states (§8) are zone bands of the ratio `r + b_moon`, so the loss
is expressed as the ratio a sky would need to give the same limiting magnitude. Invert the NELM relation of §2
(the function `sqm_from_nelm`), then convert the brightness back to a ratio:

    SQM_eq = 5 (4.316 - log10(10^((7.93 - NELM_eff) / 5) - 1))
    r_eq   = max(10^(0.4 (22.0 - SQM_eq)) - 1, 0)

`r_eq` is bookkeeping, not light. It lets the zone ladder, the usable-hour test, the utility and the cause rule run
unchanged, and `r_eq = r + b_moon` exactly when `aerosol_loss` is 0.

**The baseline moved.** Before Phase 13 the app computed the moonlight term with `k_V` at AOD 0 (the calculator
called `extinctionKV` without AOD), so a hazy night and a clear night were scored alike and the stars were never
dimmed. Moonlight now uses the real AOD, and the default AOD 0.05 when there is no forecast. That raises moon-up
results even in clean air, because the reference atmosphere has `k_V = 0.176` and not `0.122` at sea level. The shift
below is read from the reference vectors (`aerosol_moon_sensitivity`, AOD 0 against AOD 0.05, sea level, observer at
the zenith, separation equal to the Moon's zenith angle, zone 1 with `r = 0.1`):

| Moon | `b_moon` at AOD 0 | at AOD 0.05 | Ratio | Limiting magnitude lost |
|---|---|---|---|---|
| Full, zenith angle 20 degrees (70 degrees altitude) | 45.2 | 60.6 | 1.34 | 0.27 |
| Full, zenith angle 50 degrees | 20.1 | 26.3 | 1.31 | 0.22 |
| Full, zenith angle 70 degrees | 12.6 | 15.7 | 1.24 | 0.17 |
| Full, zenith angle 80 degrees (10 degrees altitude) | 9.84 | 11.5 | 1.17 | 0.11 |
| Half (phase angle 90), zenith angle 50 degrees | 1.83 | 2.39 | 1.31 | 0.11 |

With the Moon down the baseline is unchanged: the stellar loss is exactly 0 at the reference, so a night with no
forecast and a night at the reference read the same. This is a documented baseline change, not a bug. No existing
verdict or model expectation moved (plans 13-01 and 13-04 record it); the vectors that test the model functions
directly are unchanged when no aerosol argument is given.

**The Moon response is not monotone.** For a low Moon, scattered moonlight can fall as haze deepens: haze first
adds air to scatter from, then removes more moonlight on the way than it scatters (the two exponentials in
`B_moon`). The full Moon at 10 degrees altitude rises and then falls; it is kept as a regression row
(`non_monotone_series`) that fails if anyone clamps it. It is also where the empirical fit is least trustworthy
(the fit used 33 V-band measurements, and the extinction range of those measurements was not read for this
document, **unverified** for hazy air).

**Haze as a cause.** `why` (§8) returns `haze_loss`, equal to `aerosol_loss`. Haze is named when it is at least
0.25 mag and larger than both the Moon's and the light pollution's loss, after cloud and before the Moon and light
**(proposal)**. The 0.25 mag cut is the one the other causes use.

**Tested range.** An AOD above `AOD_TESTED_MAX = 0.5` is outside tested territory **(proposal, unverified)**. The
value is never clamped. `aerosol_in_tested_range` is the check; today only the HAZE readout says "Above tested range".
The verdict, the hero and the statement do not flag it, a known limit; a verdict-level disclosure is deferred.

**Missing AOD.** With no forecast for an hour the model uses `AOD_ref = 0.05` and the verdict counts the hours that
used it (`aerosolDefaultedHours` of the dark hours), so the screens can say the result is **partial**. The default
is a **clean-air reference** and an **optimistic bound for hazy places**, not a typical value and not a measurement:
the few places probed during research often ran above 0.05 (**unverified**: a handful of probes, not a survey).
A missing AOD is never silently clean air and never zero. Whether to show the note while the first forecast for a
place is still loading is a presentation question for the owner.

**Elevated sites.** The forecast AOD is that of the whole atmospheric column. At a mountain site most aerosol lies
below the observer, so the column value overstates what lies above the site, and so does the loss. No altitude
correction is adopted (an exponential scale-height correction is a known approach but is **unverified** here); the
limit is stated instead.

**AQI is not used.** The US AQI is a health index shown for information. It is display only: it is not used in the
sky calculation, it is not an optical depth, and there is no mapping from AQI to optical depth and no zone
multiplier. AQI summarises near-surface pollutant concentrations for health, and a high AQI does not say how clear
the air is above the observer. Only AOD changes transparency, the sky state and the best window (owner decision of
2026-12-08, D-07).

## 6. Darkness

An hour is **dark** when the Sun is at or below -18°. Between sunset and that point the sky is still lit by the
Sun and the state is "no verdict" (the "right now" chip shows twilight or day). The brightness of the sky during
twilight is documented by Patat et al. 2006 ([UBVRI twilight sky brightness at ESO-Paranal](https://arxiv.org/pdf/astro-ph/0604128))
and is future work.

## 7. Per-hour quality and the best window

For each hour, with `c` the cloud fraction:

    NELM_rep = NELM_eff + o_chart                                              (the reported limiting magnitude)
    usable   = dark  and  c <= 0.70  and  NELM_rep >= 3.5                      (proposal)
    utility  = (1 - c) * 10^(0.48 (NELM_rep - NELM_natural))    when usable, else 0

Here `NELM_eff` includes the haze loss: it is the §2 value minus `aerosol_loss` (§5), and equals the §2 value when
there is no aerosol term. An hour made unusable by haze (for example a moonlit hour under an AOD that pushes
`NELM_rep` below 3.5) therefore shortens or removes the best window, and `utility` falls with the same reduced value.

`NELM_rep` is the limiting magnitude the app reports and the one the usable cutoff and the star-count utility read. It
is `NELM_eff` shifted by the chart offset `o_chart = -0.21063229299089667` mag (a drop of about 0.21 mag), applied
here and nowhere else (§2). The cutoff 3.5 is unchanged. `NELM_natural` keeps its reference, the limiting magnitude
at 22.0 mag/arcsec², so the relative star count itself is unchanged and `utility` carries a uniform factor
`10^(0.48 o_chart)`, about 0.792. That is a literal reading of "the chart offset applies to the readout, the cutoff
and the star count" and is recorded here as a choice, not a measurement. It changes no ratio, so it changes no hour's
state; what it can change is which hours are usable, and therefore a night's window (§8, "Calibration").

`utility` is the expected number of naked-eye stars you can see relative to a natural clear sky: the clear fraction
times the star-count ratio. The slope 0.48 is the logarithmic slope of commonly cited all-sky star counts
**(unverified: recompute from the catalogue once the corpus exists)**.

**Best window.** Split the night into runs of consecutive usable hours. The best window is the run with the
greatest summed utility, and it must be at least **2 hours** long (proposal). Ties go to the earlier run. If no run
qualifies there is no window.

A window speaks for the night only if it covers at least 0.618 of the night's dark hours (§9). That share is a
proposal.

## 8. The six states

The state is a function of the cloud fraction `c`, the artificial ratio `r`, and `r_eff = r + b_moon`. The moon
pushes the sky into a worse **effective zone**, using the zone ladder from the zone spec. With an aerosol loss
(§5) the ratio used is `r_eq`, the transparency-equivalent ratio, which equals `r + b_moon` when the loss is 0.
With the calibration (§2) the `r`, `r_eff` and `r_eq` read here are the calibrated ratios `r_art`, `r_art + b_cal`
and `r_eq` of §2, not the zone's own ratio.

| Order | Condition | State |
|---|---|---|
| 1 | `c > 0.70` | Cloudy |
| 2 | effective zone 9 **and** the artificial zone is 9 | Too much light |
| 3 | effective zone 8, or zone 9 caused only by the moon | Few stars |
| 4 | effective zone 6 or 7 | Planets visible |
| 5 | effective zone 4 or 5 | Starry sky |
| 6 | effective zone 1, 2 or 3 | Milky Way visible |

**Cloud caps.** Milky Way needs `c <= 0.30`, otherwise it becomes Starry sky. Starry sky needs `c <= 0.50`,
otherwise it becomes Planets visible. The cuts 0.30, 0.50 and 0.70 are the values already used in the app
**(proposal)**.

**Moon cannot create "Too much light".** That state describes light pollution. A moon-driven worst case is Few
stars.

**Why the bands are where they are.** The bands follow the zone ladder. Read from the zone ratio itself (no moon, clear
sky, before the calibration), zones 1 to 3 have a limiting magnitude of 6.2 or better and the Milky Way is intact;
zones 4 and 5 are Falchi's Milky Way fading band and beyond (limiting magnitude 5.5 to 6.2); zones 6 and 7 leave the
brightest stars and planets (4.5 to 5.5); zone 8 leaves few stars (3.9 to 4.5); zone 9 is the top class (below 3.9).
The state boundaries are zone boundaries of the **calibrated** ratio, which is brighter than the stored zone's ratio
by the factor `G` (§2). The verdict can therefore sit one zone worse than the stored zone on a moonless clear night:
a zone 3 place reads Starry sky and a zone 5 place reads Planets visible, while the stored zone, the zone edges and
the state thresholds are unchanged. The reported limiting magnitudes also sit about 0.4 mag below the figures above.

### Calibration

Two constants fixed in advance (§2) are applied to the sky model: the SQM offset `0.3104864043054718` mag/arcsec²,
as a brightness factor `G` of about 1.331 on the total brightness, and the chart offset `-0.21063229299089667` mag
on the reported limiting magnitude only. Applying them is an owner decision dated 2026-12-13. **It is a calibration
to Globe at Night reports, not a physical explanation of the error.**

*Evidence.* The offsets were fitted on the frozen Set A reports only (1,887 gated rows), then tested once on 395
held-out reports (249 H3 cells, 7 regions) against a gate fixed in advance: the absolute mean signed error was 0.201
mag against 0.30, the gate passed ([offset_confirmation.md](offset_confirmation.md),
[verdict_bias_diagnostic.md](verdict_bias_diagnostic.md)). The two earlier studies each said what they alone could
support: the diagnostic that its exploratory results could not support a production correction, and the confirmation
that no production correction followed from its result and none was proposed. Those sentences stand; the decision to
apply the offsets is the owner's, made afterwards.

*Limits.* The test had partial prior exposure. Zone band 7-9 has an absolute mean of 0.301 mag, just above 0.30.
Only North America (192 cells) and Europe (25 cells) are validated regions, and North America holds 327 of the 395
reports, so this is mostly a North American result. The 2025 error is larger than the 2023-2024 error (-0.564 against
-0.491 mag; SQM bias +0.586 against +0.434), so a fixed constant may not follow it. The held-out reports come from the
same observer population and release as the frozen reports, so they are not an independent source. The chart value is
an integer, and the aerosol is an archive of forecasts. Nothing here says the offsets hold for every city or for
future reports.

*Nine zones at their representative ratios (clear sky, no moon, `n = 1`).* The representative ratio is 0 for zone 1,
the geometric mean of the two zone edges for zones 2 to 8, and twice the last edge for zone 9. `r'` is the calibrated
ratio `G (1 + r) - 1`.

| Zone | `r` | `r'` | Zone of `r'` | State before | State after |
|---|---:|---:|---:|---|---|
| 1 | 0 | 0.3311 | 2 | Milky Way visible | Milky Way visible |
| 2 | 0.4525 | 0.9334 | 3 | Milky Way visible | Milky Way visible |
| 3 | 0.9051 | 1.5358 | 4 | Milky Way visible | **Starry sky** |
| 4 | 1.8102 | 2.7405 | 5 | Starry sky | Starry sky |
| 5 | 3.6204 | 5.1500 | 6 | Starry sky | **Planets visible** |
| 6 | 7.2408 | 9.9689 | 6 | Planets visible | Planets visible |
| 7 | 14.4815 | 19.6067 | 7 | Planets visible | Planets visible |
| 8 | 28.9631 | 38.8824 | 8 | Few stars | Few stars |
| 9 | 81.9200 | 109.3707 | 9 | Too much light | Too much light |

At these ratios zones 3 and 5 change state and the other seven keep theirs.

*How many report hours change state.* On the 3,448 frozen report hours (Set A 1,893, Set B 1,555), **573 hours (16.6
percent, about 17 percent) change state.** By the stored zone band: 208 of 914 in zones 1-3, 132 of 1,360 in zones
4-6 and 233 of 1,174 in zones 7-9. The changes are Planets visible to Few stars (218), Milky Way visible to Starry sky
(192), Starry sky to Planets visible (118) and Few stars to Too much light (45). The usable flag flips on 130 of the
3,448 hours, and the reported limiting magnitude falls by 0.425 mag on average (range -0.49 to -0.36). These are hour
states of real report places and hours, not a prediction for tonight.

*The chart offset and the night state.* The chart offset is never an input to any ratio, so it cannot change an
hour's state. It does lower the reported limiting magnitude that the usable cutoff reads, so an hour can stop being
usable; usable hours decide the best window, and the window's mean ratios set the night state. A night's window, and
through it its state, can therefore move because of the chart offset. The size of that effect is measured, with the
chart offset patched to 0 against its real value and the calibration on in both, and published in
`docs/calibration_before_after.md`. On **constructed report nights** (the estimate: 3,448 nights at the real places and
dates of the frozen reports, built from the one archived hour of each report, so not observed nights) the best window
moves on 149 nights (4.3 percent), the usable-hour count changes on 157 (4.6 percent), 628 of 82,752 usable hours are
lost and the night state changes on **2 nights (0.06 percent)**, both from Few stars to Planets visible. On the
**synthetic per-zone stress set** (the probe, not a rate: 144 ten-hour nights built to sit near the usable cutoff) the
best window moves on 30 nights (20.8 percent), 188 of 1,440 hours lose their usable flag and no night changes state. No
hour's state, `r_art`, `b_moon` or `r_eq` differs between the two settings; that is asserted on every hour measured, not
only observed.

*Reproducing the preregistered studies.* The preregistered results describe the uncalibrated model at its frozen
commit, 50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6. Their scripts refuse to run on a changed model, by design; they
reproduce at that commit. The calibrated before/after on the same frozen reports is published separately as a
post-hoc result.

### What is limiting the sky

`why(c, r, r_eff, aerosol_loss, r_eq)` returns the reason, so the app can say why and not only what:

| Primary cause | When |
|---|---|
| `cloud` | the state is Cloudy, or cloud capped the state |
| `haze` | otherwise, the aerosol loss (`haze_loss`) is at least 0.25 mag and larger than both `moon_loss` and `light_loss` **(proposal)** |
| `moon` | otherwise, the moon costs at least 0.25 mag of limiting magnitude and more than light pollution does |
| `light` | otherwise, light pollution costs at least 0.25 mag against a natural sky |
| `none` | otherwise |

`light_loss`, `moon_loss` and `haze_loss` are the limiting-magnitude losses in magnitudes; `haze_loss` is returned
with them and equals `aerosol_loss`. The 0.25 mag cut and the order (cloud, haze, moon, light) are proposals. Over a
night the verdict reports the mean `haze_loss` and mean `r_eq` of the cause span.

## 9. The night, the hero state and the "right now" chip (D2)

- **Night state.** Let `n_window` be the hours in the best window and `n_dark` the dark hours of the night. The
  state is the best window's state when `n_window / n_dark >= 0.618` (proposal: the golden major share, `1/phi`,
  the share the layout page gives the main content). It is computed from the window's mean cloud and its mean
  `r_eff` (so a moon-up hour counts in luminance, not in magnitudes). Otherwise the state **and the cause** come from
  the mean cloud and the mean `r_eff` over all dark hours, and there is no window. The same holds when there is no
  window at all (so a cloudy night, a city sky or a night with only a short good stretch still gets an honest label).
  If there is no dark hour at all (polar summer) there is no verdict and no share is computed. A usable hour has
  `c <= 0.70`, so a window's mean cloud cannot exceed 0.70: a Cloudy night never has a window.
  Example: ten dark hours with hourly cloud 44, 34, 69, 51, 60, 80, 98, 99, 91 and 98 percent. The usable run is the
  first five hours, `5 / 10 = 0.5 < 0.618`, so the state comes from the mean over all ten hours, `724 / 10 = 72.4`
  percent cloud: Cloudy, limited by cloud, with no window.
- **Hero.** Shows the night state and its cause. Only when a window speaks for the night (the Night state bullet),
  it shows one more line, `Best time`, with the window's start and end as 24-hour time of the observed place, joined
  by a plain hyphen with a space on each side (the owner's decision of 2026-11-22; the highlights feed keeps its en
  dash): `Best time: 21:00 - 02:00`.
  With no window, including the whole-night fallback, there is no such line. The date arrows move the night.
- **Right now.** The same state function applied to the current hour. It is empty when the Sun is not below -18°.
  Because both use `sky_state`, the two can never disagree about the method.
- **Night window.** The night runs from sunset to the next sunrise, as the app computes today; dark hours inside it
  are the ones with the Sun at or below -18°.

### Moon time

The "total moon time" ingredient is two numbers over the dark hours: how many have the moon **up** and how many
have it **down**. The moon's cost is `ΔSQM = SQM(r) - SQM_eff`, in magnitudes, at the zenith or at an object. The
night state already includes it through `r_eff`.

### Keyed hourly samples for the catalogue (Phase 18, D-15)

An object's visibility needs the sky's numbers for each hour of the selected night, not the night's one state.
The Dart app therefore projects the same hours the verdict is computed from into a `SkySampleSet`
(`SkyVerdictCalculator.samples`, `lib/features/dashboard/domain/logic/sky_verdict.dart`). Nothing in the science
changes: the projection runs the model of §3 to §8 on the verdict's own inputs and keeps what the verdict discards.

- **Two hours per hour, one difference.** Every hour is computed with the forecast cloud (`forecast`) and with no
  cloud (`clear`, the clear-sky baseline). Both share the zone's radiance `r`, the Moon (its altitude from the
  qualified trajectory and the geocentric phase), the aerosol optical depth of that hour, the height used for the
  extinction and the natural term `n`; they differ in the cloud alone. The reported limiting magnitude (`nelm`) and
  the sky brightness (`sqm`) are therefore the same in both, because cloud never enters them (§7), and the
  `usable` flag differs only through the cloud limit `c <= 0.70`.
- **Real numbers per hour.** A sample carries the Sun's and the Moon's altitude at the middle of the hour, the
  aerosol depth it used and whether that was the clear-air default, the limiting magnitude, the sky brightness
  and the cloud with the time the forecast hour was last saved. It carries no category: a state, a band or a
  rating is never read back as a number.
- **Half-open support.** A sample describes `[time, time + 1 h)` and is used only inside it. Hour marks are the
  forecast's own (`:30` or `:45` UTC in some zones), so the first sample can start before the night does. There is
  no extrapolation and no neighbour: an instant with no sample has none.
- **Cloud is the one input that does not withhold.** The verdict needs a cloud value for every hour. The samples
  keep the baseline for an hour with no usable forecast and label why: `notCovered` (the forecast has no such hour),
  `unsupported` (outside the retained weather window, today plus or minus 10 local days: 11 past and 12 forecast days are requested, and aerosol reaches only about today plus 4, so later hours take the default optical depth and are disclosed), `invalidValues` or
  `unavailable` (no usable forecast). A cloud is never assumed clear and never inferred from a categorical state.
  The zone, the night, the Moon's phase and the Sun's and Moon's curves withhold exactly as they do for the
  verdict, with the same typed limit.
- **Parity.** When every hour has a forecast cloud, the `forecast` hours are the verdict's hours field for field,
  so `nightState` over them gives the verdict's state and window and the dark-hour and defaulted-aerosol counts
  equal the verdict's. `test/features/dashboard/domain/logic/sky_verdict_test.dart` checks this for six nights
  (clear, clouded, a bright high Moon, haze with a default hour, a city radiance and a Moon rising mid-night).
- **Keys.** The sample set records its own model string (`sky-samples-1`) and the verdict model it reproduces
  (`sky-verdict-6`); its provider key is the verdict's site night (the place, its time zone, the effective WGS84
  height and its source, and the observing frame) under the sample model. A set for another place, night, height
  or verdict model is never joined to a verdict.
- **One night for every reader (Phase 19, plan 19-10).** The verdict and the samples are members of a family keyed
  by place and frame date (`skyVerdictResultFamily`, `skySamplesResultFamily`); Home reads the member for the
  selected frame and the Forecast reads the others (plan 19-19, one row per night, the same state and cause words as
  Home; plan 19-23 adds Upcoming events, the events of the seven nights after the selected one from the same
  night-keyed family, on the same screen), so every night's state and cause come from one code path. The
  Moon's illuminated fraction is read at the observer's selected instant for the selected night and at the
  night's 22:00 local evening (floored to the UTC hour for the key) for any other, so a night read as a row equals
  the same night after it is selected. At most two nights gather their Moon and curves at once. See
  `docs/runtime-contracts.md`, "The night is keyed by place and frame date".

### The astronomical state of a night (Phase 19, plan 19-13, D-04)

A night the forecast cannot supply has no verdict today: the calculator withholds it when any hour lacks cloud.
D-04 requires such a night to show its astronomical state, with weather as `--:--` and one short pill.

- **What it is.** The same sky model, with every hour's cloud set to zero: `SkyVerdictCalculator.computeCloudFree`
  maps each hour to the same input with `cloudPercent` 0 and calls `compute`, so the zone check, the Moon, the
  aerosol default, the natural term and the window rules are the code the verdict already runs. No cloud value is
  invented, extrapolated or read from a neighbouring hour, and the model, its constants and its vectors are unchanged.
- **What it is not.** It is not a clear sky and says nothing about weather. With no cloud the cause cannot be cloud
  (`why` caps the state by cloud only), and the state cannot be Cloudy; what is left is the sky the zone, the Moon, the
  haze and the natural term allow. A screen that shows it must say that weather is not included.
- **When it is used.** `skyNightStateFamily` (`NightSkyState`: verdict, `cloudFree`, `weatherUsable`, the weather
  limit) returns Home's own verdict, through the same function as `skyVerdictResultFamily`, when every night hour
  has usable weather and the night is inside the rating horizon, with `cloudFree` false. Otherwise it returns the
  astronomical state with `cloudFree` true; `weatherUsable` is true only when the weather covers every hour of a
  night that is beyond the horizon, so a covered night can be told from an uncovered one, and an uncovered night
  carries the weather limit for the existing short pill. Polar day, an unsupported date and a zone failure keep the
  outcomes they have. The result is always partial (the cloud is missing from it), and the air-quality default is
  counted as for any verdict.
- **Words (owner, OQ-2, 2026-12-28).** The state words are the same as Home's. Beyond coverage the existing
  `Weather unavailable` pill is used. The owner did not supply a model entry; the sentence "A night without usable
  weather shows its astronomical state: the sky model with cloud left out, which is not a clear sky and says
  nothing about weather" is a **proposal** for owner review.
- **Horizon (owner, OQ-3, 2026-12-28).** Every night that has usable weather is rated like the nights before it,
  including nights plus 8 to plus 10, whose cloud comes from a coarser model interpolated to hourly. The horizon is
  one constant, `kRatedNightHorizon`, equal to the selectable range of 10 nights, read by `isNightRated` alone and counted from the place's civil date, the day the calendar's bounds count from.
  Whether a cloud rating at plus 10 deserves the same confidence as one at plus 2 is **unverified**: Open-Meteo
  publishes no cloud accuracy by lead time, so no skill is claimed and the rule is a proposal.

This is a projection of the existing model. It adds no physical claim, no limiting-magnitude threshold for any
object and no state; scoring an object against these hours is a separate step with its own limits.

## 10. Worked examples

Computed by the reference code with `c = 0.1` and `k = 0.15`, with the calibration on (§2). Each cell shows the
state, the effective sky brightness in mag/arcsec² and the reported limiting magnitude. Moon positions are altitude
above the horizon. The zone shown is the stored zone, and `r` is the zone ratio before the calibration.

| Site | No moon | 10% crescent, 40° | Half, 40° | Full, 20° | Full, 40° | Full, 70° |
|---|---|---|---|---|---|---|
| Zone 1 (r = 0.1) | Milky Way (21.6, 6.2) | Milky Way (21.4, 6.1) | Starry (20.4, 5.6) | Planets (18.7, 4.3) | Few stars (18.2, 3.9) | Few stars (17.3, 3.2) |
| Zone 3 (r = 0.9) | Starry (21.0, 5.9) | Starry (20.9, 5.8) | Starry (20.2, 5.4) | Few stars (18.7, 4.3) | Few stars (18.2, 3.9) | Few stars (17.3, 3.2) |
| Zone 5 (r = 3) | Starry (20.2, 5.4) | Starry (20.1, 5.4) | Planets (19.7, 5.1) | Few stars (18.5, 4.2) | Few stars (18.1, 3.8) | Few stars (17.3, 3.1) |
| Zone 7 (r = 12) | Planets (18.9, 4.5) | Planets (18.9, 4.5) | Planets (18.7, 4.4) | Few stars (18.1, 3.8) | Few stars (17.8, 3.6) | Few stars (17.1, 3.0) |
| Zone 8 (r = 30) | Few stars (18.0, 3.7) | Few stars (18.0, 3.7) | Few stars (17.9, 3.7) | Few stars (17.5, 3.4) | Few stars (17.3, 3.2) | Few stars (16.9, 2.8) |
| Zone 9 (r = 60) | Too much light (17.2, 3.1) | Too much light (17.2, 3.1) | Too much light (17.2, 3.1) | Too much light (17.0, 2.9) | Too much light (16.9, 2.8) | Too much light (16.5, 2.5) |

Reading it: a high full moon takes a pristine site to about the limiting magnitude of a zone 8 city, which matches
experience that a full moon wipes out the Milky Way. In a bright city the moon barely matters. The zone 3 and zone 5
rows read one state worse than their stored zone on the moonless column (§8, "Calibration").

## 11. Graphs (definitions to implement)

| Graph | Definition |
|---|---|
| Cloud cover | The hourly `c` over the night, with the 0.30, 0.50 and 0.70 cuts |
| Moon | `ΔSQM_moon(t)` in mag/arcsec² at the zenith (replaces the unitless `altitude x illumination` curve) |
| Sky brightness | `SQM_eff(t)` over the night |
| Best window | The best window shaded on the time axis |
| Object altitude | Altitude over time; airmass shown on a second axis |
| Object windows | Hours where the object is at least 30° up and the moon adds at most 0.5 mag at the object's position **(proposal)** |

## 12. What this replaces

| Today | Becomes |
|---|---|
| `QualitativeConditionService.evaluate` (40/35/25 score, Bortle cut-offs) | `AstrSkyModel.skyState` |
| `DarknessCalculator.calculateDarkness` (`4 x phase x sin(alt)`) | `AstrSkyModel.sqmEffective` with `moonRatio` |
| `PrimeViewCalculator` (cloud 0.7, moon 0.3, lowest average) | `AstrSkyModel.bestWindow` |
| `BortleMpsasConverter` | removed |
| `QualityCalculator`, `StargazingLogic` (unused) | removed |
| Moon "interference" in the graphs | `ΔSQM_moon` |

Seeing and transparency are separate (the weather spec). This layer uses only cloud and extinction.

## 13. Known limits

- **Calibration (2026-12-13).** The two offsets are a calibration to Globe at Night reports and not a physical
  explanation. The held-out test passed its gate at 0.201 mag on 395 reports (249 H3 cells, 7 regions), with partial
  prior exposure; zone band 7-9 has an absolute mean of 0.301 mag (above 0.30); only North America (192 cells) and
  Europe (25 cells) are validated regions, so this is mostly a North American result; the 2025 error is larger than
  2023-2024 (-0.564 against -0.491 mag), so a fixed constant may not follow it; the reports come from the same
  observer population and release as the frozen ones, so they are not an independent source; the chart value is an
  integer and the aerosol an archive of forecasts. About 17 percent of observer report hours change state (§8).
- **The chart offset and the usable cutoff.** The chart offset does not move any hour's state, but it moves the usable
  cutoff and so can move a night's best window and state (§8, "Calibration"). Whether that is wanted is an owner
  question; it is implemented as pinned.
- Twilight sky brightness is not modelled; the model is gated at -18°.
- Moonlight is modelled in the V band, not the SQM band.
- Clouds are one number per hour from a forecast model; moonlit clouds and cloud-amplified skyglow near cities are
  ignored, and a clear sky for a given star is not guaranteed by a low cover.
- The artificial ratio `r` comes from satellite data, so its error carries through (zone spec §7).
- The star-count slope and the extinction constants are not individually verified.
- Thresholds marked proposal are starting points to tune against observer reports.
- Haze is a loss at the zenith only. It is not modelled as a change of the sky brightness, as a function of altitude
  above the horizon, or as scattered skyglow.
- The reference AOD 0.05, the choice to charge only the excess, the 0.25 mag cut that names haze and the tested range
  0.5 are proposals; the tested range is also unverified. The default 0.05 is a clean-air reference and an optimistic
  bound for hazy places, not a typical value.
- Column AOD overstates the aerosol above a high site. No correction is adopted.
- The Krisciunas and Schaefer fit is least trustworthy at high extinction and near the full Moon, exactly where haze
  changes moonlight most.
- The best-window share (§9) can make a hazy night with the Moon up for only part of it read better than the same
  night in clean air: haze removes the moonlit hours from the window and the night state is then taken from the
  moon-free hours. This is the existing window design acting on the new unusable hours (measured in plan 13-04); it is
  an open question for the owner whether an hour made unusable by haze should drag the state.
- The legacy Darkness readout (`DarknessCalculator`) and Prime View (`PrimeViewCalculator`) do not include aerosols.
  They are marked Replace in §12. Phase 19 did not replace them: both are still read by the Atmospherics sheet at the
  end of Phase 19 (open). The verdict's window and Best time carry the aerosol effect and those two do not.
- A missing AOD is computed on the default and disclosed as a partial verdict; whether the disclosure is shown while
  the first forecast for a place is still loading is a presentation choice, not settled here.
- US AQI is shown for information and is not used in the calculation.
- **Airglow slope (Phase 14.1).** The term is sensitive to the slope `γ`. Patat's 0.0017 mag per sfu gives a 90th
  percentile deviation of about 0.10 mag, below the 0.13 mag resolution; the central 0.0028 and Noll's 0.0044 give
  0.16 to 0.17 and 0.25 to 0.26 mag, above it (§2). `γ = 0.0028`, `F_REF = 129` sfu and the 0.13 mag resolution used
  as a proxy for what the model can resolve are **unverified** proposals, and the airglow term is the model's only
  natural term.
- **Dropped terms.** The zodiacal light (27.5 percent of the mean zenith V flux at 40 degrees north, more near the
  equator, Masana et al. 2021) and the integrated starlight (up to 1 mag at the zenith near the Galactic centre, about
  0.4 mag elsewhere in the Milky Way's plane, negligible beyond 40 degrees of Galactic latitude, Alarcon et al. 2021)
  are real and are **not modelled**, because the table they need could not be obtained lawfully (D-21). The
  semiannual airglow oscillation (about 0.1 mag, sites disagree), the geographic-latitude dependence of the airglow
  (not quantified in any source read), the first-hours-of-night decay (no evidence) and a dependence of the diffuse
  terms on aerosol optical depth are not modelled either. The natural sky therefore stays the convention's average
  everywhere, apart from the solar-cycle term.
- **Irreducible scatter.** Airglow varies by up to 20 percent in tens of minutes and 10 to 50 percent over a night
  (Alarcon et al. 2021; Krisciunas et al. 2007), which is 0.13 to 0.14 mag of scatter that no place-and-time model can
  predict. It sets the floor of any agreement between a verdict and a measurement.
- **Aurora.** At geomagnetic latitudes where aurora is possible the natural sky can be brighter than modelled during
  auroral activity; this is not modelled.
- **Unverified assumptions.** The S10(V) zero point 27.78 and the reference-ensemble definition (§2) belong to the
  evidence step and are **unverified**; no shipped result depends on the zero point.
- **What the end-to-end check could not resolve (Phase 14.1).** It could not validate aurora, and it could not
  resolve natural-term effects below about 0.3 mag of limiting magnitude, so the airglow term is supported by the
  references and the non-worsening result and not measured. Its Set A absolute-bias gate failed (0.491 mag against at
  most 0.30): the model predicts fainter limiting magnitudes than observers report, most in zone band 7 to 9. Its
  inputs are archived forecasts (cloud, and CAMS aerosol through Open-Meteo's archive of forecasts), the Globe at
  Night chart number is an integer taken as a limiting magnitude of that number (RESEARCH A10, an assumption), and
  observers vary (SD 0.289 from integer rounding alone). Cloud and the Moon are tested only on Set B, which has no
  gate and agrees far less well; the reason was not isolated. The validation run used the Open-Meteo non-commercial
  free tier for research. The app's own use of that tier in a store release is a pre-existing licensing question for
  the owner (RESEARCH OQ10), flagged here and not solved. See `docs/verdict_validation.md`.
- **Legacy readouts.** The Atmospherics DARKNESS value does not receive the natural term; Phase 19 did not change that (open). The forecast
  star rating was a second legacy readout in Phase 14.1; it was removed in Phase 19 plan 19-19. No legacy code was
  changed in Phase 14.1.

## 14. Validation plan (proposal)

1. **Moonlight.** Compare `SQM_eff` with Globe at Night and SQM network readings taken with the moon up (the data
   record the date and time, so the moon can be computed), in dark and suburban strata. Report bias and RMSE in
   mag/arcsec². Expect scatter of the 8% to 23% the model's authors report plus sky and meter error.
2. **Limiting magnitude.** Compare `NELM_eff` with observers' limiting-magnitude reports for the same nights.
3. **States.** Compare the state with observers' descriptions (Milky Way visible or not) where reports include
   them; tune the cloud cuts and the 0.25 mag cause cut.
4. **Cloud.** Compare forecast cover with satellite cloud masks for the sampled nights.
5. **Haze.** Compare the modelled limiting-magnitude loss and the moonlight response with observers' reports and
   sky-meter readings on hazy and clear nights with a measured AOD. **Not done.**
6. **Natural terms.** Astr's ground data cannot resolve the natural terms below about 0.3 mag of limiting magnitude,
   while the airglow term is 0.10 to 0.26 mag of sky brightness at its 90th percentile (§2). They are therefore checked
   by the cited references (Patat 2008, Noll 2012), by the regression vectors shared by the three implementations, and
   by a non-worsening test in the end-to-end check of the whole sky model, which compares the verdict with and without
   the natural term against Astr's ground readings and requires that the term does not make the agreement worse
   (D-28). **Done (Phase 14.1), with one failed gate.** The preregistered end-to-end check
   (`docs/verdict_validation.md`, preregistration commit `df9fb5aef09664f7e467614828c3be11f90a7849`) ran the model
   against 1,893 Set A and 1,555 Set B Globe at Night reports. On Set A (cause none or light, n 1,887) the share
   within 1.0 mag is 0.827 (gate: at least 0.80, **passed**) and the absolute bias is 0.491 mag (gate: at most 0.30,
   **FAILED**, published as a measured limit and not changed). The paired comparison with and without the natural term
   passed (RMSE difference -0.0121 mag, failure margin 0.0972), so no term was switched off. Set B is reported only
   and agrees far less well. The check shows agreement and scatter, not the accuracy of any single night, and cannot
   validate aurora. The inputs are archived forecasts, not observed weather.

**Evidence in hand for the aerosol model (Phase 13).**

- **Published reference check, clear sky only.** The vector key `iac_check` compares the model `k_V` at AOD 0.03 and
  2400 m (0.127) with the IAC measured median of 0.130 mag per airmass at Roque de los Muchachos, with tolerance
  0.005. It supports the extinction formula at an AOD of about 0.03. It is silent about haze and is **not** a
  hazy-sky validation.
- **Regression vectors, shared by Python, Dart and the website's TypeScript port.** They show the implementations
  agree, not that the model matches the sky. Keys: `aerosol_constants`, `aerosol_loss_mag`, `sqm_from_nelm`,
  `extinction_k_v_aerosol`, `iac_check`, `aerosol_hours`, `aerosol_moon_sensitivity` (the non-monotone full Moon at
  10 degrees altitude), `aerosol_why` and `aerosol_night_state` (clear and hazy, Moon up and Moon down, window
  shortened or removed). Existing keys are unchanged.
- **Not part of this phase:** measured sky data (SQM or station readings). The haze response, the 0.05 reference and
  the 0.5 tested range remain unvalidated by observation.

**Evidence in hand for the natural sky (Phase 14.1).**

- **R1 evidence, `docs/data/natural/natural-term-evidence.json`.** The 90th percentile of the absolute airglow
  deviation over 266 observed months (2004-10 to 2026-11) and 49 predicted months (2026-12 to 2030-12) of NOAA's
  monthly flux, at three slopes, with the median and the flux percentiles, reproduced byte for byte by
  `python3 scripts/natural_term_evidence.py --check`. It shows the size of the term, not that the term is right.
- **Decisions, `docs/data/natural/natural-term-decisions.json`.** One adopt or drop decision per candidate term
  under the rule of §2, the enable flags (airglow on, zodiacal light and starlight off) and the outcome of the
  Leinert 1998 search (`docs/data/natural/leinert-source.json`, both tables unavailable).
- **Regression vectors.** `natural_constants`, `natural_airglow`, `natural_hours` and `natural_why`, shared by
  Python, Dart and the website's TypeScript port. They show the implementations agree, not that the model matches the
  sky.
- **End-to-end check (plan 14.1-17, published in `docs/verdict_validation.md`).** The verdict with the natural term
  is no worse than without it on Astr's ground readings. That is non-worsening only: it does not show the term is
  right.
- **Not done:** a check of `γ`, `F_REF` or the 0.13 mag resolution against an independent measurement.

## 15. Changelog

- **1.3.3 (Phase 19, plan 19-13):** The astronomical state of a night (§9): the same model with cloud as zero,
  returned for a night with no usable weather and flagged `cloudFree`, never worded as a clear sky. Every covered night
  is rated like Home's (owner decision OQ-3). No constant, formula, threshold or vector changed, and the model strings
  stay `sky-verdict-6` and `sky-samples-1`.
- **1.3.2 (Phase 19, plan 19-10):** The verdict and the samples are available for any night (a place plus a frame
  date); Home reads the selected night's member. The Moon is read at the selected instant for the selected night and
  at the 22:00 local anchor for any other. No constant, formula, threshold or vector changed, and the model strings
  stay `sky-verdict-6` and `sky-samples-1`.
- **1.3.1 (Phase 18, plan 18-16):** Keyed hourly sky samples (§9). The verdict's hours are also exposed as a
  `SkySampleSet`: per hour, a forecast and a clear-sky baseline that share every input but the cloud, the real Sun
  and Moon altitude, the limiting magnitude and the cloud's saved time, with a labelled omission when the forecast
  has no usable cloud. No constant, formula, threshold or vector changed; the verdict key model string stays
  `sky-verdict-6` and the projection's own is `sky-samples-1`.


- **1.3 (2026-12-13):** Calibration (§2, §7, §8). The two confirmed offsets are applied behind one switch,
  `CALIBRATION_ENABLED`, shipped on in the Python reference, the Dart model and the website's TypeScript port, pinned
  to `docs/data/verdict/calibration-decisions.json` the way the natural-term enable flags are pinned. The SQM offset
  `0.3104864043054718` is a brightness factor `G` on the total brightness, so `SQM_eff` falls by that amount and the
  ratios the states are chosen from become `G (n + r) - n` and `G (n + r + b_moon) - 1`; the chart offset
  `-0.21063229299089667` moves only the reported limiting magnitude, the usable cutoff and the star-count utility. It
  is a calibration to Globe at Night reports, not a physical explanation. About 17 percent of observer report hours
  change state, and a zone 3 place now reads Starry sky and a zone 5 place Planets visible at their representative
  ratios. `astr_zone`, the zone edges, the state thresholds, the cloud thresholds and the zone release are
  unchanged. New vector keys: `calibration_constants`, `calibration_ratios`, `calibration_zone_states`,
  `calibration_hours`; the switch-off vectors are kept verbatim in
  `test/fixtures/astr_sky_model.uncalibrated.vectors.json`. The verdict key model string is `sky-verdict-6`. The
  preregistered results describe the uncalibrated model at commit `50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6`.

- **1.2 (Phase 14.1, 2026-12-12):** Natural sky (§2). The constant `1` becomes the natural term `n`, a deviation
  from the 22.0 mag/arcsec² convention that is exactly 1.0 when nothing is known, so `total = n + r + b_moon` and
  every earlier result is unchanged when the term is omitted. The one adopted term is the solar-cycle airglow,
  `δ_airglow = 10^(0.4 γ (F30 - F_REF)) - 1` with `γ = 0.0028` mag per sfu and `F_REF = 129` sfu, both unverified
  proposals between Patat 2008 and Noll 2012. The zodiacal light and the integrated starlight were evaluated and are
  dropped under D-21 because the Leinert 1998 tables could not be obtained lawfully; the model is airglow only. Every
  other candidate term is documented in "Terms evaluated in Phase 14.1" (§2), where the decision, reason and
  citation come from `docs/data/natural/natural-term-decisions.json`. `r_eq` carries `n - 1`. The zone, its dataset
  and `r` are unchanged. New section "Solar flux input" (§2): NOAA's 30-day 10.7 cm flux, refreshed after 24 hours,
  too old at 30 days, strictly validated, with a bundled predicted table as the fallback and the provenance `live`,
  `estimated` or `reference`; the "estimated" disclosure rule is `|γ (F - F_REF)| ≥ 0.13` mag. New vector keys:
  `natural_constants`, `natural_airglow`, `natural_hours`, `natural_why`. The forecast star rating and the DARKNESS
  readout stayed on the legacy code in this version; the rating was removed in Phase 19 plan 19-19. The verdict key model string is `sky-verdict-5`. **Documentation
  correction:** the 1.1 entry names `sky-verdict-3`, but the key in the code at that time was `sky-verdict-4`
  (`lib/features/dashboard/presentation/providers/sky_verdict_provider.dart`); 1.1 is left as written and this entry
  records the right history. **End-to-end result (plan 14.1-17, no model change):** the preregistered check against
  Globe at Night passed the within-1.0-mag gate (0.827) and both paired comparisons (-0.0121 mag), failed the Set A
  absolute-bias gate (0.491 mag against at most 0.30, published as a measured limit), and switched no term off;
  see `docs/verdict_validation.md`.

- **1.1 (2026-12-08):** Aerosol model (§5). AOD at 550 nm from the CAMS forecast enters moonlight through the real
  `k_V` and the stars through a limiting-magnitude loss of `1.0857 max(AOD - 0.05, 0)`; `SQM_eff` is never dimmed;
  the transparency-equivalent ratio `r_eq` carries the loss into the state ladder. Haze is a cause (§8) and
  `haze_loss` is returned. Missing AOD uses the default 0.05 and is counted and disclosed. Tested range 0.5 flags and
  never clamps. **Baseline shift:** the moonlight term moves from AOD 0 to AOD 0.05 (reference `k_V` 0.176, not 0.122,
  at sea level); with the Moon up the scattered moonlight is 1.17 to 1.34 times larger at the sampled full-Moon
  geometries (table in §5) and the moonless baseline is unchanged. US AQI is display only. New vector keys:
  `aerosol_constants`, `aerosol_loss_mag`, `sqm_from_nelm`, `extinction_k_v_aerosol`, `iac_check`, `aerosol_hours`,
  `aerosol_moon_sensitivity`, `aerosol_why`, `aerosol_night_state`. The verdict key model string is `sky-verdict-3`.

- **1.0 (2026-10-09):** First specification. Krisciunas & Schaefer moonlight model with a published anchor,
  extinction from pressure and aerosol, usable hours, best window, six states as effective zones, cause output, and
  Dart and Python references with shared vectors.
