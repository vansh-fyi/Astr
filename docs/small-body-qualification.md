# Comet and asteroid qualification (Phase 16, CAT-07)

Status: 2026-12-19. Thresholds and cases were predeclared before any comparison. The first asteroid is qualified; the other classes are not yet and compute nothing.

## 1. Predeclared thresholds

These were written before any CSPICE or Horizons comparison was made. They are not loosened to make a result pass; a failed row is reported as a block.

| Check | Threshold |
| --- | --- |
| Heliocentric state against CSPICE two-body (synthetic elements) | Relative position and velocity difference at most 1e-8 |
| Topocentric direction against CSPICE (synthetic elements, same two-body model) | Separation at most 60 arcseconds |
| Rise and set against CSPICE (synthetic elements) | Same events, each within 30 seconds |
| Topocentric airless direction against JPL Horizons (real objects) | Product bar 0.5 degrees (D-02) |
| Rise and set against JPL Horizons | Each published time within 5 minutes |
| Estimated magnitude against JPL Horizons | Within 0.1 mag |

**Window rule.** A class window is the largest of 7, 15, 30, 60, 90, 180 and 365 days such that every sample within that many days of the element epoch, for every reference case of the class, is within **0.25 degrees** (half the product bar, because a few objects do not bound a population). If 7 days fails, the class is unsupported.

**Sampling.** Direction samples at 0, ±3, ±7, ±15, ±30, ±60, ±90, ±180 and ±365 days from each element epoch. Horizons events are found from one-minute airless elevation samples over one local day, by linear interpolation of the −34′ crossing.

**Fail-closed rules, also predeclared.**

- A crossing slower than 0.1 degrees of altitude per minute is indeterminate: a 0.5 degree error would move it by more than 5 minutes.
- A day whose highest or lowest altitude, or whose altitude at either local midnight, lies within 0.5 degrees of the event altitude claims no absent event.
- A predicted approach within 0.1 au of Earth or 1 au of Jupiter anywhere between the element epoch and the asked time is unsupported.
- A perihelion distance under 0.1 au is unsupported.
- The orbit condition code must be 5 or lower. Without a code, the data arc must be at least 30 days.

**Classes.** Near-parabolic is eccentricity from 0.95 to 1.05. Above 1.05 is hyperbolic. Below 0.95 the orbit is elliptic, split into asteroid and comet.

## 2. Cases

| Class | Object |
| --- | --- |
| Elliptic asteroid | (4) Vesta, (433) Eros |
| Elliptic comet | 10P/Tempel 2, 2P/Encke |
| Near-parabolic | C/2025 A6 (Lemmon), C/2023 A3 (Tsuchinshan-ATLAS) |
| Hyperbolic | 3I/ATLAS |
| Close-encounter stress | (367943) Duende across its 2013-02-15 Earth approach |

Element epochs for each real object: the JPL SBDB solution's own epoch, 2025-06-01 and 2026-02-01 (TDB). The last two are osculating elements of the same JPL solution from Horizons. The stress case uses elements of 2013-01-01.

## 3. Model and sources

`SmallBodyPropagator` (`lib/core/engine/ephemeris/small_body_propagation.dart`) is two-body motion about the Sun from the perihelion distance, eccentricity, three angles and perihelion time, in the ecliptic of J2000, solved with universal variables. `SmallBodyObserving` adds the Sun from DE442s and uses the same site, light time, aberration and event chain as the planets. The solution provider is JPL SBDB. Horizons is a local reference only and no app code calls it.

The two checks have different jobs. **CSPICE** shows that Astr solves the two-body problem and the observer geometry correctly, on synthetic orbits, with a committed fixture. **Horizons** shows how far two-body motion is from JPL's integrated orbit for a real object; that data stays in the git-ignored cache.

## 4. First case: (4) Vesta

SBDB orbit 36, epoch 2026-06-09. Its elements and Horizons' at that epoch agree to better than 1e-6 in every element. Largest direction error from the site at 51.48° N within 365 days of each of the three element epochs: 0.022°. Rise and set on 2026-03-03: within 0.2 s.
