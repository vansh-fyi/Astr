# Astr system blueprint

Status: draft for owner decisions. Written 2026-10-09.
Method: read the Flutter app, the zone pipeline, the Cloudflare worker and the planning/legacy docs;
then checked the physics, data and licences against primary sources. Anything not verified at a source
is marked **(unverified)** or **(proposal)**.

---

## 0. Decisions log

| # | Decision | Date | Source |
|---|---|---|---|
| D1 | Zone ladder: doubling from r = 0.32 (zone edges 0.32, 0.64, 1.28, 2.56, 5.12, 10.24, 20.48, 40.96) | 2026-10-09 | Owner |
| D2 | Hero sky state shows **both**: the best usable window tonight, plus a "right now" chip | 2026-10-09 | Owner |
| D3 | Astr is free, open source, tip-based (Ko-fi plus store tipping). No ads, no subscriptions | 2026-10-09 | Owner |
| D4 | Ephemeris must be a firm, free, long-term choice; the corpus must be at least on par with Stellarium | 2026-10-09 | Owner |
| D5 | Ephemeris: JPL DE440s (US government data; confirm the public-domain statement) read by our own Dart reader, IAU transforms ported from open sources, Astronomy Engine as fallback, `sweph` as a dev-only test oracle | 2026-10-09 | Owner approved |
| D6 | Code under Apache-2.0; data packs under CC BY-SA (and each upstream's terms); no third-party copyleft code in the shipped binary | 2026-10-09 | Owner approved |
| D7 | Corpus scope includes literal interstellar visitors (1I, 2I, 3I/ATLAS and future ones) tracked live, alongside all celestial objects | 2026-10-09 | Owner |
| D8 | Offline: a bundled core plus downloadable country/region packs for faint stars and deep-sky objects | 2026-10-09 | Owner approved |

Note: `LICENSE` in the repo is currently "All Rights Reserved", which contradicts D3 and D6. Replacing it with
Apache-2.0 is a pending action that needs the owner's explicit go-ahead (it is a legal change to the repo root).

## 0.1 Progress

- 2026-10-09: LICENSE replaced with Apache-2.0, NOTICE added (quick 261009-me8).
- 2026-10-09: Zone scale spec v2.0 written with vectors and Dart/Python references (quick 261009-me8). Next: L4
  synthesis spec, then the calibration dataset for L1.
- 2026-10-09: Sky synthesis (L4) spec v1.0 written with Dart/Python references (quick 261009-moe). Next: weather
  spec (transparency, seeing, clouds), calibration dataset for L1, then wiring into the app.

## 1. What Astr is trying to be

1. Tell you whether tonight's sky, at this place, is worth it, and why (the current promise).
2. Hold the best corpus of celestial objects on a phone and be able to say whether you can see each one
   tonight, here, with what (the new ambition).
3. Draw the sky (a Stellarium-class star map) using the same physics, so the map and the verdict agree.

The benchmark for the corpus is Stellarium Mobile Plus: Gaia DR2 with 1.4 to 1.69 billion stars, a
combined catalogue of 2 to 3 million nebulae and galaxies, all known comets, 10k asteroids, planets with
moons, most visible satellites; its offline set is about 2M stars, 2M deep-sky objects and 10k asteroids.
([Stellarium Labs](https://stellarium-labs.com/blog/introducing-stellarium-mobile-plus/), search summaries;
exact figures differ between pages, so treat as order of magnitude.)

Stellarium does not know whether tonight's sky lets you see an object. That is the gap Astr can own:
conditions-aware visibility for every object.

## 2. Findings in the current repo

### 2.1 Three zone definitions that do not agree

| Where | What it says |
|---|---|
| `docs/astr_zone_scale.md` ("LOCKED") | `LPI = radiance / 0.171`, zone = ceil(1 + log(LPI/0.05)/log 2.5) |
| `scripts/generate_zones_vnl.py`, `apply_skyglow.py` (what built zones.db) | radiance thresholds 0.25 / 0.5 / 1 / 3 / 9 / 20 / 50 / 125 nW/cm²/sr; `SQM = 22 - 1.7 log10(1 + 2R)` |
| App (`BortleMpsasConverter`, `QualitativeConditionService`) | Bortle SQM bands (21.3 / 19.1 / 17.5 / 17.3) and Bortle mid-points |

The locked formula mixes units: 0.171 is natural sky luminance in mcd/m² (Falchi gives 174 µcd/m² for
SQM 22.0), not VIIRS radiance. Applied to radiance it makes zone 9 start near 13 nW; production uses 125.

### 2.2 The production thresholds are already a clean doubling scale

Converting each production edge to the artificial-to-natural ratio r (r = 10^(0.4 (22 - SQM)) - 1, using
the pipeline's own SQM fit):

| Zone starts at | Radiance (nW) | SQM | r (implied) | r on a x2 ladder from 0.32 | NELM |
|---|---|---|---|---|---|
| 2 | 0.25 | 21.70 | 0.32 | 0.32 | 6.48 |
| 3 | 0.5 | 21.49 | 0.60 | 0.64 | 6.38 |
| 4 | 1 | 21.19 | 1.11 | 1.28 | 6.22 |
| 5 | 3 | 20.56 | 2.76 | 2.56 | 5.86 |
| 6 | 9 | 19.83 | 6.41 | 5.12 | 5.38 |
| 7 | 20 | 19.26 | 11.5 | 10.24 | 4.97 |
| 8 | 50 | 18.59 | 22.1 | 20.48 | 4.45 |
| 9 | 125 | 17.92 | 41.8 | 40.96 | 3.90 |

Every production edge is within 0.87x to 1.25x of a doubling ladder starting at r = 0.32. The ladder's
edges coincide with the class edges reported in the Falchi et al. 2016 atlas, which are artificial/natural
ratios <0.01, 0.01-0.02, 0.02-0.04, 0.04-0.08, 0.08-0.16, 0.16-0.32 ... with "Milky Way lost" at
about 1.28-2.56 and a top class above about 41 (>7130 µcd/m²).
([Falchi et al. 2016](https://pmc.ncbi.nlm.nih.gov/articles/PMC4928945/)) The doubling in between the
quoted values is my inference **(unverified: check the legend table in the paper)**.
So Zone 4 is exactly the "Milky Way fading" band, and Zone 1 merges the six darkest Falchi classes.

### 2.3 Three competing sky-quality systems, two engines, two weather paths

Only `QualitativeConditionService` (cloud 40% / darkness 35% / moon 25%) is wired. `QualityCalculator`
(0-100) and `StargazingLogic` are dead. Two ephemeris engines exist (`sweph` and the Meeus `AstroEngine`),
two weather services, and `bortleToMpsas()` (forecast) disagrees with the cell SQM (home).

### 2.4 Heuristics that are not physics

- Moon penalty `4 x phase x sin(alt)` and graph "interference" `altitude x illumination` (no units).
- `22 - 1.7 log10(1 + 2R)` is a fit, not a derivation.
- Seeing = ground wind + 3 h temperature range, labelled "Pickering".
- Cloud cover is one total percentage; the sky state uses the **current hour** value on the home screen
  and a day average on the forecast.
- Visibility windows use "object > 30° and interference < 30", marked arbitrary in the code.

### 2.5 Pipeline caveats worth documenting

- Validation: 22 of 25 reference cities (Lorenz-derived expectations); Reykjavik, Singapore and Ushuaia
  fail from VIIRS artefacts (aurora/polar noise, equatorial under-read).
- `SCATTER_FRACTION` was retuned 0.12 to 0.06 for production, but the script default and
  `docs/skyglow_propagation.md` still say 0.12.
- `zones.db`: 37.5M H3 res-8 cells, 716 MB; only lit cells stored; absent cell means Zone 1. The
  Worker serves D1; `/download` streams the file but nothing in `lib/` uses it.

## 3. Licence and terms blockers (decide before store submission)

| Item | Finding | Consequence |
|---|---|---|
| Swiss Ephemeris (via `sweph`) | AGPL-3.0, or a paid Professional License; the choice must be made **before distributing**; the Dart package is AGPL-3.0-only by default ([Astrodienst](https://www.astro.com/swisseph/swephinfo_e.htm), [pub.dev](https://pub.dev/packages/sweph)) | A closed-source app on the stores needs the Professional License (price not public), or a different engine |
| Open-Meteo free API | Non-commercial only; apps with subscriptions or ads count as commercial; limits <10k calls/day; CC BY 4.0 attribution ([terms](https://open-meteo.com/en/terms)) | Paid plan needed if the app is monetised; attribution required either way |
| Open-Meteo Air Quality (CAMS) | Needs CAMS attribution; separate commercial option ([docs](https://open-meteo.com/en/docs/air-quality-api)) | Same |
| Falchi 2016 atlas data | CC BY-NC 4.0, 30 arcsec GeoTIFF in mcd/m² ([dataset](https://b2find.eudat.eu/dataset/df8cd562-df6a-51bf-ad64-7421cf8c8623)) | Fine as an offline validation reference; do not ship or derive a product from it |
| VIIRS VNL (EOG) | Many VNL products are CC BY 4.0, cite Elvidge et al. ([EOG](https://eogdata.mines.edu/products/vnl/)) | Confirm the licence of the exact 2024 product you used; add attribution |
| Gaia DR3 | CC BY-SA 3.0 IGO ([overview](https://en.wikipedia.org/wiki/Gaia_catalogues)) | Share-alike on the data; audit what a derived catalogue obliges |
| OpenNGC | CC BY-SA 4.0 ([repo](https://github.com/mattiaverga/OpenNGC)) | Share-alike on the database; audit, or use as a seed and own the curation |
| Globe at Night | CC BY 4.0, open CSV ([GaN](https://globeatnight.org/maps.php)) | Usable for calibration with attribution |
| Stellarium | Open-source engine (GPL) | Study, never copy code or assets into a closed app |

## 4. Proposed architecture: one physical quantity

Everything the user sees derives from **sky brightness at a place and time**, expressed in luminance:

    L_total(t) = L_natural + L_artificial(place) + L_moon(t) + L_twilight(t)
    SQM_eff(t) = 22.0 - 2.5 log10(L_total / L_natural)         (22.0 mag/arcsec² = 174 µcd/m², Falchi)
    NELM(t)    = 7.93 - 5 log10(10^(4.316 - SQM_eff/5) + 1)    (Unihedron/AAVSO relation, empirical)

([NELM relation](https://en.wikipedia.org/wiki/Limiting_magnitude), AAVSO analysis of Globe at Night.)

| Layer | Answers | Inputs | Nature |
|---|---|---|---|
| L1 Darkness | How dark is this place, ever? | VIIRS radiance, skyglow propagation, calibration | Static, regenerated yearly |
| L2 Atmosphere | What does the air do tonight? | NWP cloud layers, visibility, aerosols, water vapour, upper winds | Forecast, hourly |
| L3 Celestial | Where is everything, when? | Ephemeris, catalogues, orbits | Deterministic, offline |
| L4 Synthesis | How good is the sky, per hour? | L1-L3 | Pure functions |
| L5 Corpus | What is out there, can I see it? | Catalogues, L4 | Data + model |
| L6 Delivery | How does it work offline? | Packs, caches, sync | Platform |
| L7 Presentation | Graphs, hero state, star map | L4, L5 | UI |

The star map needs exactly L3 plus the limiting magnitude from L4 (star culling, Milky Way brightness,
horizon glow), so building L4 once serves the verdict, the object pages and the map.

## 5. L1: the Astr Zone scale (proposal)

**Definition.** r = L_artificial / L_natural at zenith for a clear, standard atmosphere. Zone n is the
interval between two edges of a doubling ladder starting at 0.32 (table 2.2). SQM and NELM are derived,
not primary. Never call it Bortle; Bortle can appear only in a note as a rough correspondence.

**Why this over the locked x2.5 from 0.05.** The data already matches it; its edges coincide with Falchi's
published class edges; Zone 4 is the Milky Way loss band; Zone 9 is Falchi's top class. The locked
x2.5 formula would give (r edges 0.05 ... 30.5; SQM 21.95 ... 18.25) four zones within 0.6 mag at the dark
end, which an SQM meter (about 0.1 to 0.2 mag precision, **unverified**) cannot tell apart.
Alternative kept open: x2.5 from 0.05 for dark-sky specialists (would need regeneration and calibration).

**Physical chain to replace the fit (proposal).**
1. Skyglow convolution stays (Garstang-type kernel, [Cinzano et al. 2001](https://ar5iv.arxiv.org/html/astro-ph/0108052);
   Falchi integrates to a 195 km radius, your kernel stops at 80 km), applied to radiance.
2. Convert effective radiance to L_artificial with one scale factor k fitted to data:
   `L_art = k * R_eff`, then `r = L_art / 174 µcd/m²`. The `22 - 1.7 log10(1 + 2R)` fit goes away.
3. Calibrate k and the kernel (fraction, scale, power, radius) by least squares against SQM
   measurements, not against another atlas. Falchi calibrated on 20,865 SQM readings plus 4,114 Globe at
   Night points with a residual of 0.15 mag/arcsec².

**Validation protocol (proposal).** Hold out stations; report mean error and spread in mag/arcsec² for
dark, suburban and urban strata; report zone confusion matrix; keep Lorenz and Falchi as comparison
only; tag every failing city with a cause (aurora, equatorial cloud, snow, no data).

**Known limits to state on the page** (from Falchi 2016): VIIRS is blind below 500 nm so white LEDs are
under-counted; clouds can amplify skyglow near cities by up to 10 times; no mountain screening; model
assumes clear air (aerosol clarity K = 1, 26 km visibility); snow and local lighting deviate.

## 6. L2: atmosphere

**Cloud cover is not calculated by Astr**; it is a forecast model variable. Open-Meteo provides
total, low (<3 km), mid (3-8 km) and high (>8 km) cloud cover, `visibility`, `cape`, boundary-layer height,
column water vapour, and pressure-level wind at 250/300 hPa from ECMWF, NOAA, DWD and others
([docs](https://open-meteo.com/en/docs)). Today the app reads only the total.

Proposal **(unvalidated weights)**: effective opacity
`c_eff = 1 - (1 - low)(1 - mid)(1 - 0.5 high)` so thin high cloud costs half. Validate against satellite
imagery and observer reports before shipping the 0.5.

**Transparency**: aerosol optical depth and dust from the CAMS-based Air Quality API (0.4° global, 3-hourly)
plus visibility and water vapour give the extinction coefficient k that feeds airmass loss and the moon
model. This replaces the unlabelled "transparency".

**Seeing**: turbulence in the free atmosphere follows wind shear near the jet stream (200-300 hPa);
the boundary layer follows heat flux ([SPIE](https://spie.org/news/1704-using-meteorological-forecasts-to-predict-astronomical-)).
Replace the Pickering label with a **seeing index** built from 250 hPa wind speed, shear between pressure
levels and boundary-layer height, and say plainly that it is a forecast proxy. **(proposal; needs
a comparison against an independent seeing source)**.

## 7. L3: celestial mechanics

- Planets, Sun, Moon, rise/set/transit, phase and illumination are computed on-device; nothing needs the
  network.
- **Engine decision (D5, proposed).** Constraints: free, permanent, no third-party copyleft in the binary.
  Open-source status does not fix the Swiss Ephemeris: its AGPL would make the whole app AGPL, and
  copyleft code with the store terms is a known conflict, especially on iOS, unless every copyright holder
  grants an exception (Astrodienst would have to). Stellarium's engine is also AGPL-3.0 and needs a
  contributor licence agreement ([repo](https://github.com/Stellarium/stellarium-web-engine)), so it
  is a reference to study, not code to embed.
  - **Recommended: JPL DE440s plus our own Dart reader.** DE440 is a NASA/JPL product (US government work;
    **verify the exact public-domain statement** before relying on it). DE440s is about 31 MB and covers
    1849 to 2150; full DE440 is about 128 MB for 1550 to 2650
    ([summary](https://naif.jpl.nasa.gov/pub/naif/generic_kernels/pck/aareadme.txt), search results).
    It is stored as Chebyshev polynomials (Moon and Earth on 4-day intervals, planets on 32-day intervals),
    which is simple to read in Dart, accurate far beyond what a phone screen shows, and will never carry a
    licence fee. Subset to Sun, Earth, Moon and the planets to cut size; offer the long range as an
    optional pack.
  - **Frame transforms**: precession-nutation (IAU 2000B or 2006), sidereal time, aberration, light time,
    refraction, topocentric correction. Port from the IERS Conventions and ERFA (BSD-licensed) with
    attribution. The star map needs these anyway.
  - **Oracles for tests**: JPL Horizons outputs, and `sweph` as a dev-only comparison (not shipped).
  - **Bridge if time is short**: Astronomy Engine (MIT, about 1 arcminute, Sun/Moon/planets/rise-set/phases/
    eclipses/libration/Jupiter moons/constellations, no Dart port,
    [repo](https://github.com/cosinekitty/astronomy)). Use only if the DE reader slips, and keep it behind the
    same interface.
  - **Minor bodies**: orbital elements from JPL SBDB and the MPC (both free), Kepler propagation (hyperbolic
    orbits for interstellar objects), refreshed daily from our Worker. **Satellites**: CelesTrak GP data with
    SGP4.
- Retire the duplicate Meeus `AstroEngine` unless it becomes the star-map transform layer.
- Time and place: IANA time zone from coordinates; night window = sunset to sunrise; astronomical dark
  = Sun below -18°.

## 8. L4: synthesis (sky states)

Per hour h at the place:

    SQM_eff(h) from section 4, with
      L_moon(h)  = Krisciunas & Schaefer (1991) scattered moonlight: function of lunar phase angle,
                   moon and sky zenith angles, separation and extinction k; accuracy reported 8-23%
                   ([paper](https://cta-redmine.irap.omp.eu/attachments/download/3619/1991PASP__103_1033K.pdf),
                   [revision](https://arxiv.org/pdf/2205.07773)), converted with V = 20.7233 - 1.08574 ln(B/34.08)
      L_twilight = 0 when Sun < -18°, modelled or gated otherwise
    cloud_eff(h) from section 6
    usable(h) = Sun < -18° AND cloud_eff < threshold AND SQM_eff above a floor

**Moon time** becomes two honest numbers: moon-free dark hours (moon below horizon) and the brightening
of SQM while it is up. The hero state follows the **best usable window tonight** (the Prime View idea,
minimum two hours) and the date arrows move the window (D2). A "right now" chip shows the state for the
current hour from the same function, so the two can never disagree about the method.

**Six states as rules on NELM, cloud and window (proposal, thresholds to tune with the owner):**

| State | Rule |
|---|---|
| Cloudy | c_eff > 70% across the best window (or no window) |
| Too much light | NELM_eff < about 4.2 (Zone 8-9) |
| Few stars | NELM_eff 4.2 to 5.0 or c_eff 50-70% |
| Planets visible | NELM_eff 5.0 to 5.8, planets above 10° in the window |
| Starry sky | NELM_eff 5.8 to 6.2 |
| Milky Way visible | SQM_eff at least 21.1 (r at most 1.28) with c_eff < 30% |

SQM 21.1 is the lower edge of Falchi's Milky Way loss band and equals Zone 3|4. The current code uses
21.3 and 19.1 (Bortle edges).

Retire `QualityCalculator`, `StargazingLogic` and the weighted 40/35/25 score; keep a continuous 0-100
"sky score" derived from NELM only if the design needs a number.

## 9. L5: the corpus

**Principles.** One canonical object record; stable IDs with cross-identifiers (SIMBAD/Wikidata/OpenNGC);
magnitude, surface brightness, size, type, coordinates with epoch, proper motion, distance; provenance
and licence per field; tiered availability.

**Tiers (proposal; sizes to be measured in a prototype).**

| Tier | Content | Source |
|---|---|---|
| Core, bundled | Bright stars to about mag 8-9 (Hipparcos/Tycho-2 identifiers), Messier/Caldwell/NGC/IC, planets, moons, constellations | ESA, OpenNGC |
| Region packs, downloadable | Fainter stars (Gaia, for example G < 14-16), galaxies, clusters, nebulae catalogues | Gaia DR3, HyperLEDA, SIMBAD |
| Live | Comets, asteroids, **interstellar objects** (1I/ʻOumuamua, 2I/Borisov, 3I/ATLAS discovered 2025-07-01 ([news](https://www.sci.news/astronomy/interstellar-object-3i-atlas-14041.html))), novae/supernovae, satellites | JPL SBDB API, MPC, CelesTrak GP data + SGP4 |

**Format.** Tile catalogues on a HEALPix grid with magnitude-ordered progressive detail. That is the
IVOA HiPS scheme for catalogues, built for 10⁹ to 10¹² sources
([HiPS paper](https://arxiv.org/pdf/1505.02291), [HiPSCat](https://pypi.org/project/hipscat/)). On device,
tiles live in one memory-mappable file or SQLite; the same tiles serve the list, the search and the map.

**Visibility intelligence: the differentiator.** For object o and observer (aperture, magnification):
compare the object's surface brightness and size against the sky's SQM_eff using a contrast-threshold
model (Crumey 2014, [MNRAS 442](https://arxiv.org/pdf/1405.4209), tested against laboratory data) and the
object's altitude and airmass. Output a visibility class and a contrast reserve, per hour. Check
[pyDeepSkyLog](https://pydeepskylog.readthedocs.io/en/latest/api.html) for reference implementations.
Stellarium does not do this.

## 10. L6: delivery and offline

What works today: Hive zone cache (1 year, per H3 cell, with stale fallback), location prefetch for saved
places, weather cache with 7-day entries and pruning, WorkManager/BGTaskScheduler sync every 24 h for
non-stale locations, on-device ephemeris, bundled catalogue.

Gaps: the 716 MB `zones.db` is described as a downloadable offline mode but is not wired; weather has no
offline forecast beyond the cache; no object packs.

Proposal: region packs for zones and corpus (continent or country), versioned, resumable, verified
(the SHA-256 check already exists in the pipeline); regenerate zones yearly with a changelog.

## 11. L7: the graphs, to document once L4 exists

| Graph | Today | Target |
|---|---|---|
| Conditions | Cloud % timeline, moon "interference" curve, Prime View window | Cloud opacity, ΔSQM from the moon in mag/arcsec², usable window |
| Visibility/altitude | Object altitude, moon curve, optimal windows (alt > 30 and interference < 30) | Altitude with airmass, ΔNELM from the moon, window where contrast reserve is positive |
| Atmospherics tiles | Seeing 1-10, darkness MPSAS, humidity, temperature | Seeing index, SQM_eff, extinction k |

## 12. Documentation plan for the website

New group "Sky science" after the proportion system. One page at a time, each with formulas in KaTeX,
tables computed from source, a source tab and a Dart tab, and a check that fails when constants drift
(the colour and proportion pages already work this way).

| Page | Blocked by |
|---|---|
| Astr zone scale | Decision 1 |
| Light pollution pipeline (VIIRS, skyglow, H3, zones.db) | Decision 1, calibration |
| Planets and the sky (ephemeris, moon, rise/set) | Decision 3 |
| Weather and cloud cover | none (describes what it is) |
| Sky states and sky score | Decisions 1, 2 |
| Graphs | L4 |
| Offline and sync | none |
| Corpus and visibility | Decision 4 |

## 13. Roadmap

A. **Decide** (this week): zone definition; ephemeris/licence route; Open-Meteo plan; data licence audit.
B. **Specify**: one-page specs for L1 and L4 with test vectors (Dart and Python must agree).
C. **Calibrate**: assemble SQM stations (Globe at Night CC BY and others), fit k and the kernel, publish the
   validation report, regenerate zones if the fit demands it.
D. **Build L4** as pure Dart with unit tests, then wire the hero state and graphs to it; retire dead scorers.
E. **Corpus pipeline**: canonical record, HEALPix tiling, region packs, visibility model prototype.
F. **Docs pages** in the order above, as each spec locks.
G. **Star map spike**: projection, culling by NELM, planets, Milky Way and horizon glow, performance on
   mid-range Android; decide the rendering approach (CustomPainter vs shaders vs a game engine).

## 14. Parity with Stellarium: what it takes (D4)

Everything Stellarium Mobile Plus ships has a free upstream, so parity is a data-engineering and rendering
job, not a licensing wall, **provided Astr is open source and its data packs are share-alike**.

| Stellarium capability | Free upstream | Note |
|---|---|---|
| 1.4-1.7 billion stars | Gaia DR3 (CC BY-SA 3.0 IGO) with Hipparcos/Tycho-2 | Tile by HEALPix; ship a core and region packs; host on object storage |
| 2-3 million deep-sky objects | OpenNGC (CC BY-SA 4.0), HyperLEDA, SIMBAD, NED | Audit each catalogue's redistribution terms before bulk packaging **(unverified)** |
| Planets, moons, comets, asteroids | JPL DE, JPL SBDB, MPC | Elements refreshed daily |
| Satellites | CelesTrak GP + SGP4 | Refresh daily |
| Sky imagery | CDS HiPS surveys, Gaia imagery | Licences vary per survey; audit **(unverified)** |
| Offline | Region packs | Stellarium's reduced set: about 2M stars, 2M DSOs, 10k asteroids |

Beating it: conditions-aware visibility per object (section 9), light-pollution-aware rendering (the map
shows the sky you would actually see), live transients and interstellar visitors, and honest data
provenance per object.

Hosting for a tip-funded project: Cloudflare R2 is already in use; check current pricing for
storage and egress before sizing packs **(unverified)**.

## 15. Remaining questions for the owner

1. Go-ahead to replace `LICENSE` with Apache-2.0 and add third-party notices (Open-Meteo/CAMS, EOG VNL,
   Gaia, OpenNGC, JPL, Globe at Night attributions).
2. Confirm with Open-Meteo that a free, open-source, tip-based app is non-commercial under their terms (their
   text names ads and subscriptions; tips are not mentioned), or plan to self-host their open-source server.
3. Sequence: which spec first (recommended: L1 zone spec with test vectors, then L4 synthesis).
4. Tipping mechanics per store (store tipping vs external Ko-fi link) differ by store policy; check before the
   first submission.
