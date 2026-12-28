# Fixed-sky qualification (Phase 16, CAT-07)

Status: 2026-12-20. Stars and deep-sky objects that the app already lists. The ten listed stars now move with their Hipparcos proper motion; the three deep-sky centres are the OpenNGC positions; constellations keep their stored directions. This record says what goes into each, what is corrected, what was compared and what is still open. The model and typed entry points are summarised in [the astronomy record](astronomy-replacement.md#fixed-sky-records--2026-12-19).

## Inputs

| Objects | Source and release | Frame, epoch, time scale | Fields used | Fields missing |
| --- | --- | --- | --- | --- |
| Sirius, Canopus, Arcturus, Vega, Capella, Rigel, Procyon, Betelgeuse, Altair, Aldebaran | Hipparcos main catalogue, CDS I/239, as packed in `assets/sky_map/bright.bin`. Credit: ESA, CC BY-NC 3.0 IGO | ICRS, J1991.25, TT | RA, Dec, mu alpha star (cos δ included), mu delta | Parallax (cleared, not extracted), radial velocity (not in I/239) |
| Andromeda Galaxy, Orion Nebula, Pleiades | OpenNGC v20260501 by Mattia Verga, CC BY-SA 4.0, held in the app's object list (`catalog_repository_impl.dart`) | J2000, stationary | RA, Dec of the catalogue centre | Motion (not applied) |
| Ten constellations | The stored direction in the object list, a label position and not a boundary. **Its source is not recorded** | J2000, stationary | RA, Dec | All motion |

`fixed_sky_seed_inputs.dart` finds a star's record by its stable seed id. Each record carries its HIP number, and a test matches that number to the object's name through `assets/sky_map/star_names.json` and to the values in `bright.bin`. `bright.bin` stores 32-bit numbers, so a position is rounded by less than 0.1″.

## Corrections

| Effect | Listed stars | Stationary centres |
| --- | --- | --- |
| Proper motion to each instant | Applied | None measured |
| Annual parallax | Not applied: no parallax is pinned. The largest parallax of any star is under 0.8″ | Not applied |
| Radial (perspective) velocity | Not applied | Not applied |
| Stellar and diurnal aberration | Applied | Applied |
| Precession, nutation, Earth rotation | IAU 2006/2000B, UT1 = UTC | Same |
| Gravitational light deflection | Not applied | Not applied |
| Refraction | Only the fixed −34′ rise and set altitude | Same |
| Orbital motion in a multiple system | Not modelled | — |

The evaluator also applies annual parallax and radial velocity when a record holds them. Only synthetic records exercise that today.

## Observer and coverage

| Item | Rule |
| --- | --- |
| Site | WGS84 latitude and longitude; a verified ellipsoidal height, or the recorded 0 m ground-site assumption |
| Operations | Position, civil-day rise and set with the day's altitude peak, 15-minute altitude curve |
| UTC range | 2000-01-01 to 2027-05-20, end excluded, plus DE442s coverage of the Earth. Phase 19 moved the end from 2027-02-27 to 2027-05-20 by a stated bound on UT1 − UTC, not by a new comparison, and the SOFA comparison below was not rerun for it ([extension ledger](data/astronomy-phase-19-extension.json)) |
| Outside the range | Typed unsupported date. No position is shown |
| Invalid record | Typed invalid input. No position is shown |
| Unknown distance | Null, zero or negative parallax: no annual parallax, no radial velocity effect |

## Independent comparison

The reference is IAU SOFA ANSI C, release 2023-10-11: `iauPmsafe` takes each record to J2000.0 and `iauAtco13` gives the observed direction with refraction off. Rise and set are bisected roots of the SOFA altitude at −34′. SOFA uses its own Earth ephemeris, IAU 2006/2000A precession and nutation and solar light deflection. Its precession and nutation share their origin with the ERFA-derived port in the app, so that part is parity. UT1 is taken as UTC and polar motion as zero on both sides, so the fixture holds no Earth-orientation data.

Cases: the ten listed stars; synthetic records for high proper motion with parallax and radial velocity, 89.99° declination, the right ascension wrap, a 750 mas parallax, motion without parallax, a negative parallax, and the three OpenNGC centres, which the generator reads from the hash-checked OpenNGC files. Four sites (Greenwich, Quito, Sydney, Tromsø) and four instants from 2000-01-02 to 2027-02-20.

| Compared | Cases | Limit, fixed before the comparison | Largest difference |
| --- | --- | --- | --- |
| Direction, `getFixedSkyPositionForSite` and `fixedSkyPosition` | 304 | 0.1″ | 0.029″ (Betelgeuse) |
| Rise and set, `fixedSkyDailyEvents` | 44 crossings in 24 days, two of them with none | 1 s | 0.033 s |
| Altitude curve, `fixedSkyTrajectory` | 49 samples, Arcturus at Greenwich | 0.1″ | Within limit |

The older CSPICE comparison of stored directions is unchanged ([event ledger](data/astronomy-phase-11-event-qualification.json), `star_reference.json`).

Agreement shows that the two implementations model the same thing. It says nothing about how accurate a catalogue value, the assumed UT1 or the refraction convention is.

Reproduce from the repository root. The SOFA archive and the two OpenNGC files are in the git-ignored `data/reference-cache/` ([ledger](observing-reference-inputs.md)); the script checks every input hash, builds SOFA in a temporary directory with the system C compiler and writes the fixture. On this host two runs were byte-identical.

```sh
python3 -I scripts/ephemeris/generate_fixed_sky_reference.py \
  data/reference-cache/sofa-2023-10-11/sofa_c-20231011.tar.gz \
  assets/sky_map/bright.bin data/reference-cache/openngc-v20260501 \
  test/fixtures/ephemeris/fixed_sky_sofa_reference.json
flutter test test/features/astronomy/data/fixed_sky_observing_test.dart
```

Python 3.12 or later is needed for the archive filter. The fixture records the compiler and host.

## What changed for the listed stars

Separation between the direction the list stores and the direction now used. It is the reason the change is made, not an accuracy figure.

| Star | HIP | At 2000 | At 2027 |
| --- | --- | --- | --- |
| Arcturus | 69673 | 2″ | 63″ |
| Sirius | 32349 | 1″ | 36″ |
| Procyon | 37279 | 2″ | 33″ |
| Altair | 97649 | 1″ | 18″ |
| Capella | 24608 | 1″ | 12″ |
| Vega | 91262 | 2″ | 10″ |
| Aldebaran | 21421 | 1″ | 5″ |
| Canopus, Rigel, Betelgeuse | 30438, 24436, 27989 | 1–2″ | under 2″ |

The object's rise and set and its visibility graph read the same record through the app's providers. A test runs both for Arcturus on three dates and finds rise or set more than 3 s from the stored-direction result.

## Deep-sky centres

The owner decided on 2026-12-20 to use OpenNGC for the three listed deep-sky objects. A catalogue centre is one point, not an edge, size or brightness claim. The values are CC BY-SA 4.0, credited in `NOTICE`, and are held to six decimal places of a degree. Magnitudes were not taken from the release.

| Object | OpenNGC entry | J2000 RA, Dec | Moved from the earlier stored centre |
| --- | --- | --- | --- |
| Andromeda Galaxy (M31) | `NGC0224`, `NGC.csv` | 00:42:44.35, +41:16:08.6 | 13″ |
| Orion Nebula (M42) | `NGC1976`, `NGC.csv` | 05:35:16.48, −05:23:22.8 | 35″ |
| Pleiades (M45) | `Mel022`, `addendum.csv` | 03:47:28.6, +24:06:19 | 395″ (6.6′) |

The earlier values (10.68, 41.27; 83.82, −5.38; 56.75, 24.12 degrees) had no recorded source. The Pleiades span about two degrees, so their centre depends on the definition; this is OpenNGC's. A test compares the object list with the centres read from the pinned files. The retired SQLite table in `assets/db/astr.db` holds its own older values; no calculation reads it, and it was not changed.

## Limits and open items

- **Multiple stars.** Sirius and Procyon are binaries. Straight-line motion from the 1991.25 catalogue values does not model the orbit, so an error of a few arcseconds is expected. This has not been compared with an orbit solution.
- **Parallax.** CDS I/239 parallax is cleared but not pinned. On 2026-12-19 one VizieR request answered 404 and one TAP request did not connect, so nothing was extracted.
- **Radial velocity.** Not available from the pinned source.
- **Catalogue uncertainty.** The formal errors of the records are not carried or shown.
- **Stored directions.** No recorded source for the constellation directions.
- **Not checked.** No observation of the sky, device run or release build was made for this change.
