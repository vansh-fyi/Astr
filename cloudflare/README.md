# ASTR Zones API — Cloudflare Worker

Serves light pollution zone data from versioned, integrity-checked zone releases in R2. The active release is
set by `ACTIVE_RELEASE` in `wrangler.toml` (now `zr-20261210-legacy-1`, live since 2026-12-10). The SQL
database that once answered lookups was retired from the Worker on 2026-12-11 and is kept unbound as an
archive (`docs/data/zones/d1-retirement.json`).

Building, uploading, activating and rolling back a release: [docs/cloudflare_d1_setup.md](../docs/cloudflare_d1_setup.md)
(the R2 release guide; the file name is kept for links). The full answer contract:
[docs/runtime-contracts.md](../docs/runtime-contracts.md#zone-failure-semantics).

## Quick start

```bash
cd cloudflare
npm ci
npx wrangler login
npx vitest run                 # Worker tests, no network
npx wrangler deploy --dry-run  # bundle size check
```

Deploys are production steps: each needs the owner's approval and is checked with
`npx wrangler deployments list` (the new version at 100%) before any lookup. Do not call `/health` or
`/stats` as a check from scripts; the cost rules are in the release guide.

## API

| Endpoint | Response |
|---|---|
| `GET /zone/{h3}?schema=2[&release={id}]` | Schema-2 answer: `h3`, `release`, `schemaVersion`, `modelVersion`, `coverage`, `zone`, `implicit`, `radiance`, `r`, `sqm` (and `rUpperBound` for an implicit cell) |
| `GET /zone/{h3}` | Legacy answer for installed apps: `{ bortle, ratio, sqm, h3 }`, where `bortle` is the Astr zone and `ratio` holds the radiance |
| `GET /download` | The `legacy-unversioned` ASTR v1 object, for installed apps' offline mode |
| `GET /download?schema=2&release={id}` | That release's object, with `X-Astr-Release` and `X-Astr-Sha256` |
| `GET /health`, `GET /stats` | The active release and the bundled releases' ids, counts, sizes and hashes; no storage read |

**Coverage.** A release stores only cells in zone 2 or above and declares its coverage (H3 cell centre
latitude in [-65, 75]). A cell inside coverage with no record is implicit Zone 1 (owner decision of
2026-11-07): schema 2 answers `implicit: true`, the legacy route `bortle: 1`, `ratio: 0`, `sqm: 22.0` and
`implicit: true`. A cell outside coverage is missing coverage, never Zone 1: schema 2 answers
`coverage: "outside"` with a null zone, the legacy route answers 404 `outside_coverage`. Errors (400
`invalid_cell`, 409 `release_unavailable`, 503 `release_unverified`, `release_mismatch` or `release_corrupt`,
500 `storage_error`) are never Zone 1.

## Architecture

```
Flutter App → CachedZoneRepository → RemoteZoneService
                                          ↓ HTTPS
                                    Cloudflare Worker
                                    (bundled block index and CRC table per release)
                                          ↓ one etag-pinned ranged read of one block
                                    R2: releases/<id>/zones.bin

Offline mode:
  Settings → Download → /download → local zones.db (ASTR v1, legacy-unversioned)
```

Each lookup binary-searches the bundled block index, reads one block of 1,024 records from R2 pinned to the
release's etag, checks it against the bundled CRC, then binary-searches the block. Bundles live in
`releases/<id>/` and are registered in `releases/index.js`; the previous release stays bundled as the
rollback target.

## Local development

```bash
npx wrangler dev
curl "http://localhost:8787/zone/882a100d63fffff?schema=2"
```

`wrangler dev` uses a local R2 simulation by default, which holds no release object until you put one
there; use `--remote` only with the owner's approval.
