# Phase 14: Rebuilt and validated zone release - Pattern Map

**Mapped:** 2026-12-09
**Files analyzed:** 27 (new or modified)
**Analogs found:** 23 / 27

Owner rule applied: the owner's docs and `website/` are the authority. Analogs come from the Phase 11–13 rebuilt code where one exists (`cached_air_quality_repository.dart`, `catalogue_core_probe.py`, `astr_sky.py`, the `content/source` mirrors). Legacy files that this phase replaces (`apply_skyglow.py` accumulator, D1 path in `worker.js`, `ZoneData.fromBytes`) are cited only for **identifiers and byte layouts that must be kept**, never as style to copy. All analog paths below are git-tracked.

## File Classification

| New/Modified File | Role | Data Flow | Closest Analog | Match Quality |
|---|---|---|---|---|
| `scripts/zone_release_format.py` (new) | utility (binary reader/writer) | file-I/O | `scripts/apply_skyglow.py` `write_zones_db` (layout only) + `scripts/catalogue_core_probe.py` (hash/pin style) | partial |
| `scripts/build_zone_release.py` (new) | pipeline / batch | batch, file-I/O | `scripts/catalogue_core_probe.py` (pins, sha256, JSON artifact) + `scripts/generate_zones_vnl.py` (rasterio reading) | role-match |
| `scripts/calibrate_zones.py` (new) | pipeline / analysis | batch, transform | `scripts/catalogue_core_probe.py` | role-match |
| `scripts/zone_ground/*.py` (new: acquire, filter, freeze) | pipeline | file-I/O, batch | `scripts/catalogue_core_probe.py` `verify_pins` | role-match |
| `scripts/test_zone_release.py`, `scripts/test_calibrate_zones.py` (new) | test | — | `scripts/test_astr_zone.py`, `scripts/test_catalogue_core_probe.py` | exact |
| `scripts/validate_zones_db.py` (rewrite) | validation script | file-I/O | itself (keep coordinates table shape; replace expectations per D-07) | exact |
| `scripts/upload_to_r2.py` (modify: `--release-id`, key prefix, verify) | utility | file-I/O, request-response | itself | exact |
| `scripts/astr_zone.py` + `test/fixtures/astr_zone_scale.vectors.json` (modify if ladder citation/vectors change) | utility (scientific reference) | transform | itself + `scripts/astr_sky.py` (constant-comment style) | exact |
| `scripts/astr_sky.py`, `lib/core/utils/astr_sky_model.dart`, TS port (modify only if D-18 option b) | utility | transform | themselves | exact |
| `docs/data/zones/preregistration.json` (new) | config / committed artifact | — | `docs/data/catalogue-d0-costs.json`, `docs/data/catalogue-id-decisions.json` | role-match |
| `docs/data/zones/ground-snapshot.json` (new) | config / provenance | — | `docs/data/catalogue-core-probe.json` (pins block) | role-match |
| `docs/data/zones/releases/<id>.json` (new manifest) | config / published contract | — | RESEARCH Pattern 3 (no codebase analog) | none |
| `cloudflare/worker.js` (rewrite: `createWorker(releases)`, R2 range lookup, v2 shape, legacy shape kept) | route / API | request-response | itself (routing, `jsonResponse`, CORS, error mapping) | exact |
| `cloudflare/releases/<id>/{index.bin,crc.bin,release.json}` (new) | config (bundled data) | — | none | none |
| `cloudflare/wrangler.toml` (modify: `ACTIVE_RELEASE` var, bundling rule for `.bin`) | config | — | itself | exact |
| `cloudflare/worker.test.js` (extend) | test | — | itself (`mockR2`, `makeRequest`) | exact |
| `lib/features/data_layer/models/zone_data.dart` (modify: `radiance`, `r`, identity; drop 12-byte `fromBytes`) | model | — | itself + `Provenance` in `lib/core/data/data_envelope.dart` | exact |
| `lib/features/data_layer/models/zone_cache_entry.dart` + `.g.dart` (modify: new nullable HiveFields 5–9) | model (Hive) | CRUD | itself | exact |
| `lib/features/data_layer/models/zone_release.dart` (new, optional identity value class) | model | — | `Provenance` (`lib/core/data/data_envelope.dart:36-66`) | role-match |
| `lib/features/data_layer/services/remote_zone_service.dart` (modify: v2 parse, `?schema=2&release=`, reject identity mismatch, outside coverage, fix comment) | service | request-response | itself | exact |
| `lib/features/data_layer/repositories/cached_zone_repository.dart` (modify: release-keyed keys, active release in prefs, prune, fallback) | repository | CRUD, cache | `lib/features/dashboard/data/repositories/cached_air_quality_repository.dart` (prune/serial/epoch/persistence) + itself (envelope semantics) | exact |
| `lib/features/data_layer/providers/cached_zone_repository_provider.dart` (modify: inject `prefs` box) | provider | DI | itself | exact |
| `lib/features/dashboard/data/repositories/light_pollution_repository.dart` (modify: pass `r` / radiance separately) | repository | transform | itself (line 49) | exact |
| `lib/features/dashboard/domain/logic/sky_verdict.dart` + `presentation/providers/sky_verdict_provider.dart` (modify: use release `r`, legacy conversion only for legacy releases) | domain logic | transform | itself (line 110) | exact |
| `test/features/data_layer/{repositories,services}/*_test.dart` (extend) | test | — | `cached_zone_repository_test.dart` | exact |
| `test/features/data_layer/zone_release_rehearsal_test.dart` (new) | test (integration) | — | `cached_zone_repository_test.dart` (temp Hive) + sqflite_common_ffi usage in existing location tests | role-match |
| `website/content/{zone-scale,light-pollution,offline}.mdx`, `website/content/data/validation-*.json`, `website/content/source/manifest.json`, `docs/astr_zone_scale.md`, `docs/runtime-contracts.md`, `docs/cloudflare_d1_setup.md` | docs | — | existing pages; `website/AGENTS.md` rules | exact |

## Pattern Assignments

### `scripts/zone_release_format.py` (utility, file-I/O)

**Byte layout to preserve for v1 reading** — `scripts/apply_skyglow.py` lines 252-270 (legacy writer, do not copy its SQLite accumulator):
```python
f.write(b'ASTR\x01\x00\x00\x00')          # 8-byte magic+version
count_pos = f.tell()
f.write(struct.pack('<Q', 0))              # u64 record count (header = 16 bytes)
...
f.write(struct.pack('<Q', h3_int))
f.write(struct.pack('B', zone))
f.write(struct.pack('<f', rad))
f.write(struct.pack('<f', sqm))
f.write(b'\x00\x00\x00')                   # 3 pad bytes -> 20-byte record
```
Use the numpy structured dtype from RESEARCH "Code Examples" (`('h3','<u8'),('zone','u1'),('radiance','<f4'),('sqm'|'r','<f4'),('pad','V3')`, itemsize 20) for both v1 and v2; version byte 2 for v2. Index = `recs['h3'][::1024]` as `<u8` bytes; CRC table = `zlib.crc32` per 1,024-record block as `<u4`.

**Hashing style** — copy `scripts/catalogue_core_probe.py` lines 104-123 (`sha256_file` with 1 MiB chunks; `verify_pins` raising a typed error with an exit code before any byte is parsed).

---

### `scripts/build_zone_release.py`, `scripts/calibrate_zones.py`, `scripts/zone_ground/*.py` (pipeline, batch)

**Analog:** `scripts/catalogue_core_probe.py` (Phase 11/12, recent).
- Imports block lines 52-69: stdlib only (`argparse, hashlib, json, pathlib.Path, sys`) plus `sys.path` sibling import with `# noqa: E402` comment naming why.
- Pin-before-parse (`verify_pins`, lines 112-123) → apply to the VNL raster gz (`gzSha256 3ca90702...`) and the frozen ground CSVs.
- Typed `ProbeError(message, exit_code)` → use a `ReleaseError` / `CalibrationError` the same way.
- Output is a committed JSON under `docs/data/` with pins block (`{"sha256":..., "bytes":...}`), mirrored through `website/content/source/manifest.json`.
- Raster reading: copy rasterio window usage from `scripts/generate_zones_vnl.py` (tracked; legacy chain but the IO is still correct). Do not reuse the `MAX` accumulator or pixel-centre assignment (RESEARCH anti-patterns).
- `calibrate_zones.py` must start with the pre-registration guard verbatim from RESEARCH "Pre-registration guard" (`git diff --quiet HEAD -- docs/data/zones/preregistration.json` then `git log -1 --format=%H`).

---

### `scripts/test_zone_release.py`, `scripts/test_calibrate_zones.py` (test)

**Analog:** `scripts/test_astr_zone.py` lines 1-45:
```python
#!/usr/bin/env python3
"""Checks scripts/astr_zone.py against test/fixtures/astr_zone_scale.vectors.json.

Run: python3 scripts/test_astr_zone.py
"""
import json, math, sys, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import astr_zone as az  # noqa: E402

class ZoneScaleTest(unittest.TestCase):
    def test_constants_match_vectors(self): ...
```
Stdlib `unittest`, module docstring with run command, sibling import via `sys.path`. Run with `scripts/.venv/bin/python` (not `scripts/venv`, which lacks rasterio/scipy). Build synthetic ASTR fixtures in a temp dir; never depend on the 750 MB `data/zones/zones.db` in unit tests (integration mode via `--release` only).

---

### `scripts/validate_zones_db.py` (rewrite)

Keep the `TEST_LOCATIONS` tuple-table shape (lines 36-71) and `lat_lon_to_h3` (line 73+, `h3.latlng_to_cell(lat, lon, 8)`). Replace: the hard-coded `ZONE_THRESHOLDS`/`radiance_to_zone` (lines 21-31) with `astr_zone.zone_from_ratio` through the shared reader; atlas-derived `expected_zone` with measured SQM or an `atlas-only` / `no-data` label (D-07); the comment-only "likely VNL artifact" notes on Reykjavik/Singapore/Ushuaia with D-08 evidence fields (cell, ring-1, raster 7×7, failure tag). Singapore coordinate needs a cited landmark (RESEARCH §6: Raffles Place 1.2840, 103.8510).

---

### `scripts/upload_to_r2.py` (modify)

Keep env-var contract lines 41-51 (`R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET` default `astr-zones`; exit 1 on missing; never print secrets) and `get_file_sha256` (lines 31-37). Add `argparse` `--release-id`, key `releases/<id>/zones.bin`, upload manifest, then verify size + SHA-256 against the manifest before reporting success. Owner-gated (production cost).

---

### `cloudflare/worker.js` (route, request-response)

**Analog:** itself. Keep:
- Header doc block lines 1-20 including the cost rule; update to R2 and drop `/health`/`/stats` D1 scans (or make them read bundled metadata only).
- `corsHeaders` + `jsonResponse(data, status, extraHeaders)` lines 28-43 unchanged.
- Router lines 45-79: OPTIONS preflight, `path.match(/^\/zone\/([0-9a-fA-F]+)$/)`; wrap in `export function createWorker(releases)` with `export default createWorker(BUNDLED)` (RESEARCH Pattern 5).
- Legacy response shape lines 114-133 must stay byte-identical for installed apps (D-11):
```js
return jsonResponse({ bortle: row.zone, ratio: Math.round(row.radiance * 100) / 100,
    sqm: Math.round(row.sqm * 100) / 100, h3: h3Hex }, 200,
    { 'Cache-Control': `public, max-age=${CACHE_TTL}` });
// absent → { bortle: 1, ratio: 0, sqm: 22, h3, implicit: true }  (IMPLICIT_ZONE, line 26)
```
- Error contract lines 135-138: storage error → 500 `{error:'Internal server error'}`, never Zone 1. Extend with 503 `{reason:'release_corrupt'|'release_mismatch'}`, 409 `release_unavailable`, 400 invalid h3, and `coverage:'outside'` (legacy route: `404 {reason:'outside_coverage', h3}` pending owner, RESEARCH OQ5).
- `/download` lines 184-204: switch key to `releases/<active>/zones.bin`, add release id + sha256 headers.
- Remove `toSigned64` (D1-only) once D1 retires; keep until the D-14a sample passes.

### `cloudflare/worker.test.js` (extend)

Copy mock factory style lines 10-46 (`mockR2`, `makeRequest`). New `mockR2Range(bytes, etag)` must honour `get(key, {range:{offset,length}, onlyIf:{etagMatches}})` returning `{arrayBuffer(), size, etag}` or `null`/no-body on etag mismatch. Inject releases through `createWorker({...})` built from a synthetic ASTR buffer; keep the existing legacy-shape tests as regression for D-11.

---

### `lib/features/data_layer/models/zone_data.dart` (model)

Keep immutability and constructor defaults (lines 19-33: `isStale = false`, `fetchedAt`, `persistenceFailed = false`). Rename `ratio` → `radiance` (the class doc at line 7 already says "legacy radiance field"); add nullable `double? r`, `bool implicit`, and identity (`release`, `schemaVersion`, `modelVersion`) or a `ZoneRelease` value. Delete `fromBytes` (lines 10-16, 35-79: 12-byte layout no artifact uses). Unknown `r` is null, never 0 (except the documented implicit-Zone-1 convention, OQ4).

### `lib/features/data_layer/models/zone_cache_entry.dart` (Hive model)

Keep `@HiveType(typeId: 5)` and fields 0-4 (lines 11-39). Rename the Dart field `ratio` → `radiance` but keep `@HiveField(2)`. Append nullable `@HiveField(5) String? release`, `6 int? schemaVersion`, `7 String? modelVersion`, `8 double? r`, `9 bool? implicit`; regenerate `zone_cache_entry.g.dart` with `dart run build_runner build`. Fix the stale doc on line 10 (`zone_{h3Index}`) and line 29 (radiance, not "0-10 ratio"). Remove `isExpired` (line 46) if unused (repository owns staleness).

### `lib/features/data_layer/services/remote_zone_service.dart` (service, request-response)

**Analog:** itself. Keep structure lines 57-107 exactly: typed `ZoneUnavailable(reason)` throws; `on TimeoutException` → timeout; `on FormatException` → invalidResponse; `on http.ClientException` → offline; non-200/non-404 → unavailable (covers Cloudflare Error 1027); `decoded['h3'] != hex` → invalidResponse; `implicit == true && zone != 1` → invalidResponse. Add a v2 path `'$_baseUrl/zone/$hex?schema=2&release=$release'` that additionally rejects missing/unknown `schemaVersion`, unaccepted `modelVersion`, `release` ≠ requested, and maps `coverage:'outside'` to a non-Zone-1 failure. Correct class doc lines 10-22 (R2 not D1).

### `lib/features/data_layer/repositories/cached_zone_repository.dart` (repository, cache)

**Keep from itself:** envelope semantics lines 32-134 — `_inFlight.putIfAbsent` dedupe (37-45), `_reason`/`_zoneReason` maps (53-67), `_provenance` (69-75, now filled with the entry's real release/modelVersion), stale fallback never relabelled fresh (109-114), generation check after put (120-127), `persistenceFailed` envelope on write failure (128-132). Legacy key `zone_explicit_v1_<hex>` (line 79) read as `legacyRelease` (line 29), never rewritten in place.

**Copy from `cached_air_quality_repository.dart`:**
- Serialised writes, lines 134-139:
```dart
Future<void> _serial(Future<void> Function() action) {
  final Future<void> next = _writes.then((_) => action());
  return _writes = next.catchError((Object error) { persistenceFailed = true; });
}
```
- Bounded prune over keys touching only its own box, one bad entry dropped alone, lines 162-186 (`for (final dynamic key in _cache.keys.toList()) { ... on Object { await _cache.delete(key); } }`). Prune only after the new release has a valid answer (D-12); generation/epoch-checked like lines 141-161.
- Corrupt entry deleted on its own, lines 248-268.
- Persistence-failure backoff (WR-01) lines 359-377: a failed write must not cause a refetch loop.
- Schema check on decode, line 476 (`if (raw['schema'] != _schema) throw FormatException`).
Active release id goes in the `prefs` box (`Hive.openBox<String>('prefs')`, `lib/hive/hive.dart:14`), changed only after a valid v2 answer.

### `light_pollution_repository.dart` + `sky_verdict.dart` + `sky_verdict_provider.dart` (transform)

`light_pollution_repository.dart` line ~49 `brightnessRatio: zoneData.ratio` (holds radiance) → pass radiance and `r` separately. `sky_verdict.dart:110` `final double rArt = AstrZoneScale.legacyRatioFromRadiance(radiance);` → use release `r` when present, legacy conversion (`astr_zone_scale.dart:83-86`) only for `legacy-unversioned`; bump the verdict model string. `sky_verdict_provider.dart:200` is the feed point.

### Flutter tests

**Analog:** `test/features/data_layer/repositories/cached_zone_repository_test.dart` lines 1-50: temp dir + `Hive.init`, `if (!Hive.isAdapterRegistered(5)) Hive.registerAdapter(ZoneCacheEntryAdapter())`, `class RemoteMock extends Mock implements RemoteZoneService {}` (mocktail), injected `now`, fixtures via `box.put('zone_explicit_v1_64', ZoneCacheEntry(...))`. Old-adapter fixture test: write raw entries with fields 0-4 only, read with the new adapter (RESEARCH A2). Rehearsal test adds `sqflite_common_ffi` snapshot of `user_locations.db`, Hive `locations` box and GetStorage keys; assert equality before/after activate, interrupted prune (throwing fake), storage-full (`put` throws) and rollback.

---

## Shared Patterns

### Data envelope and provenance
**Source:** `lib/core/data/data_envelope.dart` lines 36-66 (`Provenance{provider, schemaVersion, upstreamId, release, modelVersion, fetchedAt, hash}`).
**Apply to:** repository, remote service, light-pollution repository. Release identity flows through `Provenance.release` / `.modelVersion` / `.hash`; no new envelope type.

### Failure never becomes Zone 1
**Source:** `worker.js` 95-99, 135-138; `remote_zone_service.dart` 49-56; `cached_zone_repository.dart` 32-36.
**Apply to:** Worker v2, app v2 parse, cache fallback, outside coverage, Error 1027.

### Pins and hashes
**Source:** `scripts/catalogue_core_probe.py` 104-123; `scripts/upload_to_r2.py` 31-37.
**Apply to:** all pipeline scripts, manifest, upload verify.

### Three-language parity
**Source:** `scripts/test_astr_zone.py` + `test/fixtures/astr_zone_scale.vectors.json` + `lib/core/utils/astr_zone_scale.dart`; constant-comment style in `scripts/astr_sky.py` 36-42 ("proposal ... unverified").
**Apply to:** any ladder/vector or `AOD_REFERENCE` change (D-01, D-18). Parity reported separately from accuracy (D-09).

### Website source mirrors
**Source:** `website/content/source/manifest.json` (already lists `cloudflare/worker.js`, `apply_skyglow.py`, `generate_zones_vnl.py`, zone Dart files, cache repositories). Any change to a listed file needs `node scripts/sync-source.mjs`; new files shown on pages (e.g. `zone_release_format.py`, manifests) get added to the list. Website first, separate commits, never stage `.planning`.

### Logging
`debugPrint('<ClassName>: ...')` in Dart (e.g. `light_pollution_repository.dart` "LightPollutionRepository: Lookup failed"); `console.error` server-side only in the Worker.

## No Analog Found

| File | Role | Data Flow | Reason |
|---|---|---|---|
| `docs/data/zones/releases/<id>.json` | published manifest | — | First versioned dataset manifest; use RESEARCH Pattern 3 |
| `cloudflare/releases/<id>/index.bin`, `crc.bin` | bundled binary | — | No bundled-data Worker exists; follow RESEARCH Pattern 4 and Cloudflare bundling docs (`.bin` imports as `ArrayBuffer`) |
| CRC32 + range lookup in Worker | helper | — | No binary-search-over-R2 code in repo (benchmark Worker was deleted); RESEARCH Pattern 5 |
| Kernel fitting / LORO-CV in `calibrate_zones.py` | analysis | — | No fitting code exists; RESEARCH Patterns 1-2 (`scipy.optimize.least_squares`) |

## Metadata

**Analog search scope:** `lib/features/data_layer/`, `lib/features/dashboard/data/`, `lib/core/data/`, `lib/hive/`, `scripts/`, `cloudflare/`, `test/features/data_layer/`, `docs/data/`, `website/content/source/manifest.json`
**Files scanned:** ~20
**Pattern extraction date:** 2026-12-09
**No production endpoints were called.**
