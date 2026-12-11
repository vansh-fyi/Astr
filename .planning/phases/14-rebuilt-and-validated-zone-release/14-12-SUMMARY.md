---
phase: 14-rebuilt-and-validated-zone-release
plan: "12"
subsystem: infra
tags: [cloudflare-workers, r2, d1, wrangler, zone-release, sha256, etag]

requires:
  - phase: 14-02
    provides: free-tier budget for the D1-versus-R2 sample
  - phase: 14-07
    provides: Worker schema-2 route serving etag-pinned ranged reads, LEGACY_BACKEND switch
provides:
  - Verified R2 etag for legacy-unversioned (c6d5f59b6a5902ee08c54c2a2cd8863c-8) in the bundle and manifest
  - Production D1-versus-R2 evidence (docs/data/zones/d1-r2-comparison.json), clean re-run verdict identical, first run kept
  - Legacy zone route served from R2 in production (Worker bb6085e1, LEGACY_BACKEND r2)
  - Recorded rollback target 8ab24437-ff9d-4240-8648-2c37c167776c, rehearsed once in production
affects: [14-17, 14-18, d1-retirement, legacy-route-backend]

actuals:
  tokens: 20800
  tasks: 3
  commits: 2
plan_head_before: d0752c9763ed5feb3dd8a9d409240c39b119cea9
plan_head_after: d0866bab4ec7b2747800de221c6e5f11aed9a517

tech-stack:
  added: []
  patterns:
    - "Verify a production object by one full streamed SHA-256 read before bundling its etag"
    - "After each deploy, wait at least 120 s, confirm 100% in wrangler deployments list, and probe the new route before comparing"
    - "Record every production request against an owner-approved budget in the evidence file"

key-files:
  created:
    - docs/data/zones/d1-r2-comparison.json
  modified:
    - cloudflare/wrangler.toml
    - cloudflare/releases/legacy-unversioned/release.json
    - docs/data/zones/releases/legacy-unversioned.json
    - cloudflare/worker.test.js

key-decisions:
  - "Legacy route switched to R2 (LEGACY_BACKEND r2) after the owner-approved clean re-run was identical: 201 of 201 pairs, 0 halfway, 25 of 25 spot lookups"
  - "First run (verdict different, 14 rows answered by the pre-deploy Worker during propagation) was rolled back and is kept in the evidence under firstRun, never hidden"
  - "Deploy propagation rule: wait at least 120 s and confirm 100% before any production comparison"
  - "D1 stays bound; retirement remains plan 18 (D-14a, Pitfall 8)"

patterns-established:
  - "Propagation gate: comparisons start only after the new version is confirmed at 100% and schema-2 probes return schema-2 identity"

requirements-completed: [ZREL-03, ZREL-04]

coverage:
  - id: D1
    description: "zones.db in R2 verified against the legacy manifest (size and SHA-256 from one full GET); etag written to bundle and manifest"
    requirement: "ZREL-03"
    verification:
      - kind: other
        ref: "scripts/zone_release_compare.py verify-object --confirm (exit 0, 2026-12-10T17:30:10Z)"
        status: pass
      - kind: unit
        ref: "cloudflare/worker.test.js#streams the verified zones.db from R2, pinned by etag"
        status: pass
    human_judgment: false
  - id: D2
    description: "Bounded D1-versus-R2 production sample identical on the clean re-run, recorded within budget with both runs"
    requirement: "ZREL-04"
    verification:
      - kind: other
        ref: "scripts/.venv/bin/python -c \"...d['counts']['workerRequests']<=500 and d['counts']['classB']<=226...\" (prints: identical)"
        status: pass
    human_judgment: false
  - id: D3
    description: "Legacy route switched to R2 only after the identical verdict; 25 spot lookups on the R2-backed legacy route passed"
    verification:
      - kind: other
        ref: "zone_release_compare.py compare --spot --confirm (Spot check passed); wrangler deployments list shows bb6085e1 at 100%"
        status: pass
      - kind: unit
        ref: "cd cloudflare && npx vitest run (25 of 25)"
        status: pass
    human_judgment: false

duration: 29min
completed: 2026-12-10
status: complete
---

# Phase 14 Plan 12: D1-versus-R2 Validation Summary

**R2 legacy object verified by a full SHA-256 read. A clean production re-run matched D1 on 201 of 201 sampled cells, so the legacy zone route now serves from R2 (Worker bb6085e1), with 25 of 25 spot lookups passing.**

## Performance

- **Duration:** about 29 min of production work, 2026-12-10T17:18:30Z to 17:47:00Z. Task 1 was committed on 2026-12-09.
- **Started:** 2026-12-10T17:18:30Z (Task 3)
- **Completed:** 2026-12-10T17:47:00Z
- **Tasks:** 3 of 3
- **Files modified:** 5 in Task 3 (2 in Task 1)

## Owner Replies (Task 2 and after)

Quoted verbatim, with dates:

- 2026-12-09: **"Defer"**. This was superseded the next day.
- 2026-12-10: **"Approve both now"**. This approves 14-12 and then 14-17.
  - **Time window:** none given. The owner approved running now.
  - **Budget:** at most 500 Worker requests, 226 Class B, 225 D1 rows, 2 deploys; no health or stats calls.
- 2026-12-10: new R2 credentials after the first attempt's 401. The token is scoped to `astr-zones` with Object Read & Write and loaded from `~/.zshenv`. The instruction was to resume at verify-object.
- 2026-12-10: **"Clean re-run"**. This approved a separate budget with hard caps:
  - at most 430 Worker requests, 225 Class B, 200 D1 rows and 2 deploys;
  - no health or stats calls;
  - a wait of at least 120 s with 100% confirmation after each deploy.

## Accomplishments

- **Object verified (D-14).** `astr-zones/zones.db` was checked with one HEAD and one full streamed GET. It is 750,570,756 bytes and its SHA-256 matches the manifest. The etag `c6d5f59b6a5902ee08c54c2a2cd8863c-8` is in `release.json` (`etag`) and the manifest (`r2Etag`).
- **First run: different, rolled back.** It ran on Worker f067a6f8 and found 187 of 201 equal and 14 different. All 14 were schema-2 requests answered by the pre-deploy Worker while the deploy was spreading; the comparison had started only 10 s after the deploy. The Worker was rolled back to 8ab24437. The full record is kept under `firstRun` in the evidence.
- **Clean re-run: identical.** Version 5f789b8d was deployed with `LEGACY_BACKEND = "d1"`. After 155 s it was confirmed at 100%, and 3 schema-2 probes returned schema-2 identity. The comparison then found **201 of 201 identical**, with 0 mismatches and 0 halfway cases, across:
  - all stored zones 2–9 (22 each);
  - 20 absent cells inside coverage;
  - 5 outside-coverage cells.
- **Switched to R2.** `LEGACY_BACKEND = "r2"` was committed and deployed as bb6085e1, which was confirmed at 100% after 156 s. **25 of 25 spot lookups** on the legacy route passed (24 stored, 1 outside).
- **Production state at plan end:** Worker `bb6085e1-597b-460b-b438-8eca572a323f` serves the legacy route from R2. D1 stays bound and unused by that route. The rollback target is `8ab24437-ff9d-4240-8648-2c37c167776c`.

## Budget Accounting

| Run | Worker requests | Class B | D1 rows | Deploys |
|-----|-----------------|---------|---------|---------|
| First run (cap 500 / 226 / 225 / 2) | 402 | 199 (196 comparison, 2 object verify, 1 rejected HEAD) | ≤ 196 | 2 (deploy, rollback) |
| Clean re-run (cap 430 / 225 / 200 / 2) | 430 (3 probes, 402 comparison, 25 spot) | 220 (196 comparison, 24 spot; probes 0) | ≤ 196 | 2 (d1 deploy, r2 deploy) |

Neither run called the health or stats routes.

## Task Commits

1. **Task 1: Capped comparison runner and object verifier.** `3d458b4` (feat), committed 2026-12-09.
2. **Task 2: Owner approval.** No commit (decision checkpoint).
3. **Task 3: Production validation and switch:**
   - `dc5bb61` (feat): verified etag, first-run evidence, download tests.
   - `d0866ba` (feat): clean re-run evidence and `LEGACY_BACKEND = "r2"`.

**Plan metadata:** not committed (`commit_docs: false`).

## Files Created/Modified

- `docs/data/zones/d1-r2-comparison.json`:
  - the re-run at top level: sample, counts, empty mismatch and halfway lists, verdict `identical`, spot check, probes, propagation timing, Worker versions, budget totals;
  - the first run under `firstRun`.
- `cloudflare/wrangler.toml`: `LEGACY_BACKEND = "r2"`.
- `cloudflare/releases/legacy-unversioned/release.json`: verified `etag`.
- `docs/data/zones/releases/legacy-unversioned.json`: verified `r2Etag`.
- `cloudflare/worker.test.js`: download tests for the etag-pinned legacy download.

## Decisions Made

See `key-decisions` in the frontmatter.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Download tests assumed an unverified bundled release**
- **Found during:** Task 3, the vitest run after writing the etag.
- **Issue:** Two `GET /download` tests expected the unpinned path. With a verified etag, worker.js routes to the etag-pinned download as designed. That path refused the old mock (no etag, 1 MiB) and its 404 body uses `reason`.
- **Fix:** Four tests cover:
  - the pinned download, including `onlyIf.etagMatches`, full size and `X-Astr-Release`;
  - a mismatch giving 503;
  - absence giving 404 `release_unavailable`;
  - the unpinned path through an etag-null release.
- **Files modified:** cloudflare/worker.test.js
- **Verification:** vitest 25 of 25.
- **Committed in:** dc5bb61

**2. [Coordinator and owner instruction] First run rolled back, then a clean re-run under a new budget**
- The first comparison started 10 s after the deploy, and the pre-deploy Worker answered 14 schema-2 requests. Under D-14a, D1 kept serving, and the Worker was rolled back to 8ab24437.
- The owner then approved "Clean re-run" with separate caps. The re-run waited for 100% rollout and probed before comparing.
- To stay within 430, the probe count was held to 3 rather than the 5 allowed (402 + 25 + 3 = 430).

**Total deviations:** 1 auto-fixed (blocking), plus 1 owner-approved re-run.
**Impact on plan:** The plan's outcome was reached on the second run. The first run's mismatches are recorded, not hidden.

## Issues Encountered

- **First verify-object attempt:** R2 returned `401 Unauthorized` at 17:18:54Z with the previous token. The owner issued a new token and the retry passed.
- **Deploy propagation in the first run.** See above. The propagation gate is now part of the procedure.
- **The R2 token has Object Read & Write.** The plan asked for read-only. The owner may want to narrow it to Object Read.

## User Setup Required

None. The R2 token is in `~/.zshenv`; wrangler uses an OAuth login.

## Next Phase Readiness

- **14-17** can rely on these:
  - legacy-unversioned is a verified, R2-served release with a committed etag, which makes it the rollback target for the new release;
  - the legacy route is on R2.
- **Rollback:**
  - The pre-plan Worker is `8ab24437-ff9d-4240-8648-2c37c167776c`, which serves the legacy route from D1.
  - Alternatively, set `LEGACY_BACKEND = "d1"` and deploy.
- **D1** stays bound until plan 18 retires it after the rehearsal.

## Self-Check: PASSED

- FOUND: docs/data/zones/d1-r2-comparison.json. Verdict identical, workerRequests 427 ≤ 500, classB 220 ≤ 226, plus 3 probes recorded (total 430 ≤ 430).
- FOUND: cloudflare/wrangler.toml `LEGACY_BACKEND = "r2"`, set only after the identical verdict.
- FOUND: the etag in release.json equals the manifest r2Etag.
- FOUND: commits 3d458b4, dc5bb61 and d0866ba in HEAD history.
- Worker tests 25 of 25 and runner tests 5 of 5 pass. No credential value appears in any committed file.

---
*Phase: 14-rebuilt-and-validated-zone-release*
*Completed: 2026-12-10*
