---
phase: 12
review: 12-REVIEW.md
titles: json
findings:
  - id: WR-01
    severity: warning
    disposition: fixed
    title: "Lookup-state invariants are `assert` only, so they vanish in profile and release builds"
  - id: WR-02
    severity: warning
    disposition: fixed
    title: "A retired redirect whose object has no record answers a plain miss"
  - id: WR-03
    severity: warning
    disposition: fixed
    title: "Split targets bypass the redirects and the candidate carries the unresolved ID"
  - id: WR-04
    severity: warning
    disposition: fixed
    title: "Ledger check does not validate merge, split or retire lines"
  - id: WR-05
    severity: warning
    disposition: fixed
    title: "`ledger_head_sha256` is written but nothing ever verifies it"
  - id: WR-06
    severity: warning
    disposition: fixed
    title: "`existing_assignments` discards every kept ID on any parse error"
  - id: WR-07
    severity: warning
    disposition: fixed
    title: "Validators rely on bare `assert`, so `python -O` / `PYTHONOPTIMIZE` makes them pass vacuously"
  - id: WR-08
    severity: warning
    disposition: fixed
    title: "Matrix validator accepts cells that contradict their sources"
  - id: WR-09
    severity: warning
    disposition: fixed
    title: "Forbidden-claims scan has gaps in coverage and a very broad escape hatch"
  - id: WR-10
    severity: warning
    disposition: fixed
    title: "Reference migrator is a non-atomic read-modify-write and leaves duplicate references"
  - id: WR-11
    severity: warning
    disposition: fixed
    title: "`--core-out` can delete or overwrite any tracked file outside four directories"
  - id: IN-01
    severity: info
    disposition: open
    title: "Source-record licence check uses a substring of a normalised token"
  - id: IN-02
    severity: info
    disposition: open
    title: "Adapter answers \"not found\" for an ID the ledger minted"
  - id: IN-03
    severity: info
    disposition: open
    title: "Probe harness duplicates the recents cap and leaves a partial file on failure"
  - id: IN-04
    severity: info
    disposition: open
    title: "Latent crashes in prototype tooling"
  - id: IN-05
    severity: info
    disposition: open
    title: "Dead `SEED_FAMILY` entry and brittle inventory regex"
open: 5
total: 16
recorded: 2026-12-07T08:33:18.134Z
---

# Phase 12: Code Review Disposition

| Finding | Severity | Disposition | Source |
|---------|----------|-------------|--------|
| WR-01 | warning | fixed | 12-REVIEW-FIX.md |
| WR-02 | warning | fixed | 12-REVIEW-FIX.md |
| WR-03 | warning | fixed | 12-REVIEW-FIX.md |
| WR-04 | warning | fixed | 12-REVIEW-FIX.md |
| WR-05 | warning | fixed | 12-REVIEW-FIX.md |
| WR-06 | warning | fixed | 12-REVIEW-FIX.md |
| WR-07 | warning | fixed | 12-REVIEW-FIX.md |
| WR-08 | warning | fixed | 12-REVIEW-FIX.md (partly: 3 stars-bright-core cells need an owner decision, listed in PENDING_OWNER_SOURCE_REFS) |
| WR-09 | warning | fixed | 12-REVIEW-FIX.md |
| WR-10 | warning | fixed | 12-REVIEW-FIX.md |
| WR-11 | warning | fixed | 12-REVIEW-FIX.md |
| IN-01 | info | open | - |
| IN-02 | info | open | - |
| IN-03 | info | open | - |
| IN-04 | info | open | - |
| IN-05 | info | open | - |

Dispositions: `open` (recorded, not yet triaged), `fixed`, `skipped`, `deferred`.
Set `deferred` by hand and put the reason in the Source cell; both are preserved. A `|` in the reason is kept as prose and escaped on the next run.
Re-running the gate keeps every row it can. A row the current review no longer reports is kept and its Source cell flagged, so a finding does not leave this record silently.
