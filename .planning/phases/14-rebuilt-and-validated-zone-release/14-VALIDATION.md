---
phase: "14"
slug: "rebuilt-and-validated-zone-release"
# status lifecycle: draft (seeded by plan-phase) → validated (set by validate-phase §6)
# audit-milestone §5.5 distinguishes NOT-VALIDATED (draft) from PARTIAL (validated + nyquist_compliant: false) (#2117)
status: draft
nyquist_compliant: false
wave_0_complete: false
created: "2026-12-09"
---

# Phase 14 — Validation Strategy

> Per-phase validation contract for feedback sampling during execution.

---

## Test Infrastructure

| Property | Value |
|----------|-------|
| **Framework** | flutter_test (Dart); vitest ^4.0.18 (Worker); Python `unittest` (pipeline); website `check-docs.mjs` + tsc/eslint/next builds |
| **Config file** | `cloudflare/package.json` (`"test": "vitest run"`); no pytest config (scripts run directly); `website/package.json` scripts |
| **Quick run command** | `cd cloudflare && npx vitest run` · `scripts/.venv/bin/python scripts/test_astr_zone.py` · `flutter test test/features/data_layer test/core/utils/astr_zone_scale_test.dart` (run the one for the tier touched) |
| **Full suite command** | `flutter analyze && flutter test` · `cd cloudflare && npx vitest run` · `for t in scripts/test_*.py; do scripts/.venv/bin/python $t; done` · `cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check` |
| **Estimated runtime** | ~15 seconds quick (per tier); several minutes full |

Baseline (research session, 2026-12-09): vitest 18/18 pass, `test_astr_zone.py` 12 OK, Flutter data_layer + zone scale 106 pass / 12 skip.

---

## Sampling Rate

- **After every task commit:** Run the quick command for the tier touched (vitest ~0.2 s; Python unittest < 1 s; targeted `flutter test` < 15 s)
- **After every plan wave:** Run the full suite, plus the website sequence for any doc/page change
- **Before `/gsd-verify-work`:** Full suite must be green; validation report and 25-city JSON regenerated from the release; `npm run check` passes; rehearsal evidence recorded
- **Max feedback latency:** 15 seconds

---

## Per-Task Verification Map

Filled by the planner from the plans (requirement-level checks from 14-RESEARCH.md § Validation Architecture mapped to tasks). Test files marked ❌ are created by the task itself (tracer-first and TDD tasks write their test before the code); no separate Wave 0 plan is needed.

| Task | Requirement | Behavior | Test Type | Automated Command | File Exists | Status |
|------|-------------|----------|-----------|-------------------|-------------|--------|
| 14-01 T2 | ZREL-03 | Tracer: ASTR v2 writer/reader, index, CRC, fixture reproducible | unit | `scripts/.venv/bin/python scripts/test_zone_release.py` | ❌ created in task | ✅ 2026-12-11 |
| 14-01 T2 | ZREL-03 | Tracer: one etag-pinned ranged read answers the shared fixture; CRC/etag/throw/unknown release fail closed | unit | `(cd cloudflare && npx vitest run)` | ⚠ extend | ✅ 2026-12-11 |
| 14-01 T2 | ZREL-03 | Tracer: Dart parses the shared schema-2 answer with release identity | unit | `flutter test --no-pub test/features/data_layer/zone_release_tracer_test.dart` | ❌ created in task | ✅ 2026-12-11 |
| 14-02 T1 | ZREL-03, ZREL-04 | Range-billing runner capped, dry run sends nothing | unit | `scripts/.venv/bin/python scripts/test_measure_r2_range_billing.py` | ❌ created in task | ✅ 2026-12-11 |
| 14-03 T1 | ZREL-01 | astr_zone.EDGES bound to the transcribed Falchi 2016 edges | unit | `scripts/.venv/bin/python scripts/test_astr_zone.py` | ✅ extend | ✅ 2026-12-11 |
| 14-04 T2 | ZREL-01 | Filters in order with counts; sun/moon altitude within 0.5°; snapshot hashes match frozen files | unit | `scripts/.venv/bin/python scripts/test_zone_ground.py` · `scripts/.venv/bin/python scripts/zone_ground/freeze.py --verify` | ❌ created in task | ✅ 2026-12-11 |
| 14-05 T1-T2 | ZREL-02 | 25 cited coordinates, cells, ring-1, raster windows; D-08 ordered investigation | unit | `scripts/.venv/bin/python scripts/test_zone_reference_locations.py` | ❌ created in task | ✅ 2026-12-11 |
| 14-06 T1 | ZREL-01 | Galactic latitude, zenith RA/Dec, AOD grouping and missing flags | unit | `scripts/.venv/bin/python scripts/test_zone_ground.py` | ⚠ extend | ✅ 2026-12-11 |
| 14-07 T1-T2 | ZREL-03, ZREL-04 | Worker schema-2 identity, coverage-bounded implicit Zone 1, 400/409/503/500, legacy shape on D1 and R2 identical, metadata-only health, bundled legacy release | unit | `(cd cloudflare && npx vitest run)` · `(cd cloudflare && npx wrangler deploy --dry-run --outdir .wrangler/dryrun)` | ⚠ extend | ✅ vitest 29/29 (2026-12-11); `wrangler deploy --dry-run` not run in 14-20 |
| 14-08 T1 | ZREL-04 | Old-adapter `ZoneCacheEntry` (committed fixture) reads with the new adapter | unit | `flutter test --no-pub test/features/data_layer` | ❌ created in task | ✅ 2026-12-11 |
| 14-08 T2 | ZREL-03 | App rejects unknown schema/model/release/cell; outside coverage, 409, 503 mapped; legacy parse unchanged | unit | `flutter test --no-pub test/features/data_layer` | ⚠ extend | ✅ 2026-12-11 |
| 14-09 T1 | ZREL-01 | Natural subtraction r = 0 at the natural level, r ≈ 1 at 22.0 − 0.753; reference atmosphere equals the sky model (D-18) | unit | `scripts/.venv/bin/python scripts/test_calibrate_zones.py` · `python3 scripts/test_astr_sky.py` | ❌ created in task | ✅ 2026-12-11 |
| 14-09 T2 | ZREL-01 | Feasibility counts per region × band; regions committed before baseline; baseline metrics | unit | `scripts/.venv/bin/python scripts/test_calibrate_zones.py` | ⚠ extend | ✅ 2026-12-11 |
| 14-10 T1 | ZREL-03, ZREL-04 | Release-keyed cache: legacy as legacy-unversioned, adopt after valid answer, bounded prune, storage-full keeps previous, interrupted prune recovers, concurrency | unit | `flutter test --no-pub test/features/data_layer/repositories/cached_zone_repository_test.dart` | ⚠ extend | ✅ 2026-12-11 |
| 14-10 T2 | ZREL-04 | Saved metadata invariant across activate, interrupt, storage-full, corrupt, rollback | integration | `flutter test --no-pub test/features/data_layer/zone_release_rehearsal_test.dart` | ❌ created in task | ✅ 2026-12-11 |
| 14-11 T1-T2 | ZREL-03 | Verdict uses release r; legacy conversion only for legacy-unversioned; legacy expectations unchanged | unit | `flutter test --no-pub test/features/dashboard` | ⚠ extend | ✅ 2026-12-11 |
| 14-12 T1 | ZREL-03, ZREL-04 | D1-vs-R2 sample deterministic, capped, comparison rules | unit | `scripts/.venv/bin/python scripts/test_zone_release_compare.py` | ❌ created in task | ✅ 2026-12-11 |
| 14-13 T1 | ZREL-01 | Candidate run refuses without committed, unmodified preregistration | unit | `scripts/.venv/bin/python scripts/test_calibrate_zones.py` | ⚠ extend | ✅ 2026-12-11 |
| 14-14 T1-T2 | ZREL-01 | Geodesic profiles; leave-region-out split deterministic with no station in its own fold; adoption rule | unit | `scripts/.venv/bin/python scripts/test_calibrate_zones.py` | ⚠ extend | ✅ 2026-12-11 |
| 14-15 T1–T3 | ZREL-01, ZREL-03 | Profile-aware cells and coverage, isolated brightness, seams, merge hashes, pilot/approval and global manifest | unit + integration (pilot and local release) | `scripts/.venv/bin/python scripts/test_build_zone_release.py` · `scripts/.venv/bin/python scripts/test_zone_release.py --release <path>` | ❌ created in task | ✅ 2026-12-11 |
| 14-13 T1 / 14-14 T2 | ZREL-01 | One free amplitude, uncensored residuals, paired held-out reference-map benchmark and deterministic nine/ten gate | unit + local evidence | `scripts/.venv/bin/python scripts/test_calibrate_zones.py` · verify calibration-report.json and comparator-benchmark.json against the committed preregistration | ❌ created in task | ✅ test_calibrate_zones 58 OK (2026-12-11); report-vs-preregistration verification from 14-13/14-14, not re-run |
| 14-15 T1–T2 | ZREL-01, ZREL-03 | Serial, parallel and resumed pilot outputs byte-identical; resource budget recorded and approved | local integration + owner decision | `scripts/.venv/bin/python scripts/test_build_zone_release.py` · verify build-pilot.json and recorded gate | ❌ created in task | ✅ test_build_zone_release 55 OK (2026-12-11); pilot gate recorded by 14-15, not re-run |
| 14-07 / 14-08 / 14-15 / 14-17 | ZREL-03, ZREL-04 | Mixed profiles, legacy projection and v1 download, coverage authority, rollback across profile bounds | unit + rehearsal | `(cd cloudflare && npx vitest run)` · `flutter test --no-pub test/features/data_layer` | ⚠ extend | ✅ 2026-12-11 |
| 14-16 T1-T2 | ZREL-02 | 25-city recheck via the shared reader; measured, atlas-only, no-data; accuracy and parity separate | unit + integration (local file) | `scripts/.venv/bin/python scripts/test_validate_zones_db.py` · `scripts/.venv/bin/python scripts/validate_zones_db.py --check --out docs/data/zones/recheck-25.json` | ⚠ rewrite | ✅ 2026-12-11 |
| 14-16 T2 | ZREL-02 | Python/Dart/TS parity on the zone vectors (reported separately) | unit | `python3 scripts/test_astr_zone.py` · `flutter test --no-pub test/core/utils/astr_zone_scale_test.dart` · `(cd website && npx tsc --noEmit)` | ✅ | ✅ 2026-12-11 |
| 14-17 T1 | ZREL-04 | Upload verify and rehearsal runner fail closed (interrupted upload, mismatch, budget) | unit | `scripts/.venv/bin/python scripts/test_zone_release_rehearsal.py` | ❌ created in task | ✅ 2026-12-11 |
| 14-18 T2 | ZREL-03 | R2-only Worker keeps every contract test | unit | `(cd cloudflare && npx vitest run)` | ✅ | ✅ 2026-12-11 |
| 14-19 T2 | ZREL-01..04 | Docs agree with active release, contract fields and attribution | unit | `scripts/.venv/bin/python scripts/test_zone_docs_consistency.py` | ❌ created in task | ✅ 2026-12-11 |
| 14-20 T2 | ZREL-01..04 | Website sync, both builds, check and HTTP check | build/check | `(cd website && node scripts/sync-source.mjs && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | ✅ | ✅ 2026-12-11 |

*Status: ⬜ pending · ✅ green · ❌ red · ⚠️ flaky*

### Evidence run, 2026-12-11 (plan 14-20 Task 3)

| Command | Result |
|---|---|
| `scripts/.venv/bin/python scripts/test_zone_release.py` | passed, 6 OK |
| `scripts/.venv/bin/python scripts/test_measure_r2_range_billing.py` | passed, 6 OK |
| `scripts/.venv/bin/python scripts/test_astr_zone.py` | passed, 14 OK |
| `scripts/.venv/bin/python scripts/test_zone_ground.py` | passed, 10 OK |
| `scripts/.venv/bin/python scripts/test_zone_reference_locations.py` | passed, 2 OK |
| `scripts/.venv/bin/python scripts/test_calibrate_zones.py` | passed, 58 OK |
| `scripts/.venv/bin/python scripts/test_build_zone_release.py` | passed, 55 OK |
| `scripts/.venv/bin/python scripts/test_validate_zones_db.py` | passed, 23 OK |
| `scripts/.venv/bin/python scripts/test_zone_release_compare.py` | passed, 7 OK |
| `scripts/.venv/bin/python scripts/test_zone_release_rehearsal.py` | passed, 27 OK |
| `scripts/.venv/bin/python scripts/test_zone_docs_consistency.py` | passed, 21 OK |
| `python3 scripts/test_astr_sky.py` | passed, 28 OK |
| `scripts/.venv/bin/python scripts/zone_ground/freeze.py --verify` | passed, 2099 readings verified |
| `scripts/.venv/bin/python scripts/validate_zones_db.py --check --out docs/data/zones/recheck-25.json` | passed, identical |
| `scripts/.venv/bin/python scripts/test_zone_release.py --release data/zones/releases/zr-20261210-legacy-1/zones.bin` | passed, exit 0 |
| `(cd cloudflare && npx vitest run)` | passed, 29/29 |
| `flutter analyze lib/features/data_layer lib/features/dashboard lib/features/splash test/features/data_layer test/features/dashboard test/features/splash` | **failed**, exit 1: 0 errors, 2 warnings (`strict_raw_type` in open_meteo_weather_service.dart, `unused_import` in coordinate_validation_service_provider.dart, both last changed 2026-10-11), 501 infos (lint style, e.g. 241 `always_specify_types`) |
| `flutter test --no-pub` | passed, +2296 ~12 skipped, all tests passed |
| `flutter test --no-pub test/core/utils/astr_zone_scale_test.dart` | passed, +9 |
| website sequence (sync, tsc, lint, build, build:turbo, check, check --http prod) | passed, every step exit 0 |
| `(cd cloudflare && npx wrangler deploy --dry-run ...)` | not run (no Worker deploy activity in 14-20) |

`nyquist_compliant` stays false: the scoped `flutter analyze` exits non-zero on pre-existing warnings and infos.

---

## Wave 0 Requirements

- [ ] `scripts/test_calibrate_zones.py` — preregistration guard, natural subtraction, CV split, metrics
- [ ] `scripts/test_zone_release.py` + `scripts/zone_release_format.py` — shared reader/writer, index, CRC, coverage, holes
- [ ] `cloudflare/worker.test.js` — range-honouring R2 mock and synthetic `ASTR` fixture builder
- [ ] `test/features/data_layer/zone_release_rehearsal_test.dart` — saved-metadata snapshot harness (sqflite_common_ffi + temp Hive)
- [ ] `test/fixtures/astr_zone_scale.vectors.json` — updated if the spec changes any edge or adds calibrated-chain vectors

---

## Manual-Only Verifications

| Behavior | Requirement | Why Manual | Test Instructions |
|----------|-------------|------------|-------------------|
| Production rehearsal: pointer flip and back, bounded D1-vs-R2 sample | ZREL-04 | Touches live Cloudflare on the free plan; owner-gated cost | Scripted runner with a request counter; paste its output into the summary |
| Ranged R2 GET billing (D-15a step zero) | ZREL-03 | Billing visible only in the Cloudflare dashboard | A few dozen ranged reads, then read the R2 Class B count in the dashboard |
| GaN-MN licence and station coordinates | ZREL-01 | Needs the owner to contact Globe at Night | Owner records the reply; plan blocks GaN-MN use until then |

---

## Validation Sign-Off

- [ ] All tasks have `<automated>` verify or Wave 0 dependencies
- [ ] Sampling continuity: no 3 consecutive tasks without automated verify
- [ ] Wave 0 covers all MISSING references
- [x] No watch-mode flags
- [ ] Feedback latency < 15s
- [ ] `nyquist_compliant: true` set in frontmatter

**Approval:** pending
