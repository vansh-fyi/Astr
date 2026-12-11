# Skyglow Propagation Model

> Updated 2026-12-11 (Phase 14, plan 14-19). The active release `zr-20261210-legacy-1` uses the **production
> legacy kernel** below, because the calibrated kernel was not adopted (D-04 fallback). The release adds a
> near-field term and evaluates each cell at its centre. The zone definition is in
> [astr_zone_scale.md](astr_zone_scale.md); its measured accuracy is §7 there.

How the Astr app accounts for atmospheric light scatter from nearby cities.

Items marked **(unverified)** were not checked against a primary source or not re-measured. Items marked
**(proposal)** are design choices, not measurements.

## The Problem

Satellite sensors (VIIRS) look **down** and measure light emitted **upward**. But a stargazer on the ground looks **up** and sees light scattered **through the atmosphere** from cities tens of kilometers away. This scattered light — called **skyglow** — is the dominant source of light pollution at dark-sky sites near urban areas.

**Example:** Bhadraj Temple (30 km from Dehradun) has zero detectable upward light, but a ground observer sees Dehradun's light dome, making it Zone 3–4 instead of Zone 1 **(unverified; not re-measured for the active release)**.

## The Model

We use a **Garstang-inspired atmospheric scattering kernel** applied to the VNL radiance grid.

### Scatter Formula

For a source pixel with radiance `R` at distance `d` km, the skyglow contribution at the observer is:

```
scatter(d) = R × F × exp(-d / L) / (1 + (d / d₀)^β)
```

| Parameter | Production value | Physical meaning |
|-----------|-------|------------------|
| `F` (fraction) | 0.06 | Share of upward light that scatters toward the observer |
| `L` (scale) | 20 km | Exponential attenuation length (Rayleigh + Mie) |
| `d₀` (reference) | 10 km | Power-law transition distance |
| `β` (power) | 2.5 | Combined geometric + atmospheric decay |
| Max radius | 80 km | Kernel truncated beyond this |

These are the production parameters. They were set by hand in Phase 2 and are **not fitted**: they are the
kernel of the D-04 fallback recipe `legacy-scatter-footprint-nearfield-v3` (preregistration version 2,
`fallbackRecipe.parameters`; calibration report `adoption.parameters`).

**The old 0.12 default (historical).** `scripts/apply_skyglow.py` still defaults to `--fraction 0.12`, the
value of the first build. The production data was retuned to 0.06 in Phase 2. The release builder does not
run `apply_skyglow.py`: `scripts/zone_legacy_recipe.py` reimplements the production recipe, and the builder
takes the recipe id and its parameters (fraction 0.06) from the calibration report's `adoption` block.

### Contribution of one lit pixel at key distances

The kernel gives each source pixel a weight `k(d) = F exp(-d/L) / (1 + (d/d0)^β)`. The skyglow at the observer is
the sum over all lit pixels within 80 km of `R_i k(d_i)`. For a single pixel with radiance 40 nW/cm²/sr and
the production fraction F = 0.06:

| Distance | k(d) | Contribution (nW/cm²/sr) |
|---|---|---|
| 5 km | 0.0397 | 1.59 |
| 10 km | 0.0182 | 0.73 |
| 20 km | 0.00332 | 0.133 |
| 30 km | 0.00081 | 0.032 |
| 50 km | 0.00009 | 0.0035 |
| 80 km | 0.00001 | 0.0002 |

A city is many such pixels, so its skyglow is far larger than one pixel's.

### The calibrated kernel (measured, not adopted)

The calibration (D-03) fitted a Falchi/Cinzano-type truncated kernel with one free parameter, `k`, and fixed
L 100 km, d0 1 km, β 2, at 80 or 195 km chosen by inner folds. The final refit gave `k` 0.0635 at 195 km.
On the 130 held-out stations it reached bias +0.149 and RMSE 0.999 mag/arcsec², which failed the absolute
bias, RMSE and improvement-margin conditions. No release uses it. See
[`calibration-report.json`](data/zones/calibration-report.json) and
[astr_zone_scale.md §7.4](astr_zone_scale.md#74-held-out-result-and-adoption-verdict).

## Implementation in the active release

`scripts/build_zone_release.py` builds `zr-20261210-legacy-1` from the **VNL 2025** masked composite
(`VNL_npp_2025_global_vcmslcfg_v2_c202604011200.average_masked.dat.tif.gz`, gz SHA-256 `55cdc85d…`, tiled raster
SHA-256 `f90938fa…`). The field at each H3 resolution-8 cell is:

```
D = footprint-mean direct term (area-weighted mean of max(v, 0) over the native pixels whose centres
    lie in the cell; the pixel holding the centre when none does), float32
S = production scatter at the coarse cell of the native pixel holding the H3 centre
N = near-field term over that coarse cell's own 12 x 12 native block
E = float32(D) + float32(max(S + N, 0))          radiance stored in the release
r = float32((1 + 2E)^0.68 - 1)                   stored; the cell is omitted when r < float32(0.32)
```

1. **Coarse grid.** float64 means of `max(v, 0)` over aligned 12×12 native blocks (about 5.55 km), in a fixed
   summation order. The grid is 7,200 × 2,800 coarse cells and is periodic in longitude.
2. **Scatter S.** float64 direct correlation of the coarse grid with the float32 production kernel (radius 15
   coarse cells, 80 km). The kernel's centre weight is zero (distances below 0.5 km are excluded), so a
   cell's own coarse block adds nothing to S.
3. **Near field N.** `N = (1 / 144) × Σ K(d_p) × max(v_p, 0)` over the native pixels `p` of that own block,
   where `d_p` is the great-circle distance on the authalic sphere from the H3 centre to the pixel centre,
   evaluated with no 0.5 km exclusion and no truncation. No block enters both S and N.
4. **Store.** Cells with `r` at or above float32(0.32) are written as ASTR v2 records
   (`h3, zone, radiance, r`). Every release check must pass before publication (see
   [astr_zone_scale.md §3](astr_zone_scale.md#3-edge-cases)).

The ratio still uses the legacy relation `(1 + 2E)^0.68 - 1`, because the calibrated `k` was not adopted.

## Known model issues (D-06)

Each issue found by reading the legacy code, with its Phase 14 result. Sources: calibration report `d06`,
preregistration version 2 `fallbackRecipe`, and
[`fallback-nearfield-evaluation.json`](data/zones/fallback-nearfield-evaluation.json).

| Issue | Status | Result |
|---|---|---|
| **Maximum radius** (80 km against Falchi's 195 km) | Tested | In the calibrated candidate, the inner folds chose 195 km in 4 regions and 80 km in 2. The candidate was not adopted, so the release keeps the production 80 km. Its effect on the release field was not measured separately. |
| **Self-scatter inside the cell's own coarse block** | Fixed in the release, measured | The production kernel gives the own block zero weight. The release adds the near-field term N (step F6). At the 167 scored stations N has median 0.046 and maximum 3.62 nW/cm²/sr and is positive at 136. On the 130 held-out stations, adding it changed bias by -0.011 and RMSE by -0.003 mag/arcsec², exact-zone share by -1.0 point and within-one share by -1.8 points, and changed 7 of 130 zones (11 of 167), none across the sparse edge. |
| **True distances and latitude distortion** (fixed 5.55 km pixel; east-west width shrinks with latitude) | Partly accounted for | The calibrated candidate used WGS84 authalic-sphere distances and latitude-dependent pixel areas. In the release, D uses spherical pixel areas and N uses true great-circle distances, but S keeps the production kernel on the coarse grid, so the latitude distortion of the far field remains **(unverified in size)**. |
| **Elevation and mountain screening** | Untested | No elevation model in either chain. |
| **VIIRS blindness below 500 nm** (white LEDs under-counted) | Untested | The VIIRS Day/Night Band misses part of short-wavelength LED emission. No spectral correction. |
| **Maximum accumulator** (the legacy build kept the highest value per cell, so lowering a parameter needed a reset) | Retired | The release evaluates each cell once, at its centre, with the footprint-mean direct term. There is no accumulator. The footprint step (F4) changed held-out RMSE by -0.003 and exact-zone share by +4.6 points. |
| **Aerosol and season** | Excluded by design | The zone has no aerosol or season term (D-16a). The reference atmosphere is fixed (AOD550 0.05) and equals the sky model's baseline (D-18). |

**Not run.** Steps F1 (implementation) and F5 (input year) of the preregistered decomposition were not run:
both need the earlier input, which the owner removed on 2026-12-10. Their effects are unknown.

## Historical: the legacy pipeline (`legacy-unversioned`)

The previous release, `legacy-unversioned` (ASTR v1), was built by `scripts/apply_skyglow.py`. Its own
manifest, [`data/zones/releases/legacy-unversioned.json`](data/zones/releases/legacy-unversioned.json), records
its input. It stays bundled as the rollback target and as the ASTR v1 offline download.

```
VNL raster (15" / ~500 m) → downsample 12× (~5.5 km) → FFT convolve → re-scan full res → zones.db
```

1. **Downsample:** block-average the raster from 86,401×33,601 to about 7,200×2,800 (DOWNSAMPLE=12).
2. **Convolve:** apply the scatter kernel by FFT convolution (`scipy.signal.fftconvolve`); the kernel is a
   31×31 matrix (80 km at 5.5 km per pixel). The raster edges at ±180° were zero-padded, so cells within 80 km
   of the antimeridian got scatter from one side only.
3. **Re-scan:** read the raster again at full resolution in strips of 200 rows, add the nearest coarse
   scatter value to each pixel, and keep the H3 resolution-8 cell when `direct + scatter ≥ 0.25`.
4. **Accumulate and write:** keep the **maximum** value per cell in a SQLite accumulator, then stream sorted
   cells to the binary `zones.db` with the ASTR v1 header.

Its zones came from radiance thresholds:

| Radiance (nW/cm²/sr) | Zone |
|----------------------|------|
| ≥ 125.0 | 9 |
| ≥ 50.0 | 8 |
| ≥ 20.0 | 7 |
| ≥ 9.0 | 6 |
| ≥ 3.0 | 5 |
| ≥ 1.0 | 4 |
| ≥ 0.50 | 3 |
| ≥ 0.25 | 2 |
| < 0.25 | 1 |

Under the ladder definition about 13.6% of its stored cells move by one zone; the edges become R = 0.252,
0.535, 1.18, 2.74, 6.68, 17.0, 45.0 and 121 ([astr_zone_scale.md §5.2](astr_zone_scale.md#52-the-previous-release-legacy-thresholds-historical)).

### Historical invocation

Because the accumulator kept the maximum per cell, lowering a parameter needed `--reset-accum` (the
production retune to 0.06 used `--reset-accum --batch 10`). The general form was:

```bash
python scripts/apply_skyglow.py --tif PATH_TO_VNL_GZ --fraction 0.06 --reset-accum --batch 10
```

This pipeline no longer builds releases.

### Effect on zones (historical, illustrative)

These rows were written for the original 0.12 fraction and were not re-measured for the production 0.06
data or for the active release **(unverified)**.

| Scenario | Without Skyglow | With Skyglow |
|----------|----------------|-------------|
| City center (NYC) | Zone 9 | Zone 9 (no change) |
| Suburban (20 km from city) | Zone 4 | Zone 5 (+1) |
| Rural (30 km from city) | Zone 1 | Zone 2–3 (+2) |
| Dark site (50+ km from city) | Zone 1 | Zone 1 (no change) |
| Between two cities | Zone 1 | Zone 3–4 (cumulative) |

## References

- Garstang, R.H. (1986). "Model for artificial night-sky illumination." *PASP*, 98, 364
- Cinzano, P., Falchi, F., Elvidge, C.D. (2001). "The first World Atlas of the artificial night sky brightness." *Monthly Notices of the Royal Astronomical Society*, 328(3)
- Falchi, F., et al. (2016). "The new world atlas of artificial night sky brightness." *Science Advances*, 2(6)
