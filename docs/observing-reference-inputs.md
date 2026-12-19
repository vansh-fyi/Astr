# Observing reference and identity inputs (Phase 16, CAT-07)

Status: 2026-12-19. This is the ledger of every outside input that Phase 16 may use to check a position, event or pass, or to list another planet's moons. It decides **who may do what with which version**. It holds no restricted raw data.

Check it with `python3 scripts/ephemeris/check_observing_reference_inputs.py --check-ledger` (audit and listing) and `--self-test` (audit plus proof that violations are rejected). After editing the ledger, run `--write-table`.

## Rules

- Each input records one disposition for each of four uses: `local_reference` (compare against it on a developer machine), `runtime_input` (the app uses it), `identity_distribution` (Astr ships or publishes identities taken from it) and `public_fixture` (derived values are committed to the repository).
- `eligible` needs evidence that names that input, that version and that use. Evidence for one use never covers another, and a new version needs new evidence.
- `pending` and `declined` carry a reason. `not-sought` means Phase 16 does not ask for that use. All three block it.
- A right to fetch is not a pinned input. Consuming an input also needs its hash (or, for a live provider, a hash per fetch).
- A terms page that could not be read leaves the use `pending`.

## Summary

<!-- observing-ledger:table:begin -->
| Input | Local reference | Runtime input | Identity distribution | Public fixture | Pinned | Plans |
| --- | --- | --- | --- | --- | --- | --- |
| `phase11-position-reference` | eligible | not-sought | not-sought | eligible | yes | 16-01 |
| `synthetic-unlicensed-reference` | pending | pending | pending | pending | no | 16-08 |
| `hipparcos-i239-listed-stars` | eligible | eligible | not-sought | eligible | yes | 16-01 |
| `hipparcos-i239-parallax` | eligible | eligible | not-sought | eligible | no | 16-01 |
| `openngc-listed-deep-sky` | eligible | eligible | not-sought | eligible | yes | 16-01 |
| `sofa-c` | eligible | not-sought | not-sought | eligible | yes | 16-01 |
| `iers-finals2000a` | eligible | not-sought | not-sought | pending | yes | 16-01, 16-03, 16-04 |
| `horizons-asteroid` | pending | declined | not-sought | not-sought | no | 16-03, 16-08 |
| `horizons-comet` | pending | declined | not-sought | not-sought | no | 16-03, 16-08 |
| `horizons-near-parabolic` | pending | declined | not-sought | not-sought | no | 16-03, 16-08 |
| `horizons-hyperbolic` | pending | declined | not-sought | not-sought | no | 16-03, 16-08 |
| `horizons-perturbed` | pending | declined | not-sought | not-sought | no | 16-03, 16-08 |
| `cspice-conics` | eligible | not-sought | not-sought | eligible | yes | 16-03 |
| `sbdb-live` | pending | pending | declined | declined | per fetch | 16-03, 16-05, 16-06, 16-08 |
| `celestrak-live` | eligible | eligible | declined | declined | per fetch | 16-05, 16-06, 16-08 |
| `vallado-sgp4-code` | eligible | pending | not-sought | not-sought | yes | 16-04 |
| `vallado-sgp4-agpl-repository` | not-sought | declined | not-sought | declined | no | 16-04 |
| `vallado-vectors` | eligible | not-sought | not-sought | pending | yes | 16-04 |
| `pass-reference` | eligible | not-sought | not-sought | eligible | yes | 16-04 |
| `ilrs-precise-orbits` | pending | not-sought | not-sought | not-sought | no | 16-04, 16-08 |
| `igs-final-orbits` | eligible | not-sought | not-sought | not-sought | no | 16-04, 16-08 |
| `matched-gp-windows` | pending | not-sought | not-sought | not-sought | no | 16-04, 16-08 |
| `jpl-satellite-identity` | eligible | not-sought | pending | pending | yes | 16-02 |
| `wgpsn-satellite-names` | eligible | not-sought | not-sought | not-sought | no | 16-02 |
<!-- observing-ledger:table:end -->

## The two controls

**Eligible: the Phase 11 position reference.** [The qualification record](data/astronomy-phase-11-qualification.json) pins `test/fixtures/ephemeris/phase11_topocentric_reference.json` by SHA-256. The checker recomputes that hash and compares it with the record. Local comparison is allowed by the NAIF rules and the [Phase 11 acceptance record](astronomy-replacement.md#phase-11-acceptance-record--2026-12-04). The committed fixture stays public under the same record. It is not app data, so `runtime_input` is refused even though its evidence exists.

**Blocked: a synthetic counterexample.** A made-up orbit table with no stated terms goes through the same audit and is refused for all four uses.

## What stays open and what still runs

Nothing below stops deterministic work. A blocked input leaves its named qualification row open and no product limit is claimed for it.

| Open input | Left open | Still runs |
| --- | --- | --- |
| Horizons per conic case, SBDB solutions | Small-body position and event tolerance per case (16-03); live SBDB smoke (16-08) | CSPICE comparison on synthetic elements; injected-transport client tests |
| SGP4 port grant | Porting the published code (16-04) | An implementation written from the published equations, checked with locally run vectors |
| Vallado vectors as fixtures | Committing the verification cases | Running them locally from the hashed package; committed synthetic cases |
| ILRS orbits, matched GP windows | Satellite element-age limit and measured tolerance, low orbits first (16-04, 16-08) | TEME, frame and pass logic on vectors and synthetic elements |
| Natural-satellite snapshot | Listing real moons in the app (16-02) | The directory over synthetic records, production capability off |

## Findings from this audit

- The [JPL SSD FAQ](https://ssd.jpl.nasa.gov/faq.html) now says no permission is needed and the site's data are considered public domain, with a citation and no implied endorsement. [The source matrix](data/catalogue-source-matrix.json) and [the catalogue specification](catalogue-spec.md) still record the older wording that asks publishers for permission. Neither is changed here, and the live-only decision for SBDB stands.
- The [CelesTrak GitHub repository](https://github.com/CelesTrak/fundamentals-of-astrodynamics) with Vallado's code is AGPL-3.0. It must not be the source of a port. The [AIAA 2006-6753 package](https://celestrak.org/publications/AIAA/2006-6753/) comes with a different statement, quoted below.
- The AIAA package holds Fortran, Java and MATLAB expected outputs. No C++ `tcppver.out` was found in it.
- No data reuse licence was found for the IERS series. The rows Phase 11 already committed are unchanged; new rows in new fixtures are `pending`.
- The bundled Sky Map data holds position and proper motion for all ten listed stars, but no parallax. The coordinates in the app's current object list have no recorded source.
- The two JPL satellite pages agree after reconciliation: 459 satellites with NAIF codes, plus S/2009 S1 in the discovery list with no code. Two names are spelled differently (Megaclite, Philophrosyne) and Puck has two element rows. The discovery page's footer still reads 2023-May-23.

## How this audit was done

Public terms, licence and documentation pages were read on 2026-12-19 by unauthenticated GET with no personal detail. The SOFA C archive and the AIAA 2006-6753 package were downloaded to a temporary directory only to hash and list them; nothing in them was run. The two JPL satellite pages were read and hashed. Nothing downloaded is committed. No Horizons, SBDB or GP data request was made, no correspondence was sent and no production service was called.

Not readable: the USGS policy pages and the NASA Earthdata pages answered 403, and the CDDIS policy address answered 404. The IERS legal page states a liability disclaimer only. That SpiceyPy 8.2.0 exposes `evsgp4` was not checked (plan 16-04).

## Ledger

<!-- observing-ledger:json:begin -->
```json
{
  "schema": 1,
  "as_of": "2026-12-19",
  "evidence": {
    "naif-rules": {
      "kind": "source-terms",
      "ref": "https://naif.jpl.nasa.gov/naif/rules.html",
      "date": "2026-12-19",
      "says": "SPICE kernels on the NAIF server may be downloaded and used by anyone, unmodified kernels may be redistributed, and use in commercial products is allowed. The page lists no restriction on numbers computed with the Toolkit.",
      "covers": {
        "phase11-position-reference": {"version": "phase11-2026-12-04", "operations": ["local_reference"]},
        "cspice-conics": {"version": "SpiceyPy 8.2.0 / CSPICE N0067", "operations": ["local_reference", "public_fixture"]},
        "pass-reference": {"version": "SpiceyPy 8.2.0 + pyerfa 2.0.1.5", "operations": ["local_reference", "public_fixture"]}
      }
    },
    "phase11-record": {
      "kind": "repository-record",
      "ref": "docs/astronomy-replacement.md, Phase 11 acceptance record",
      "date": "2026-12-04",
      "says": "The committed references were reproduced byte for byte from pinned inputs and accepted. The repository already carries them.",
      "covers": {
        "phase11-position-reference": {"version": "phase11-2026-12-04", "operations": ["local_reference", "public_fixture"]},
        "iers-finals2000a": {"version": "2026-11-26", "operations": ["local_reference"]}
      }
    },
    "esa-terms": {
      "kind": "source-terms",
      "ref": "https://www.cosmos.esa.int/web/hipparcos/catalogues and https://www.cosmos.esa.int/web/esdc/terms-and-conditions",
      "date": "2026-12-19",
      "says": "Distributed under CC BY-NC 3.0 IGO with Credit: ESA. Open and free to use with acknowledgement; commercial use, including indirect financial gain, needs authorisation first.",
      "covers": {
        "hipparcos-i239-listed-stars": {"version": "I/239", "operations": ["local_reference", "runtime_input", "public_fixture"]},
        "hipparcos-i239-parallax": {"version": "I/239", "operations": ["local_reference", "runtime_input", "public_fixture"]}
      }
    },
    "esa-position": {
      "kind": "existing-decision",
      "ref": "docs/catalogue-spec.md, section 2",
      "date": "2026-12-06",
      "says": "A bundled bright subset and Hipparcos serve the core, under ESA CC BY-NC 3.0 IGO with credit.",
      "covers": {
        "hipparcos-i239-listed-stars": {"version": "I/239", "operations": ["runtime_input"]},
        "hipparcos-i239-parallax": {"version": "I/239", "operations": ["runtime_input"]}
      }
    },
    "openngc-licence": {
      "kind": "source-terms",
      "ref": "https://github.com/mattiaverga/OpenNGC (README at tag v20260501)",
      "date": "2026-12-19",
      "says": "OpenNGC is released under CC-BY-SA-4.0.",
      "covers": {
        "openngc-listed-deep-sky": {"version": "v20260501", "operations": ["local_reference", "runtime_input", "public_fixture"]}
      }
    },
    "sofa-licence": {
      "kind": "source-terms",
      "ref": "https://www.iausofa.org/terms-and-conditions",
      "date": "2026-12-19",
      "says": "Anyone may use the SOFA software for any purpose free of charge. Derived code must be marked, renamed and described.",
      "covers": {
        "sofa-c": {"version": "2023-10-11", "operations": ["local_reference", "public_fixture"]}
      }
    },
    "erfa-licence": {
      "kind": "source-terms",
      "ref": "NOTICE, ERFA licence (BSD-3-Clause)",
      "date": "2026-12-19",
      "says": "ERFA may be used and redistributed with its notice.",
      "covers": {
        "pass-reference": {"version": "SpiceyPy 8.2.0 + pyerfa 2.0.1.5", "operations": ["local_reference", "public_fixture"]}
      }
    },
    "celestrak-policy": {
      "kind": "source-terms",
      "ref": "https://celestrak.org/usage-policy.php (updated 2026-11-16)",
      "date": "2026-12-19",
      "says": "Download only what is needed, when it is used, once per update (GP every 2 hours, CSV preferred); stop on any non-200. No redistribution licence is stated.",
      "covers": {
        "celestrak-live": {"version": "GP CSV and SATCAT", "operations": ["local_reference", "runtime_input"]}
      }
    },
    "live-only-decision": {
      "kind": "existing-decision",
      "ref": ".planning/phases/16-per-family-observing-support/16-CONTEXT.md, D-09",
      "date": "2026-12-19",
      "says": "Build the live fetching in this phase from JPL SBDB and CelesTrak. Live-only: Astr hosts and publishes none of it.",
      "covers": {
        "celestrak-live": {"version": "GP CSV and SATCAT", "operations": ["runtime_input"]}
      }
    },
    "vallado-faq": {
      "kind": "source-terms",
      "ref": "https://celestrak.org/publications/AIAA/2006-6753/faq.php",
      "date": "2026-12-19",
      "says": "There is no license associated with the code and you may use it for any purpose, personal or commercial, as you wish. We ask only that you include citations in your documentation and source code.",
      "covers": {
        "vallado-sgp4-code": {"version": "AIAA-2006-6753.zip, newest member 2022-12-14", "operations": ["local_reference"]},
        "vallado-vectors": {"version": "AIAA-2006-6753.zip, newest member 2022-12-14", "operations": ["local_reference"]}
      }
    },
    "igs-terms": {
      "kind": "source-terms",
      "ref": "https://igs.org/wp-content/uploads/2020/09/IGS-Data-and-Product-Disclaimer-and-Terms-of-Use-200805.pdf",
      "date": "2026-12-19",
      "says": "IGS data and products are openly available for use without restriction and free of cost; users cite and attribute them.",
      "covers": {
        "igs-final-orbits": {"version": "final SP3, windows unselected", "operations": ["local_reference"]}
      }
    },
    "jpl-ssd-faq": {
      "kind": "source-terms",
      "ref": "https://ssd.jpl.nasa.gov/faq.html",
      "date": "2026-12-19",
      "says": "No permissions are needed. The data provided on this site are considered public domain. No endorsement may be implied; cite the source and mark modifications.",
      "covers": {
        "jpl-satellite-identity": {"version": "pages as read 2026-12-19", "operations": ["local_reference"]}
      }
    },
    "wgpsn-faq": {
      "kind": "source-terms",
      "ref": "https://planetarynames.wr.usgs.gov/Page/FAQ",
      "date": "2026-12-19",
      "says": "Everything in the Gazetteer of Planetary Nomenclature is in the public domain.",
      "covers": {
        "wgpsn-satellite-names": {"version": "gazetteer as published 2026-12-19", "operations": ["local_reference"]}
      }
    }
  },
  "inputs": [
    {
      "id": "phase11-position-reference",
      "role": "control-eligible",
      "source": "Astr Phase 11 topocentric position reference: CSPICE azlcpo on DE442s with ITRF93",
      "version": "phase11-2026-12-04",
      "manifest": "docs/data/astronomy-phase-11-qualification.json",
      "provenance": {"path": "test/fixtures/ephemeris/phase11_topocentric_reference.json", "sha256": "ace473dc8e270759c9d5ca4146dbd3c195337c3cd34c211c68589497d648fca1"},
      "relevance": {"frame": "Topocentric altitude and azimuth, geometric, CN+S, no refraction", "time": "UTC 2000-01-01 to 2027-02-27 exclusive", "site": "Nine WGS84 sites with stated heights"},
      "terms": "NAIF rules; the embedded IERS rows rest on the Phase 11 record only.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["naif-rules", "phase11-record"]},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "eligible", "evidence": ["phase11-record"]}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-01"],
      "blocked": "Nothing for the two eligible uses."
    },
    {
      "id": "synthetic-unlicensed-reference",
      "role": "control-blocked",
      "source": "Synthetic counterexample: an orbit table with no stated terms",
      "version": "synthetic-1",
      "provenance": {"missing": "No artefact exists."},
      "relevance": {"frame": "Unstated", "time": "Unstated", "site": "Unstated"},
      "terms": "None.",
      "operations": {
        "local_reference": {"disposition": "pending", "reason": "No terms."},
        "runtime_input": {"disposition": "pending", "reason": "No terms."},
        "identity_distribution": {"disposition": "pending", "reason": "No terms."},
        "public_fixture": {"disposition": "pending", "reason": "No terms."}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-08"],
      "blocked": "Every use."
    },
    {
      "id": "hipparcos-i239-listed-stars",
      "role": "fixed-sky-star-records",
      "source": "Hipparcos main catalogue (CDS I/239), ten listed stars matched to HIP numbers through assets/sky_map/star_names.json; Credit: ESA",
      "version": "I/239",
      "provenance": {"path": "assets/sky_map/bright.bin", "sha256": "563d9de3b613d574efdf0a177a53bd6917a22c471a5bd6a4cf8c3210cfcc7dc7"},
      "relevance": {"frame": "ICRS position and proper motion (pmRA includes cos Dec)", "time": "Catalogue epoch J1991.25", "site": "Barycentric; the site enters on evaluation"},
      "terms": "CC BY-NC 3.0 IGO, credit ESA, never relabelled, strictly non-commercial.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["esa-terms"]},
        "runtime_input": {"disposition": "eligible", "evidence": ["esa-terms", "esa-position"]},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "eligible", "evidence": ["esa-terms"]}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-01"],
      "blocked": "Nothing for position and proper motion. Radial velocity is not in I/239 and stays missing."
    },
    {
      "id": "hipparcos-i239-parallax",
      "role": "fixed-sky-star-parallax",
      "source": "Hipparcos main catalogue (CDS I/239), parallax column for the listed stars; Credit: ESA",
      "version": "I/239",
      "provenance": {"missing": "The bundled packing drops parallax. Extract and hash it before use."},
      "relevance": {"frame": "Annual parallax in milliarcseconds", "time": "Catalogue epoch J1991.25", "site": "Barycentric"},
      "terms": "As for the listed stars.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["esa-terms"]},
        "runtime_input": {"disposition": "eligible", "evidence": ["esa-terms", "esa-position"]},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "eligible", "evidence": ["esa-terms"]}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-01"],
      "blocked": "Parallax until the extract is pinned here."
    },
    {
      "id": "openngc-listed-deep-sky",
      "role": "fixed-sky-deep-sky-records",
      "source": "OpenNGC centres for the listed M31, M42 and M45",
      "version": "v20260501",
      "provenance": {"files": {"NGC.csv": "840fe0c9ee1332e551b2e722a0e92726cd7b157914a3d2177602832aadd3aa9e", "addendum.csv": "1d8f0914e643ada325a5a94d88d8fefad6a4937a2f77cc34f21483af22b11983"}},
      "relevance": {"frame": "J2000 catalogue centre, no motion; not an edge or extent", "time": "Stationary", "site": "The site enters on evaluation"},
      "terms": "CC BY-SA 4.0 with credit; copied records keep the share-alike licence.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["openngc-licence"]},
        "runtime_input": {"disposition": "eligible", "evidence": ["openngc-licence"]},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "eligible", "evidence": ["openngc-licence"]}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-01"],
      "blocked": "Nothing. The files are not in the repository and must match these hashes."
    },
    {
      "id": "sofa-c",
      "role": "sofa-reference",
      "source": "IAU SOFA ANSI C library, sofa_c-20231011tar.gz from iausofa.org",
      "version": "2023-10-11",
      "provenance": {"files": {"sofa_c-20231011.tar.gz": "d9c10833cae8b4d9361a0ffda31ec361fd1262362025bec4d4e51a880150ace2"}},
      "relevance": {"frame": "ICRS space motion (pmsafe, starpm) and observed place with refraction off", "time": "TDB and UTC as the routines state", "site": "WGS84"},
      "terms": "SOFA Software License. Production code keeps using the ERFA-derived port.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["sofa-licence"]},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "eligible", "evidence": ["sofa-licence"]}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-01"],
      "blocked": "Nothing."
    },
    {
      "id": "iers-finals2000a",
      "role": "earth-orientation",
      "source": "IERS Bulletin A series finals2000A.all (USNO copy), UT1 minus UTC",
      "version": "2026-11-26",
      "provenance": {"files": {"finals2000A.all": "341b52348ea8ce02ca137744a7072c60504fc27d69a2a57b02d891daaa8ccfe4"}},
      "relevance": {"frame": "Earth rotation", "time": "Measured rows to 2026-11-26, predictions after", "site": "All sites"},
      "terms": "No data reuse licence located.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["phase11-record"]},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "pending", "reason": "New rows in new fixtures: no reuse licence located. Phase 11's committed rows are covered by the control."}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-01", "16-03", "16-04"],
      "blocked": "New committed fixtures that embed IERS rows."
    },
    {
      "id": "horizons-asteroid",
      "role": "horizons-asteroid",
      "source": "JPL Horizons airless topocentric output for one ordinary asteroid, with its matching SBDB solution",
      "version": "unselected",
      "provenance": {"missing": "Nothing acquired."},
      "relevance": {"frame": "Airless topocentric altitude and azimuth", "time": "UTC output against a TDB osculation epoch", "site": "WGS84, matching the calculation"},
      "terms": "SSD FAQ: public domain. API fair use: one request at a time and a User-Agent with contact information.",
      "operations": {
        "local_reference": {"disposition": "pending", "reason": "No contact approved for the API User-Agent and no owner-supplied export."},
        "runtime_input": {"disposition": "declined", "reason": "Horizons is not a runtime dependency (catalogue specification, section 9)."},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-03", "16-08"],
      "blocked": "Asteroid position and event tolerance."
    },
    {
      "id": "horizons-comet",
      "role": "horizons-comet",
      "source": "JPL Horizons airless topocentric output for one ordinary comet, with its matching SBDB solution",
      "version": "unselected",
      "provenance": {"missing": "Nothing acquired."},
      "relevance": {"frame": "Airless topocentric altitude and azimuth", "time": "UTC output against a TDB osculation epoch", "site": "WGS84, matching the calculation"},
      "terms": "As for the asteroid case.",
      "operations": {
        "local_reference": {"disposition": "pending", "reason": "No contact approved for the API User-Agent and no owner-supplied export."},
        "runtime_input": {"disposition": "declined", "reason": "Horizons is not a runtime dependency (catalogue specification, section 9)."},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-03", "16-08"],
      "blocked": "Comet position and event tolerance."
    },
    {
      "id": "horizons-near-parabolic",
      "role": "horizons-near-parabolic",
      "source": "JPL Horizons airless topocentric output for one real near-parabolic comet, with its matching SBDB solution",
      "version": "unselected",
      "provenance": {"missing": "Nothing acquired."},
      "relevance": {"frame": "Airless topocentric altitude and azimuth", "time": "UTC output against a TDB osculation epoch", "site": "WGS84, matching the calculation"},
      "terms": "As for the asteroid case.",
      "operations": {
        "local_reference": {"disposition": "pending", "reason": "No contact approved for the API User-Agent and no owner-supplied export."},
        "runtime_input": {"disposition": "declined", "reason": "Horizons is not a runtime dependency (catalogue specification, section 9)."},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-03", "16-08"],
      "blocked": "Near-parabolic position and event tolerance."
    },
    {
      "id": "horizons-hyperbolic",
      "role": "horizons-hyperbolic",
      "source": "JPL Horizons airless topocentric output for one real hyperbolic object, with its matching SBDB solution",
      "version": "unselected",
      "provenance": {"missing": "Nothing acquired."},
      "relevance": {"frame": "Airless topocentric altitude and azimuth", "time": "UTC output against a TDB osculation epoch", "site": "WGS84, matching the calculation"},
      "terms": "As for the asteroid case.",
      "operations": {
        "local_reference": {"disposition": "pending", "reason": "No contact approved for the API User-Agent and no owner-supplied export."},
        "runtime_input": {"disposition": "declined", "reason": "Horizons is not a runtime dependency (catalogue specification, section 9)."},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-03", "16-08"],
      "blocked": "Hyperbolic position and event tolerance."
    },
    {
      "id": "horizons-perturbed",
      "role": "horizons-perturbed",
      "source": "JPL Horizons airless topocentric output for one perturbation or close-approach stress case, with its matching SBDB solution",
      "version": "unselected",
      "provenance": {"missing": "Nothing acquired."},
      "relevance": {"frame": "Airless topocentric altitude and azimuth", "time": "UTC output against a TDB osculation epoch", "site": "WGS84, matching the calculation"},
      "terms": "As for the asteroid case.",
      "operations": {
        "local_reference": {"disposition": "pending", "reason": "No contact approved for the API User-Agent and no owner-supplied export."},
        "runtime_input": {"disposition": "declined", "reason": "Horizons is not a runtime dependency (catalogue specification, section 9)."},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-03", "16-08"],
      "blocked": "The two-body limit under perturbation."
    },
    {
      "id": "cspice-conics",
      "role": "cspice-conics",
      "source": "CSPICE two-body propagation (prop2b, conics) on synthetic elements",
      "version": "SpiceyPy 8.2.0 / CSPICE N0067",
      "cases": ["elliptic", "near-parabolic-below", "near-parabolic-above", "parabolic", "hyperbolic"],
      "provenance": {"files": {"spiceypy-8.2.0-cp314-cp314-macosx_11_0_arm64.whl": "f356e910bc5a080a898e234c077cd7b500e29bd81215f8063d27698d48a6b55d"}},
      "relevance": {"frame": "Inertial Cartesian state", "time": "TDB offsets before and after the epoch", "site": "None; state comparison only"},
      "terms": "NAIF rules. Agreement is model comparison, not physical accuracy.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["naif-rules"]},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "eligible", "evidence": ["naif-rules"]}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-03"],
      "blocked": "Nothing for synthetic elements."
    },
    {
      "id": "sbdb-live",
      "role": "live-sbdb",
      "source": "JPL SBDB lookup API, called from the device",
      "version": "API 1.3",
      "provenance": {"live": "Solution identifier, epoch, fetch time and payload hash per fetch."},
      "relevance": {"frame": "Heliocentric ecliptic elements as the response states", "time": "TDB osculation epoch", "site": "None"},
      "terms": "API fair use: one request at a time, cache, back off, and a User-Agent with product, version and contact. No embedding in a website.",
      "operations": {
        "local_reference": {"disposition": "pending", "reason": "No contact approved for the User-Agent."},
        "runtime_input": {"disposition": "pending", "reason": "No contact approved for the User-Agent. Clients are built and tested with injected transports."},
        "identity_distribution": {"disposition": "declined", "reason": "Live-only: Astr publishes none of it (D-09)."},
        "public_fixture": {"disposition": "declined", "reason": "Live-only: Astr publishes none of it (D-09)."}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-03", "16-05", "16-06", "16-08"],
      "blocked": "Any live SBDB call."
    },
    {
      "id": "celestrak-live",
      "role": "live-celestrak",
      "source": "CelesTrak GP and SATCAT, called from the device",
      "version": "GP CSV and SATCAT",
      "provenance": {"live": "Element epoch, fetch time and payload hash per fetch."},
      "relevance": {"frame": "TEME mean elements", "time": "UTC element epoch", "site": "None"},
      "terms": "Usage policy. Device calls only, stop on any non-200.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["celestrak-policy"]},
        "runtime_input": {"disposition": "eligible", "evidence": ["celestrak-policy", "live-only-decision"]},
        "identity_distribution": {"disposition": "declined", "reason": "Live-only: Astr publishes none of it (D-09)."},
        "public_fixture": {"disposition": "declined", "reason": "Live-only: Astr publishes none of it (D-09)."}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-05", "16-06", "16-08"],
      "blocked": "Publication of any payload. The native smoke call still waits for plan 16-08's opt-in."
    },
    {
      "id": "vallado-sgp4-code",
      "role": "sgp4-implementation",
      "source": "SGP4 source from AIAA 2006-6753 (Vallado, Crawford, Hujsak, Kelso); SGP4.cpp SHA-256 2ee7ad0e8f201e8251894083fe21e33a7aace2f43c871bf04357eb44a891b06e",
      "version": "AIAA-2006-6753.zip, newest member 2022-12-14",
      "provenance": {"files": {"AIAA-2006-6753.zip": "3642043b706c76be87cf012db3f22e04da6b80498d00f515e51879e0ffadc115"}},
      "relevance": {"frame": "TEME state from mean elements", "time": "Minutes from the UTC element epoch", "site": "None"},
      "terms": "Publisher statement: no licence, any use, citation requested. It does not name copying, modification or redistribution.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["vallado-faq"]},
        "runtime_input": {"disposition": "pending", "reason": "A Dart port redistributes a modified copy. The owner accepts the statement for that or names another source."},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-04"],
      "blocked": "Porting this code into the app."
    },
    {
      "id": "vallado-sgp4-agpl-repository",
      "role": "rejected-implementation",
      "source": "github.com/CelesTrak/fundamentals-of-astrodynamics, main branch",
      "version": "LICENSE blob 009e856e42bc6442f99b157bd99352b7ffcf52d1",
      "provenance": {"missing": "Licence file read only; no code acquired."},
      "relevance": {"frame": "TEME", "time": "UTC element epoch", "site": "None"},
      "terms": "AGPL-3.0.",
      "operations": {
        "local_reference": {"disposition": "not-sought"},
        "runtime_input": {"disposition": "declined", "reason": "Copyleft code does not ship in the app (website/AGENTS.md, product context)."},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "declined", "reason": "Copyleft files are not copied into the repository."}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-04"],
      "blocked": "Use as a port or vector source."
    },
    {
      "id": "vallado-vectors",
      "role": "vallado-vectors",
      "source": "SGP4-VER.TLE with tforverf.out and tmatverDec2015.out from the AIAA 2006-6753 package",
      "version": "AIAA-2006-6753.zip, newest member 2022-12-14",
      "provenance": {"files": {"SGP4-VER.TLE": "d246d1d9d768ace445a38a965713fa9ba52d80fd8a41a0502ff83d7acffe2881", "tforverf.out": "cbe6f3ed115de11e0fe0a803910a3f99d41ccf2bb678881836b1cb5fee1efec7", "tmatverDec2015.out": "60dc65d67b6713840f4abbe4203f204016d465ad2d74dde73c1aa622df8414b7"}},
      "relevance": {"frame": "TEME position and velocity, near-Earth and deep-space cases", "time": "Minutes from each element epoch", "site": "None"},
      "terms": "The publisher statement speaks of the code; the element sets originate from US space-surveillance data.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["vallado-faq"]},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "pending", "reason": "Committing the element sets and expected states is not clearly covered."}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-04"],
      "blocked": "Committed verification vectors."
    },
    {
      "id": "pass-reference",
      "role": "pass-reference",
      "source": "Independent pass reference to be written: CSPICE SGP4 and ERFA sidereal time with a dense bisection search",
      "version": "SpiceyPy 8.2.0 + pyerfa 2.0.1.5",
      "provenance": {"files": {"spiceypy-8.2.0-cp314-cp314-macosx_11_0_arm64.whl": "f356e910bc5a080a898e234c077cd7b500e29bd81215f8063d27698d48a6b55d", "pyerfa-2.0.1.5-cp39-abi3-macosx_11_0_arm64.whl": "be1aeb70390dd03a34faf96749d5cabc58437410b4aab7213c512323932427df"}},
      "relevance": {"frame": "TEME to Earth-fixed to topocentric, geometric", "time": "UTC with stated UT1", "site": "WGS84"},
      "terms": "NAIF rules and BSD-3. Outputs also carry the terms of the element sets fed in.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["naif-rules", "erfa-licence"]},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "eligible", "evidence": ["naif-rules", "erfa-licence"]}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-04"],
      "blocked": "Nothing for synthetic element sets. Other elements keep their own disposition."
    },
    {
      "id": "ilrs-precise-orbits",
      "role": "ilrs-orbits",
      "source": "ILRS precise orbit products from CDDIS or EDC",
      "version": "unselected",
      "provenance": {"missing": "Nothing acquired."},
      "relevance": {"frame": "Terrestrial frame, centre of mass", "time": "Product time scale, converted to UTC", "site": "None; orbit comparison"},
      "terms": "No reuse terms located.",
      "operations": {
        "local_reference": {"disposition": "pending", "reason": "No reuse terms located on the ILRS pages read and the data-centre policy pages could not be read."},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-04", "16-08"],
      "blocked": "Physical age error for low orbits."
    },
    {
      "id": "igs-final-orbits",
      "role": "igs-orbits",
      "source": "IGS final GNSS orbit products (SP3)",
      "version": "final SP3, windows unselected",
      "provenance": {"missing": "No window selected or acquired."},
      "relevance": {"frame": "IGS terrestrial frame, centre of mass", "time": "GPS time, converted to UTC", "site": "None; orbit comparison"},
      "terms": "Open use without restriction, with citation. Publish measured residuals, not the files.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["igs-terms"]},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-04", "16-08"],
      "blocked": "Use until a window's files are hashed here. Covers medium orbits only."
    },
    {
      "id": "matched-gp-windows",
      "role": "matched-gp-windows",
      "source": "Element sets from the same dates and objects as the ILRS and IGS windows",
      "version": "unselected",
      "provenance": {"missing": "Nothing acquired."},
      "relevance": {"frame": "TEME mean elements", "time": "Epochs inside the orbit windows", "site": "None"},
      "terms": "Depends on the route. Space-Track needs the owner's account; its page records a blanket approval to redistribute basic element data with citation.",
      "operations": {
        "local_reference": {"disposition": "pending", "reason": "Route not chosen: forward capture from CelesTrak, the owner's Space-Track account, or sets the owner supplies."},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-04", "16-08"],
      "blocked": "Satellite element-age limit and measured tolerance."
    },
    {
      "id": "jpl-satellite-identity",
      "role": "natural-satellite-identity",
      "source": "JPL SSD planetary satellite mean-element table (NAIF codes) and discovery table (IAU numbers, names, provisional designations)",
      "version": "pages as read 2026-12-19",
      "provenance": {"files": {"ssd.jpl.nasa.gov/sats/elem/": "52c7f383c284bc9300fd151758d1df80c43993e3d1b1a1143554430c80032ed5", "ssd.jpl.nasa.gov/sats/discovery.html": "4836d801269036704bcc685000d198d92a3eb36dc9622b298b3e7c94d8c0daa5"}},
      "relevance": {"frame": "Identity only; mean elements are never used for positions", "time": "A dated listing", "site": "None"},
      "terms": "SSD FAQ: public domain, cite JPL SSD, imply no endorsement.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["jpl-ssd-faq"]},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "pending", "reason": "The owner has not selected a snapshot for distribution."},
        "public_fixture": {"disposition": "pending", "reason": "Follows the distribution choice."}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-02"],
      "blocked": "Listing and searching real moons in the app."
    },
    {
      "id": "wgpsn-satellite-names",
      "role": "identity-cross-check",
      "source": "IAU WGPSN Gazetteer, planet and satellite names and discoverers",
      "version": "gazetteer as published 2026-12-19",
      "provenance": {"missing": "Page read for assessment; no snapshot pinned."},
      "relevance": {"frame": "Names only; no NAIF codes and no unnamed satellites", "time": "A dated listing", "site": "None"},
      "terms": "Public domain.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["wgpsn-faq"]},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-02"],
      "blocked": "Use as the directory: it cannot supply exact identifiers or the full listing."
    }
  ]
}
```
<!-- observing-ledger:json:end -->
