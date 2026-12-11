---
status: complete
phase: 14-rebuilt-and-validated-zone-release
source: [14-VERIFICATION.md]
started: 2026-12-11T00:00:00Z
updated: 2026-12-11T12:00:49.437Z
---

## Current Test

[testing complete]

## Tests

### 1. Website visual review of the zone pages
expected: /zone-scale, /light-pollution and /offline read correctly at desktop width and about 500 px; tables render and stack; historical tables labelled; measured limits and the "not adopted" verdict stated.
result: pass

### 2. Launch decision on the D-04 fallback dataset
expected: Owner rules whether zr-20261210-legacy-1 (legacy ladder, nine zones, calibrated chain not adopted; RMSE 1.015 vs 1.0125 for the replaced release, exact and within-one improved) is the launch dataset, and docs/execution-readiness.md (B3) and docs/next-steps.md are updated to match, since they still say a failed validation blocks launch.
result: issue
reported: "i would actually love to simply state what we have and how we calculated it. I checked the docs and found that it is presenting our journey. ijusst want it to show what is out there. plain and simple."
severity: major

### 3. Release tooling overwrite risks (CR-01, CR-02)
expected: scripts/upload_to_r2.py refuses to overwrite an existing release object (conditional PUT / manifest r2Etag check) and build_zone_release.py publish refuses an existing release id; or the owner accepts the risk in writing. Must be resolved before the next upload or publish.
result: issue
reported: "fix it"
severity: major

## Summary

total: 3
passed: 1
issues: 2
pending: 0
skipped: 0
blocked: 0

## Gaps

- gap_id: G-14-2
  truth: "The live zone dataset (zr-20261210-legacy-1) is the launch dataset, and the docs and website zone pages state plainly what is live and how it is calculated, without narrating the history (calibration attempt, preregistration rounds, superseded releases). docs/execution-readiness.md (B3) and docs/next-steps.md agree with this."
  status: failed
  reason: "User reported: i would actually love to simply state what we have and how we calculated it. I checked the docs and found that it is presenting our journey. ijusst want it to show what is out there. plain and simple."
  severity: major
  test: 2
  artifacts: []
  missing: []

- gap_id: G-14-3
  truth: "scripts/upload_to_r2.py refuses to overwrite an existing release object (manifest r2Etag check plus a conditional PUT), and build_zone_release.py publish refuses an existing release id (release dir, Worker bundle or manifest already present), so neither the active release nor the rollback target can be overwritten."
  status: failed
  reason: "User reported: fix it (owner chose to fix CR-01 and CR-02 rather than accept the risk)"
  severity: major
  test: 3
  artifacts: []
  missing: []
