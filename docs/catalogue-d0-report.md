# D0: catalogue source and capacity investigation

Evidence date: 2026-10-10. **Status: investigation and local prototypes delivered; the D0 release gate remains open.** This revision replaces the first version, which assumed a hosted Cloudflare search service. The owner has since decided that Astr has no operating cost and is strictly non-commercial, and the three-path prototype below was measured. Distribution rights for several deep sources, deep-catalogue reconciliation and every phone or object-storage measurement are still open. Nothing was deployed, no paid service was provisioned and no permission request was sent.

Follow-up: [search-mode feasibility](catalogue-search-feasibility.md) investigates the later requirement for broad prefix/typo discovery, records a new Quaero candidate and measures alias-index overhead. Its evidence supplements the three-path exact-lookup experiments; it does not mark D0 complete.

## Decision

Constraints, decided by the owner on 2026-10-10:

1. **No operating cost** beyond the app-store fees. Storage shares the Cloudflare R2 allowance the zone data already uses. No Worker, database, queue or other server is run for the catalogue.
2. **Strictly non-commercial.** No advertising, purchases, tips or donation links tied to Astr. Support, if any, happens outside the app and the public documentation.
3. **Breadth is not reduced.** Launch still includes obscure stars and deep-sky objects, comets and minor bodies, planets and moons, and public satellites.

The architecture that follows from them is three lookup paths and no catalogue server. It is documented, with measurements, on the site page [Catalogue lookup](../website/content/catalogue-paths.mdx) and prototyped in [astr_catalogue_paths.py](../scripts/astr_catalogue_paths.py) with a Dart port of its pure logic.

| Path | What it holds | Where the data lives |
| --- | --- | --- |
| 1. Local index | bundled core and downloaded packs | SQLite on the device |
| 2. Static blocks | large sorted identifier tables we are allowed to publish and that fit the free storage allowance | plain files on R2, read with HTTP range requests, no program running |
| 3. Live lookups | the long tail that others already serve: any Gaia source, comets and asteroids, satellites | the CDS, ESA, JPL and CelesTrak services, called from the device and cached |

**What changed from the first version of this report**

- The Worker, D1 alias index and queue are retired. Their cost scenarios (section 5) no longer describe the design.
- **Simbad cannot stand in for Gaia.** It recognised 3 of 200 random Gaia DR3 identifiers. The VizieR table `I/355/gaiadr3` and the ESA archive answered the one sampled identifier. Gaia lookups therefore go to VizieR first, with the ESA archive as the backup.
- **Hipparcos has the same licence as Gaia.** ESA's own page states CC BY-NC 3.0 IGO. A third-party list calling it public domain does not override that.
- Gaia is not hosted by us. At about 65 GB it would not fit the free allowance, and its licence does not allow relabelling or commercial redistribution.

**Licence position.** The Gaia and Hipparcos data are CC BY-NC 3.0 IGO. ESA's archive terms require a request before "any use or application that directly or indirectly generates a financial gain". With no tips, advertising or purchases, Astr's intended use is non-commercial and the licence allows it with credit ("Credit: ESA", and "ESA/Gaia/DPAC" for Gaia). The owner chose not to send an authorisation request. The residual risk is that ESA reads "indirect gain" more broadly than the project does, for example if donations elsewhere are linked to Astr. A short written confirmation remains an inexpensive option and is not a gate. Any pack built from these data keeps the non-commercial terms and must say so; the data are never relabelled CC BY-SA. This report does not give legal advice. [ESA archive terms](https://www.cosmos.esa.int/web/esdc/terms-and-conditions), [Gaia licence](https://www.cosmos.esa.int/web/gaia-users/license), [Hipparcos and Tycho licence](https://www.cosmos.esa.int/web/hipparcos/catalogues).

## 1. Source portfolio and coverage

“Selected for evaluation” is not “cleared for redistribution”. Keep source datasets separate until rights and cross-identifications are resolved. The **Route** column says which path would serve the source.

| Family | Selected evaluation source | Route | Coverage/evidence | Status and remaining work |
| --- | --- | --- | --- | --- |
| Deep stars | Gaia DR3 `gaiadr3.gaia_source`, release 2022-06-13 | 3 (live), plus a small bundled bright subset | 10,000 real rows sampled by `random_index` 0–9999; the full release has 1,811,709,771 sources | Used under CC BY-NC 3.0 IGO with credit. VizieR first, ESA archive as backup. Route shown to work for one identifier, not a coverage test. Fixed release intentional; never silently switch schema. |
| Bright stars | Hipparcos main catalogue I/239 and the Hipparcos-2 solution I/311 | 1 (core) | Named release candidates | **ESA CC BY-NC 3.0 IGO**, credit ESA. Sample/export, bright-end completeness and alias sources still to do. Alternatives (Yale Bright Star Catalogue, USNO NOMAD) are unverified here. |
| Core DSOs | OpenNGC v20260501, `NGC.csv` plus `addendum.csv` | 1 (core) | 14,033 rows and 65,764 alias-object pairs before adding the comet | Maintainer documents CC BY-SA 4.0. Carry attribution, release/hash and source columns. Resolve duplicates/nonexistent entries before turning row counts into object counts. |
| Deeper galaxies | PGC2003 / CDS VII/237 | 2 (pack or blocks) | About one million galaxies; NASA's table documents provenance and alias truncation | **Open:** original CDS export (up to 12 aliases; HEASARC keeps four), release-specific redistribution evidence, a sample, deduplication against the core. |
| Infrared extended sources | 2MASS All-Sky XSC (`fp_xsc`) | 2 | 1.65 million extended sources; about 97% galaxies | **Open:** release terms/export and crossmatch. The IRSA acknowledgement page names no redistribution restriction. Do not label all rows galaxies, treat infrared magnitudes as visual, or add this count to PGC as unique objects. |
| Further deep coverage | DESI Legacy Surveys DR10.1 southern sweeps plus DR9 northern footprint | candidate for 2 | DR10 describes roughly 2.8 billion sources of mixed types | Images are CC BY 4.0 (confirmed). **The catalogue licence is unverified.** Footprint is partial. Pan-STARRS1 states no licence on its archive page and is unresolved; SDSS public releases are described as public domain (secondary summary). Fallbacks only. |
| Comets/asteroids/interstellar bodies | JPL SBDB API v1.3 / SBDB Query | 3 (live) | Live positive identity result for the owner's comet; orbital solution returned | Direct device calls fall under the API fair-use policy (serial requests, identifying User-Agent, caching). **Live-only:** the SSD FAQ, read 2026-12-19, says no permissions are needed and the data are considered public domain. An earlier reading that it asks publishers for permission is out of date. The owner's live-only decision stands, so no orbit set is bundled. |
| Planetary ephemerides | Unmodified NAIF `de440s.bsp` as the D2 candidate, plus separate satellite kernels | 1 (asset, outside the core budget) | NAIF permits redistribution of unmodified kernels under its rules | Select exact URLs/hashes, date ranges and moon kernels in D2. |
| Satellite elements/identities | CelesTrak GP JSON/CSV and SATCAT | 3 (live) | Access policy reviewed | Device calls only: download once per update (GP every two hours), stop at once on any non-200. Redistribution through packs is **not established**; do not publish elements until CelesTrak confirms. |
| Supplemental discovery | MPC orbital/download products | not used | Candidate only | **Hold:** product-specific terms. The replication service describes internal use. |
| Constellations/asterisms | IAU identity/boundary source to be selected | 1 | No sample in this investigation | **Open:** exact table, rights, culturally specific names/geometry. Artwork is separate. |

Primary coverage references: [Gaia DR3](https://www.cosmos.esa.int/web/gaia/data-release-3), [DR3 source-count summary](https://gaia.obspm.fr/la-mission/les-resultats/article/gaia-dr3-des-donnees-astrophysiques), [Hipparcos I/239](https://cdsarc.cds.unistra.fr/viz-bin/ReadMe/I/239?format=html), [OpenNGC](https://github.com/mattiaverga/OpenNGC), [PGC2003](https://heasarc.gsfc.nasa.gov/W3Browse/all/pgc2003.html), [2MASS XSC](https://irsa.ipac.caltech.edu/data/2MASS/docs/releases/allsky/doc/sec2_3.html), [Legacy DR10](https://www.legacysurvey.org/dr10/description/), [Legacy sweeps](https://www.legacysurvey.org/dr10/files/).

Primary rights/access references: [CDS terms](https://cds.unistra.fr/legals/), [JPL SSD FAQ](https://ssd.jpl.nasa.gov/faq.html), [JPL API policy](https://ssd-api.jpl.nasa.gov/doc/index.php), [NAIF rules](https://naif.jpl.nasa.gov/naif/rules.html), [CelesTrak policy](https://celestrak.org/usage-policy.php), [MPC replication terms](https://sbnmpc.astro.umd.edu/MPC_database/replication-info.shtml), [Legacy Surveys acknowledgment](https://www.legacysurvey.org/acknowledgment/). CDS describes dataset-specific licensing; a site-wide logo restriction must not be mistaken for the data licence. A software repository's MIT licence does not establish rights to its database contents.

**Coverage conclusion.** The source portfolio is much broader than a curated list, but it is not yet a reconciled, licensable Stellarium-equivalent corpus. Gaia coverage is reached by live lookup rather than by hosting, which gives full identifier coverage at the price of a network dependency (section 3). OpenNGC is a sound core candidate. PGC and XSC overlap and cannot simply be summed. The deeper catalogue gate stays open until aliases, overlap, exclusions and rights are measured. This is not a decision to reduce launch scope.

## 2. The real comet case

A read-only request to JPL SBDB returned:

- Designation: `C/2025 R3 (PANSTARRS)`.
- SPK identity: `1004093`; solution ID at retrieval: `33`.
- Classification: hyperbolic comet; API signature version `1.3`.
- No alternate designations in that particular response.

The local prototype resolves `C/2025 R3`, `c/2025 r3`, `c2025r3` and `c2025 r03` to the same key; fragment suffixes remain distinct. This tests identity, not an orbit propagator or observing prediction. Hyperbolic does not by itself establish an interstellar origin. [Reproducible SBDB request](https://ssd-api.jpl.nasa.gov/sbdb.api?sstr=C%2F2025%20R3&full-prec=true&alt-des=true).

## 3. Measured results

### 3.1 First local experiment (million-row tables)

Program: [catalogue_d0_benchmark.py](../scripts/catalogue_d0_benchmark.py). Raw data and input hashes: [one-million run](data/catalogue-d0-benchmark.json), [five-million run](data/catalogue-d0-benchmark-5m.json). Environment: macOS 26.5 ARM64, Python 3.14.6, SQLite 3.53.3, sequential local queries, OS caches not flushed. Synthetic rows are explicitly distinct from real catalogue data.

| Measurement | 1 million synthetic rows + real aliases | 5 million synthetic rows + real aliases |
| --- | --- | --- |
| SQLite alias index bytes | 43,851,776 | 212,955,136 |
| Exact query warm p95, 2,000 queries | 0.0077 ms | 0.0071 ms |
| Prefix query p95, max 50 rows | 0.0197 ms | 0.0195 ms |
| Binary ID lookup warm p95, 2,000 queries | 0.0110 ms | 0.0125 ms |
| Maximum block read | 65,520 bytes | 65,520 bytes |

Boundary checks cover the first and last rows, block edges, absent IDs, IDs beyond JavaScript's exact numeric range, alias ambiguity, comet fragments, and M31/M45. Similar timings across runs are cache and locality effects, not proof that performance improves with size.

### 3.2 Three-path prototype

Program: [astr_catalogue_paths.py](../scripts/astr_catalogue_paths.py); shared vectors: [catalogue-paths-vectors.json](data/catalogue-paths-vectors.json); raw results: [catalogue-paths-measurements.json](data/catalogue-paths-measurements.json). The Dart port [astr_catalogue_paths.dart](../scripts/astr_catalogue_paths.dart) passes the same vectors. All measurements are from one laptop on one network; none is a phone.

**Path 1, local index** (real OpenNGC aliases plus the real comet, 65,765 aliases, 2,000 queries each): exact then prefix median 0.007 ms, slowest 0.029 ms; short prefix only median 0.018 ms, slowest 0.030 ms.

**Path 2, static blocks** (5,000,000 synthetic rows, 64-bit identifiers above the JavaScript safe-integer limit, 500 random lookups over HTTP range requests on loopback):

| Measure | Result |
| --- | --- |
| Reads per lookup | 2.0 (one second-level page of at most 4,096 bytes, one 65,520-byte block) |
| Bytes per lookup | 69,383 on average |
| Loopback time, median | 0.36 ms |
| One request to a Cloudflare edge on a reused connection, median of 9 | 17.2 ms |
| Modelled lookup on a reused connection | 34 ms (two reads) |
| First request to the edge with the TLS handshake | 63 ms in the recorded run; 354 ms in an earlier run that was not kept |

The edge request goes to `www.cloudflare.com`. It is a proxy for one read from R2, not a measurement of R2. The modelled figures are not network timings of the real lookup.

A fixed-size block layout makes block offsets implicit, so the index needs only an 8-byte first identifier per block. For all of Gaia DR3 this gives 995,445 blocks, 1,945 second-level pages, a 15,560-byte top level held in memory and 7,963,560 bytes of pages. This replaces the first version's 15.9 MB figure, which assumed 16 bytes per entry. It is arithmetic; the data itself is not hosted (section 4).

**Historical Path 3 measurements (not the current reproduction procedure).** Five repeated CelesTrak reads conflict with its once-per-update guidance; the JPL header lacked contact information. The revised harness takes one sample for each of these providers and requires a real contact. Do not rerun CelesTrak within the same update; repeated/failure tests must use local fixtures.

**Path 3, live lookups** (five serial requests per service, one second apart, identifying User-Agent, no contact set):

| Family | Service and query | First request | Median of the next four |
| --- | --- | --- | --- |
| Comet | JPL SBDB, `C/2025 R3` | 884 ms | 941 ms |
| Name | CDS Sesame, `M31` | 2,124 ms | 484 ms |
| Gaia source | VizieR `I/355/gaiadr3`, one identifier | 569 ms | 546 ms |
| Gaia source (backup) | ESA Gaia archive, same identifier | 3,758 ms | 4,203 ms |
| Satellite | CelesTrak GP, catalogue number 25544 | 1,144 ms | 1,360 ms (slowest 2,215 ms) |

The upstream probe does not ensure connection reuse; services may cache repeats. Of 200 random Gaia DR3 identifiers, Simbad knew 3. A single count over the whole VizieR Gaia table timed out at 60 seconds during exploration and is not in the recorded data, so only keyed lookups are usable.

### 3.3 Source-quality observations

- OpenNGC contains 652 `Dup` and 10 `NonEx` rows, plus stellar and other classes. A naive import would overstate actual DSO coverage.
- Only 109 distinct Messier numbers appear in the structured `M` column; M102 is absent there. Preserve the disputed/alias treatment explicitly. Parsing the addendum is necessary for M45.
- The real 10,000-row Gaia sample occupies 360,000 bytes in the reduced layout and 327,262 bytes after gzip. Numerical catalogue blocks do not compress by an order of magnitude.
- 1,867 sample rows lack `pmra`. Null handling is required; the experimental binary uses NaN, and a production schema must document its missing-value representation and frame/epoch.
- A coarse 64×32 RA/sin(dec) binning occupied 1,358 cells, with up to 130 sample rows in one cell. This is an occupancy prototype only, not HEALPix or cone search. Fixed average-size tiles alone are insufficient.

### 3.4 What is not proved

Phone latency, memory and frame timing; R2 time to first byte and request limits under load; the rate limits that VizieR and the ESA archive apply to application traffic; whether those services welcome distributed app traffic; Simbad's guidance of about six to eight queries per second per address (third-party documentation only); fuzzy and typo recall; real alias fan-out; source crossmatching; and behaviour when an upstream service fails or changes. No Python microbenchmark substitutes for the deployment checks.

## 4. Size and offline selection

**Gaia is not hosted.** The full count multiplied by the measured reduced 36-byte layout is **65.22 GB decimal** (about 59.29 GB if the sample gzip ratio generalises), a projection from the full count. That is over six times the free R2 allowance, and the licence does not allow commercial redistribution. Gaia sources are reached through path 3. The earlier 500 GB R2 reserve and the two-release spatial layout scenario are withdrawn.

**What path 2 would hold.** Only tables we may publish and that fit. As an estimate, PGC (about one million galaxies) and 2MASS XSC (1.65 million extended sources) are 2.65 million rows before deduplication, or about 95 MB at 36 bytes per reduced row, plus aliases and provenance. These are the first candidates, subject to their rights. A larger Legacy Surveys selection is a candidate only after its catalogue licence is known.

**Storage budget (proposal).** The zone database `zones.db` is 716 MB in R2, according to the site's offline page. The free allowance is 10 GB of Standard storage, which leaves about 9.3 GB if nothing else is stored. This has not been checked against the bucket. A working ceiling of 5 GB for catalogue packs and indexes leaves room for retained previous versions and growth. It is an explicit budget scenario, not measured storage.

Proposed core membership, subject to source rights and final byte counts:

- All non-duplicate/nonexistent OpenNGC entries plus resolvable aliases and the addendum; keep redirects/history separately.
- Bright-star records through a stated visual-depth rule (proposed V≤6.5), including named bright stars absent from Gaia. Measure the resulting selection; the random deep sample cannot establish its count.
- Solar-system identity records and the approved planetary ephemeris assets. Keep ephemeris bytes outside the 50 MB catalogue-core budget.
- Optionally a small dated set of moving objects, if SBDB redistribution is cleared; otherwise moving objects are live-only. Core popularity must never constrain what a live search can find.

At 36 bytes per reduced stellar row, 100,000 stars consume 3.6 MB before metadata and aliases. The downloaded OpenNGC CSVs total 3.894 MB. These bounds suggest the 50 MB proposed core is plausible, but an installed SQLite core including metadata has not been built. Keep this gate open.

Optional packs: deeper DSO families and sky areas, and dated moving-object packs where rights allow. Keep each download unit within the proposed 250 MB compressed budget. Separate catalogue ID routing from spatial packs; a place on Earth is not a permanent partition of the celestial corpus.

## 5. Operating cost

**Target: $0 operating cost.** Costs that remain, none of which the catalogue adds to:

| Item | Cost | Note |
| --- | --- | --- |
| Apple Developer Program | $99 per year | Required to publish on iOS. |
| Google Play registration | $25 once | Required to publish on Android. |
| R2 beyond the free allowance | $0.015 per GB-month, $4.50 per million Class A and $0.36 per million Class B operations | Billed to the card on file automatically; budget alerts do not cap usage. Egress is free. |
| Custom domain | about $10 per year | Use an existing suitable domain if available. `r2.dev` is explicitly development-only; the production static path requires a custom domain. |

The free R2 allowance (Standard storage): 10 GB-month, 1 million Class A and 10 million Class B operations per month. Packs are single-file downloads, so they use few operations. With a cached root, Path 2 spends up to two Class B reads per lookup; a cold root adds a request. Ten million reads is therefore at most five million two-read lookups before root loads, downloads, retries and shared zone traffic. As an illustration only, 10,000 daily active users making four uncached identifier lookups a day would use 1.2 million lookups, or 2.4 million reads, a month. These are assumptions, not measurements, and the zone service shares the same account and its quotas; its current use is unknown. [R2 pricing](https://developers.cloudflare.com/r2/pricing/).

Build and ingestion run on the owner's machine or in GitHub Actions, which is free for public repositories (not re-verified in this investigation). The live paths have no direct usage charge to Astr under the proposed access model. Devices can share a public IP, so per-device queues do not establish provider-wide or per-IP quota compliance.

**Withdrawn.** The first version's scenario table ($76.85 to $116.82 a month, including a $50 operating reserve) priced a Worker, D1 and R2 search service that is no longer planned. The calculator [catalogue_d0_costs.py](../scripts/catalogue_d0_costs.py) and its output [catalogue-d0-costs.json](data/catalogue-d0-costs.json) remain as a record and are superseded.

**Multiple accounts.** Distributing the catalogue across several Cloudflare accounts to multiply free allowances is not part of the design. Cloudflare's agreement prohibits use intended to circumvent service limits or quotas without written permission, and one account suffices for the planned size. [Cloudflare terms](https://www.cloudflare.com/terms/).

**Production hosting gate.** [Cloudflare documents](https://developers.cloudflare.com/r2/buckets/public-buckets/) that `r2.dev` is development-only and custom-domain caching is unavailable there. Select the existing production domain, verify actual bucket usage and measure range/cache behaviour. Usage alerts and a client fallback do not cap public-bucket billing. A documented operator action to disable public access limits further exposure but cannot undo charges or guarantee zero overage; a strict zero-spend guarantee remains unproved. Retained releases count towards the 5 GB catalogue working ceiling.

**Free-tier risks.** R2 is not hard-capped, so exceeding the allowance bills the card on file. Mitigation: keep catalogue files immutable and few, set usage alerts, and define a fall-back in which the app serves from its local data when the remote index is unavailable. Workers on the free plan reject requests over their limit rather than bill, which is relevant to the existing zone Worker (100,000 requests a day, 10 ms CPU per invocation, per the checked documentation).

## 6. Remaining gates, in order

| Gate | Evidence still needed | Action |
| --- | --- | --- |
| G1 — source rights | Hipparcos and Gaia use under CC BY-NC with credit (no request planned); SBDB bundled-orbit redistribution; CelesTrak pack redistribution; PGC, 2MASS XSC, Legacy Surveys and Pan-STARRS catalogue terms | Owner decides which requests in [source questions](catalogue-source-questions.md) to send. The ESA request is optional. No messages sent by this investigation. |
| G2 — deep-source completeness | PGC, 2MASS XSC and any deeper survey exports, aliases, crossmatch and exclusions | Bounded samples first, then count and overlap reports. |
| G3 — final source selection | Bright-star and constellation tables, deep DSO portfolio approved for the intended distribution | Pin releases, schemas and provenance; list unsupported families explicitly. |
| G4 — lookup proof | Real alias fan-out, fuzzy recall, long names, multilevel block layout built from an approved real table | Build the layout from a real sample; measure with the approved real tables. |
| G5 — runtime proof | Phone latency, memory and frames; R2 time to first byte and cold start; upstream limits and failure behaviour for application traffic; free-allowance headroom | Measure on named physical Android and iOS devices. Check the R2 bucket's current contents and the zone Worker's usage. |
| G6 — core/pack proof | Actual membership and installed and compressed sizes; licence manifests | Build one complete core and one large optional pack; verify upgrade and rollback. |

Safe work can continue on D1 schema and repository contracts using synthetic fixtures and cleared OpenNGC data while these determinations are pending. Production catalogue publication and a claim that D0 is fully complete cannot.

## 7. Reproduce the measurements

No third-party raw catalogue or legal-page HTML is committed. Local inputs were downloaded to `/tmp/astr-d0`; hashes of the first experiment's inputs are in its JSON measurements. Small read-only requests were used, not full survey mirrors.

```sh
mkdir -p /tmp/astr-d0
curl -fL 'https://raw.githubusercontent.com/mattiaverga/OpenNGC/v20260501/database_files/NGC.csv' -o /tmp/astr-d0/NGC.csv
curl -fL 'https://raw.githubusercontent.com/mattiaverga/OpenNGC/v20260501/database_files/addendum.csv' -o /tmp/astr-d0/addendum.csv
curl -fL --get 'https://gea.esac.esa.int/tap-server/tap/sync' --data-urlencode 'REQUEST=doQuery' --data-urlencode 'LANG=ADQL' --data-urlencode 'FORMAT=csv' --data-urlencode 'QUERY=SELECT TOP 10000 source_id,ra,dec,phot_g_mean_mag,pmra,pmdec FROM gaiadr3.gaia_source WHERE random_index BETWEEN 0 AND 9999' -o /tmp/astr-d0/gaia-sample.csv
# Supply an actual product/version/contact User-Agent for operational JPL clients.
curl -fL 'https://ssd-api.jpl.nasa.gov/sbdb.api?sstr=C%2F2025%20R3&full-prec=true&alt-des=true' -o /tmp/astr-d0/comet.json
python3 scripts/catalogue_d0_benchmark.py --inputs /tmp/astr-d0 --scale 1000000 --output /tmp/astr-d0/result-1m.json
python3 scripts/catalogue_d0_benchmark.py --inputs /tmp/astr-d0 --scale 5000000 --output /tmp/astr-d0/result-5m.json
# Offline contract checks do not contact providers.
python3 scripts/astr_catalogue_paths.py --check
# Optional live measurements: one JPL/CelesTrak read each; respect update cadence between runs.
python3 scripts/astr_catalogue_paths.py --inputs /tmp/astr-d0 --live --contact YOUR_REAL_CONTACT --output /tmp/astr-d0/paths.json
dart run scripts/astr_catalogue_paths.dart
```

The source may update the comet solution; hash changes require recording a new retrieval, not rewriting old measurements. The benchmark scripts allocate temporary synthetic files, delete only their own temporary directory and write the requested output. They do not modify app databases. The live option contacts external services and should not be run in a loop; CelesTrak asks callers to stop at once on any non-200 response, and the prototype does.

## 8. Coverage and rights matrix (Phase 12)

The tables below are generated from [catalogue-source-matrix.json](data/catalogue-source-matrix.json) by `scripts/catalogue_matrix_check.py`; `python3 scripts/catalogue_matrix_check.py --check` fails when they differ from the JSON. Rows labelled prototype or candidate are not adopted. A coverage cell reads coverage status / route / rights status. The D0 release gate remains open. G1-G6 remain owner-gated; Phase 12 narrows them and closes none.

### Rights register

<!-- catalogue-matrix:rights:begin -->
| Source | Release | Stated licence | Obligations | Route | Rights status | Label | Request | Gate | Note |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| OpenNGC (`openngc`) | v20260501 | OpenNGC is released under CC-BY-SA-4.0 license | SA, credit | core | cleared-stated-licence | prototype | not-needed | G3 | Prototype pin. 14,033 rows include 652 Dup and 10 NonEx rows that are not objects; reconciliation is planned in plan 12-03. |
| Hipparcos main catalogue (`hipparcos-i239`) | I/239 (CDS), retrieved 2026-12-06 | The Hipparcos and Tycho Catalogues are distributed under the CC BY-NC 3.0 IGO licence and the Terms and Conditions for the use of these data require users to acknowledge ESA using 'Credit: ESA'. | NC, credit | core | cleared-under-ESA-NC-position | prototype | not-needed | G3 | Chosen as the bright-star source for measurement. Derived packs keep the non-commercial terms and say so; never relabelled CC BY-SA. Alternatives (Yale BSC, USNO NOMAD) are unverified here. Residual risk: ESA's archive terms require a request before any use or application that directly or indirectly generates a financial gain; ESA may read indirect gain more broadly than no advertising, purchases or tips (for example donations elsewhere linked to Astr). Quotes were taken through a summarising fetch tool and the owner should spot-check the three ESA URLs (assumption A12). An optional written ESA confirmation is non-gating. |
| Hipparcos-2 solution (`hipparcos-i311`) | I/311 (CDS) | none found for I/311: the ESA page names the Hipparcos and Tycho Catalogues and terms for this solution are not confirmed | not-established | not-used | candidate-not-adopted | candidate | drafted-unsent | G1 | Terms not confirmed. The question is drafted inside the ESA request and has not been sent. |
| Gaia DR3 (gaiadr3.gaia_source) (`gaia-dr3`) | 2022-06-13 | Gaia data are distributed under the CC BY-NC 3.0 IGO license. | NC, credit | live-only | cleared-under-ESA-NC-position | reference | not-needed | G1 | Not hosted: about 65 GB at the reduced layout exceeds the free allowance and the licence does not allow commercial redistribution. Reached by live lookup, VizieR I/355/gaiadr3 first with the ESA archive as backup. Residual risk: ESA's archive terms require a request before any use or application that directly or indirectly generates a financial gain; ESA may read indirect gain more broadly than no advertising, purchases or tips (for example donations elsewhere linked to Astr). Quotes were taken through a summarising fetch tool and the owner should spot-check the three ESA URLs (assumption A12). An optional written ESA confirmation is non-gating. |
| Gaia DR3 bright subset (`gaia-dr3-bright-subset`) | 2022-06-13 (parent release; no subset selected) | Gaia data are distributed under the CC BY-NC 3.0 IGO license. (parent release terms) | NC, credit | not-used | candidate-not-adopted | candidate | not-needed | G3 | Not selected for the Phase 12 core. A subset would keep the parent non-commercial terms. |
| AT-HYG (David Nash) (`at-hyg`) | v4.0 of 2026-07-26 | Creative Commons Attribution-ShareAlike 4.0 International License | SA, credit | not-used | candidate-not-adopted | candidate | not-needed | G1 | Licence chain unresolved (assumption A8): AT-HYG relicenses a merge that includes Gaia DR3 and Hipparcos (CC BY-NC 3.0 IGO) as CC BY-SA 4.0, and this matrix does not relabel upstream terms. Candidate only. Asteria and Stellarium Web are not clearance. |
| COBS comet observations (`cobs`) | data policy page retrieved 2026-12-06 | Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International License | SA, NC, credit | not-used | candidate-not-adopted | candidate | not-needed | G1 | Candidate only (D-02a). Share-alike plus non-commercial would bind any derived pack. Comparable apps are not clearance. |
| PGC2003 (CDS VII/237) (`pgc2003`) | PGC2003 | none found: release-specific redistribution terms not read | not-established | live-only | live-only-uncleared | reference | drafted-unsent | G1 | About one million galaxies. Needs the original CDS export (up to 12 aliases; HEASARC keeps four), release terms and deduplication before any pack. |
| 2MASS All-Sky Extended Source Catalog (fp_xsc) (`2mass-xsc`) | All-Sky XSC | none found: the IRSA acknowledgement page names no redistribution restriction | not-established | live-only | live-only-uncleared | reference | drafted-unsent | G1 | An acknowledgement page alone does not clear a catalogue. Overlaps PGC and cannot be summed with it. |
| DESI Legacy Surveys DR10.1 and DR9 (`legacy-surveys`) | DR10.1 southern sweeps plus DR9 northern footprint | none found for the catalogue; images are CC BY 4.0 | not-established | live-only | live-only-uncleared | reference | drafted-unsent | G1 | The image licence never clears a catalogue. Footprint is partial. |
| Pan-STARRS1 (`pan-starrs1`) | PS1 archive | none found: the archive page states no licence | not-established | live-only | live-only-uncleared | reference | drafted-unsent | G1 | Unresolved. The deep-source draft says to ask MAST. |
| SDSS public releases (`sdss`) | none selected | none read: described as public domain in a secondary summary only; no primary licence was read | not-established | live-only | live-only-uncleared | reference | drafted-unsent | G1 | Secondary source only. The deep-source draft names no SDSS request, so the owner must read the primary licence and add one if hosting is wanted. |
| JPL Small-Body Database API and Query (`jpl-sbdb`) | API v1.3 | the SSD FAQ, read 2026-12-19, says no permissions are needed and the data are considered public domain; the API fair-use policy governs live calls | not-established | live-only | live-only-uncleared | reference | drafted-unsent | G1 | Live identity and orbital solutions only, by the Astr live-only decision of 2026-12-19: no orbit set or name index is bundled. An earlier reading that the FAQ asks publishers for permission is out of date. The drafted confirmation request is unsent and gate G1 is unchanged. |
| CelesTrak GP and SATCAT (`celestrak`) | GP JSON/CSV and SATCAT | none found for redistribution; the usage policy covers access only | not-established | live-only | live-only-uncleared | reference | drafted-unsent | G1 | Device calls only: GP once per update, stop on any non-200. No element packs or SATCAT-derived indexes are published. |
| SsODNet Quaero (IMCCE) (`quaero-ssodnet`) | official API, no release pin | none found for derived indexes; the official API is described as intended for developer integrations and app limits are unverified | not-established | live-only | live-only-uncleared | candidate | drafted-unsent | G1 | Discovery adapter candidate for small bodies. Derived alias indexes are uncleared (D-01); app limits, caching and attribution are unconfirmed. |
| SIMBAD astronomical database (CDS, Strasbourg) (`simbad`) | live service, no release pin | none found for redistribution: no licence for redistributing SIMBAD data was found; the pages read ask for an acknowledgement and the app does not bundle or redistribute SIMBAD data | credit, not-established | live-only | live-only-uncleared | candidate | drafted-unsent | G1 | Live-only provider queried at runtime for bright-star name, alias and prefix lookups; the app does not bundle or redistribute SIMBAD data and bundling is not cleared. Rate guidance of about six queries per second per address, with a temporary IP block of roughly an hour if exceeded, comes from third-party documentation and is close to the six to eight per second already cited in the D0 report: confirm on the SIMBAD page before shipping. Evidence shows exact, prefix and no typo correction on a bounded sample; typo coverage is not claimed and SIMBAD cannot stand in for Gaia. |
| JPL Solar System Dynamics planetary satellite pages (names and identifiers) (`jpl-ssd-satellites`) | pages as read 2026-12-19 | the SSD FAQ says no permissions are needed and the data are considered public domain, with a citation and no implied endorsement | credit | core | cleared-stated-licence | prototype | not-needed | G3 | Names, numerals, designations and NAIF codes only. No position is computed for these moons and the mean elements are not used. |
| JPL planetary ephemeris kernel (DE442s) (`jpl-planetary-kernel`) | de442s.bsp, 32,701,440 bytes (as recorded in NOTICE) | NAIF permits redistribution of unmodified NAIF kernels (as recorded in NOTICE; rules at https://naif.jpl.nasa.gov/naif/rules.html) | not-established | not-used | not-used | reference | not-needed | G3 | Not a catalogue hosting source. Satellite kernels and the solar-system identity source are not selected here. |
| CDS VI/49 constellation boundaries (`cds-vi49-constellations`) | VI/49 (Delporte via Davenhall and Leggett) | none found: the licence text was not read | not-established | not-used | candidate-not-adopted | candidate | not-needed | G3 | Licence text unread (assumption A11). Constellations stay no-source-selected until a source with a stated licence is chosen. |
<!-- catalogue-matrix:rights:end -->

### Coverage by family and search mode

<!-- catalogue-matrix:coverage:begin -->
| Family | Exact | Name | Alias | Prefix | Typo |
| --- | --- | --- | --- | --- | --- |
| `stars-bright-core` | not-measured / core / cleared-under-ESA-NC-position | demonstrated-on-sample / live-only / live-only-uncleared | documented-not-tested / live-only / live-only-uncleared | demonstrated-on-sample / live-only / live-only-uncleared | unsupported-by-provider / live-only / live-only-uncleared |
| `stars-deep` | demonstrated-on-sample / live-only / cleared-under-ESA-NC-position | not-measured / live-only / cleared-under-ESA-NC-position | not-measured / live-only / cleared-under-ESA-NC-position | not-measured / live-only / cleared-under-ESA-NC-position | not-measured / live-only / cleared-under-ESA-NC-position |
| `deep-sky-core` | demonstrated-on-sample / core / cleared-stated-licence | demonstrated-on-sample / core / cleared-stated-licence | demonstrated-on-sample / core / cleared-stated-licence | demonstrated-on-sample / core / cleared-stated-licence | demonstrated-on-sample / core / cleared-stated-licence |
| `deep-sky-deep` | not-measured / live-only / live-only-uncleared | not-measured / live-only / live-only-uncleared | not-measured / live-only / live-only-uncleared | not-measured / live-only / live-only-uncleared | not-measured / live-only / live-only-uncleared |
| `solar-system` | not-measured / not-used / not-used | not-measured / not-used / not-used | not-measured / not-used / not-used | not-measured / not-used / not-used | not-measured / not-used / not-used |
| `small-bodies` | demonstrated-on-sample / live-only / live-only-uncleared | demonstrated-on-sample / live-only / live-only-uncleared | documented-not-tested / live-only / live-only-uncleared | demonstrated-on-sample / live-only / live-only-uncleared | demonstrated-on-sample / live-only / live-only-uncleared |
| `artificial-satellites` | demonstrated-on-sample / live-only / live-only-uncleared | demonstrated-on-sample / live-only / live-only-uncleared | not-measured / live-only / live-only-uncleared | demonstrated-on-sample / live-only / live-only-uncleared | not-measured / live-only / live-only-uncleared |
| `constellations` | no-source-selected / not-used / candidate-not-adopted | no-source-selected / not-used / candidate-not-adopted | no-source-selected / not-used / candidate-not-adopted | no-source-selected / not-used / candidate-not-adopted | no-source-selected / not-used / candidate-not-adopted |
<!-- catalogue-matrix:coverage:end -->

### Gates

<!-- catalogue-matrix:gates:begin -->
| Gate | Name | State at Phase 12 close | Phase 12 recorded | Owner pending |
| --- | --- | --- | --- | --- |
| G1 | source rights | open | Rights register complete for 18 sources. Every uncleared source is live-only and its request is drafted and unsent. Nothing has been sent to any provider. | Owner reviews and sends the drafts in docs/catalogue-source-questions.md from their own identity, then records each reply in the matrix. The optional ESA confirmation is non-gating. |
| G2 | deep-source completeness | narrowed | Deep families are recorded live-only and live route coverage is not demonstrated. OpenNGC Dup and NonEx reconciliation is carried by plan 12-03. | PGC2003, 2MASS XSC and deeper-survey exports, aliases, crossmatch and exclusions need their rights replies first (G1), then bounded samples. |
| G3 | final source selection | narrowed | OpenNGC v20260501 is pinned by SHA-256; Hipparcos I/239 is chosen as the bright-star source for measurement; constellations have no source selected. | Owner confirms the bright-star choice (AT-HYG stays a candidate) and selects a constellation source with a stated licence. |
| G4 | lookup proof | open | No cleared table is large enough to need static blocks. The OpenNGC local alias prototype is a laptop measurement. The device measurements are recorded as not measured, so no phone evidence revises this gate and it stays open. | Real alias fan-out, fuzzy recall, long names and a multilevel block layout from an approved real table, after the rights replies, then the named physical-device runs (D-05). |
| G5 | runtime proof | narrowed | The owner recorded the Cloudflare bucket gate as partial on 2026-12-07: O1 (r2.dev disabled, no custom domain assigned), O2 (30-day dashboard cards: 750.57 MB stored, 4 Class A and 7 Class B operations) and O5 (budget alerts set, informational only) are recorded. O3 (production-domain range and cache test) and O4 (kill-switch rehearsal) were deferred. No measurement on a physical phone exists: the device measurements are recorded as not measured, no emulator figure is substituted and no R2 timing exists. | Owner runs the named iOS and Android device measurements (D-05), the O3 range and cache test and the O4 kill-switch rehearsal (D-06). Upstream limits and free-allowance headroom under application traffic stay unmeasured. |
| G6 | core and pack proof | open | No installed core has been built or measured on a device; sizes in the D0 report are proposals. The prototype core is a desktop artefact outside the repository and holds no bright stars. The device measurements are recorded as not measured, so the gate stays open. | Build one complete core and one large optional pack, measure installed and compressed bytes on devices and verify upgrade and rollback (Phase 15). |
<!-- catalogue-matrix:gates:end -->

## Phase 12 update

Date: 2026-12-07. The D0 release gate remains open. Phase 12 narrowed three gates (G2, G3 and G5), left G1, G4 and G6 open and closed none. Everything below is a prototype or candidate; nothing is adopted.

**What was narrowed.**
- **Matrix.** The rights register covers 18 sources and the coverage table covers families by search mode (section 8, generated from `docs/data/catalogue-source-matrix.json`). Every uncleared source is live-only. Prototype and candidate labels are carried through every row.
- **OpenNGC Dup and NonEx reconciliation** (`docs/data/catalogue-core-probe.json`, release v20260501 pinned by SHA-256). The 14,033 source rows split into 13,371 objects, 652 Dup rows and 10 NonEx rows. Of the 652 Dup rows, 649 resolve by an NGC or IC name, 2 by a component suffix and 1 by the Messier column, and none is unresolved (the file also records 3 rows whose target was found only after ignoring a candidate that is itself a Dup). The 10 NonEx rows are stated non-existent and become retired identities, so the prototype holds 662 redirects. The alias table has 65,100 alias-to-object pairs over 65,089 distinct keys (65,764 pairs if the Dup and NonEx rows were indexed), with a largest fan-out of 3.
- **Prototype core sizes, desktop-not-phone.** The prototype core is built outside the repository and never shipped: 3,518,464 bytes as SQLite and 1,003,934 bytes gzipped. Desktop timings (2,000 queries each, seed 20261206) are an exact-key p95 of 0.0047 ms and a 50-row prefix p95 of 0.0176 ms. These are laptop figures, not a phone measurement and not a core size.
- **Bright stars: not included.** The probe records `bright_stars.included` false with the reason "no owner-supplied bright-star file; bright stars not included; nothing substituted". The prototype core therefore holds OpenNGC only. The owner can supply `bright-stars.csv` later, as described in [catalogue owner gates](catalogue-owner-gates.md), and the probe will then record its row count and SHA-256.
- **Validators.** `python3 scripts/catalogue_matrix_check.py --check` (matrix, rendered tables and forbidden-claims scan) and `python3 scripts/catalogue_identity_check.py --check` (identity vectors shared with the Dart tests) pass. `python3 scripts/catalogue_capacity_check.py` reports the device state `not-measured`, the bucket gate `partial` and a budget model that flags its assumed inputs. A validator state is computed, never typed.
- **Runbook.** [Catalogue owner gates](catalogue-owner-gates.md) gives the owner's steps for the device runs, the Cloudflare checks and the request drafts.
- **Contracts for D1.** Stable IDs, the append-only ledger, the lookup states, redirects, the identity record, capabilities and the legacy migration boundary are built as code and fixtures; see [runtime contracts](runtime-contracts.md#catalogue-identity-and-lookup-contract-phase-12). The repository over local, static and live paths is not built.

**What remains owner-gated.**
- **Source requests (G1).** None was sent. Nine sources carry the status drafted-unsent and the drafts are in [source questions](catalogue-source-questions.md). G1 stays open.
- **Device runs (D-05).** Recorded as not measured: the owner deferred them, no measurements file exists and no emulator figure is substituted. Budgets are therefore not locked (see the specification, section 10). G4 and G6 stay open.
- **Cloudflare bucket gate (D-06).** Recorded as partial on 2026-12-07. O1 (public development URL disabled, no custom domain), O2 (30-day dashboard cards: 750.57 MB stored, 4 Class A and 7 Class B operations) and O5 (budget alerts set, informational only) are recorded. O3 (production-domain range and cache test) and O4 (kill-switch rehearsal) were deferred and are unproven. This narrows G5 and nothing more.

**Residual-risk notes.** AT-HYG is a candidate that is not adopted: it relicenses a merge that includes Gaia DR3 and Hipparcos (CC BY-NC 3.0 IGO) as CC BY-SA 4.0, and that licence chain is unresolved. The ESA terms were re-read on 2026-12-06 through a summarising fetch tool, and ESA may read "indirect gain" more broadly than no advertising, purchases or tips, so the owner should spot-check the three ESA pages; an optional written confirmation is non-gating (see the specification, section 11).
