---
phase: 14-rebuilt-and-validated-zone-release
plan: "17"
subsystem: infra
tags: [cloudflare-workers, r2, wrangler, zone-release, activation, rollback, sha256, etag, python]

requires:
  - phase: 14-12
    provides: legacy-unversioned verified in R2 (etag c6d5f59b...-8), legacy route on R2, Worker bb6085e1 as the rollback target
  - phase: 14-15
    provides: zr-20261210-legacy-1 manifest, local binary and Worker bundle (etag null)
  - phase: 14-10
    provides: app rehearsal harness (zone_release_rehearsal_test.dart)
provides:
  - zr-20261210-legacy-1 stored at releases/zr-20261210-legacy-1/zones.bin with manifest.json, verified (size and full SHA-256), etag c35e8477a3dc888d4b280d759326968a
  - Release registered in cloudflare/releases/index.js next to legacy-unversioned
  - Live pointer ACTIVE_RELEASE = zr-20261210-legacy-1 (Worker 8b352bfa), committed in wrangler.toml
  - Production rollback rehearsal forward, back and forward, every flip verified (docs/data/zones/rehearsal.json)
  - scripts/upload_to_r2.py (release upload and verify) and scripts/zone_release_rehearsal.py (capped runner) with 27 tests
affects: [14-18, 14-19, 14-20, d1-retirement, zone-release-activation]

actuals:
  tokens: 32000      # chars/4 over the three scripts, rehearsal.json and the small Worker and bundle edits
  tasks: 3
  commits: 3         # MEASURED: git rev-list --count d0866ba..HEAD
plan_head_before: d0866bab4ec7b2747800de221c6e5f11aed9a517
plan_head_after: 7c1e2917fe9e526f83589243420ed5ea2705bafb

tech-stack:
  added: []
  patterns:
    - "Plan every production request ahead with its expected answer from the local release file; count it against a cap before sending"
    - "After each deploy, wait 150 s, confirm 100% in wrangler deployments list, then require three consecutive identity probes outside coverage (no R2 read)"
    - "On any failure after a deploy, roll back to the version recorded at the start and restore wrangler.toml"

key-files:
  created:
    - scripts/zone_release_rehearsal.py
    - scripts/test_zone_release_rehearsal.py
    - docs/data/zones/rehearsal.json
  modified:
    - scripts/upload_to_r2.py
    - cloudflare/worker.test.js
    - cloudflare/releases/index.js
    - cloudflare/releases/zr-20261210-legacy-1/release.json
    - cloudflare/wrangler.toml
    - docs/data/zones/releases/zr-20261210-legacy-1.json

key-decisions:
  - "Owner approval, 2026-12-10, verbatim: \"Approve both now\" to \"Run the production steps (14-12 check, then 14-17 upload, activation and rollback rehearsal)?\". No time window; run now."
  - "The release binary was sent in one PUT (1 Class A), not in 64 MiB multipart parts: multipart (create, 12 parts, complete) plus a manifest PUT needs 15 Class A, over the approved 14. One PUT plus one manifest PUT came to 2 Class A."
  - "The manifest was PUT once, after verification, so the R2 copy equals the committed manifest with r2Etag"
  - "HEAD /download checks pass on status and the identity headers; Content-Length is recorded only (it matched in every check)"
  - "legacy-unversioned stays bundled and stored as the rollback target; no object or bundle was deleted"

patterns-established:
  - "Rehearsal evidence holds every Worker version, every request's outcome and latency, the counts against the caps, and D-15 (a) to (d)"

requirements-completed: ["ZREL-03", "ZREL-04"]

coverage:
  - id: D1
    description: "Release object uploaded under releases/zr-20261210-legacy-1/, verified by a HEAD (size) and a full etag-pinned streamed SHA-256 read against the manifest, etag written to the bundle and manifest before any flip (D-14)"
    requirement: "ZREL-03"
    verification:
      - kind: other
        ref: "zone_release_rehearsal.py --confirm, step 'verify object' (etag c35e8477..., size 752958836, sha256 95940781..., local MD5 matches)"
        status: pass
      - kind: unit
        ref: "scripts/test_zone_release_rehearsal.py#test_size_or_hash_mismatch_of_the_stored_object_stops_without_a_flip, #test_upload_refuses_when_the_local_hash_differs_from_the_manifest"
        status: pass
    human_judgment: false
  - id: D2
    description: "Pointer flipped forward, back to legacy-unversioned and forward again in production, each flip verified against the local release files (active lookups, legacy projection, pinned lookups, pinned downloads), within the approved caps (D-15a)"
    requirement: "ZREL-04"
    verification:
      - kind: other
        ref: "Plan verify 1: python -c \"...counts and d15 a-d...\" printed: ok zr-20261210-legacy-1"
        status: pass
      - kind: other
        ref: "wrangler deployments list: 8b352bfa-a5aa-491b-adc0-7f6968b3cbd3 at 100% (2026-12-10T18:14:03Z)"
        status: pass
    human_judgment: false
  - id: D3
    description: "Fail-closed runner: interrupted upload, size or hash mismatch, etag mismatch at lookup, verification mismatch, probe failure and budget overrun stop without flipping or roll back to the recorded version (D-15b)"
    requirement: "ZREL-04"
    verification:
      - kind: unit
        ref: "scripts/test_zone_release_rehearsal.py (27 tests OK)"
        status: pass
      - kind: unit
        ref: "flutter test --no-pub test/features/data_layer/zone_release_rehearsal_test.dart (All tests passed, +8)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Final pointer committed: ACTIVE_RELEASE = zr-20261210-legacy-1 in wrangler.toml, both releases registered, Worker tests pass"
    requirement: "ZREL-03"
    verification:
      - kind: other
        ref: "grep -n 'ACTIVE_RELEASE = \"zr-' cloudflare/wrangler.toml (line 17)"
        status: pass
      - kind: unit
        ref: "cd cloudflare && npx vitest run (25 of 25)"
        status: pass
    human_judgment: false

duration: 21min
completed: 2026-12-10
status: complete
---

# Phase 14 Plan 17: Release activation and rollback rehearsal Summary

**zr-20261210-legacy-1 is live. It was uploaded, verified by a full SHA-256 read (etag c35e8477…) and activated. The pointer flipped forward, back to legacy-unversioned and forward again in production (Workers 84790bc6, 9b727e1e, 8b352bfa), and all 120 lookups and download checks matched the local release files. The run used 129 Worker requests, 110 Class B, 2 Class A and 3 deploys.**

## Owner approval (Task 2)

Quoted verbatim, with its date:

- **2026-12-10:** the owner answered **"Approve both now"** to **"Run the production steps (14-12 check, then 14-17 upload, activation and rollback rehearsal)?"**
- **Time window:** none was given. The owner approved running now.
- **Budget presented with it** (treated as hard caps):
  - upload: about 12 Class A parts at 64 MiB plus 2 manifest puts;
  - verification: 1 HEAD and 1 full GET;
  - 3 deploys;
  - at most 150 Worker requests and at most 120 Class B for verified lookups;
  - no health or stats calls.

### Evidence presented for the gate

- **Calibration:** `calibration-report.json` adoption is false. The chain is legacy-ladder (the D-04 fallback), with model `astr-zone-legacy-ladder-1`. Its SHA-256 (752a98de…) equals the manifest's.
- **Release checks (14-15):** every check passes:
  - header, sorted, records and coverage;
  - holes: 2,304 flagged cells, all verified dark;
  - perimeter: 0 violations;
  - audit: 200 sampled, 0 mismatches.
- **Pilot:** `pilot-passed`. Its SHA-256 (4608ab3a…), fingerprint and check source equal the manifest's.
- **Recheck (14-16):** published in `recheck-25.json`.
- **D1 versus R2 (14-12):** identical on 201 of 201.
- **App harness (plan 10):** passed (+8).

The runner checked all of these as preconditions before sending anything.

## Performance

- **Duration:** about 21 min, from 17:56Z (start) to 18:17Z, on 2026-12-10.
- **Production run:** 18:04:12Z to 18:16:55Z.
- **Tasks:** 3 of 3.
- **Files:** 3 created, 6 modified.

## Production timeline (UTC, 2026-12-10)

| Time | Step | Result |
|---|---|---|
| 18:04:25 | Preflight | Runner tests OK; app harness all passed; wrangler whoami OK |
| 18:04:27 | Rollback target recorded | bb6085e1-597b-460b-b438-8eca572a323f (100%) |
| 18:05:53 | Upload (one PUT) | releases/zr-20261210-legacy-1/zones.bin |
| 18:07:17 | Object verified | 752,958,836 bytes; SHA-256 95940781…; etag c35e8477a3dc888d4b280d759326968a; local MD5 matches |
| 18:07:17 | Manifest stored, release registered | releases/…/manifest.json; index.js holds both releases |
| 18:07:21 | vitest and bundle | 25 of 25; Total Upload 1,420.97 KiB |
| 18:07:36 | Deploy forward-1 | 84790bc6; 150 s, then 100%; 3 of 3 probes; 48 of 48 equal |
| 18:10:51 | Deploy back | 9b727e1e (legacy-unversioned); 3 of 3 probes; 48 of 48 equal |
| 18:14:09 | Deploy forward-2 | 8b352bfa; 3 of 3 probes; 24 of 24 equal |
| 18:16:55 | Evidence written | Pointer committed in wrangler.toml |

Each phase sent these checks:

- the schema-2 active lookup and the legacy route for each sampled cell. The sample has 16 stored cells (two per zone, 2 to 9), 3 absent cells inside coverage and 2 outside;
- explicitly pinned schema-2 lookups of the other release;
- HEAD /download (legacy, pinned to legacy-unversioned);
- HEAD /download?schema=2&release=zr-20261210-legacy-1.

**Results:** 0 halfway cases and 0 mismatches. The legacy route answered within Bortle 1 to 9, the prior client's nine-zone vocabulary. The legacy download stayed on legacy-unversioned (ASTR v1 bytes) in every phase.

## Budget accounting

| Item | Approved cap | Used |
|---|---|---|
| Worker requests | 150 | 129 (120 verified, 9 probes) |
| Class B, lookups | 120 | 108 (upper bound: every inside-coverage lookup and download counted as one R2 read) |
| Class B, object verification | 1 HEAD + 1 GET | 2 |
| Class A | about 12 parts + 2 manifest puts | 2 (1 PUT for the binary, 1 manifest PUT) |
| Deploys | 3 | 3 |
| Health or stats calls | 0 | 0 |

Every request was counted before it was sent. wrangler `deployments list` and `whoami` are Cloudflare API reads, not Worker or R2 operations. After the run, one more `deployments list` confirmed the end state.

## Latency (D-13b, from this machine)

Inside coverage only; each request is one ranged R2 read.

| Reads | n | Median | p95 |
|---|---|---|---|
| First (forward-1) | 41 | 549.9 ms | 1,102.5 ms |
| Back (legacy-unversioned) | 41 | 546.6 ms | 924.1 ms |
| Repeat (forward-2, same cells) | 20 | 515.4 ms | 1,179.8 ms |

Repeat reads are not materially faster, which is consistent with no edge cache (budget file: `edgeCache: false`).

## D-15

- **(a) Passed.** All three flips were verified.
- **(b) Passed.**
  - 27 runner tests with fakes. The fakes cover an interrupted upload, a size or hash mismatch, an etag mismatch at lookup, a verification mismatch, probe failure and budget overrun. Each test checks that wrangler.toml and the live version stay on the last compatible release.
  - The app harness also passed.
- **(c) Passed.** `zone_release_rehearsal_test.dart` reported "All tests passed!" (+8).
- **(d) Passed.** Every count is within the caps and far inside the free tier.

## Accomplishments

- `scripts/upload_to_r2.py` takes:
  - `--release-id`, `--manifest`, `--file`, `--verify-only`, `--part-mib`, `--dry-run` and `--confirm`.

  It writes only `releases/<id>/zones.bin` and `releases/<id>/manifest.json`. It refuses if the local size or SHA-256 differs from the manifest. It verifies the stored object by one HEAD and one etag-pinned streamed GET, and it redacts credential values from every error.
- `scripts/zone_release_rehearsal.py` runs these steps in order:
  1. preconditions;
  2. preflight;
  3. record the rollback target;
  4. upload, then verify;
  5. write the etag, store the manifest, register the release;
  6. run vitest and check the bundle size;
  7. three verified flips;
  8. commit the pointer.

  Safeguards:
  - hard caps on every count;
  - `--dry-run` sends nothing;
  - only `/zone/` and HEAD `/download` URLs are ever built;
  - on any failure after a deploy, it rolls back to the recorded version.
- The new release is live with a verified identity. legacy-unversioned remains bundled and stored as the rollback target.

## Task Commits

1. **Task 1: tooling and tests:**
   - `8eafabd` feat: upload, runner and 27 tests; worker.test.js /health accepts several releases.
   - `98dee67` fix: object verification counted against its own Class B allowance; MD5 recorded only.
2. **Task 2: owner approval.** Given in advance ("Approve both now", 2026-12-10). No commit.
3. **Task 3: production run.** `7c1e291` feat: etag, registry, pointer and rehearsal evidence.

**Plan metadata:** not committed (`commit_docs: false`).

## Files Created/Modified

- `scripts/upload_to_r2.py`: release upload and verification (rewritten; the env-var contract and `get_file_sha256` are kept).
- `scripts/zone_release_rehearsal.py`: the capped runner.
- `scripts/test_zone_release_rehearsal.py`: 27 tests with a fake R2, Worker and subprocess.
- `cloudflare/worker.test.js`: the /health test accepts more than one bundled release.
- `cloudflare/releases/index.js`: registers legacy-unversioned and zr-20261210-legacy-1.
- `cloudflare/releases/zr-20261210-legacy-1/release.json`: `etag` c35e8477a3dc888d4b280d759326968a.
- `docs/data/zones/releases/zr-20261210-legacy-1.json`: `r2Etag` with the same value. This is also the copy stored in R2.
- `cloudflare/wrangler.toml`: `ACTIVE_RELEASE = "zr-20261210-legacy-1"`.
- `docs/data/zones/rehearsal.json`: the production evidence.

## Decisions Made

See `key-decisions` in the frontmatter.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Upload method changed to stay within the approved Class A**
- **Found during:** Task 1, while counting Class A in advance.
- **Issue:** The plan's multipart upload needs 14 Class A: one create, 12 parts of 64 MiB and one complete. The plan's manifest upload adds at least one more, so the total is 15 or more. That is over the approved "about 12 parts plus 2 manifest puts", which the budget file records as 14.
- **Fix:**
  - The runner sends the binary in one PUT; R2 accepts up to about 5 GiB in a single upload. One manifest PUT follows verification: 2 Class A in total.
  - Multipart is still supported (`--part-mib`), and the dry run reports any plan over the cap.
  - The authority on integrity, the full SHA-256 read, is unchanged.
- **Committed in:** 8eafabd

**2. [Rule 1 - Bug] Object verification was charged to the lookup Class B counter**
- **Found during:** Task 1 review, before any production call.
- **Fix:** The HEAD and GET spend the separate allowance of 2. A test checks that lookups and the object have separate counts.
- **Committed in:** 98dee67

**3. [Rule 3 - Blocking] The Worker /health test asserted exactly one bundled release**
- **Fix:** The test now asserts that legacy-unversioned is among the bundled releases. Without this change, vitest would fail after registration and the runner would stop before deploying.
- **Committed in:** 8eafabd

**Total deviations:** 3 auto-fixed (1 Rule 1, 2 Rule 3).
**Impact:** The production steps, caps and order are as approved. The Class A spend was 2 against an approved 14.

## Issues Encountered

- The executor hit a usage limit after the production run had completed and before the evidence commit. The coordinator confirmed that 8b352bfa is at 100%, which is the intended end state. On resuming, only read-only checks were run: `deployments list`, vitest and the runner tests. No further production request was sent.

## Threat Flags

None. No new endpoint or trust-boundary surface was added; the runner only reads the existing routes.
- **T-14-35:** the object was verified before the etag was bundled.
- **T-14-36:** caps were in force and the previous release stays usable.
- **T-14-37:** credentials came from env vars only and none appears in any file or log (checked).
- **T-14-38:** every version id is recorded and the pointer is committed.

## User Setup Required

None.

## Next Phase Readiness

- **14-18 (D1 retirement):** it can rely on the legacy route being served from R2 on the new release, with rollback rehearsed both ways.
- **Rollback, either of these:**
  - `wrangler rollback 9b727e1e-ae0c-4dc1-8a34-00110ad79c35`, the version that serves legacy-unversioned with both releases bundled;
  - set `ACTIVE_RELEASE = "legacy-unversioned"` and deploy.
- **Pre-plan Worker:** bb6085e1.
- **R2 token:** it still has Object Read & Write (noted in 14-12). The owner may narrow it now that the upload is done.

---
*Phase: 14-rebuilt-and-validated-zone-release*
*Completed: 2026-12-10*

## Self-Check: PASSED

- FOUND: scripts/zone_release_rehearsal.py, scripts/test_zone_release_rehearsal.py, docs/data/zones/rehearsal.json, and this SUMMARY.
- FOUND on HEAD: 8eafabd, 98dee67 and 7c1e291 (`git rev-list --count d0866ba..HEAD` = 3).
- Plan verify 1 printed "ok zr-20261210-legacy-1".
- Plan verify 2: vitest 25 of 25.
- Plan verify 3: `wrangler.toml:17: ACTIVE_RELEASE = "zr-20261210-legacy-1"`.
- The release.json etag is non-null and equals the manifest's r2Etag.
- index.js registers both releases.
- `wrangler deployments list` shows 8b352bfa at 100%.
- No credential value is present in any committed file or in the run log.
- website/content/zone-scale.mdx and .planning/ were not staged, and no release binary was staged.
