# Artificial satellite qualification (Phase 16, CAT-07)

Status: 2026-12-19. The SGP4 and SDP4 calculation and the pass search pass every predeclared threshold. **No class element-age limit is measured, so the product computes no satellite position or pass, except the International Space Station's, which has a provisional limit of 1 day enabled by the owner's waiver of 2026-12-25 (not a class window, not qualified; see [the ISS document, section 9](iss-orbit-qualification.md#9-the-owners-provisional-iss-only-limit-2026-12-25)).** Sections 1 to 3 (thresholds, cases, limit rules) were committed before any comparison; [section 7](#7-open-gates) says what is still missing.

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

`Sgp4Propagator` (`lib/core/engine/ephemeris/sgp4_propagator.dart`) is a Dart translation of `SGP4.cpp` from the code package of Vallado, Crawford, Hujsak and Kelso, "Revisiting Spacetrack Report #3", [AIAA 2006-6753](https://celestrak.org/publications/AIAA/2006-6753/) (`AIAA-2006-6753.zip`, SHA-256 `3642043b...`; `SGP4.cpp` `2ee7ad0e...`). It holds the near-Earth branches and the deep-space ones (periods of 225 minutes or more): the Sun and Moon terms, no resonance, the one-day and the half-day resonance. It uses WGS72 and the AFSPC compatible mode. It keeps no integrator state between calls, so the order of evaluation cannot change an answer.

The publisher states that the code has no licence and may be used for any purpose with citation; it does not mention redistribution. The owner accepted that gap (approval B in [the input ledger](observing-reference-inputs.md)). The AGPL repository was not read or used. The published verification cases are committed unchanged under `test/fixtures/ephemeris/sgp4/` with the same citation (approval C). `NOTICE` still needs the credit.

`SatelliteObserving` (`lib/features/catalog/data/services/satellite_observing.dart`) turns a TEME state into altitude, azimuth and range: Greenwich mean sidereal time of 1982 to the Earth-fixed frame, then east, north and up at the WGS84 site. The pass search samples every 30 s, finds each turning point of the altitude to a millisecond and then the horizon crossings between turning points, so a pass or a dip shorter than the step is still found. A pass already under way at the start has no rise, one still under way at the end has no set, and its peak is the highest point inside the interval. Satellite brightness is unknown and no value is given.

## 5. Results

| Check | Largest difference | Threshold |
| --- | --- | --- |
| Published cases, position (32 element sets: 9 near-Earth, 11 deep space without resonance, 7 synchronous, 5 half-day) | 4.1e-6 km | 1e-4 km |
| The same, velocity | 1.9e-9 km/s | 1e-7 km/s |
| State against CSPICE `evsgp4` | 1.1e-7 km | 0.01 km |
| Direction against the reference chain | 0.0000012 degrees | 0.01 degrees |
| Range | 0.000005 km | 0.1 km |
| Rise and set | 0.0004 s | 1 s |
| Peak time | 0.29 s | 1 s |
| Peak altitude, peak direction | 0.0002 and 0.0047 degrees | 0.01 and 0.05 degrees |
| Rise and set azimuth | 0.00008 degrees | 0.1 degrees |

The published runs that stop early stop at the same step here. Case 33334 cannot start: its single published line repeats the last line of case 33333, because the Fortran driver writes its arrays after a failed call; Astr refuses the case.

The pass cases include a near-zenith pass, a grazing pass of 30 s at 0.02 degrees, a pass of under 10 s that falls wholly between two search samples, windows that open and close inside a pass, a satellite that never sets and one that never rises, and passes across north and the antimeridian. The grazing and very short cases are synthetic. The very short one was added after the first comparison, because the grazing pass turned out to be no shorter than the search step; no threshold changed.

The real STELLA, STARLETTE, LAGEOS 1, LARES and GPS element sets captured from CelesTrak (local only) stayed within 0.19 s and 0.004 degrees of the reference chain.

On the public passes, moving UT1 by 0.9 s changes a direction by up to 0.039 degrees, and raising the site by 10 km by up to 0.71 degrees. The second is over the 0.5 degree product bar.

On a development laptop, a ten-day pass search took 46 ms for a low orbit and 61 ms for a half-day resonance. Phones are not measured.

Reproduce with the wheels of `scripts/ephemeris/requirements.txt`: `python -I scripts/ephemeris/generate_satellite_reference.py public` (or `local`), then `flutter test test/features/catalog/data/services/satellite_observing_test.dart`.

## 6. What is refused

A refused request has no position and no passes, never an empty list, and says why.

| Case | Answer |
| --- | --- |
| Another provider or element schema, or values outside their physical range | Element set rejected |
| No measured age limit for the orbit's class (every class today, and every object except the station's provisional entry) | Not qualified |
| Instant, or either end of the interval, further from the epoch than the class window | Elements too old |
| The mean orbit is below the surface at either end, or the model reports decay | Decayed |
| UTC or Earth rotation outside the verified dates | Date not supported |
| No verified height and an orbit too low for the assumed one | Verified height required |
| Daily rise and set, or brightness | Not offered |

**The decay rule** was added when a test found that the model's own decay error is not lasting: published case 29141 is lost 423 minutes after its epoch and gives states again from 1376 minutes, on the far side of an orbit that no longer exists. The mean perigee from the model's drag terms is below the surface at every one of those times, so it decides. It is a model statement, not a re-entry prediction.

**Height.** The rule of section 3 allows the assumed height only for perigees above about 5,740 km. Navigation and geostationary satellites pass it. Every low orbit, the ISS included, and every elliptical orbit with a low perigee needs a verified WGS84 height. Since Phase 17 the ISS has a source for one (`issObserverSiteProvider`, [elevation qualification](iss-elevation-qualification.md)). No other satellite has: `verifiedAstronomyHeightProvider` returns nothing.

## 7. Open gates

- **Element age (D-10).** No class is qualified. One provisional ISS-only limit of 1 day exists by the owner's waiver of 2026-12-25: it is not a class window, not qualified, and is read only for the station's own identity (ISS document, section 9). One CelesTrak capture (2026-12-19) is not a matched window, and no precise orbit file is held. IGS final files for that date are due from about 2026-12-31; they can only cover navigation satellites. **No source of precise low orbits is confirmed**, so the near-Earth class, which holds the ISS, has no way to be qualified yet (see [the input ledger](observing-reference-inputs.md#the-matched-window-is-not-there-yet)). Nothing is scheduled.
- **No physical accuracy is claimed.** Agreement with the published outputs and with CSPICE shows that Astr computes SGP4 correctly, not where a satellite is.
- **Manoeuvres** cannot be seen in an element set. An age limit does not cover them.
- **Verified height** for low orbits other than the ISS, as above.
- **Not built:** an app screen, a provider, a live element fetch (plan 16-05), illumination and visibility (Phase 17).
