# Phase 18 review disposition

## Incremental review of `43cdb880..dff161b9`

The [incremental review](18-REVIEW.md) covered 37 files. The [fix report](18-REVIEW-FIX.md) records the commits and automated regression checks for all four findings.

| ID | Severity | Status | Finding | Commit |
|----|----------|--------|---------|--------|
| CR-01 | critical | fixed | Rise and set can describe the previous version of the object | `9560f75c` |
| WR-01 | warning | fixed | A full SATCAT name record loses a valid cooldown on cancellation | `a836a87a` |
| WR-02 | warning | fixed | A missing HTTP status can erase the count for a SATCAT request that reached the service | `2c0b77fa` |
| WR-03 | warning | fixed | A body failure can shorten a provider's stated wait | `153e0356` |

## Original review at `43cdb880`

The original review covered 42 files. The table below preserves the recorded dispositions for that review. Finding IDs in this table refer to the original report.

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
