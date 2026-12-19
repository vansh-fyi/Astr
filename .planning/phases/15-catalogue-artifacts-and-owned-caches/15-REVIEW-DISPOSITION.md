---
phase: 15
review: 15-REVIEW.md
titles: json
findings:
  - id: CR-01
    severity: critical
    disposition: fixed
    title: "Installing while `active.json` is unreadable deletes the previously installed release, and the same release id can never be reinstalled"
  - id: WR-01
    severity: warning
    disposition: fixed
    title: "Block reads can throw a raw `FileSystemException`, bypassing the \"unreadable, so fall back\" contract"
  - id: WR-02
    severity: warning
    disposition: fixed
    title: "`ObjectFamily.values.byName` throws `ArgumentError` inside `resolveAlias`"
  - id: WR-03
    severity: warning
    disposition: fixed
    title: "Detail screen says \"Not in the bundled catalogue\" for an object the installed release lists but whose pack is missing"
  - id: WR-04
    severity: warning
    disposition: skipped
    title: "Rollback drops a staged candidate silently and never checks the \"older\" release is older"
  - id: WR-05
    severity: warning
    disposition: fixed
    title: "Pack install and removal throw raw `FileSystemException`, not typed install failures"
  - id: WR-06
    severity: warning
    disposition: fixed
    title: "`putFetched` has no \"inputs still current\" guard, so a late older payload replaces a newer one"
  - id: WR-07
    severity: warning
    disposition: fixed
    title: "Python `verify_release` is weaker than the Dart reader and `_coverage_ok` disagrees with Dart on types"
  - id: WR-08
    severity: warning
    disposition: skipped
    title: "Update-failure note maps every other install reason to \"Update could not be verified\" with a Retry"
  - id: IN-01
    severity: info
    disposition: open
    title: "The owned cache, query cache, notes provider and Recents provider have no production consumer"
  - id: IN-02
    severity: info
    disposition: open
    title: "Manifest decode does not enforce `installed_length == length` for the `identity` encoding"
  - id: IN-03
    severity: info
    disposition: open
    title: "Inventory path `manifest.json` or a path ending `.part` collides with installer scratch names"
  - id: IN-04
    severity: info
    disposition: open
    title: "Bucket `pointer.release_id` is never compared with the manifest's `release_id`"
  - id: IN-05
    severity: info
    disposition: open
    title: "Dead branch in `_run_attempt`"
  - id: IN-06
    severity: info
    disposition: open
    title: "iOS free-space reading counts purgeable space"
  - id: IN-07
    severity: info
    disposition: open
    title: "Docs and website example are inconsistent with the code in small ways (the uncommitted edits are included)"
open: 7
total: 16
recorded: 2026-12-19T06:07:55.553Z
---

# Phase 15: Code Review Disposition

| Finding | Severity | Disposition | Source |
|---------|----------|-------------|--------|
| CR-01 | critical | fixed | 15-REVIEW-FIX.md, commit e3ac3b7 (fix report titles it differently) |
| WR-01 | warning | fixed | 15-REVIEW-FIX.md, commit 331aadf (fix report titles it differently) |
| WR-02 | warning | fixed | 15-REVIEW-FIX.md |
| WR-03 | warning | fixed | 15-REVIEW-FIX.md, commit bb6eed3 (fix report titles it differently) |
| WR-04 | warning | skipped | 15-REVIEW-FIX.md |
| WR-05 | warning | fixed | 15-REVIEW-FIX.md, commit 37f5521 (fix report titles it differently) |
| WR-06 | warning | fixed | 15-REVIEW-FIX.md, commit 0d06bdf (fix report titles it differently) |
| WR-07 | warning | fixed | 15-REVIEW-FIX.md, commit 00cd017 (fix report titles it differently) |
| WR-08 | warning | skipped | 15-REVIEW-FIX.md |
| IN-01 | info | open | - |
| IN-02 | info | open | - |
| IN-03 | info | open | - |
| IN-04 | info | open | - |
| IN-05 | info | open | - |
| IN-06 | info | open | - |
| IN-07 | info | open | - |

Dispositions: `open` (recorded, not yet triaged), `fixed`, `skipped`, `deferred`.
Set `deferred` by hand and put the reason in the Source cell; both are preserved. A `|` in the reason is kept as prose and escaped on the next run.
Re-running the gate keeps every row it can. A row the current review no longer reports is kept and its Source cell flagged, so a finding does not leave this record silently. ONE exception: when a finding id is REUSED by a different finding, the earlier decision cannot keep a row — the id is taken — and it is dropped. A RECORDED decision (anything but `open`) is named on the console when that happens; a row still at `open` is replaced silently, because `open` records no decision to lose.
