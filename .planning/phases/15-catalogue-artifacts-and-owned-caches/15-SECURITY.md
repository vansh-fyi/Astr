---
phase: "15"
slug: catalogue-artifacts-and-owned-caches
status: verified
threats_open: 0
asvs_level: 1
block_on: high
created: "2026-12-19"
---

# Phase 15 security verification

The declared plan threats were checked against the implemented local-release, file verification and ownership controls. The audit covers the local fake bucket and fixture lifecycle. Physical-device qualification, the D0 bucket gate and real-input publication remain pending separately.

## Trust boundaries

| Boundary | Data crossing |
| --- | --- |
| Local source input to release builder | Source pins, approval fingerprints, row membership, identifiers and immutable inventory |
| Verified release to fake bucket and app storage | Release pointers, manifest and artifact bytes, install candidate and recovery state |
| Detail visits and in-flight work to owned storage | Resolved identity, ownership generation, payloads, calculated values and query entries |
| Runtime evidence to the documentation example | Result status, release provenance, preserved identity and eligible Retry |

## Threat register

| Threat ID | Component | Severity | Disposition | Mitigation and evidence | Status |
| --- | --- | --- | --- | --- | --- |
| T-15-01 | Build, install and bounded read | High | Mitigate | The manifest and inventory are verified before activation. `catalogue_release_test.dart` crosses the Python build, local bucket and production Dart composition and exercises missing and damaged artifacts. [15-01](15-01-SUMMARY.md#verification) | Closed |
| T-15-02 | Manifest and identity agreement | High | Mitigate | Both runtimes check the same manifest, path, alias and cursor vectors, including refusals. [15-01](15-01-SUMMARY.md#verification) | Closed |
| T-15-03 | Durable route visits | High | Mitigate | The detail route records a resolved visit through the Recents provider. Route and Hive tests cover restoration and offline Popular. [15-02](15-02-SUMMARY.md#verification) | Closed |
| T-15-04 | Ordering, redirects and ownership | High | Mitigate | The Recents ledger records ordered canonical visits and generations. Tests cover the 40-entry cap, alias and redirect paths, failed writes and saved notes. [15-02](15-02-SUMMARY.md#verification) | Closed |
| T-15-05 | Restartable pipeline | High | Mitigate | The pipeline checks checkpoint output hashes before reuse. The source pipeline suite compares resumed outputs against a clean build. [15-03](15-03-SUMMARY.md#verification) | Closed |
| T-15-06 | Source eligibility and coverage | High | Mitigate | The pipeline verifies approved pins and reconciles declared membership, counts and quarantine before acknowledging a release. Tests exercise incorrect membership and absent or edited approval. [15-03](15-03-SUMMARY.md#verification) | Closed |
| T-15-07 | Local publish and rollback | High | Mitigate | The fake publisher checks inventory, source rights and approval before mutation. Locked pointer updates and writer-kill tests check recovery and refusal. [15-04](15-04-SUMMARY.md#verification) | Closed |
| T-15-08 | Scratch isolation | High | Mitigate | The pipeline checks the ignored scratch root and marks dry runs. The publisher refuses scratch locations and dry-run manifests. [15-04](15-04-SUMMARY.md#verification) | Closed |
| T-15-09 | Candidate and free-space gate | High | Mitigate | Installer preflight uses typed refused outcomes for inadequate or unavailable free space. Tests verify the prior release remains usable until a successful candidate open. [15-05](15-05-SUMMARY.md#verification) | Closed |
| T-15-10 | Killed installer and rollback | High | Mitigate | The installer and reader recover across persisted seams. Process-kill and rollback tests assert release identity, persistence and user metadata. [15-05](15-05-SUMMARY.md#verification) | Closed |
| T-15-11 | Eviction and late writes | High | Mitigate | Recents invalidates the generation before cleanup. The owned-cache tests pause writes across eviction, reopening and restart. [15-06](15-06-SUMMARY.md#verification) | Closed |
| T-15-12 | Payload and query cache budgets | High | Mitigate | `CatalogueOwnedCache` and `CatalogueQueryCache` check ownership, size and expiration. Boundary fixtures cover capped stores and old generations. [15-06](15-06-SUMMARY.md#verification) | Closed |
| T-15-13 | Offline example provenance | Medium | Mitigate | The callable Flutter example consumes an envelope from the real provider composition. Widget and browser checks establish retained fixture content and provenance. [15-07](15-07-SUMMARY.md#verification) | Closed |
| T-15-14 | Recovery and evidence states | Medium | Mitigate | The verified release and Hive fixtures exercise distinct failure and ownership states. The reproduction guide names required approvals, pins and pending inputs. [15-07](15-07-SUMMARY.md#verification) | Closed |
| T-15-SC | Package installation | Low | Accept | The plan's common accepted-risk row uses existing dependencies. The phase changed no dependency manifests or lockfiles. | Closed |

## Accepted risks

The plan's low-severity package-installation risk is recorded once across the seven plans. The native free-space channel takes an app-support path from its Dart caller and returns the free-byte count. The tests cover typed fallback. Native device measurements remain part of release qualification.

## Security audit trail

| Audit date | Threats total | Closed | Open | Method |
| --- | --- | --- | --- | --- |
| 2026-12-19 | 15 | 15 | 0 | ASVS level 1, declared plan mitigations corroborated by source and local test evidence |
