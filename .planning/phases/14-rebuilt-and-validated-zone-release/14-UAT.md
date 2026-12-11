---
status: testing
phase: 14-rebuilt-and-validated-zone-release
source: [14-VERIFICATION.md]
started: 2026-12-11T00:00:00Z
updated: 2026-12-11T00:00:00Z
---

## Current Test

number: 1
name: Website visual review of the zone pages
expected: |
  /zone-scale, /light-pollution and /offline read correctly at desktop width and about 500 px: tables render and stack, historical tables are labelled, no 2024 map is named, measured limits and the "not adopted" verdict are stated plainly.
awaiting: user response

## Tests

### 1. Website visual review of the zone pages
expected: /zone-scale, /light-pollution and /offline read correctly at desktop width and about 500 px; tables render and stack; historical tables labelled; measured limits and the "not adopted" verdict stated.
result: [pending]

### 2. Launch decision on the D-04 fallback dataset
expected: Owner rules whether zr-20261210-legacy-1 (legacy ladder, nine zones, calibrated chain not adopted; RMSE 1.015 vs 1.0125 for the replaced release, exact and within-one improved) is the launch dataset, and docs/execution-readiness.md (B3) and docs/next-steps.md are updated to match, since they still say a failed validation blocks launch.
result: [pending]

### 3. Release tooling overwrite risks (CR-01, CR-02)
expected: scripts/upload_to_r2.py refuses to overwrite an existing release object (conditional PUT / manifest r2Etag check) and build_zone_release.py publish refuses an existing release id; or the owner accepts the risk in writing. Must be resolved before the next upload or publish.
result: [pending]

## Summary

total: 3
passed: 0
issues: 0
pending: 3
skipped: 0
blocked: 0

## Gaps
