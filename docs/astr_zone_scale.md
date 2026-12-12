# Astr Zone Scale: Specification

**Version:** 2.0 (scale).
**Status:** Adopted 2026-10-09.
**Active release:** `zr-20261210-legacy-1`, live since 2026-12-10. Manifest:
[`data/zones/releases/zr-20261210-legacy-1.json`](data/zones/releases/zr-20261210-legacy-1.json).
**Reference implementations:** `scripts/astr_zone.py` (Python), `lib/core/utils/astr_zone_scale.dart` (Dart)
**Test vectors:** `test/fixtures/astr_zone_scale.vectors.json`, run by `python3 scripts/test_astr_zone.py` and
`flutter test test/core/utils/astr_zone_scale_test.dart`

Items marked **(unverified)** were not checked against a primary source. Items marked **(proposal)** are
design choices, not measurements.

---

## 1. What a zone is

A zone is a band of **artificial sky brightness relative to the natural sky**, at the zenith, on a clear
night with a standard atmosphere and no moon.

    r = L_artificial / L_natural

- `L_natural` = 174 µcd/m², which is 22.0 mag/arcsec² by convention. [Falchi et al. (2016), *The new world atlas of artificial night sky brightness*, Table 1](https://doi.org/10.1126/sciadv.1600377).
- `L_artificial` is the zenith luminance added by artificial light (satellite radiance plus skyglow, see §6).
- `r = 0` means the model adds no artificial light. `r = 1` means artificial light equals the natural background.

A zone is a fixed property of a place: its typical clear, moonless night under the release's reference
atmosphere (§5), including the skyglow that normally reaches it. The zone has no aerosol term and no season
term. Live haze, smoke, clouds, the Moon and twilight belong to the sky verdict, not to the zone.

The scale is a doubling ladder. Each zone edge is twice the one before it, starting at `r = 0.32`.
Boundaries are **lower-inclusive**: a value on an edge belongs to the higher zone.

    zone(r) = 1                            if r < 0.32
            = 2 + floor(log2(r / 0.32))    if 0.32 <= r < 40.96
            = 9                            if r >= 40.96

Implementations compare against the edge list (below) rather than computing a logarithm, so values on an
edge never fall to the wrong side through rounding. The release stores `r` as float32 and compares it with
the float32 edges (schema-2 contract, `astrV2.boundaryPolicy`).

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
The change in total sky brightness also depends on the natural background, so the gap is smaller at the
dark end.

### Why this ladder

The upper eight Astr boundaries agree with Falchi et al. at the precision printed in Table 1. Astr uses the
exact doubling ladder, so its edges of 10.24, 20.48 and 40.96 appear as 10.2, 20.5 and 41 in the atlas.
Zone 1 combines the six atlas bands below 0.32. Falchi's pristine category is around 1% above natural. The
paper discusses winter Milky Way visibility in the yellow band (Astr Zone 4) and summer visibility in the
orange band (Astr Zone 5) under the atlas conditions.
[Falchi et al. (2016), Results and Table 1](https://doi.org/10.1126/sciadv.1600377).

| Astr zone | Lower edge `r` | Falchi Table 1, printed | Who decided |
|---|---|---|---|
| 1 | 0 | six classes: below 0.01, 0.01–0.02, 0.02–0.04, 0.04–0.08, 0.08–0.16, 0.16–0.32 | **Astr choice**: the six classes are merged for a simpler public scale |
| 2 | 0.32 | 0.32–0.64 | Falchi |
| 3 | 0.64 | 0.64–1.28 | Falchi |
| 4 | 1.28 | 1.28–2.56 | Falchi |
| 5 | 2.56 | 2.56–5.12 | Falchi |
| 6 | 5.12 | 5.12–10.2 | Falchi, printed rounded |
| 7 | 10.24 | 10.2–20.5 | Falchi, printed rounded |
| 8 | 20.48 | 20.5–41 | Falchi, printed rounded |
| 9 | 40.96 | above 41 | Falchi, printed rounded |

Nine zones, lower-inclusive edges and the exact doubling from `r = 0.32` are an **Astr choice**, not a
published classification.

Lorenz uses the same artificial-to-natural ratio with different intervals. LightPollutionMap's modelled Sky
Brightness layer is a comparison for the zenith estimate; its VIIRS layer shows upward radiance. Bortle
classes are defined by visual observing conditions across the sky. Astr does not use them.
[Lorenz, *Color Scale*](https://djlorenz.github.io/astronomy/lp/colors.html) ·
[LightPollutionMap, *Help*, questions 22–23](https://www.lightpollutionmap.info/help.html) ·
[John E. Bortle (2001), *Introducing the Bortle Dark-Sky Scale*](https://www.skyandtelescope.org/wp-content/uploads/BortleDarkSkyScale.pdf).

The [scale source record](data/zones/scale-sources.json) lists the full published intervals, Astr's mapping
and the original references.

## 2. Conversions

| From | To | Formula |
|---|---|---|
| r | SQM (mag/arcsec²) | `SQM = 22.0 - 2.5 log10(1 + r)` |
| SQM | r | `r = 10^(0.4 (22.0 - SQM)) - 1`, floored at 0 |
| r | L_art (µcd/m²) | `L_art = 174 r` |
| SQM | NELM | `NELM = 7.93 - 5 log10(10^(4.316 - SQM/5) + 1)` |

The NELM formula is an approximate conversion for reading sky-meter brightness as naked-eye limiting
magnitude. When comparing with actual SQM readings, account for the natural light recorded by the
instrument, including starlight. [Unihedron, *SQM-LE Operator’s Manual*,
equation 2.3](https://www.unihedron.com/projects/darksky/cd/SQM-LE/SQM-LE_Users_manual.pdf#page=14) · [Falchi et al. (2016), Materials and Methods](https://doi.org/10.1126/sciadv.1600377).

The zone and these conversions are not calibrated. The sky verdict applies a separate calibration to the ratio its
states are chosen from, downstream of the zone; the stored zone, the zone edges and the zone release are not
changed by it. See [the sky synthesis](astr_sky_synthesis.md#calibration).

## 3. Edge cases

| Input | Result |
|---|---|
| `r < 0` | Treated as 0, zone 1 |
| `r` is NaN | Error (`ValueError` in Python, `ArgumentError` in Dart) |
| `r = +infinity` | Zone 9 |
| `sqm >= 22.0` | `r = 0` |
| Cell absent from the release, centre **inside** the manifest's coverage | Implicit Zone 1: only `r < implicitUpperBound` (0.32) is established. Schema 2 answers `implicit: true`, `rUpperBound: 0.32` and null `radiance`, `r` and `sqm`. The legacy route answers Bortle 1, ratio 0, SQM 22.0 |
| Cell centre **outside** the manifest's coverage | Missing coverage, **never Zone 1**. Schema 2 answers `coverage: "outside"` with null `zone`, `radiance`, `r` and `sqm`. The legacy route answers 404 `outside_coverage` |
| No answer: transport failure, timeout, offline, HTTP 4xx or 5xx, Cloudflare Error 1027 | Unavailable, **never Zone 1**. See [runtime-contracts.md](runtime-contracts.md#zone-failure-semantics) |

**Coverage.** The release declares coverage as the H3 cell centre latitude in [-65, 75], inclusive
(manifest `coverage`). The rule follows the extent of the satellite composite. Outside it there is no
input, so an absent cell there says nothing about the sky.

**Absent cells.** The release builder evaluates every H3 cell at its own centre (§5). Two release checks
guard the cells it leaves out:

- `holes` flags any absent in-coverage cell with at least five stored neighbours whose minimum `r` reaches
  the next edge. Each flagged cell is recomputed by the independent station path
  (`zone_legacy_recipe.station_field`). It passes only when that path's radiance and `r` are
  float32-identical to the builder's and `r` is below 0.32. In `zr-20261210-legacy-1` the check flagged
  **2,304 cells** and all passed as verified dark: 81 have a lit pixel in their footprint and 2,223 have
  none. The per-cell list is
  [`data/zones/releases/verified-dark/zr-20261210-legacy-1.json`](data/zones/releases/verified-dark/zr-20261210-legacy-1.json)
  (SHA-256 `99bdc7f3…`).
- `perimeter` evaluates all 6,577,833 absent ring-1 neighbours of stored cells. None is at or above the
  edge (largest absent `r` 0.32 minus 1.3e-7).

## 4. Data and API names

The schema-2 answer uses the names below. The legacy route keeps its older names for installed apps, so a
rename never silently changes meaning.

**Record formats.**

| Format | Used by | Header | Record (20 bytes, sorted by H3) |
|---|---|---|---|
| ASTR v2 | `zr-20261210-legacy-1` | 16 bytes, `ASTR`, version 2, `count:u64` | `h3:u64, zone:u8, radiance:f32, r:f32, reserved:3` (little-endian) |
| ASTR v1 | The offline `/download` file kept for installed apps | 16 bytes, `ASTR`, version 1 | `h3:u64, zone:u8, radiance:f32, sqm:f32, pad:3` |

Only cells in zone 2 or above are stored. ASTR v2 is described in
[`data/zones/schema-2-contract.json`](data/zones/schema-2-contract.json) (`astrV2`).

**Answer fields.**

| Route | Field | Holds |
|---|---|---|
| Schema 2 (`/zone/{h3}?schema=2`) | `zone` | The Astr zone |
| Schema 2 | `radiance` | Release radiance in nW/cm²/sr |
| Schema 2 | `r` | The artificial-to-natural ratio as stored (float32), or null for a version 1 release |
| Schema 2 | `sqm` | `22.0 - 2.5 log10(1 + r)`, rounded to 0.01 |
| Schema 2 | `h3`, `release`, `schemaVersion`, `modelVersion`, `coverage`, `implicit`, `rUpperBound` | Identity and the coverage and implicit state |
| Legacy (`/zone/{h3}`) | `bortle` | The Astr zone (not a Bortle class) |
| Legacy | `ratio` | **The radiance** in nW/cm²/sr, not the ratio (meaning unchanged for installed apps) |
| Legacy | `sqm`, `h3` | As before |

**App names.** `ZoneData` (`lib/features/data_layer/models/zone_data.dart`) holds `astrZone`, `radiance`,
`r`, `sqm`, `implicit`, `rUpperBound` and the `release` identity. `LightPollution`
(`lib/features/dashboard/domain/entities/light_pollution.dart`) holds `visibilityIndex` (the zone),
`radiance`, `artificialRatio` (the `r` the sky verdict uses), `mpsas`, `implicit`, `rUpperBound` and
`zoneRelease`. Older code's `bortleClass` is now `astrZone`.

## 5. The live release

| Manifest field | Value |
|---|---|
| `releaseId` | `zr-20261210-legacy-1` |
| `modelVersion` | `astr-zone-legacy-ladder-1` |
| `zoneScale.id`, `maxZone`, `edges` | `astr-nine`, 9, 0.32 0.64 1.28 2.56 5.12 10.24 20.48 40.96 |
| `zoneScale.implicitUpperBound` (sparse edge) | 0.32 |
| `h3Resolution` | 8 |
| Recipe | `legacy-scatter-footprint-nearfield-v3` |
| Kernel parameters | fraction 0.06, L 20 km, d0 10 km, β 2.5, maximum radius 80 km (set by hand, not fitted) |

The release field:

    D = area-weighted mean of max(v, 0) over the native pixels whose centres lie in the H3 res-8 cell
        (the pixel holding the H3 centre when no centre lies in it), float32
    S = scatter at the coarse cell of the native pixel holding the H3 centre
    N = near-field term over that coarse cell's own 12 x 12 native block
    E = float32(D) + float32(max(S + N, 0))        release radiance, nW/cm²/sr
    r = float32((1 + 2E)^0.68 - 1)                 ratio from radiance
    zone = ladder zone of r, float32 against float32 edges
    stored only when r >= float32(0.32); otherwise omitted (implicit Zone 1 inside coverage)

- **D, direct term.** The footprint mean of the satellite radiance; each pixel is weighted by its
  spherical area.
- **S, scatter.** The skyglow kernel (§6) on stride-12 coarse blocks (about 5.55 km), periodic in
  longitude. Its centre weight is zero, so the cell's own coarse block adds nothing to S.
- **N, near-field term.** The same kernel over the native pixels of that own block, at each pixel's true
  great-circle distance from the H3 centre. No block enters both S and N.

The relation from radiance to `r` has no parameter fitted to ground data. It is the ratio implied by the
fit `SQM = 22.0 - 1.7 log10(1 + 2R)`; schema 2 derives `sqm` from `r` (§4), not from that fit.

The release's input is the **VNL 2025** masked composite, as the manifest names it:

| `sources.vnl` | Value |
|---|---|
| `name` | `VNL_npp_2025_global_vcmslcfg_v2_c202604011200.average_masked.dat.tif.gz` |
| `year` | 2025 |
| `bytes` | 340,942,192 |
| `sha256` (gz) | `55cdc85dab51a26b2806071c2efee49314d1d8bb235581df2b0a03574c95e3ab` |
| `derivedRasterSha256` (tiled raster, deterministic) | `f90938fabe23991efb8a09f108e6fe03d61d61a3fd8e2ff5c6f61a058376a29e` |

The pipeline selects the raster by its registered gz hash (`calibrate_zones.py prepare-raster
--source-sha256 …`). The determinism check converts it twice to the same derived hash
([`vnl-input-audit.json`](data/zones/vnl-input-audit.json)).

**Release identity.** 37,647,941 records, 752,958,836 bytes, SHA-256 `959407814b78…e7e284`, R2 key
`releases/zr-20261210-legacy-1/zones.bin`, etag `c35e8477a3dc888d4b280d759326968a`. Build fingerprint
`e0b289f4…`, algorithm `astr-release-builder-3`, pilot record SHA-256 `4608ab3a…`
([`build-pilot.json`](data/zones/build-pilot.json)), release-check source SHA-256 `1b42c915…`. Every check
passed: header, sorted, records, coverage (0 outside), holes (2,304 flagged, all verified dark), perimeter
(0 violations) and audit (200 cells recomputed by the station path, 0 mismatches).

**Zone histogram.** Stored records per zone. These are counts, not accuracy.

| Zone | Records |
|---|---|
| 2 | 10,683,472 |
| 3 | 9,911,014 |
| 4 | 8,675,708 |
| 5 | 4,832,353 |
| 6 | 2,168,241 |
| 7 | 1,001,142 |
| 8 | 336,276 |
| 9 | 39,735 |
| **Total** | **37,647,941** |

**Reference atmosphere.** The zone assumes a clean-air reference: aerosol optical depth 0.05 at 550 nm,
`kV` 0.175985 (manifest `referenceAtmosphere`, `matchesSkyModel: true`). This is the sky model's own
baseline (`AOD_REFERENCE` 0.05 in `scripts/astr_sky.py` and its Dart and TypeScript mirrors), so aerosol is
neither counted twice nor left out.

## 6. Skyglow in the radiance

VIIRS looks down and measures upward light, but a ground observer also sees light scattered through the
air from cities tens of kilometres away. The release adds it with a Garstang-type kernel (Garstang 1986,
PASP 98, 364; [Cinzano et al. 2001](https://ar5iv.arxiv.org/html/astro-ph/0108052)) at fraction 0.06, plus
the near-field term, evaluated at each cell centre (§5). See [skyglow_propagation.md](skyglow_propagation.md)
for the kernel and its [known limits](skyglow_propagation.md#known-limits).

## 7. Accuracy

Accuracy (measured against ground observations) and formula parity (the implementations agreeing) are
reported separately. Parity is not accuracy.

**Ground data.** Globe at Night sky-meter readings (CC BY 4.0, [data](https://globeatnight.org/maps.php)),
frozen in [`ground-snapshot.json`](data/zones/ground-snapshot.json) (SHA-256 `6591203e…`). Only readings
from 2023-01-01 to 2025-06-30 with the Sun at or below -18.5°, the Moon at or below -1°, a clear sky as
reported and aerosol optical depth at most 0.05 (Open-Meteo CAMS) are used: 277 readings at 167 stations.
Nearby stations see the same light, so stations are grouped by resolution-4 cell and the intervals are
computed over groups. Credits are in `NOTICE`. Falchi 2016 (CC BY-NC 4.0) and the Lorenz atlas are used
only for comparison; neither is used to fit a parameter, and neither is redistributed.

**Natural sky.** Each reading is compared after subtracting a natural-sky term, used for this measurement
only. The 22.0 mag/arcsec² reference of the zone definition is unchanged. The constants are provisional
(`reference-atmosphere.json` `naturalTreatment`):

- level: Kyba et al. (2015) define the historic natural sky at 21.6 magSQM/arcsec²; using it as the anchor
  at 100 solar flux units is a **(proposal)**;
- solar activity: Krisciunas et al. (2007), Fig. 5, correlate V-band brightness with lagged F10.7 annual
  averages; the same-day coefficient applied to single readings is a provisional proxy **(unverified)**;
- galaxy: readings within 20° of the galactic plane are excluded, a sample-retention **(proposal)**;
  Alarcon et al. (2021) used 40° with TESS;
- uncertainty: 0.20 mag is a sensitivity assumption, not a measured SQM uncertainty.

**Measured accuracy.** The field the release stores, at 130 stations in 84 groups, zones 1 to 6
([`fallback-nearfield-evaluation.json`](data/zones/fallback-nearfield-evaluation.json), SHA-256
`ba7eb20d…`, named in the manifest):

| Measure | Value | 95% interval (bootstrap over groups) |
|---|---|---|
| Bias (mag/arcsec²) | +0.151 | -0.036 to +0.372 |
| MAE (mag/arcsec²) | 0.508 | 0.353 to 0.713 |
| RMSE (mag/arcsec²) | 1.015 | 0.525 to 1.466 |
| Exact zone | 40.1% | 30.2% to 50.1% |
| Within one zone | 78.0% | 69.5% to 85.7% |

About four in ten stations get the exact zone, and about eight in ten are within one zone.

**Band coverage** ([`feasibility.json`](data/zones/feasibility.json)). A band is measured when it has at
least 20 stations in at least 3 regions, each region with 5 or more.

| Zones | Stations | Qualifying regions | Status |
|---|---|---|---|
| 1 to 3 | 59 | 3 | measured |
| 4 to 6 | 71 | 3 | measured |
| 7 to 9 | 37 | 1 | not validated |

The band of zones 7 to 9 is **not validated**: its 37 stations come from one qualifying region. Only North America,
Europe and Oceania have measured bands; Latin America, East Asia, South and Southeast Asia, and Africa and
the Middle East have none.

**Reference places.** [`recheck-25.json`](data/zones/recheck-25.json) gives the release's zone at the 25
reference places. No reference place has a ground station within 2 km (the nearest is 43 km), so they are
not an accuracy figure.

**Parity.** The Python, Dart, TypeScript and website vector checks all passed on 2026-12-10
([`recheck-25.json`](data/zones/recheck-25.json) `parity`): the implementations agree,
which says nothing about whether the zones are accurate.

**Untested.** Elevation, mountain screening and the satellite's blindness below 500 nm. See
[skyglow_propagation.md](skyglow_propagation.md#known-limits).

## 8. Source data

Every input and measurement behind the release is committed under [`data/zones/`](data/zones/).
