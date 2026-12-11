# Skyglow Propagation Model

> The live release `zr-20261210-legacy-1` uses the kernel below, adds a near-field term and evaluates each
> cell at its centre. The zone definition and its accuracy are in [astr_zone_scale.md](astr_zone_scale.md).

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

| Parameter | Value | Physical meaning |
|-----------|-------|------------------|
| `F` (fraction) | 0.06 | Share of upward light that scatters toward the observer |
| `L` (scale) | 20 km | Exponential attenuation length (Rayleigh + Mie) |
| `d₀` (reference) | 10 km | Power-law transition distance |
| `β` (power) | 2.5 | Combined geometric + atmospheric decay |
| Max radius | 80 km | Kernel truncated beyond this |

The parameters are set by hand, not fitted to ground data. They are the kernel of the release recipe
`legacy-scatter-footprint-nearfield-v3`. `scripts/apply_skyglow.py` defaults to fraction 0.12, while
`scripts/zone_legacy_recipe.py` implements the recipe with 0.06 from the release configuration.

### Contribution of one lit pixel at key distances

The kernel gives each source pixel a weight `k(d) = F exp(-d/L) / (1 + (d/d0)^β)`. The skyglow at the observer is
the sum over all lit pixels within 80 km of `R_i k(d_i)`. For a single pixel with radiance 40 nW/cm²/sr and
the fraction F = 0.06:

| Distance | k(d) | Contribution (nW/cm²/sr) |
|---|---|---|
| 5 km | 0.0397 | 1.59 |
| 10 km | 0.0182 | 0.73 |
| 20 km | 0.00332 | 0.133 |
| 30 km | 0.00081 | 0.032 |
| 50 km | 0.00009 | 0.0035 |
| 80 km | 0.00001 | 0.0002 |

A city is many such pixels, so its skyglow is far larger than one pixel's.

## The release field

`scripts/build_zone_release.py` builds `zr-20261210-legacy-1` from the **VNL 2025** masked composite
(`VNL_npp_2025_global_vcmslcfg_v2_c202604011200.average_masked.dat.tif.gz`, gz SHA-256 `55cdc85d…`, tiled raster
SHA-256 `f90938fa…`). The field at each H3 resolution-8 cell is:

```
D = footprint-mean direct term (area-weighted mean of max(v, 0) over the native pixels whose centres
    lie in the cell; the pixel holding the centre when none does), float32
S = scatter at the coarse cell of the native pixel holding the H3 centre
N = near-field term over that coarse cell's own 12 x 12 native block
E = float32(D) + float32(max(S + N, 0))          radiance stored in the release
r = float32((1 + 2E)^0.68 - 1)                   stored; the cell is omitted when r < float32(0.32)
```

1. **Coarse grid.** float64 means of `max(v, 0)` over aligned 12×12 native blocks (about 5.55 km), in a fixed
   summation order. The grid is 7,200 × 2,800 coarse cells and is periodic in longitude.
2. **Scatter S.** float64 direct correlation of the coarse grid with the float32 kernel (radius 15
   coarse cells, 80 km). The kernel's centre weight is zero (distances below 0.5 km are excluded), so a
   cell's own coarse block adds nothing to S.
3. **Near field N.** `N = (1 / 144) × Σ K(d_p) × max(v_p, 0)` over the native pixels `p` of that own block,
   where `d_p` is the great-circle distance on the authalic sphere from the H3 centre to the pixel centre,
   evaluated with no 0.5 km exclusion and no truncation. No block enters both S and N.
4. **Store.** Cells with `r` at or above float32(0.32) are written as ASTR v2 records
   (`h3, zone, radiance, r`). Every release check must pass before publication (see
   [astr_zone_scale.md §3](astr_zone_scale.md#3-edge-cases)).

The ratio `r = (1 + 2E)^0.68 - 1` has no parameter fitted to ground data.

## Known limits

| Limit | Status | In the release |
|---|---|---|
| **Maximum radius** (80 km against Falchi's 195 km) | Not measured separately for the release field | The kernel is truncated at 80 km. |
| **Self-scatter in the cell's own coarse block** | Handled by the near-field term | The kernel gives the own block zero weight; the near-field term N adds it at true distances. |
| **True distances and latitude distortion** (fixed 5.55 km pixel; east-west width shrinks with latitude) | Partly handled | D uses true pixel areas and N uses true great-circle distances. S keeps the kernel on the coarse grid, so the latitude distortion of the far field remains, its size **(unverified)**. |
| **Elevation and mountain screening** | Untested | There is no elevation model. |
| **VIIRS blindness below 500 nm** (white LEDs under-counted) | Untested | The VIIRS Day/Night Band misses part of short-wavelength LED emission. There is no spectral correction. |
| **Aerosol and season** | Excluded by design | The zone has no aerosol or season term. The reference atmosphere is fixed (aerosol optical depth 0.05 at 550 nm) and equals the sky model's baseline. |

## References

- Garstang, R.H. (1986). "Model for artificial night-sky illumination." *PASP*, 98, 364
- Cinzano, P., Falchi, F., Elvidge, C.D. (2001). "The first World Atlas of the artificial night sky brightness." *Monthly Notices of the Royal Astronomical Society*, 328(3)
- Falchi, F., et al. (2016). "The new world atlas of artificial night sky brightness." *Science Advances*, 2(6)
