# API Coverage — Phase 14 external services

> Full coverage by default. Opt-outs are explicit, reasoned decisions.
> Services: Cloudflare R2 (Workers binding and S3 API), Cloudflare Workers via wrangler, Open-Meteo Air Quality API (historical AOD), Globe at Night data, a solar 10.7 cm flux source, JPL Horizons (one-time test reference). Every production call is owner-gated with a budget (owner cost rule; docs/data/zones/free-tier-budget.json).

## Cloudflare R2 — Workers binding (cloudflare/worker.js)

| capability | decision | reason |
|---|---|---|
| get | INTEGRATE | |
| get option range (offset, length) | INTEGRATE | |
| get option onlyIf.etagMatches | INTEGRATE | |
| get option onlyIf.etagDoesNotMatch | OPT-OUT | not needed: lookups pin one object by etag; a negative match has no use |
| get option onlyIf.uploadedBefore / uploadedAfter | OPT-OUT | not needed: identity is the etag and the manifest SHA-256, not upload time |
| get option range.suffix | OPT-OUT | not needed: block offsets are absolute from the bundled index |
| get option ssecKey | OPT-OUT | not needed: release objects are public data, not customer-encrypted |
| R2Object size, etag, body/arrayBuffer | INTEGRATE | |
| R2Object checksums | OPT-OUT | not needed: integrity is the manifest SHA-256 (verified once after upload) plus per-block CRC32 at lookup |
| R2Object httpMetadata, customMetadata, uploaded | OPT-OUT | not needed: identity comes from the bundled release record |
| head | OPT-OUT | not needed in the Worker: object size is checked on every ranged get; HEAD is used only by the upload verifier through the S3 API |
| put, delete, list, createMultipartUpload, resumeMultipartUpload | OPT-OUT | explicitly out of scope: the Worker is read-only; writes happen only from the owner-gated upload script |

## Cloudflare R2 — S3 API through boto3 (scripts/upload_to_r2.py, measure_r2_range_billing.py, zone_release_compare.py, zone_release_rehearsal.py)

| capability | decision | reason |
|---|---|---|
| CreateMultipartUpload, UploadPart, CompleteMultipartUpload | INTEGRATE | |
| AbortMultipartUpload | INTEGRATE | |
| PutObject (manifest) | INTEGRATE | |
| HeadObject | INTEGRATE | |
| GetObject with Range | INTEGRATE | |
| GetObject full (streamed SHA-256 verification) | INTEGRATE | |
| ListObjectsV2 | OPT-OUT | not needed: keys are known from manifests (releases/<id>/zones.bin) |
| DeleteObject | OPT-OUT | not needed yet: previous releases stay until an owner retires them in a later step (D-14) |
| CopyObject | OPT-OUT | not needed: releases are immutable keys; there is no rename (RESEARCH Don't Hand-Roll) |
| Object lifecycle, CORS, bucket settings | OPT-OUT | explicitly out of scope: no bucket configuration changes in this phase |

## Cloudflare Workers — wrangler CLI

| capability | decision | reason |
|---|---|---|
| deploy (with --var ACTIVE_RELEASE / LEGACY_BACKEND) | INTEGRATE | |
| deploy --dry-run (local bundle size check) | INTEGRATE | |
| deployments list (version ids for rollback evidence) | INTEGRATE | |
| rollback | INTEGRATE | |
| whoami (precondition check) | INTEGRATE | |
| d1 delete | INTEGRATE | |
| dev (local simulation) | OPT-OUT | not needed: vitest with mocked bindings covers the contract; production rehearsal is bounded |
| tail | OPT-OUT | not needed: the runners record every request and answer |
| d1 execute / d1 import | OPT-OUT | explicitly out of scope: D1 is retired (D-13a); no row writes |
| secrets, routes, custom domains | OPT-OUT | not needed yet: no secrets in the Worker; a custom domain for edge caching is out of budget scope (D-13b, Pitfall 11) |

## Open-Meteo Air Quality API — historical AOD for calibration reading selection (scripts/zone_ground/natural_inputs.py)

| capability | decision | reason |
|---|---|---|
| aerosol_optical_depth (hourly) | INTEGRATE | |
| domains=cams_global | INTEGRATE | |
| latitude, longitude | INTEGRATE | |
| start_date, end_date | INTEGRATE | |
| timezone, timeformat | INTEGRATE | |
| response hourly_units and grid identity | INTEGRATE | |
| us_aqi and every other pollutant, pollen and UV variable | OPT-OUT | explicitly out of scope: AQI never enters the zone (D-05); only AOD selects readings |
| domains=auto, cams_europe | OPT-OUT | not needed: same reasons as the Phase 13 matrix (ambiguous model or no AOD) |
| past_days, forecast_days, current, forecast_hours | OPT-OUT | not needed: historical date ranges only |
| apikey | OPT-OUT | not needed: free keyless non-commercial tier |

## Globe at Night data (scripts/zone_ground/acquire.py)

| capability | decision | reason |
|---|---|---|
| Yearly observation files (SQM readings, location, time, cloud field) | INTEGRATE | |
| Naked-eye limiting magnitude field | INTEGRATE | |
| GaN-MN monthly station CSVs | OPT-OUT | not needed yet: blocked on written licence confirmation and station coordinates; enabled only by the owner's plan 04 choice gan-mn |
| Interactive map and web app endpoints | OPT-OUT | not needed: the published yearly files hold the data |

## Solar 10.7 cm flux source (scripts/zone_ground/natural_inputs.py)

| capability | decision | reason |
|---|---|---|
| Daily observed F10.7 series covering the reading window | INTEGRATE | |
| Adjusted (1 AU) flux series | OPT-OUT | not needed: the airglow correction uses the flux the atmosphere received that night; source choice recorded in the licence register |
| Forecast and predicted-cycle products | OPT-OUT | explicitly out of scope: Phase 14.1 (NSKY-03) |

## JPL Horizons (test reference only)

| capability | decision | reason |
|---|---|---|
| Observer-table apparent altitude of Sun and Moon (one-time test fixture) | INTEGRATE | |
| Every other Horizons product | OPT-OUT | not needed: only altitude references for the low-precision filter ephemeris |
