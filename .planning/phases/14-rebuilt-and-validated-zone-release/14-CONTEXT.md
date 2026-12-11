# Phase 14: Rebuilt and validated zone release - Context

**Gathered:** 2026-12-09
**Status:** Ready for planning

<domain>
## Phase Boundary

Deliver the mandatory zone dataset as a calibrated, validated and versioned release, with safe activation and rollback. Ground data and a physically justified radiance conversion are evaluated against adoption thresholds fixed before candidate results, with region-held-out validation. All 25 reference locations are rechecked and the three historical failures (Reykjavik, Singapore, Ushuaia) are investigated. Repository, API and cache consumers share dataset/schema/model identity, integrity and coverage, and confirmed sparse darkness stays distinct from missing coverage. Interrupted activation, corruption and storage failure preserve a usable compatible release. Requirements: ZREL-01 to ZREL-04.

Out of scope: live aerosol effects on the sky state (Phase 13), catalogue work (Phases 15+), any AQI-to-zone conversion.

Moved to Phase 14.1 (owner split, 2026-12-09): the computed natural sky in the live sky state and the aurora chance indicator. Decisions D-19 to D-27 now live in `.planning/phases/14.1-natural-sky-and-aurora-chance/14.1-CONTEXT.md`; D-16a, D-17 and D-18 stay here and bind Phase 14.1.

</domain>

<decisions>
## Implementation Decisions

### Scale and calibration science
- **D-01:** **The zone scale is re-derived from published sources, not kept because it fits the old data.** The v2.0 ladder (doubling from r = 0.32) was justified partly by reproducing the legacy `zones.db` thresholds, which is circular, and its Falchi 2016 match is marked unverified in `docs/astr_zone_scale.md`. The researcher first verifies the Falchi 2016 legend and the published SQM/Bortle correspondences. Every edge and class meaning is then cited, or labelled an Astr choice. The ladder is changed if the sources do not support it. Owner requirement (2026-12-09): the scale must be research-backed, not generated. — **Reversibility:** costly — zone edges appear in the spec, website zone-scale page, Python/Dart/TypeScript references, test vectors and the stored dataset.
- **D-02:** **Ground truth is Globe at Night (CC BY 4.0, confirmed 2026-12-09; attribution required) plus other openly licensed SQM networks**, each licence checked one by one before use. Globe at Night includes both naked-eye limiting-magnitude reports and Sky Quality Meter readings, plus its fixed-station monitoring network (GaN-MN), which is the preferred calibration source. Falchi 2016 and the Lorenz atlas are comparison references only: never fitted, never redistributed. Only astronomical-darkness, moonless, clear readings are used, with a natural baseline subtracted. The station snapshot and VNL composite are frozen with recorded hashes.
- **D-03:** **Adoption rule, thresholds written down before any candidate result.** The calibrated chain replaces the legacy chain only if, on held-out regions, it meets the absolute bias and RMSE targets AND its RMSE beats the legacy chain by a fixed margin on the same stations. The spec's proposed 0.10 bias and 0.30 RMSE mag/arcsec² are **starting proposals, not final**: the natural sky itself varies by a few tenths of a magnitude (airglow with the solar cycle, zodiacal light, galactic background, latitude; sizes unverified, researcher to cite), so the targets are set from the measured scatter of the ground data after the natural-sky treatment in D-17, and must not be tighter than that scatter can resolve. The targets are confirmed after the legacy baseline is measured and before the candidate runs. Split is leave-region-out. Metrics per stratum and overall: bias, MAE, RMSE, zone confusion matrix, share within ±1 zone, station count.
- **D-04:** **Fallback if the calibrated chain fails: the legacy chain with the ladder applied, fully released** (identity, manifest, rollback). The failed adoption is published as a measured result.
- **D-05:** **Aerosol never decides a zone.** A zone is a fixed property of a place, defined for a clear night with a standard reference atmosphere, and aerosol varies by night and season. Live aerosol belongs only to the Phase 13 sky state. Locked: no aerosol term, no per-place or per-season aerosol value, and no AOD-dependent adjustment goes into the zone, the dataset or the release. The reference atmosphere is named and recorded in the release manifest. Owner decision (2026-12-09). What stays open for the researcher is only how to treat haze inside the station readings used for calibration (for example filtering to clear, low-aerosol nights, or removing the aerosol contribution before fitting), chosen from cited practice (Falchi, Cinzano and similar). That choice affects the fit's data, never the zone's inputs.
- **D-06:** The known model issues in `docs/astr_zone_scale.md` §7 (fixed 5.55 km pixel and latitude distortion, excluded self-scatter, 80 km versus 195 km radius, no elevation or mountain screening, VIIRS blue blindness, accumulator max semantics) are tested during calibration. Which of them change the chain is decided from the measured results.

### 25 reference locations and the three failures
- **D-07:** **The 25-city "expected" zones are re-derived from measurement.** Each city is reported against measured SQM where a station exists; the atlas appears only as a labelled comparison. Cities without a measurement are marked "atlas-only" and never count towards accuracy. (The existing `website/content/data/validation-25.json` expectations came from the Lorenz atlas with legacy thresholds.)
- **D-08:** **Reykjavik, Singapore and Ushuaia are investigated, not assumed.** The Phase 2 causes ("likely VNL artifact") were never measured. Owner recollection (2026-12-09): the problem looked like a latitude/longitude problem rather than a zone problem, and Singapore is a very bright place. Investigation order: (1) test coordinates and the H3 cell each lands in, against its neighbours (Phase 2 already found H3 placement errors for other cities); (2) the VNL composite values around each; (3) only then a data-quality or inherent-limit conclusion, with evidence. A fixable cause is fixed in the rebuild. An inherent limit is published as a tagged limit with its uncertainty. A VIIRS-artifact label needs supporting evidence.
- **D-09:** **Measured accuracy and formula parity are reported separately** (Python, Dart and TypeScript agreeing is not accuracy). Every failing station carries a failure tag (aurora/polar noise, equatorial cloud, snow, altitude, local lighting, coordinate placement, no data).

### Release identity, API and cache
- **D-10:** **Every Worker answer carries the release id, schema version, model version and coverage**, and a published manifest carries the SHA-256 and cell counts. Consumers reject an answer from an incompatible release, so requests never mix releases. — **Reversibility:** one-way — the response shape and manifest become a published contract for installed apps.
- **D-11:** **The field rename ships with the new schema version.** The new schema returns `radiance` and the physical ratio `r` (replacing `ratio` and `bortle`). The legacy `/zone/` shape stays for installed apps until it is retired, so a rename cannot silently change meaning. — **Reversibility:** one-way — installed apps parse these fields; the legacy shape must be kept for them.
- **D-12:** **The cache is keyed by release.** The previous compatible release stays usable until the new one validates, then old entries are pruned. Existing `legacy-unversioned` entries (`CachedZoneRepository.legacyRelease`) migrate as the first, lowest-trust release.
- **D-13:** **Confirmed sparse darkness stays distinct from missing coverage.** An absent cell in a validated table is implicit Zone 1 (owner decision 2026-11-07); transport failure, timeout, offline and server errors stay unavailable and never become Zone 1. The release manifest declares the coverage that makes an absent cell confirmable.

### Serving, activation and rollback
- **D-13a:** **Zone lookups are served from the R2 release file, and D1 is retired.** Owner decision (2026-12-09), after measurement. Reason: the account is on the Cloudflare free plan, where D1 allows 100,000 row writes a day (a 37.5M-row import is about 375 days) and documents a 500 MB database limit (the current `astr-zones-db` is 1.29 GB, loaded before free-tier enforcement of 2026-09-01). D1 imports are SQL `INSERT`s, so every row counts as a write; there is no binary upload. R2 takes the binary `zones.db` (format `ASTR` v1: 16-byte header, 37,528,537 sorted 20-byte records `u64 h3 LE, u8 zone, f32 radiance, f32 sqm`) as one upload, with free 10 GB storage and 10M reads a month. The Worker finds a cell with a block index and one range read. Accepted cost: a slower first lookup per new place (owner: up to about 2 s is fine); repeat lookups come from the app's cache. — **Reversibility:** costly — Worker lookup path, pipeline output and setup docs change; returning to D1 needs a paid plan for the import.
- **D-13b:** **Measured latency (2026-12-09, Cloudflare SIN, 181 lookups of 60 real cells, both stores returned identical zones).** Inside Cloudflare: D1 median 94 ms (p95 104); R2 first read of a block median 429 ms (p95 about 1 s, max 1.6 s); R2 repeat read median 73 ms. Loading a 286 KB block index from R2 on a new Worker instance cost 0.5 to 0.8 s, so **the index is bundled into the Worker code**, not fetched. Single location and session only; the planner may re-measure from another region and must try smaller blocks or edge caching only if they keep the free-tier budget.
- **D-14:** **Each release is a separate R2 object plus a small active-release pointer.** Build locally, upload under a release-specific key, verify the object's size and SHA-256 against the manifest, then flip the pointer. The previous release object stays until retired, and rollback is flipping the pointer back. No row loading at any step. The offline `/download` serves the same release object, so online and offline share one release id and hash (this closes the offline-identity gap). — **Reversibility:** costly — Worker routing and the app's release handling depend on the pointer.
- **D-14a:** **Migration from D1.** The current D1 database stays serving until the R2 path is validated against it on a sample of cells (identical zone, radiance and sky brightness), then the Worker switches and D1 is retired. Validation uses a bounded sample, never a full-table scan (the `/health` incident).
- **D-15:** **The rollback rehearsal must prove all four:** (a) the pointer flips back with verified zone answers; (b) interrupted activation, a corrupt artifact and a storage-full failure each leave the app on its last compatible release; (c) saved places and their metadata are identical before and after, and only zone caches change; (d) the rehearsal stays inside the free tier (bounded requests, no full scans).
- **D-15a:** **Step zero: confirm free-tier budgets before building.** Worker requests (100,000 a day on the free plan), R2 reads (10M a month) and storage, with the expected lookup volume; and whether a ranged R2 read is billed as one read (believed, unverified).

### Calibration gates
- **D-03a:** **Feasibility gate before any fit.** Count usable stations (after the D-02 filters) per region and per zone band (1-3, 4-6, 7-9). If a band or the held-out regions are too thin to judge, say so before fitting, and report that band as not validated instead of claiming accuracy.
- **D-03b:** **Thresholds are committed before the candidate runs.** The adoption thresholds, margin, strata and held-out regions are written to a file in the repository and committed; that commit's hash is recorded in the validation report, and the candidate run must come after it. A change after results starts a new pre-registration and is reported.

### Documentation and acceptance
- **D-16:** Zone specification, pipeline and source provenance, release manifests, website explanations (light pollution, zone scale, offline) and live consumer fields must agree before dataset acceptance. Website first, then the Flutter mirror, per the project rule; every task summary lists the affected files and the actual checks run.

### Zone is a fixed baseline, not the sky state
- **D-16a:** **A zone is a fixed property of a place: its long-term typical clear, moonless night under a named reference atmosphere, including the skyglow that normally reaches it.** It does not define tonight's sky state. Live aerosol (haze, burning, fireworks), clouds, Moon and twilight belong to the sky verdict. A reading taken outside reference conditions is excluded or corrected before it can influence a zone. Owner decision (2026-12-09).
- **D-17:** **Natural-sky variation is handled explicitly in validation.** Each ground reading is compared after subtracting a cited, published natural-sky model, or the variation is carried as stated uncertainty. Phase 14 uses that published model for validation only and does not build its own; Phase 14.1 reuses or extends it for the live sky state, so there is no circular dependency. The 22.0 mag/arcsec² baseline stays the fixed convention the zone ratio is defined against, so this variation affects validation, not the zone definition. Whether natural-sky terms later enter the live sky state is a separate question (see deferred ideas).
- **D-18:** **The zone's reference atmosphere must equal the baseline atmosphere the sky model assumes.** The release manifest names the reference atmosphere, and the Phase 13 baseline (`k_V` at the reference AOD, `AOD_REFERENCE` in `scripts/astr_sky.py` and its Dart and TypeScript mirrors) is shown to match it, so aerosol is neither counted twice nor left out.


### Review follow-through

The existing nine-zone scale is the default. Phase 14 may select the ten-zone proposal (split current Zone 1 at `r = 0.08`, shift the old Zone 2–9 numbers to 3–10) only after calibrated adoption and a preregistered held-out dark-site boundary test. A failed or unmeasurable dark-edge test leaves the nine-zone scale eligible. Plans 14-13 and 14-14 own the gate. Plan 14-15 owns a representative pilot and approval to start the full parallel build. See [review disposition](14-REVIEW-DISPOSITION.md) for the evidence and compatibility rules.

### Claude's Discretion
- Release id naming scheme and manifest layout, within D-10.
- Which candidate extra open SQM networks to include, after licence checks (D-02).
- The "fixed margin" over legacy in D-03, once the legacy baseline is measured.
- Failure-tag vocabulary beyond the listed set.

</decisions>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### Requirements and plan
- `.planning/ROADMAP.md` (Phase 14) - goal, five success criteria, documentation and code scope, step acceptance
- `.planning/REQUIREMENTS.md` - ZREL-01 to ZREL-04
- `.planning/PROJECT.md` - science rule: an absent cell in the validated table is implicit Zone 1; failures are not Zone 1

### Zone specifications
- `docs/astr_zone_scale.md` §1 (ladder and its unverified justification), §5 (pipeline chains, impact table), §7 (calibration and validation protocol), §8 changelog
- `docs/skyglow_propagation.md` - Garstang-type kernel and production parameters (fraction 0.06, L 20 km, d0 10 km, beta 2.5, 80 km)
- `docs/runtime-contracts.md` - zone semantics ("Zone failure semantics", zone card, `VisibilityState.guidanceFor`), release and cache contracts
- `docs/cloudflare_d1_setup.md` - D1/R2 setup and layout

### Website (website-first)
- `website/content/zone-scale.mdx` - scale, calibration and validation section
- `website/content/light-pollution.mdx`, `website/content/offline.mdx` - consumer explanations
- `website/content/data/validation-25.json` - the 25-city run (SHA `09cb4d99...`) and its causes, assessed by the run, not measured
- `website/content/data/zone-impact.json`

### Prior validation evidence
- `.planning/milestones/v1.0-phases/02-zone-data-validation/02-03-SUMMARY.md`, `02-04-SUMMARY.md` - scatter retune, 14/25 baseline, accepted failures and the H3-coordinate findings

### External (verify before relying on)
- [Falchi et al. 2016](https://pmc.ncbi.nlm.nih.gov/articles/PMC4928945/) - atlas class legend (ladder match unverified)
- Globe at Night data (CC BY 4.0) - https://globeatnight.org/maps.php
- Garstang 1986, PASP 98, 364; Cinzano et al. 2001 - kernel basis

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `scripts/generate_zones_vnl.py`, `scripts/apply_skyglow.py`, `scripts/astr_zone.py`: current chain (VNL, skyglow accumulator, zone mapping). `apply_skyglow.py` still defaults to fraction 0.12; production is 0.06.
- `scripts/validate_zones_db.py`, `validate_zones_extended.py`, `validate_global_coverage.py`, `test_astr_zone.py`: validation and reference vectors to extend.
- `scripts/export_zones_to_sql.py`, `setup_d1.sh`, `upload_to_r2.py`: load path to D1 and R2.
- `cloudflare/worker.js`: `/zone/{h3}` lookup (currently D1, moving to R2 per D-13a), `/health`, `/stats`, `/download` (R2 `zones.db`); implicit Zone 1 on a missing row; a storage error stays a 500 and is never Zone 1.
- `data/zones/zones.db`: the local binary release (750,570,756 bytes, identical in size to the R2 object). The benchmark Worker used for D-13b was deleted after the test; its approach (bundled block index of the first H3 per 1,024 records, one range read, binary search in the block) is the starting point.
- `lib/features/data_layer/services/remote_zone_service.dart`: its comment says "R2/Worker API" though lookups were D1; correct it with the switch.
- `lib/features/data_layer/`: `CachedZoneRepository` (`legacyRelease = 'legacy-unversioned'`), `ZoneCacheEntry` (Hive), `RemoteZoneService`, `ZoneData` (`ratio` is a legacy radiance field), `H3Service`.

### Established Patterns
- Typed `Either<Failure, T>` and data envelopes; unknown values are null, never synthetic zero.
- Website docs first, then the Flutter component, then the screen; Python/Dart/TypeScript scientific implementations and reference vectors stay in step.
- Production calls check cost first: `/health` scans about 37.5M D1 rows and has hit the free limit once.

### Integration Points
- Zone consumers: Home zone card (`VisibilityState.guidanceFor`), sky verdict, Forecast rating, Atmospherics Visibility readout.
- Zone cache migration touches the Hive zone box and the offline download path.
- Tests: `test/features/data_layer/`, `cloudflare/worker.test.js`, `scripts/test_astr_zone.py`.

</code_context>

<specifics>
## Specific Ideas

- Owner wants the scale to be research-backed ("not something AI whipped up"): every edge traceable to a cited source or openly an Astr choice.
- Owner recalls the three failures as a latitude/longitude problem, and Singapore as a very bright place. Investigate coordinates and H3 cells first.

</specifics>

<deferred>
## Deferred Ideas

- None from this discussion beyond the items now folded into scope.
- Retiring the legacy `/zone/` response shape for installed apps: a later phase once adoption of the new schema is measured.
- End-to-end check of the sky verdict against what observers reported: assigned to Phase 14.1 (D-28, D-29). Phase 14's frozen and cleaned ground data must be kept in a form 14.1 can reuse.
- Multi-model cloud forecast confidence and a seeing estimate that respects cloud (backlog 999.1), proposed as their own phase.

</deferred>

---

*Phase: 14-Rebuilt and validated zone release*
*Context gathered: 2026-12-09*
