---
phase: 14-rebuilt-and-validated-zone-release
plan: "29"
subsystem: infra
tags: [zone-release, release-immutability, cr-02, g-14-3, website-first, docs]
status: complete

requires:
  - phase: 14-rebuilt-and-validated-zone-release
    provides: "14-27 upload refusals (manifest r2Etag, bundled etag, ACTIVE_RELEASE, legacy-unversioned) and If-None-Match '*' on every R2 write"
provides:
  - "build_zone_release.refuse_existing_release_id and RESERVED_RELEASE_IDS, called first in publish and in main for build and resume"
  - "zone_release_format.write_bundle refuses an existing bundle unless replace=True (only emit_fixture passes it)"
  - "Single-use release id rule on /light-pollution, the R2 release guide, the pipeline guide and the runtime contract"
affects: [14-31, 14-32, zone-release-build, r2-guide, runtime-contracts]

actuals:
  tokens: 8150
  tasks: 3
  commits: 5
plan_head_before: 888b2b13a9089ece0fe547cbf14dc39b3bb70966
plan_head_after: 7dd322e8245b64a2b1c000aacc9aecf4c1bc18e5

tech-stack:
  added: []
  patterns:
    - "Existence refusal before any move or write, reading module path constants at call time so tests patch temporary roots"
    - "Overwrite guard with an explicit replace keyword reserved for fixture regeneration"

key-files:
  created:
    - .planning/phases/14-rebuilt-and-validated-zone-release/red-evidence/14-29-task2-red.json
  modified:
    - scripts/build_zone_release.py
    - scripts/test_build_zone_release.py
    - scripts/zone_release_format.py
    - scripts/test_zone_release.py
    - website/content/light-pollution.mdx
    - website/content/source/scripts/build_zone_release.py
    - website/content/source/scripts/zone_release_format.py
    - docs/cloudflare_d1_setup.md
    - scripts/README.md
    - docs/runtime-contracts.md

key-decisions:
  - "A release id is single-use: publish, build and resume refuse an id whose release directory, bundle, manifest or verified-dark list exists; legacy-unversioned is reserved and refused before the id pattern is checked"
  - "build and resume refuse in main() before config_from_report, so a global build never starts for an id that cannot be published"
  - "write_bundle refuses a directory holding index.bin, crc.bin or release.json unless replace=True; a directory with only zones.bin is allowed; only emit_fixture passes replace=True"
  - "The guides follow the /light-pollution sentence (website first, D-16); an existing release is checked with --verify-only, never uploaded again"

requirements-completed: [ZREL-03, ZREL-04]

metrics:
  duration: "continuation; first executor stalled after Task 2"
  completed: 2026-12-11
---

# Phase 14 Plan 29: A release id is single-use Summary

**publish, build and resume now refuse an existing or reserved release id before writing anything, and write_bundle will not overwrite a bundle. /light-pollution states the single-use rule first; the R2 release guide, the pipeline guide and the runtime contract follow it. This closes the CR-02 half of gap G-14-3.**

## Execution note

The first executor committed Tasks 1 and 2 (fd04bc5, c7a3c88, 469776b, e5d4dbf). It stalled with uncommitted Task 3 edits to the three guides. A continuation executor reviewed those edits against Task 3 and the /light-pollution sentence. It found them accurate (checked against `scripts/upload_to_r2.py` and 14-27-SUMMARY), shortened and rewrapped them, ran every check, and committed them as 7dd322e.

## What changed

- **Task 1 (tracer), fd04bc5:** `RESERVED_RELEASE_IDS = {"legacy-unversioned"}` and `refuse_existing_release_id(release_id)` in `scripts/build_zone_release.py`. The function raises `BuildError` naming the existing path and saying a release id is single-use. It checks `RELEASE_ROOT/<id>`, `BUNDLE_ROOT/<id>`, `EVIDENCE/releases/<id>.json` and `EVIDENCE/releases/verified-dark/<id>.json`, reading the constants at call time. It runs first in `publish`, before the pattern check and every move or write. `main()` calls it for build and resume before `config_from_report`. Tests added: `test_publish_refuses_an_existing_release_id_before_writing_anything`, `test_publish_refuses_the_reserved_rollback_id_before_the_pattern_is_consulted`, `test_build_and_resume_refuse_an_existing_id_before_configuration_or_tiles`.
- **Task 2 RED, c7a3c88:** three `WriteBundleTest` cases in `scripts/test_zone_release.py`, plus the RED evidence file.
- **Task 2 GREEN, 469776b:** `write_bundle(..., replace=False)` raises `ReleaseFormatError` when `index.bin`, `crc.bin` or `release.json` already exists. `emit_fixture` is the only caller passing `replace=True`. Bundle bytes are unchanged and the fixture check still passes.
- **Task 2 website, e5d4dbf:** one sentence under the command block of the regenerating section of `website/content/light-pollution.mdx` (the page diff is only that sentence plus a blank line). Both script mirrors are synced.
- **Task 3, 7dd322e:**
  - `docs/cloudflare_d1_setup.md` section 2 now covers the build, resume and publish refusals and `legacy-unversioned`. In section 4, "No other key is written." is replaced by the four upload refusals from 14-27, the three `If-None-Match: *` writes and `--verify-only --confirm`.
  - `scripts/README.md` rows 15 and 19 say the id is single-use.
  - `docs/runtime-contracts.md` changes only in step 1, "Verified upload".

## Task Commits

1. **Task 1: publish, build and resume refuse an existing id:** `fd04bc5` (fix)
2. **Task 2: write_bundle never overwrites; website sentence:** `c7a3c88` (test, RED), `469776b` (feat, GREEN), `e5d4dbf` (docs, website)
3. **Task 3: guides say a release id is single-use:** `7dd322e` (docs)

## TDD Gate Compliance

- **RED evidence:** `.planning/phases/14-rebuilt-and-validated-zone-release/red-evidence/14-29-task2-red.json` exists. It was committed in c7a3c88 by the first executor and was not fabricated here. It records `cd scripts && NO_COLOR=1 .venv/bin/python test_zone_release.py` with exit 1: the three subtests of `test_write_bundle_refuses_a_directory_that_already_holds_a_bundle_file` FAIL, `test_write_bundle_replaces_an_existing_bundle_only_with_replace_true` ERRORs, and `test_write_bundle_writes_beside_a_lone_zones_bin` passes. `gsd_run check tdd-red-evidence` on the file returned "RED evidence verified ... GREEN authorized" when re-run during this continuation.
- RED (c7a3c88) comes before GREEN (469776b) in the log.

## Checks run (continuation, 2026-12-11, real results)

| Check | Result |
|---|---|
| Task 3 verify: grep single-use (d1 setup, README), If-None-Match (d1 setup, runtime-contracts), `test_zone_docs_consistency.py` | ok; 21 tests OK |
| `scripts/test_zone_release.py` | exit 0, 9 tests OK |
| `scripts/test_build_zone_release.py` | exit 0, 58 tests OK |
| `scripts/test_zone_release_rehearsal.py` | exit 0, 40 tests OK |
| No FAILED/ERROR/Traceback in the three Python logs | 0 matches each |
| `zone_release_format.py --check-fixture cloudflare/test/fixtures/zr-test-1` | exit 0 |
| `cd cloudflare && npx vitest run` | 1 file, 29 tests passed |
| `git diff --quiet HEAD -- cloudflare/releases docs/data/zones/releases` | ok (tests wrote nothing to the real trees) |
| `node scripts/sync-source.mjs --check` (before the sequence) | ok, 104 copies match |
| Website: `node scripts/sync-source.mjs` | exit 0 |
| Website: `npx tsc --noEmit` | exit 0 |
| Website: `npm run lint` | exit 0 |
| Website: `npm run build` | exit 0 |
| Website: `npm run build:turbo` | exit 0 |
| Website: `npm run check` | exit 0 |
| Website: `npm run check -- --http prod` (local production build only) | exit 0; all pages 200, console and server log clean |
| `cmp` both script mirrors against their originals | identical (sync-source --check ok) |
| runtime-contracts.md diff hunks | one hunk, line 450 (step 1) |
| Plan-wide `git diff --stat 888b2b1..HEAD` | 11 files: the 10 in files_modified plus the RED evidence file |

No production call, deploy or upload was made. The website sequence served the local production build only.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Copy] Tightened the stalled executor's Task 3 wording**
- **Found during:** Task 3 review
- **Issue:** In `docs/cloudflare_d1_setup.md` section 4, the part-size sentence was joined onto an over-long line. In `docs/runtime-contracts.md` step 1, the single-use addition was one long run-on sentence.
- **Fix:** Rewrapped section 4, moved the part-size note into its own paragraph and trimmed section 2. Split step 1 into short sentences. The facts did not change.
- **Files modified:** docs/cloudflare_d1_setup.md, docs/runtime-contracts.md
- **Commit:** 7dd322e

**2. [Process] Commits on main**
- `gsd_run query git.base-branch --is-protected main` returns true. The orchestrator stated that commits on main are expected (`branching_strategy: none`), and the earlier 14-29 commits are on main. 7dd322e was committed there by explicit path.

## Out-of-scope owner changes

The owner was editing the same tree. These files were modified or untracked throughout and were not touched, staged or committed: `.gitignore`, `README.md`, `android/`, `ios/`, `lib/main.dart`, `pubspec.yaml`, `website/content/privacy.mdx`, `website/content/source/lib/main.dart`, `fastlane/`. `lib/main.dart` and its website mirror were byte-identical, so `sync-source.mjs` wrote nothing to the owner's files. No check failed because of them.

## Known Stubs

None.

## Self-Check: PASSED

- FOUND: scripts/build_zone_release.py (refuse_existing_release_id at line 1677, called at 1697 and 1794)
- FOUND: scripts/zone_release_format.py (replace=True only in emit_fixture)
- FOUND: website/content/light-pollution.mdx (single-use sentence)
- FOUND: docs/cloudflare_d1_setup.md, scripts/README.md, docs/runtime-contracts.md (single-use)
- FOUND: red-evidence/14-29-task2-red.json
- FOUND commits: fd04bc5, c7a3c88, 469776b, e5d4dbf, 7dd322e (all ancestors of HEAD)
