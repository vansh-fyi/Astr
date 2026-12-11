---
phase: 14-rebuilt-and-validated-zone-release
plan: "18"
subsystem: infra
tags: [cloudflare-workers, r2, d1, wrangler, zone-release, retirement]

requires:
  - phase: 14-17
    provides: zr-20261210-legacy-1 active (Worker 8b352bfa), rollback rehearsed forward, back and forward
  - phase: 14-12
    provides: legacy route on R2, identical D1-versus-R2 verdict (201 of 201)
provides:
  - R2-only Worker 78a145a1-e666-40f1-8906-7e52adda2b18 at 100% (no D1 binding, no D1 query, no backend switch)
  - Worker tests on the R2 path only, with guards against any SQL binding (29 of 29)
  - zone_release_compare.py retire --spot (at most 10 planned lookups on the active release)
  - docs/data/zones/d1-retirement.json (owner choice, versions, 10 lookups, database status kept-unbound)
  - D1 export tooling removed (scripts/export_zones_to_sql.py, scripts/setup_d1.sh)
affects: [14-19, 14-20, website-light-pollution-excerpt, d1-deletion-quick-task]

actuals:
  tokens: 15000      # chars/4 over the realized diff (59,907 chars, of which about 13 KB are the two removed scripts)
  tasks: 2
  commits: 1         # MEASURED: git rev-list --count 7c1e291..HEAD
plan_head_before: 7c1e2917fe9e526f83589243420ed5ea2705bafb
plan_head_after: 0047bceabbdd448c607d449a0741450ce8e374fa

tech-stack:
  added: []
  patterns:
    - "Legacy route is a thin wrapper over the release lookup: handleZoneLookup -> handleReleaseLookup(..., legacy = true)"
    - "A Proxy env records every binding a route reads; the test pins the set to ZONE_BUCKET and ACTIVE_RELEASE"
    - "Post-deploy verification plans every lookup with its expected answer from the local release file before sending"

key-files:
  created:
    - docs/data/zones/d1-retirement.json
  modified:
    - cloudflare/worker.js
    - cloudflare/worker.test.js
    - cloudflare/wrangler.toml
    - scripts/zone_release_compare.py
    - scripts/test_zone_release_compare.py
  deleted:
    - scripts/export_zones_to_sql.py
    - scripts/setup_d1.sh

key-decisions:
  - "Owner, 2026-12-10, verbatim: \"Keep it unbound for now\". Option keep-until with no date named; astr-zones-db (d00b90d6-9117-4501-9ec8-5213d5ef334d) stays as an unbound archive and data/zones/zones_part*.sql and zones_meta.sql stay on disk"
  - "The bare zone route now rejects any cell that is not a valid resolution-8 H3 index with 400 invalid_cell. This matches what the R2 legacy path already did in production since 14-12"
  - "The 10 verification lookups were 5 cells (stored zones 3, 6, 9; one absent; one outside) on both the legacy and schema-2 routes; no identity probes, since the old and new versions answer identically and deployments list at 100% is the propagation gate"

patterns-established:
  - "Retirement evidence holds the owner's reply, both version ids, every lookup with its outcome and latency, and where to delete the archive later with the Pitfall 8 consequence"

requirements-completed: ["ZREL-03"]

coverage:
  - id: D1
    description: "Worker serves zones only from R2 releases: no D1 binding, no D1 query, no backend switch, no signed 64-bit helper; every route keeps its contract"
    requirement: "ZREL-03"
    verification:
      - kind: unit
        ref: "cd cloudflare && npx vitest run (29 of 29)"
        status: pass
      - kind: other
        ref: "grep -c \"d1_databases\\|LEGACY_BACKEND\\|toSigned64\\|env.DB\" cloudflare/worker.js cloudflare/wrangler.toml (0 and 0)"
        status: pass
      - kind: unit
        ref: "cloudflare/worker.test.js#no route reads any binding but ZONE_BUCKET and ACTIVE_RELEASE"
        status: pass
    human_judgment: false
  - id: D2
    description: "R2-only Worker deployed (78a145a1 at 100%) and verified with 10 lookups on the legacy and schema-2 routes, including one absent and one outside-coverage cell"
    requirement: "ZREL-03"
    verification:
      - kind: other
        ref: "scripts/.venv/bin/python scripts/zone_release_compare.py retire --spot --confirm (Spot check passed: 10 lookups, 8 Class B)"
        status: pass
      - kind: other
        ref: "plan verify 3: python -c \"...d['lookups']['count']<=10 and d['choice'] in (...)\" printed: ok kept-unbound"
        status: pass
      - kind: unit
        ref: "scripts/test_zone_release_compare.py (retirement plan and spot tests; 34 tests with the rehearsal suite)"
        status: pass
    human_judgment: false
  - id: D3
    description: "D1 export tooling removed from git; database kept unbound as the owner chose, with deletion steps recorded"
    requirement: "ZREL-03"
    verification:
      - kind: other
        ref: "git ls-files scripts/export_zones_to_sql.py scripts/setup_d1.sh (none); ls data/zones/zones_part*.sql (148 kept)"
        status: pass
    human_judgment: false

duration: 8min
completed: 2026-12-11
status: complete
---

# Phase 14 Plan 18: D1 retirement Summary

**The Worker now answers every zone lookup from the R2 releases. The D1 binding, D1 query, backend switch and signed 64-bit helper are removed. Worker 78a145a1 was deployed, reached 100%, and passed 10 of 10 lookups against the local release file. As the owner chose, astr-zones-db is kept as an unbound archive.**

## Owner decision (Task 1)

Quoted verbatim, with its date:

- **2026-12-10:** **"Keep it unbound for now"**.
- **Option taken:** `keep-until`. **Date:** the owner did not name one. The database stays until the owner chooses to delete it in a quick task.
- **Pitfall 8, stated with the choice:** once the database is deleted, `wrangler rollback` to any Worker version that binds it is blocked. That covers 8b352bfa (the pre-retirement version) and every earlier version.

### Where to delete it later

Recorded in `docs/data/zones/d1-retirement.json` under `database.deleteLater`:

1. Delete the database in one of two ways:
   - in the Cloudflare Dashboard: Storage & Databases -> D1 -> `astr-zones-db` (id `d00b90d6-9117-4501-9ec8-5213d5ef334d`) -> Settings -> Delete;
   - or, from `cloudflare/`: `npx wrangler d1 delete astr-zones-db`.
2. Then free the disk: `rm data/zones/zones_part*.sql data/zones/zones_meta.sql`. These are 148 parts plus the meta file, about 1.4 GiB, all untracked.
3. Consequence: rollback past 78a145a1 stops working. Re-creating the database needs a paid plan for the 37.5M-row import.

## Performance

- **Duration:** about 8 min, 2026-12-11T03:55:02Z to 04:03Z.
- **Production:**
  - deploy at 03:58:49Z;
  - 100% confirmed at 04:01:39Z;
  - lookups from 04:01:44Z to 04:02:04Z.
- **Tasks:** 2 of 2 (Task 1 is the owner decision, with no commit).
- **Files:** 1 created, 5 modified, 2 deleted.

## Production timeline (UTC, 2026-12-11)

| Time | Step | Result |
|---|---|---|
| 03:55 | Preconditions | `wrangler whoami` exit 0 (OAuth). rehearsal.json D-15 (a) to (d) all passed |
| 03:57 | Rollback target recorded | `deployments list`: 8b352bfa-a5aa-491b-adc0-7f6968b3cbd3 at 100% |
| 03:57 | vitest and bundle | 29 of 29. The dry run binds only `ZONE_BUCKET` and `ACTIVE_RELEASE` (1,419.48 KiB) |
| 03:58:49 | `npx wrangler deploy` | 78a145a1-e666-40f1-8906-7e52adda2b18 |
| 04:01:39 | Propagation gate | 150 s wait, then `deployments list`: 78a145a1 at 100% |
| 04:01:44 to 04:02:04 | `retire --spot --confirm` | 10 of 10 equal, 0 halfway, 0 mismatch |

## Verification lookups

The release is zr-20261210-legacy-1. Expected answers came from `data/zones/releases/zr-20261210-legacy-1/zones.bin`.

| Cell | Kind | Legacy route | Schema-2 route |
|---|---|---|---|
| 881e35332bfffff | stored, zone 3 | 200 equal (1,127 ms, first request) | 200 equal (228 ms) |
| 8811222613fffff | stored, zone 6 | 200 equal (303 ms) | 200 equal (198 ms) |
| 882c839a05fffff | stored, zone 9 | 200 equal (308 ms) | 200 equal (185 ms) |
| 8826ccba85fffff | absent inside coverage | 200 implicit Zone 1, equal (441 ms) | 200 implicit, equal (177 ms) |
| 88f2ae5227fffff | outside coverage | 404 `outside_coverage`, equal (131 ms) | 200 `coverage: outside`, equal (104 ms) |

## Budget accounting

| Item | Cap | Used |
|---|---|---|
| Deploys | 1 | 1 |
| Worker lookups | 10 | 10 |
| Class B (upper bound) | (no separate cap) | 8 (outside cells read nothing) |
| Health or stats calls | 0 | 0 |
| D1 requests | 0 | 0 |
| Rollbacks | 0 | 0 |

`wrangler whoami` and `deployments list` were used. They are Cloudflare API reads, not Worker or R2 operations.

## Accomplishments

- `cloudflare/worker.js`:
  - the bare route validates the cell and calls `handleZoneLookup(h3Hex, releases, env)`. The name is kept for the website excerpt, which plan 20 updates.
  - `handleZoneLookup` reads the active release from R2 in the legacy shape;
  - the header describes R2-only serving and the retirement on 2026-12-11 without naming the removed identifiers.
- `cloudflare/wrangler.toml`: only the R2 bucket and `ACTIVE_RELEASE`, plus a comment pointing to the retirement evidence.
- `cloudflare/worker.test.js`:
  - the D1 mocks are gone;
  - every legacy-shape assertion now runs against an in-memory ASTR v1 release through the real ranged-read path: found, implicit, not implicit, cache header and lowercase;
  - the D1-error test became an R2-error test: 500 `storage_error`, never Zone 1;
  - new tests cover outside coverage, invalid cells, the pinned ranged read, a binding-access guard and a wrangler.toml guard;
  - the old "D1 and R2 give the same text" test now asserts the exact retired-backend text from the R2 path.
- `scripts/zone_release_compare.py`: new `retire --spot` command.
  - It plans and sends at most 10 `/zone/` lookups, counting each before sending.
  - It stops at the first mismatch.
  - It writes `lookups` into `d1-retirement.json`.
  - It never touches the 14-12 evidence (the default evidence path is chosen per command).
- `scripts/export_zones_to_sql.py` and `scripts/setup_d1.sh` were removed with `git rm`.

## Task Commits

1. **Task 1: owner's choice.** "Keep it unbound for now" (2026-12-10). No commit.
2. **Task 2: R2-only Worker, removed tooling, verified deploy.** `0047bce` (feat).

**Plan metadata:** not committed (`commit_docs: false`).

## Files Created/Modified

- `cloudflare/worker.js`: R2-only zone serving.
- `cloudflare/worker.test.js`: R2-path tests and the no-SQL-binding guards.
- `cloudflare/wrangler.toml`: D1 binding and backend variable removed.
- `scripts/zone_release_compare.py`, `scripts/test_zone_release_compare.py`: `retire --spot` and its tests.
- `docs/data/zones/d1-retirement.json`: choice, versions, lookups, budget and database status.
- Deleted: `scripts/export_zones_to_sql.py`, `scripts/setup_d1.sh`.

## Decisions Made

See `key-decisions` in the frontmatter.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] `zone_release_compare.py --spot` could not run the planned check**
- **Found during:** Task 2, before any production call.
- **Issue:** the existing `compare --spot` has four problems for this check:
  - it is tied to legacy-unversioned and the 14-12 evidence;
  - it sends 25 requests;
  - it checks only the legacy route;
  - it refuses a second run, because the 14-12 evidence already holds `spotCheck`.

  The plan needs at most 10 lookups on the active release, on both routes, including one absent and one outside-coverage cell.
- **Fix:** I added a `retire` command (run as `retire --spot`).
  - It reuses the rehearsal's expected-answer helpers against the local zr-20261210-legacy-1 file.
  - It has a hard cap of 10, needs `--confirm`, and stops at the first failure.
  - Two unit tests cover it.
- **Files modified:** scripts/zone_release_compare.py, scripts/test_zone_release_compare.py
- **Committed in:** 0047bce

**2. [Rule 1 - Bug] Test cells were not valid for the R2 path**
- **Found during:** Task 2.
- **Issue:** the old D1 tests used `8a2a1072b59ffff`, a resolution-10 cell, as well as `abc123` and `ABC123`. The R2 path rejects these with 400, as production already has since 14-12.
- **Fix:** the tests use valid resolution-8 cells, and a new test asserts the 400 for these malformed or non-resolution-8 cells.
- **Committed in:** 0047bce

**Total deviations:** 2 auto-fixed (1 Rule 3, 1 Rule 1).
**Impact:** none on scope. The lookup cap (10) and the deploy cap (1) were respected.

## Issues Encountered

None. The deploy reached 100% on the first poll after the 150 s wait, and no rollback was needed.

## Threat Flags

None. No new endpoint or binding; the change removes a binding.
- **T-14-39:** vitest passed before the deploy; 10 lookups passed after it; the previous version 8b352bfa is recorded.
- **T-14-40:** the database was not deleted; the owner's choice is quoted and Pitfall 8 is recorded with the deletion steps.
- **T-14-SC:** nothing was installed.

## User Setup Required

None.

## Next Phase Readiness

- **14-19 and 14-20:** two things still mention the removed code:
  - the setup doc and the website regenerate section still name `export_zones_to_sql.py`;
  - `website/content/light-pollution.mdx` excerpts `handleZoneLookup` and `toSigned64`, and `website/content/source/cloudflare/worker.js` is the old copy.

  Both are planned for rewrite there. They were not touched here, by instruction.
- **Rollback, either of these:**
  - `wrangler rollback 8b352bfa-a5aa-491b-adc0-7f6968b3cbd3`, which works only while astr-zones-db exists;
  - redeploy any later commit.
- **Open item:** deleting astr-zones-db and the local SQL chunks waits for the owner's call; there is no date.

---
*Phase: 14-rebuilt-and-validated-zone-release*
*Completed: 2026-12-11*

## Self-Check: PASSED

- FOUND: docs/data/zones/d1-retirement.json; worker.js, worker.test.js and wrangler.toml modified; both scripts absent from git.
- FOUND on HEAD: 0047bce (`git rev-list --count 7c1e291..HEAD` = 1).
- Plan verify 1: vitest 29 of 29. Plan verify 2: 0 and 0. Plan verify 3: `ok kept-unbound`.
- `deployments list` shows 78a145a1 at 100%.
- astr-zones-db was not deleted; 148 SQL chunks and zones_meta.sql are still on disk.
- No credential value in any committed file. website/content/zone-scale.mdx and .planning/ were not staged.
