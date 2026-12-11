---
phase: 14-rebuilt-and-validated-zone-release
reviewed: 2026-12-12T00:00:00Z
depth: standard
files_reviewed: 24
files_reviewed_list:
  - scripts/upload_to_r2.py
  - scripts/test_zone_release_rehearsal.py
  - scripts/build_zone_release.py
  - scripts/zone_release_format.py
  - scripts/test_build_zone_release.py
  - scripts/test_zone_release.py
  - scripts/test_zone_docs_consistency.py
  - scripts/README.md
  - website/scripts/check-docs.mjs
  - website/src/components/docs/demos/sky-tables.tsx
  - website/src/mdx-components.tsx
  - website/content/data/zone-accuracy.json
  - website/content/data/zone-places-25.json
  - website/content/zone-scale.mdx
  - website/content/light-pollution.mdx
  - website/content/offline.mdx
  - website/content/sky-science.mdx
  - website/content/sky-states.mdx
  - docs/astr_zone_scale.md
  - docs/skyglow_propagation.md
  - docs/runtime-contracts.md
  - docs/cloudflare_d1_setup.md
  - docs/execution-readiness.md
  - docs/next-steps.md
findings:
  critical: 0
  warning: 5
  info: 7
  total: 12
status: issues_found
---

# Phase 14: Code Review Report (gap closure 14-27 to 14-32)

**Reviewed:** 2026-12-12
**Depth:** standard
**Files Reviewed:** 24
**Status:** issues_found

## Summary

Scope: `git diff ebe58ba..HEAD` over the 24 listed files. That covers the single-use release id work (14-27 to 14-29) and the rewrite of the zone documents as plain reference (14-30 to 14-32). The byte mirrors under `website/content/source/` were not reviewed separately. No production call was made.

Checks run locally, all passing:
- `test_zone_release_rehearsal.py` (40 tests), `test_build_zone_release.py` (58), `test_zone_release.py` (9) and `test_zone_docs_consistency.py` (25);
- `node scripts/check-docs.mjs`, zone sections only;
- `npx tsc --noEmit` in `website/`.

The installed botocore (1.43.29) accepts `IfNoneMatch` on both `PutObject` and `CompleteMultipartUpload`.

I recomputed the following against their sources, and they match:
- `zone-places-25.json`, all 25 rows and every field, against `recheck-25.json`;
- `zone-accuracy.json` against `fallback-nearfield-evaluation.json` and `feasibility.json`;
- the kernel table in `skyglow_propagation.md`;
- the SQM, NELM and L_art ladder values;
- the Reykjavik, Ushuaia and nearest-station (43 km) claims.

**Previous CR-01 (upload overwrites a live object): fixed for the recorded scenario.** Re-running `upload_to_r2.py` for `zr-20261210-legacy-1` is now refused before any request, by three independent local guards:
- the committed manifest has `r2Etag`;
- the id is `ACTIVE_RELEASE`;
- the bundle has a non-null etag.

Every write also sends `If-None-Match: *`. What remains is in WR-01 to WR-03: R2's handling of the conditional on the multipart path has never been exercised. The single-use rule also breaks the documented upload-then-rehearse sequence, and it leaves a partly failed upload with no way to recover through the tools.

**Previous CR-02 (`publish` overwrites an existing release): fixed.**
- `refuse_existing_release_id` runs first in `publish`, and again in `main` for `build` and `resume`. It covers the release directory, the bundle, the manifest and the verified-dark list, and it reserves `legacy-unversioned`.
- `write_bundle` refuses a directory that already holds any bundle file, unless `replace=True`, which only `emit_fixture` passes.

The tests check that nothing is written. A small gap remains: an id the contract rejects still runs the whole build (WR-05).

The main problem in the documentation is WR-04. The rewrite labels the accuracy figures "zones 1 to 6" and says "zones 7 to 9 are not validated". The bands are actually the zone of the *previous* release at each station. The new journey-marker check bans the words needed to say so.

## Warnings

### WR-01: The documented sequence "upload_to_r2.py, then zone_release_rehearsal.py" can no longer complete

**File:** `scripts/README.md:56-57`, `website/content/light-pollution.mdx:189-190`, `docs/runtime-contracts.md:450` (behaviour in `scripts/upload_to_r2.py:333-341` and `scripts/zone_release_rehearsal.py:788-807`)

**Issue:** `upload_to_r2.py` stores `r2Etag` only in the copy of the manifest it PUTs to R2 (`stored = {**manifest, "r2Etag": etag}`, line 339). It never writes the etag into the local `docs/data/zones/releases/<id>.json` or into `cloudflare/releases/<id>/release.json`.

The rehearsal decides between "resume" and "upload" by reading the **local** manifest (`if manifest.get("r2Etag")`). After README step 19, that manifest still has `r2Etag: null`, so step 20:
1. calls `upload_release`;
2. passes every local refusal (no `r2Etag`, not active, bundle etag null);
3. sends a conditional PUT that R2 refuses with 412;
4. raises `UploadRefused`, so the rehearsal stops.

The error tells the operator to use `--verify-only`. That re-reads the object but records nothing locally, so the next attempt fails the same way. The only way forward is to hand-edit two JSON files, which `cloudflare_d1_setup.md` §5 describes but the README table and the website's "Regenerating" list leave out.

`runtime-contracts.md:450` makes it worse. It says of `upload_to_r2.py` that "Only then is the etag written into the bundle and the manifest", which that script does not do. Before this change the second upload silently replaced the object (harmless at that point, because no bundle had pinned it). Now the sequence fails closed with no tool path forward.

**Fix:** Pick one:
- Have `upload_to_r2.py` record the verified etag locally after `verify_release`, reusing `zone_release_rehearsal.write_etag` (null to etag only, refusing a different value). Then the rehearsal takes its resume branch.
- Or make the README and website state that steps 19 and 20 are alternatives: the rehearsal uploads by itself. Also correct `runtime-contracts.md:450` to say who writes the etag.

```python
# upload_to_r2.main, after verify_release succeeds and the manifest PUT is stored
from zone_release_rehearsal import write_etag, RehearsalPaths  # or a small shared helper
write_etag(paths_for(args.release_id), etag)
```

### WR-02: Any failure after a successful `zones.bin` write leaves the release id stuck, and `releases/<id>/manifest.json` is never stored

**File:** `scripts/upload_to_r2.py:333-341`, `scripts/zone_release_rehearsal.py:788-807`

**Issue:** The binary is written first, under a conditional write. If the step after it fails, the id is stuck. Examples:
- `verify_release` fails because the streamed 750 MB GET times out (`read_timeout=900`);
- `put_manifest` fails transiently.

What happens next:
- **Re-running the upload:** refused with 412 on `zones.bin`, because the object exists.
- **`--verify-only`:** checks the object but never PUTs `manifest.json` and never records the etag.
- **The rehearsal:** if the upload succeeded but the verify step failed, `write_etag` never ran, so the rehearsal hits the same 412. If `write_etag` ran but `put_manifest` failed, the rehearsal's resume branch (`if manifest.get("r2Etag")`) never PUTs the manifest either. `releases/<id>/manifest.json` then stays missing for good, although every guide lists it as an output of the release.

No tool can finish a half-done release. The operator has to burn the id and start a full rebuild, because `build` now refuses the existing local release directory.

**Fix:** Add a resume mode (for example `--resume-existing`). When the binary key exists, it HEADs and SHA-verifies the object against the local manifest, adopts its etag only if size and SHA-256 match, records the etag locally (WR-01), and then PUTs `manifest.json` with `If-None-Match: *`, treating 412 as "already stored". Make the rehearsal's resume branch PUT the manifest the same way when it is absent.

### WR-03: The overwrite protection rests on R2 honouring `If-None-Match: *` on `CompleteMultipartUpload`, which has never been exercised

**File:** `scripts/upload_to_r2.py:241-258`, `scripts/test_zone_release_rehearsal.py:122-164`

**Issue:** No production upload has ever sent the condition:
- The only production upload (`zr-20261210-legacy-1`) was a single PUT made before this change.
- Every test uses `FakeS3`, which implements exactly the semantics the code assumes.
- `upload_to_r2.py` defaults to multipart (`DEFAULT_PART_MIB = 64`), where the condition is checked only at completion.

The local guards cover releases this checkout already knows about. A release that was uploaded but not yet recorded locally (the WR-01 state), or one recorded only in another checkout, is protected by the R2 condition alone. If R2 ignores that header on `CompleteMultipartUpload`, the object is silently replaced and its etag changes. That is the CR-01 failure mode, as soon as any bundle pins the old etag.

Even when R2 does honour the header, the refusal comes only after every part has been sent: about 12 Class A operations and 750 MB of transfer, wasted.

**Fix:** Before `create_multipart_upload` or the single PUT, send one `head_object`. Require a 404 and treat any 200 as `existing_object_refusal(key)`. It costs one Class B and makes the refusal independent of R2's conditional-write support. Keep `IfNoneMatch="*"` as the guard against races. Record in the release guide whether R2's handling of the condition on multipart completion has been confirmed, for example with a one-time capped check against a scratch key that the owner approves.

```python
try:
    s3.head_object(Bucket=bucket, Key=key)
    raise existing_object_refusal(key)
except ClientError as error:
    if error.response.get("ResponseMetadata", {}).get("HTTPStatusCode") != 404:
        raise
```

### WR-04: The accuracy documents say "zones 1 to 6" and "zones 7 to 9 not validated", but the bands are the previous release's zone at each station

**File:** `docs/astr_zone_scale.md:276`, `docs/astr_zone_scale.md:290-301`, `website/content/zone-scale.mdx:179-185`, `website/content/light-pollution.mdx:163`, `website/content/data/zone-accuracy.json` (`"zones": "1 to 6"`), `docs/execution-readiness.md:55`, `docs/next-steps.md:19` (band rule in `scripts/calibrate_zones.py:168-169`, `200-203`)

**Issue:** `read_stations` assigns each station's band from `stored(records, cell)` on `checked_records()`, which opens the **legacy dataset** (`legacy-unversioned`). The band is not the station's measured zone and not the live release's zone.

The evaluation's own confusion matrix for the 130 accuracy stations (`fallback-nearfield-evaluation.json` `heldOut.overall.release.confusion`, rows observed and columns predicted, `zone_validation.py:103`) shows:
- 17 of the 130 stations have a **measured** zone of 7 to 9 (row sums 9, 5 and 3);
- the live release predicts zone 7 at one of them.

Across all 167 stations, `feasibility.json` `observedBands` puts 51 stations in zones 7 to 9, not 37.

So "The field the release stores, at 130 stations … zones 1 to 6" is false under either natural reading. "Zones 7 to 9 are not validated: their 37 stations…" tells a user that the live release's zone 7 to 9 cells have no measurement. In fact measured zone 7 to 9 stations are inside the accuracy figures, and the 37 are stations the *old* release put in zone 7 or above.

The earlier documents said "bands" without a basis. The rewrite turned that into a specific and wrong claim about zones. It also cannot be corrected within the new rules: `check-docs.mjs` bans "previous release" and "legacy-unversioned" in `zone-scale.mdx` and `light-pollution.mdx`, and `test_zone_docs_consistency.py` bans both in `astr_zone_scale.md`.

**Fix:** Describe the bands by their real basis, for example "stations grouped by the zone of the reference dataset used for stratification (`feasibility.json`)", and drop "zones 1 to 6" from the accuracy statement and from `zone-accuracy.json`. If the owner wants the band basis named, allow it as a narrow exception to the journey markers. Or re-stratify by observed zone in a new evaluation and publish that. Do not keep wording that the data contradicts.

### WR-05: `build` and `resume` still run a full multi-hour build for an id that `publish` will reject

**File:** `scripts/build_zone_release.py:1792-1794`, `1698-1699`

**Issue:** The new comment says "refuse an id that cannot be published before any configuration or tile work". The pre-check only calls `refuse_existing_release_id`, which looks at reserved and existing ids. Two cases still pass it:
- an id that fails `RELEASE_ID` (for example `zr-2026-legacy-1`);
- an id whose `-cal-` or `-legacy-` part does not match `config.chain`.

Both run tiles, merge and every release check, and are rejected only in `publish`.

**Fix:**
```python
if args.mode in ("build", "resume"):
    refuse_existing_release_id(args.release_id)
    if not RELEASE_ID.match(args.release_id):
        raise BuildError("Release id does not follow the contract pattern")
config = config_from_report(args.tile)
if args.mode in ("build", "resume") and ("-cal-" in args.release_id) != (config.chain == "calibrated"):
    raise BuildError("Release id does not match this build's chain")
```

## Info

### IN-01: `scripts/README.md` points to a section that no longer exists

**File:** `scripts/README.md:69`
**Issue:** "see `docs/astr_zone_scale.md` section 7.5". The rewrite removed §7.5 and the F1 to F8 decomposition. §7 is now "Accuracy" with no subsections.
**Fix:** Point at `docs/data/zones/fallback-nearfield-evaluation.json` (`decomposition`, `preregistrationDeviation`), or drop the reference.

### IN-02: The reference pages no longer say the release misses its recorded accuracy targets

**File:** `website/content/light-pollution.mdx:163`, `docs/astr_zone_scale.md:276-288`
**Issue:** The evaluation the documents cite records `targets: {absBias: 0.1, rmse: 0.3}` and `meetsTargets: false` (bias +0.151, RMSE 1.015). The earlier "Measured limits" bullet said this plainly. The rewrite removed it as history. The website's own rules (`website/AGENTS.md`) say to "state the facts about today's code plainly, including bad ones".
**Fix:** If the owner agrees, add one sentence such as "It does not meet the 0.10 bias and 0.30 RMSE targets recorded in the evaluation". It is a fact about the live data, not about how the release came about.

### IN-03: The website check ties the accuracy data to `ACTIVE_RELEASE` but not the places data, and checks only two fields of each place row

**File:** `website/scripts/check-docs.mjs:838-886`
**Issue:**
- `acc.release === ACTIVE_RELEASE` is asserted, but `places.release` is not, so the "live release" places table could go stale silently after a flip.
- The row comparison checks only `name` and `zone`, while the provenance claims `implicit` and `nearestKeptStationKm` are copied unrounded. They match today; I verified all 25 rows.
- `placesRepo` and `accRepo` are the same expression computed twice.

**Fix:** Assert `places.release === active`. Compare `landmark`, `coverage`, `implicit` and `nearestKeptStationKm` with the original. Compute the repository check once.

### IN-04: The rehearsal's refusal reads the real repository, not `paths.root`, and the upload does not validate the id format

**File:** `scripts/zone_release_rehearsal.py:795`, `scripts/upload_to_r2.py:155-173`
**Issue:**
- `upload_release(...)` is called without `root=paths.root`, so the refusal reads `REPO_ROOT`'s `wrangler.toml` and bundles while the rest of the rehearsal works on `paths.root`. The rehearsal tests therefore depend on the live repository state; they pass only because `NEW = "zr-20990101-legacy-1"` is not active or bundled there.
- `upload_to_r2.py` builds keys and paths from an unvalidated `--release-id`. The traversal case is caught today only by accident, through the bundle path resolving.

**Fix:** Pass `root=paths.root`. In `upload_to_r2`, check the id against `^zr-[0-9]{8}-(cal|legacy)-[1-9][0-9]*$` before anything else.

### IN-05: A failure part-way through `publish` uses up the id and leaves files behind

**File:** `scripts/build_zone_release.py:1712-1742`
**Issue:** `os.replace(merged.bin → data/zones/releases/<id>/zones.bin)` runs before `write_bundle`, the reads of `reference-atmosphere.json`, the verified-dark list and the manifest write. A failure in any later step leaves the release directory, and possibly a bundle, without a manifest. Every retry with that id is then refused. The shards are kept, so `resume` with a new id works, but the orphaned `cloudflare/releases/<id>/` must be removed by hand and nothing says so.
**Fix:** Write into a staging directory and move it into place last, or remove the partial outputs in an `except` block before re-raising.

### IN-06: `ZonePlacesTable` builds its own table markup, and imports appear in the middle of the module

**File:** `website/src/components/docs/demos/sky-tables.tsx:281`, `327`, `348-377`
**Issue:** The website rules say to use `DocTable` and not to build one-off equivalents. `ZonePlacesTable` copies DocTable's figure, wrapper and caption markup by hand. The two JSON `import`s sit after code, mid-file. They are hoisted, so this works, but it is unusual.
**Fix:** Render the table through `DocTable` (cells are plain strings here), and move the imports to the top.

### IN-07: The conditional writes need a recent botocore, which is not pinned

**File:** `scripts/upload_to_r2.py:239,258,291`, `scripts/requirements.txt`
**Issue:** `IfNoneMatch` on `put_object` and `complete_multipart_upload` exists only in botocore releases from the 2024 conditional-writes update onward. `requirements.txt` does not list boto3 or botocore at all. With an older botocore the parameter fails validation. On the multipart path that happens only at completion, after every part has been uploaded and spent.
**Fix:** Add `boto3` and `botocore` with a minimum version to the scripts' requirements, or check `'IfNoneMatch' in s3.meta.service_model.operation_model('CompleteMultipartUpload').input_shape.members` before the first write.

---

_Reviewed: 2026-12-12_
_Reviewer: Claude (gsd-code-reviewer)_
_Depth: standard_
