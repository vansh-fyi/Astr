---
phase: 14-rebuilt-and-validated-zone-release
verified: 2026-12-11T09:30:00Z
status: human_needed
score: 9/9 must-haves verified
covered_files: [".planning/phases/14-rebuilt-and-validated-zone-release/14-01-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-01-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-02-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-02-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-03-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-03-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-04-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-04-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-05-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-05-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-06-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-06-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-07-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-07-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-08-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-08-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-09-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-09-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-10-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-10-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-11-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-11-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-12-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-12-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-13-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-13-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-14-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-14-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-15-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-15-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-16-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-16-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-17-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-17-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-18-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-18-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-19-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-19-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-20-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-20-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-21-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-21-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-22-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-22-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-23-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-23-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-24-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-24-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-25-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-25-SUMMARY.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-26-PLAN.md", ".planning/phases/14-rebuilt-and-validated-zone-release/14-26-SUMMARY.md", "NOTICE", "cloudflare/releases/index.js", "cloudflare/releases/legacy-unversioned/release.json", "cloudflare/releases/zr-20261210-legacy-1/release.json", "cloudflare/worker.js", "cloudflare/wrangler.toml", "docs/astr_zone_scale.md", "docs/data/zones/build-pilot.json", "docs/data/zones/calibration-report.json", "docs/data/zones/comparator-benchmark.json", "docs/data/zones/d1-retirement.json", "docs/data/zones/fallback-nearfield-evaluation.json", "docs/data/zones/preregistration.json", "docs/data/zones/recheck-25.json", "docs/data/zones/rehearsal.json", "docs/data/zones/releases/zr-20261210-legacy-1.json", "docs/data/zones/schema-2-contract.json", "docs/runtime-contracts.md", "lib/features/dashboard/data/repositories/light_pollution_repository.dart", "lib/features/data_layer/models/zone_cache_entry.dart", "lib/features/data_layer/models/zone_data.dart", "lib/features/data_layer/models/zone_release.dart", "lib/features/data_layer/repositories/cached_zone_repository.dart", "lib/features/data_layer/services/remote_zone_service.dart", "scripts/build_zone_release.py", "scripts/calibrate_zones.py", "scripts/upload_to_r2.py", "scripts/zone_fallback_evaluation.py", "scripts/zone_release_compare.py", "scripts/zone_release_format.py", "scripts/zone_release_rehearsal.py", "scripts/zone_validation.py", "test/features/data_layer/zone_release_rehearsal_test.dart", "test/features/data_layer/zone_release_tracer_test.dart", "website/content/light-pollution.mdx", "website/content/offline.mdx", "website/content/zone-scale.mdx"]
covered_digest: "v3:sha256:17498e547ebdc394ff61d443807060e9330e6c6148036991cadab03fd954ac07"
behavior_unverified: 0
overrides_applied: 0
human_verification:
  - test: "Open /zone-scale, /light-pollution and /offline on a local website build (desktop and about 500 px wide)"
    expected: "Provenance lines, proposal and unverified labels, the not-adopted verdict, the measured-limits table (F1 and F5 shown as not run), the historical-table labels and the narrow-width layout all read correctly"
    why_human: "Visual layout and readability. The executor's headless screenshots are not the owner's review. This check was deferred by plan 14-20"
  - test: "Decide whether the D-04 fallback release (zr-20261210-legacy-1, legacy chain with the ladder, calibrated chain not adopted, measured limits bias 0.151 / RMSE 1.015 mag against targets 0.10 / 0.30, zones 7-9 not validated) is acceptable as the launch zone dataset"
    expected: "An owner ruling that either accepts it for launch, which supersedes docs/execution-readiness.md B3 ('failure never authorises legacy-only launch') and docs/next-steps.md (2026-10-11 'Shipping the legacy chain first is no longer a launch option'), or keeps the launch gate open for a later calibrated release"
    why_human: "Owner policy conflict. D-04 (2026-12-09, chosen over 'Block the phase') lets Phase 14 close on the fallback, but the older launch-gate documents, still unedited, say a failed validation blocks release"
  - test: "Decide what to do about review findings CR-01 and CR-02 (re-running upload_to_r2.py or build publish for an existing release id overwrites the live release) before any further release operation"
    expected: "Either both fixes are scheduled before the next upload or publish (refuse an existing key or manifest r2Etag, IfNoneMatch on the PUT, refuse an existing bundle or manifest directory), or the risk is accepted in writing"
    why_human: "These are latent operator hazards, not observed failures: the activation that ran was verified, the rollback target cannot be reached by either tool, and the Worker fails closed (503, never a wrong zone). But the docs promise 'immutable releases' and one documented command can take every lookup on the active release down to 503 until someone redeploys"
  - test: "Optional: confirm that the live Worker version is 78a145a1 at 100% with ACTIVE_RELEASE zr-20261210-legacy-1 (wrangler deployments list)"
    expected: "78a145a1-e666-40f1-8906-7e52adda2b18 at 100%"
    why_human: "Per instruction, the verifier made no production calls. The live state is evidenced only by committed records (rehearsal.json, d1-retirement.json, wrangler.toml)"
---

# Phase 14: Rebuilt and validated zone release Verification Report

**Phase Goal:** Deliver the mandatory calibrated zone dataset with safe versioned activation and rollback.
**Verified:** 2026-12-11
**Status:** human_needed
**Re-verification:** No. This is the first verification.

## Was the "calibrated zone dataset" delivered? (judged under D-04)

**Taken literally, no.** The calibrated chain was evaluated and was **not adopted**. `docs/data/zones/calibration-report.json` has `adoption.adopted: false`, and its `failedConditions` are absolute held-out bias, held-out RMSE and the improvement margin (0.101 required). The live release `zr-20261210-legacy-1` carries model `astr-zone-legacy-ladder-1`, chain `legacy-ladder`, recipe `legacy-scatter-footprint-nearfield-v3`, nine zones.

**Under the phase's own fallback rule, yes.** D-04 (owner, 2026-12-09, chosen over "Block the phase" in 14-DISCUSSION-LOG.md) says: "Fallback if the calibrated chain fails: the legacy chain with the ladder applied, fully released (identity, manifest, rollback). The failed adoption is published as a measured result." Preregistration v2 (commit 99b4385, committed before the 2025 round) keeps that clause and states the fallback field exactly in `fallbackRecipe`. Every element of D-04 is present in the codebase:
- **Legacy chain with the ladder.** The manifest's `zoneScale` is `astr-nine` with the 0.32 to 40.96 doubling edges. The Worker re-derives the zone from float32 r against the contract edges and rejects any mismatch as `release_corrupt`.
- **Fully released.** The phase delivered the manifest with SHA-256, the record count, the index and CRC hashes, the coverage, the source hashes and the calibration block. The bundled index and CRC tables hash to the values in the manifest. The etag was recorded only after a full SHA-256 verification. The pointer is committed in `wrangler.toml`, and the forward, back and forward rollback was rehearsed in production.
- **Failed adoption published as a measured result.** The calibration report, `fallback-nearfield-evaluation.json` `measuredLimits` (`meetsTargets: false`, `notValidatedBands: ["7-9"]`), the zone-scale page ("Verdict: not adopted"), light-pollution.mdx, astr_zone_scale.md and skyglow_propagation.md all publish it.

The goal is therefore **met as D-04 defines it, not as its wording literally reads**. Two points the owner should know:
1. The released field's held-out limits (bias 0.151, RMSE 1.015) are no better in RMSE than the release it replaced (legacy RMSE 1.0125 on the same 130 stations). Exact-zone and within-one shares improved (0.40 / 0.78 against 0.36 / 0.71).
2. Older launch-gate documents still say a failed validation blocks launch. That conflict needs an owner ruling and is listed under Human Verification.

## Goal Achievement

### Observable Truths

| # | Truth | Status | Evidence |
|---|-------|--------|----------|
| 1 | SC1 / ZREL-01: pinned source and ground data and a physically justified radiance conversion are evaluated under adoption thresholds fixed before candidate results, with region-held-out validation | ✓ VERIFIED | Preregistration v1 a9e20de and v2 99b4385 each changed only preregistration.json (git show). The v2 commit (23:42) precedes the 2025 report commit db405bb (23:50). The v1→v2 diff changes no target, margin, strata or region; every change is declared in `forcedChanges`/`ownerDecidedChanges`, and v1's results are disclosed in `supersedes.statement`. The report records the input hashes (ground e821ad36… matches `ground-readings.csv`; VNL 2025 gz 55cdc85d…), leave-one-region-out folds and held-out metrics against legacy. `test_calibrate_zones.py` 58 OK |
| 2 | SC2 / ZREL-02: all 25 reference locations are rechecked and the three historical failures investigated; accuracy, remaining uncertainty and formula parity are reported separately | ✓ VERIFIED | `recheck-25.json` has 25 rows for both releases. Reykjavik and Ushuaia are a "limit, cause unconfirmed" with uncertainty text; Singapore is "fixed, coordinate placement"; each links `failure-investigation.json`. Separate `accuracy`, `parity` (states parity is not accuracy) and `groundEvidence` blocks. Caveat: no place has a kept station within 2 km, so measuredCities = 0 and no per-place accuracy figure exists. This is the D-07 rule applied honestly; measured accuracy is reported at station level |
| 3 | SC3 / ZREL-03: consumers use compatible dataset/schema/model identity, integrity and coverage; confirmed sparse darkness is distinct from missing coverage; requests never mix releases | ✓ VERIFIED | Worker (`worker.js`): every ranged read is etag-pinned and CRC-checked; coverage fails closed; outside coverage returns `coverage:'outside'`/404 and never Zone 1; corrupt, mismatched or unverified answers are typed 5xx. Client: `RemoteZoneService.getReleaseZone` rejects another release, model or cell; `CachedZoneRepository` keys entries `zone_<release>_<hex>`. `ZoneRelease.supportedModels` includes `astr-zone-legacy-ladder-1`, and the tracer test asserts Dart profiles equal the contract. Tests run here: vitest 29/29; `flutter test test/features/data_layer/` all passed (111, 12 skipped FFI) |
| 4 | SC4 / ZREL-04: interrupted activation, corrupt artifacts and storage failures preserve a usable compatible release; the rollback rehearsal protects saved metadata | ✓ VERIFIED | `zone_release_rehearsal_test.dart` (run here, in the data_layer pass) covers storage full, prefs failure, interrupted prune, a corrupt object served from the stale release with its own provenance, rollback through a pinned 409 and a write after a cache clear. It snapshots SQLite places, the Hive locations box, GetStorage and prefs before and after. `scripts/test_zone_release_rehearsal.py` 27 OK (interrupted upload, size or hash mismatch, etag mismatch, budget cap). `rehearsal.json` d15 a–d all passed, with counts inside the caps (129/150, 110/120, 2 Class A, 3 deploys). See WARNING findings CR-01, CR-02 and WR-01 |
| 5 | SC5: zone specs, pipeline/source provenance, release manifests, website explanations and live consumer fields agree | ✓ VERIFIED | `test_zone_docs_consistency.py` 21 OK; `website node scripts/check-docs.mjs` exit 0 (104 mirrors match, provenance hashes match, recheck and calibration data add up). Docs and pages name `zr-20261210-legacy-1`, the not-adopted verdict and the measured limits. NOTICE credits Globe at Night CC BY 4.0. Visual review still pending (human item) |
| 6 | SC6: report aligned Astr, legacy and reference-map performance, or an evidenced comparison blocker; adopt ten zones only if the calibrated chain and the dark-edge test pass | ✓ VERIFIED | `comparator-benchmark.json`: `commonStationComparison` gives candidate against legacy on 130 stations. The Lorenz and LightPollutionMap layers are each "numeric benchmark unavailable" with an access reason; `comparativeClaimSupported: false`. `scaleDecision.profile` is `astr-nine`; the dark edge has 0 below, 0 above and 18 ambiguous, so ten zones were not adopted |
| 7 | SC7: before the global build, a representative pilot proves byte-identical serial, parallel and interrupted/resumed builds, with a bounded worker, memory, scratch and wall-time budget | ✓ VERIFIED | `build-pilot.json`: serial, parallel and resumed sha256 are all 0326ee99… with identical index and CRC hashes. The SIGKILL resume rebuilt only the invalid shards. Resources record 6 workers, about 2.0 GB peak RSS, 1.95 GB peak scratch and a wall-time range. Its SHA-256 4608ab3a… equals the manifest's `build.pilotSha256`. `test_build_zone_release.py` 55 OK |
| 8 | D-14: the release is a separate R2 object with a verified identity; the pointer flip and rollback target are in place | ✓ VERIFIED | `releases/zr-20261210-legacy-1/{index,crc}.bin` sha256 equal the manifest's `indexSha256`/`crcSha256`; `release.json` etag c35e8477… equals the manifest's `r2Etag`. `index.js` registers both releases; `ACTIVE_RELEASE = "zr-20261210-legacy-1"`. legacy-unversioned is still bundled (key `zones.db`, etag c6d5f59b…-8). The Worker has no D1 binding or query (grep). Live deploy state is from records only (no production calls made) |
| 9 | D-03/D-04: the adoption verdict was computed mechanically; on failure the release uses the legacy chain with the ladder, and the failed adoption is published | ✓ VERIFIED | Judged above. The manifest's `calibration.adopted` is false, chain `legacy-ladder`; `calibrationReportSha256` 752a98de… and `fallbackEvaluationSha256` ba7eb20d… match the files on disk |

**Score:** 9/9 truths verified (0 present, behavior-unverified)

### Required Artifacts

| Artifact | Expected | Status | Details |
|----------|----------|--------|---------|
| `cloudflare/worker.js` | R2-only release lookups, legacy route, download | ✓ VERIFIED | 316 lines, substantive, imports the contract and bundle; 29 vitest pass |
| `cloudflare/releases/zr-20261210-legacy-1/*` | Bundled index, CRC and metadata with verified etag | ✓ VERIFIED | Hashes match manifest; loaded and validated by `loadRelease` at import |
| `docs/data/zones/releases/zr-20261210-legacy-1.json` | Release manifest | ✓ VERIFIED | Identity, format, coverage, reference atmosphere, sources, calibration, build, checks (holes 2,304 flagged, all verified dark; perimeter 0; audit 0/200) |
| `lib/features/data_layer/repositories/cached_zone_repository.dart` | Release-keyed cache, staged adoption, stale fallback | ✓ VERIFIED | Wired through `cachedZoneRepositoryProvider` into visibility, location prefetch and smart launch providers |
| `lib/features/data_layer/services/remote_zone_service.dart` | Strict schema-2 parse | ✓ VERIFIED | `getReleaseZone` used by the repository |
| `scripts/zone_release_rehearsal.py`, `scripts/upload_to_r2.py` | Capped activation runner and upload | ✓ VERIFIED (with warnings) | 27 tests OK; see CR-01 and WR-01 |
| `docs/data/zones/{calibration-report,preregistration,recheck-25,build-pilot,rehearsal,d1-retirement,fallback-nearfield-evaluation,comparator-benchmark}.json` | Evidence records | ✓ VERIFIED | Cross-hashes consistent |

### Key Link Verification

| From | To | Via | Status | Details |
|------|----|-----|--------|---------|
| `wrangler.toml` ACTIVE_RELEASE | `releases/index.js` bundle | `handleReleaseLookup` id resolution | WIRED | Unknown id gives 503/409, never a zone |
| Worker | R2 object | `ZONE_BUCKET.get(... onlyIf etagMatches)` + CRC | WIRED | Size, etag and CRC checked |
| App providers | Worker schema-2 | `CachedZoneRepository` → `RemoteZoneService.getReleaseZone` | WIRED | Legacy `getZoneData` is now dead code (IN-01) |
| Manifest | calibration report / pilot / fallback eval | SHA-256 fields | WIRED | All three hashes match the files |
| Dart `ZoneRelease` profiles | `schema-2-contract.json` | tracer test | WIRED | Test asserts set and edge equality |

### Data-Flow Trace (Level 4)

| Artifact | Data Variable | Source | Produces Real Data | Status |
|----------|---------------|--------|--------------------|--------|
| Worker schema-2 answer | zone, radiance, r, sqm | Etag-pinned ranged R2 read of the release object | Yes (production rehearsal: 120 of 120 lookups equal to the local release file) | ✓ FLOWING |
| App `ZoneData` | astrZone, r, release | Worker answer, persisted per release in Hive | Yes | ✓ FLOWING |

### Behavioral Spot-Checks

| Behavior | Command | Result | Status |
|----------|---------|--------|--------|
| Worker contract, fail-closed reads | `cd cloudflare && npx vitest run` | 29 passed | ✓ PASS |
| App identity, cache, rehearsal harness | `flutter test --no-pub test/features/data_layer/` | All tests passed (12 FFI skips) | ✓ PASS |
| Light pollution / zone scale parity | `flutter test ... light_pollution_repository_test.dart astr_zone_scale_test.dart` | All passed | ✓ PASS |
| Runner fail-closed | `scripts/.venv/bin/python scripts/test_zone_release_rehearsal.py` | 27 OK | ✓ PASS |
| Builder / release format | `test_build_zone_release.py`, `test_zone_release.py` | 55 OK, 6 OK | ✓ PASS |
| Calibration / validation | `test_calibrate_zones`, `test_zone_fallback_evaluation`, `test_zone_legacy_recipe`, `test_validate_zones_db`, `test_astr_zone`, `test_zone_ground`, `test_zone_reference_locations`, `test_measure_r2_range_billing`, `test_zone_release_compare` | 58, 26, 20, 23, 14, 10, 2, 6, 7 OK | ✓ PASS |
| Docs consistency | `test_zone_docs_consistency.py`; `website: node scripts/check-docs.mjs` | 21 OK; exit 0 | ✓ PASS |
| Rehearsal evidence caps and D-15 | plan 14-17 verify one-liner | `ok zr-20261210-legacy-1` | ✓ PASS |
| Live Worker answers | (production) | Not run: no production calls by instruction | ? SKIP |

### Probe Execution

No `scripts/*/tests/probe-*.sh` probes are declared by this phase. Step 7c: not applicable.

### Requirements Coverage

| Requirement | Source Plan | Description | Status | Evidence |
|-------------|-------------|-------------|--------|----------|
| ZREL-01 | 14-03, 04, 06, 09, 13, 14, 15, 19–26 | Pinned data, verified conversion, preregistered thresholds, region-held-out validation | ✓ SATISFIED | Truths 1, 6, 9 |
| ZREL-02 | 14-05, 16, 19, 20 | 25 rechecked, three failures investigated, accuracy apart from parity | ✓ SATISFIED | Truth 2 (no per-place measured accuracy available; stated) |
| ZREL-03 | 14-01, 02, 07, 08, 10, 11, 12, 15, 17, 18, 19, 20, 24, 26 | Identity, integrity, coverage, sparse vs missing, no mixing | ✓ SATISFIED | Truths 3, 8 (WR-03 warning) |
| ZREL-04 | 14-02, 07, 08, 10, 12, 17, 19, 20 | Last usable release preserved; rollback rehearsed without deleting user metadata | ✓ SATISFIED | Truth 4 (CR-01, CR-02, WR-01, WR-02 warnings) |

Every requirement that REQUIREMENTS.md maps to Phase 14 is claimed by at least one plan. No requirement is orphaned.

### Anti-Patterns Found

| File | Line | Pattern | Severity | Impact |
|------|------|---------|----------|--------|
| `scripts/upload_to_r2.py` | 146-170 | CR-01: unconditional PUT/multipart to `releases/<id>/zones.bin`; no check of existing key or manifest `r2Etag` (confirmed in code) | ⚠️ Warning (escalated) | A re-run against the live id changes the etag, and every active-release lookup (schema-2 and legacy route) returns 503 until redeploy. The rollback target `zones.db` cannot be reached, the Worker fails closed, and the activation runner's resume path verifies instead of re-uploading |
| `scripts/build_zone_release.py` | 1675-1742 | CR-02: `publish` overwrites the binary, bundle (etag null) and manifest without an existence check (confirmed) | ⚠️ Warning (escalated) | If committed and deployed, the active release answers `release_unverified`. The regex blocks `legacy-unversioned` |
| `scripts/zone_release_rehearsal.py` | 831-832 | WR-01: rollback only on a listed exception set (confirmed); TimeoutExpired, TypeError and KeyboardInterrupt escape | ⚠️ Warning | Future rehearsal could leave the Worker on the last deployed pointer |
| `lib/.../cached_zone_repository.dart` / `worker.js` | 200-219 / 113 | WR-02: pointer rollback reaches pinned clients only at the next daily discovery; unpinned answers `public, max-age=3600` | ⚠️ Warning | Rollback latency for app clients. The 409 path (remove from bundle) is documented only implicitly in runtime-contracts.md:455 |
| `lib/.../cached_zone_repository.dart` | 211-213, 255-257 | WR-03: any discovery failure (including outsideCoverage) backs off for 2 min, and an unpinned client then reports `persistenceFailure` for every cell (confirmed) | ⚠️ Warning | Wrong failure reason; a fresh install whose first lookup is outside coverage fails all lookups for 2 min |
| `scripts/zone_release_compare.py` | 29, 91-208 | WR-04 / WR-07: uncapped botocore retries; compare/spot assume `legacy-unversioned` answers the bare route | ⚠️ Warning | Wrong-release comparisons if run |
| `scripts/build_zone_release.py` | 1737 | WR-05: `supersedes` hard-coded to `legacy-unversioned` | ⚠️ Warning | Next release's lineage would be wrong |
| `website/scripts/check-docs.mjs` | 11-29 | WR-06: missing original file passes silently | ⚠️ Warning | Path drift undetected |
| `docs/execution-readiness.md` / `docs/next-steps.md` | 44, 55 / 17, 176 | Launch gate says failed validation blocks release; D-04 shipped the fallback | ⚠️ Warning | Owner ruling needed (human item) |
| `NOTICE` | 24-25 | VNL product licence "to be confirmed against EOG's licence document" | ℹ️ Info | Pre-existing source-licence open item; matters for store submission |
| `lib/.../remote_zone_service.dart` | 13-15, 44-51 | IN-01: stale doc comments ("legacy route can still use D1"), dead legacy methods | ℹ️ Info | Documentation drift |
| (scoped) | n/a | `flutter analyze` exit 1: 0 errors, 2 pre-existing warnings, 501 infos (3 in phase zone code) | ℹ️ Info | Pre-existing lint debt (deferred-items.md) |

Debt-marker gate: no `TBD`, `FIXME` or `XXX` was found in the 89 phase-modified source and doc files (54f217d^..HEAD).

**How the CR findings affect "safe versioned activation and rollback":** neither finding falsifies an observed truth. The activation that ran was verified end to end, the rollback target is out of reach of both tools, and the Worker never turns a mismatched object into a zone. They are latent hazards in standalone tooling, and they contradict the documented "immutable releases" claim (offline.mdx, runtime-contracts.md). I classify them as WARNING and escalate them for an owner decision before any further upload or publish, rather than as a BLOCKER on this phase.

### Human Verification Required

#### 1. Website visual review
**Test:** Open /zone-scale, /light-pollution and /offline on a local build at desktop width and at about 500 px.
**Expected:** Provenance lines, proposal and unverified labels, the not-adopted verdict, the measured-limits and F0–F8 tables (F1 and F5 not run), the historical labels and the narrow layout all read correctly.
**Why human:** Visual quality; deferred by plan 14-20.

#### 2. Launch acceptability of the D-04 fallback
**Test:** Rule on whether `zr-20261210-legacy-1` (not calibrated; bias 0.151 and RMSE 1.015 against targets 0.10 and 0.30; zones 7-9 not validated) is the launch dataset.
**Expected:** Either accept it and update docs/execution-readiness.md B3 and docs/next-steps.md, or keep the launch gate open for a later calibrated release.
**Why human:** Owner policy. D-04 closes the phase, but the earlier launch gate says otherwise.

#### 3. CR-01 / CR-02 disposition
**Test:** Decide whether to fix the overwrite guards now or accept the risk in writing.
**Expected:** Fixes scheduled before the next upload or publish (recommended), or a written acceptance.
**Why human:** Risk acceptance on production tooling.

#### 4. (Optional) Live deployment state
**Test:** `npx wrangler deployments list` in `cloudflare/`.
**Expected:** 78a145a1-e666-40f1-8906-7e52adda2b18 at 100%.
**Why human:** The verifier made no production calls.

### Gaps Summary

No blocking gaps. The phase goal is achieved as D-04 defines it: a fully released, versioned, integrity-checked legacy-ladder dataset with verified activation and a production-rehearsed rollback, and with the calibrated chain's failed adoption published as a measured result. It is not achieved as the goal's wording literally reads ("calibrated"), and the owner should rule on that for launch. The review's two critical findings are real, and the code confirms them. They are hazards in standalone tooling that does not sit on the verified activation path, so they are escalated as warnings for an owner decision, not counted as failed truths.

---

_Verified: 2026-12-11_
_Verifier: Claude (gsd-verifier)_
