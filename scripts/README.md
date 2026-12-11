# Zone Data Pipeline Scripts

This directory holds the scripts that build, validate and publish the Astr zone releases, plus other
project tooling (catalogue, sky map and ephemeris scripts, which keep their own notes).

The active zone release is `zr-20261210-legacy-1`, built from the VNL 2025 masked composite with the legacy
ladder and the near-field field, live since 2026-12-10. What it is and how accurate it is:
[docs/astr_zone_scale.md](../docs/astr_zone_scale.md). How it is served:
[docs/runtime-contracts.md](../docs/runtime-contracts.md#zone-failure-semantics). How a release is uploaded,
activated and rolled back: [docs/cloudflare_d1_setup.md](../docs/cloudflare_d1_setup.md) (the R2 release
guide; the file name is kept for links).

## Setup

```bash
python3 -m venv scripts/.venv
scripts/.venv/bin/pip install -r scripts/requirements.txt
```

`requirements.txt` still lists the older ETL's dependencies. The zone pipeline also imports `rasterio`,
`scipy` and, for the R2 upload, `boto3`, which are installed in the existing `scripts/.venv` but not pinned in
that file **(unverified: no pinned list for the zone pipeline yet)**.

Run every command below from the repository root with `scripts/.venv/bin/python`. Large inputs and
outputs live in the gitignored `data/zones/`; the evidence each stage writes is committed under
`docs/data/zones/`.

## Zone release pipeline

The stages run in this order. Each one reads the committed output of the stages before it. Several
(`calibrate_zones.py natural` and `profiles`, `zone_fallback_evaluation.py`, `validate_zones_db.py`) have a
`--check` mode that rebuilds the output and compares it with the committed one. Stages marked **network** make
capped requests to public services; stages marked **production** reach the Cloudflare account and run only
with the owner's approval of their budget (`docs/data/zones/free-tier-budget.json`).

| # | Command | Writes |
|---|---|---|
| 1 | `scripts/zone_ground/acquire.py` (**network**) | Globe at Night CSV files and `acquisition.json` in `data/zones/ground/raw/` |
| 2 | `scripts/zone_ground/freeze.py` (`--verify` to re-check) | `docs/data/zones/ground-snapshot.json`, `ground-readings.csv` (filtered, attributed and hashed) |
| 3 | `scripts/zone_ground/natural_inputs.py acquire` (**network**, `--max-requests` cap) | F10.7 and archived CAMS aerosol inputs for each reading |
| 4 | `scripts/zone_ground/natural_inputs.py table` | `docs/data/zones/natural-inputs.json`, `ground-inputs.csv` |
| 5 | `scripts/calibrate_zones.py natural` | `ground-treated.csv`, `reference-atmosphere.json` |
| 6 | `scripts/calibrate_zones.py feasibility` | `feasibility.json` (bands that can and cannot be validated) |
| 7 | `scripts/calibrate_zones.py baseline` | `legacy-baseline.json` (the shipped release on the ground stations) |
| 8 | `scripts/calibrate_zones.py prepare-raster --source-sha256 <gz SHA-256> --determinism` | Tiled raster and receipt in `data/zones/`, converted twice and required identical |
| 9 | `scripts/calibrate_zones.py input-audit` | `vnl-input-audit.json` (grid and pixel census of the registered inputs) |
| 10 | `scripts/calibrate_zones.py validate-prereg` | Nothing; refuses an uncommitted or inconsistent `preregistration.json` |
| 11 | `scripts/calibrate_zones.py profiles` | Station radiance profiles in `data/zones/` |
| 12 | `scripts/calibrate_zones.py candidate` | `calibration-report.json`, `comparator-benchmark.json` (held-out result and adoption verdict) |
| 13 | `scripts/zone_fallback_evaluation.py` | `fallback-nearfield-evaluation.json` (the release field's measured limits and step decomposition) |
| 14 | `scripts/build_zone_release.py pilot --workers 4` | `build-pilot.json` (must be pilot-passed) |
| 15 | `scripts/build_zone_release.py build --release-id <id> --workers 6` (`resume` continues from kept shards; the id is single-use and an existing release is refused) | `data/zones/releases/<id>/zones.bin`, `docs/data/zones/releases/<id>.json`, the verified-dark list, `cloudflare/releases/<id>/` |
| 16 | `scripts/test_zone_release.py --release data/zones/releases/<id>/zones.bin` | Nothing; exit 0 only when every release check passes |
| 17 | `scripts/validate_zones_db.py --release <path>=<manifest> --run-parity` | `recheck-25.json` (the 25 reference places and formula parity) |
| 18 | `scripts/zone_release_compare.py` `sample`, `compare`, `verify-object`, `record` (**production**) | `d1-r2-comparison.json` (the 14-12 equivalence check of the two backends) |
| 19 | `scripts/upload_to_r2.py --release-id <id> --manifest <manifest> --file <zones.bin>` (**production**; the id is single-use: an uploaded, bundled, active or `legacy-unversioned` release is refused and every write is conditional, so check an existing one with `--verify-only`) | `releases/<id>/zones.bin` and `manifest.json` in R2, verified by size and full SHA-256 |
| 20 | `scripts/zone_release_rehearsal.py --release-id <id> --previous-id <previous>` (**production**) | `rehearsal.json`; flips forward, back and forward, then commits `ACTIVE_RELEASE` |
| 21 | `scripts/zone_release_compare.py retire --spot` (**production**, 10 lookups) | `d1-retirement.json` lookups (the 14-18 post-retirement check) |

The production stages take `--dry-run` (sends nothing) and need `--confirm` to send anything.

**The VNL input is selected by its registered hash, never by a file name.** `scripts/zone_profiles.py`
holds the registry (`VNL_SOURCES`); the active release's input is the 2025 masked composite with gz SHA-256
`55cdc85dab51a26b2806071c2efee49314d1d8bb235581df2b0a03574c95e3ab`. The builder and the evaluation read the
hash from the committed calibration report, so a stage cannot silently run on another raster.

**What does not run any more.** Steps 1 to 13 ran once for this release; the preregistration (version 2,
commit `99b4385`) froze the protocol before step 12. Steps F1 and F5 of the decomposition in step 13 were
not run (owner decision 2026-12-10, see `docs/astr_zone_scale.md` section 7.5).

### Tests

```bash
scripts/.venv/bin/python scripts/test_astr_zone.py              # zone ladder vectors (formula parity)
scripts/.venv/bin/python scripts/test_zone_ground.py
scripts/.venv/bin/python scripts/test_calibrate_zones.py
scripts/.venv/bin/python scripts/test_zone_fallback_evaluation.py
scripts/.venv/bin/python scripts/test_zone_legacy_recipe.py
scripts/.venv/bin/python scripts/test_build_zone_release.py
scripts/.venv/bin/python scripts/test_zone_release.py
scripts/.venv/bin/python scripts/test_validate_zones_db.py
scripts/.venv/bin/python scripts/test_zone_release_compare.py
scripts/.venv/bin/python scripts/test_zone_release_rehearsal.py
scripts/.venv/bin/python scripts/test_zone_docs_consistency.py  # docs agree with the release artifacts
```

They run on local fixtures and fakes, with no production call.

## Release format

Releases are ASTR binaries: a 16-byte header (`ASTR`, version, record count) and 20-byte records sorted by
H3 index. Only cells in zone 2 or above are stored.

- **ASTR v2** (`zr-20261210-legacy-1`): `h3:u64, zone:u8, radiance:f32, r:f32, reserved:3`, little-endian,
  1,024 records per block. Defined in `docs/data/zones/schema-2-contract.json` (`astrV2`) and implemented in
  `scripts/zone_release_format.py`.
- **ASTR v1** (`legacy-unversioned`, still the offline `/download`): `h3:u64, zone:u8, radiance:f32, sqm:f32,
  pad:3`.

## Historical scripts

- `apply_skyglow.py` and `generate_zones_vnl.py` built the previous release, `legacy-unversioned`, with the
  legacy radiance thresholds and a maximum-per-cell accumulator. They no longer build releases; see
  [docs/skyglow_propagation.md](../docs/skyglow_propagation.md#historical-the-legacy-pipeline-legacy-unversioned).
  `apply_skyglow.py` still defaults to the original 0.12 scatter fraction; production used 0.06.
- The D1 export and import tooling was removed when D1 was retired from the Worker on 2026-12-11
  (`docs/data/zones/d1-retirement.json`).
- The earlier NASA VNP46A2 (Black Marble) tile pipeline and its placeholder generator are no longer in this
  directory; they are in git history only.

## Security notes

- Credentials come from the environment only (`R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`,
  Wrangler's login) and are redacted from every error. Never commit them.
- Never commit `data/zones/` (rasters, release binaries, shards); it is gitignored.
