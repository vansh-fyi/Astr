# R2 Zone Release Setup and Activation Guide

This guide covers building, checking, uploading, activating and rolling back an Astr zone release on
Cloudflare Workers and R2. The file keeps its old name so existing links still work; it no longer describes
D1, which was retired from the Worker on 2026-12-11 (see [D1 retirement](#d1-retirement)).

The contract every step serves is in [runtime-contracts.md](runtime-contracts.md#zone-failure-semantics). The
zone definition and the release's measured accuracy are in [astr_zone_scale.md](astr_zone_scale.md).

## The live release

| Field | Value |
|---|---|
| Release id (`ACTIVE_RELEASE` in `cloudflare/wrangler.toml`) | `zr-20261210-legacy-1` |
| Active since | 2026-12-10 (rehearsal forward flip, Worker 8b352bfa-a5aa-491b-adc0-7f6968b3cbd3) |
| Serving Worker | 78a145a1-e666-40f1-8906-7e52adda2b18 (R2 only, since 2026-12-11) |
| Manifest | [`docs/data/zones/releases/zr-20261210-legacy-1.json`](data/zones/releases/zr-20261210-legacy-1.json) |
| Model, scale | `astr-zone-legacy-ladder-1`, `astr-nine` (9 zones, sparse edge `r` 0.32) |
| Format | ASTR v2, 20-byte records, 1,024 records per block |
| Records, bytes | 37,647,941 records, 752,958,836 bytes |
| SHA-256 | `959407814b7835619fe2bee3407b49ebe8359cfa5ae5370c9a846e1029e7e284` |
| R2 key, etag | `releases/zr-20261210-legacy-1/zones.bin`, `c35e8477a3dc888d4b280d759326968a` |
| Block index, CRC table SHA-256 | `03512abcfcde76536981cffa7e772c3be1e461c1a1137f944fa5c7c2d9e687d8`, `73479e98c8fe891a303f8a6f87500a8e9805d7fb2bfedfd825e68944fc6446a5` |
| Source | VNL 2025 masked composite, gz SHA-256 `55cdc85dab51a26b2806071c2efee49314d1d8bb235581df2b0a03574c95e3ab`, tiled raster SHA-256 `f90938fabe23991efb8a09f108e6fe03d61d61a3fd8e2ff5c6f61a058376a29e` |
| Coverage | H3 cell centre latitude in [-65, 75]; absent inside is implicit Zone 1, outside is missing coverage |
| Previous release (rollback target) | `legacy-unversioned` (ASTR v1, R2 key `zones.db`), still bundled and stored |

**Provenance the manifest links**

| Evidence | Identity |
|---|---|
| Preregistration version 2 (`docs/data/zones/preregistration.json`) | commit `99b4385d5aee6865545be7a50b4f8cb022aad288` |
| Calibration report (`calibration-report.json`; adoption false, chain `legacy-ladder`) | SHA-256 `752a98deb87eb07cfa74e324654d3a76cfc7ffdf6ef621750223395514527512` |
| Release-field evaluation (`fallback-nearfield-evaluation.json`) | SHA-256 `ba7eb20d899d0ddc6a51413f171d5825bea7fb71f9b6fdfffc4f19a5be4e2f54` |
| Comparator benchmark (`comparator-benchmark.json`) | SHA-256 `c511bee7fc70cc3dc9c594df3035f7b1416e056310c74557341d77a86c236fb5` |
| Ground snapshot (`ground-snapshot.json`) | SHA-256 `6591203e4debc029e2def4aaeb0c8293cc0689c4131a3e2f12d5206ececa01a9` |
| Build pilot (`build-pilot.json`, pilot-passed) | SHA-256 `4608ab3a4b2cb02c9157fd5993f8c8605203b0936be306a9e64a67d68aee7aa7` |
| Build fingerprint, release-check source | `e0b289f455d35659019e958a2b3c1bc8370aca6377a090423494400abdb33e07`, `1b42c915c8b12095a89aa7ec3f3b2c54c4eb03c43b8b85d5931445ccdb521efe` |
| Verified-dark list (2,304 cells) | `docs/data/zones/releases/verified-dark/zr-20261210-legacy-1.json`, SHA-256 `99bdc7f363046a6259dc0df0728fb9cdd530a3635d30481e93279a9dd1431427` |

The nine-zone profile was selected because the calibrated chain was not adopted and the 8% dark edge could
not be validated ([astr_zone_scale.md §1](astr_zone_scale.md#ten-zone-proposal-not-adopted)). The scale the
manifest names, the Worker's profile (`docs/data/zones/schema-2-contract.json` `models`) and the calibration
report's `scaleDecision` agree; `scripts/test_zone_docs_consistency.py` checks that, and checks this table
against the manifest.

## Cost rules

The account is on the Cloudflare free plan. Every production step is planned and counted before it runs.

- **Budget file.** [`docs/data/zones/free-tier-budget.json`](data/zones/free-tier-budget.json) holds the
  plan limits with their sources (100,000 Worker requests a day; R2 1 million Class A and 10 million Class B
  a month, 10 GB storage) and a per-step budget. A step runs only with the owner's approval of its budget.
- **Never scan.** No step reads a whole table or object to count it. `/health` and `/stats` now read no
  storage, but no step calls them anyway.
- **Capped runners.** `scripts/upload_to_r2.py`, `scripts/zone_release_rehearsal.py` and
  `scripts/zone_release_compare.py` count each request against a hard cap before sending it, have a
  `--dry-run` that sends nothing, and need `--confirm` to send anything.
- **Credentials** come from the environment only (`R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`,
  `R2_SECRET_ACCESS_KEY`; Wrangler's own login for deploys) and are redacted from every error.

For scale: the `zr-20261210-legacy-1` rehearsal used 129 Worker requests, 110 Class B, 2 Class A and 3
deploys, against caps of 150, 120, 14 and 3.

## 1. Prerequisites

1. Node.js 18 or later and the Worker's dependencies: `cd cloudflare && npm ci`.
2. Wrangler, logged in: `npx wrangler login`, then `npx wrangler whoami`.
3. The Python environment in `scripts/.venv` (see [scripts/README.md](../scripts/README.md)).
4. The R2 bucket `astr-zones`, bound as `ZONE_BUCKET` in `cloudflare/wrangler.toml`.

## 2. Build

The zone pipeline, from the ground snapshot to the calibration report, is listed in
[scripts/README.md](../scripts/README.md#zone-release-pipeline). The builder reads everything from the
committed calibration report and selects the VNL raster by its registered gz hash.

```bash
# Tile the registered raster (by its gz SHA-256) and require a byte-identical second conversion
scripts/.venv/bin/python scripts/calibrate_zones.py prepare-raster \
  --source-sha256 55cdc85dab51a26b2806071c2efee49314d1d8bb235581df2b0a03574c95e3ab --determinism

# Pilot on a few tiles; it must report pilot-passed before a global build
scripts/.venv/bin/python scripts/build_zone_release.py pilot --workers 4

# Global build: tiles, merge, every release check, then publish
scripts/.venv/bin/python scripts/build_zone_release.py build --release-id zr-YYYYMMDD-legacy-N --workers 6
```

Release ids follow `^zr-[0-9]{8}-(cal|legacy)-[1-9][0-9]*$`. A release id is single-use: build and resume
refuse an id whose release directory, bundle, manifest or verified-dark list already exists, before any
tile work, and publish refuses it again before it writes anything. `legacy-unversioned` is never a build
target. A successful build writes:

- the binary `data/zones/releases/<id>/zones.bin` (gitignored, never committed);
- the manifest `docs/data/zones/releases/<id>.json` and the verified-dark list;
- the Worker bundle `cloudflare/releases/<id>/` (`index.bin`, `crc.bin`, `release.json` with `etag` null).

A failed check stops before publishing and keeps the shards, so `build_zone_release.py resume` continues
without recomputing a tile.

## 3. Check

```bash
scripts/.venv/bin/python scripts/test_zone_release.py --release data/zones/releases/<id>/zones.bin
```

Exit 0 only when every check passes: header, sorted, records, coverage, holes (every flagged cell verified
dark by the independent station path), perimeter and audit. The 25-place recheck
(`scripts/validate_zones_db.py`) and the docs consistency test run before activation too.

## 4. Upload with verification

```bash
scripts/.venv/bin/python scripts/upload_to_r2.py --release-id <id> \
  --manifest docs/data/zones/releases/<id>.json --file data/zones/releases/<id>/zones.bin --dry-run
scripts/.venv/bin/python scripts/upload_to_r2.py --release-id <id> \
  --manifest docs/data/zones/releases/<id>.json --file data/zones/releases/<id>/zones.bin --confirm
```

The script refuses a file whose size or SHA-256 differs from the manifest. It uploads
`releases/<id>/zones.bin`, verifies the stored object by one HEAD (size) and one etag-pinned streamed read
(full SHA-256), and only then stores the manifest, with the verified etag as `r2Etag`, at
`releases/<id>/manifest.json`.

A release id is single-use. Before any request the script refuses an id whose manifest already has an
`r2Etag`, whose bundle `release.json` already has an etag, that `ACTIVE_RELEASE` names, or that is
`legacy-unversioned`. Every write is conditional: the single PUT, the multipart completion and the
manifest PUT send `If-None-Match: *`, so R2 never replaces an existing object. An existing release is
checked with `--verify-only --confirm`, which repeats the verification without uploading; it is never
uploaded again.

The script defaults to 64 MiB multipart parts (one Class A per part plus two); `--part-mib 0` sends one PUT, as the rehearsal runner does: the `zr-20261210-legacy-1` upload cost 2 Class A in
total.

## 5. Bundle and register

After verification, write the object's etag into `cloudflare/releases/<id>/release.json` and into the
committed manifest's `r2Etag` (equal to the copy stored in R2), and import the bundle in
`cloudflare/releases/index.js` next to the releases already there. The Worker refuses a release whose bundle
has no etag (503 `release_unverified`). Keep the previous release registered: it
is the rollback target. Then:

```bash
cd cloudflare && npx vitest run
npx wrangler deploy --dry-run   # Total Upload must stay within the bundle budget
```

## 6. Deploy and verify

`scripts/zone_release_rehearsal.py` runs steps 4 to 7 as one capped sequence: preconditions, upload, verify,
etag, manifest, register, vitest, then a forward flip, a flip back to the previous release and a forward flip
again. Each flip changes `ACTIVE_RELEASE`, deploys, waits 150 seconds, requires the new version at 100% in
`npx wrangler deployments list` and three identity probes outside coverage, and then checks planned lookups on
both routes and the downloads against the local release files.

```bash
scripts/.venv/bin/python scripts/zone_release_rehearsal.py --release-id <id> --previous-id <previous> --dry-run
scripts/.venv/bin/python scripts/zone_release_rehearsal.py --release-id <id> --previous-id <previous> \
  --approval "<owner reply and date>" --confirm
```

On any failure after a deploy it rolls back to the version recorded at the start. On success it commits the
pointer in `cloudflare/wrangler.toml` and writes the evidence.

The evidence for `zr-20261210-legacy-1` is [`docs/data/zones/rehearsal.json`](data/zones/rehearsal.json)
(owner approval "Approve both now", 2026-12-10):

| Step | Worker version | Active release |
|---|---|---|
| Before | bb6085e1-597b-460b-b438-8eca572a323f | `legacy-unversioned` |
| Forward 1 | 84790bc6-fea1-4c47-a120-0f88dd83191d | `zr-20261210-legacy-1` |
| Back | 9b727e1e-ae0c-4dc1-8a34-00110ad79c35 | `legacy-unversioned` |
| Forward 2 | 8b352bfa-a5aa-491b-adc0-7f6968b3cbd3 | `zr-20261210-legacy-1` |
| D1 retired | 78a145a1-e666-40f1-8906-7e52adda2b18 | `zr-20261210-legacy-1` |

All 120 checked lookups and downloads matched the local release files, with no halfway answer.

## 7. Roll back

Either:

- set `ACTIVE_RELEASE = "legacy-unversioned"` (or the previous release) in `cloudflare/wrangler.toml` and run
  `npx wrangler deploy`; or
- `npx wrangler rollback <version id>` to a recorded version from the table above.

Then wait for 100% in `npx wrangler deployments list` before any lookup. The app follows on its next
discovery; see [runtime-contracts.md](runtime-contracts.md#updates-and-recovery). The rollback steps and their
rehearsal are also in the 14-17 plan summary.

`wrangler rollback` to 8b352bfa or any earlier version works only while the archived D1 database still
exists, because those versions bind it.

## D1 retirement

Zone lookups were served from D1 until the R2 path replaced them (D-13a, owner decision 2026-12-09: the free
plan's D1 write and size limits could not hold a re-import). On **2026-12-11** Worker
78a145a1-e666-40f1-8906-7e52adda2b18 removed the D1 binding, the D1 query, the backend switch and the signed
64-bit helper; the bare route now reads the active release from R2. The D1 export tooling was removed from
`scripts/` in the same change. Evidence: [`docs/data/zones/d1-retirement.json`](data/zones/d1-retirement.json).

| Item | Status |
|---|---|
| Database | `astr-zones-db` (id `d00b90d6-9117-4501-9ec8-5213d5ef334d`), status `kept-unbound`: not bound, not deleted |
| Owner decision | "Keep it unbound for now" (2026-12-10); no deletion date |
| Local SQL chunks | `data/zones/zones_part*.sql` and `zones_meta.sql` (untracked, about 1.4 GiB), kept |
| Delete later | Dashboard: Storage & Databases → D1 → `astr-zones-db` → Settings → Delete, or `cd cloudflare && npx wrangler d1 delete astr-zones-db`; then remove the local chunks |
| Consequence of deleting | `wrangler rollback` to any Worker version that binds it (8b352bfa and earlier) stops working; re-creating it needs a paid plan for the 37.5M-row import |

## API endpoints

| Endpoint | Answer |
|---|---|
| `GET /zone/{h3}?schema=2[&release={id}]` | Schema-2 answer from the active (or pinned) release |
| `GET /zone/{h3}` | Legacy `{ bortle, ratio, sqm, h3 }` from the active release (`ratio` holds the radiance) |
| `GET /download` | The `legacy-unversioned` ASTR v1 object, for installed apps' offline mode |
| `GET /download?schema=2&release={id}` | That release's object, with `X-Astr-Release` and `X-Astr-Sha256` |
| `GET /health`, `GET /stats` | The active release and the bundled releases' ids, counts, sizes and hashes; no storage read |

Field meanings, coverage answers and error codes: [runtime-contracts.md](runtime-contracts.md#zone-failure-semantics).
H3 resolution is 8 (about 0.74 km² per cell).
