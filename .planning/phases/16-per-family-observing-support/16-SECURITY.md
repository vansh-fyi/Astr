---
phase: 16
slug: per-family-observing-support
status: verified
threats_open: 0
asvs_level: 1
block_on: high
created: 2026-12-20
---

# Phase 16 security

Register authored at plan time. Audited at `ab95ab3` by gsd-security-auditor. 20 closed, 1 open below the block threshold.

| Threat ID | Severity | Status |
| --- | --- | --- |
| T-16-01 | high | closed |
| T-16-02 | medium | closed |
| T-16-03 | high | closed |
| T-16-04 | medium | closed |
| T-16-05 | high | closed |
| T-16-06 | medium | closed |
| T-16-07 | high | closed |
| T-16-08 | medium | closed |
| T-16-09 | high | closed |
| T-16-10 | high | closed |
| T-16-11 | medium | closed |
| T-16-12 | high | closed |
| T-16-13 | high | closed |
| T-16-14 | medium | open (non-blocking) |
| T-16-15 | high | closed |
| T-16-16 | medium | closed |
| T-16-17 | high | closed |
| T-16-18 | high | closed |
| T-16-19 | high | closed |
| T-16-20 | high | closed |
| T-16-SC | high | closed |

## Open, non-blocking

T-16-14 (medium): inputs and windows are bounded, but the satellite pass search (`satellite_observing.dart`) and small-body daily loop (`small_body_observing.dart`) run on the calling isolate. No screen calls them yet. Isolate them before Phases 17/18 show them. Not accepted as a risk.

## Residual notes

- The SGP4 publisher states no licence; cleared only by owner approval B.
- The compressed-size cap applies only when Content-Length is declared.
- The reference ledger gate is run by hand.
- `lib/hive/hive.dart` logs a box-open error verbatim.

## Security Audit

| Date | Threats found | Closed | Open |
| --- | --- | --- | --- |
| 2026-12-20 | 21 | 20 | 1 |
