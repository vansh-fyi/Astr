# Artificial satellite qualification (Phase 16, CAT-07)

Status: 2026-12-19. Sections 1 to 3 (thresholds, cases, limit rules) were committed before any comparison. The near-Earth calculation passes them. **No element-age limit is measured, so no satellite position or pass is available in the product.**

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

## 4. What computes a pass, and the rights to it

`Sgp4Propagator` (`lib/core/engine/ephemeris/sgp4_propagator.dart`) is a Dart translation of `SGP4.cpp` from the code package of Vallado, Crawford, Hujsak and Kelso, "Revisiting Spacetrack Report #3", [AIAA 2006-6753](https://celestrak.org/publications/AIAA/2006-6753/) (`AIAA-2006-6753.zip`, SHA-256 `3642043b...`; `SGP4.cpp` `2ee7ad0e...`). It uses WGS72 and the AFSPC compatible mode. The publisher states that the code has no licence and may be used for any purpose with citation; it does not mention redistribution. The owner accepted that gap (approval B in [the input ledger](observing-reference-inputs.md)). The AGPL repository was not read or used. The published verification cases are committed unchanged under `test/fixtures/ephemeris/sgp4/` with the same citation (approval C). `NOTICE` still needs the credit.

`SatelliteObserving` (`lib/features/catalog/data/services/satellite_observing.dart`) turns a TEME state into altitude, azimuth and range: Greenwich mean sidereal time of 1982 to the Earth-fixed frame, then east, north and up at the WGS84 site. The pass search samples every 30 s, finds each turning point of the altitude to a millisecond and then the horizon crossings between turning points, so a pass or a dip shorter than the step is still found. A pass already under way at the start has no rise, and one still under way at the end has no set. Satellite brightness is unknown and no value is given.

## 5. Near-Earth results

| Check | Largest difference | Threshold |
| --- | --- | --- |
| 9 published near-Earth cases, position | 7.3e-9 km | 1e-4 km |
| The same, velocity | 7.8e-10 km/s | 1e-7 km/s |
| State against CSPICE `evsgp4` | 1.1e-7 km | 0.01 km |
| Direction against the reference chain | 0.0000003 degrees | 0.01 degrees |
| Range | 0.000005 km | 0.1 km |
| Rise and set | 0.0004 s | 1 s |
| Peak time | 0.011 s | 1 s |
| Peak altitude, peak direction | 0.0002 and 0.0047 degrees | 0.01 and 0.05 degrees |
| Rise and set azimuth | 0.00008 degrees | 0.1 degrees |

The same comparison of the real STELLA, STARLETTE and LARES sets captured from CelesTrak (local only) stayed within 0.022 s and 0.004 degrees.

On these passes, moving UT1 by 0.9 s changes a direction by up to 0.039 degrees, and raising the site by 10 km by up to 0.71 degrees. The second is over the 0.5 degree product bar, so the planets' assumed 0 m height cannot be inherited for low orbits.

Reproduce with the wheels of `scripts/ephemeris/requirements.txt`: `python -I scripts/ephemeris/generate_satellite_reference.py public` (or `local`), then `flutter test test/features/catalog/data/services/satellite_observing_test.dart`.
