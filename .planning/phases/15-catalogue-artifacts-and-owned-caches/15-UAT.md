---
status: complete
phase: 15-catalogue-artifacts-and-owned-caches
source: [15-01-SUMMARY.md, 15-02-SUMMARY.md, 15-03-SUMMARY.md, 15-04-SUMMARY.md, 15-05-SUMMARY.md, 15-06-SUMMARY.md, 15-07-SUMMARY.md]
started: 2026-12-19T06:42:17Z
updated: 2026-12-19T13:32:48.039Z
---

## Current Test

[testing complete]

## Tests

### 1. Pack format doc matches what shipped
expected: docs/catalogue-pack-format.md status line and Pending expansion list agree with shipped code; nothing shipped is listed as pending.
result: pass
source: code-check (stale status line and 4 shipped bullets were found and fixed in the doc, uncommitted)

### 2. Catalogue spec describes the built store
expected: docs/catalogue-spec.md accurately describes the Recents store, ordering, ownership, redirect and note rules as built (40 distinct Recents, 1,000 notes, eviction by least recently written unprotected).
result: pass
source: code-check: Recents cap 40, note cap 1,000, protected-note overflow, no-redirects, box names and budget table match code; stale 'sets later' sentence and box count fixed in the doc (uncommitted)

### 3. Real pinned OpenNGC build reconciles
expected: With owner-staged pinned OpenNGC inputs, the real build reconciles with the recorded core probe counts and RealSourceEvidence no longer skips.
result: pass
source: staged NGC.csv and addendum.csv from OpenNGC tag v20260501 into /tmp/astr-d0 (outside repo); SHA-256 matched both pins; RealSourceEvidence ran (not skipped) and passed against the core probe counts

### 4. Dry run stays in the scratch root
expected: Running the dry-run command writes only under the gitignored .catalogue-scratch/ root, stamps manifests dry_run and uncleared, leaves git status clean, and records aggregate metrics only. (Plan 04 coverage entry D5 failed validation, so a human check is needed.)
result: pass
source: ran dry-run --synthetic-rows 2000: wrote only under gitignored .catalogue-scratch/, source stamped dry_run true / cleared false / publishable false, metrics aggregate-only, git status unchanged, publish-local refused it (dry_run_artifact); scratch removed

### 5. Real source-built release passes the publication guard
expected: A release built from owner-staged pinned real inputs passes the rights guard and an acknowledged reconciliation, then publishes to the local fake bucket.
result: pass
source: ran the real OpenNGC v20260501 pipeline (pins matched) in a scratch work dir outside the repo with owner-approved throwaway ID assignments (13,369) and an owner-approved coverage declaration; reconciliation acknowledged with 0 problems (14,033 raw = 13,371 accepted + 652 redirects + 10 excluded + 0 quarantined); publish-local was refused without --reconciliation (reconciliation_missing, my omission), then accepted with it; bucket-status active_verified true, needs_recovery false. Nothing added to the repo ID ledger.
note: 63 objects (Messier M40, Melotte, Barnard, Caldwell, ESO, UGC, PGC, MWSC, HCG, H, CL) get alias namespace "unknown" because the OpenNGC adapter only recognises NGC and IC designations. Follow-up before minting real IDs; not a Phase 15 plan promise.

### 6. Free-space handlers on a device
expected: On a real Android and iOS device the astr/catalogue_storage handlers compile and report real free bytes; a low-space install is refused with the typed lowDisk outcome.
result: skipped
reason: "Deferred follow-up: Run the astr/catalogue_storage free-space handlers on a physical Android and iOS device and trigger the lowDisk refusal end to end with a debug harness (Phase 20 device qualification)."
evidence: Android debug build compiles (JDK 17); iOS simulator and Android emulator returned real free bytes through PlatformCatalogueDiskSpace (iOS matched df); not run on physical hardware; lowDisk refusal not triggered end to end because no screen calls the installer yet. Re-run in Phase 20 with a debug harness. Minor: both handlers return a number for a nonexistent path instead of the unreadable error.

### 7. Install and recovery docs match behaviour
expected: docs/catalogue-pack-format.md and the lifecycle section of docs/runtime-contracts.md describe the shipped install, candidate-confirm, rollback and recovery behaviour and name what is not covered.
result: pass
source: code-check: preflight 4 MiB/10%/8 MiB floor, 14-day staging, 11 seams, retainPrevious, native channel handlers, recovery all match code; no doc change needed

### 8. Ownership and budget docs match behaviour
expected: docs/runtime-contracts.md and docs/catalogue-spec.md describe the shipped ownership, eviction and budget behaviour and name what is not covered.
result: pass
source: code-check: boxes, runOwned/ticketFor/evictions, RetainOutcome values, provider guards, budget constants match code; no production payload writer confirmed; no doc change needed

### 9. Budget numbers hold on a real phone
expected: The provisional owned-cache budgets are sensible on a real phone, and on-disk size after Hive compaction stays near the logical bound.
result: skipped
reason: "Deferred follow-up: Measure the provisional owned-cache budgets and Hive on-disk size on a real phone once Phase 16/18 producers write retained payloads (Phase 20)."
evidence: No production code calls putFetched/putCalculation yet (producers arrive with Phase 16 models and Phase 18), so a phone holds no retained payloads to measure. Device measurement is owned by Phase 20.

### 10. Docs playground readable at wide, narrow and 200% text
expected: The catalogue recovery playground (website catalogue-paths page) shows all ten outcomes readably at 1440 wide, 390 wide and doubled text, with focus returning sensibly after Retry.
result: pass
source: re-captured against current code with headless Chrome (CDP) at 1440, 390 and 390 with doubled type; all ten outcomes (offline retained, prior release, interrupted, unverified update, incompatible, low space, not saved, space unknown, already installed, missing coverage, confirmed absence, retained detail, evicted detail chips; initial offline state plus nine switched) rendered with expected text, no horizontal overflow, correct Retry presence; focus returns to the Retry button after Retry at all three sizes; screenshots reviewed.
note: at 200% text the stage is taller than a 960px viewport (expected, no horizontal overflow); the floating "Support me" site button overlaps the lower text on a narrow screen (site chrome, not the playground); chip label "Retained detail" still sits beside the in-card note "Detail saved on this device" (review IN-07 wording mismatch, unchanged).

## Summary

total: 10
passed: 8
issues: 0
pending: 0
skipped: 2
blocked: 0

## Gaps

[none yet]

## Deferred Follow-Ups

- test: 6
  idea: "Run the astr/catalogue_storage free-space handlers on a physical Android and iOS device and trigger the lowDisk refusal end to end with a debug harness (Phase 20 device qualification)."
  deferred_at: 2026-12-19
- test: 9
  idea: "Measure the provisional owned-cache budgets and Hive on-disk size on a real phone once Phase 16/18 producers write retained payloads (Phase 20)."
  deferred_at: 2026-12-19
