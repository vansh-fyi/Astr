---
phase: 14-rebuilt-and-validated-zone-release
plan: "27"
subsystem: infra
tags: [r2, s3, boto3, if-none-match, release-immutability, cr-01, g-14-3]

requires:
  - phase: 14-rebuilt-and-validated-zone-release
    provides: "14-17/14-20 upload tool, rehearsal runner and live release zr-20261210-legacy-1 with its bundled single-PUT etag"
provides:
  - "scripts/upload_to_r2.py never replaces an existing release object: local refusals plus If-None-Match '*' on every write"
  - "refuse_existing_release(release_id, manifest, *, root) and is_refused_write(error) helpers"
  - "FakeS3 that models If-None-Match '*' with a botocore ClientError 412"
affects: [14-29, zone-release-upload, r2-guide]

actuals:
  tokens: 7577
  tasks: 2
  commits: 3
plan_head_before: 5cc7a1d083efc6a8ea7a4297a62db216025bb653
plan_head_after: c279e191afa3416941b1bd4a421c83f324d90a9e

tech-stack:
  added: []
  patterns:
    - "Conditional R2 writes: IfNoneMatch='*' on put_object and complete_multipart_upload; a 412/PreconditionFailed ClientError maps to UploadRefused"
    - "Local refusal before any request, read from a root keyword so tests use a temporary tree"

key-files:
  created:
    - .planning/phases/14-rebuilt-and-validated-zone-release/red-evidence/14-27-task2-red.json
  modified:
    - scripts/upload_to_r2.py
    - scripts/test_zone_release_rehearsal.py

key-decisions:
  - "Refusal order: manifest r2Etag, then legacy-unversioned (ROLLBACK_RELEASE_ID), then ACTIVE_RELEASE (anchored regex, comments ignored), then a bundle release.json with a non-null etag; a missing wrangler.toml or line, or a bundle with etag null, is not a refusal"
  - "A refused conditional write is recognised by Error Code PreconditionFailed or HTTP 412, read through dict get calls on a botocore ClientError only"
  - "main() runs the local refusal before the plan lines, so --dry-run reports it; --verify-only skips it"
  - "A bundle release.json that is not a JSON object fails closed with UploadRefused"

patterns-established:
  - "Release ids are single-use: re-running an upload for an existing id is refused locally or by R2, never sent as a replacing write"

requirements-completed: ["ZREL-03", "ZREL-04"]

coverage:
  - id: D1
    description: "A manifest with r2Etag is refused before any request, in upload_release and in main() (confirm, default part size and --dry-run), exit 2"
    requirement: "ZREL-04"
    verification:
      - kind: unit
        ref: "scripts/test_zone_release_rehearsal.py#UploadTest.test_a_manifest_with_an_etag_is_refused_before_any_request"
        status: pass
    human_judgment: false
  - id: D2
    description: "The single PUT of zones.bin is conditional; an existing object is refused with UploadRefused and left unchanged; main() exits 2 naming the key and 'single-use' without building a real boto3 client"
    requirement: "ZREL-04"
    verification:
      - kind: unit
        ref: "scripts/test_zone_release_rehearsal.py#UploadTest.test_an_existing_object_is_refused_by_the_conditional_put_and_left_unchanged"
        status: pass
      - kind: unit
        ref: "scripts/test_zone_release_rehearsal.py#UploadTest.test_main_refuses_an_existing_object_with_exit_code_2"
        status: pass
      - kind: unit
        ref: "scripts/test_zone_release_rehearsal.py#UploadTest.test_a_fresh_release_uploads_with_one_conditional_put"
        status: pass
    human_judgment: false
  - id: D3
    description: "Multipart completion and the manifest PUT are conditional; a refused completion is aborted then refused; an existing manifest is refused and unchanged"
    requirement: "ZREL-04"
    verification:
      - kind: unit
        ref: "scripts/test_zone_release_rehearsal.py#UploadTest.test_multipart_completion_is_conditional"
        status: pass
      - kind: unit
        ref: "scripts/test_zone_release_rehearsal.py#UploadTest.test_a_refused_multipart_completion_is_aborted_then_refused"
        status: pass
      - kind: unit
        ref: "scripts/test_zone_release_rehearsal.py#UploadTest.test_the_manifest_put_is_conditional_and_an_existing_manifest_is_refused"
        status: pass
    human_judgment: false
  - id: D4
    description: "Bundled-with-etag, ACTIVE_RELEASE and legacy-unversioned ids are refused with no request on a temporary root; a null-etag bundle and a missing wrangler.toml or line are not refused; refusal text is redacted"
    requirement: "ZREL-03"
    verification:
      - kind: unit
        ref: "scripts/test_zone_release_rehearsal.py#LocalRefusalTest (6 tests)"
        status: pass
    human_judgment: false
  - id: D5
    description: "The existing upload and rehearsal tests still pass (fresh id with null r2Etag uploads as before; --verify-only path unchanged)"
    verification:
      - kind: unit
        ref: "scripts/.venv/bin/python scripts/test_zone_release_rehearsal.py (40 tests, OK)"
        status: pass
    human_judgment: false

duration: 4min
completed: 2026-12-11
status: complete
---

# Phase 14 Plan 27: R2 upload refuses to overwrite an existing release Summary

**scripts/upload_to_r2.py now refuses an already-uploaded, active, rollback or bundled-with-etag release id before any request, and every R2 write (single PUT, multipart completion, manifest PUT) carries If-None-Match '*' so a 412 becomes UploadRefused instead of replacing the live object (CR-01 half of G-14-3).**

## Performance

- **Duration:** about 4 min
- **Started:** 2026-12-11T12:48:20Z
- **Completed:** 2026-12-11T12:51:55Z
- **Tasks:** 2 of 2
- **Files modified:** 3 (2 scripts, 1 RED evidence record)

## Accomplishments

- `refuse_existing_release(release_id, manifest, *, root=REPO_ROOT)` refuses, before any request and in this order: a manifest with `r2Etag`; `legacy-unversioned` (`ROLLBACK_RELEASE_ID`); the id named by `ACTIVE_RELEASE` in `cloudflare/wrangler.toml` (anchored regex, comments ignored); an id whose `cloudflare/releases/<id>/release.json` has a non-null etag. It is called at the start of `upload_release` (right after `check_local`) and in `main()` before the plan lines, so `--dry-run` reports it too. `--verify-only` skips it.
- `put_object` (zones.bin), `complete_multipart_upload` and the manifest `put_object` send `IfNoneMatch="*"`. `is_refused_write` recognises a botocore `ClientError` with Error Code `PreconditionFailed` or HTTP 412. That case becomes `UploadRefused` naming the key ("An existing object is never replaced and a release id is single-use; use --verify-only to read it."). An unfinished multipart upload is aborted first. Every other error keeps its `UploadInterrupted` path. All messages go through `redact()`.
- The module docstring now says a release id is single-use and that the upload is not safe to repeat. It lists the four local refusals and the three conditional writes and points to `--verify-only`.
- `zone_release_rehearsal.py` inherits the refusals without any change. It still calls `upload_release` without `root`.

## Task Commits

1. **Task 1 (tracer): the upload command refuses an already-uploaded release and an existing object on the single-PUT path.** `62e08f9` (fix)
2. **Task 2 (TDD): conditional multipart completion and manifest PUT, plus local refusals for bundled, active and rollback ids.**
   - RED: `e6788f7` (test)
   - GREEN: `c279e19` (feat)
   - REFACTOR: none needed

## TDD Gate Compliance

| Plan | RED | GREEN | REFACTOR | Status |
|------|-----|-------|----------|--------|
| 14-27 Task 2 | e6788f7 | c279e19 | none | compliant |

- **RED evidence:** `.planning/phases/14-rebuilt-and-validated-zone-release/red-evidence/14-27-task2-red.json`. The command was `cd scripts && NO_COLOR=1 .venv/bin/python test_zone_release_rehearsal.py` (exit 1, 40 tests: 31 passed, 3 failures, 6 errors). `gsd-tools check tdd-red-evidence` returned `RED_EVIDENCE_OK` (target_test_failed, target `UploadTest.test_a_refused_multipart_completion_is_aborted_then_refused`).
- **Semantic assessment:** this is a valid RED. The target test and two others failed on their planned assertions. The multipart completion and the manifest PUT were sent with `IfNoneMatch` set to None, so the fake replaced the existing key ("UploadRefused not raised"). The six LocalRefusalTest cases errored with TypeError or AttributeError because the `root` keyword and `ROLLBACK_RELEASE_ID` did not exist yet. That is the missing feature, not a fixture or import fault: the module imported and the 31 existing tests passed.
- **GREEN:** all 40 tests pass.

## Files Created/Modified

- `scripts/upload_to_r2.py`: adds `REPO_ROOT`, `ROLLBACK_RELEASE_ID`, `ACTIVE_RELEASE_LINE`, `active_release`, `bundled_etag`, `refuse_existing_release`, `is_refused_write` and `existing_object_refusal`. Makes the three writes conditional, adds the `root` keyword on `upload_release`, calls the refusal in `main()`, and rewrites the docstring.
- `scripts/test_zone_release_rehearsal.py`: adds `precondition_failed()`. FakeS3 now records `conditions` and models If-None-Match '*' on `put_object` and `complete_multipart_upload` (412 ClientError, stored object untouched). Adds 7 UploadTest cases and a 6-case `LocalRefusalTest` that runs on temporary roots. The `main()` tests patch `upload_to_r2.r2_client` to the fake and patch `boto3.client` to raise.
- `.planning/phases/14-rebuilt-and-validated-zone-release/red-evidence/14-27-task2-red.json`: the RED evidence record.

## Checks Run (actual results)

| Check | Result |
|-------|--------|
| Baseline `scripts/.venv/bin/python scripts/test_zone_release_rehearsal.py` before changes | Ran 27, OK |
| Task 1 verify: test file | Ran 31, OK |
| Task 1 verify: `grep -c IfNoneMatch scripts/upload_to_r2.py` >= 1 | ok |
| Offline botocore model check: IfNoneMatch is a member of PutObject and CompleteMultipartUpload | True, True |
| Task 2 RED run | exit 1, 3 failures and 6 errors, RED_EVIDENCE_OK |
| Task 2 verify: test file | Ran 40, OK, with no FAILED, ERROR or Traceback |
| Task 2 verify: IfNoneMatch count >= 3 and `git diff --quiet HEAD -- cloudflare/wrangler.toml cloudflare/releases docs/data/zones/releases` | ok (count 3) |
| Prohibition: diff touches no DEFAULT_PART_MIB, plan_upload, spend or head_object line | no matching changed lines |
| Local CLI dry run on the live id and on legacy-unversioned (`--dry-run`, which builds no client) | both refused locally with exit 2 ("already uploaded ... single-use; use --verify-only") |
| Plan-level `git diff --stat 5cc7a1d..HEAD` | only scripts/upload_to_r2.py, scripts/test_zone_release_rehearsal.py and the RED evidence record |

No production call was made: no Cloudflare, R2, D1 or Worker request, no deploy and no upload. Every test uses FakeS3, and no real boto3 client is built.

## Decisions Made

- The refusal order follows the plan: r2Etag, rollback id, ACTIVE_RELEASE, bundled etag. A missing wrangler.toml or ACTIVE_RELEASE line is not a refusal, and neither is a bundle whose etag is null.
- The local refusal in `main()` runs before the "Planned:" lines, so a refused run prints no plan.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing critical] A malformed bundle release.json fails closed**
- **Found during:** Task 2 (GREEN)
- **Issue:** a `release.json` that parses to something other than a JSON object would have raised AttributeError in `main()`, outside the handled exceptions, and ended in a traceback.
- **Fix:** `bundled_etag` raises `UploadRefused` when the bundle is not a JSON object. Invalid JSON raises ValueError, which `main()` already maps to exit 2. No upload happens in either case.
- **Files modified:** scripts/upload_to_r2.py
- **Verification:** the full test file passes (40 tests).
- **Committed in:** c279e19

**Total deviations:** 1 auto-fixed (Rule 2).
**Impact on plan:** a small fail-closed hardening, with no change in scope.

## Issues Encountered

- The executor's pre-commit protected-branch check reports `main` as protected (`git.base-branch --is-protected main` returns true). This plan ran as the sequential executor on the main working tree, as the orchestrator instructed. The project uses `branching_strategy: none`, and every earlier phase 14 plan committed on main. All three task commits therefore went on `main`, with explicit staging and hooks enabled. No config was changed. The owner may want to set `git.allow_default_branch_commits` or a phase branch so this check passes cleanly.

## Known Stubs

None.

## Threat Flags

None. The change narrows an existing write path and adds no new network surface.

## User Setup Required

None.

## Next Phase Readiness

- The CR-01 overwrite path is closed in the upload tool. Plan 14-29 still covers the builder side (CR-02) and the R2 guide text.

## Self-Check: PASSED

- FOUND: scripts/upload_to_r2.py, scripts/test_zone_release_rehearsal.py, red-evidence/14-27-task2-red.json
- FOUND commits: 62e08f9, e6788f7, c279e19 (3 = `git rev-list --count 5cc7a1d..HEAD`)

---
*Phase: 14-rebuilt-and-validated-zone-release*
*Completed: 2026-12-11*
