---
phase: 10
review: 10-REVIEW.md
titles: json
findings:
  - id: CR-01
    severity: Critical
    disposition: fixed
    title: "Date stepper and picker select a different observing night than the one shown"
  - id: WR-01
    severity: Warning
    disposition: fixed
    title: "`updateDate` cancels in-flight place-name resolution and pending persistence"
  - id: WR-02
    severity: Warning
    disposition: deferred
    title: "The selectable date range and its copy contradict the weather retention window"
  - id: WR-03
    severity: Warning
    disposition: fixed
    title: "Range check and \"past/future night\" toast use the phone's date, not the observer's"
  - id: WR-04
    severity: Warning
    disposition: fixed
    title: "GPS reminder controller can wedge permanently on an unexpected error"
  - id: WR-05
    severity: Warning
    disposition: fixed
    title: "Reminder dialog is not deferred behind screens pushed inside the shell"
  - id: WR-06
    severity: Warning
    disposition: fixed
    title: "Object type pill shows \"Galaxie\""
  - id: WR-07
    severity: Warning
    disposition: fixed
    title: "A disabled \"Retry\" is still drawn when Retry is deliberately not offered"
  - id: WR-08
    severity: Warning
    disposition: fixed
    title: "Sky verdict uses the wall clock instead of the observer clock"
  - id: WR-09
    severity: Warning
    disposition: fixed
    title: "Forecast nights start from the civil date, skipping the night in progress"
  - id: WR-10
    severity: Warning
    disposition: fixed
    title: "Delete flow claims a reset that may have failed, and uses a different place-equality than the sheet"
  - id: WR-11
    severity: Warning
    disposition: fixed
    title: "Superseded location acquisitions still reach the platform concurrently"
  - id: WR-12
    severity: Warning
    disposition: fixed
    title: "Web modal hook can steal focus back from the restored trigger (uncommitted)"
  - id: IN-01
    severity: Info
    disposition: open
    title: "Absolute `package:astr/` imports inside `lib/`"
  - id: IN-02
    severity: Info
    disposition: open
    title: "Dead and misleading code"
  - id: IN-03
    severity: Info
    disposition: open
    title: "GoRouter diagnostics are always on"
  - id: IN-04
    severity: Info
    disposition: open
    title: "Cold-start deep links are dropped through the splash redirect"
  - id: IN-05
    severity: Info
    disposition: open
    title: "Website stylesheet and a11y nits (uncommitted)"
  - id: IN-06
    severity: Info
    disposition: open
    title: "Small copy and duplication issues"
open: 6
total: 19
recorded: 2026-11-02T19:00:22.490Z
---
# Phase 10: Code Review Disposition

| Finding | Severity | Disposition | Source |
|---------|----------|-------------|--------|
| CR-01 | Critical | fixed | quick 261103-1nr, app e1035e2 (one night rule `observingNightInstant`; stepper, picker and top bar select the night they name; runtime-contracts date-selection paragraph); source copies resynced in site commit 6fb4a18 |
| WR-01 | Warning | fixed | quick 261103-1nr, app 1c4508a (`_placeGeneration`, a date change keeps the name lookup and queued write) |
| WR-02 | Warning | deferred | Phase 19 for weather coverage; current calendar copy corrected |
| WR-03 | Warning | fixed | 2026-12-02 engineering follow-up |
| WR-04 | Warning | fixed | 2026-12-02 engineering follow-up |
| WR-05 | Warning | fixed | 2026-12-02 engineering follow-up |
| WR-06 | Warning | fixed | 2026-12-02 engineering follow-up |
| WR-07 | Warning | fixed | quick 261103-1nr, site e1d16c3 (page, React, playground, canonical Dart) then app 555bd9f (byte mirror and tests) |
| WR-08 | Warning | fixed | quick 261103-1nr, app f463665 (observer clock in the verdict's right-now state) |
| WR-09 | Warning | fixed | quick 261103-1nr, app defaa7f (Forecast key on the observing frame; runtime-contracts Forecast paragraph); site copies and page in 6fb4a18 |
| WR-10 | Warning | fixed | 2026-12-02 engineering follow-up |
| WR-11 | Warning | fixed | 2026-12-02 engineering follow-up |
| WR-12 | Warning | fixed | 2026-12-02 engineering follow-up |
| IN-01 | Info | open | - |
| IN-02 | Info | open | - |
| IN-03 | Info | open | - |
| IN-04 | Info | open | - |
| IN-05 | Info | open | - |
| IN-06 | Info | open | - |

Dispositions: `open` (recorded, not yet triaged), `fixed`, `skipped`, `deferred`.
