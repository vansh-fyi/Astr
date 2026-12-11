# Astr Zone Scale: Specification

**Version:** 2.0 (scale). The scale is unchanged by the Phase 14 release.
**Status:** Adopted 2026-10-09 (decision D1). Supersedes v1.0, which was marked "LOCKED" but mixed units.
**Active release:** `zr-20261210-legacy-1`, live since 2026-12-10. Manifest:
[`data/zones/releases/zr-20261210-legacy-1.json`](data/zones/releases/zr-20261210-legacy-1.json).
**Reference implementations:** `scripts/astr_zone.py` (Python), `lib/core/utils/astr_zone_scale.dart` (Dart)
**Test vectors:** `test/fixtures/astr_zone_scale.vectors.json`, run by `python3 scripts/test_astr_zone.py` and
`flutter test test/core/utils/astr_zone_scale_test.dart`

Items marked **(unverified)** were not checked against a primary source. Items marked **(proposal)** are
design choices, not measurements, and are not yet decided.

---

## 1. What a zone is

A zone is a band of **artificial sky brightness relative to the natural sky**, at the zenith, on a clear
night with a standard atmosphere and no moon.

    r = L_artificial / L_natural

- `L_natural` = 174 µcd/m², which is 22.0 mag/arcsec² by convention. [Falchi et al. (2016), *The new world atlas of artificial night sky brightness*, Table 1](https://doi.org/10.1126/sciadv.1600377).
- `L_artificial` is the zenith luminance added by artificial light (satellite radiance plus skyglow, see §6).
- `r = 0` is a natural sky. `r = 1` means artificial light equals the natural background.

A zone is a fixed property of a place: its long-term typical clear, moonless night under the release's
named reference atmosphere (§7.6), including the skyglow that normally reaches it (D-16a). The zone has no
aerosol term and no season term. Live haze, smoke, clouds, the Moon and twilight belong to the sky verdict,
not to the zone.

The scale is a doubling ladder. Each zone edge is twice the one before it, starting at `r = 0.32`.
Boundaries are **lower-inclusive**: a value on an edge belongs to the higher zone.

    zone(r) = 1                            if r < 0.32
            = 2 + floor(log2(r / 0.32))    if 0.32 <= r < 40.96
            = 9                            if r >= 40.96

Implementations compare against the edge list (below) rather than computing a logarithm, so values on an
edge never fall to the wrong side through rounding. Releases store `r` as float32 and compare it with the
float32 edges (schema-2 contract, `astrV2.boundaryPolicy`).

| Zone | r from | r to | L_art from (µcd/m²) | SQM at lower edge | NELM at lower edge |
|---|---|---|---|---|---|
| 1 | 0 | 0.32 | 0 | 22.00 | 6.62 |
| 2 | 0.32 | 0.64 | 56 | 21.70 | 6.48 |
| 3 | 0.64 | 1.28 | 111 | 21.46 | 6.37 |
| 4 | 1.28 | 2.56 | 223 | 21.11 | 6.17 |
| 5 | 2.56 | 5.12 | 445 | 20.62 | 5.89 |
| 6 | 5.12 | 10.24 | 891 | 20.03 | 5.52 |
| 7 | 10.24 | 20.48 | 1782 | 19.37 | 5.05 |
| 8 | 20.48 | 40.96 | 3564 | 18.67 | 4.51 |
| 9 | 40.96 | none | 7127 | 17.94 | 3.92 |

SQM and NELM are derived (§2). Doubling the artificial component changes its magnitude by 0.753.
The change in total sky brightness also depends on the natural background.

### Why this ladder

The eight boundaries from `r = 0.32` agree with the published class boundaries at the precision of
Table 1. Astr uses exact doubling, so 10.24, 20.48 and 40.96 correspond to the printed 10.2, 20.5 and
41. As an Astr choice, Zone 1 combines the six atlas bands below 0.32 to keep the darkest end of the scale easy to read. Falchi's pristine category is around
1% above natural. The paper discusses winter Milky Way visibility in the yellow band (current
Astr Zone 4) and summer visibility in the orange band (current Astr Zone 5) under the atlas conditions.
[Falchi et al. (2016), Results and Table 1](https://doi.org/10.1126/sciadv.1600377).

Lorenz expresses artificial zenith brightness as the same ratio to a natural reference and uses
different bins. LightPollutionMap's modelled Sky Brightness layer is a comparison for the zenith
estimate. Its VIIRS layer shows upward radiance. Bortle classes are defined by visual observing
conditions across the sky. Astr does not use them. [Lorenz, *Color Scale*](https://djlorenz.github.io/astronomy/lp/colors.html) ·
[LightPollutionMap, *Help*, questions 22–23](https://www.lightpollutionmap.info/help.html) ·
[John E. Bortle (2001), *Introducing the Bortle Dark-Sky Scale*](https://www.skyandtelescope.org/wp-content/uploads/BortleDarkSkyScale.pdf).

The [scale source record](data/zones/scale-sources.json) lists the full published intervals, Astr's mapping and the original references.

### Ten-zone proposal (not adopted)

Split the current Zone 1 at `r = 0.08`. Falchi's 8% boundary is an approximate astronomical
light-pollution threshold. The choice to use that boundary for an Astr zone is a **(proposal)**.
[Falchi et al. (2016), Results and Table 1](https://doi.org/10.1126/sciadv.1600377).

| Proposed zone | Artificial-to-natural ratio | Equivalent total zenith brightness |
|---|---|---|
| 1 | `0 ≤ r < 0.08` | 21.92–22.00 mag/arcsec² |
| 2 | `0.08 ≤ r < 0.32` | 21.70–21.92 mag/arcsec² |
| 3–10 | `r ≥ 0.32` | Current zones 2–9 with the same brightness boundaries |

Under the fixed reference, 8% added light is about 0.08 mag/arcsec² brighter than the natural sky.

**Result (Phase 14):** the active release uses the nine-zone profile `astr-nine`. The ten-zone profile
`astr-ten` (model `astr-zone-calibrated-10-1`) needs calibrated adoption, a held-out pass of the 8% boundary
and an approved pilot (schema-2 contract, `activationGate`). None of these happened. The recorded reasons
for nine (`calibration-report.json` `scaleDecision.decisionReasons`) are:

- the calibrated chain did not meet the adoption gate (§7.4);
- the 8% boundary had too few independent groups per side and too few regions with support on both sides
  (0 groups below, 0 above, 18 ambiguous after the natural-sky treatment);
- sensitivity, specificity and their lower confidence bound could not be computed;
- the dark edge did not pass every natural-sky sensitivity scenario.

So an absent cell only establishes `r < 0.32` within coverage. Nothing in the release distinguishes
`r < 0.08` from `0.08 ≤ r < 0.32`.

## 2. Conversions

| From | To | Formula |
|---|---|---|
| r | SQM (mag/arcsec²) | `SQM = 22.0 - 2.5 log10(1 + r)` |
| SQM | r | `r = 10^(0.4 (22.0 - SQM)) - 1`, floored at 0 |
| r | L_art (µcd/m²) | `L_art = 174 r` |
| SQM | NELM | `NELM = 7.93 - 5 log10(10^(4.316 - SQM/5) + 1)` |

The NELM formula is an approximate conversion for interpreting sky-meter brightness in terms
of naked-eye limiting magnitude. When comparing with actual SQM readings, account for the natural
light recorded by the instrument, including starlight. [Unihedron, *SQM-LE Operator’s Manual*,
equation 2.3](https://www.unihedron.com/projects/darksky/cd/SQM-LE/SQM-LE_Users_manual.pdf#page=14) · [Falchi et al. (2016), Materials and Methods](https://doi.org/10.1126/sciadv.1600377).

## 3. Edge cases

| Input | Result |
|---|---|
| `r < 0` | Treated as 0, zone 1 |
| `r` is NaN | Error (`ValueError` in Python, `ArgumentError` in Dart) |
| `r = +infinity` | Zone 9 |
| `sqm >= 22.0` | `r = 0` |
| Cell absent from the release, centre **inside** the manifest's coverage | Implicit Zone 1: only `r < implicitUpperBound` (0.32) is established. Schema 2 answers `implicit: true`, `rUpperBound: 0.32` and null `radiance`, `r` and `sqm`. The legacy route answers Bortle 1, ratio 0, SQM 22.0 |
| Cell centre **outside** the manifest's coverage | Missing coverage, **never Zone 1**. Schema 2 answers `coverage: "outside"` with null `zone`, `radiance`, `r` and `sqm`. The legacy route answers 404 `outside_coverage` |
| No answer: transport failure, timeout, offline, HTTP 4xx or 5xx, Cloudflare Error 1027 | Unavailable, **never Zone 1** (D-13). See [runtime-contracts.md](runtime-contracts.md#zone-failure-semantics) |

**Coverage.** Both releases declare coverage as the H3 cell centre latitude in [-65, 75], inclusive
(manifest `coverage`). The rule follows the VNL raster's extent. Outside it there is no input, so an absent
cell there says nothing about the sky.

**Sampling holes (D-13).** The legacy pipeline stored the maximum over the pixel centres that fell in a cell.
A cell with no pixel centre could be left absent next to lit cells. The release builder evaluates every H3
cell at its own centre (§5), so no cell depends on a pixel centre landing in it. The release check `holes`
still flags any absent in-coverage cell with at least five stored neighbours whose minimum `r` reaches the
next edge. In `zr-20261210-legacy-1` it flagged **2,304 cells**. Each was recomputed by the independent
station path (`zone_legacy_recipe.station_field`). Each passed only because that path's radiance and `r` are
float32-identical to the builder's tile path and `r` is below the 0.32 sparse edge (owner ruling, 2026-12-10:
"Verify independently, then publish"). 81 of the 2,304 have a lit pixel in their footprint and 2,223 have none.
The per-cell list is
[`data/zones/releases/verified-dark/zr-20261210-legacy-1.json`](data/zones/releases/verified-dark/zr-20261210-legacy-1.json)
(SHA-256 `99bdc7f3…`). The `perimeter` check evaluated all 6,577,833 absent ring-1 neighbours of stored cells
and found none at or above the edge (largest absent `r` 0.32 minus 1.3e-7).

## 4. Data and API names

The rename ships with schema 2 (D-11). The legacy route keeps its old names for installed apps, so a rename
never silently changes meaning.

**Record formats.**

| Format | Used by | Header | Record (20 bytes, sorted by H3) |
|---|---|---|---|
| ASTR v1 | `legacy-unversioned` and the offline `/download` | 16 bytes, `ASTR`, version 1 | `h3:u64, zone:u8, radiance:f32, sqm:f32, pad:3` |
| ASTR v2 | `zr-20261210-legacy-1` | 16 bytes, `ASTR`, version 2, `count:u64` | `h3:u64, zone:u8, radiance:f32, r:f32, reserved:3` (little-endian) |

Only cells in zone 2 or above are stored. ASTR v2 is described in
[`data/zones/schema-2-contract.json`](data/zones/schema-2-contract.json) (`astrV2`).

**Answer fields.**

| Route | Field | Holds |
|---|---|---|
| Schema 2 (`/zone/{h3}?schema=2`) | `zone` | The Astr zone |
| Schema 2 | `radiance` | Release radiance in nW/cm²/sr |
| Schema 2 | `r` | The artificial-to-natural ratio as stored (float32), or null for a v1 release |
| Schema 2 | `sqm` | `22.0 - 2.5 log10(1 + r)`, rounded to 0.01 |
| Schema 2 | `h3`, `release`, `schemaVersion`, `modelVersion`, `coverage`, `implicit`, `rUpperBound` | Identity and the coverage and implicit state |
| Legacy (`/zone/{h3}`) | `bortle` | The Astr zone (not a Bortle class) |
| Legacy | `ratio` | **The radiance** in nW/cm²/sr, not the ratio (unchanged meaning, D-11) |
| Legacy | `sqm`, `h3` | As before |

**App names.** `ZoneData` (`lib/features/data_layer/models/zone_data.dart`) holds `astrZone`, `radiance`,
`r`, `sqm`, `implicit`, `rUpperBound` and the `release` identity. `LightPollution`
(`lib/features/dashboard/domain/entities/light_pollution.dart`) holds `visibilityIndex` (the zone),
`radiance`, `artificialRatio` (the `r` the sky verdict uses), `mpsas`, `implicit`, `rUpperBound` and
`zoneRelease`. Older code's `bortleClass` is now `astrZone`.

## 5. Pipeline chains

### 5.1 The active release: legacy ladder (the D-04 fallback)

The calibrated chain was not adopted (§7.4), so `zr-20261210-legacy-1` uses the legacy chain classified with
the ladder:

| Manifest field | Value |
|---|---|
| `modelVersion` | `astr-zone-legacy-ladder-1` |
| `zoneScale.id`, `maxZone`, `edges` | `astr-nine`, 9, 0.32 0.64 1.28 2.56 5.12 10.24 20.48 40.96 |
| `zoneScale.implicitUpperBound` (sparse edge) | 0.32 |
| `calibration.chain`, `calibration.adopted` | `legacy-ladder`, false |
| Recipe (calibration report `adoption.recipe`) | `legacy-scatter-footprint-nearfield-v3` |
| Kernel parameters | fraction 0.06, L 20 km, d0 10 km, β 2.5, maximum radius 80 km (not fitted) |

The release field, as built and measured (preregistration version 2 `fallbackRecipe`):

    D = area-weighted mean of max(v, 0) over the native pixels whose centres lie in the H3 res-8 cell
        (the pixel holding the H3 centre when no centre lies in it), float32
    S = production scatter at the coarse cell of the native pixel holding the H3 centre
    N = near-field term over that coarse cell's own 12 x 12 native block
    E = float32(D) + float32(max(S + N, 0))        release radiance, nW/cm²/sr
    r = float32((1 + 2E)^0.68 - 1)                 legacy ratio from radiance
    zone = ladder zone of r, float32 against float32 edges
    stored only when r >= float32(0.32); otherwise omitted (implicit Zone 1 inside coverage)

- **D, footprint-mean direct term.** Each pixel is weighted by its spherical area. This replaces the legacy
  maximum over pixel centres.
- **S, production scatter.** The legacy kernel on stride-12 coarse blocks (about 5.55 km), periodic in
  longitude. Its centre weight is zero, so the cell's own coarse block adds nothing to S.
- **N, near-field term.** The same kernel over the native pixels of that own block, at each pixel's true
  great-circle distance from the H3 centre. No block enters both S and N.
- The legacy chain has no fitted parameter. Its SQM fit, `22.0 - 1.7 log10(1 + 2R)`, is not used by the
  release: schema 2 derives `sqm` from `r` (§4).

The release's input is the **VNL 2025** masked composite, as the manifest names it:

| `sources.vnl` | Value |
|---|---|
| `name` | `VNL_npp_2025_global_vcmslcfg_v2_c202604011200.average_masked.dat.tif.gz` |
| `year` | 2025 |
| `bytes` | 340,942,192 |
| `sha256` (gz) | `55cdc85dab51a26b2806071c2efee49314d1d8bb235581df2b0a03574c95e3ab` |
| `derivedRasterSha256` (tiled raster, deterministic) | `f90938fabe23991efb8a09f108e6fe03d61d61a3fd8e2ff5c6f61a058376a29e` |

The pipeline selects the raster by its registered gz hash (`calibrate_zones.py prepare-raster
--source-sha256 …`). The determinism check converted it twice to the same derived hash
([`vnl-input-audit.json`](data/zones/vnl-input-audit.json)). The previous release, `legacy-unversioned`,
records its own source in its manifest,
[`data/zones/releases/legacy-unversioned.json`](data/zones/releases/legacy-unversioned.json).

**Release identity.** 37,647,941 records, 752,958,836 bytes, SHA-256 `959407814b78…e7e284`, R2 key
`releases/zr-20261210-legacy-1/zones.bin`, etag `c35e8477a3dc888d4b280d759326968a`. Build fingerprint
`e0b289f4…`, algorithm `astr-release-builder-3`, pilot record SHA-256 `4608ab3a…`
([`build-pilot.json`](data/zones/build-pilot.json)), release-check source SHA-256 `1b42c915…`. Every check
passed: header, sorted, records, coverage (0 outside), holes (2,304 flagged, all verified dark), perimeter
(0 violations) and audit (200 cells recomputed by the station path, 0 mismatches).

**Zone histogram against the previous release.** These are record counts, not accuracy. The two releases
differ in field, classification and input, so the change is not attributed to any one of them.

| Zone | `zr-20261210-legacy-1` | `legacy-unversioned` | Change |
|---|---|---|---|
| 2 | 10,683,472 | 8,202,608 | +2,480,864 |
| 3 | 9,911,014 | 8,293,687 | +1,617,327 |
| 4 | 8,675,708 | 12,642,073 | -3,966,365 |
| 5 | 4,832,353 | 5,391,071 | -558,718 |
| 6 | 2,168,241 | 1,649,166 | +519,075 |
| 7 | 1,001,142 | 962,315 | +38,827 |
| 8 | 336,276 | 336,408 | -132 |
| 9 | 39,735 | 51,209 | -11,474 |
| **Records** | **37,647,941** | **37,528,537** | **+119,404** |

### 5.2 The previous release: legacy thresholds (historical)

`legacy-unversioned` (model `astr-zone-legacy-thresholds-2`, ASTR v1) was built by `apply_skyglow.py`. Its
radiance `R` is the pixel value plus modelled skyglow, kept as the maximum over the pixel centres in a cell.
Its zone comes from radiance thresholds, and its SQM from a fit:

    zone thresholds (R):   0.25  0.5  1  3  9  20  50  125   (zones 2 to 9)
    SQM = 22.0 - 1.7 log10(1 + 2R)      (clamped to 16..22)
    implied r = (1 + 2R)^0.68 - 1

It stays bundled and stored in R2 as the rollback target and as the source of the ASTR v1 offline download.

**Impact of the ladder on `legacy-unversioned`.** Computed on all 37,528,537 of its stored cells (radiance to
implied r to ladder zone, compared with the stored zone). This measures only how the definition changes the
classification of that release. It is not accuracy.

- **86.4% of cells keep their zone. 13.6% (5,115,892 cells) move by exactly one zone.** None moves by more.
- 2,059,079 cells move up and 3,056,813 move down.

| Zone boundary | Legacy threshold R | Ladder edge as R | Band that changes |
|---|---|---|---|
| 2 | 0.25 | 0.252 | 0.25 to 0.252 |
| 3 | 0.50 | 0.535 | 0.50 to 0.535 |
| 4 | 1.0 | 1.18 | 1.0 to 1.18 |
| 5 | 3.0 | 2.74 | 2.74 to 3.0 |
| 6 | 9.0 | 6.68 | 6.68 to 9.0 |
| 7 | 20 | 17.0 | 17.0 to 20 |
| 8 | 50 | 45.0 | 45.0 to 50 |
| 9 | 125 | 121 | 121 to 125 |

| Stored zone | Cells | Ladder zone |
|---|---|---|
| 2 | 8,202,608 | 110,553 move to 1, rest stay |
| 3 | 8,293,687 | 739,944 move to 2, rest stay |
| 4 | 12,642,073 | 2,206,316 move to 3, 767,996 move to 5, rest stay |
| 5 | 5,391,071 | 958,694 move to 6, rest stay |
| 6 | 1,649,166 | 252,612 move to 7, rest stay |
| 7 | 962,315 | 75,916 move to 8, rest stay |
| 8 | 336,408 | 3,861 move to 9, rest stay |
| 9 | 51,209 | all stay |

### 5.3 The calibrated chain (measured, not adopted)

    L_art = k * sum over annuli of exp(-d/L) / (1 + (d/d0)^beta) * S_annulus
    r = L_art / 174,  zone = zone(r)

Only `k` is free. L 100 km, d0 1 km and β 2 are fixed by the preregistration, and the radius (80 or 195 km)
is chosen by inner folds. The final refit on all validatable groups gave `k` 0.0635 at 195 km. It failed
the adoption rule (§7.4), so no release uses it and model `astr-zone-calibrated-1` is not active.

## 6. Skyglow in the radiance

VIIRS looks down and measures upward light, but a ground observer sees light scattered through the air from
cities tens of kilometres away. Both releases add that with the legacy Garstang-type kernel
(Garstang 1986, PASP 98, 364; [Cinzano et al. 2001](https://ar5iv.arxiv.org/html/astro-ph/0108052)) at the
production parameters (fraction 0.06). The active release adds the near-field term and evaluates at the
cell centre (§5.1). See [skyglow_propagation.md](skyglow_propagation.md) for the kernel and the measured
results of each known model issue (D-06).

## 7. Calibration and validation: the executed protocol

Phase 14 ran the protocol below. Every artifact is committed under `docs/data/zones/` and named by
SHA-256 in the release manifest or in the calibration report. Accuracy (measured against ground
observations) and formula parity (the Python, Dart and TypeScript implementations agreeing) are reported
separately (D-09). Parity is not accuracy.

### 7.1 Ground data and attribution

- Ground truth is Globe at Night SQM readings (CC BY 4.0, [data](https://globeatnight.org/maps.php)), frozen
  in [`ground-snapshot.json`](data/zones/ground-snapshot.json) (SHA-256 `6591203e…`) with the treated readings
  in `ground-treated.csv` (`5f6b4819…`). Credits are in `NOTICE`.
- Only readings from 2023-01-01 to 2025-06-30 with the Sun at or below -18.5°, the Moon at or below -1° and
  a clear sky as reported. A clean-air screen keeps readings with AOD550 at most 0.05 (Open-Meteo CAMS):
  277 readings at 167 stations were kept.
- Falchi 2016 (CC BY-NC 4.0) and the Lorenz atlas are **comparison references only**. Neither is used to fit
  a parameter, and neither is redistributed.

### 7.2 Preregistration

- [`preregistration.json`](data/zones/preregistration.json), **version 2**, frozen at commit
  `99b4385d5aee6865545be7a50b4f8cb022aad288` before the 2025 candidate ran. It supersedes version 1, commit
  `a9e20de71ace489a10f02cf104ed2395b1c04d05`. Version 1's result is archived unchanged as lineage:
  `docs/data/zones/calibration-report-2024.json`, SHA-256
  `651fcb5d03458c84e8b4c444c50b16c9ff9bd79c686478b77cb6e6cfff1163d6` (not adopted). No figure from it is
  used here.
- **Forced changes** (`forcedChanges`), all following the owner's switch of the release input to the 2025
  VNL composite (2026-12-09 #1, D-02):
  - `inputs.vnlGzipSha256`, `inputs.vnlDerivedSha256`, `inputs.vnlSource`: pin the 2025 gz file, its tiled
    raster and its name, size and year;
  - `window.rasterYear`, `window.sensitivity`: the raster-year slice is readings dated 2025, the composite's
    year. The SQM window itself is unchanged;
  - `window.reportOnlySlices`: version 1's gating slice is still reported but never gates;
  - `adoptionRule.referenceGate`: only the slice clause changes;
  - `comparatorProtocol.layers[0..1].vintageMismatch`: name the pinned VNL year.
- **Owner-decided changes** (`ownerDecidedChanges`): `fallbackRecipe` states the fallback field exactly
  before the 2025 round. It adds the near-field term (2026-12-09 #2) and keeps the footprint-mean direct
  term (2026-12-09 #3).

### 7.3 Feasibility and baseline

- [`feasibility.json`](data/zones/feasibility.json): 167 stations, 107 independent groups, all from Globe at
  Night SQM. Bands 1–3 (59 stations, 3 regions) and 4–6 (71, 3 regions) are validatable. **Band 7–9 is not
  validated** (37 stations, 1 qualifying region). Only North America, Europe and Oceania have validatable
  bands; Latin America, East Asia, South and Southeast Asia, and Africa and the Middle East have none.
- [`legacy-baseline.json`](data/zones/legacy-baseline.json): the shipped legacy release on the same stations,
  and the measured between-night scatter at 20 repeat stations (median 0.13 mag).

### 7.4 Held-out result and adoption verdict

[`calibration-report.json`](data/zones/calibration-report.json) (SHA-256 `752a98de…`), leave-one-region-out,
resolution-4 groups, pooled out-of-fold predictions on 130 held-out stations in 84 groups (bands 1–6).

| Chain | Bias (mag) | MAE | RMSE | Exact zone | Within one zone |
|---|---|---|---|---|---|
| Calibrated candidate | +0.149 | 0.450 | 0.999 | 46.9% | 81.4% |
| Shipped legacy release (same stations) | +0.087 | 0.537 | 1.013 | 36.2% | 71.1% |

**Verdict: not adopted.** The candidate failed all three conditions: absolute bias (target at most 0.10),
RMSE (target at most 0.30) and the improvement margin (required 0.101 mag, the greater of 0.05 mag and 10%
of the legacy RMSE; achieved 0.014). The release therefore uses the D-04 fallback (§5.1). The 0.10 and 0.30
targets were set before the candidate ran. The measured scatter of the ground data is 0.13 mag, and the
0.20 mag natural-term envelope is a sensitivity assumption, not a measurement.

### 7.5 Measured limits of the release field

[`fallback-nearfield-evaluation.json`](data/zones/fallback-nearfield-evaluation.json) (SHA-256 `ba7eb20d…`,
named in the manifest) measures the field the release stores (step F8) on the same 130 held-out stations,
84 groups, on the 2025 input:

| Measure | Value | 95% group bootstrap |
|---|---|---|
| Bias | +0.151 mag/arcsec² | -0.036 to +0.372 |
| MAE | 0.508 | 0.353 to 0.713 |
| RMSE | 1.015 | 0.525 to 1.466 |
| Exact zone | 40.1% | 30.2% to 50.1% |
| Within one zone | 78.0% | 69.5% to 85.7% |

These are the release's limits. They do not meet the 0.10 bias and 0.30 RMSE targets, and band 7–9 is not
validated. They replace the shipped-field numbers, which describe a different field.

**Step decomposition** (held-out 130; each step changes one thing, measured on the 2025 input):

| Step | Change | Bias | RMSE | Exact | Within one | Step effect |
|---|---|---|---|---|---|---|
| F0 | Shipped `legacy-unversioned` field, as served | +0.087 | 1.013 | 36.2% | 71.1% | Start point |
| F1 | Implementation | not run | | | | Owner removed the earlier input, 2026-12-10 |
| F2 | Centre sampling on the 2025 input | +0.135 | 1.020 | 36.6% | 78.0% | Not attributable (see below) |
| F3 | Builder numerics | +0.135 | 1.020 | 36.6% | 78.0% | None |
| F4 | Footprint-mean direct term | +0.139 | 1.017 | 41.1% | 79.8% | RMSE -0.003, exact +4.6 points |
| F5 | Input year | not run | | | | Owner removed the earlier input, 2026-12-10 |
| F6 | Near-field term | +0.129 | 1.013 | 40.1% | 78.0% | Bias -0.011, RMSE -0.003, exact -1.0 point, 7 of 130 zones change |
| F7 | float32 `r` | +0.129 | 1.013 | 40.1% | 78.0% | None |
| F8 | Sparse omission (the release field) | +0.151 | 1.015 | 40.1% | 78.0% | Bias +0.022, RMSE +0.001 |

**Preregistration deviation.** Version 2 says the field is "Measured … in steps F0 to F8. The input-year
change (F5) and the near-field term (F6) are separate steps." F1 and F5 were **not run**: both need the
earlier input, which the owner removed on 2026-12-10 ("Drop the 2024 map entirely"). The preregistration
itself is unchanged. Because of this, the change from F0 to F2 combines implementation, input year and
centre sampling and cannot be split. Steps F2 to F8 are each measured on the 2025 input
(`preregistrationDeviation`).

### 7.6 Reference atmosphere and natural sky

- **Reference atmosphere (D-18).** The manifest names "Phase 13 clean-air reference, AOD550 0.05", with
  `kV` 0.175985 and `matchesSkyModel: true`. This is the sky model's own baseline (`AOD_REFERENCE` 0.05 in
  `scripts/astr_sky.py` and its Dart and TypeScript mirrors), so aerosol is neither counted twice nor left
  out. [`reference-atmosphere.json`](data/zones/reference-atmosphere.json) was written before the held-out
  run and records sample support as pending. The held-out check in the calibration report
  (`heldOut.referenceSensitivity`) then found every wider cutoff (AOD ≤ 0.08, ≤ 0.10) and the 2025-dated
  slice within ±0.10 mag of the primary screen ("supported").
- **Natural sky (D-17).** Each reading is compared after subtracting a cited natural-sky term, used for
  validation only. The 22.0 mag/arcsec² reference of the zone definition is unchanged. Constants
  (`reference-atmosphere.json` `naturalTreatment`, all provisional):
  - level: Kyba et al. (2015) define the historic natural sky at 21.6 magSQM/arcsec²; using it as the anchor
    at 100 SFU is a **(proposal)**;
  - solar activity: Krisciunas et al. (2007), Fig. 5, correlate V-band brightness with lagged F10.7 annual
    averages; the same-day coefficient applied to single readings is a provisional proxy **(unverified)**;
  - galaxy: readings within 20° of the galactic plane are excluded, a sample-retention **(proposal)**;
    Alarcon et al. (2021) used 40° with TESS;
  - uncertainty: 0.20 mag is a sensitivity assumption from the CTIO and Paranal V-band spread, not a
    measured SQM uncertainty.
- **Phase 14.1 handoff.** The fixed baseline Phase 14.1 builds on is this release
  (`zr-20261210-legacy-1`) with this reference atmosphere (AOD550 0.05, `kV` 0.175985). Phase 14.1 reuses the
  natural-sky treatment above for the live sky state; it does not change the zone.

### 7.7 The 25-place recheck and failure tags

- [`recheck-25.json`](data/zones/recheck-25.json) (SHA-256 `292b0537…`) reads both releases at the 25
  reference places. **No reference place has a kept ground station within 2 km** (the nearest is 43 km), so
  there is **no accuracy figure** for the 25 places. 24 are atlas-only and 1 (McMurdo) has no data. Their
  agreement with the Lorenz atlas is a comparison with model output, not a measurement.
- [`failure-investigation.json`](data/zones/failure-investigation.json): Singapore is fixed (coordinate
  placement). Reykjavik and Ushuaia remain limits tagged "cause unconfirmed". All 64 stations in the
  calibration report's `failingStations` are tagged "cause unconfirmed": the measurements do not isolate a
  cause.
- **Formula parity** (recheck `parity`): the Python, Dart, TypeScript and website vector checks all passed
  on 2026-12-10. This shows the implementations agree. It is not accuracy.

### 7.8 Known model issues

Their measured status is in [skyglow_propagation.md](skyglow_propagation.md#known-model-issues-d-06).
Elevation, mountain screening and the VIIRS blindness below 500 nm remain **untested**.

## 8. Changelog

- **2026-12-11 (Phase 14, plan 14-19):** Documented the active release `zr-20261210-legacy-1` (VNL 2025,
  legacy ladder with the near-field field, nine zones) and the executed protocol: preregistration version 2
  (`99b4385`), the not-adopted verdict, the release's measured limits, the not-run steps F1 and F5, the
  verified-dark holes and the 25-place recheck. Edge cases now separate implicit Zone 1 inside coverage from
  missing coverage, and §4 records the schema-2 names. The scale itself is unchanged.
- **2026-12-09 (Phase 14, D-01):** Verified the nine-zone boundaries against Falchi Table 1 and recorded
  the 8% split as a proposal. The implemented edges are unchanged.
- **2.0 (2026-10-09):** Zones defined on the artificial/natural ratio as a doubling ladder from 0.32. Natural
  luminance corrected to 174 µcd/m² and given its correct unit. Test vectors and Dart and Python references
  added. Calibration and validation protocol added. SQM and NELM become derived quantities.
- **1.0:** Defined `LPI = radiance / 0.171` with a factor of 2.5 per zone from 0.05. It applied a luminance
  constant (mcd/m²) to a radiance (nW/cm²/sr), so its edges did not match the production data.
