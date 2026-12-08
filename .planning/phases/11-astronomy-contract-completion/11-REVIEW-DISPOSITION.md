---
phase: 11
review: 11-REVIEW.md
titles: json
findings:
  - id: CR-01
    severity: critical
    disposition: fixed
    title: "Home night key (noon frame) does not determine the computed night (sunrise switch), so the same key can show an ended or a different night"
  - id: WR-01
    severity: warning
    disposition: fixed
    title: "Objects graph silently drops failed Moon/Sun layers; contract says the layer \"keeps its own outcome\""
  - id: WR-02
    severity: warning
    disposition: fixed
    title: "Daily altitude peak (shown as TRANSIT) is null whenever the day's maximum falls on an edge sample, so a complete day reads \"Transit unavailable\""
  - id: WR-03
    severity: warning
    disposition: fixed
    title: "Moon-rise \"unsettled\" check ignores the day-level limitation, so an incomplete Moon day can hide an uncertified rise inside the night without a note"
  - id: WR-04
    severity: warning
    disposition: fixed
    title: "Darkness keyed per UTC hour is computed once at whatever minute the hour first ran, so the Moon altitude is up to ~59 minutes stale (comment claims a quiet refresh)"
  - id: WR-05
    severity: warning
    disposition: fixed
    title: "`JplAstroEngine` re-reads a malformed kernel on every request, contradicting the documented memoisation policy"
  - id: WR-06
    severity: warning
    disposition: fixed
    title: "Objects graph \"NOW\" marker and current-position dot use the wall clock instead of the injected observer clock"
  - id: IN-01
    severity: info
    disposition: open
    title: "Every topocentric operation stops on 2027-02-27, 85 days from now"
  - id: IN-02
    severity: info
    disposition: open
    title: "`CurrentInput.retryable` is true for any limit-less failure, including deterministic typed ones"
  - id: IN-03
    severity: info
    disposition: open
    title: "`AstronomyEventIndeterminate.recoverable` is never set to true"
  - id: IN-04
    severity: info
    disposition: open
    title: "Deep-sky positions return sentinel `magnitude: 0` and `distance: 0`"
  - id: IN-05
    severity: info
    disposition: open
    title: "Event-ledger validator certifies crossings with a different rule than the runtime"
  - id: IN-06
    severity: info
    disposition: open
    title: "Darkness readout says \"Moon position unavailable\" for a phase failure or an unsupported date"
open: 6
total: 13
recorded: 2026-12-04T12:42:18.568Z
---

# Phase 11: Code Review Disposition

| Finding | Severity | Disposition | Source |
|---------|----------|-------------|--------|
| CR-01 | critical | fixed | 11-REVIEW-FIX.md |
| WR-01 | warning | fixed | 11-REVIEW-FIX.md |
| WR-02 | warning | fixed | 11-REVIEW-FIX.md |
| WR-03 | warning | fixed | 11-REVIEW-FIX.md |
| WR-04 | warning | fixed | 11-REVIEW-FIX.md |
| WR-05 | warning | fixed | 11-REVIEW-FIX.md |
| WR-06 | warning | fixed | 11-REVIEW-FIX.md |
| IN-01 | info | open | - |
| IN-02 | info | open | - |
| IN-03 | info | open | - |
| IN-04 | info | open | - |
| IN-05 | info | open | - |
| IN-06 | info | open | - |

Dispositions: `open` (recorded, not yet triaged), `fixed`, `skipped`, `deferred`.
Set `deferred` by hand and put the reason in the Source cell; both are preserved. A `|` in the reason is kept as prose and escaped on the next run.
Re-running the gate keeps every row it can. A row the current review no longer reports is kept and its Source cell flagged, so a finding does not leave this record silently. ONE exception: when a finding id is REUSED by a different finding, the earlier decision cannot keep a row — the id is taken — and it is dropped. A RECORDED decision (anything but `open`) is named on the console when that happens; a row still at `open` is replaced silently, because `open` records no decision to lose.
