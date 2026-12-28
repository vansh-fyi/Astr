# Comet and asteroid qualification (Phase 16, CAT-07)

Status: 2026-12-19. Thresholds and cases were predeclared before any comparison, and every one passed. Two-body motion is qualified for 365 days either side of the element epoch, for all four classes. **This does not give every comet a position today:** the date must be within 365 days of the epoch JPL states, and for comets that epoch is often years old ([section 7](#7-what-this-does-not-show)).

## 1. Predeclared thresholds

These were written before any CSPICE or Horizons comparison was made (commit `c2b668a`). They are not loosened to make a result pass; a failed row is reported as a block.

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

## 3. Model, sources and the two checks

`SmallBodyPropagator` (`lib/core/engine/ephemeris/small_body_propagation.dart`) is two-body motion about the Sun from the perihelion distance, eccentricity, three angles and perihelion time, in the ecliptic of J2000, solved with universal variables and a bounded iteration. It has no planetary perturbation and no non-gravitational force. `SmallBodyObserving` adds the Sun from DE442s and uses the same site, light time, aberration and event chain as the planets. The solution provider is JPL SBDB. Horizons is a local reference only and no app code calls it.

The two checks have different jobs. **CSPICE** shows that Astr solves the two-body problem and the observer geometry correctly, on synthetic orbits, with a committed fixture (`test/fixtures/ephemeris/small_body_conics_reference.json`). It sets no product limit. **Horizons** shows how far two-body motion is from JPL's integrated orbit of the same solution for a real object. It does not show how far JPL's orbit is from the object in the sky.

## 4. CSPICE results

Synthetic orbits: eccentricities 0.2, 0.97, 0.999999, exactly 1, 1.000001 and 3, at offsets from −400 to +400 days from perihelion (and +5,000 days for the ellipse).

| Check | Result | Threshold |
| --- | --- | --- |
| 55 heliocentric states | largest relative difference 2.1e-15 | 1e-8 |
| Topocentric directions, 5 orbit days at two sites | largest separation 1.3″ | 60″ |
| Rise and set, including one day with no rise and days with no set | largest difference 0.14 s | 30 s |

A separate test keeps the orbit energy and angular momentum for eccentricities from 0 to 50, up to 30 years from perihelion. It found that the first solver did not converge for eccentricities of 6 and 50; the root bracket was then tightened.

## 5. Horizons results

SBDB and Horizons hold the same solution: at the SBDB epoch their elements agree to better than 1e-6 in every element, and the orbit identifiers match.

| Object | SBDB orbit | SBDB epoch | Eccentricity |
| --- | --- | --- | --- |
| Vesta | 36 | 2026-06-09 | 0.090 |
| Eros | 659 | 2026-06-09 | 0.223 |
| 10P/Tempel 2 | K265/73 | 2018-03-28 | 0.538 |
| 2P/Encke | K273/39 | 2025-03-08 | 0.847 |
| C/2025 A6 | 42 | 2025-10-31 | 0.9955 |
| C/2023 A3 | 113 | 2024-05-18 | 1.0001 |
| 3I/ATLAS | 55 | 2026-10-27 | 6.12 |

Largest direction error in degrees within N days of an element epoch, over all cases and epochs of the class:

| Class | 7 | 30 | 90 | 180 | 365 | Window |
| --- | --- | --- | --- | --- | --- | --- |
| Asteroid | 0.0004 | 0.0004 | 0.0026 | 0.0064 | 0.025 | **365 days** |
| Comet | 0.0007 | 0.0008 | 0.0013 | 0.0027 | 0.026 | **365 days** |
| Near-parabolic | 0.0004 | 0.0015 | 0.0035 | 0.029 | 0.029 | **365 days** |
| Hyperbolic | 0.0003 | 0.0010 | 0.014 | 0.028 | 0.094 | **365 days** |

Two-body motion passed the 0.25 degree rule with room to spare, so no perturbation integration was built and no window was narrowed. Windows longer than 365 days were not tested.

**Through the adapter.** 740 positions inside the windows are within 0.029 degrees. 36 further samples are refused: all belong to 3I/ATLAS, whose intervals cross its spring 2026 passage within 1 au of Jupiter. The measured two-body error through that passage is under 0.1 degrees, so the predeclared rule is stricter than this case needed. It was not loosened.

**Rise and set on 2026-03-03** (element epoch 2026-02-01): every published time is within 0.14 s, and C/2025 A6 is above the horizon all day in both. For 3I/ATLAS the product refuses that day (Jupiter rule); the model underneath agrees to 0.14 s.

**Estimated magnitude.** 740 values agree with Horizons to 0.002 mag. This checks that Astr evaluates JPL's H, G and M1, K1 laws as JPL does. It says nothing about how bright a comet really is: an outburst or fade can differ from the law by magnitudes.

**Close encounter.** Duende with elements of 2013-01-01 against Horizons:

| UTC | Two-body error | Adapter |
| --- | --- | --- |
| 2013-01-08 | 0.000° | computed |
| 2013-02-01 | 0.004° | refused |
| 2013-02-15 19:25 | 58° | refused |
| 2013-02-20 | 28° | refused |
| 2013-03-15 | 30° | refused |
| 2013-04-15 | 40° | refused |

## 6. What the adapter does with each input

Every refusal is a typed outcome with no position, no rise or set and no brightness. The catalogue identity stays.

| Condition | Outcome cause |
| --- | --- |
| No solution | `orbitSolutionMissing` |
| Source other than `jpl-sbdb`, schema other than 1, a condition code outside 0 to 9, or elements that are not finite or describe no orbit | `orbitSolutionRejected` |
| Perihelion under 0.1 au, or a close approach to Earth or Jupiter | `orbitOutsideModel` |
| Condition code above 5, or no code and an arc under 30 days | `orbitQualityInsufficient` |
| The instant, or any part of the asked local day, more than 365 days from the element epoch | `orbitOutsideValidity` |
| Outside the site operations' date or height limits | the engine's own not-computed outcome |

The fetch time of a solution does not enter any of these. The close-approach test samples the two-body path once a day against DE442s.

A position carries no magnitude (`NaN`); brightness is only ever returned as a labelled estimate. It is unknown when JPL states no parameters for that kind of body, or for an asteroid at a phase angle above 120 degrees.

## 7. What this does not show

- **Coverage today is limited by JPL's element epoch.** On 2026-12-19 only three of the seven reference objects are within 365 days of their SBDB epoch (Vesta, Eros, 3I/ATLAS). 10P/Tempel 2 (epoch 2018), 2P/Encke, C/2025 A6 and C/2023 A3 read "The orbit is too far from this date". Serving them needs either elements at a current epoch (SBDB states one epoch per solution, and Horizons is not cleared as a runtime source) or bounded perturbation integration, which this plan did not build. Open for plans 16-05 to 16-08.
- Seven objects do not bound the whole population of small bodies.
- The orbit's own uncertainty is not evaluated; the condition code and data arc stand in for it.
- Position samples use one site per object. No phone, web build or release build was run.
- The site operations support no date from 2027-05-20 until a newer Earth-orientation qualification ships. Phase 11 qualified the range to 2027-02-27; Phase 19 extended the end to 2027-05-20 by a stated bound, not a comparison ([extension ledger](data/astronomy-phase-19-extension.json)). This record's own position comparison was run before that and is unchanged.

## 8. Reproduction

```sh
python3 -m venv /tmp/astr-spice && /tmp/astr-spice/bin/pip install -r scripts/ephemeris/requirements.txt
/tmp/astr-spice/bin/python scripts/ephemeris/generate_small_body_reference.py public   # committed fixture
/tmp/astr-spice/bin/python scripts/ephemeris/generate_small_body_reference.py fetch    # once; cached
/tmp/astr-spice/bin/python scripts/ephemeris/generate_small_body_reference.py local    # git-ignored dataset
flutter test test/features/catalog/data/services/small_body_observing_test.dart
```

The NAIF kernels go in `data/reference-cache/naif/` at the hashes pinned in `generate_topocentric_reference.py`; the Python versions used were CSPICE N0067 through SpiceyPy 8.2.0. Raw SBDB and Horizons answers, their hashes and retrieval times are under `data/reference-cache/`, which is git-ignored; [the input ledger](observing-reference-inputs.md) pins them. Without that dataset the Horizons tests are skipped and the rest still run.
