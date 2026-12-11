# Phase 14: Rebuilt and validated zone release - Research

**Researched:** 2026-12-09
**Domain:** Satellite-radiance-to-sky-brightness calibration (VIIRS VNL + SQM ground truth), binary dataset release engineering on Cloudflare R2/Workers (free plan), release-keyed client cache migration (Flutter/Hive)
**Confidence:** MEDIUM (codebase and local-data findings HIGH; external science and Cloudflare billing details MEDIUM/LOW where marked)

## Summary

Phase 14 is three coupled projects that share one artifact: (1) a pre-registered calibration study that decides between a physically based "calibrated chain" and the legacy chain with the ladder applied; (2) a release builder that emits one immutable binary (`ASTR` format), a manifest and a bundled block index for whichever chain wins; (3) a serving/consumer migration (D1 to R2, release identity in every answer, release-keyed app cache, rehearsed rollback). Only (1) has an uncertain outcome. (2) and (3) must be built so they ship the same way whichever chain is adopted (D-04).

Local measurements made this session (no production calls) change the starting picture. The VNL source raster on disk is `VNL_npp_2024_global_vcmslcfg_v2_c202502261200.average_masked` and covers only latitude 75°N to 65°S, so every cell outside that band is **missing coverage, not implicit Zone 1**; the 25-city "McMurdo PASS" is an artefact of that gap. The legacy file contains an estimated ~15,000 fully surrounded "holes" (absent cells whose six neighbours are all stored, a few hundred amid Zone 4+), produced by assigning VIIRS pixel centres to H3 cells; those holes are currently served as implicit Zone 1. Singapore's historical failure is a coordinate-placement problem: the test point is the island centroid about 8 km from the CBD; the CBD cell is Zone 9 at 183 nW/cm²/sr. Reykjavik and Ushuaia read high because the legacy chain maps a single cell's maximum pixel radiance (plus scatter) straight to a zone, so a small town with a bright core rates like a megacity core.

The Falchi et al. 2016 legend uses twofold steps from 1% of 174 µcd/m², and its class edges from 0.32 upward are exactly the Astr ladder edges (Falchi prints them rounded as 10.2, 20.5 and 41). So the ladder can be kept with real citations, and only the merging of Falchi's six darkest classes into Zone 1 is labelled an Astr choice. The ground-truth side is thinner than CONTEXT assumes. Globe at Night is CC BY 4.0 on its maps page, but the GaN-MN station page states no licence, and its CSVs carry a `device_code` without coordinates. Sky brightness has risen about 9.6% per year (Kyba 2023), about 0.1 mag a year, so readings must be time-matched to the 2024 composite. Natural-sky variation (airglow about 0.4–0.5 mag over a solar cycle, galactic and zodiacal terms several tenths) is the same size as the gap between Zone 1 and Zone 2 (0.30 mag). Expect the D-03a feasibility gate to report bands 1–3 as "not validated" unless the natural-sky treatment is strong.

**Primary recommendation:** Order the phase strictly as follows: pre-register, then fit, then build, then serve, then activate. First freeze and hash the ground data (2023–2025 readings only), fix the natural-sky and haze treatment, measure the legacy baseline, and commit the pre-registration file before any candidate run. Build a single release builder that evaluates sky brightness at **every candidate H3 cell centre** (no pixel-centre assignment, no MAX accumulator). It writes `ASTR` v2, a manifest, a bundled `.bin` block index and per-block CRC32. Serve from R2 through a Worker that bundles the active and previous release indexes, pins every R2 range read with `onlyIf.etagMatches`, and answers identity, coverage and `implicit` on every response. The app caches by release and never deletes saved-place stores.

## Architectural Responsibility Map

| Capability | Primary Tier | Secondary Tier | Rationale |
|------------|-------------|----------------|-----------|
| Ground-data acquisition, filtering, freezing, hashing | Offline pipeline (Python, `scripts/`) | Repo (`docs/data/`, committed snapshot manifest) | Reproducible science; never in the Worker or app |
| Natural-sky subtraction and haze filtering for calibration | Offline pipeline | — | Validation-only per D-17; zone inputs never see aerosol (D-05) |
| Kernel fitting, leave-region-out validation, adoption decision | Offline pipeline | Repo (pre-registration file + commit hash) | D-03/D-03b; must be auditable |
| Full-map zone generation, `ASTR` binary, manifest, block index | Offline pipeline (release builder) | — | One immutable artifact per release (D-14) |
| Release storage | Database/Storage (R2 object per release) | — | D-13a: D1 retired; R2 takes a single binary upload |
| Active-release pointer and bundled block indexes | API/Backend (Worker deployment) | R2 `releases/<id>/manifest.json` as the published record | D-13b: index bundled, not fetched; pointer must not cost an R2 read per lookup |
| Zone lookup, coverage decision, integrity check, identity fields | API/Backend (Worker) | — | Consumers must never mix releases (D-10) |
| Legacy `/zone/` response shape | API/Backend (Worker) | — | D-11: kept for installed apps |
| Release-keyed cache, legacy-entry migration, prune, reject incompatible answers | Client (Flutter data layer: `CachedZoneRepository`, Hive `zoneCache`) | — | D-12; storage/interrupt safety on device |
| Sky verdict consuming `r` from a calibrated release | Client (domain logic `SkyVerdictCalculator`) | — | Today it converts radiance with the legacy chain (see Pitfall 6) |
| Saved places and their metadata | Client storage (SQLite `user_locations.db`, Hive `locations`, GetStorage) | — | Must be byte-identical across activation/rollback (D-15c) |
| Explanations (scale, calibration, offline, light pollution) | Website (`website/content/*.mdx`, TS ports) | Flutter mirror, `docs/*.md` | Website first (D-16, AGENTS.md) |

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions

#### Scale and calibration science
- **D-01:** **The zone scale is re-derived from published sources, not kept because it fits the old data.** The v2.0 ladder (doubling from r = 0.32) was justified partly by reproducing the legacy `zones.db` thresholds, which is circular, and its Falchi 2016 match is marked unverified in `docs/astr_zone_scale.md`. The researcher first verifies the Falchi 2016 legend and the published SQM/Bortle correspondences. Every edge and class meaning is then cited, or labelled an Astr choice. The ladder is changed if the sources do not support it. Owner requirement (2026-12-09): the scale must be research-backed, not generated. — **Reversibility:** costly — zone edges appear in the spec, website zone-scale page, Python/Dart/TypeScript references, test vectors and the stored dataset.
- **D-02:** **Ground truth is Globe at Night (CC BY 4.0, confirmed 2026-12-09; attribution required) plus other openly licensed SQM networks**, each licence checked one by one before use. Globe at Night includes both naked-eye limiting-magnitude reports and Sky Quality Meter readings, plus its fixed-station monitoring network (GaN-MN), which is the preferred calibration source. Falchi 2016 and the Lorenz atlas are comparison references only: never fitted, never redistributed. Only astronomical-darkness, moonless, clear readings are used, with a natural baseline subtracted. The station snapshot and VNL composite are frozen with recorded hashes.
- **D-03:** **Adoption rule, thresholds written down before any candidate result.** The calibrated chain replaces the legacy chain only if, on held-out regions, it meets the absolute bias and RMSE targets AND its RMSE beats the legacy chain by a fixed margin on the same stations. The spec's proposed 0.10 bias and 0.30 RMSE mag/arcsec² are **starting proposals, not final**: the natural sky itself varies by a few tenths of a magnitude (airglow with the solar cycle, zodiacal light, galactic background, latitude; sizes unverified, researcher to cite), so the targets are set from the measured scatter of the ground data after the natural-sky treatment in D-17, and must not be tighter than that scatter can resolve. The targets are confirmed after the legacy baseline is measured and before the candidate runs. Split is leave-region-out. Metrics per stratum and overall: bias, MAE, RMSE, zone confusion matrix, share within ±1 zone, station count.
- **D-04:** **Fallback if the calibrated chain fails: the legacy chain with the ladder applied, fully released** (identity, manifest, rollback). The failed adoption is published as a measured result.
- **D-05:** **Aerosol never decides a zone.** A zone is a fixed property of a place, defined for a clear night with a standard reference atmosphere, and aerosol varies by night and season. Live aerosol belongs only to the Phase 13 sky state. Locked: no aerosol term, no per-place or per-season aerosol value, and no AOD-dependent adjustment goes into the zone, the dataset or the release. The reference atmosphere is named and recorded in the release manifest. Owner decision (2026-12-09). What stays open for the researcher is only how to treat haze inside the station readings used for calibration (for example filtering to clear, low-aerosol nights, or removing the aerosol contribution before fitting), chosen from cited practice (Falchi, Cinzano and similar). That choice affects the fit's data, never the zone's inputs.
- **D-06:** The known model issues in `docs/astr_zone_scale.md` §7 (fixed 5.55 km pixel and latitude distortion, excluded self-scatter, 80 km versus 195 km radius, no elevation or mountain screening, VIIRS blue blindness, accumulator max semantics) are tested during calibration. Which of them change the chain is decided from the measured results.

#### 25 reference locations and the three failures
- **D-07:** **The 25-city "expected" zones are re-derived from measurement.** Each city is reported against measured SQM where a station exists; the atlas appears only as a labelled comparison. Cities without a measurement are marked "atlas-only" and never count towards accuracy. (The existing `website/content/data/validation-25.json` expectations came from the Lorenz atlas with legacy thresholds.)
- **D-08:** **Reykjavik, Singapore and Ushuaia are investigated, not assumed.** The Phase 2 causes ("likely VNL artifact") were never measured. Owner recollection (2026-12-09): the problem looked like a latitude/longitude problem rather than a zone problem, and Singapore is a very bright place. Investigation order: (1) test coordinates and the H3 cell each lands in, against its neighbours (Phase 2 already found H3 placement errors for other cities); (2) the VNL composite values around each; (3) only then a data-quality or inherent-limit conclusion, with evidence. A fixable cause is fixed in the rebuild. An inherent limit is published as a tagged limit with its uncertainty. A VIIRS-artifact label needs supporting evidence.
- **D-09:** **Measured accuracy and formula parity are reported separately** (Python, Dart and TypeScript agreeing is not accuracy). Every failing station carries a failure tag (aurora/polar noise, equatorial cloud, snow, altitude, local lighting, coordinate placement, no data).

#### Release identity, API and cache
- **D-10:** **Every Worker answer carries the release id, schema version, model version and coverage**, and a published manifest carries the SHA-256 and cell counts. Consumers reject an answer from an incompatible release, so requests never mix releases. — **Reversibility:** one-way — the response shape and manifest become a published contract for installed apps.
- **D-11:** **The field rename ships with the new schema version.** The new schema returns `radiance` and the physical ratio `r` (replacing `ratio` and `bortle`). The legacy `/zone/` shape stays for installed apps until it is retired, so a rename cannot silently change meaning. — **Reversibility:** one-way — installed apps parse these fields; the legacy shape must be kept for them.
- **D-12:** **The cache is keyed by release.** The previous compatible release stays usable until the new one validates, then old entries are pruned. Existing `legacy-unversioned` entries (`CachedZoneRepository.legacyRelease`) migrate as the first, lowest-trust release.
- **D-13:** **Confirmed sparse darkness stays distinct from missing coverage.** An absent cell in a validated table is implicit Zone 1 (owner decision 2026-11-07); transport failure, timeout, offline and server errors stay unavailable and never become Zone 1. The release manifest declares the coverage that makes an absent cell confirmable.

#### Serving, activation and rollback
- **D-13a:** **Zone lookups are served from the R2 release file, and D1 is retired.** Owner decision (2026-12-09), after measurement. Reason: the account is on the Cloudflare free plan, where D1 allows 100,000 row writes a day (a 37.5M-row import is about 375 days) and documents a 500 MB database limit (the current `astr-zones-db` is 1.29 GB, loaded before free-tier enforcement of 2026-09-01). D1 imports are SQL `INSERT`s, so every row counts as a write; there is no binary upload. R2 takes the binary `zones.db` (format `ASTR` v1: 16-byte header, 37,528,537 sorted 20-byte records `u64 h3 LE, u8 zone, f32 radiance, f32 sqm`) as one upload, with free 10 GB storage and 10M reads a month. The Worker finds a cell with a block index and one range read. Accepted cost: a slower first lookup per new place (owner: up to about 2 s is fine); repeat lookups come from the app's cache. — **Reversibility:** costly — Worker lookup path, pipeline output and setup docs change; returning to D1 needs a paid plan for the import.
- **D-13b:** **Measured latency (2026-12-09, Cloudflare SIN, 181 lookups of 60 real cells, both stores returned identical zones).** Inside Cloudflare: D1 median 94 ms (p95 104); R2 first read of a block median 429 ms (p95 about 1 s, max 1.6 s); R2 repeat read median 73 ms. Loading a 286 KB block index from R2 on a new Worker instance cost 0.5 to 0.8 s, so **the index is bundled into the Worker code**, not fetched. Single location and session only; the planner may re-measure from another region and must try smaller blocks or edge caching only if they keep the free-tier budget.
- **D-14:** **Each release is a separate R2 object plus a small active-release pointer.** Build locally, upload under a release-specific key, verify the object's size and SHA-256 against the manifest, then flip the pointer. The previous release object stays until retired, and rollback is flipping the pointer back. No row loading at any step. The offline `/download` serves the same release object, so online and offline share one release id and hash (this closes the offline-identity gap). — **Reversibility:** costly — Worker routing and the app's release handling depend on the pointer.
- **D-14a:** **Migration from D1.** The current D1 database stays serving until the R2 path is validated against it on a sample of cells (identical zone, radiance and sky brightness), then the Worker switches and D1 is retired. Validation uses a bounded sample, never a full-table scan (the `/health` incident).
- **D-15:** **The rollback rehearsal must prove all four:** (a) the pointer flips back with verified zone answers; (b) interrupted activation, a corrupt artifact and a storage-full failure each leave the app on its last compatible release; (c) saved places and their metadata are identical before and after, and only zone caches change; (d) the rehearsal stays inside the free tier (bounded requests, no full scans).
- **D-15a:** **Step zero: confirm free-tier budgets before building.** Worker requests (100,000 a day on the free plan), R2 reads (10M a month) and storage, with the expected lookup volume; and whether a ranged R2 read is billed as one read (believed, unverified).

#### Calibration gates
- **D-03a:** **Feasibility gate before any fit.** Count usable stations (after the D-02 filters) per region and per zone band (1-3, 4-6, 7-9). If a band or the held-out regions are too thin to judge, say so before fitting, and report that band as not validated instead of claiming accuracy.
- **D-03b:** **Thresholds are committed before the candidate runs.** The adoption thresholds, margin, strata and held-out regions are written to a file in the repository and committed; that commit's hash is recorded in the validation report, and the candidate run must come after it. A change after results starts a new pre-registration and is reported.

#### Documentation and acceptance
- **D-16:** Zone specification, pipeline and source provenance, release manifests, website explanations (light pollution, zone scale, offline) and live consumer fields must agree before dataset acceptance. Website first, then the Flutter mirror, per the project rule; every task summary lists the affected files and the actual checks run.

#### Zone is a fixed baseline, not the sky state
- **D-16a:** **A zone is a fixed property of a place: its long-term typical clear, moonless night under a named reference atmosphere, including the skyglow that normally reaches it.** It does not define tonight's sky state. Live aerosol (haze, burning, fireworks), clouds, Moon and twilight belong to the sky verdict. A reading taken outside reference conditions is excluded or corrected before it can influence a zone. Owner decision (2026-12-09).
- **D-17:** **Natural-sky variation is handled explicitly in validation.** Each ground reading is compared after subtracting a cited, published natural-sky model, or the variation is carried as stated uncertainty. Phase 14 uses that published model for validation only and does not build its own; Phase 14.1 reuses or extends it for the live sky state, so there is no circular dependency. The 22.0 mag/arcsec² baseline stays the fixed convention the zone ratio is defined against, so this variation affects validation, not the zone definition. Whether natural-sky terms later enter the live sky state is a separate question (see deferred ideas).
- **D-18:** **The zone's reference atmosphere must equal the baseline atmosphere the sky model assumes.** The release manifest names the reference atmosphere, and the Phase 13 baseline (`k_V` at the reference AOD, `AOD_REFERENCE` in `scripts/astr_sky.py` and its Dart and TypeScript mirrors) is shown to match it, so aerosol is neither counted twice nor left out.

### Claude's Discretion
- Release id naming scheme and manifest layout, within D-10.
- Which candidate extra open SQM networks to include, after licence checks (D-02).
- The "fixed margin" over legacy in D-03, once the legacy baseline is measured.
- Failure-tag vocabulary beyond the listed set.

### Deferred Ideas (OUT OF SCOPE)
- None from this discussion beyond the items now folded into scope.
- Retiring the legacy `/zone/` response shape for installed apps: a later phase once adoption of the new schema is measured.
- End-to-end check of the sky verdict against what observers reported: assigned to Phase 14.1 (D-28, D-29). Phase 14's frozen and cleaned ground data must be kept in a form 14.1 can reuse.
- Multi-model cloud forecast confidence and a seeing estimate that respects cloud (backlog 999.1), proposed as their own phase.

Also out of scope (CONTEXT domain): live aerosol effects on the sky state (Phase 13), catalogue work (Phases 15+), any AQI-to-zone conversion; natural sky in the live sky state and aurora chance (Phase 14.1, D-19 to D-27).
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| ZREL-01 | Zone calibration uses pinned source/ground data, a verified satellite-radiance-to-sky-brightness method and adoption thresholds fixed before evaluation, with region-held-out validation. | Pinned VNL identity and hash (Environment); Falchi 2016 method and reference atmosphere (Science §1, §3); ground-data licences, access and time window (Science §2); natural-sky and haze treatment (Science §4, §5); pre-registration ordering and LORO-CV (Pattern 1); station radial-profile fitting (Pattern 2) |
| ZREL-02 | All 25 reference locations are rechecked against the rebuilt dataset, the three historical failures are investigated explicitly, and measured accuracy is reported separately from formula consistency. | Measured local evidence for Reykjavik/Singapore/Ushuaia/McMurdo (Science §6); circular Phase 2 expectations (Pitfall 9); failure-tag vocabulary; accuracy-vs-parity split (Validation Architecture) |
| ZREL-03 | People receive zone data with compatible dataset/schema/model identity, validated coverage and integrity; confirmed sparse darkness is distinguishable from missing coverage and requests never mix releases. | VNL coverage 75°N–65°S (Science §6); H3 sampling holes (Pitfall 2); Worker v2 contract with `onlyIf.etagMatches` + CRC32 (Patterns 4–5); manifest layout (Pattern 3); app release-keyed cache (Pattern 6); verdict must consume `r` (Pitfall 6) |
| ZREL-04 | Interrupted dataset activation, corruption and storage failures preserve a last usable compatible release; rollback is rehearsed without deleting saved user metadata. | Pointer-in-deployment with two bundled releases (Pattern 4); Worker rollback retention limits (Pitfall 8); saved-metadata stores inventory (Runtime State Inventory); rehearsal design and cost (Pattern 7); Hive field-index migration (Pattern 6) |
</phase_requirements>

## Project Constraints (from CLAUDE.md)

- Flutter/Dart app, Riverpod state, GoRouter; zone data on **Cloudflare Workers + R2/D1** (active production infrastructure); Open-Meteo for weather. No platform change.
- Repository methods return `Future<Either<Failure, T>>` or the established `DataEnvelope<T>`; datasources throw, repositories wrap; unknown values are null, never synthetic zero.
- Strict analyzer (`strict-casts`, `strict-inference`, `strict-raw-types`), `prefer_final_locals`, typed locals, single quotes; generated files via `dart run build_runner build` (Hive adapters with `hive_ce_generator`).
- Naming: `i_` interfaces, `_impl` implementations, `Fake*`/`Mock*` test doubles, test fixtures `t*`, `sut`.
- `debugPrint` with class prefix; inline comments cite spec IDs (use `D-xx`/`ZREL-0x`).
- Doc comments on public API; cite `docs/*.md` for algorithms.
- GSD workflow: edits only through GSD commands.
- **Owner memory rules (binding):** check cost before any production call; never call `/health` or `/stats` on production; prefer local `data/zones/zones.db`; owner docs and `website/` design system are the authority, never existing code; website first, then Flutter mirror, then screens; unavailable values show `--:--` plus one (i) pill.
- **Website `AGENTS.md` (binding for website files):** code on pages is read from source via `content/source/manifest.json` + `node scripts/sync-source.mjs`, never pasted; `npm run check` is a stop sign (never edit a check, hash or vector to pass); sky-science pages mark unverified claims and proposals visibly; one-off analysis data lives in `content/data` with provenance; verification order `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod`; app and website changes are separate commits; never stage `.planning` or root `CLAUDE.md`.
- **Conflict to surface:** `website/AGENTS.md` line 174 lists "the zone scale is a doubling ladder from thirty-two hundredths of natural brightness" as a decision "you must not reopen", while D-01 allows changing the ladder. Research below finds the ladder edges are supported by Falchi 2016, so no conflict arises unless the owner changes edges. If edges change, the owner must update `website/AGENTS.md` (agents must not).

## Standard Stack

No new runtime dependencies are required for the app. The pipeline uses only packages already installed in `scripts/.venv`. One optional npm package is listed for the Worker.

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| rasterio (bundled GDAL wheels) | 1.5.0 (installed in `scripts/.venv`) [VERIFIED: `scripts/.venv/bin/pip list`] | Read the VNL GeoTIFF (`/vsigzip/`), windows, transforms | Already used by `generate_zones_vnl.py` / `apply_skyglow.py`; Homebrew `gdalinfo` is broken on this machine, rasterio's wheel GDAL works |
| numpy | 2.4.0 [VERIFIED: pip list] | Vectorised kernels, structured-dtype read/write of `ASTR` records, sorting 37.5M u64 keys | Replaces the SQLite accumulator (the 10–20 h bottleneck) |
| scipy | 1.17.0 [VERIFIED: pip list] | `scipy.signal.oaconvolve`/`fftconvolve` for map convolution; `scipy.optimize.least_squares` for kernel fitting | Already used for FFT convolution |
| h3 (h3-py) | 4.4.1 [VERIFIED: pip list; measured 200k `latlng_to_cell` calls in 0.12 s this session] | Cell ids, `cell_to_latlng` for centre evaluation, `grid_disk` for dilation | Same library that built the current file (res 8) |
| hashlib / zlib (stdlib) | Python 3.14.6 | SHA-256 of artifacts; CRC32 per block | Never hand-roll hashes |
| boto3 | 1.43.29 [VERIFIED: pip list] | R2 S3 upload (multipart) in `upload_to_r2.py` | Existing upload path |
| Worker runtime (plain JS module) | wrangler 4.65.0, compatibility_date 2024-12-01 [VERIFIED: `cloudflare/node_modules/.bin/wrangler --version`; `cloudflare/wrangler.toml`] | R2 binding `get(key, {range, onlyIf})`, bundled `.bin` index import | Existing Worker |
| vitest | ^4.0.18 [VERIFIED: `cloudflare/package.json`; 18 tests pass this session] | Worker unit tests with mocked R2 | Existing |
| flutter_test, hive_ce, sqflite_common_ffi, http | per `pubspec.yaml` | Repository/service tests, Hive cache, SQLite fixture for saved-metadata invariance | Existing |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| h3-js | 4.5.0 [VERIFIED: npm registry; legitimacy OK, uber/h3-js, ~2.6M weekly downloads, no postinstall] | Worker-side `isValidCell`, `getResolution`, `cellToLatLng` for the coverage decision | Only if the Worker decides coverage from the cell centre. Measure CPU under the free plan's 10 ms limit in `wrangler dev`. Fallback: precomputed coverage table keyed by the res-3 parent (bit manipulation, no library) |
| Python `unittest` | stdlib | `scripts/test_*.py` pattern (`test_astr_zone.py` uses it) | New pipeline tests |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Station-wise radial profiles for fitting | Re-running full-map FFT per parameter trial | FFT per trial is minutes to hours; radial profiles make each trial a dot product (Pattern 2) |
| Pointer bundled in Worker deployment | R2 `active.json` read per request | Adds one Class B read and 70–430 ms per lookup (D-13b numbers); only acceptable if cached per isolate |
| CRC32 per block in bundled index | Trusting R2 bytes | CRC detects a corrupt/mismatched object per lookup at ~zero cost; SHA-256 of 750 MB per request is impossible |
| `@cloudflare/vitest-pool-workers` | Plain vitest with injected index | Existing tests use plain vitest; keep it and inject the index through a factory (Pattern 5) |

**Installation:** none for Python or Flutter (already installed). Optional Worker dependency, if the planner adopts h3-js:
```bash
cd cloudflare && npm install h3-js@4.5.0
```

## Package Legitimacy Audit

| Package | Registry | Age | Downloads | Source Repo | Verdict | Disposition |
|---------|----------|-----|-----------|-------------|---------|-------------|
| h3-js | npm | latest publish 2026-07-01 | ~2.6M/wk | github.com/uber/h3-js | [OK] | Approved (optional) |
| rasterio | PyPI | — | unknown to checker | none reported | [SUS] (checker: unknown-downloads, no-repository) | Already installed and used by the committed pipeline; no new install. If a fresh environment must be built, planner adds `checkpoint:human-verify` before `pip install` |
| scipy | PyPI | — | unknown to checker | none reported | [SUS] (same reasons) | Same as above |
| h3 | PyPI | — | unknown to checker | github.com/uber/h3-py | [SUS] (too-new = recent release) | Same as above |
| numpy | PyPI | — | unknown to checker | none reported | [SUS] (too-new, unknown-downloads) | Same as above |
| boto3 | PyPI | — | unknown to checker | github.com/boto/boto3 | [SUS] (too-new) | Same as above |
| tqdm | PyPI | — | unknown to checker | none reported | [SUS] | Same as above |

**Packages removed due to [SLOP] verdict:** none
**Packages flagged as suspicious [SUS]:** the six PyPI packages above. The SUS verdicts come from the checker's missing PyPI download and repository signals, not from evidence against the packages. All six are already installed in `scripts/.venv` and imported by committed scripts. Phase 14 needs no PyPI install. A `checkpoint:human-verify` applies only if a plan recreates the environment.

## Architecture Patterns

### System Architecture Diagram

```
                       OFFLINE (owner machine, no production cost)
 ┌──────────────────────────────────────────────────────────────────────────────┐
 │ VNL 2024 masked raster (hash-pinned)        Ground readings (GaN SQM, GaN-MN,  │
 │           │                                 other licensed nets; 2023–2025)   │
 │           ▼                                          │ filter: sun<-18°, moon  │
 │  per-station radial radiance profiles ◄──────────────┤ down, clear, time-match │
 │           │                                          ▼                          │
 │           │                         natural-sky treatment (cited model or σ)   │
 │           │                                          │                          │
 │           ▼                                          ▼                          │
 │  LEGACY baseline metrics ──► PRE-REGISTRATION FILE COMMITTED (hash recorded)    │
 │                                          │                                      │
 │                                          ▼                                      │
 │                  candidate fit (LORO-CV) ─► adoption decision (D-03 / D-04)     │
 │                                          │ chain = calibrated | legacy+ladder   │
 │                                          ▼                                      │
 │  RELEASE BUILDER: brightness field → evaluate at every candidate H3 centre     │
 │   → zone(r) → ASTR v2 binary + manifest + block index (.bin) + CRC32 table     │
 │   → 25-city recheck + validation report (accuracy) + vectors (parity)          │
 └──────────────────────────────┬───────────────────────────────────────────────┘
                                │ upload releases/<id>/zones.bin, verify size+SHA-256 (1 GET)
                                ▼
 ┌──────────────────── CLOUDFLARE (free plan) ──────────────────────────────────┐
 │ R2: releases/<prev>/…, releases/<active>/…  (immutable)                      │
 │ Worker deployment: ACTIVE_RELEASE pointer + bundled {index, crc, etag, n}     │
 │   for active AND previous release                                             │
 │                                                                               │
 │ GET /zone/{h3}[?schema=2&release=id]                                          │
 │   validate h3 (res 8) ──invalid──► 400                                        │
 │   choose release (pinned or active) ──unknown──► 409 release_unavailable      │
 │   coverage(cell centre) ──outside──► coverage:"outside" (never Zone 1)        │
 │   binary-search bundled index → 1 ranged R2 get(onlyIf etagMatches)           │
 │     ├─ etag/length/CRC mismatch ─► 503 release_corrupt (never Zone 1)         │
 │     ├─ R2 error ─► 500 (never Zone 1)                                         │
 │     ├─ found ─► zone, r, radiance, sqm + identity                             │
 │     └─ absent inside coverage ─► implicit Zone 1 + identity                   │
 │   legacy shape (no schema param) ─► {bortle, ratio, sqm, h3[, implicit]}      │
 │ GET /download ─► streams releases/<active>/zones.bin (same id + hash)         │
 └──────────────────────────────┬───────────────────────────────────────────────┘
                                ▼
 ┌──────────────────── APP (Flutter) ───────────────────────────────────────────┐
 │ RemoteZoneService v2: parse + reject unknown schema/model/mismatched h3       │
 │ CachedZoneRepository: key zone_<release>_<hex>; active release in prefs;       │
 │   legacy zone_explicit_v1_<hex> = release "legacy-unversioned" (lowest trust);│
 │   adopt new release only after a valid answer; prune old entries afterwards;  │
 │   storage failure → keep last compatible release                              │
 │ LightPollutionRepository → VisibilityState / sky verdict (consumes r for      │
 │   calibrated releases; legacy conversion only for legacy releases)            │
 │ Saved places (SQLite user_locations.db, Hive 'locations', GetStorage): never  │
 │   touched by zone activation, prune or rollback                               │
 └──────────────────────────────────────────────────────────────────────────────┘
```

### Recommended Project Structure
```
scripts/
├── zone_ground/               # acquire_*.py, filter + freeze, licence register reader
├── calibrate_zones.py         # radial profiles, natural-sky subtraction, LORO-CV, metrics (spec §7 deliverable)
├── build_zone_release.py      # brightness field → ASTR v2 + manifest + index.bin + crc.bin (replaces accumulator flow)
├── zone_release_format.py     # one reader/writer for ASTR v1/v2 (used by tests, 25-city check, D1 comparison)
├── validate_zones_db.py       # 25-city recheck, rewritten against measured expectations (D-07)
├── test_calibrate_zones.py, test_zone_release.py   # unittest
docs/data/zones/
├── preregistration.json       # D-03b thresholds, margin, strata, regions (committed before candidate)
├── ground-snapshot.json       # source URLs, licences, file hashes, filter counts
├── releases/<release-id>.json # published manifests (small; the binary stays out of git)
cloudflare/
├── worker.js                  # createWorker(releases) factory + default export
├── releases/<id>/index.bin, crc.bin, release.json   # bundled per release (≈293 KB + 147 KB each)
├── worker.test.js             # legacy + v2 + integrity + coverage
lib/features/data_layer/       # ZoneData (radiance, r), ZoneRelease identity, release-keyed repository
website/content/data/          # validation report JSON (with provenance), new 25-city JSON
```

### Pattern 1: Pre-registered evaluation pipeline (D-03, D-03a, D-03b)
**What:** a fixed order in which each stage writes a hashed artifact the next stage reads.
1. `freeze`: download ground data, apply D-02 filters, write `ground-snapshot.json` (URLs, licence per source, SHA-256 per raw file, row counts per filter step).
2. `natural`: apply the D-17 treatment and the D-05 haze rule and record which model was used.
3. `feasibility` (D-03a): station counts per region × band (1–3, 4–6, 7–9). Bands are assigned from the **legacy** model r, because the candidate's r is not yet known. Mark each band "validatable" or "not validated" before fitting.
4. `baseline`: legacy chain metrics on the frozen stations (bias, MAE, RMSE, confusion, ±1 share, n).
5. `preregister`: write `preregistration.json` (targets no tighter than the measured post-treatment scatter, the margin, strata, the region list and how stations map to regions, the CV scheme, the robust-loss choice, and the kernel parameters to be fitted). Commit it and record the commit hash.
6. `candidate`: `calibrate_zones.py` refuses to run unless the preregistration file is committed, unmodified and older than HEAD (`git log -1 --format=%H -- docs/data/zones/preregistration.json` + `git diff --quiet`). It writes the report with the prereg hash.
**When to use:** always. A change after step 6 starts a new preregistration file version (D-03b).
**Region split:** use **leave-one-region-out cross-validation** over a committed macro-region list (for example Europe, North America, Latin America, East Asia, South/Southeast Asia, Oceania, Africa/Middle East). Do not use a single held-out set. Out-of-fold predictions pooled over all folds give the held-out metrics. With thin station counts, one fixed held-out set gives an unstable verdict. [ASSUMED: region list is a recommendation; the owner/planner fixes it in the preregistration]

### Pattern 2: Station radial profiles make kernel fitting cheap
**What:** for each station, precompute the radiance summed in fine distance annuli out to ≥ 300 km (true geodesic distance, native 15″ pixels near the station, coarser further out). Any isotropic kernel K(d; θ) then gives the model brightness as `B = k · Σ_annuli K(d_j; θ) · S_j`. Fitting θ = (k, F, L, d₀, β, radius) with `scipy.optimize.least_squares` on residuals in magnitudes takes seconds per trial.
**Why:** it tests every D-06 item cheaply. The radius (80 versus 195 km) is a truncation, self-scatter is the inner annulus, and latitude distortion disappears because distances are true distances. A full-map run happens once, after adoption.
**Physical form (Falchi/Cinzano family):** zenith artificial brightness is the radiance field convolved with a propagation function. It **includes** the near field and does not add a separate "direct radiance" term. Falchi integrated to 195 km under a US62 standard atmosphere with clarity K = 1. [CITED: pmc.ncbi.nlm.nih.gov/articles/PMC4928945]
```python
# Source: pattern derived from Falchi 2016 method + existing kernel in scripts/apply_skyglow.py
def model_brightness_ucd(profile_sums, annulus_km, k, F, L, d0, beta, rmax):
    d = annulus_km
    K = np.where(d <= rmax, F * np.exp(-d / L) / (1.0 + (d / d0) ** beta), 0.0)
    return k * np.dot(K, profile_sums)          # µcd/m², artificial, zenith

def residual_mag(sqm_meas_artificial_r, r_model):
    # compare in magnitudes of total brightness against the 22.0 convention
    return (22.0 - 2.5*np.log10(1 + r_model)) - (22.0 - 2.5*np.log10(1 + sqm_meas_artificial_r))
```

### Pattern 3: Release identity and manifest (Claude's discretion, within D-10)
Recommended release id: `zr-<YYYYMMDD>-<chain>-<n>`, for example `zr-20261215-cal-1` or `zr-20261215-legacy-1`. The legacy entries keep `legacy-unversioned` (verbatim from code, below). Manifest (published to R2 `releases/<id>/manifest.json` and committed under `docs/data/zones/releases/`):
```json
{
  "releaseId": "zr-20261215-cal-1",
  "schemaVersion": 2,
  "modelVersion": "astr-zone-calibrated-1",
  "zoneScale": { "spec": "docs/astr_zone_scale.md", "version": "3.0", "edges": [0.32,0.64,1.28,2.56,5.12,10.24,20.48,40.96] },
  "format": { "magic": "ASTR", "version": 2, "headerBytes": 16, "recordBytes": 20,
              "record": ["u64 h3 LE", "u8 zone", "f32 radiance", "f32 r", "3 pad"] },
  "h3Resolution": 8,
  "recordCount": 0, "byteSize": 0, "sha256": "…", "r2Key": "releases/zr-20261215-cal-1/zones.bin", "r2Etag": "…",
  "blockRecords": 1024, "indexSha256": "…", "crcSha256": "…",
  "coverage": { "rule": "H3 cell centre latitude", "latMin": -65.0, "latMax": 75.0,
                "absentInside": "implicit-zone-1", "outside": "missing-coverage" },
  "referenceAtmosphere": { "name": "…", "aod550": 0.0, "kV": 0.0, "matchesSkyModel": true },
  "sources": { "vnl": { "file": "VNL_npp_2024_global_vcmslcfg_v2_c202502261200.average_masked.dat.tif",
                        "gzSha256": "3ca90702b5fef27c7ece4e64c72537a08cebb251e31402157fa65d51bdf84971" } },
  "calibration": { "preregistrationCommit": "…", "groundSnapshotSha256": "…", "adopted": true },
  "supersedes": "legacy-unversioned", "createdAt": "…"
}
```
Recommendation: store **`r`** in the record and drop the stored SQM. SQM derives exactly from r (`22.0 − 2.5 log10(1+r)`), and r is the quantity the zone is defined on. Bump the header version byte to 2 so a v1 reader cannot misread the fields. The record size stays 20 bytes, so the block index arithmetic is unchanged. [ASSUMED: design recommendation]

### Pattern 4: Pointer in the Worker deployment, two releases bundled
**What:** `wrangler.toml` `[vars] ACTIVE_RELEASE = "<id>"`, with the bundle importing `releases/<active>/index.bin` and `releases/<previous>/index.bin`. Each `.bin` imports as an `ArrayBuffer` by default [CITED: developers.cloudflare.com/workers/wrangler/bundling]. An activation is one `wrangler deploy` that changes the var and the bundled set. A rollback is a deploy with the previous id, which needs no rebuild because both indexes are already bundled. `wrangler rollback <version-id>` is the emergency path only.
**Why not rely on `wrangler rollback`:** rollback works only to the 100 most recent versions, and versions older than 30 days may be deleted [CITED: developers.cloudflare.com/workers/configuration/versions-and-deployments/rollbacks]. A release can stay active for months.
**Why not an R2 pointer object per request:** it adds one Class B read and R2 latency to every lookup. If an R2 pointer is wanted anyway (D-14 wording), read it once per isolate into global memory and treat it as advisory. The bundled set is the source of truth for which releases can be served.
**Size check:** 37,528,537 records ÷ 1,024 = 36,649 blocks → 293,192 bytes of u64 first-keys [VERIFIED: computed on local `data/zones/zones.db` this session], plus 146,596 bytes CRC32. Two releases come to about 0.9 MB, far below the 64 MiB uncompressed Worker limit [CITED: developers.cloudflare.com/workers/platform/limits]. Global scope must execute within 1 s, so do not decode a base64 or JSON index at startup.

### Pattern 5: Lookup with integrity pinning
```javascript
// Source: R2 binding options per developers.cloudflare.com/r2/api/workers/workers-api-reference
export function createWorker(releases) {          // tests inject; default export passes bundled releases
  return { async fetch(request, env) { /* route → lookup(rel, h3, env) */ } };
}

async function lookup(rel, h3, env) {             // rel = { id, key, etag, count, keys: BigUint64Array, crc: Uint32Array }
  const b = upperBound(rel.keys, h3) - 1;         // block whose first key <= h3
  if (b < 0) return { absent: true };
  const first = b * 1024, n = Math.min(1024, rel.count - first);
  const obj = await env.ZONE_BUCKET.get(rel.key, {
    range: { offset: 16 + first * 20, length: n * 20 },
    onlyIf: { etagMatches: rel.etag },            // never read another object under the same key
  });
  if (!obj || !('body' in obj) || obj.size !== rel.byteSize) throw new ReleaseMismatch();
  const buf = new Uint8Array(await obj.arrayBuffer());
  if (buf.length !== n * 20 || crc32(buf) !== rel.crc[b]) throw new ReleaseCorrupt();
  return searchBlock(new DataView(buf.buffer), n, h3);   // getBigUint64(i*20, true) binary search
}
```
`ReleaseMismatch` and `ReleaseCorrupt` map to 503 with a `reason`, and R2 exceptions map to 500. None of them answers Zone 1, which preserves the existing contract that "a storage error stays a 500 and is never Zone 1".

### Pattern 6: Release-keyed app cache with field-index-stable Hive migration
- Keep `@HiveType(typeId: 5)` and the existing field indices. Rename the Dart field `ratio` to `radiance` but keep `@HiveField(2)`. Hive binds by index, so stored values keep their meaning (they are already radiance). Add nullable `@HiveField(5) String? release`, `@HiveField(6) int? schemaVersion`, `@HiveField(7) String? modelVersion`, `@HiveField(8) double? r`, `@HiveField(9) bool? implicit`. [ASSUMED: Hive CE reads absent new fields as null for old entries; verify with a fixture test that writes with the old adapter and reads with the new one]
- New key: `zone_<release>_<hex>`. An old key `zone_explicit_v1_<hex>` is read as release `legacy-unversioned` (lowest trust). It is never rewritten in place: it is copied forward only by a fresh fetch.
- Active release id is persisted in the `prefs` box. It changes only after a well-formed v2 answer with a compatible `schemaVersion` and an accepted `modelVersion`. The prune of other releases' keys runs after that, is bounded and generation-checked, and touches only the `zoneCache` box.
- Storage failure on put, an interrupted prune or a corrupt entry falls back to the previous release's entry, labelled with that release's provenance, never relabelled fresh.

### Pattern 7: Rollback rehearsal that proves D-15 (a)–(d)
1. **Local (zero cost):** `wrangler dev` with the local R2 simulation plus vitest. Cover the pointer flip and flip-back, an etag mismatch (corrupt or replaced object), a CRC mismatch, and an R2 throw.
2. **App (zero cost):** Flutter tests. Snapshot SQLite `user_locations.db` rows, the Hive `locations` box and the GetStorage keys. Then run activation, interrupted activation (throw mid-prune), storage-full (fake box whose `put` throws) and rollback, and assert the snapshots are equal and only the `zoneCache` box changed.
3. **Production (bounded, owner-approved):** upload, then one full GET to hash-verify (1 Class B), then a D1-vs-R2 sample of about 200 cells stratified by zone plus 20 absent cells and 5 outside-coverage cells (about 200 D1 row reads and 225 Class B), then flip, then 50 verified lookups, then flip back, then 50 verified lookups. The total is under 1,000 Worker requests and Class B reads. No `/health` or `/stats` calls.

### Anti-Patterns to Avoid
- **Reusing `zones_accumulator.db`:** it holds MAX-merged direct+scatter radiance. Parameters can only be lowered after a reset, and it cannot represent the calibrated field. Build from the raster.
- **Pixel-centre assignment to H3 cells:** it creates holes that become false implicit Zone 1 (Pitfall 2). Evaluate the smooth brightness field at cell centres.
- **Converting a measured SQM to r against 22.0 without natural subtraction:** pristine sites then read Zone 2 (Pitfall 4).
- **Choosing held-out regions after seeing legacy residuals by region:** it biases the adoption test. Fix the regions from station counts only.
- **One schema shape for both app generations:** never add v2 fields by changing the meaning of legacy `ratio`/`bortle` (D-11).
- **Fitting to Falchi atlas values or the Lorenz atlas:** forbidden (D-02). They are comparison only, and the licence is CC BY-NC.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| H3 indexing, neighbours, cell centres | Custom hex math | h3-py 4.4.1 (pipeline), h3_flutter (app), h3-js 4.5.0 (Worker, optional) | Same library family that built the stored cells |
| Hashing / integrity | Custom checksums | `hashlib.sha256`, `zlib.crc32` (Python); a table CRC32 in the Worker is fine (20 lines, test-vectored against `zlib.crc32`) | Interop and test vectors |
| Optimisation | Grid search by hand | `scipy.optimize.least_squares` (robust `loss='soft_l1'` if preregistered) | Bounds, Jacobians, convergence reporting |
| Convolution | Direct loops | `scipy.signal.oaconvolve`/`fftconvolve` per latitude band | Existing pattern |
| Natural night-sky model | An Astr natural-sky model | Published model (GAMBONS / Duriscoe 2013) or stated uncertainty (D-17) | D-17 forbids building one in Phase 14 |
| Raster IO | Manual GeoTIFF parsing | rasterio windows | Pixel/coordinate transforms |
| Activation atomicity on the server | Multi-step R2 renames | Immutable release keys + pointer in Worker deploy | R2 has no atomic rename; deploy is atomic |

**Key insight:** the scientific risk is all in the calibration data and the natural sky. The engineering risk is all in identity and failure semantics. Neither needs new libraries. Both need ordering discipline and fixtures.

## Runtime State Inventory

| Category | Items Found | Action Required |
|----------|-------------|------------------|
| Stored data | (1) D1 `astr-zones-db` (`zones` table, 37.5M rows, plus `meta` table) [VERIFIED: `cloudflare/wrangler.toml` binding `DB`/`astr-zones-db`; `worker.js:164`]. (2) R2 object `zones.db` in bucket `astr-zones` (legacy release, served by `/download`) [VERIFIED: `worker.js:186` `env.ZONE_BUCKET.get('zones.db')`]. (3) On devices: Hive box `zoneCache`, keys `zone_explicit_v1_<hex>` [VERIFIED: `cached_zone_repository.dart:79,122`]. (4) SQLite `user_locations.db` table `locations` with `h3Index` (res 8) [VERIFIED: `location_database_service.dart:11,27`]. (5) Hive `locations` box `SavedLocation` with unused `bortleClass` (no writer found) | (1) Keep until the D-14a sample passes, then retire via a separate owner-gated step. Do not delete before the rehearsal window ends. (2) Keep as `legacy-unversioned` object until retired. New releases go under `releases/<id>/`. (3) Code migration (Pattern 6), with no bulk data migration on device. (4)(5) No change. Keep H3 resolution 8 so stored `h3Index` values stay valid |
| Live service config | Deployed Worker differs from the repo. Runtime contracts state that the deployed Worker "still answers HTTP 404" for an absent cell, while repo `worker.js` answers 200 `implicit: true` [VERIFIED: `docs/runtime-contracts.md` "Zone failure semantics"; `worker.js:125-133`]. Worker versions/deployments history lives in the Cloudflare dashboard | The first Phase 14 deploy also ships the pending 200-implicit change. Record the pre-deploy version id for rollback. The app already accepts both answers |
| OS-registered state | WorkManager background sync calls zone fetches (`weather_background_sync_service.dart:169-176`) | None (it picks up new repository code on app update). Verify the background path uses the release-keyed repository |
| Secrets/env vars | `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET` for `upload_to_r2.py` [VERIFIED: `scripts/upload_to_r2.py:10-14`]; wrangler auth (not probed) | No renames. Never commit them. The upload script must gain `--release-id` and a key prefix |
| Build artifacts | `data/zones/zones_part1..148.sql` + `zones_meta.sql` (≈1.5 GB, D1 import chunks); `zones_accumulator.db` (1.31 GB); `data/zones/zones.db` (750,570,756 B, SHA-256 `09cb4d99…`); `website/content/source/*` mirrors of `worker.js`, `apply_skyglow.py`, `generate_zones_vnl.py`, zone Dart files [VERIFIED: `ls -la`, `shasum`, `content/source/manifest.json`] | SQL chunks become dead after D1 retirement. Deleting them frees disk, and only 21 GiB is free. Accumulator: do not reuse. Mirrors: `node scripts/sync-source.mjs` after every manifest file change |

## Common Pitfalls

### Pitfall 1: Missing coverage served as Zone 1
**What goes wrong:** places north of 75°N or south of 65°S (Svalbard, much of Greenland and arctic Canada/Russia, Antarctica) get "implicit Zone 1".
**Why:** the VNL raster's bounds are top 75.002, bottom −65.002 [VERIFIED: rasterio on the local raster this session]. Absence there means "never observed". McMurdo (−77.84°) had no stored cell in it or any neighbour [VERIFIED: local probe].
**How to avoid:** the manifest declares coverage. The Worker answers `coverage: "outside"` and the app shows unavailable (`--:--` plus a pill). The 25-city McMurdo row becomes "no data".
**Warning signs:** any polar test location reading Zone 1 with `implicit: true`.

### Pitfall 2: H3 sampling holes inside lit regions
**What goes wrong:** an absent cell fully surrounded by stored cells is served as implicit Zone 1 in the middle of a town.
**Evidence:** checking ring-1 neighbours of 100,000 random stored cells found 34,694 absent neighbours, of which 249 were fully surrounded holes (6 with all neighbours in Zone ≥ 4) [VERIFIED: local script this session]. Extrapolated (≈1.6% discovery probability per hole), that is on the order of 15,000 holes, a few hundred inside Zone 4+ areas [ASSUMED: extrapolation].
**Why:** each H3 cell receives the MAX over the VIIRS pixel centres falling inside it. Small res-8 hexes can receive none.
**How to avoid:** evaluate the brightness field at `cell_to_latlng` centres for the candidate set: every cell that receives a pixel, plus its `grid_disk(…,1)`, repeated until the boundary is below the Zone 2 edge. Add a release check: "no absent cell with ≥ 5 stored neighbours whose minimum r ≥ 0.64".

### Pitfall 3: Temporal mismatch between ground data and the composite
**What goes wrong:** readings from 2014–2020 are compared with VNL 2024. Sky brightness grew about 9.6% per year worldwide (Kyba et al. 2023, Science) [CITED: gfz.de press release; eurekalert], which is about 0.1 mag a year, as large as the bias target.
**How to avoid:** restrict calibration readings to a window around 2024 (recommend 2023-01 to 2025-06). Record the window in the preregistration. This also matches Open-Meteo CAMS Global history, which starts in August 2022 [CITED: open-meteo.com/en/docs/air-quality-api], if per-reading AOD is used.

### Pitfall 4: The 22.0 convention versus what an SQM reads at a natural site
**What goes wrong:** `ratio_from_sqm` subtracts against 22.0. Kyba et al. 2015 put artificial equal to natural at 20.85 magSQM, so the natural level is about 21.6 magSQM [CITED: research.monash.edu record of srep08409, via search summary]. Wide-field SQMs include starlight (Falchi). A pristine site reading 21.6 converts to r ≈ 0.45, which is Zone 2.
**How to avoid:** use `r_meas = (10^(−0.4·SQM) − 10^(−0.4·SQM_nat,model)) / 10^(−0.4·22.0)`, floored at 0. SQM_nat,model comes from the D-17 published model in the SQM band. Natural residual scatter goes into the uncertainty budget.

### Pitfall 5: The natural sky is the size of the Zone 1/2 gap
Airglow: Krisciunas et al. (2007, CTIO) report V brightening by 0.41 mag for +145 sfu of F10.7 [CITED: arxiv.org/abs/0705.1153 via search summary]. Alarcon et al. (2021) cite up to 0.5 mag in B and V over a solar cycle and a semiannual oscillation of about 0.1 mag. They also note that galactic light raises the natural sky brightness at galactic latitudes |b| < 40° [CITED: ar5iv 2105.01066]. GAMBONS reports seasonal zenith variation above 0.6 mag at 40°N in V [CITED: ar5iv 2101.01500]. The Zone 1→2 edge (r = 0.32) is only 0.30 mag of total brightness.
**Consequence:** the D-03a feasibility gate will likely mark band 1–3 "not validated" unless the per-reading natural model is good. Plan for that outcome and phrase the website accordingly. Do not tighten targets below what the scatter can resolve (D-03).

### Pitfall 6: Verdict ignores the calibrated release
`SkyVerdictCalculator.compute` converts with `final double rArt = AstrZoneScale.legacyRatioFromRadiance(radiance);` [VERIFIED: `lib/features/dashboard/domain/logic/sky_verdict.dart:110`]. It is fed by `radiance: zone.lightPollution.brightnessRatio,` [VERIFIED: `sky_verdict_provider.dart:200`], which is filled from `brightnessRatio: zoneData.ratio,` [VERIFIED: `light_pollution_repository.dart:49`]. The entity documents `brightnessRatio` as "Artificial / Natural brightness" but it holds radiance. After a calibrated release, the verdict must take `r` from the release (and bump its key model string). Otherwise the zone card and the verdict disagree. They already disagree today for the 13.6% of cells where the legacy thresholds and the ladder differ (`docs/astr_zone_scale.md` §5).

### Pitfall 7: Mixing releases client-side
**What goes wrong:** place A cached from release X and place B fetched from release Y are combined in one view, or a stale X value is shown as fresh after Y activates.
**How to avoid:** cache key includes the release. Every request carries `release=<active>`, and the Worker answers that release or 409. The repository adopts Y only after a valid Y answer and never mutates an X entry into a Y entry.

### Pitfall 8: Worker rollback history is not a release archive
Only the 100 most recent versions are kept, and versions older than 30 days may be deleted [CITED: Cloudflare rollbacks doc]. Also, rollbacks are blocked if a binding's resource no longer exists. Keep D1 bound and existing until retirement is final, and keep the previous release bundled (Pattern 4).

### Pitfall 9: Circular expectations in the 25-city set
Phase 2 reached 22/25 after "8 locations recalibrated to VNL-measured values at exact coordinates" [VERIFIED: `.planning/milestones/v1.0-phases/02-zone-data-validation/02-04-SUMMARY.md` progress table]. Expected values were edited to match the data. Under D-07, expectations come only from measurement, and cities without a station are "atlas-only".

### Pitfall 10: Disk space
21 GiB free on the data volume [VERIFIED: `df -h`]. The raster decompresses through `/vsigzip` (no full temp copy), but per-strip numpy outputs, the sorted binary and SQL chunks add up. Delete the SQL chunks after D1 retirement. Write strip outputs as `.npy`. Never create a second accumulator.

### Pitfall 11: Cache-Control does not give edge caching on workers.dev
The Cache API works only for Workers on custom domains [CITED: developers.cloudflare.com/workers/runtime-apis/cache]. The app uses `https://astr-zones.astr-vansh-fyi.workers.dev` [VERIFIED: `remote_zone_service.dart:33`]. "Edge caching" (D-13b) therefore needs a custom domain first.

### Pitfall 12: Daily Worker quota exhaustion looks like an outage
Above 100,000 requests a day the Free plan returns Error 1027 (fail closed or fail open by route config) [CITED: Workers limits]. The app must map it (a non-JSON non-200 answer) to `unavailable`, never Zone 1. Current `RemoteZoneService` already does this for non-200/non-404. Keep it. A release flip triggers a re-fetch wave (all cached cells re-requested lazily), so flip when traffic is low and keep the previous release usable meanwhile.

## Science Findings (for the planner and the website copy)

### §1 Falchi 2016 legend and the ladder (D-01)
- Falchi et al. 2016 (Sci. Adv. 2:e1600377, CC BY-NC 4.0): the atlas shows "in twofold increasing steps, the artificial sky brightness as a ratio to the natural sky brightness (assumed to be 174 μcd/m²)". The natural brightness is "22.0 mag/arcsec², corresponding to 174 μcd/m²" [CITED: pmc.ncbi.nlm.nih.gov/articles/PMC4928945].
- Class edges (ratio): <0.01, 0.01–0.02, 0.02–0.04, 0.04–0.08, 0.08–0.16, 0.16–0.32, 0.32–0.64, 0.64–1.28, 1.28–2.56, 2.56–5.12, 5.12–10.2, 10.2–20.5, 20.5–41, >41 (>7130 μcd/m²) [CITED: same]. **The Astr edges 0.32 · 2^k (k = 0…7) are these edges, unrounded.** This is the citable basis that replaces the circular "reproduces production data" argument. Merging the six classes below 0.32 into Zone 1 is an **Astr choice** and must be labelled as one.
- Class meanings: the fetched summaries disagree about which Milky Way statement attaches to yellow (1.28–2.56) and which to orange (2.56–5.12). Blue (0.08–0.16) is "the approximate level where the sky can be considered polluted on an astronomical point of view". Red relates to the scotopic/mesopic transition (about 1 mcd/m²). White means "no dark adaption for human eyes" [CITED: same, via tool summary; MEDIUM]. **Task:** the executor opens the paper and transcribes Table 1 verbatim into `docs/astr_zone_scale.md` before any zone meaning is published.
- Bortle: Bortle's 2001 Sky & Telescope article defines classes by naked-eye descriptions and limiting magnitudes. SQM columns in modern tables are later third-party retrofits that disagree with each other, and Lorenz found the map-colour-to-Bortle mapping does not hold against NPS data [CITED: en.wikipedia.org/wiki/Bortle_scale and telescopeschool.com via search summary; LOW]. The primary article could not be fetched (403). Recommendation: publish no Bortle/SQM mapping as a definition, at most a labelled "rough correspondence" note (matches spec §1 "Zone names such as Bortle are not used").

### §2 Ground-truth sources and licences (D-02)
| Source | Access | Licence finding | Use |
|---|---|---|---|
| Globe at Night (handheld SQM + naked-eye reports) | Yearly CSV/JSON 2006–2025 on maps.php (2023: 21,973; 2024: 14,377; 2025: 13,421 observations) | "Creative Commons Attribution 4.0 International License" [CITED: globeatnight.org/maps.php] | Primary. Use the SQM subset for calibration and naked-eye reports only as an auxiliary comparison [ASSUMED: field names to be confirmed on download] |
| GaN-MN (SQM-LE fixed stations) | Monthly CSVs 2014–present, posted 6 months after collection, "provisional as there is only limited quality check"; columns include `nsb`, `device_code`, no coordinates [CITED: globeatnight.org/gan-mn] | **No licence statement on the GaN-MN page** [CITED: same]. Whether the maps.php CC BY 4.0 covers GaN-MN is not established | Preferred source, but blocked on (a) written licence confirmation (contact on page: globeatnight.network@gmail.com) and (b) station coordinates per `device_code` |
| STARS4ALL TESS-W network | Zenodo monthly datasets | CC BY 4.0 [CITED: zenodo records via search summary; MEDIUM] | Candidate. TESS-W passband (≈400–740 nm) differs from SQM [CITED: ar5iv 2105.01066], so a band offset is needed; treat as a separate stratum or exclude |
| Falchi 2016 atlas, Lorenz atlas | — | CC BY-NC 4.0 (Falchi) | Comparison only (D-02) |
| NPS Night Skies, Hong Kong NSN, others | not checked | unknown | Licence check required one by one. Do not use until checked |

Falchi's own calibration used 20,865 filtered SQM observations, 4,114 of them from Globe at Night, and reached σ = 0.15 magSQM/arcsec² [CITED: PMC4928945]. This is a useful sanity anchor for how much GaN data survives filtering.

### §3 Reference atmosphere (D-05, D-18)
- Falchi's reference: "Standard clear US62 atmosphere, an aerosol clarity K = 1 corresponding to a vertical extinction at sea level of Δm = 0.33 mag in the V-band, a horizontal visibility of Δx = 26 km, and an optical depth of τ = 0.31" [CITED: PMC4928945].
- Astr Phase 13 baseline: `AOD_REFERENCE = 0.05`, `RAYLEIGH_K_SEA_LEVEL = 0.1057`, `OZONE_K = 0.016`, `TAU_TO_K = 1.0857` [VERIFIED: `scripts/astr_sky.py:36-42`]. So k_V at the reference = 0.1057 + 0.016 + 1.0857 × 0.05 ≈ **0.176 mag/airmass**, against Falchi's **0.33 mag**, about AOD 0.19 after removing Rayleigh and ozone [ASSUMED: arithmetic on cited values].
- **Implication for D-18:** the two do not match today. The zone's effective atmosphere is whatever the calibration readings had after the D-05 haze rule, not Falchi's K = 1 (Falchi is comparison only). The planner must choose one of these:
  (a) filter calibration readings to AOD ≤ a cutoff near `AOD_REFERENCE` and name that as the reference atmosphere; this needs per-reading AOD, which Open-Meteo provides only from Aug 2022; or
  (b) record the median AOD of the retained readings as the reference atmosphere and change `AOD_REFERENCE` in Python, Dart and TypeScript to match.
  Either way the manifest records `referenceAtmosphere` and the equality check. This is an owner decision (see Open Questions).
- Haze practice inside calibration readings (D-05 open part): Falchi removed twilight, moonlit and problematic readings and fitted under a fixed standard atmosphere [CITED: PMC4928945]. Station time-series practice (Kyba 2015 and later) separates clear from cloudy nights by the stability of the readings [ASSUMED: method detail not fetched]. Recommend option (a) above as the D-05 treatment: clear-sky selection by station stability plus an AOD ceiling where AOD is available. Record it in the preregistration.

### §4 Natural-sky model for validation (D-17)
- **GAMBONS** (Masana, Carrasco, Bará, Ribas 2021, MNRAS 501:5443; enhanced version 2022, Int. J. Sustainable Lighting) models integrated starlight from Gaia/Hipparcos, diffuse galactic light, extragalactic light, zodiacal light and airglow (ESO SkyCalc reference at 100 sfu), with extinction and scattering. Output is in Johnson V, Gaia bands, photopic and scotopic, via a web tool at gambons.fqa.ub.edu [CITED: ar5iv 2101.01500; arxiv 2408.17371]. No SQM band is stated in the abstracts, so a V-to-SQM transformation would be needed [ASSUMED].
- Recommended Phase 14 treatment: use the **"stated uncertainty" route** with a cited constant natural SQM level, plus two cheap, cited corrections. The first scales airglow with F10.7 (Krisciunas 2007 slope). The second excludes readings whose zenith lies at galactic |b| < 20° (Alarcon notes the effect below 40°; the cut value is a proposal). Carry the remaining natural variance as σ_nat in the error budget. Phase 14.1 can then adopt GAMBONS for the live sky without circularity (D-17) [ASSUMED: recommendation].

### §5 Calibrated chain (ZREL-01 "physically justified")
- The legacy chain is `zone = thresholds(R)` and `SQM = 22.0 − 1.7 log10(1 + 2R)`, where R is the **max pixel radiance in the cell plus scatter** [VERIFIED: `scripts/apply_skyglow.py` accumulator `MAX(radiance, excluded.radiance)`; spec §5]. That is not a zenith brightness model.
- Calibrated chain (spec §5 "Target v3"): `L_art = k · (R ⊛ K)` evaluated at the observer, including the near field, with r = L_art/174 and zone = ladder(r). Fit k and the kernel shape on training regions. The D-06 tests map to parameters: radius 80 versus 195 (Falchi 195 km [CITED]), the inner-annulus weight (self-scatter), true-distance annuli (latitude distortion), and an optional elevation term (Falchi's altitude corrections are 0.21/0.15/0.11 mag at 1000/2000/3000 m [CITED: PMC4928945]). A DEM is not on disk, so elevation is optional and test-only.
- VIIRS blue blindness: the DNB spans 0.5–0.9 µm and "leaves out the blue and violet parts of the visible spectrum", so white LED lighting is under-counted [CITED: PMC4928945]. This is a documented limit, not something to fit per place (no regional term unless preregistered).

### §6 The three failures and the reference set (D-08, measured locally this session)
| Location | Test coord | Cell | Stored | Ring-1 (zone, R) | Raw VNL 7×7 (min/med/max nW) | Reading |
|---|---|---|---|---|---|---|
| Reykjavik | 64.1466, −21.9426 | 88075dd4bdfffff | Z9, 125.82 | Z8–Z9, 57.7–137.6 | 22.7 / 59.3 / 130.8 | Value comes from the raster itself (bright downtown pixels), not from H3 placement. Hypothesis: the legacy max-pixel mapping rates a small bright core like a megacity [ASSUMED] |
| Singapore | 1.3521, 103.8198 (island centroid) | 88652636d9fffff | Z7, 36.97 | Z7–Z8, 29.6–73.8 | 5.1 / 7.5 / 56.7 | **Coordinate placement.** Raffles Place (1.2840, 103.8510), about 8 km away, is cell 886520db3bfffff **Z9, 183.14**, with ring Z8–Z9 at 119.9–192.2 |
| Ushuaia | −54.8019, −68.3030 | 88df451755fffff | Z8, 105.75 | Z7–Z8, 36.6–116.8 | 2.6 / 40.5 / 115.2 | Bright pixel in a small town. Same hypothesis as Reykjavik |
| McMurdo | −77.8419, 166.6863 | 88ed49841bfffff | absent | all absent | outside raster | **Missing coverage**, not a dark measurement |
| Anchorage | 61.2181, −149.9003 | 880c733849fffff | Z8, 124.66 | Z8–Z9 | 6.6 / 45.6 / 107.4 | On the legacy Z9 threshold |
[VERIFIED: local `data/zones/zones.db` (SHA `09cb4d99…`) and raster probe run this session; coordinates from `scripts/validate_zones_db.py:57-71`]
The recheck must also define one documented coordinate per city (named landmark, source cited) and report the H3 cell, neighbours and raster window for each.

## Code Examples

### Reading the ASTR v1 record layout (verified against the writer)
```python
# Writer: scripts/apply_skyglow.py:253 f.write(b'ASTR\x01\x00\x00\x00'); then u64 count; each record
# '<Q' h3, 'B' zone, '<f' radiance, '<f' sqm, then b'\x00\x00\x00' (apply_skyglow.py:266-270)
import numpy as np
REC = np.dtype([('h3', '<u8'), ('zone', 'u1'), ('radiance', '<f4'), ('sqm', '<f4'), ('pad', 'V3')])  # itemsize 20
recs = np.memmap('data/zones/zones.db', dtype=REC, mode='r', offset=16)
assert len(recs) == 37_528_537 and np.all(recs['h3'][1:] > recs['h3'][:-1])   # verified this session
first_keys = np.asarray(recs['h3'][::1024])          # 36,649 entries → 293,192 bytes (index.bin)
```
Note: CONTEXT describes the record as `u64, u8, f32, f32`. The 20-byte stride includes **3 trailing zero bytes** [VERIFIED: `apply_skyglow.py:270` `f.write(b'\x00\x00\x00')`; hexdump of the local file].

### Existing identifiers the migration must keep or reference (verbatim)
```dart
// lib/features/data_layer/repositories/cached_zone_repository.dart:25-30
static const String providerId = 'astr-zones-worker';
static const String legacyRelease = 'legacy-unversioned';
static const int schemaVersion = 1;
// :79  _cache.get('zone_explicit_v1_${index.toRadixString(16)}')
// lib/hive/hive.dart:19  await Hive.openBox<ZoneCacheEntry>('zoneCache');
// lib/features/data_layer/models/zone_cache_entry.dart:11  @HiveType(typeId: 5)  fields 0..4: h3Index, astrZone, ratio, sqm, fetchedAt
```
```javascript
// cloudflare/worker.js:23,26
const CACHE_TTL = 3600;
const IMPLICIT_ZONE = { bortle: 1, ratio: 0, sqm: 22 };
```

### Pre-registration guard
```python
import subprocess, sys
P = 'docs/data/zones/preregistration.json'
def require_committed_prereg():
    if subprocess.run(['git', 'diff', '--quiet', 'HEAD', '--', P]).returncode != 0:
        sys.exit('preregistration has uncommitted changes (D-03b)')
    h = subprocess.check_output(['git', 'log', '-1', '--format=%H', '--', P], text=True).strip()
    if not h: sys.exit('preregistration not committed (D-03b)')
    return h   # recorded in the validation report
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Radiance thresholds + `22 − 1.7 log10(1+2R)` fit | Artificial brightness = radiance ⊛ propagation function, fitted to SQM (Falchi 2016) | 2016 | Zones become a physical brightness ratio |
| D1 row store | R2 immutable object + bundled index | D-13a, 2026-12-09 | No row writes; one Class B read per uncached lookup |
| Unversioned cache keys | Release-keyed cache + manifest | this phase | Rollback and mixed-release safety |
| Single-year SQM comparisons | Time-matched windows (sky brightening ≈ 9.6%/yr, Kyba 2023) | 2023 | Ground data must match the composite year |

**Deprecated/outdated:**
- `ZoneData.fromBytes` 12-byte layout in `zone_data.dart`: describes a format that no artifact uses (the file uses 20-byte records). Remove or correct it with the v2 work.
- `lib/core/data/city_bortle_overrides.dart` and `SavedLocation.bortleClass`: no readers/writers found in `lib/` [VERIFIED: grep this session]. Leave them alone (not in scope) but do not wire them in.
- `website/content/offline.mdx` drift: "Zone for a new place with no network: dark-sky default, zone 1 is assumed", key `zone_<H3 cell in hex>`, "valid for a year". These contradict the runtime contract and code [VERIFIED: offline.mdx lines 25, 29, 169-172]. Fix them in the D-16 docs pass.

## Assumptions Log

| # | Claim | Section | Risk if Wrong |
|---|-------|---------|---------------|
| A1 | A ranged R2 GET is billed as one Class B operation (docs are silent) | D-15a / Pattern 5 | Read budget could be under-estimated; measure first (step zero) |
| A2 | Hive CE reads absent new `@HiveField` indices as null for old entries | Pattern 6 | Migration crash on upgrade; cover with old-adapter→new-adapter fixture test |
| A3 | Hole count extrapolation (~15,000, a few hundred in Zone 4+) | Pitfall 2 | Magnitude only; the fix (centre evaluation) is the same |
| A4 | Reykjavik/Ushuaia high readings are explained by the max-pixel legacy mapping | §6 | If wrong, a data-quality tag with evidence is needed instead |
| A5 | Globe at Night CSV contains usable SQM-reading, cloud and time fields | §2 | Calibration data volume smaller than expected |
| A6 | Leave-one-region-out with a macro-region list is the right split | Pattern 1 | Owner may prefer fixed held-out regions; either must be preregistered |
| A7 | k_V comparison (0.176 vs 0.33) and the derived aerosol τ ≈ 0.19 | §3 | D-18 resolution choice |
| A8 | Stored `r` instead of `sqm` in ASTR v2 | Pattern 3 | Format choice; one-way once published (D-10) |
| A9 | Natural-sky "uncertainty route" with F10.7 airglow scaling and a |b| cut is adequate for Phase 14 | §4 | Bands 1–3 may stay "not validated" (acceptable under D-03a) |
| A10 | TESS-W data need a band offset to be combined with SQM | §2 | Mixed-instrument bias |
| A11 | Worker CPU for h3-js `cellToLatLng` fits the 10 ms Free limit | Standard Stack | Use the res-3 parent coverage table fallback |
| A12 | Error 1027 responses are non-JSON and map to `unavailable` in the app | Pitfall 12 | If JSON-like, still non-200, so they stay unavailable |

## Open Questions (RESOLVED)

Each question is bound to the plan or owner checkpoint that resolves it; the planner does not answer the owner's questions itself.

1. **GaN-MN licence and station coordinates.** (RESOLVED → 14-04 Task 1, checkpoint:decision: the owner picks gan-sqm, gan-sqm-tess or gan-mn; GaN-MN stays excluded unless the written licence reply and a station coordinate source are attached, enforced by the 14-04 LICENCE_REGISTER and its prohibition)
   - What we know: maps.php states CC BY 4.0. The GaN-MN page states no licence, and its CSVs have `device_code` but no coordinates.
   - What's unclear: whether CC BY 4.0 covers GaN-MN, and where authoritative station coordinates are published.
   - Recommendation: owner emails globeatnight.network@gmail.com. Until confirmed, GaN-MN is excluded and the feasibility gate runs on GaN handheld SQM data (plus TESS-W if a band offset is preregistered).
2. **Reference atmosphere resolution (D-18).** (RESOLVED → 14-06 Task 2, checkpoint:decision on the measured AOD cutoff table; the choice is recorded as the d18Decision block in docs/data/zones/natural-inputs.json before plans 09 and 13 run) Option (a), filter to AOD near 0.05, or option (b), set `AOD_REFERENCE` to the calibration median. This changes Phase 13 constants in three languages if (b). Owner decision before the preregistration commit.
3. **v2 request shape.** (RESOLVED → 14-01 Task 1, checkpoint:decision on the schema-2 wire contract, written to docs/data/zones/schema-2-contract.json; served by 14-07 and parsed by 14-08) Discussion rejected "versioned URL paths" as the identity mechanism. The new schema still needs a selector that leaves legacy `/zone/{h3}` untouched. Recommend `?schema=2&release=<id>` on the same path. Confirm with the owner.
4. **What `r`, `radiance` and `sqm` are for an implicit Zone 1 answer in schema 2.** (RESOLVED → 14-01 Task 1, the same schema-2 contract checkpoint; the implicit answer is implemented in 14-07 Task 1 and parsed, with rUpperBound, in 14-08) The project pattern says unknowns are null, never synthetic zero. The verdict needs a number. Recommend `r: null` plus `rUpperBound: 0.32` in the payload, and the verdict uses r = 0 by a documented convention (as today). Owner decision.
5. **Outside-coverage answer on the legacy route.** (RESOLVED → 14-01 Task 1, the same schema-2 contract checkpoint, legacyRoute block; served by 14-07 Task 1 and mapped by 14-08 Task 2 in getZoneData) Installed apps treat any non-`missing_coverage` 404 as unavailable. Returning `404 {reason: "outside_coverage"}` on the legacy route makes them truthful without changing the shape. Confirm this fits D-11.
6. **Ranged-GET billing (D-15a).** (RESOLVED → 14-02 Task 2, checkpoint:human-action: the owner runs the capped 50-read measurement and reads the R2 Class B count; the result, or not-measured with the owner's deferral, is recorded in the rangeBilling block of docs/data/zones/free-tier-budget.json) Measure before building: 50 ranged reads in a quiet window, then read R2 Class B counts in the dashboard or GraphQL analytics.
7. **Phase 14.1 reuse of frozen data.** (RESOLVED → 14-04 Task 2, with an explicit acceptance criterion: docs/data/zones/ground-readings.csv with a unique readingId and the per-filter values, its SHA-256 and column list in ground-snapshot.json, and a reuse block naming Phase 14.1 and the join key; the per-reading natural-model terms and AOD come from 14-06 Task 1 as docs/data/zones/ground-inputs.csv keyed by readingId, hashed in natural-inputs.json) Store the cleaned readings (with filter flags, natural-model terms and AOD) as a committed CSV plus a hash, so 14.1 (D-28/D-29) can reuse them.

## Environment Availability

| Dependency | Required By | Available | Version | Fallback |
|------------|------------|-----------|---------|----------|
| VNL 2024 masked raster | Release build, calibration | ✓ | `VNL NPP 2024 Global Masked Data.tif.gz`, gz SHA-256 `3ca90702…84971`, internal name `VNL_npp_2024_global_vcmslcfg_v2_c202502261200.average_masked.dat.tif`, 86401×33601, EPSG:4326, 75°N–65°S | — |
| Legacy `zones.db` | Baseline, D-14a comparison | ✓ | 750,570,756 B, SHA-256 `09cb4d9920c65fc70eebfa098223809e9b7dd451aecc01965d6aef54f7b83f08`, 37,528,537 sorted records (matches validation-25 provenance) | — |
| Python + pipeline libs | Pipeline | ✓ | `scripts/.venv`: Python 3.14.6, rasterio 1.5.0, numpy 2.4.0, scipy 1.17.0, h3 4.4.1, boto3 1.43.29, tqdm 4.67.2 (`scripts/venv` lacks rasterio/scipy; use `.venv`) | — |
| GDAL CLI | Raster inspection | ✗ (Homebrew `gdalinfo` fails: missing abseil dylib) | — | rasterio |
| Node / wrangler / vitest | Worker | ✓ | Node 25.8.2, wrangler 4.65.0, vitest (18 tests pass) | — |
| Flutter | App tests | ✓ | 3.35.1 (data_layer + zone-scale tests: 106 passed, 12 skipped) | — |
| Ground data (GaN etc.) | Calibration | ✗ (not downloaded) | — | Download step in plan (public CSVs) |
| DEM | Optional elevation test (D-06) | ✗ | — | Skip; report elevation as untested limit |
| Disk space | Build | ⚠ 21 GiB free | — | Delete D1 SQL chunks after retirement; strip `.npy` outputs |
| Cloudflare account auth | Upload, deploy, rehearsal | not probed (owner rule: no production calls during research) | — | Owner-gated tasks |
| H3 FFI on desktop | App H3 parity | ✗ (tests skip: "FFI requires native library - Android/iOS only") | — | Python-generated cell vectors; device check in Phase 20 |

**Missing dependencies with no fallback:** ground-truth data with confirmed licences (blocking for ZREL-01; GaN handheld SQM is the unblocked path).
**Missing dependencies with fallback:** GDAL CLI (rasterio), DEM (skip elevation), H3 FFI on desktop (vectors).

## Validation Architecture

### Test Framework
| Property | Value |
|----------|-------|
| Framework | flutter_test (Dart); vitest ^4.0.18 (Worker); Python `unittest` (pipeline); website `check-docs.mjs` + tsc/eslint/next builds |
| Config file | `cloudflare/package.json` (`"test": "vitest run"`); no pytest config (scripts run directly); `website/package.json` scripts |
| Quick run command | `cd cloudflare && npx vitest run` · `scripts/.venv/bin/python scripts/test_astr_zone.py` · `flutter test test/features/data_layer test/core/utils/astr_zone_scale_test.dart` |
| Full suite command | `flutter analyze && flutter test` · `cd cloudflare && npx vitest run` · `for t in scripts/test_*.py; do scripts/.venv/bin/python $t; done` · `cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check` (`npm run check -- --http prod` only when deploying) |

Baseline this session: vitest 18/18 pass, `test_astr_zone.py` 12 tests OK, Flutter data_layer + zone scale 106 pass / 12 skip.

### Phase Requirements → Test Map
| Req ID | Behavior | Test Type | Automated Command | File Exists? |
|--------|----------|-----------|-------------------|-------------|
| ZREL-01 | Candidate run refuses without committed, unmodified preregistration | unit | `scripts/.venv/bin/python scripts/test_calibrate_zones.py` | ❌ Wave 0 |
| ZREL-01 | Natural subtraction: SQM at the natural level gives r = 0; at 22.0 − 0.753 over natural gives r ≈ 1 | unit | same | ❌ Wave 0 |
| ZREL-01 | LORO-CV split is deterministic and no station appears in its own training fold | unit | same | ❌ Wave 0 |
| ZREL-01 | Ground snapshot hashes match the files (frozen inputs) | unit | same | ❌ Wave 0 |
| ZREL-02 | 25-city recheck reads the release through the shared reader and labels atlas-only and no-data rows | unit/integration (local file) | `scripts/.venv/bin/python scripts/validate_zones_db.py --release <path>` | ⚠ exists, rewrite |
| ZREL-02 | Parity: Python/Dart/TS agree on the updated zone vectors (formula consistency, reported separately) | unit | `python3 scripts/test_astr_zone.py` · `flutter test test/core/utils/astr_zone_scale_test.dart` · `cd website && npm run build` (sky-vectors) | ✅ (vectors to update) |
| ZREL-03 | ASTR v2 writer/reader round-trip; sorted; count in header; index first-keys; CRC table matches `zlib.crc32` | unit | `scripts/.venv/bin/python scripts/test_zone_release.py` | ❌ Wave 0 |
| ZREL-03 | No surrounded holes with neighbours r ≥ 0.64; no stored cell outside coverage | integration (local release) | same, `--release` | ❌ Wave 0 |
| ZREL-03 | Worker v2: identity fields on every answer; implicit only inside coverage; outside coverage never Zone 1; etag mismatch → 503; CRC mismatch → 503; R2 throw → 500; invalid h3 → 400; unknown release → 409; legacy shape byte-identical to today | unit | `cd cloudflare && npx vitest run` | ⚠ extend `worker.test.js` |
| ZREL-03 | App rejects unknown schema/model, mismatched h3 or release; v2 parse of `radiance`/`r`; legacy parse unchanged | unit | `flutter test test/features/data_layer/services/remote_zone_service_test.dart` | ⚠ extend |
| ZREL-03 | Verdict uses `r` for calibrated releases and the legacy conversion only for legacy releases | unit | `flutter test test/features/dashboard` (sky verdict tests) | ⚠ extend |
| ZREL-04 | Release-keyed cache: legacy entries read as `legacy-unversioned`; adoption only after a valid answer; prune bounded; storage-full keeps the previous release; interrupted prune recovers | unit | `flutter test test/features/data_layer/repositories/cached_zone_repository_test.dart` | ⚠ extend |
| ZREL-04 | Saved metadata invariance (SQLite `locations`, Hive `locations`, GetStorage) across activate, interrupt and rollback | integration (ffi sqlite + temp Hive) | `flutter test test/features/data_layer/zone_release_rehearsal_test.dart` | ❌ Wave 0 |
| ZREL-04 | Old-adapter-written `ZoneCacheEntry` reads with the new adapter | unit | same repository test file | ❌ Wave 0 |
| ZREL-04 | Production rehearsal (pointer flip and back, bounded sample) | manual, owner-gated | scripted runner with a request counter; output pasted into the summary | ❌ (script in plan) |

### Sampling Rate
- **Per task commit:** the quick command for the tier touched (vitest about 0.2 s; Python unittest under 1 s; targeted `flutter test` under 15 s).
- **Per wave merge:** full suite plus website sequence for any doc/page change.
- **Phase gate:** full suite green; validation report and 25-city JSON regenerated from the release; `npm run check` passes; rehearsal evidence recorded before `/gsd-verify-work`.

### Wave 0 Gaps
- [ ] `scripts/test_calibrate_zones.py`: preregistration guard, natural subtraction, CV split, metrics.
- [ ] `scripts/test_zone_release.py` + `scripts/zone_release_format.py`: shared reader/writer, index, CRC, coverage, holes.
- [ ] `cloudflare/worker.test.js`: range-honouring R2 mock (`get(key, {range, onlyIf})` returning `{body/arrayBuffer, size, etag}`) and a synthetic `ASTR` fixture builder.
- [ ] `test/features/data_layer/zone_release_rehearsal_test.dart`: saved-metadata snapshot harness (sqflite_common_ffi + temp Hive dir).
- [ ] Updated `test/fixtures/astr_zone_scale.vectors.json` if spec v3 changes any edge or adds calibrated-chain vectors (Python/Dart/TS).

## Security Domain

### Applicable ASVS Categories (Level 1)

| ASVS Category | Applies | Standard Control |
|---------------|---------|-----------------|
| V2 Authentication | no (public read-only API) | — |
| V3 Session Management | no | — |
| V4 Access Control | partial: write access to R2/Worker is owner-only | R2 API token scoped to the bucket, wrangler auth; never committed |
| V5 Input Validation | yes | Worker: `^[0-9a-f]{15}$` plus res-8 and valid-cell check, release id allow-list (bundled set), schema param enum. App: typed parse, reject on any missing identity field |
| V6 Cryptography | yes (integrity) | SHA-256 via `hashlib` for artifacts; R2 `onlyIf.etagMatches`; CRC32 only for corruption detection (not a security control) |
| V7 Error Handling and Logging | yes | Generic error bodies with a `reason` code; no stack traces; `console.error` only server-side |
| V10 Malicious Code | yes | No new runtime deps except optional h3-js (OK verdict); no postinstall |
| V14 Configuration | yes | Secrets via env/wrangler only; `wrangler.toml` holds only binding names and ids |

### Known Threat Patterns for Workers + R2 + mobile cache

| Pattern | STRIDE | Standard Mitigation |
|---------|--------|---------------------|
| Replaced or corrupted R2 object under a release key | Tampering | Immutable keys, `onlyIf.etagMatches`, per-block CRC32, manifest SHA-256 verified after upload |
| Mixed-release answers / cache poisoning across releases | Tampering | Release in key and request; app rejects mismatched identity |
| Quota exhaustion (100k req/day) by abuse | Denial of service | App treats Error 1027 as unavailable; long client cache; optional custom domain + rate limiting later |
| Forged "Zone 1" from a captive portal or proxy | Spoofing | Existing rule: only a well-formed answer for the requested cell counts; HTTPS |
| Leaking R2 credentials via committed scripts or logs | Information disclosure | Env vars only; `upload_to_r2.py` never prints secrets |
| Deleting user data during repair | Tampering/Repudiation | Prune limited to the `zoneCache` box, generation-checked; rehearsal snapshot test |

## Sources

### Primary (HIGH confidence, this session)
- Local repository files read this session: `docs/astr_zone_scale.md`, `docs/skyglow_propagation.md`, `docs/runtime-contracts.md` (Cache ownership, Zone failure semantics, Updates and recovery), `cloudflare/worker.js`, `cloudflare/wrangler.toml`, `cloudflare/package.json`, `scripts/generate_zones_vnl.py`, `scripts/apply_skyglow.py`, `scripts/astr_zone.py`, `scripts/astr_sky.py`, `scripts/upload_to_r2.py`, `scripts/validate_zones_db.py`, `lib/features/data_layer/**`, `lib/hive/hive.dart`, `lib/features/dashboard/domain/logic/sky_verdict.dart`, `sky_verdict_provider.dart`, `light_pollution_repository.dart`, `location_database_service.dart`, `website/content/data/validation-25.json`, `website/content/offline.mdx`, `website/AGENTS.md`, Phase 2 summaries.
- Local measurements: raster metadata and hash, `zones.db` header, count, sort and hash, hole analysis, failure-city probes, test baselines.

### Secondary (MEDIUM confidence)
- Falchi et al. 2016, https://pmc.ncbi.nlm.nih.gov/articles/PMC4928945/ (legend edges, natural level, atmosphere, calibration data, VIIRS band)
- Cloudflare R2 pricing https://developers.cloudflare.com/r2/pricing/; R2 Workers API https://developers.cloudflare.com/r2/api/workers/workers-api-reference/; Workers limits https://developers.cloudflare.com/workers/platform/limits/; Cache API https://developers.cloudflare.com/workers/runtime-apis/cache/; rollbacks https://developers.cloudflare.com/workers/configuration/versions-and-deployments/rollbacks/; bundling https://developers.cloudflare.com/workers/wrangler/bundling/
- Globe at Night https://globeatnight.org/maps.php and https://globeatnight.org/gan-mn
- Open-Meteo Air Quality API https://open-meteo.com/en/docs/air-quality-api
- GAMBONS https://ar5iv.labs.arxiv.org/html/2101.01500 and https://arxiv.org/abs/2408.17371
- Alarcon et al. 2021 https://ar5iv.labs.arxiv.org/html/2105.01066

### Tertiary (LOW confidence: search summaries, verify before publishing)
- Krisciunas et al. 2007 https://arxiv.org/abs/0705.1153 and Krisciunas 1997 https://arxiv.org/abs/astro-ph/9706111 (solar-cycle slope)
- Kyba et al. 2015 https://research.monash.edu/en/publications/worldwide-variations-in-artificial-skyglow/ (20.85 magSQM)
- Kyba et al. 2023 https://www.gfz.de/en/press/news/details/citizen-scientists-report-global-rapid-reductions-in-the-visibility-of-stars-from-2011-to-2022 (9.6%/yr)
- Bortle scale https://en.wikipedia.org/wiki/Bortle_scale (SQM columns are third-party)
- STARS4ALL TESS-W Zenodo records https://zenodo.org/record/824128

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH. Everything is already installed and was exercised this session.
- Architecture (serving, identity, cache, rehearsal): HIGH for the codebase facts. MEDIUM for Cloudflare behaviour that rests on documentation (ranged-GET billing unverified).
- Science (calibration method, ground data, natural sky): MEDIUM for Falchi facts, LOW to MEDIUM for natural-sky magnitudes and the GaN-MN licence.
- Pitfalls: HIGH for coverage, holes, Singapore placement, verdict coupling and circular expectations (measured or read). MEDIUM for the rest.

**Research date:** 2026-12-09
**Valid until:** 2027-01-08 for Cloudflare limits and pricing (fast-moving); science and codebase findings are stable until the code changes.
