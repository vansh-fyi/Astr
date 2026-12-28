# Observing reference and identity inputs (Phase 16 CAT-07, Phase 17 ISS-04)

Status: 2026-12-20. This is the ledger of every outside input that Phases 16 and 17 may use to check a position, event or pass, or to list another planet's moons. It decides **who may do what with which version**. It holds no restricted raw data.

Check it with `python3 scripts/ephemeris/check_observing_reference_inputs.py --check-ledger` (audit and listing) and `--self-test` (audit plus proof that violations are rejected). After editing the ledger, run `--write-table`.

## Rules

- Each input records one disposition for each of four uses: `local_reference` (compare against it on a developer machine), `runtime_input` (the app uses it), `identity_distribution` (Astr ships or publishes identities taken from it) and `public_fixture` (derived values are committed to the repository).
- `eligible` needs evidence that names that input, that version and that use. Evidence for one use never covers another, and a new version needs new evidence.
- `pending` and `declined` carry a reason. `not-sought` means the phase does not ask for that use. All three block it.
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
| `horizons-asteroid` | eligible | declined | not-sought | not-sought | yes | 16-03, 16-08 |
| `horizons-comet` | eligible | declined | not-sought | not-sought | yes | 16-03, 16-08 |
| `horizons-near-parabolic` | eligible | declined | not-sought | not-sought | yes | 16-03, 16-08 |
| `horizons-hyperbolic` | eligible | declined | not-sought | not-sought | yes | 16-03, 16-08 |
| `horizons-perturbed` | eligible | declined | not-sought | not-sought | yes | 16-03, 16-08 |
| `cspice-conics` | eligible | not-sought | not-sought | eligible | yes | 16-03 |
| `sbdb-live` | eligible | eligible | declined | declined | per fetch | 16-03, 16-05, 16-06, 16-08 |
| `celestrak-live` | eligible | eligible | declined | declined | per fetch | 16-05, 16-06, 16-08 |
| `vallado-sgp4-code` | eligible | eligible | not-sought | not-sought | yes | 16-04 |
| `vallado-sgp4-agpl-repository` | not-sought | declined | not-sought | declined | no | 16-04 |
| `vallado-vectors` | eligible | not-sought | not-sought | eligible | yes | 16-04 |
| `pass-reference` | eligible | not-sought | not-sought | eligible | yes | 16-04 |
| `ilrs-precise-orbits` | eligible | not-sought | not-sought | not-sought | no | 16-04, 16-08 |
| `igs-final-orbits` | eligible | not-sought | not-sought | not-sought | no | 16-04, 16-08 |
| `matched-gp-windows` | eligible | not-sought | not-sought | not-sought | yes | 16-04, 16-08 |
| `jpl-satellite-identity` | eligible | not-sought | eligible | eligible | yes | 16-02 |
| `wgpsn-satellite-names` | eligible | not-sought | not-sought | not-sought | no | 16-02 |
| `iss-gp-capture` | eligible | not-sought | declined | declined | yes | 17-01, 17-07 |
| `nasa-iss-oem` | eligible | declined | not-sought | not-sought | yes | 17-01, 17-07 |
<!-- observing-ledger:table:end -->

## The two controls

**Eligible: the Phase 11 position reference.** [The qualification record](data/astronomy-phase-11-qualification.json) pins `test/fixtures/ephemeris/phase11_topocentric_reference.json` by SHA-256. The checker recomputes that hash and compares it with the record. Local comparison is allowed by the NAIF rules and the [Phase 11 acceptance record](astronomy-replacement.md#phase-11-acceptance-record--2026-12-04). The committed fixture stays public under the same record. It is not app data, so `runtime_input` is refused even though its evidence exists.

**Blocked: a synthetic counterexample.** A made-up orbit table with no stated terms goes through the same audit and is refused for all four uses.

## Owner approvals, 2026-12-19

The five open decisions were put to the owner with a recommendation for each. The reply, verbatim: "go with the what you think its best. if somthing needs to be fetched, cache it." The recommendations therefore apply, by delegation, at exactly this scope.

| Decision | Approved | Not approved, or left open |
| --- | --- | --- |
| A | Horizons as a local reference; SBDB as a local reference and runtime input. Both identify as `Astr/<app version> (https://github.com/vansh-fyi/Astr)`. No email address or personal detail is sent. | Horizons at runtime; publishing any SBDB payload; plan 16-08's live smoke call keeps its own opt-in. |
| B | Translating the SGP4/SDP4 code of the AIAA 2006-6753 download into the app, cited in the source and in NOTICE. | The AGPL GitHub copy stays ruled out. |
| C | Committing the published SGP4-VER.TLE cases and expected outputs as public test data, with citation. | Nothing else from the package. |
| D | ILRS for local comparison; IGS as already cleared; saving matching element sets from CelesTrak from now on. | Publishing ILRS files; a Space-Track account. Only measured error figures are published. |
| E | Shipping names and identifiers from the two JPL moon pages as the 2026-12-19 snapshot, also in test data, credited to NASA/JPL Solar System Dynamics with no endorsement implied. | A newer snapshot; the mean elements as a position source. |

**Residual gap (B and C).** The publisher states that the code has no licence and may be used for any purpose with citation. It does not mention redistribution, modification or the test files. The owner accepted this gap; it is not a licence grant.

## Owner approval, 2026-12-20: the native smoke test

The two live calls that approval A and the live-only decision left to plan 16-08 were put to the owner with their scope. The reply was "Approve both". The time of day was not recorded.

| Approved | Not approved |
| --- | --- |
| One smoke test from one Mac, running the app's own provider clients in a test build. At most one SBDB lookup, one CelesTrak element request, and one CelesTrak catalogue request only if no element set comes back. Each sends the contact string of decision A and the network address; no email address. A private define file outside the repository. | Another object, provider, device or run; a retry; a reference download; correspondence; publishing any answer. |

This adds no eligible use. It is the opt-in for calls whose runtime use was already eligible. The provider terms are the ones recorded on 2026-12-19; they were not read again.

## Owner decision, 2026-12-20: deep-sky centres

The stored M31, M42 and M45 positions had no recorded source. Asked which the app should use, the owner answered "Adopt OpenNGC". The app's three centres now come from the pinned v20260501 files, with the CC BY-SA 4.0 credit in `NOTICE`. The licence already made this use eligible, so the ledger's dispositions are unchanged.

## ISS reference inputs, 2026-12-20

Owner decision D-01 of Phase 17: set the ISS element-age limit by measurement, comparing dated CelesTrak captures with NASA's public ISS trajectory files, and start early. It adds the local reference use only. The rules of the comparison are in [ISS orbit qualification](iss-orbit-qualification.md).

| Source | Terms read | What they allow | What stays closed |
| --- | --- | --- | --- |
| CelesTrak GP, `CATNR=25544` | [Usage policy](https://celestrak.org/usage-policy.php), updated 2026-11-16, from the cached copy retrieved 2026-12-19 (SHA-256 `7c8aba3d...`); not requested again | Downloading what is needed, when it is used, once per update; stop on any non-200 | No redistribution licence: nothing is published |
| NASA/JSC ISS OEM | [Trajectory data section](https://www.nasa.gov/spot-the-station/) (SHA-256 `4c8cfdb7...`) and [media guidelines](https://www.nasa.gov/nasa-brand-center/images-and-media/) (`bef72fa3...`), read 2026-12-20 | "NASA provides the station's current trajectory data for public use"; acknowledge NASA, imply no endorsement | No app use |

The reference capture is a different scope from the live smoke test of the same day: that test was one run of the app's own client and adds nothing here. The NASA page points to past releases on data.nasa.gov; `https://data.nasa.gov/dataset/iss-coords-2022-02-13` did not answer within 60 seconds on 2026-12-20, so the archive and its terms are unread. The same page calls positions "kilometers per second"; the files are checked as kilometres.

## Local cache and reproduction

Raw and restricted downloads sit in `data/reference-cache/` at the repository root. Git ignores it. `data/reference-cache/manifest.json` records the SHA-256, source address and retrieval time of each file; earlier audit pages whose address was not written down at retrieval say so. Check the cache before any request and reuse what is there.

| Logical dataset | Request, once | Sent |
| --- | --- | --- |
| `celestrak-gp/index-*` | `https://celestrak.org/NORAD/elements/`, to confirm the group names | `User-Agent: Astr/1.0.0` |
| `celestrak-gp/gps-ops-*` | `https://celestrak.org/NORAD/elements/gp.php?GROUP=gps-ops&FORMAT=csv` | `User-Agent: Astr/1.0.0` |
| `celestrak-gp/geodetic-*` | `https://celestrak.org/NORAD/elements/gp.php?GROUP=geodetic&FORMAT=csv` | `User-Agent: Astr/1.0.0` |
| `aiaa-2006-6753`, `sofa-2023-10-11`, `jpl-satellites-2026-12-19`, `terms-pages` | Moved from the audit's temporary directory; not fetched again | Nothing |
| `small-bodies/*` | `python scripts/ephemeris/generate_small_body_reference.py fetch` (plan 16-03): one SBDB lookup for each of seven objects, and Horizons element, sample and one-day tables; 30 requests, one at a time. `local` then builds `dataset.json` from them. | `User-Agent: Astr/1.0.0 (https://github.com/vansh-fyi/Astr)` |
| `celestrak-gp/iss-*` | `https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=CSV`, one per element capture (Phase 17); first at 2026-12-20T16:42:26Z, HTTP 200 | `User-Agent: Astr/1.0.0` |
| `nasa-iss-oem/*` | `https://nasa-public-data.s3.amazonaws.com/iss-coords/current/ISS_OEM/ISS.OEM_J2K_EPH.txt`, one per release (Phase 17); first at 2026-12-20T16:42:50Z, HTTP 200 | `User-Agent: Astr/1.0.0` |
| `terms-pages-nasa-*` | The two NASA pages above, once, 2026-12-20, HTTP 200 | `User-Agent: Astr/1.0.0` |
| `naif/*`, `python-wheels/*` | The leap-second, constants and Earth-orientation kernels at the addresses in `generate_topocentric_reference.py`, and `pip download -r scripts/ephemeris/requirements.txt`; the kernel and wheel hashes match the pins | `User-Agent: Astr/1.0.0` for the kernels |
| `openngc-v20260501` | `https://raw.githubusercontent.com/mattiaverga/OpenNGC/v20260501/database_files/NGC.csv` and `addendum.csv` (plan 16-01; both match the hashes below) | `User-Agent: Astr/1.0.0` |

Plan 16-01 also asked CDS for the ten listed stars of I/239 once through VizieR (HTTP 404) and once through TAPVizieR (no connection), sending `User-Agent: Astr/1.0.0`. Nothing was received or kept, so the parallax extract is still not pinned.

The command for an element set is `curl -sS --compressed -A 'Astr/1.0.0' -o <cache file> '<address>'`. Stop on any status other than 200.

### The matched window is not there yet

The first capture, 2026-12-19 15:43 UTC, holds 32 GPS sets (element epochs 2026-12-17 to 12-19) and 10 geodetic sets (12-14 to 12-19: LARETS, Stella, Starlette, LARES and Ajisai at about 700 to 1,500 km, LAGEOS-1, LAGEOS-2 and LARES-2 near 5,800 km, two Etalon near 19,100 km). It is one snapshot. It measures nothing until these are collected:

1. IGS final orbit files covering each element epoch and the ages to be tested after it. IGS states 12 to 19 days of latency, so files for 2026-12-19 are due from about 2026-12-31.
2. ILRS orbit files for the same dates, for whichever geodetic satellites a product exists. Whether the data centres require registration, and on what conditions, is not established.
3. Further element snapshots on later dates, saved the same way, so that the result does not rest on one day. Plan 16-04 set the rule: at least three capture dates, each at least three days apart, ages up to 14 days, and at least two objects in each orbit class ([satellite qualification](satellite-qualification.md#3-predeclared-limit-rules)).
4. An orbit source for low orbits. ILRS routine products are not confirmed below about 5,800 km.

Nothing is scheduled; each collection is a manual step. The ISS campaign of Phase 17 is separate and has its own commands ([ISS orbit qualification](iss-orbit-qualification.md#5-captures-and-due-dates)). The query used here returns only current element sets, so a date that is not captured is not recovered this way.

## What stays open and what still runs

Nothing below stops deterministic work. A blocked input leaves its named qualification row open and no product limit is claimed for it.

| Open input | Left open | Still runs |
| --- | --- | --- |
| Horizons cases (fetched once, 2026-12-19) | Nothing for plan 16-03; a new case or epoch is a new fetch with its own hash | Local comparison from the cache |
| SBDB (called for the seven reference cases only, before the 16-08 smoke test) | One live smoke from the app, approved 2026-12-20 (16-08) | Injected-transport client tests |
| Matched orbit windows (one element snapshot captured) | Satellite element-age limit and measured tolerance, low orbits first (16-04, 16-08) | TEME, frame and pass logic on vectors and synthetic elements |
| Hipparcos parallax (cleared, not extracted) | Parallax use until the extract is pinned (16-01) | Position and proper motion |
| IERS rows in new fixtures | Committing those rows | Local comparison |

`NOTICE` carries the SGP4 citation (Vallado, Crawford, Hujsak, Kelso, AIAA 2006-6753), the JPL Solar System Dynamics credit and the OpenNGC credit since 2026-12-20.

## Findings from this audit

- The [JPL SSD FAQ](https://ssd.jpl.nasa.gov/faq.html) now says no permission is needed and the site's data are considered public domain, with a citation and no implied endorsement. [The source matrix](data/catalogue-source-matrix.json) and [the catalogue specification](catalogue-spec.md) still record the older wording that asks publishers for permission. Neither is changed here, and the live-only decision for SBDB stands.
- The [CelesTrak GitHub repository](https://github.com/CelesTrak/fundamentals-of-astrodynamics) with Vallado's code is AGPL-3.0. It must not be the source of a port. The [AIAA 2006-6753 package](https://celestrak.org/publications/AIAA/2006-6753/) comes with a different statement, quoted below.
- The AIAA package holds Fortran, Java and MATLAB expected outputs. No C++ `tcppver.out` was found in it.
- No data reuse licence was found for the IERS series. The rows Phase 11 already committed are unchanged; new rows in new fixtures are `pending`.
- The bundled Sky Map data holds position and proper motion for all ten listed stars, but no parallax. The coordinates in the app's object list had no recorded source. The M31, M42 and M45 centres were replaced by OpenNGC values on 2026-12-20; the star and constellation directions are as they were.
- The two JPL satellite pages agree after reconciliation: 459 satellites with NAIF codes, plus S/2009 S1 in the discovery list with no code. Two names are spelled differently (Megaclite, Philophrosyne) and Puck has two element rows. The discovery page's footer still reads 2023-May-23.

## How this audit was done

Public terms, licence and documentation pages were read on 2026-12-19 by unauthenticated GET with no personal detail. The SOFA C archive and the AIAA 2006-6753 package were downloaded to a temporary directory only to hash and list them; nothing in them was run. The two JPL satellite pages were read and hashed. Nothing downloaded is committed. The audit itself made no Horizons, SBDB or GP data request. After the approvals, the three CelesTrak requests listed above were made. Plan 16-03 then made the seven SBDB and 23 Horizons requests listed under `small-bodies/*`. Their responses report API versions 1.3 (SBDB) and 1.2 (Horizons). The Horizons rows keep the version name 1.3, taken from the documentation page read on 2026-12-19; approval A names the service, not a response version. No correspondence was sent and no production service was called.

Not readable: the USGS policy pages and the NASA Earthdata pages answered 403, and the CDDIS policy address answered 404. The IERS legal page states a liability disclaimer only. SpiceyPy 8.2.0 was found to expose `evsgp4`, which plan 16-04 uses in its reference chain (`generate_satellite_reference.py`; the real-element comparison is written to `celestrak-gp/pass-dataset.json` in the cache, from the captures already there). Plan 16-04 made no network request.

## Ledger

<!-- observing-ledger:json:begin -->
```json
{
  "schema": 1,
  "as_of": "2026-12-20",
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
        "celestrak-live": {"version": "GP CSV and SATCAT", "operations": ["local_reference", "runtime_input"]},
        "matched-gp-windows": {"version": "GP CSV forward capture from 2026-12-19", "operations": ["local_reference"]},
        "iss-gp-capture": {"version": "GP CSV CATNR=25544 forward capture from 2026-12-20", "operations": ["local_reference"]}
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
    },
    "owner-a-jpl": {
      "kind": "owner-approval",
      "ref": "Owner reply to plan 16-09 Task 2, decision A",
      "date": "2026-12-19",
      "says": "JPL Horizons as a local reference and JPL SBDB as a local reference and runtime input, identifying as Astr/<app version> (https://github.com/vansh-fyi/Astr). The public project address is the contact. No email address or other personal detail is sent. Approved by delegation, the owner replying: \"go with the what you think its best. if somthing needs to be fetched, cache it.\"",
      "covers": {
        "horizons-asteroid": {"version": "Horizons API 1.3", "operations": ["local_reference"]},
        "horizons-comet": {"version": "Horizons API 1.3", "operations": ["local_reference"]},
        "horizons-near-parabolic": {"version": "Horizons API 1.3", "operations": ["local_reference"]},
        "horizons-hyperbolic": {"version": "Horizons API 1.3", "operations": ["local_reference"]},
        "horizons-perturbed": {"version": "Horizons API 1.3", "operations": ["local_reference"]},
        "sbdb-live": {"version": "API 1.3", "operations": ["local_reference", "runtime_input"]}
      }
    },
    "owner-f-smoke": {
      "kind": "owner-approval",
      "ref": "Owner reply to plan 16-08 Task 2",
      "date": "2026-12-20",
      "says": "One native smoke test from one Mac through the app's provider clients: at most one SBDB lookup, one CelesTrak element request and one catalogue request only when no element set comes back, sending the contact string of decision A and no email address. No other object, provider, device, run or retry. Reply: \"Approve both\".",
      "covers": {
        "sbdb-live": {"version": "API 1.3", "operations": ["runtime_input"]},
        "celestrak-live": {"version": "GP CSV and SATCAT", "operations": ["runtime_input"]}
      }
    },
    "owner-b-sgp4-port": {
      "kind": "owner-approval",
      "ref": "Owner reply to plan 16-09 Task 2, decision B",
      "date": "2026-12-19",
      "says": "Translate the SGP4/SDP4 code of the AIAA 2006-6753 download only into the app, with citation in the source and in NOTICE. The publisher states no licence and does not mention redistribution; that gap remains. The AGPL GitHub copy stays ruled out. Approved by delegation, the owner replying: \"go with the what you think its best. if somthing needs to be fetched, cache it.\"",
      "covers": {
        "vallado-sgp4-code": {"version": "AIAA-2006-6753.zip, newest member 2022-12-14", "operations": ["runtime_input"]}
      }
    },
    "owner-c-vectors": {
      "kind": "owner-approval",
      "ref": "Owner reply to plan 16-09 Task 2, decision C",
      "date": "2026-12-19",
      "says": "Commit the published SGP4-VER.TLE cases and expected outputs as public test data, with citation. The publisher states no licence and does not mention redistribution; that gap remains. Approved by delegation, the owner replying: \"go with the what you think its best. if somthing needs to be fetched, cache it.\"",
      "covers": {
        "vallado-vectors": {"version": "AIAA-2006-6753.zip, newest member 2022-12-14", "operations": ["public_fixture"]}
      }
    },
    "owner-d-orbits": {
      "kind": "owner-approval",
      "ref": "Owner reply to plan 16-09 Task 2, decision D",
      "date": "2026-12-19",
      "says": "ILRS orbits for local comparison only, publishing only Astr's measured error figures; IGS as already cleared; matching element sets saved from CelesTrak from now on within its stated cadence. No Space-Track account. Approved by delegation, the owner replying: \"go with the what you think its best. if somthing needs to be fetched, cache it.\"",
      "covers": {
        "ilrs-precise-orbits": {"version": "precise orbit products, windows unselected", "operations": ["local_reference"]},
        "matched-gp-windows": {"version": "GP CSV forward capture from 2026-12-19", "operations": ["local_reference"]}
      }
    },
    "owner-e-satellites": {
      "kind": "owner-approval",
      "ref": "Owner reply to plan 16-09 Task 2, decision E",
      "date": "2026-12-19",
      "says": "Ship names and identifiers from the two JPL moon pages as the dated 2026-12-19 snapshot, credited to NASA/JPL Solar System Dynamics with no endorsement implied; also usable in test data. Approved by delegation, the owner replying: \"go with the what you think its best. if somthing needs to be fetched, cache it.\"",
      "covers": {
        "jpl-satellite-identity": {"version": "pages as read 2026-12-19", "operations": ["identity_distribution", "public_fixture"]}
      }
    },
    "owner-g-iss-d01": {
      "kind": "existing-decision",
      "ref": ".planning/phases/17-iss-tracking-in-objects/17-CONTEXT.md, D-01",
      "date": "2026-12-20",
      "says": "Set the element-age limit by measurement: dated CelesTrak captures compared against NASA's public ISS trajectory (OEM) files. Research those files first (accuracy, terms, update cadence, manoeuvre handling). Captures need several dates, so start early.",
      "covers": {
        "iss-gp-capture": {
          "version": "GP CSV CATNR=25544 forward capture from 2026-12-20",
          "operations": [
            "local_reference"
          ]
        },
        "nasa-iss-oem": {
          "version": "public OEM releases captured forward from 2026-12-20",
          "operations": [
            "local_reference"
          ]
        }
      }
    },
    "nasa-iss-trajectory": {
      "kind": "source-terms",
      "ref": "https://www.nasa.gov/spot-the-station/ (International Space Station Trajectory Data) and https://www.nasa.gov/nasa-brand-center/images-and-media/",
      "date": "2026-12-20",
      "says": "NASA provides the station's current trajectory data for public use in the CCSDS Orbit Ephemeris Message format, updated about three times a week, and states that the information is for use by the public. NASA content generally is not subject to copyright in the United States; NASA is acknowledged as the source and no endorsement may be implied.",
      "covers": {
        "nasa-iss-oem": {
          "version": "public OEM releases captured forward from 2026-12-20",
          "operations": [
            "local_reference"
          ]
        }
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
      "relevance": {"frame": "Topocentric altitude and azimuth, geometric, CN+S, no refraction", "time": "UTC 2000-01-01 to 2027-02-27 exclusive (compared range; the runtime end is 2027-05-20 by the Phase 19 bound, docs/data/astronomy-phase-19-extension.json)", "site": "Nine WGS84 sites with stated heights"},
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
      "blocked": "Nothing. The files are not in the repository and must match these hashes. The app's M31, M42 and M45 centres are taken from them since 2026-12-20."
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
      "version": "Horizons API 1.3",
      "provenance": {"files": {"small-bodies/vesta-elements.json": "0c2bb24aa3925f9834b3f63e7576d03680ef0c65ee27e0e8e2ae37459da9d359", "small-bodies/vesta-samples.json": "e3799f77ff9e0298877f3c4142eb715f5e1fc5a10ce45710cbb2b7ddbf805759", "small-bodies/vesta-day.json": "45e9695624aca56952bed86989dcd553337e823adc25219fe8781ca9e645d310", "small-bodies/eros-elements.json": "6f7e708d891b30eb0babfb7580b936339d93002335561f26908eb560d0590e28", "small-bodies/eros-samples.json": "31428bc2ef55f55d439c0c79471a06413a7446e36fa6a18fe319e6144903df73", "small-bodies/eros-day.json": "27addbbe8b2f53a9ea1ad39dfd34d88a2d50bebca9ed9829882e898eaa49efb3"}},
      "relevance": {"frame": "Airless topocentric altitude and azimuth", "time": "UTC output against a TDB osculation epoch", "site": "WGS84, matching the calculation"},
      "terms": "SSD FAQ: public domain. API fair use: one request at a time, cache and reuse, back off on errors. Identify as Astr/<app version> (https://github.com/vansh-fyi/Astr); send no other contact.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["owner-a-jpl"]},
        "runtime_input": {"disposition": "declined", "reason": "Horizons is not a runtime dependency (catalogue specification, section 9)."},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-03", "16-08"],
      "blocked": "Nothing for local comparison. Fetched and compared 2026-12-19 (small-body-qualification.md). Publication of values stays not sought."
    },
    {
      "id": "horizons-comet",
      "role": "horizons-comet",
      "source": "JPL Horizons airless topocentric output for one ordinary comet, with its matching SBDB solution",
      "version": "Horizons API 1.3",
      "provenance": {"files": {"small-bodies/tempel2-elements.json": "5d466f6a2ba209324e2a656ec9f632a48fc1a8d0adef19a51f3fe5bec2202b27", "small-bodies/tempel2-samples.json": "12341ee118bf749bfa6bd2cf010681f00e309b0f05cf18229fa1dcd221d36584", "small-bodies/tempel2-day.json": "474be3b0bba33bac5326ad158917a0072436667e244e87e5a2c3f48ece92a93d", "small-bodies/encke-elements.json": "fd2be3b91b603c5afac410e3102c30985d1ef191ab6e690f3cb6799badca5d3e", "small-bodies/encke-samples.json": "dfc985c88203418b7a8241732b981a00e903b34786278bde682870a3a4129041", "small-bodies/encke-day.json": "6fad98bde8646f4ad3fccd48ed97694cb98fe6d5708866a00a90ddbfbb18d7f8"}},
      "relevance": {"frame": "Airless topocentric altitude and azimuth", "time": "UTC output against a TDB osculation epoch", "site": "WGS84, matching the calculation"},
      "terms": "As for the asteroid case.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["owner-a-jpl"]},
        "runtime_input": {"disposition": "declined", "reason": "Horizons is not a runtime dependency (catalogue specification, section 9)."},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-03", "16-08"],
      "blocked": "Nothing for local comparison. Fetched and compared 2026-12-19 (small-body-qualification.md). Publication of values stays not sought."
    },
    {
      "id": "horizons-near-parabolic",
      "role": "horizons-near-parabolic",
      "source": "JPL Horizons airless topocentric output for one real near-parabolic comet, with its matching SBDB solution",
      "version": "Horizons API 1.3",
      "provenance": {"files": {"small-bodies/lemmon-elements.json": "5b5d1655ae11e3c3026f0969cba3c9072c5fd92b0f6b1fa9499245d43bf0f0e8", "small-bodies/lemmon-samples.json": "3132a7f1616c295749723e4899219604e2f8851d3170113e47436c3379d708d0", "small-bodies/lemmon-day.json": "ef36b35ba37f379b14e9c5009bcce3e92648d2e0761701c24a2750229f63c055", "small-bodies/atlas2023-elements.json": "bf47c241402dcc5ed2bf92491d6202461abc0beef5a651fa93cbbe5fd754e3d5", "small-bodies/atlas2023-samples.json": "cd582c6668f0bb62101fdbd994c014d971d20e4a475955c9a2133556ae9b32ab", "small-bodies/atlas2023-day.json": "6c946a35eac9831847b0d2b484119ed6b75cb029be92601303f57a2dac8c5135"}},
      "relevance": {"frame": "Airless topocentric altitude and azimuth", "time": "UTC output against a TDB osculation epoch", "site": "WGS84, matching the calculation"},
      "terms": "As for the asteroid case.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["owner-a-jpl"]},
        "runtime_input": {"disposition": "declined", "reason": "Horizons is not a runtime dependency (catalogue specification, section 9)."},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-03", "16-08"],
      "blocked": "Nothing for local comparison. Fetched and compared 2026-12-19 (small-body-qualification.md). Publication of values stays not sought."
    },
    {
      "id": "horizons-hyperbolic",
      "role": "horizons-hyperbolic",
      "source": "JPL Horizons airless topocentric output for one real hyperbolic object, with its matching SBDB solution",
      "version": "Horizons API 1.3",
      "provenance": {"files": {"small-bodies/3i-elements.json": "cf6e74d2c3570d48b0fedfd14f05420a05c41007ad7ff82372220fa837c0ac70", "small-bodies/3i-samples.json": "ae08ac5e16088f97405ca0bab2594a8b0c70e659b9cd0cae29b9ac9b949a1f01", "small-bodies/3i-day.json": "f142df49e3677e179bd28f86f111b9c0127f7feb3c951fadc96029d95f9babe8"}},
      "relevance": {"frame": "Airless topocentric altitude and azimuth", "time": "UTC output against a TDB osculation epoch", "site": "WGS84, matching the calculation"},
      "terms": "As for the asteroid case.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["owner-a-jpl"]},
        "runtime_input": {"disposition": "declined", "reason": "Horizons is not a runtime dependency (catalogue specification, section 9)."},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-03", "16-08"],
      "blocked": "Nothing for local comparison. Fetched and compared 2026-12-19 (small-body-qualification.md). Publication of values stays not sought."
    },
    {
      "id": "horizons-perturbed",
      "role": "horizons-perturbed",
      "source": "JPL Horizons airless topocentric output for one perturbation or close-approach stress case, with its matching SBDB solution",
      "version": "Horizons API 1.3",
      "provenance": {"files": {"small-bodies/duende-elements.json": "5dece445023ef8942a19b00846a43294dd9782106d3807985d27d4cf68e0a529", "small-bodies/duende-samples.json": "185aeef221c711c3dc8df37fd80067c0bc21612acf05138489fbcdd07d057995"}},
      "relevance": {"frame": "Airless topocentric altitude and azimuth", "time": "UTC output against a TDB osculation epoch", "site": "WGS84, matching the calculation"},
      "terms": "As for the asteroid case.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["owner-a-jpl"]},
        "runtime_input": {"disposition": "declined", "reason": "Horizons is not a runtime dependency (catalogue specification, section 9)."},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-03", "16-08"],
      "blocked": "Nothing for local comparison. Fetched and compared 2026-12-19 (small-body-qualification.md). Publication of values stays not sought."
    },
    {
      "id": "cspice-conics",
      "role": "cspice-conics",
      "source": "CSPICE two-body propagation (conics) on synthetic elements, and their topocentric directions through an SPK type 5 segment and azlcpo",
      "version": "SpiceyPy 8.2.0 / CSPICE N0067",
      "cases": ["elliptic", "near-parabolic-below", "near-parabolic-above", "parabolic", "hyperbolic"],
      "provenance": {"files": {"spiceypy-8.2.0-cp314-cp314-macosx_11_0_arm64.whl": "f356e910bc5a080a898e234c077cd7b500e29bd81215f8063d27698d48a6b55d", "naif/naif0012.tls": "678e32bdb5a744117a467cd9601cd6b373f0e9bc9bbde1371d5eee39600a039b", "naif/pck00011.tpc": "3dff7b1dbeceaa01f25467767d3fa25816051c85d162d1edf04acb310ee28bb1", "naif/earth_620120_260806.bpc": "652b02c0b3a5a283d393497f7f96e1fe4aa47ee6dcc035a089eb9e6b5df86643", "assets/ephemeris/de442s.bsp": "54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c"}},
      "relevance": {"frame": "Heliocentric Cartesian state; topocentric directions on DE442s with ITRF93", "time": "TDB offsets before and after perihelion", "site": "Greenwich and Sydney for the directions"},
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
      "terms": "API fair use: one request at a time, cache, back off. Identify as Astr/<app version> (https://github.com/vansh-fyi/Astr); send no other contact. No embedding in a website.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["owner-a-jpl"]},
        "runtime_input": {"disposition": "eligible", "evidence": ["owner-a-jpl", "owner-f-smoke"]},
        "identity_distribution": {"disposition": "declined", "reason": "Live-only: Astr publishes none of it (D-09)."},
        "public_fixture": {"disposition": "declined", "reason": "Live-only: Astr publishes none of it (D-09)."}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-03", "16-05", "16-06", "16-08"],
      "blocked": "Publication of any payload. One native smoke test approved on 2026-12-20 (plan 16-08); any further live check needs a new approval."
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
        "runtime_input": {"disposition": "eligible", "evidence": ["celestrak-policy", "live-only-decision", "owner-f-smoke"]},
        "identity_distribution": {"disposition": "declined", "reason": "Live-only: Astr publishes none of it (D-09)."},
        "public_fixture": {"disposition": "declined", "reason": "Live-only: Astr publishes none of it (D-09)."}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-05", "16-06", "16-08"],
      "blocked": "Publication of any payload. One native smoke test approved on 2026-12-20 (plan 16-08); any further live check needs a new approval."
    },
    {
      "id": "vallado-sgp4-code",
      "role": "sgp4-implementation",
      "source": "SGP4 source from AIAA 2006-6753 (Vallado, Crawford, Hujsak, Kelso); SGP4.cpp SHA-256 2ee7ad0e8f201e8251894083fe21e33a7aace2f43c871bf04357eb44a891b06e",
      "version": "AIAA-2006-6753.zip, newest member 2022-12-14",
      "provenance": {"files": {"AIAA-2006-6753.zip": "3642043b706c76be87cf012db3f22e04da6b80498d00f515e51879e0ffadc115"}},
      "relevance": {"frame": "TEME state from mean elements", "time": "Minutes from the UTC element epoch", "site": "None"},
      "terms": "Publisher statement: no licence, any use, citation requested. It does not name copying, modification or redistribution; the owner accepted that gap. Cite the source in the ported code and in NOTICE.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["vallado-faq"]},
        "runtime_input": {"disposition": "eligible", "evidence": ["owner-b-sgp4-port"]},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-04"],
      "blocked": "Nothing for a port of this package."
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
      "terms": "The publisher statement speaks of the code, not of these files; the element sets originate from US space-surveillance data. The owner accepted that gap. Committed copies carry the citation.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["vallado-faq"]},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "eligible", "evidence": ["owner-c-vectors"]}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-04"],
      "blocked": "Nothing when the committed copies carry the citation."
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
      "version": "precise orbit products, windows unselected",
      "provenance": {"missing": "Nothing acquired."},
      "relevance": {"frame": "Terrestrial frame, centre of mass", "time": "Product time scale, converted to UTC", "site": "None; orbit comparison"},
      "terms": "No reuse terms located. Local comparison only; only Astr's own measured error figures are published.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["owner-d-orbits"]},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-04", "16-08"],
      "blocked": "Physical age error. No orbit file is acquired. The ILRS pages read name routine analysis for LAGEOS-1, LAGEOS-2 and LARES-2 (about 5,800 to 5,900 km); no low-orbit product is confirmed."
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
      "source": "CelesTrak GP CSV, groups gps-ops and geodetic, saved forward to pair with IGS and ILRS orbit files of the same dates",
      "version": "GP CSV forward capture from 2026-12-19",
      "provenance": {"files": {"celestrak-gp/gps-ops-20261219T154332Z/gps-ops.csv": "d7a0008dc6a793f8320c393560dee17b0be9c7e5af088ce17c17a8925a4479bf", "celestrak-gp/geodetic-20261219T154334Z/geodetic.csv": "3babb39446deaa0a886689043ec801c9904bc64fcbf816e99876c4f8964e614f"}},
      "relevance": {"frame": "TEME mean elements", "time": "Epochs inside the orbit windows", "site": "None"},
      "terms": "CelesTrak usage policy. Local comparison only, never committed. No Space-Track account.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["owner-d-orbits", "celestrak-policy"]},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "not-sought"},
        "public_fixture": {"disposition": "not-sought"}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-04", "16-08"],
      "blocked": "Satellite element-age limit and measured tolerance. One snapshot is not a matched window: later collections and orbit files are needed."
    },
    {
      "id": "jpl-satellite-identity",
      "role": "natural-satellite-identity",
      "source": "JPL SSD planetary satellite mean-element table (NAIF codes) and discovery table (IAU numbers, names, provisional designations)",
      "version": "pages as read 2026-12-19",
      "provenance": {"files": {"ssd.jpl.nasa.gov/sats/elem/": "52c7f383c284bc9300fd151758d1df80c43993e3d1b1a1143554430c80032ed5", "ssd.jpl.nasa.gov/sats/discovery.html": "4836d801269036704bcc685000d198d92a3eb36dc9622b298b3e7c94d8c0daa5"}},
      "relevance": {"frame": "Identity only; mean elements are never used for positions", "time": "A dated listing", "site": "None"},
      "terms": "SSD FAQ: public domain. Credit NASA/JPL Solar System Dynamics and imply no endorsement.",
      "operations": {
        "local_reference": {"disposition": "eligible", "evidence": ["jpl-ssd-faq"]},
        "runtime_input": {"disposition": "not-sought"},
        "identity_distribution": {"disposition": "eligible", "evidence": ["owner-e-satellites"]},
        "public_fixture": {"disposition": "eligible", "evidence": ["owner-e-satellites"]}
      },
      "disposition_date": "2026-12-19",
      "affects": ["16-02"],
      "blocked": "Nothing for names and identifiers in this dated snapshot. A newer reading needs new evidence."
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
    },
    {
      "id": "iss-gp-capture",
      "role": "iss-gp-capture",
      "source": "CelesTrak GP CSV for CATNR=25544, saved on separate dates to compare with the NASA ISS OEM",
      "version": "GP CSV CATNR=25544 forward capture from 2026-12-20",
      "provenance": {
        "files": {
          "celestrak-gp/iss-20261220T164226Z/iss-gp.csv": "6263ee5c168943db27b6d01eafb08f46065c1f18d01557a94d8d0ff9c4222496"
        }
      },
      "relevance": {
        "frame": "TEME mean elements",
        "time": "UTC element epoch, compared up to 14 days either side",
        "site": "None; orbit comparison"
      },
      "terms": "CelesTrak usage policy: download only what is needed, never within the 2-hour update interval, stop on any non-200. No redistribution licence is stated: local comparison only, never committed. Separate from the one live smoke test of 2026-12-20.",
      "operations": {
        "local_reference": {
          "disposition": "eligible",
          "evidence": [
            "owner-g-iss-d01",
            "celestrak-policy"
          ]
        },
        "runtime_input": {
          "disposition": "not-sought"
        },
        "identity_distribution": {
          "disposition": "declined",
          "reason": "Live-only: Astr publishes none of it (D-09)."
        },
        "public_fixture": {
          "disposition": "declined",
          "reason": "Live-only: Astr publishes none of it (D-09)."
        }
      },
      "disposition_date": "2026-12-20",
      "affects": [
        "17-01",
        "17-07"
      ],
      "blocked": "Any app use and publication. The element-age limit: one capture of at least three held, 72 hours apart."
    },
    {
      "id": "nasa-iss-oem",
      "role": "iss-reference-oem",
      "source": "NASA/JSC TOPO public ISS trajectory, CCSDS OEM text (ISS.OEM_J2K_EPH.txt)",
      "version": "public OEM releases captured forward from 2026-12-20",
      "provenance": {
        "files": {
          "nasa-iss-oem/20261220T164250Z/ISS.OEM_J2K_EPH.txt": "ffc7214b2db8a0b8560c06094478f857a6eed5d98293e9993070e0b84c17c183"
        }
      },
      "relevance": {
        "frame": "EME2000 states about the Earth centre",
        "time": "UTC, 15 days per release",
        "site": "None; orbit comparison"
      },
      "terms": "Published by NASA for public use; acknowledge NASA and imply no endorsement. Local comparison only: the files stay in the cache.",
      "operations": {
        "local_reference": {
          "disposition": "eligible",
          "evidence": [
            "owner-g-iss-d01",
            "nasa-iss-trajectory"
          ]
        },
        "runtime_input": {
          "disposition": "declined",
          "reason": "The app never requests or ships the NASA trajectory; D-01 asks for a measurement only."
        },
        "identity_distribution": {
          "disposition": "not-sought"
        },
        "public_fixture": {
          "disposition": "not-sought"
        }
      },
      "disposition_date": "2026-12-20",
      "affects": [
        "17-01",
        "17-07"
      ],
      "blocked": "Any app use and publication. The element-age limit: one release held; it is a projection and no bound on its uncertainty is held."
    }
  ]
}
```
<!-- observing-ledger:json:end -->
