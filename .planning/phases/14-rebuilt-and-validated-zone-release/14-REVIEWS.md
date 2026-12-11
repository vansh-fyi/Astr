---
phase: 14
reviewers: [antigravity]
reviewed_at: 2026-12-09T10:47:59.651436+00:00
plans_reviewed: [14-01-PLAN.md, 14-02-PLAN.md, 14-03-PLAN.md, 14-04-PLAN.md, 14-05-PLAN.md, 14-06-PLAN.md, 14-07-PLAN.md, 14-08-PLAN.md, 14-09-PLAN.md, 14-10-PLAN.md, 14-11-PLAN.md, 14-12-PLAN.md, 14-13-PLAN.md, 14-14-PLAN.md, 14-15-PLAN.md, 14-16-PLAN.md, 14-17-PLAN.md, 14-18-PLAN.md, 14-19-PLAN.md, 14-20-PLAN.md]
models:
  antigravity: "gemini-4-hydrogen-high"
model_sources:
  antigravity: "pinned"
---

# Cross-AI Plan Review — Phase 14

<!-- gsd-plan-revision-conflicts:begin -->
## Plan-Revision Conflicts
<!-- gsd-plan-revision-conflicts:end -->

## Scientific validity and build feasibility

**Verdict.** The scale is a defensible classification of modeled artificial zenith skyglow under reference conditions. Its brighter boundaries closely reproduce the published Falchi bins. The nine-zone presentation, the treatment of very dark locations, the viewing descriptions, and the accuracy of Astr's predictions each require separate evidence. The plans have credible calibration and release gates. They still need a comparable external benchmark and a proven restartable build before a global run.

### How the scale compares

| Reference | What it measures or models | What it establishes for Astr |
|---|---|---|
| Falchi et al. (2016) | Model of artificial zenith luminance derived from VIIRS, light propagation, and ground photometry, with bins expressed relative to a fixed natural reference | Supports the 174 µcd/m² convention and the doubling ladder from 0.32. Table 1 prints 10.2, 20.5 and 41 where Astr uses the exact ladder values 10.24, 20.48 and 40.96. |
| Bortle (2001) | Nine visual observing classes that include the horizon, zodiacal light, faint objects and Milky Way structure | A different measure with no exact zone-to-class conversion. A zenith estimate cannot determine what an observer sees across the sky. |
| David Lorenz's Light Pollution Atlas | Modeled artificial zenith brightness based on annual VIIRS lights, atmospheric transfer, extinction and scattering | Uses the same artificial-to-natural ratio as Astr, with a factor of 3 per numbered zone and about 1.73 per subzone. Compare the continuous ratio after aligning layer year and units. |
| LightPollutionMap.info | Publishes VIIRS radiance, the Falchi World Atlas, and a separate modeled Sky Brightness layer. The latter uses aurora removal, elevation, spread kernels and calibration against reference measurements. | Use the modeled layer for comparison. Raw VIIRS measures upward radiance. The World Atlas layer repeats the Falchi reference. |

Sources [Falchi 2016, Figure 2 and Table 1](https://pmc.ncbi.nlm.nih.gov/articles/PMC4928945/pdf/) · [Bortle 2001](https://www.skyandtelescope.org/wp-content/uploads/BortleDarkSkyScale.pdf) · [Lorenz atlas](https://djlorenz.github.io/astronomy/lp/) · [Lorenz colour scale](https://djlorenz.github.io/astronomy/lp/colors.html) · [LightPollutionMap layer methods](https://www.lightpollutionmap.info/help.html).

- **Retain the scale with precise claims.** Astr Zone 1 combines six Falchi bins. Its upper boundary allows artificial light equal to 32% of the reference natural background, about 0.30 mag of total brightening from the reference. Falchi's pristine criterion is below 1%. The merge is a product choice that sacrifices resolution among the darkest sites. At the next boundaries, doubling the artificial component changes the modeled **total** brightness by about 0.24 mag from Zone 2 to 3 and 0.36 mag from Zone 3 to 4. The spec's 0.753 mag describes doubling a luminance component and overstates the separation between the dark zones in total brightness. Cite winter Milky Way loss for the yellow band (Astr Zone 4) and the summer Milky Way impact for orange (Zone 5) as qualitative descriptions under the paper's conditions. The paper's population statistic uses an intermediate artificial luminance threshold of 688 µcd/m², about r = 3.95. [Falchi 2016, Results and Figure 9](https://pmc.ncbi.nlm.nih.gov/articles/PMC4928945/pdf/) · [Scale specification](../../../docs/astr_zone_scale.md#1-what-a-zone-is) · [Plan 14-03](14-03-PLAN.md).
- **Quantify what the app loses in Zone 1.** Plan 14-11 feeds implicit Zone 1 into the sky verdict as r = 0, even though the release only certifies r < 0.32. Under the adopted reference this can make the app present the sky as up to about 0.30 mag darker than the model's continuous value. Score the serialized release and the app result separately from the continuous field, and carry the range or mark 22.0 as an optimistic convention wherever people use it to compare dark observing sites. [Plan 14-01](14-01-PLAN.md) · [Plan 14-11](14-11-PLAN.md).
- **Add a same-station benchmark.** Freeze source, layer version, vintage, bandpass, coordinate extraction, masks and common sample ahead of the comparison. Score Astr, the legacy baseline, and at least one independently modeled map against the same held-out ground observations using paired bias, MAE and RMSE in mag/arcsec² plus exact-zone and within-one agreement. Use region- or spatial-block intervals and show results by observed brightness, site type and sensor or source, with counts. Report map-to-map differences separately and include the sample losses required for an aligned comparison. A newer atlas can disagree because lighting changed. Falchi reports a fitted scatter of 0.15 mag. Its independent verification datasets span 0.13 to 0.46 mag in residual standard deviation across instruments and sites, so published values from different samples are poor pass thresholds for Astr. [Falchi 2016, Materials and Methods and Table 3](https://pmc.ncbi.nlm.nih.gov/articles/PMC4928945/pdf/) · [Plan 14-09](14-09-PLAN.md) · [Plan 14-13](14-13-PLAN.md) · [Plan 14-16](14-16-PLAN.md).
- **Make field coverage a go/no-go decision.** Plan 14-09's proposed per-band station count is a reasonable initial floor. Publish counts of independently situated stations after the moon, darkness, atmosphere and timing filters. Nearby H3 cells may share a light field or an instrument, so evaluate clustered sites as groups and test a boundary buffer informed by the propagation radius. The fixed-station network is promising, but its usable and licensed sample has yet to be demonstrated. Keep fixed SQM, handheld SQM and other instruments separate where sensor calibration or spectral response differs. Publish dark-boundary uncertainty with sensitivity to the assumed natural sky and clipping negative residuals. Plan 14-06 should also show the retained AOD distribution and how it relates to the named reference. A cutoff or sample median alone does not demonstrate equivalent modeled skyglow. [Globe at Night data](https://globeatnight.org/maps-data/) · [SQM spectral response](https://academic.oup.com/mnras/article/467/3/2966/3061573) · [Plan 14-04](14-04-PLAN.md) · [Plan 14-06](14-06-PLAN.md) · [Plan 14-09](14-09-PLAN.md).
- **Describe the calculation as a simplified propagation model.** Astr builds an artificial zenith estimate by applying a distance-based kernel to upward radiance. That is a physically motivated approximation. Falchi modeled directional upward emission, site elevation and Earth-curvature screening and calibrated against ground photometry. Astr's preregistration lists elevation and blue-spectrum sensitivity as limitations. Use 80 and 195 km as testable kernel supports, and stratify error by altitude, latitude, coastal setting and bright LED regions where evidence supports those tags. Determine whether the simplified model is good enough from held-out performance. [Falchi 2016, Materials and Methods](https://pmc.ncbi.nlm.nih.gov/articles/PMC4928945/pdf/) · [Plan 14-13](14-13-PLAN.md).
- **Fix parameter identifiability before fitting.** Plan 14-13 writes a kernel with amplitude F and then multiplies the field by k. In the specified single-term equation, k and F appear only through their product. A parameter recovery test for both cannot establish unique recovery. Normalize the kernel or fit one amplitude; alternatively define separate direct and scattered terms if that is the intended physics. Choose model variants using inner held-out regions or a fixed published rule, especially where the 80 km model is otherwise judged on training RMSE against the more inclusive kernel. Validate the output using the same station sampling path that the final release uses, including sparse omission and float32 encoding, and make clear that the pooled scores describe cross-validation, while the deployed parameters are refit after it. [Plan 14-13](14-13-PLAN.md) · [Plan 14-14](14-14-PLAN.md) · [Plan 14-15](14-15-PLAN.md).

### Parallel database creation

Plan 14-15 specifies latitude strips with kernel overlap and intermediate .npy outputs, then launches one full background build. The plan leaves independent jobs, restart behaviour, bounded worker concurrency and a streaming merge unspecified. The old generator records completed strips, while apply_skyglow.py applies --batch only to the scan after convolution. The new plan should carry forward durable progress at each expensive stage. The existing ASTR v1 file has 37,528,537 records and occupies 750,570,756 bytes. One float32 field at the documented 86,401 × 33,601 grid would occupy about 10.82 GiB if saved at native resolution, before halos, FFT scratch, H3 shards and the final binary. The 12 GiB precondition therefore needs a measured peak-storage budget or a design that avoids materializing that full field. [Plan 14-15](14-15-PLAN.md) · [Current propagation pipeline](../../../docs/skyglow_propagation.md#pipeline) · [Legacy strip checkpoint](../../../scripts/generate_zones_vnl.py#L137) · [Legacy FFT before batch scan](../../../scripts/apply_skyglow.py#L360).

1. **Shard field computation and cell emission.** Derive fixed tile ID and core bounds from pinned inputs. Read a halo at least as large as the physical kernel support plus sampling margin. Handle antimeridian wrap and polar latitude scaling explicitly. Assign an H3 cell to one core by its centre. Prove that candidate enumeration covers all above-threshold components, including isolated bright cells and bright cells across tile seams. Current ring-1 closure only inspects around already-emitted cells.
2. **Resume validated shards.** Publish each completed shard atomically with its input fingerprint, algorithm version, core bounds, row count and content hash. Resume only missing or invalid shards. Bound concurrency by measured peak RSS and disk per tile. Process tiles independently before a streamed, deterministic sorted merge that rejects missing cores, conflicting duplicates and invalid rows. Finalize the ASTR header, content hash, index and CRC only after validation.
3. **Set an acceptance benchmark before the full run.** Use a bright urban tile, a high-latitude tile, an antimeridian seam and dark coverage. Compare one worker with multiple workers and an interrupted/resumed run using identical release bytes and hashes. Measure wall time, peak RAM and peak scratch, and verify station and seam agreement against direct convolution. Report estimated global runtime from representative measurements before setting the actual worker count. The global run and runtime estimate remain pending.

All eight implemented edges matched Falchi Table 1 at its printed precision. The existing 12 Python scale tests passed. The local legacy file's ASTR v1 header count and byte length also agreed. Ground calibration, comparative accuracy and global build performance remain unmeasured.

## Antigravity Review

# Phase 14 Implementation Plan Review

## 14-01

### Summary
Locks the one-way schema-2 wire contract (`docs/data/zones/schema-2-contract.json`, planned) with the owner and wires a single-cell tracer end to end across Python (`scripts/zone_release_format.py`, planned), Cloudflare Worker (`cloudflare/worker.js`), shared fixture (`test/fixtures/zone_release/v2_found.json`, planned), and Dart (`lib/features/data_layer/services/remote_zone_service.dart`, `lib/features/data_layer/models/zone_data.dart`).

### Strengths
- **Fail-closed byte layout parity**: Preserves the 16-byte header and 20-byte record stride (with 3 trailing zero bytes) verified in `scripts/apply_skyglow.py:253-270`, switching only version byte 1 to 2 for `r` instead of `sqm` while pinning reads with `onlyIf.etagMatches` and per-block IEEE CRC32.
- **Backward compatibility**: Leaves `handleZoneLookup` (`cloudflare/worker.js:101-139`) and `getZoneData` (`lib/features/data_layer/services/remote_zone_service.dart:57-107`) intact behind the `?schema=2` query selector (`D-11`).
- **Shared cross-language contract**: Uses one committed fixture (`v2_found.json`) asserted byte-for-byte by both `cloudflare/worker.test.js` and `RemoteZoneService.getReleaseZone`.

### Concerns
- **HIGH — Gitignore blocks committed artifacts**: `.gitignore:101-116` ignores all files under `docs/data/*` unless explicitly allow-listed (`!docs/data/...`). Creating `docs/data/zones/schema-2-contract.json` (and all `docs/data/zones/*` files across Plans `14-02` through `14-19`) will be silently ignored or fail `git add` unless `.gitignore` is updated or `git add -f` is used.
- **HIGH — 64-bit H3 JavaScript precision & ETag format**: In `cloudflare/worker.js` (planned `handleReleaseLookup`), H3 indices like `0x886520db3bfffff` exceed `Number.MAX_SAFE_INTEGER` (`2^53 - 1`). Any `Number` conversion instead of pure `BigInt` comparisons in `upperBound` or `searchBlock` (`DataView.getBigUint64(i * 20, true)`) will silently misroute cells. Additionally, R2 `etag` strings may include surrounding quotes (S3/HTTP ETag convention) depending on whether read from S3 API vs `obj.etag` in Workers, risking spurious `503 release_mismatch`.
- **MEDIUM — `ZoneData` equality scope**: `lib/features/data_layer/models/zone_data.dart:131-141` compares only `(astrZone, ratio, sqm)`. Adding `release`, `r`, and `implicit` without updating `==` and `hashCode` can cause Riverpod/envelope tests to treat distinct releases or implicit vs explicit answers as equal.
- **LOW — Temporary website mirror drift**: Modifying `cloudflare/worker.js`, `lib/features/data_layer/models/zone_data.dart`, and `lib/features/data_layer/services/remote_zone_service.dart` (listed in `website/content/source/manifest.json:16,22,25`) causes `website/scripts/check-docs.mjs:807-809` to fail until `14-20` runs `sync-source.mjs`.

### Suggestions
- Add `!docs/data/zones/` (and `!docs/data/zones/**`) to `.gitignore` in `14-01` (or document `git add -f` consistently).
- Mandate `BigInt('0x' + hex)` throughout `upperBound`/`searchBlock` and normalize ETag quotes in `loadRelease` / `onlyIf.etagMatches`.
- Update `ZoneData.==` and `hashCode` to include `r`, `implicit`, and `release` in `14-01`.

### Risk Assessment
**Medium-High** — The schema-2 wire format and `ASTR` v2 record layout are one-way doors; `BigInt` indexing and `.gitignore` tracking must be exact before downstream plans build on them.

---

## 14-02

### Summary
Establishes `docs/data/zones/free-tier-budget.json` (planned) with cited Cloudflare Workers/R2 free-plan limits and per-step request budgets, and builds a capped (`--reads 50`) R2 ranged-GET billing measurement runner (`scripts/measure_r2_range_billing.py`, planned).

### Strengths
- **Cost safety controls**: Enforces `--confirm`, exits `2` if `--reads > 50`, defaults to `--dry-run`, pins key `zones.db`, and verifies zero `workers.dev` references via source scan (`T-14-04`), honoring the owner cost rule after the `/health` 37.5M-row D1 incident (`cloudflare/worker.js:17-19`).
- **Conservative fallback**: If the owner defers measurement, downstream plans (`14-12`, `14-17`) assume 2 Class B reads per lookup instead of guessing 1 (`A1`).

### Concerns
- **MEDIUM — Missing Workers Free compressed script-size limit**: Budgets only requests, Class B reads, and R2 storage, omitting the **Cloudflare Workers Free 3 MiB compressed bundle limit** (`developers.cloudflare.com/workers/platform/limits/`). Bundling two releases' `index.bin` + `crc.bin` (`~440 KB` each at 37.5M cells, potentially `~800+ KB` each if 195 km convolution increases cell count) directly depends on that limit; Research Pattern 4 incorrectly cites the 64 MiB limit instead.
- **MEDIUM — S3 API vs Workers R2 binding billing & dashboard lag**: `measure_r2_range_billing.py` measures ranged `GetObject` via `boto3` S3 API, whereas `cloudflare/worker.js` uses the native Workers R2 binding (`env.ZONE_BUCKET.get(..., { range })`). R2 dashboard analytics also lag; reading `classBDelta` too soon can falsely report `0`.
- **LOW — Expected volume omits activation refetch wave**: `expectedVolume` ("one uncached lookup per new place per release") ignores the lazy refetch burst across existing users when `ACTIVE_RELEASE` flips (`Pitfall 12`) and `LocationPrefetchService` batch calls (`lib/features/dashboard/data/services/location_prefetch_service.dart:48,112-119`).

### Suggestions
- Add `workersCompressedScriptSizeMB: 3` to `free-tier-budget.json` `limits` and note that S3 `GetObject` billing is a proxy for Workers R2 binding reads.
- Include a minimum dashboard-wait guidance (e.g., 15–30 min) in Task 2 instructions.

### Risk Assessment
**Low-Medium** — Well-bounded cost gate; adding the 3 MiB Free script-size ceiling prevents bundling surprises in `14-07` and `14-17`.

---

## 14-03

### Summary
Re-derives the Astr nine-zone scale from published sources (`docs/data/zones/scale-sources.json`, planned), replaces the circular `zones.db` justification in `docs/astr_zone_scale.md:50-64`, explicitly labels Astr choices, and binds `scripts/astr_zone.py:18` `EDGES` to transcribed Falchi et al. (2016) values via `ZoneScaleSourcesTest` in `scripts/test_astr_zone.py`.

### Strengths
- **Breaks circularity**: Removes the circular argument in `docs/astr_zone_scale.md:52-54` ("It reproduces the production data") and separates physical ratio definition (`r = L_art / 174 µcd/m²`) from empirical satellite-to-ground accuracy.
- **Explicit Astr-choice attribution**: Clearly isolates what comes from Falchi et al. (2016) *Sci. Adv.* 2:e1600377 (`174 µcd/m² = 22.0 mag/arcsec²`, twofold ratio edges `0.32..41`) from Astr design decisions (merging the 6 classes `< 0.32` into Zone 1, 9 zones, lower-inclusive edges, exact `0.32 * 2^k` vs Falchi's printed `10.2, 20.5, 41`).
- **Rejects Bortle as a definition**: Confirms Bortle (2001) is qualitative and third-party SQM-to-Bortle tables are inconsistent (`docs/astr_zone_scale.md:64`).

### Concerns
- **HIGH — Missing comparison against Lorenz atlas and LightPollutionMap layers**: Existing validation in `scripts/validate_zones_db.py:7-8,34-35`, `website/content/data/validation-25.json:2`, and `website/content/light-pollution.mdx:108` relies on the **Lorenz Light Pollution Atlas** (`djlorenz.github.io/astronomy/lp/`), and stargazers commonly compare against **LightPollutionMap** (which hosts both Falchi 2016's *World Atlas 2015* modeled sky-brightness layer and raw *VIIRS* upward-radiance layers). `scale-sources.json` and `docs/astr_zone_scale.md` §1 only verify Falchi 2016 and Bortle, omitting Lorenz's color-bin scale and LightPollutionMap's modeled vs radiance layer distinction.
- **HIGH — Governance conflict with `website/AGENTS.md` and live website**: `website/AGENTS.md:174` states *"Decisions already made, which you must not reopen: the zone scale is a doubling ladder from thirty-two hundredths of natural brightness"*, while `website/content/zone-scale.mdx:78-80` still publishes the circular production-data justification and `(unverified)` Falchi claim until `14-20`. If `14-03`'s Falchi transcription triggers the stop rule, an owner edit to `website/AGENTS.md` is required; otherwise `docs/astr_zone_scale.md` and `website/content/zone-scale.mdx` remain out of sync across Waves 1–10.
- **MEDIUM — Precision-rounded binding test leaves rounding convention implicit**: Testing `astr_zone.EDGES` rounded to Falchi's printed significant figures (`10.2, 20.5, 41`) verifies compatibility, but `astrChoices` should also explicitly record choosing exact powers of two (`10.24, 20.48, 40.96`) over Falchi's rounded printed labels.

### Suggestions
- Expand `scale-sources.json` and `docs/astr_zone_scale.md` §1 with a short, cited comparison table separating: (1) Astr 9-zone ratio scale + Astr choices, (2) Falchi et al. (2016) 14-class modeled ratio atlas, (3) Bortle (2001) qualitative scale, (4) Lorenz atlas modeled zenith brightness bins (noting its Phase 2 use), and (5) LightPollutionMap's World Atlas 2015 (Falchi) vs raw VIIRS radiance layers.
- Explicitly add the unrounded `0.32 * 2^k` convention to `astrChoices`.

### Risk Assessment
**Medium** — Edges match Falchi 2016 in Research (`10.2, 20.5, 41`), so the stop rule is unlikely to fire, but omitting Lorenz and LightPollutionMap leaves a key part of the scientific grounding incomplete.

---

## 14-04

### Summary
Acquires owner-selected openly licensed ground data (`gan-sqm`, `gan-sqm-tess`, or `gan-mn`), checks licences per source (`LICENCE_REGISTER`), validates a low-precision Sun/Moon ephemeris (`sun_moon.py`, planned) within 0.5° of JPL Horizons, filters to astronomical darkness (`≤ -18.5°`), moonless (`≤ -1°`), clear sky in `2023-01-01` to `2025-06-30`, and freezes `docs/data/zones/ground-readings.csv` + `ground-snapshot.json` with `readingId` for Phase 14.1 reuse.

### Strengths
- **Strict licence & provenance gating**: Blocks `GaN-MN` unless written CC BY 4.0 confirmation and station coordinates are attached, records Globe at Night CC BY 4.0 attribution (`D-02`), and hash-pins every raw download and the final CSV (`freeze.py --verify`).
- **Temporal & astronomical hygiene**: Restricts readings to `2023-01-01`–`2025-06-30` to match the 2024 VNL composite (avoiding ~9.6%/yr sky-brightening bias, Kyba et al. 2023) and applies a 0.5° twilight safety margin (`-18.5°`) matched to the Horizons test tolerance.
- **Explicit coverage flag**: Keeps out-of-VNL-coverage readings flagged (`insideVnlCoverage`) rather than silently dropping them.

### Concerns
- **HIGH — Filtered handheld station sample feasibility**: If `GaN-MN` remains blocked (no licence/coordinates), falling back to `gan-sqm` (Globe at Night **handheld** SQM readings over 2.5 years) risks an **underpowered sample**. Research §2 lists *total* GaN observations (21,973 + 14,377 + 13,421), not the SQM-only subset (historically ~10–20% of GaN; Falchi 2016 got only 4,114 GaN SQM observations across ~9 years). After Sun, Moon, cloud, galactic-cut, and `14-06` AOD filters, dark bands (1–3) and non-European/non-NA regions may have almost no stations.
- **MEDIUM — Unverified GaN CSV schema & handheld quality**: Research A5 flags that 2023–2025 GaN CSV column names (`SQMReading`, cloud values, instrument types) are unverified. Handheld GaN SQM reports lack time-series stability checks (unlike Kyba et al. 2015 station stability) and often include mistyped/placeholder SQM numbers (e.g., `0`, `99`, or phone-app readings vs calibrated Unihedron SQM/SQM-L) that `14..23` plausibility alone does not filter.
- **MEDIUM — Repo bloat risk under `gan-sqm-tess`**: Committing `docs/data/zones/ground-readings.csv` works for a few thousand GaN rows, but if `gan-sqm-tess` (STARS4ALL TESS-W continuous stations) is chosen, millions of readings could create a multi-hundred-MB CSV in git.

### Suggestions
- Add an instrument filter / stratification check (distinguishing Unihedron SQM/SQM-L from smartphone apps if GaN records `Instrument`) and inspect raw GaN column distributions before finalizing filter rules.
- If `gan-sqm-tess` exceeds e.g. 10 MB CSV, keep the raw/full readings untracked (hash-pinned in `ground-snapshot.json`) or store only filtered/station-night summaries in git while preserving `readingId` stability.

### Risk Assessment
**High** — Sample size and data quality of the 2023–2025 GaN SQM subset directly determine whether ZREL-01 can validate more than one band/region.

---

## 14-05

### Summary
Assigns each of the 25 locations in `scripts/validate_zones_db.py:36-72` a documented landmark coordinate (`reference-locations.json`, planned), and investigates Reykjavik, Singapore, and Ushuaia (plus McMurdo and Anchorage controls) in strict `D-08` order (`failure-investigation.json`, planned) against pinned `zones.db` and VNL 2024 raster inputs.

### Strengths
- **Disciplined D-08 forensics**: Tests coordinates (including swapped/sign-flipped lat/lon and ring-1 neighbours) before reading 7×7 raw VNL pixels, forbidding unsupported `"VIIRS artifact"` labels (`T-14-10`, `D-08`).
- **Exposes false dark pass**: Correctly separates McMurdo (`-77.8419, 166.6863`) as `missing coverage` outside the `75°N–65°S` VNL raster (`Pitfall 1`), rather than counting its absence as Zone 1 pass (`website/content/data/validation-25.json:110-114`).

### Concerns
- **MEDIUM — Inconsistent landmark selection rule**: Hardcodes Raffles Place (`1.2840, 103.8510`) for Singapore based on prior Research §6 knowledge while instructing `"Choose landmarks before looking at zones"` for the other 24 cities. Also, `02-03-SUMMARY.md:152-154` showed Tokyo, Paris, and Mumbai's old coordinates missed CBD cores; without one uniform pre-specified landmark rule (e.g., primary city hall / central plaza from a single gazetteer), coordinate updates risk looking post-hoc.
- **MEDIUM — Reykjavik/Ushuaia causal hypothesis incomplete**: Research §6 (`lines 799, 801`) shows raw VNL 7×7 max is `130.8` nW (median `59.3`) at Reykjavik and `115.2` nW (median `40.5`) at Ushuaia—meaning bright pixels exist in the raster itself, not purely from the `MAX()` accumulator (`apply_skyglow.py:210`). Step 2/3 must distinguish (a) sub-cell VNL bright pixel vs cell-centre/convolved smoothing, from (b) genuine high-latitude VNL contamination (aurora/snow/albedo/port lights), which is an inherent VIIRS limit not fixed by centre evaluation.
- **LOW — Synthetic test coverage**: `test_zone_reference_locations.py` properly avoids the 750 MB `zones.db`, though it should also assert hash-pin exit code `3` on tampered inputs.

### Suggestions
- Define a single deterministic landmark-selection rule across all 25 entries (e.g., official city hall / central civic square for urban cities, observatory/visitor centre for dark sites) and verify Raffles Place / Marina Bay matches it uniformly.
- Record both `7x7` pixel median/max and cell-centre bilinear VNL radiance in Step 2 so rebuild fixability (`fixableInRebuild`) is separated cleanly from VNL contamination.

### Risk Assessment
**Low-Medium** — Read-only analysis on pinned local artifacts; main risk is subjective coordinate selection or misattributing genuine VNL high-latitude inflation solely to the `MAX()` accumulator.

---

## 14-06

### Summary
Attaches daily F10.7 solar flux, zenith galactic latitude (`galactic_latitude`, `zenith_radec`), and hourly CAMS Global AOD550 (from Open-Meteo) per frozen `readingId` (`docs/data/zones/ground-inputs.csv`, `natural-inputs.json`, planned), presents an AOD survival cutoff table, and gates `D-18` (owner choice between filtering readings to `AOD <= cutoff` near `0.05` vs updating `AOD_REFERENCE` in Python/Dart/TS).

### Strengths
- **Protects `D-05` & `D-18` boundary**: Keeps AOD strictly as a calibration reading filter/reference check, never a zone input, and shows the empirical sample-size cost of each cutoff (`0.05, 0.08, 0.10, 0.15`) and implied `k_V` (`scripts/astr_sky.py:52-54`) before locking `D-18`.
- **Safe API & missing-value handling**: Groups requests by 0.4° cell and contiguous date ranges, caches raw responses on disk, caps runs at 3,000 requests, and leaves missing AOD empty (`''`, never `0`).

### Concerns
- **HIGH — Open-Meteo `cams_global` archive availability & request chunking**: Phase 13 (`lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart`, `docs/runtime-contracts.md:293`) uses Open-Meteo only for short-window recent forecasts. Querying `air-quality-api.open-meteo.com/v1/air-quality` for historical `2023-01-01`–`2025-06-30` may encounter date-span limits per query, missing historical months, or HTTP 429/400 rejections under burst calls; additionally, 0.4° CAMS reanalysis is coarse (~40 km) and has significant local error at urban/mountain stations.
- **HIGH — `D-18 option-a` sample collapse vs `option-b` cross-phase cascade**: Filtering calibration stations to `AOD550 <= 0.05` (`AOD_REFERENCE` in `scripts/astr_sky.py:36`) is extremely clean-air restrictive (typical continental clear-sky AOD550 is `0.08–0.15`), likely eliminating most urban/suburban calibration stations. Conversely, `option-b` mutates `AOD_REFERENCE` in Python/Dart/TS (`website/src/lib/astr-sky.ts:18`) and Phase 13 vectors (`website/src/lib/sky-vectors.ts:76-81`), altering Phase 13 moonlight and haze outputs (`docs/next-steps.md:84`).
- **MEDIUM — Zenith assumption for handheld SQM**: Computing `galacticB` at the zenith (`RA = LST, Dec = lat`) assumes all SQM readings point vertically, which holds for fixed stations and standard SQM-L protocol but is unverified for handheld GaN observers.

### Suggestions
- Probe Open-Meteo historical date-range limits with 1–2 test cells (or chunk by year/quarter) before running the full loop, and log HTTP error/empty-hour rates explicitly.
- Keep an un-filtered sensitivity stratum (`no-AOD-cut`) in `natural-inputs.json` for comparison even if `option-a` is selected.

### Risk Assessment
**High** — Both historical Open-Meteo CAMS retrieval at scale and the interaction between `D-18 option-a` AOD cutoffs and station survival directly threaten calibration viability.

---

## 14-07

### Summary
Completes the Worker schema-2 contract (`cloudflare/worker.js`): adds `h3-js@4.5.0` cell/coverage validation, outside-coverage handling, `503 release_unverified` for null ETags, `LEGACY_BACKEND` (`d1` vs `r2`) parity on `/zone/{h3}`, release-tagged `/download` headers, metadata-only `/health` & `/stats`, and bundles `legacy-unversioned` (`37,528,537` records) via `cloudflare/releases/index.js` and `cloudflare/wrangler.toml`.

### Strengths
- **Eliminates D1 scan hazard**: Removing `env.DB` queries from `handleHealth` and `handleStats` (`cloudflare/worker.js:145-175`) permanently closes the `/health` quota-exhaustion vector (`T-14-15`).
- **Zero-network release bundling**: Importing `.bin` index and CRC tables directly via Wrangler Data rules (`D-13b`) avoids the 0.5–0.8 s R2 index fetch penalty on cold isolates and prevents Worker-side release drift.
- **Identical online/offline identity**: `/download` serves `active.key` with `onlyIf.etagMatches`, `X-Astr-Release`, and `X-Astr-Sha256`.

### Concerns
- **HIGH — Direct test breakage on legacy `worker.test.js` fixtures**: Task 1 (`2331`) states `validateCell(hex)` rejects anything not 15 chars, invalid, or **not resolution 8** with `400 invalid_cell` **on both routes**, while `2346` asserts *"existing legacy D1 tests stay and pass with `LEGACY_BACKEND` unset"*. In `cloudflare/worker.test.js:68,81,98,107,118,128,208`, existing legacy tests call `/zone/8a2a1072b59ffff` (which is **H3 resolution 10**, not resolution 8!), `/zone/abc123`, `/zone/abc`, and `/zone/ABC123`. Furthermore, `worker.test.js:206-218` (`D1 read cost`) tests all 5 routes together expecting SQL statements on `/health`, `/stats`, and `/zone/8a2a1072b59ffff`! With `validateCell` on the legacy route and metadata-only `/health` & `/stats`, those 7 existing tests will fail.
- **MEDIUM — Missing Workers Free 3 MiB compressed limit & 10 ms CPU verification**: Task 2 compares dry-run bundle size against `free-tier-budget.json`, which currently lacks the 3 MiB compressed Workers Free limit; also, `h3-js` `cellToLatLng` + `crc32` per-request CPU time is not measured under `wrangler dev` despite Research (`Standard Stack`) flagging the 10 ms Free CPU cap.
- **LOW — Imprecise block-search shortcut wording**: `2344` states *"a cell below the first key or between blocks found absent by the block search answers the contract's implicit answer"*. A cell *between* `keys[b]` and `keys[b+1]` can reside inside block `b` and MUST still issue the R2 range read; only `b < 0` (`h3 < keys[0]`) proves absence without an R2 read.

### Suggestions
- Resolve the `worker.test.js` conflict explicitly before execution: either apply strict res-8 `validateCell` only to `?schema=2` (or update the legacy test fixtures in `worker.test.js` from `abc`/`8a2a1072b59ffff` to valid res-8 hexes and update `D1 read cost` to test only `/zone/<valid-res8>`).
- Verify compressed bundle size (`< 1.5 MiB` for `legacy-unversioned` alone so a second release fits under 3 MiB) and benchmark `h3-js` CPU in `wrangler dev`.
- Clarify that only `b < 0` (`h3 < keys[0]`) skips the R2 read in `handleReleaseLookup`.

### Risk Assessment
**High** — Contradictory requirements on legacy route validation vs keeping existing `worker.test.js` tests unmodified will block Task 1 verification immediately unless reconciled first.

---

## 14-08

### Summary
Renames `ZoneData.ratio` to `radiance`, deletes dead 12-byte `ZoneData.fromBytes`, preserves Hive `typeId: 5` fields 0–4 while appending nullable `@HiveField(5..9)` on `ZoneCacheEntry` (tested against a committed pre-edit `legacy_zone_cache.hive` fixture), adds `outsideCoverage`/`releaseUnavailable`/`releaseCorrupt` to `ZoneFailureReason`, and completes `RemoteZoneService.getReleaseZone`.

### Strengths
- **Safe Hive schema evolution**: Keeping field index 2 (`@HiveField(2)`) while renaming the Dart getter to `radiance` preserves on-device stored bytes (`D-11`), and generating `legacy_zone_cache.hive` *before* editing the adapter proves backward compatibility rather than assuming `A2`.
- **Strict consumer identity checks**: `RemoteZoneService.getReleaseZone` validates `h3`, `release`, `schemaVersion == 2`, `modelVersion` allow-list, and `implicit => zone == 1`, preventing captive portals or mixed releases from returning Zone 1 (`T-14-17`).

### Concerns
- **MEDIUM — Dead 12-byte test helper & `ZoneData` equality**: Deleting `ZoneData.fromBytes` (`lib/features/data_layer/models/zone_data.dart:46-79`) leaves `test/helpers/zone_data_test_helpers.dart:10-24` (`createTestZoneBytes`) orphaned; also `ZoneData.==` (`zone_data.dart:131-141`) must include `radiance`, `r`, `rUpperBound`, `implicit`, and `release` so `DataEnvelope` comparisons don't conflate releases.
- **MEDIUM — Expected temporary website check break**: Removing `ZoneCacheEntry.isExpired` (`lib/features/data_layer/models/zone_cache_entry.dart:46-49`) breaks `<SourceExcerpt file="lib/features/data_layer/models/zone_cache_entry.dart" symbols={["isExpired"]} />` in `website/content/offline.mdx:260` until `14-20` updates the page and syncs `manifest.json:23`.
- **LOW — `ZoneData` nullability ripple**: Making `radiance` and `sqm` nullable (`double?`) on `ZoneData` for implicit answers requires careful null-guarding in `CachedZoneRepository` (`14-10`) and `LightPollutionRepository` (`14-11`).

### Suggestions
- Remove `test/helpers/zone_data_test_helpers.dart` if unused, and include all new value fields in `ZoneData.==` and `hashCode`.
- Ensure `zone_cache_entry_migration_test.dart` tests both an implicit Zone 1 legacy entry (`ratio: 0, sqm: 22.0`) and a measured entry from `legacy_zone_cache.hive`.

### Risk Assessment
**Low-Medium** — Clean model and parser upgrade; pre-edit Hive binary fixture eliminates migration guesswork.

---

## 14-09

### Summary
Implements `D-17` natural-sky subtraction (`scripts/zone_ground/natural_sky.py`, planned), `D-05`/`D-18` haze selection and `reference-atmosphere.json` equality check, commits macro-regions and `D-03a` feasibility counts (`regions.json`, `feasibility.json`, planned) before residuals, and computes `legacy-baseline.json` + post-treatment scatter.

### Strengths
- **Temporal & leakage hygiene**: Forces `regions.json` and `feasibility.json` (and validatable thresholds) to be committed before `legacy-baseline.json` runs (`T-14-19`), preventing post-hoc region tuning.
- **Cross-phase atmosphere lock**: Asserts `reference-atmosphere.json` matches `scripts/astr_sky.py:36-54` (`AOD_REFERENCE`, `extinction_k_v`) to `1e-12`, and handles `D-18 option-b` across Python/Dart/TS + vectors if chosen.

### Concerns
- **HIGH — Censored-residual bias from clamping `r_measured >= 0`**: `14-09:2702` floors `r_measured` at `0` when `SQM >= SQMnat`, and `14-09:2847` computes `baseline` residuals in magnitudes from `22.0 - 2.5*log10(1 + r_meas)`. Because ~50% of natural-sky dark readings are brighter/darker around `SQMnat`, clamping `r_meas` at `0` truncates the upper tail (`SQM > SQMnat` → `22.0`), **systematically biasing `bias` negative, underestimating `measuredScatter`, and distorting `14-14` `least_squares` residuals in bands 1–3**. Forward-modeling `SQM_pred = -2.5 * log10(10^(-0.4 * SQM_nat) + 10^(-0.4 * 22.0) * r_model)` and taking `SQM_pred - SQM_meas` avoids truncation completely.
- **HIGH — Unverified natural-sky constants & scatter double-counting**: `NATURAL_SQM_BASE` (~21.6 magSQM from Kyba 2015, Research LOW confidence) and `AIRGLOW_SLOPE_MAG_PER_SFU` (Krisciunas 2007 Johnson V-band, not SQM passband) lack SQM-band verification. Furthermore, `14-09:2847` combines within-station repeated-reading spread with `sigmaNat`; repeated clear nights already contain night-to-night airglow/zodiacal/galactic scatter, so adding `sigmaNat` double-counts natural variance.
- **HIGH — Unweighted cell-median station aggregation**: `14-09:2838` reduces each res-8 cell to a single median `rMeas`, giving a cell with 1 unverified handheld GaN reading the exact same weight in `14-09` and `14-14` as a fixed station with 500 nights.
- **MEDIUM — `D-18 option-b` vector churn**: If `option-b` runs, modifying `AOD_REFERENCE` in `scripts/astr_sky.py:36`, `lib/core/utils/astr_sky_model.dart`, and `website/src/lib/astr-sky.ts:18` also breaks `website/src/lib/sky-vectors.ts:76-81` until `test/fixtures/astr_sky_model.vectors.json` and `sky-vectors.ts` are updated together.

### Suggestions
- Replace clamped `r_measured` residual comparison with uncensored forward total-brightness magnitude comparison (`SQM_pred - SQM_meas`), keeping `r_measured` only as a descriptive metric.
- Avoid double-counting `sigmaNat` when stations already have multi-night spreads; record `n_readings` and instrument stratum per station so sensitivity/weighted fits can be preregistered.

### Risk Assessment
**High** — Clamped dark-site residuals and double-counted scatter directly distort the `measuredScatter` floor used to set `14-13` preregistered adoption targets and `14-14` fitting.

---

## 14-10

### Summary
Upgrades `lib/features/data_layer/repositories/cached_zone_repository.dart` to release-keyed storage (`zone_<release>_<hex>`), persists `zone_active_release` / `zone_previous_release` in Hive `prefs` (`lib/hive/hive.dart:14`), adopts new releases only after valid schema-2 responses, adds bounded `pruneReleases`, WR-01 persistence backoff, and proves saved-metadata invariance in `test/features/data_layer/zone_release_rehearsal_test.dart` (planned).

### Strengths
- **Proven resilience patterns**: Reuses serial write queue (`_serial`), single-entry corrupt deletion, bounded pruning, and WR-01 persistence-failure backoff verified in `lib/features/dashboard/data/repositories/cached_air_quality_repository.dart:134-188,360-380`.
- **Metadata invariance proof**: `zone_release_rehearsal_test.dart` explicitly snapshots SQLite `user_locations.db`, Hive `locations`, GetStorage, and unrelated `prefs` keys across activate, interrupted prune, storage-full, corrupt response, and rollback (`D-15b`, `D-15c`).

### Concerns
- **HIGH — `outsideCoverage` falls back to stale Zone 1**: `14-10:3010` states *"On any failure, serve the newest compatible fallback for the cell (active stale, then previous, then legacy) as `Availability.stale`"*. Because `lib/features/data_layer/repositories/cached_zone_repository.dart:107-115` catches all `Exception`s into stale fallback, an `outsideCoverage` answer (e.g., McMurdo or Svalbard, which previously stored fake implicit Zone 1 under `zone_explicit_v1_<hex>`) would **keep serving stale Zone 1** instead of `Availability.missingCoverage`! `outsideCoverage` is a valid coverage boundary, not a transient failure, and must bypass fallback.
- **HIGH — Legacy key pruning & upgraded-user active discovery**: When `zone_active_release` is initially null on an upgraded device, `zone_explicit_v1_<hex>` entries must NEVER satisfy `_load` as "fresh active" (which would stall migration for 365 days). Also, `pruneReleases` checks keys of releases other than `active` and `previous`, but legacy keys use `zone_explicit_v1_<hex>` (not `zone_legacy-unversioned_<hex>`), so `pruneReleases` needs explicit prefix matching so `zone_explicit_v1_*` is retained while `previous == 'legacy-unversioned'` and pruned once `previous` advances.
- **MEDIUM — Legacy test & mock updates**: `test/features/data_layer/repositories/cached_zone_repository_test.dart:56` puts `'zone_64'` (unprefixed) and lines 32–134 mock `getZoneData` instead of `getReleaseZone`; `smart_launch_controller_test.mocks.dart` and provider overrides will need regeneration/updates when `prefsBox` becomes required.

### Suggestions
- Handle `ZoneUnavailable(ZoneFailureReason.outsideCoverage)` explicitly before the fallback `catch`, returning `DataEnvelope(availability: Availability.missingCoverage, reason: FailureReason.unsupportedRequest)` (and optionally deleting any legacy `zone_explicit_v1_<hex>` entry for that out-of-coverage cell).
- Explicitly map `zone_explicit_v1_` keys to `legacy-unversioned` inside `pruneReleases` and keep `zone_explicit_v1_` strictly as fallback when `active == null`.

### Risk Assessment
**Medium-High** — `outsideCoverage` falling back to cached legacy Zone 1 is a subtle correctness bug for polar cells that violates `D-13`.

---

## 14-11

### Summary
Renames `LightPollution.brightnessRatio` → `radiance`, adds `artificialRatio` (`r`), `zoneRelease`, and `implicit` (`lib/features/dashboard/domain/entities/light_pollution.dart`), centralizes ratio selection per release in `LightPollutionRepository.artificialRatioFor` (`lib/features/dashboard/data/repositories/light_pollution_repository.dart`), updates `SkyVerdictCalculator.compute` (`lib/features/dashboard/domain/logic/sky_verdict.dart:99-111`) to take `required double rArt`, and bumps `sky-verdict-3` → `sky-verdict-4` (`lib/features/dashboard/presentation/providers/sky_verdict_provider.dart:41`).

### Strengths
- **Closes Pitfall 6 cleanly**: Prevents the zone card (`visibilityIndex`) and sky verdict (`rArt`) from diverging on calibrated releases, while keeping legacy results bit-identical (`SkyVerdictCalculator.compute` receives `legacyRatioFromRadiance` via `artificialRatioFor` when `release` is null or `legacy-unversioned`).
- **Cache-key busting**: Changing `sky-verdict-3` to `sky-verdict-4` guarantees stale verdicts computed under the legacy path are never reused.

### Concerns
- **HIGH — Missing non-dashboard callers in `files_modified` and `<verify>`**: `rg` across `test/` shows `LightPollution(..., brightnessRatio: ...)` is constructed in `test/features/forecast/presentation/forecast_screen_test.dart:62` and `test/features/forecast/data/forecast_envelope_test.dart:76` (in addition to `home_sky_hero_test.dart:52`, `visibility_mini_card_test.dart:14`, `home_screen_test.dart:332`, `visibility_context_error_test.dart:30`, `input_recovery_provider_test.dart:260`, `visibility_race_test.dart:17`, and `atmospherics_sheet_test.dart:120`). Because `14-11`'s `<verify>` runs only `flutter test --no-pub test/features/dashboard` (`line 3239`) and `flutter analyze lib/features/dashboard test/features/dashboard` (`line 3241`), compilation failures in `test/features/forecast/` will go undetected in `14-11`.
- **MEDIUM — `DataEnvelope.map` cannot convert available payload to failed envelope**: `light_pollution_repository.dart:47` uses `zone.map(...)` (`lib/core/data/data_envelope.dart:96-102`), which preserves `zone.availability` and `zone.reason`. Returning `Availability.unavailable` with `FailureReason.malformedResponse` when `artificialRatioFor` returns `null` requires unwrapping `zone` explicitly instead of calling `zone.map`.

### Suggestions
- Add `test/features/forecast/presentation/forecast_screen_test.dart` and `test/features/forecast/data/forecast_envelope_test.dart` (plus all dashboard widget/provider tests constructing `LightPollution`) to `14-11` `files_modified` and expand `<verify>` to run `flutter test --no-pub test/features/dashboard test/features/forecast test/navigation`.
- Replace `zone.map` in `light_pollution_repository.dart` with an explicit check of `zone.payload`, `artificialRatioFor`, and `mpsas`.

### Risk Assessment
**Medium** — Straightforward refactor, but omitted forecast test files in `<verify>` will cause silent compile breaks until `14-20`.

---

## 14-12

### Summary
Validates R2 serving against D1 on a deterministic, bounded stratified sample (`~225` cells across Zones 1–9, 20 absent inside coverage, 5 outside coverage; `≤500` Worker requests, `≤226` Class B reads, zero `/health`/`/stats` calls), verifies `zones.db` SHA-256 (`09cb4d99...`) via one full R2 GET to record `r2Etag`, and switches `LEGACY_BACKEND` from `"d1"` to `"r2"` in `cloudflare/wrangler.toml` only on an identical verdict.

### Strengths
- **Strict budget & route guards**: Refuses without `--confirm`, enforces `--max-requests 500`, includes a source-scan test forbidding `/health` or `/stats` URLs (`T-14-25`), and records the pre-deploy Worker version ID for `wrangler rollback`.
- **Full-object ETag pinning before cutover**: Verifies size and SHA-256 of the existing R2 `zones.db` object against `legacy-unversioned.json` before trusting its ETag (`D-14`).

### Concerns
- **HIGH — `halfway` rounding verdict ambiguity & legacy `worker.js` dependency**: `14-12:3389` separates float32-vs-REAL rounding half-way differences into their own `halfway` list, while `14-12:3453` switches `LEGACY_BACKEND = "r2"` only if `verdict == "identical"` — without specifying whether non-empty `halfway` counts as `identical` or `different` (recall `zones.db` stores `<f4` and D1 holds `REAL`, so exact 0.005 half-way rounding in SQLite vs JS `Math.round(x * 100) / 100` is plausible). Also, if `14-07` changes how `validateCell`/`inCoverage` applies to D1 vs R2 on outside-coverage cells, `compare` will fail on the 5 outside-coverage cells unless both backends share the exact same `inCoverage` logic.
- **MEDIUM — Streaming memory/disk during `verify-object`**: With ~21 GiB free disk (and shrinking before `14-18` deletes SQL chunks), `verify-object` must stream the 750 MB R2 `GetObject` body in chunks directly into `hashlib.sha256()` without buffering or writing a copy to disk.

### Suggestions
- Define explicitly in `14-12` how `halfway` items affect `verdict` (e.g., `identical` if `mismatches == []` and every `halfway` diff is `<= 0.01`, logged for transparency) and verify `handleZoneLookup` runs `inCoverage` identically on both `d1` and `r2` branches in `14-07`.
- Specify streaming chunked read (`iter_chunks(1 << 20)`) in `verify-object`.

### Risk Assessment
**Medium** — Production cost is well bounded; clarifying the `halfway` rule and `14-07` D1 coverage alignment avoids false blocks.

---

## 14-13

### Summary
Drafts `docs/data/zones/preregistration.json` (planned) from `legacy-baseline.json` (`targets` no tighter than `measuredScatter`, margin proposal `max(0.05 mag, 10% of legacy RMSE)`, LORO-CV over `regions.json`, candidate kernel family, D-06 variants, and failure-tag rules), obtains owner approval, and commits the file alone before any candidate fit runs (`D-03b`).

### Strengths
- **Anti-p-hacking enforcement**: Standalone commit + `require_committed_prereg()` (`git diff --quiet HEAD` + `git log -1`) mechanically prevents post-hoc tuning of thresholds, regions, or model family (`T-14-28`).
- **Scatter floor enforcement**: `validate_prereg()` rejects any `rmse` target tighter than `legacy-baseline.json` `measuredScatter` (`D-03`).

### Concerns
- **HIGH — Collinear (`k * F`) non-identifiability in the preregistered model**: `14-13:3603` specifies fitting **both `k` and `F`** in `L_art = k * sum K(d) S(d)` where `K = F exp(-d/L) / (1 + (d/d0)^beta)`. Since `k` and `F` only appear as the product `k * F`, the model is **mathematically overparameterized / unidentifiable** (`k -> c*k, F -> F/c` gives identical brightness). `scipy.optimize.least_squares` will fail to uniquely recover parameters in `14-14` (`14-14:3845` synthetic parameter-recovery test will fail on `k` and `F` individually!).
- **MEDIUM — No same-station reference-map benchmark protocol**: Despite `D-02` designating Falchi 2016 and Lorenz as comparison references, `preregistration.json` plans no same-station benchmark of candidate vs legacy vs Falchi/Lorenz (or an explicit statement that reference-map rasters are not locally held/licensed for station extraction, leaving only Falchi's published global `σ = 0.15` anchor).
- **MEDIUM — Nested D-06 variant selection & incomplete failure-tag rules**: Allowing each training fold to choose `rmax` (`80 vs 195 km`) and self-scatter weight independently means pooled out-of-fold predictions may mix two different physical radii; also, only one example failure-tag rule (`lat > 55°` → aurora/polar noise) is stated, whereas deterministic tagging in `14-14` and `14-16` needs explicit, ordered thresholds for every tag (`equatorial cloud`, `snow`, `altitude`, `local lighting`, `coordinate placement`).

### Suggestions
- Fix `F = 1.0` (absorbing amplitude entirely into `k`, or fix `k` and fit `F`) before committing `preregistration.json`.
- Fix all failure-tag classification rules deterministically in `preregistration.json`, and state explicitly whether any external reference-map benchmark is excluded due to lack of local licensed rasters.

### Risk Assessment
**High** — Committing a collinear `k * F` parameterization into an immutable `D-03b` preregistration would force a preregistration restart (`v2`) in `14-14`.

---

## 14-14

### Summary
Prepares a tiled DEFLATE GeoTIFF under `data/zones/vnl/`, computes per-station geodesic annulus radiance profiles out to 300 km (`scripts/zone_profiles.py`, planned), executes LORO-CV kernel fitting (`scipy.optimize.least_squares`) and D-06 tests (`scripts/calibrate_zones.py`, planned), and outputs `docs/data/zones/calibration-report.json` with a mechanical adoption verdict (`calibrated` vs `legacy-ladder` fallback).

### Strengths
- **Fast, exact-distance fitting**: Precomputing geodesic annulus sums (`Pattern 2`) decouples raster geometry from optimization, making multi-fold nonlinear fitting take seconds instead of hours and cleanly isolating `rmax`, latitude distortion, and inner-annulus self-scatter (`D-06`).
- **Strict fold hygiene & honest fallback**: Evaluates variant selection strictly inside training folds (`T-14-30`) and commits to publishing a failed adoption transparently (`D-04`).

### Concerns
- **HIGH — Propagated `k * F` collinearity & clamped dark-residual bias**: Inherits the non-identifiable `k * F` parameterization from `14-13` (breaking synthetic parameter recovery) and the clamped `rMeas >= 0` residual truncation from `14-09` (biasing fits in dark bands).
- **HIGH — Potential >1% physics mismatch vs `14-15` strip `oaconvolve`**: `zone_profiles.py` integrates pixel area-weighted radiance in true geodesic annuli at the H3 cell centre, whereas `14-15` (`build_zone_release.py`) convolves a rectangular grid per latitude strip using a single strip `cos(lat)` and bilinearly interpolates to H3 centres. Because near-field (`d < 2 km`) kernel weights are steepest (`docs/skyglow_propagation.md:41-48`), coarse inner annuli or strip `cos(lat)` mismatch can easily break `14-15`'s `< 1%` equivalence gate (`line 4007`).
- **MEDIUM — Disk pressure from tiled DEFLATE GeoTIFF**: Converting `VNL NPP 2024 Global Masked Data.tif.gz` (`86401 × 33601` float32 = 11.6 GB uncompressed) to tiled DEFLATE takes ~1.5–3 GB on top of existing `zones.db` (750 MB), `zones_accumulator.db` (1.31 GB), and `zones_part*.sql` (1.5 GB) against ~21 GiB free disk (`Pitfall 10`).

### Suggestions
- Ensure `zone_profiles.py`'s inner annuli match the native 15" pixel grid (`~0.46 km`) and explicitly define the `d = 0` self-pixel radius/weight identically to `build_zone_release.py`.
- Print tiled GeoTIFF byte size and remaining free disk at the end of Task 1, and delete `zones_accumulator.db` (or old intermediates if owner approves) if free space approaches 12 GiB before `14-15`.

### Risk Assessment
**High** — Fixing `k * F` collinearity, dark-residual clamping, and inner-annulus parity with `14-15` is required before trusting the calibration verdict.

---

## 14-15

### Summary
Builds the global `ASTR` v2 release (`scripts/build_zone_release.py`, planned) from the pinned VNL raster using the adopted chain (`calibrated` or `legacy-ladder`), evaluates `r` at H3 resolution-8 cell centres via strip `oaconvolve`, `h3.cell_to_latlng`, and `h3.grid_disk` dilation, runs `check_release` (`test_zone_release.py --release`), and writes the manifest and Worker bundle (`index.bin`, `crc.bin`, `release.json`).

### Strengths
- **Eliminates legacy holes & `MAX()` ratchet**: Replacing `apply_skyglow.py:126-215`'s SQLite `MAX()` accumulator and pixel-centre assignment with cell-centre evaluation + `grid_disk(cell, 1)` dilation directly eliminates the ~15,000 surrounded holes inside lit regions (`Pitfall 2`) and enforces `latMin..latMax` bounds (`D-13`).
- **Automated structural integrity checks**: `check_release` verifies file size, strict key order, coverage bounds, boundary closure, and absence of 5-stored-neighbour holes (`r >= 0.64`).

### Concerns (Critical — Owner Priority #2)
- **HIGH — Not parallel**: `14-15:4013,4046` describes sequential strip convolution and global cell dilation ("may take hours") with **no multiprocessing architecture** (`ProcessPoolExecutor`, worker count, per-worker `GDAL_CACHEMAX`, bounded memory per worker). At 37.5M–75M H3 cells (`cell_to_latlng`, bilinear interpolation, `grid_disk`), single-threaded Python will bottleneck for hours.
- **HIGH — Not restartable end-to-end & excessive RAM/disk risk**: Writing raw float32 strip `.npy` fields (`14-15:4013`) only checkpoints convolution—**not** cell evaluation/dilation or sorting—and lacks atomic write-then-rename (`.tmp` → `os.replace`) + per-strip integrity sentinels, so a crash mid-strip corrupts resume, and a crash during cell dilation/sorting loses hours of work. Worse, retaining all full-grid float32 strip `.npy` files simultaneously requires `86401 × 33601 × 4 ≈ 11.6 GB` on disk (exhausting the 12 GiB free-disk precondition alongside the tiled TIF + legacy artifacts!), and holding 40–75M cells in a Python `set`/`dict` + `np.argsort` inside `write_release` risks 8–15+ GB RAM pressure.
- **HIGH — No deterministic merge across strip boundaries**: Latitude strips overlap by the kernel radius (`195 km`), and H3 resolution-8 cells + `grid_disk(cell, 1)` dilations cross strip borders. Plan `14-15` specifies **no canonical cell-ownership rule** and **no deterministic external merge sort**. Without assigning each candidate H3 cell to one canonical strip (e.g., `owner_strip(cell_lat)` inside the strip's non-overlapping core `[lat_lo, lat_hi)`) and merging sorted per-strip binary shards via deterministic k-way merge (with strict assertion of zero duplicate keys across shards, or deterministic deduplication), parallel/resumed builds are not guaranteed bit-reproducible.
- **HIGH — High-latitude `cos(lat_strip)` kernel error (>1%)**: At `70°–75° N` over a `195 km` radius (`±1.75°` latitude), `cos(lat)` changes by ~18% across a single kernel footprint. Using one `cos(lat_strip)` per tall strip will violate the `< 1%` agreement requirement against `zone_profiles.py` (`14-15:4007`).
- **MEDIUM — Seeding & boundary false-failures**: Seeding only from pixels above the raster floor (`VNL > 0`) could miss disconnected outer skyglow pockets; seeding from `r_field >= 0.25` on the convolved strip is both safer and cheap. Also, `check_release` (`14-15:4015`) must skip cells outside `[-65, 75]` when checking for 5-stored-neighbour holes, or boundary cells at `75° N` / `-65° S` will false-fail. Additionally, the `legacy-ladder` fallback recipe (`14-15:4008,4013`) must specify whether it replicates `apply_skyglow.py`'s `DOWNSAMPLE=12` nearest-neighbor scatter or evaluates full-res `oaconvolve`.

### Suggestions
- **Redesign `build_zone_release.py` around parallel, restartable, canonical strip shards + external k-way merge**:
  1. Partition `[-65°, 75°]` into narrow canonical latitude strips (e.g. `0.5°`–`1.0°` height, `120–240` rows, bounding `cos(lat)` distortion at `75° N` below ~1%) plus `rmax` overlap rows read-only from the tiled GeoTIFF.
  2. Run strips in a `ProcessPoolExecutor` (`--workers N`, `GDAL_CACHEMAX` capped per worker). Each strip computes its field, seeds from `r_field >= 0.25` + lit pixels, dilates with `grid_disk(1)`, keeps **only** cells whose `cell_to_latlng` centre falls in its **canonical non-overlapping `[lat_lo, lat_hi)`** band and `[-65, 75]` with `r >= 0.32`, sorts them by `h3`, atomically writes `strip_XXXX.rec.npy` + `strip_XXXX.ok` (count + SHA-256), and immediately frees/discards the float32 raster strip (saving ~11 GB disk!).
  3. Re-running with `--resume` verifies `.ok` sentinels and skips completed strips; a final deterministic `heapq.merge` (or chunked k-way merge) over the sorted strip shards streams `ASTR` v2 directly to disk with O(strips) RAM and verifies strictly increasing `h3` (zero overlap duplicates by canonical ownership).

### Risk Assessment
**High** — Without parallel strip-to-shard processing, atomic checkpoints, canonical ownership, and external merge, the full build risks OOM, disk exhaustion, multi-hour restarts, and boundary non-determinism.

---

## 14-16

### Summary
Rewrites `scripts/validate_zones_db.py` around `zone_release_format`, rechecks all 25 reference locations (`reference-locations.json`) against both the new release and legacy `zones.db` using kept `ground-treated.csv` measurements within a fixed match radius (`docs/data/zones/recheck-25.json`, planned), resolves the three historical failures (`D-08`), and reports `accuracy` separately from cross-language `parity` (`D-09`).

### Strengths
- **Eliminates circularity & clarifies parity**: Separates `measured`, `atlas-only`, and `no-data` rows (`D-07`), locks deterministic ordering/tie-breaking (`14-16:4127`), and states explicitly that Python/Dart/TS vector agreement is parity, not accuracy (`D-09`).
- **Closes `D-08` failures transparently**: Links Reykjavik, Singapore, and Ushuaia to `failure-investigation.json` and classifies McMurdo as `no-data`.

### Concerns
- **MEDIUM — Low `measured` city count at 2 km radius**: Many of the 25 fixed locations (Death Valley, Atacama, Namib, Sahara, Gobi, Outback, McMurdo, Nuuk, Ushuaia, Anchorage) are unlikely to have a 2023–2025 kept GaN SQM reading within 2 km of the exact landmark, so `measured` accuracy may rest on only a handful of cities. (Acceptable under `D-07`, provided the `recheck-25.json` summary clearly points readers to `calibration-report.json` for full-sample accuracy.)
- **MEDIUM — Website parity command gap**: `14-16:4225` lists `(cd website && npx tsc --noEmit) plus the vector assertion module used by the website build`. Note `website/src/lib/sky-vectors.ts` (`assertAstrVectors`) is only executed when Next.js renders pages during `npm run build` (not by `tsc --noEmit`!).

### Suggestions
- Name the exact command that executes `website/src/lib/sky-vectors.ts` (`cd website && npm run build`, or a `node`/`tsx` one-liner) in `14-16` Task 2.
- If `14-09` switches to uncensored `SQM_pred - SQM_meas` residuals, report both zone match and magnitude RMSE consistently in `recheck-25.json`.

### Risk Assessment
**Low-Medium** — Well-scoped verification script; main care is executing the real TypeScript vector assertions and clearly framing small-N city coverage.

---

## 14-17

### Summary
Extends `scripts/upload_to_r2.py` with `--release-id` and post-upload SHA-256/size verification, creates a capped, fail-closed rehearsal runner (`scripts/zone_release_rehearsal.py`, planned), and—subject to owner approval—uploads the new release, activates `ACTIVE_RELEASE`, rehearses flip-back to `legacy-unversioned` and flip-forward (`≤150` Worker requests, `≤122` Class B, `≤3` deploys), and records `docs/data/zones/rehearsal.json`.

### Strengths
- **Verified immutable activation**: Never sets `r2Etag` or registers the release in `cloudflare/releases/index.js` until R2 size and full SHA-256 match the manifest (`T-14-35`).
- **Dual-release bundling**: Keeping `legacy-unversioned` bundled makes rollback an instant pointer deploy without relying on Cloudflare's 100-version / 30-day deployment history (`Pitfall 8`).

### Concerns
- **HIGH — Live user churn & config drift during 3-deploy rehearsal**: Deploying forward (`zr-...`) → back (`legacy-unversioned`) → forward (`zr-...`) exposes live apps to two active-release transitions in minutes (`Pitfall 12`), triggering 409 rediscoveries and mixing `zr-...` (higher trust) / `legacy-unversioned` cache entries on active devices. Also, using `npx wrangler deploy --var ACTIVE_RELEASE:<id>` leaves `cloudflare/wrangler.toml` out of sync with live until the final edit, so an aborted rehearsal could leave `wrangler.toml` pointing at the wrong release.
- **MEDIUM — Aborted multipart upload storage leak**: `scripts/upload_to_r2.py:99-125` uses `boto3` multipart upload without calling `abort_multipart_upload` on failure; interrupted 64 MiB multipart uploads retain unbilled/orphaned parts against the 10 GB R2 free storage limit unless explicitly aborted or covered by an R2 bucket lifecycle abort rule.
- **MEDIUM — Pre-deploy bundle size check**: Must confirm `wrangler deploy --dry-run` with BOTH releases registered stays under the 3 MiB Workers Free compressed limit before starting production deploys.

### Suggestions
- Update `cloudflare/wrangler.toml` `ACTIVE_RELEASE` before each deploy (or pass `--var` only in rehearsal and immediately sync `wrangler.toml` on any abort) and add `abort_multipart_upload` cleanup on failure in `upload_to_r2.py`.
- Keep the rehearsal window brief in a quiet hour and gate registration on `wrangler deploy --dry-run` compressed size `< 3 MiB`.

### Risk Assessment
**Medium-High** — Touches live production R2/Worker; strong dry-run tests and caps mitigate cost, while multipart cleanup and pointer sync prevent messy failure states.

---

## 14-18

### Summary
Retires Cloudflare D1 (`D-13a`): removes `LEGACY_BACKEND`, `env.DB`, and `toSigned64` from `cloudflare/worker.js`, removes the `d1_databases` binding from `cloudflare/wrangler.toml`, deletes `scripts/export_zones_to_sql.py` and `scripts/setup_d1.sh`, deploys and verifies with `≤10` lookups (`docs/data/zones/d1-retirement.json`, planned), and executes the owner's irreversible decision on deleting `astr-zones-db`.

### Strengths
- **Safe sequencing & irreversible gate**: Keeps D1 intact until `14-12` and `14-17` pass (`Pitfall 8`), warns the owner that `delete-now` blocks rollbacks to pre-retirement Worker versions, and verifies R2-only serving in `≤10` requests.

### Concerns
- **HIGH — Intentional temporary website check breakage**: Removing `toSigned64` from `cloudflare/worker.js` and deleting `scripts/export_zones_to_sql.py` breaks `website/content/light-pollution.mdx:137,150` (`<SourceExcerpt ... symbols={["handleZoneLookup", "toSigned64"]} />`) until `14-20` updates the page and syncs `content/source/`. Plan `14-18` should explicitly note that the website check stays red between `14-18` and `14-20`.
- **MEDIUM — Leftover `zones_accumulator.db` & stale script references**: `14-18:4638` deletes `zones_part*.sql` and `zones_meta.sql` under `delete-now`, but overlooks the 1.31 GB `zones_accumulator.db` (`Research Runtime State Inventory`) and active references to `setup_d1.sh` / `export_zones_to_sql.py` in `scripts/README.md` (deferred to `14-19`) and `scripts/run_etl_loop.sh`.

### Suggestions
- Include `zones_accumulator.db` in the optional post-retirement disk cleanup list (once `legacy-unversioned` and the new release are verified in R2).
- Verify `cloudflare/worker.test.js` retains every legacy-shape assertion (found, implicit Zone 1, outside coverage) against the R2 mock after D1 mocks are removed.

### Risk Assessment
**Medium** — Irreversible database deletion is properly owner-gated; temporary website excerpt breakage until `14-20` is manageable if tracked explicitly.

---

## 14-19

### Summary
Updates repository documentation (`docs/astr_zone_scale.md`, `docs/skyglow_propagation.md`, `docs/runtime-contracts.md`, `docs/cloudflare_d1_setup.md`, `NOTICE`, `scripts/README.md`) to match the built release, preregistration, calibration/recheck evidence, R2 serving/rollback workflow, and source attributions, enforced by `scripts/test_zone_docs_consistency.py` (planned).

### Strengths
- **Automated docs-to-artifacts coupling**: `test_zone_docs_consistency.py` enforces agreement on `ACTIVE_RELEASE`, all schema-2 field names/reason codes, and `NOTICE` credits (`D-02`, `D-16`), preventing silent doc drift.
- **Preserves URLs**: Retains `docs/cloudflare_d1_setup.md`'s filename while rewriting it as the R2 release guide.

### Concerns
- **MEDIUM — VNL 2024 licence & legacy NASA docs**: `NOTICE:18-19` still states the VNL 2024 composite licence is *"to be confirmed against EOG's licence document"*; `14-19` must either verify and cite EOG's exact licence terms or preserve the explicit unverified marker. Also, `scripts/README.md:18-51` currently documents obsolete NASA VNP46A2 HDF5 scripts (`generate_h3_db_v2.py`); appending a zone-pipeline section without archiving/replacing the obsolete overview leaves conflicting instructions.
- **LOW — Scope of `test_zone_docs_consistency.py`**: Checking `docs/astr_zone_scale.md` and `docs/skyglow_propagation.md` (e.g., adopted `modelVersion` and `preregistrationCommit`) in addition to `docs/runtime-contracts.md` and `docs/cloudflare_d1_setup.md` closes the full `D-16` loop.

### Suggestions
- Rewrite `scripts/README.md`'s top overview to match the actual VNL R2 release pipeline rather than appending to legacy HDF5 instructions.
- Add `docs/astr_zone_scale.md` active-release/model assertions to `test_zone_docs_consistency.py`.

### Risk Assessment
**Low** — Documentation and consistency test plan; low technical risk with high governance value.

---

## 14-20

### Summary
Updates `website/content/{zone-scale,light-pollution,offline}.mdx` per `website/AGENTS.md`, adds provenance-tagged `website/content/data/zone-calibration.json` and `zone-recheck-25.json` (preserving historical `validation-25.json` and `zone-impact.json` byte-for-byte), adds table components and `check-docs.mjs` assertions, syncs `website/content/source/` via `sync-source.mjs`, runs the full website verification sequence (`tsc`, `lint`, `build`, `build:turbo`, `check`, `check -- --http prod`), and records the phase-wide Python/Vitest/Flutter evidence run in `14-VALIDATION.md`.

### Strengths
- **Strict adherence to `website/AGENTS.md`**: Keeps `validation-25.json` (`25` rows, `22` matches) and `zone-impact.json` (`37,528,537` records, `13.6%`) untouched (`website/scripts/check-docs.mjs:823-830`), appends only new assertions to `check-docs.mjs`, keeps website and app commits separate, and removes `isExpired`/`toSigned64`/`export_zones_to_sql.py` drift.
- **Truthful evidence gate**: Task 3 executes and records actual test/analysis counts across all three stacks into `14-VALIDATION.md`.

### Concerns
- **HIGH — Pre-existing uncommitted `website/` changes & `check-docs.mjs` excerpt preservation**: Project Context (`line 95`) warns that `website/` has extensive pre-existing uncommitted documentation/component changes; staging or `sync-source.mjs` must preserve them carefully. Additionally, `website/scripts/check-docs.mjs:920` hard-asserts `html.includes("create_scatter_kernel") && html.includes("handleZoneLookup")` on `/light-pollution`, and `836-837` checks `apply_skyglow.py` constants (`SCATTER_FRACTION === 0.12 && MAX_RADIUS_KM === 80`). `light-pollution.mdx` must retain `create_scatter_kernel` (labelled as historical legacy kernel) alongside `build_zone_release.py` so existing `check-docs.mjs` checks stay green without editing existing assertions.
- **HIGH — `flutter analyze` and `flutter test` coverage of `forecast`**: `14-20:5055` scopes `flutter analyze` to `lib/features/{data_layer,dashboard,splash}` and `test/features/{data_layer,dashboard,splash}`, omitting `test/features/forecast` (which constructs `LightPollution` modified in `14-11`), though full `flutter test --no-pub` will catch runtime/compile errors.
- **MEDIUM — Visual `<human-check>` inside an `autonomous: true` plan**: Task 2 includes a `<human-check>` to inspect `/zone-scale`, `/light-pollution`, and `/offline` at desktop and narrow widths (`website/AGENTS.md:198`), yet `14-20` is marked `autonomous: true`. Clarify whether the executor runs headless Chrome screenshot inspection or pauses for the owner.

### Suggestions
- Check `git status website/` before Task 1 and preserve unrelated uncommitted edits (`git add <explicit paths>`).
- Keep `scripts/apply_skyglow.py`'s `create_scatter_kernel` excerpt on `light-pollution.mdx` (labelled historical) so `website/scripts/check-docs.mjs:920` passes without altering existing assertions, and add `test/features/forecast` to Task 3's `flutter analyze` path list.
- Run headless Chrome captures at desktop (e.g. `1440px`) and narrow (`500px`) widths during Task 2 verification per `website/AGENTS.md:198`.

### Risk Assessment
**Medium** — High integration surface across `check-docs.mjs`, `manifest.json`, and pre-existing `website/` working-tree edits, but well sequenced after `14-19`.

---

## Overall Assessment

Phase 14 is unusually thorough in operational safety (tracer-first `14-01`, R2 billing measurement `14-02`, pre-registration commit guard `14-13`, Hive binary migration proof `14-08`, and saved-metadata invariance rehearsal `14-10`). However, **execution should not start until the scientific modeling/sampling issues and the build-pipeline scalability/determinism gaps below are resolved.**

### 1. Scientific Grounding Assessment (Priority 1)
- **Scale vs published references & Astr choices**: `docs/astr_zone_scale.md:19-64` and `14-03` appropriately separate the physical ratio definition ($r = L_{\text{art}} / 174\ \mu\text{cd/m}^2$ against $22.0\ \text{mag/arcsec}^2$) and Falchi et al. (2016) *Sci. Adv.* 2:e1600377 legend boundaries (`0.32..41`) from Astr-specific choices (merging Falchi's 6 darkest classes `< 0.32` into Zone 1, 9 zones, lower-inclusive edges, exact `0.32 * 2^k` vs Falchi's rounded `10.2, 20.5, 41`), and rightly exclude Bortle (2001) as a quantitative definition. **Gap:** Neither `14-03` nor `14-19` documents how the **Lorenz atlas** (used for Phase 2 expectations in `scripts/validate_zones_db.py:7-8` and `website/content/data/validation-25.json:2`) and **LightPollutionMap** (which displays both Falchi's *World Atlas 2015* modeled sky-brightness layer and raw *VIIRS* radiance layers) relate to Astr's scale and satellite-to-ground model. Also, `website/AGENTS.md:174` ("must not reopen" the doubling ladder) and `website/content/zone-scale.mdx:78-80` remain out of step until `14-20`.
- **Empirical accuracy vs scale definition**: Binding `astr_zone.EDGES` in `14-03` validates only the scale boundaries; empirical accuracy of the satellite-to-ground conversion ($R_{\text{VIIRS}} \mapsto L_{\text{art}}$) rests on `14-04`, `14-06`, `14-09`, `14-13`, and `14-14`. Here three defects compromise the validation design:
  1. **Censored dark-site residuals (`14-09`, `14-14`)**: Flooring `r_measured` at `0` (`SQM >= SQMnat` → `22.0`) before computing magnitude residuals (`Research Pattern 2`, `14-09:2702,2847`) truncates half the natural-sky noise distribution, biasing dark-band residuals downward and artificially shrinking `measuredScatter`. Fit and evaluate in uncensored total-brightness magnitudes (`SQM_pred - SQM_meas`) instead.
  2. **Collinear `k * F` parameters (`14-13`, `14-14`)**: Fitting both `k` and `F` in `k * F * exp(-d/L) / (1 + (d/d0)^beta)` (`14-13:3603`) is mathematically unidentifiable and will break parameter recovery in `14-14`. Fix `F = 1.0`.
  3. **Double-counted natural scatter & unweighted handheld stations (`14-09`)**: Combining multi-night within-station spread with `sigmaNat` double-counts natural variation; weighting a single uncalibrated handheld GaN reading equal to a multi-night station lets noisy points dominate; and Kyba (2015) `~21.6` `NATURAL_SQM_BASE` / Krisciunas (2007) V-band `AIRGLOW_SLOPE` remain unverified in the SQM passband.
- **Station sample feasibility & same-station benchmark**: Defaulting to 2023–2025 GaN handheld SQM readings (`gan-sqm`, `14-04`) without GaN-MN licence/coordinates, then filtering by Sun, Moon, cloud, galactic latitude (`|b| >= 20°`), and potentially `AOD550 <= 0.05` (`14-06`, `D-18 option-a`, fetched from an unverified 2023–2025 Open-Meteo CAMS historical archive), is likely to yield a very small, Europe/North-America-skewed sample with empty/unvalidatable dark bands (`1–3`) and few regions. Furthermore, **no plan includes a same-station benchmark against Falchi 2016 or Lorenz** on the frozen station set (even though `D-02` permits them as comparison references, or requires explaining why local licensed rasters are unavailable to query).

### 2. Build Parallelism, Restartability, and Deterministic Merge Assessment (Priority 2)
- **Current Plan `14-15` (`build_zone_release.py`) does NOT guarantee parallel, restartable creation or a deterministic merge at 37.5M–75M+ record scale.**
  - **Not parallel**: No worker pool (`ProcessPoolExecutor`), worker count, or per-worker memory/GDAL-cache budget is specified for multi-hour strip processing (`14-15:4013,4046`).
  - **Not restartable**: Writing strip `.npy` grids lacks atomic temp-file + sentinel checksums, and H3 cell evaluation, `grid_disk` dilation, sorting, and `write_release` appear to run in-memory after strip convolution—losing hours of work on crash and risking >10 GB RAM spikes.
  - **No deterministic merge & disk overflow**: Retaining full-grid float32 strip `.npy` files needs ~11.6 GB (exceeding the 12 GiB free-disk precondition alongside the tiled VNL TIF and `zones.db`/`zones_accumulator.db`/`zones_part*.sql`), and `14-15` defines no canonical strip-ownership rule for cells straddling strip boundaries or during `grid_disk` dilation, nor an external k-way merge sort over sorted shards.
  - **High-latitude physics drift**: Single `cos(lat_strip)` kernel scaling across tall strips at `70°–75° N` with a `195 km` radius can diverge by >1% from `zone_profiles.py` geodesic annuli (`14-15:4007`).

### 3. Required Changes Before Execution
1. **Fix `14-15` (`build_zone_release.py`) architecture**: Switch to narrow canonical latitude strips (`0.5°–1.0°`) run in parallel (`ProcessPoolExecutor`), where each strip evaluates and dilates candidate cells (`r_field >= 0.25` + lit seeds), retains **only** cells whose `cell_to_latlng` centre lies in its canonical non-overlapping `[lat_lo, lat_hi)` band (`[-65, 75]`, `r >= 0.32`), atomically writes a sorted `.rec.npy` shard + `.ok` sentinel, immediately discards its float32 field array, supports `--resume`, and finishes with a streaming deterministic k-way merge (`heapq.merge`) into `ASTR` v2. Exclude out-of-coverage cells from the 5-neighbour hole check, and define the exact `legacy-ladder` field recipe.
2. **Fix calibration math (`14-09`, `14-13`, `14-14`)**: Eliminate `r_measured >= 0` clamping from residual/scatter evaluation (use uncensored `SQM_pred - SQM_meas`); fix `F = 1.0` in `preregistration.json` to remove `k * F` collinearity; avoid double-counting `sigmaNat` in `measuredScatter`; align `zone_profiles.py` inner-annulus/self-pixel discretization with `build_zone_release.py`; and add a same-station reference-map comparison plan (or explicitly document its unavailability under `D-02`).
3. **Resolve `14-07` Worker legacy-test contradiction**: Reconcile res-8 `validateCell` on the legacy `/zone/{h3}` route and metadata-only `/health` & `/stats` against `cloudflare/worker.test.js:68-128,206-218` (which currently uses res-10 `8a2a1072b59ffff` and short hexes and asserts SQL on all routes). Enforce `BigInt` key search and ETag normalization in `14-01`.
4. **Fix `14-10` `outsideCoverage` fallback & `14-11` forecast test scope**: Prevent `ZoneUnavailable(outsideCoverage)` from falling back to stale `legacy-unversioned` Zone 1 entries (`14-10`), explicitly handle `zone_explicit_v1_` in `pruneReleases`, fix `DataEnvelope.map` in `14-11`, and include `test/features/forecast/*` in `14-11` and `14-20` checks.
5. **Fix `.gitignore`, `free-tier-budget.json`, and `14-03` map comparison**: Un-ignore `docs/data/zones/` in `.gitignore:101-116`, add the 3 MiB Workers Free compressed script-size limit to `14-02`, test Open-Meteo `cams_global` 2023–2025 archive availability before `14-06` full run, and add Lorenz/LightPollutionMap layer separation to `14-03` (`scale-sources.json` and `docs/astr_zone_scale.md`).

---

## Consensus Summary

Antigravity returned a source-grounded review of all 20 plans using Gemini 4 Hydrogen High. The corroboration below comes from the source review in this report and that single external reviewer. Claude and Qwen required sign-in. OpenCode exited without review text.

### Agreed strengths

- The Falchi convention and upper ladder are well grounded. Plan 14-03 connects the thresholds to the primary source, and Plans 14-09 and 14-13 establish station selection and a pre-registered baseline comparison.
- Splitting convolution by latitude and pinning the artifacts gives Plan 14-15 a starting point for a reproducible build.

### Agreed concerns

1. **HIGH — The scale can be sourced today. The map accuracy still needs measurement.** Add a paired benchmark of Astr and independent maps on the frozen, filtered stations. Verify that the remaining station count and distribution can support the intended coverage claims. Scores from the published atlas and map-to-map differences answer different questions. [Plans 14-03](14-03-PLAN.md), [14-09](14-09-PLAN.md), and [14-16](14-16-PLAN.md).
2. **HIGH — Correct the calibration before pre-registration.** Fit a single kernel amplitude or specify a separately identifiable direct and scattered contribution. Keep signed natural-subtracted measurements or model the measured total with its per-observation natural term, so the zero floor for published physical ratios cannot compress dark-site residuals. Define how repeated-station spread and natural-sky uncertainty enter the same error model. [Plan 14-09, treatment and baseline](14-09-PLAN.md#L122) · [Plan 14-13, model and preregistration](14-13-PLAN.md#L94) · [Plan 14-14, candidate fit](14-14-PLAN.md#L137).
3. **HIGH — Make the global build parallel and restartable by design.** Require bounded workers, disjoint ownership by H3 centre, halo-based propagation, atomic shard checkpoints, a deterministic streaming merge, and a representative runtime and resource benchmark. Confirm byte-identical serial, parallel and resumed outputs. [Plan 14-15, builder](14-15-PLAN.md#L104).

### Other verified findings

- The existing ignore rules match the planned preregistration and validation evidence under `docs/data/zones/`. A local `git check-ignore -v` confirmed the rule for both `preregistration.json` and `recheck-25.json`. Plan the narrow ignore exception before any step relies on regular Git tracking or commit guards. [Repository ignore rules](../../../.gitignore#L101) · [Plan 14-13](14-13-PLAN.md).
- The legacy Worker test fixture here is resolution 10 (`8a2a1072b59ffff`), and Plan 14-07 specifies an H3 resolution-8 validator for both routes while retaining existing legacy tests. Decide the legacy route's compatibility contract and align fixtures and assertions with it before migration. [Worker tests](../../../cloudflare/worker.test.js#L68) · [Plan 14-07](14-07-PLAN.md#L121).

Some numeric plan references in the Antigravity response use the assembled prompt's line numbers. The links in this synthesis point directly to the source plans. Antigravity's station-sample and global runtime concerns are feasibility hypotheses pending measurements.

## Reviewer status

- Claude — sign-in required.
- OpenCode — no review returned.
- Qwen Code — sign-in required.
- Antigravity — review returned.

[Reviewer diagnostics](.review-diagnostics/20261209T104759Z-gsd-review-lyyau0/).
