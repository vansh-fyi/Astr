---
status: testing
phase: 15-catalogue-artifacts-and-owned-caches
source: [15-01-SUMMARY.md, 15-02-SUMMARY.md, 15-03-SUMMARY.md, 15-04-SUMMARY.md, 15-05-SUMMARY.md, 15-06-SUMMARY.md, 15-07-SUMMARY.md]
started: 2026-12-19T06:42:17Z
updated: 2026-12-19T06:42:17Z
---

## Current Test
<!-- OVERWRITE each test - shows where we are -->

number: 1
name: Pack format doc matches what shipped
expected: |
  Open docs/catalogue-pack-format.md. Its status line covers all of Phase 15 (not just plans 01 and 05), and the "Pending expansion" list holds only genuinely pending items (compression, signatures, alias-index segment, device measurement, Phase 18 search, real source builds). Shipped work (build checkpoints, publish rights guard, rollback, dry run, Recents ledger, installPack) is not listed as pending.
awaiting: user response

## Tests

### 1. Pack format doc matches what shipped
expected: docs/catalogue-pack-format.md status line and Pending expansion list agree with shipped code; nothing shipped is listed as pending.
result: [pending]

### 2. Catalogue spec describes the built store
expected: docs/catalogue-spec.md accurately describes the Recents store, ordering, ownership, redirect and note rules as built (40 distinct Recents, 1,000 notes, eviction by least recently written unprotected).
result: [pending]

### 3. Real pinned OpenNGC build reconciles
expected: With owner-staged pinned OpenNGC inputs, the real build reconciles with the recorded core probe counts and RealSourceEvidence no longer skips.
result: [pending]

### 4. Dry run stays in the scratch root
expected: Running the dry-run command writes only under the gitignored .catalogue-scratch/ root, stamps manifests dry_run and uncleared, leaves git status clean, and records aggregate metrics only. (Plan 04 coverage entry D5 failed validation, so a human check is needed.)
result: [pending]

### 5. Real source-built release passes the publication guard
expected: A release built from owner-staged pinned real inputs passes the rights guard and an acknowledged reconciliation, then publishes to the local fake bucket.
result: [pending]

### 6. Free-space handlers on a device
expected: On a real Android and iOS device the astr/catalogue_storage handlers compile and report real free bytes; a low-space install is refused with the typed lowDisk outcome.
result: [pending]

### 7. Install and recovery docs match behaviour
expected: docs/catalogue-pack-format.md and the lifecycle section of docs/runtime-contracts.md describe the shipped install, candidate-confirm, rollback and recovery behaviour and name what is not covered.
result: [pending]

### 8. Ownership and budget docs match behaviour
expected: docs/runtime-contracts.md and docs/catalogue-spec.md describe the shipped ownership, eviction and budget behaviour and name what is not covered.
result: [pending]

### 9. Budget numbers hold on a real phone
expected: The provisional owned-cache budgets are sensible on a real phone, and on-disk size after Hive compaction stays near the logical bound.
result: [pending]

### 10. Docs playground readable at wide, narrow and 200% text
expected: The catalogue recovery playground (website catalogue-paths page) shows all ten outcomes readably at 1440 wide, 390 wide and doubled text, with focus returning sensibly after Retry.
result: [pending]

## Summary

total: 10
passed: 0
issues: 0
pending: 10
skipped: 0
blocked: 0

## Gaps

[none yet]
