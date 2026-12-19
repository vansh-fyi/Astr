# Artificial satellite qualification (Phase 16, CAT-07)

Status: 2026-12-19. Thresholds, cases and limit rules are predeclared here, before any comparison. No comparison has been run yet. **No element-age limit is measured, so no satellite position or pass is available in the product.**

## 1. Predeclared thresholds

Written before any comparison. They are not loosened to make a result pass; a failed row is reported as a block.

| Check | Threshold |
| --- | --- |
| SGP4/SDP4 state against the published Vallado outputs (`tforverf.out`) | Position within 1e-4 km and velocity within 1e-7 km/s on every line of every case. Where a published run stops early, Astr refuses the next step. |
| State against CSPICE `evsgp4` (a separate implementation) on the pass cases | Position within 0.01 km, velocity within 1e-5 km/s |
| Observer direction against the reference chain of section 2 | Separation at most 0.01 degrees, range within 0.1 km |
| Passes against the reference chain | Same number of passes, each with the same clipped ends; rise, peak and set within 1 s; peak altitude within 0.01 degrees; peak direction within 0.05 degrees; rise and set azimuth within 0.1 degrees |

These check the implementation and the observer geometry. None of them says how far an element set is from the satellite in the sky.

## 2. Cases and the reference chain

The reference chain is written separately from the app: CSPICE `evsgp4` for the TEME state, ERFA `gmst82` for the Earth's rotation with UT1 = UTC, ERFA `gd2gc` for the WGS84 site, its own east, north and up, a 1 s sweep and bisection for the roots.

| Case | Elements |
| --- | --- |
| Near-Earth, moderate drag (the first pass traced) | Vallado case 06251 |
| Near-Earth, sun-synchronous | Vallado case 28057 |
| Deep space, half-day resonance | Vallado case 08195 |
| Deep space, synchronous resonance | Vallado cases 24208 and 28626 |
| Deep space, no resonance | Vallado case 28129 |
| Zenith, grazing, clipped, no pass, always above, azimuth and longitude wrap | Synthetic element sets and sites chosen to produce each |
| Real elements, local only | The CelesTrak capture of 2026-12-19 in `data/reference-cache/` |

Real CelesTrak elements and anything computed from them stay local and are never committed.

## 3. Predeclared limit rules

**Horizon.** A pass is geometric altitude above 0 degrees: no refraction, no minimum elevation, no light time or aberration. It says nothing about illumination, darkness or visibility (Phase 17).

**Time and Earth orientation.** The app's verified UTC and Earth-rotation dates apply at both ends of the request. UT1 = UTC (at most 0.9 s apart); polar motion is omitted.

**Site height.** The assumed 0 m height is used only when the worst-case direction error of a 10 km height error at perigee, `asin(10 km / (perigee altitude - 10 km))`, is at most 0.1 degrees. Otherwise a verified WGS84 height is required.

**Search size.** One pass request covers at most 10 days.

**Element age (for plan 16-08 to measure).** Classes are near-Earth (period under 225 minutes), deep space without resonance, synchronous resonance and half-day resonance. A class window is the largest of 1, 2, 3, 5, 7, 10 and 14 days such that `atan(|Astr position - precise orbit position| / perigee altitude)` is at most 0.25 degrees (half the product bar) at every sample within that element age, for every element set and reference object of the class. It needs independent precise orbits (IGS or ILRS), at least two objects per class and element sets from at least three capture dates, each at least three days apart. The window applies both sides of the epoch, inclusive. A class without this evidence has no window and is unavailable.
