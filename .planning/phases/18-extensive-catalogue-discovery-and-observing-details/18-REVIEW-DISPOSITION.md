# Phase 18 review disposition

Source: 18-REVIEW.md (standard depth, 42 files, 2 critical, 6 warning, 4 info). Advisory; nothing blocked. Every finding is `open` (not triaged by the owner yet). Written by the orchestrator during the unattended run; no finding was fixed.

| ID | Severity | Status | Note |
|----|----------|--------|------|
| CR-01 | critical | fixed (198b8d97) | `cloudStale` missing from `CatalogueVisibilityKey`; stale-forecast disclosure can vanish. Reachable in the app. |
| CR-02 | critical | open | Discovery never honours `Retry-After`. Latent until an operation is cleared; fix before any clearance. |
| WR-01 | warning | open | `_askRemote` timeout does not cancel the exchange. |
| WR-02 | warning | open | Cancelled SATCAT job reported as offline and escalates back-off. |
| WR-03 | warning | open | `retry()`/`loadMore()` `finally` clears flags of a newer search. |
| WR-04 | warning | open | 32-bit sky fingerprint used as cache-key equality. |
| WR-05 | warning | open | `CelestialObject ==` compares id only; providers keyed on the whole object. |
| WR-06 | warning | open | Name searches have no durable cadence record. |
| IN-01 | info | open | Dead code. |
| IN-02 | info | open | Snapshot size counts characters; future `retrievedAt` never expires. |
| IN-03 | info | open | Possible doubled screen-reader output. |
| IN-04 | info | open | Per-object provider families never dispose. |
