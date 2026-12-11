---
phase: 14-rebuilt-and-validated-zone-release
reviewed: 2026-12-11T00:00:00Z
depth: standard
files_reviewed: 22
files_reviewed_list:
  - cloudflare/worker.js
  - cloudflare/releases/index.js
  - cloudflare/wrangler.toml
  - cloudflare/vitest.config.js
  - scripts/build_zone_release.py
  - scripts/zone_release_format.py
  - scripts/zone_legacy_recipe.py
  - scripts/calibrate_zones.py
  - scripts/zone_validation.py
  - scripts/zone_fallback_evaluation.py
  - scripts/upload_to_r2.py
  - scripts/zone_release_compare.py
  - scripts/zone_release_rehearsal.py
  - scripts/measure_r2_range_billing.py
  - lib/features/data_layer/services/remote_zone_service.dart
  - lib/features/data_layer/repositories/cached_zone_repository.dart
  - lib/features/data_layer/models/zone_release.dart
  - lib/features/data_layer/models/zone_data.dart
  - lib/features/data_layer/models/zone_cache_entry.dart
  - lib/features/dashboard/data/repositories/light_pollution_repository.dart
  - website/scripts/check-docs.mjs
  - website/src/components/docs/demos/sky-tables.tsx
findings:
  critical: 2
  warning: 7
  info: 7
  total: 16
status: issues_found
---

# Phase 14: Code Review Report

**Reviewed:** 2026-12-11
**Depth:** standard. The Worker, the client and the release tooling were checked in more depth.
**Files Reviewed:** 22
**Status:** issues_found

## Summary

Scope: the source changes in the phase-14 commits (54f217d onward, `git log --grep='(14-'`), with diff range `54f217d^..HEAD` over `scripts cloudflare lib test website/src website/scripts`. Excluded: `.planning`, generated files (`*.g.dart`), JSON evidence data and the mirrors under `website/content/source/`. ba91713 (the owner's edit to `website/content/zone-scale.mdx`) was read for context only. Test files were read only to check that they are reliable. The Worker suite (`npx vitest run`, 29 tests) passes locally. The provenance hashes recorded in `website/content/data/zone-calibration.json` and `zone-recheck-25.json` match the repository originals.

The Worker's lookup path is sound:
- Every ranged read is pinned to the etag, and the size and block CRC are checked.
- Coverage fails closed, and the zone is re-derived from the float32 ratio.
- Corrupt, mismatched or unverified data never turns into Zone 1.

The schema-2 client validation is strict, and the release builder checks itself thoroughly.

The serious risks are in the release tooling around the LIVE release. Nothing stops a release id from being re-published or re-uploaded over itself. Either one silently invalidates the etag pinned in the deployed Worker bundle. Every lookup on the active release, including the legacy route used by older app versions, would then return 503 until someone redeploys. The rehearsal runner's automatic rollback also misses several kinds of exception. And on the client side, a pointer rollback takes a long time to reach clients.

## Critical Issues

### CR-01: Re-running `upload_to_r2.py` for an existing release id overwrites the live object and breaks every lookup

**File:** `scripts/upload_to_r2.py:146-170` (with `cloudflare/worker.js:146-153`, `cloudflare/releases/zr-20261210-legacy-1/release.json`)
**Issue:** `upload_release` uses `put_object` / `create_multipart_upload` on `releases/<id>/zones.bin` with no condition. Nothing checks whether the key already exists or whether the manifest already holds an `r2Etag`.

The live release's bundled etag is `c35e8477a3dc888d4b280d759326968a`. That is a single-PUT etag, because the rehearsal ran with `--part-mib 0`. But `upload_to_r2.py` defaults to `--part-mib 64`, which is multipart and produces an etag of the form `…-12`. So re-running the documented command against `zr-20261210-legacy-1`, even with byte-identical data, replaces the object with a different etag. After that:
- Every Worker read sends `onlyIf: { etagMatches: release.etag }`, which fails.
- Both `/zone/{h3}?schema=2` and the bare legacy route return `503 release_mismatch` for every in-coverage cell.
- `/download?schema=2&release=…` fails too.

No local check catches this, because `check_local` only compares the file with the manifest. This is a production outage that one command can cause, and the module docstring ("No other key is written, so the previous release object stays where it is") implies the operation is safe to repeat.
**Fix:** Refuse to overwrite. Check the manifest first, and also make the write conditional so it is safe against races:
```python
if manifest.get("r2Etag"):
    raise UploadRefused("Release already uploaded (manifest has r2Etag); use --verify-only")
try:
    s3.head_object(Bucket=bucket, Key=key)
    raise UploadRefused(f"{key} already exists; releases are immutable")
except s3.exceptions.ClientError as error:
    if error.response["Error"]["Code"] not in ("404", "NoSuchKey"):
        raise
# and pass IfNoneMatch="*" to put_object / complete_multipart_upload (R2 supports conditional PUT)
```
Also refuse any id that appears in `cloudflare/releases/index.js` or in `ACTIVE_RELEASE` in `wrangler.toml`.

### CR-02: `publish()` silently overwrites an existing release's binary, manifest and Worker bundle, and resets its etag to null

**File:** `scripts/build_zone_release.py:1675-1742` (with `scripts/zone_release_format.py:131-154`)
**Issue:** `publish` checks only the format of `release_id`. It then does three things without checking for existing output:
- `os.replace(source, RELEASE_ROOT / release_id / "zones.bin")`
- `write_bundle(..., BUNDLE_ROOT / release_id, ...)`, which writes `"etag": null`
- overwrites `docs/data/zones/releases/<id>.json` with `"r2Etag": None`

Running `build --release-id zr-20261210-legacy-1` again therefore rewrites the bundled `release.json`, `index.bin` and `crc.bin` of the active release. If those files are committed and deployed, the Worker has `etag: null` for the active release. `handleReleaseLookup` then returns `503 release_unverified` for every request. If the rebuilt bytes differ in any way (new raster, new fingerprint), the index and CRC tables also no longer match the object in R2, so lookups return `release_corrupt`. The rollback target can be destroyed the same way: rebuilding into `legacy-unversioned` is blocked only by the id regex, and no other check stops it. Releases are meant to be immutable (D-14), and nothing enforces that here.
**Fix:**
```python
for existing in (RELEASE_ROOT / release_id, BUNDLE_ROOT / release_id, EVIDENCE / "releases" / f"{release_id}.json"):
    if existing.exists():
        raise BuildError(f"{existing} already exists; release ids are immutable, choose a new id")
```
Run this before `os.replace`. Also have `write_bundle` refuse to write into a non-empty directory.

## Warnings

### WR-01: Rehearsal rollback does not run for several failure types after a deploy has happened

**File:** `scripts/zone_release_rehearsal.py:832-849`, `476-478`
**Issue:** `execute()` rolls back to the version that was live before the run only for `(RehearsalStopped, BudgetExceeded, Upload*, VerificationFailed, OSError, ValueError, KeyError)`. Three kinds of failure escape that list:
- `run_command` can raise `subprocess.TimeoutExpired`, for example when `wrangler deployments list` or `deploy` hangs. That is a `SubprocessError`, not an `OSError`.
- `TypeError` or `IndexError` from an unexpected `wrangler --json` shape, such as a missing `versions` or `percentage` key in `latest()`.
- `KeyboardInterrupt` during the 150 s propagation sleeps.

In all three cases the Worker is left on whichever pointer was deployed last, no rollback happens and no evidence is written. The module promises: "If a deploy already happened, the Worker is rolled back".
**Fix:** Wrap the body in `try: … except BaseException as error:`. Run the rollback (and restore `wrangler.toml`), then re-raise. Or put the rollback in `finally`, guarded by `self.evidence["status"] != "passed"`.

### WR-02: A pointer rollback reaches clients slowly; unpinned answers are publicly cacheable and the legacy route carries no release identity

**File:** `lib/features/data_layer/repositories/cached_zone_repository.dart:200-219`, `cloudflare/worker.js:113,134-137,178-185`
**Issue:** After a client adopts a release, it sends pinned `release=<id>` requests and serves cached answers until `_discoveryInterval` (1 day) has passed since its last discovery. When the operator rolls `ACTIVE_RELEASE` back because a release is wrong:
- Every running client keeps requesting the bad release by id, and the Worker still serves it because it stays bundled.
- Those clients also keep serving cached answers from it for up to 24 h within a session.

Separately, unpinned schema-2 answers and legacy-route answers are sent with `Cache-Control: public, max-age=3600`. Legacy-route bodies carry no release id, so an intermediate cache or an older client cannot tell answers from the rolled-back release apart. The only fast kill switch is removing the release from the bundle, which forces a 409 and rediscovery. That is not documented as the rollback procedure.
**Fix:** Pick one:
- Have the Worker reject pinned requests for a release on a `REVOKED_RELEASES` var (return 409 `release_unavailable` so clients rediscover).
- Shorten `_discoveryInterval`.
- Use `Cache-Control: private` or a short max-age for unpinned and legacy answers.

Also document "remove from bundle or revoke" as the way to roll back a bad release, rather than flipping the pointer alone.

### WR-03: The first-discovery backoff reports `persistenceFailure`, and one outside-coverage lookup blocks all lookups for 2 minutes on a fresh install

**File:** `lib/features/data_layer/repositories/cached_zone_repository.dart:211-213`, `255-257`
**Issue:** `_discoverRelease` sets `_rediscoveryAfter` on any exception, including `outsideCoverage`, timeout and offline. While that backoff lasts and no release is pinned (a fresh install, or prefs that could not be written), `_load` returns `_failed(hex, FailureReason.persistenceFailure)` for every cell, including cells inside coverage. This has two effects:
- The reason is wrong. Network failures are shown as storage failures, which drives the wrong copy and recovery schedule.
- If a user's first lookup is above 75°N or below 65°S, every other location fails for 2 minutes even though the network is fine.

**Fix:** Do not back off on `outsideCoverage`, because it is a valid answer from a live release. Store the failure reason from the last discovery and return it instead of `persistenceFailure`:
```dart
if (pinned == null && backedOff) {
  return _failed(hex, _lastDiscoveryFailure ?? FailureReason.providerUnavailable);
}
```

### WR-04: `zone_release_compare.py verify-object` has uncapped retries and can print the R2 account id

**File:** `scripts/zone_release_compare.py:395-407`
**Issue:** The boto3 client is built without `retries={"total_max_attempts": 1}`, so botocore's default retry mode can send several GETs and HEADs. The script still claims it "sends two R2 requests" and spends against a Class B cap. Botocore exceptions (`ClientError`, `EndpointConnectionError`) are not caught. They escape as a raw traceback, and `EndpointConnectionError` includes `https://<R2_ACCOUNT_ID>.r2.cloudflarestorage.com`. `upload_to_r2.py` treats that value as a secret and redacts it.
**Fix:** Reuse `upload_to_r2.r2_client()`, which has retries off and timeouts set. Catch `Exception` around `verify_object` and print `redact(error)`.

### WR-05: Release lineage is hard-coded to `legacy-unversioned`

**File:** `scripts/build_zone_release.py:1737`
**Issue:** Every manifest written by `publish` records `"supersedes": "legacy-unversioned"`, whatever is actually active. The next release (for example `zr-…-cal-1`) would claim to supersede the legacy object rather than `zr-20261210-legacy-1`. Its rollback target and lineage evidence would then be wrong. `zone_release_rehearsal.py` also defaults `PREVIOUS_ID = "legacy-unversioned"` and `RELEASE_ID = "zr-20261210-legacy-1"`. Run without flags for a future release, it would rehearse against the wrong pair.
**Fix:** Derive `supersedes` from `ACTIVE_RELEASE` in `cloudflare/wrangler.toml` (the existing `active_release_id()` helper in `zone_release_compare.py`). Require `--release-id` and `--previous-id` explicitly in the rehearsal runner, and check that `previous_id` equals the current `ACTIVE_RELEASE`.

### WR-06: The website provenance check passes silently when the original file is missing

**File:** `website/scripts/check-docs.mjs:11-14,19-20,28-29`
**Issue:** `repoSha` returns `null` when `join(ROOT, "..", path)` does not exist, and the assertion accepts `now === null`. So a misspelled or moved `sources.*.path` is never caught, even in a full checkout where the file should exist. The hashes are correct today, but the check gives no protection against path drift.
**Fix:** Fail when the repository root is present (for example `existsSync(join(ROOT, "..", "docs/data/zones"))`) but the named file is missing. Allow `null` only when the website is built outside the monorepo.

### WR-07: The production comparison and spot-check tools now compare against the wrong release

**File:** `scripts/zone_release_compare.py:29,91-129,177-208`
**Issue:** `compare` and `spot_check` assume the bare route answers from `legacy-unversioned` (the `RELEASE_ID` constant, `stored-*` rows sampled from `zones.db`). Since plan 14-18, the bare route answers from `ACTIVE_RELEASE` (`zr-20261210-legacy-1`). A `--spot --confirm` run today spends production requests and reports a failure for a correct Worker. Worse, an operator may "fix" the Worker to make the tool pass.
**Fix:** Retire these subcommands, or make them load the expected answers through `load_active_release(active_release_id())`, as `retire --spot` already does.

## Info

### IN-01: `RemoteZoneService.getZoneData` / `getZoneDataBatch` are dead code and their documentation is stale

**File:** `lib/features/data_layer/services/remote_zone_service.dart:13-15,44-51,180-210`
**Issue:** No app code calls the legacy-route methods any more; all callers go through `CachedZoneRepository.getZoneData`. Their doc comments say that "the legacy route can still use D1" and that "the Worker deployed today still answers HTTP 404 … missing_coverage". Both statements stopped being true when plan 14-18 shipped.
**Fix:** Remove the legacy methods, or mark them deprecated and correct the comments.

### IN-02: `/download?schema=2&release=` (empty id) returns 503, while the lookup route returns 409

**File:** `cloudflare/worker.js:232` vs `123`
**Issue:** `requested ? 409 : 503` treats an empty string as "not requested", but `handleReleaseLookup` uses `requested == null`. The two routes give different statuses for the same bad input.
**Fix:** Use `requested != null ? 409 : 503`.

### IN-03: The Worker ignores the HTTP method

**File:** `cloudflare/worker.js:193-237`
**Issue:** `HEAD`, `POST` and the other methods on `/download` and `/zone/*` run the same handlers. For `/download`, that means a full-object R2 GET, which counts as one Class B operation per request. The rehearsal's `HEAD /download` checks rely on this. CORS advertises only `GET, OPTIONS`.
**Fix:** Return 405 for anything other than GET, HEAD and OPTIONS, and handle HEAD without reading the body where possible.

### IN-04: `config_for_release` maps every model with "legacy" in its name to the legacy-ladder chain

**File:** `scripts/build_zone_release.py:266`
**Issue:** `astr-zone-legacy-thresholds-2` (encoding v1) is classified as `legacy-ladder`. `check` on such a file fails at the header check with an unclear error.
**Fix:** Map from the contract profile (`encodingVersion`, the explicit model list) instead of a substring match.

### IN-05: The magic fallback radius 195 km in `select_radius`

**File:** `scripts/zone_validation.py:118-119`
**Issue:** When a training fold spans fewer than three regions, the function returns `195`, which may not be one of the preregistered `variants.radiusKm`. It then enters `winningRadiusCounts` and can become the final `rmaxKm`.
**Fix:** Name the constant and assert that it is one of the preregistered variants, or raise `CalibrationError`.

### IN-06: `ZoneRecheckTable` relies on array order and maps every outcome to two labels

**File:** `website/src/components/docs/demos/sky-tables.tsx:593,614`
**Issue:** `const [active, previous] = rc.releases` assumes the active release comes first. `h.outcome === "fixed" ? "fixed" : "limit"` renders any other outcome (for example a regression) as "limit". The current data is consistent, but a future edit could mislabel a result without any error.
**Fix:** Select the active release by `rc.releaseUnderTest`. Throw on an unknown `outcome`, as the component already does for count mismatches.

### IN-07: `publish` writes the verified-dark list and manifest without atomic replacement

**File:** `scripts/build_zone_release.py:1704-1741`
**Issue:** `listing.write_text` and `path.write_text` write in place. An interruption can leave a truncated manifest next to an already-moved binary. The rest of the builder uses `.partial` plus `os.replace`.
**Fix:** Write both files through a temporary file and `os.replace`, as `fsync_write` already does elsewhere.

---

_Reviewed: 2026-12-11_
_Reviewer: Claude (gsd-code-reviewer)_
_Depth: standard_
