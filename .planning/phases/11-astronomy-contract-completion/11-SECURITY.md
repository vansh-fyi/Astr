---
phase: "11"
slug: "astronomy-contract-completion"
status: verified
# threats_open = count of OPEN threats at or above workflow.security_block_on severity (the blocking gate)
threats_open: 0
asvs_level: 1
created: "2026-12-04"
---

# Phase 11 — Security

> Per-phase security contract: threat register, accepted risks, and audit trail.

---

## Trust Boundaries

| Boundary | Description | Data Crossing |
|----------|-------------|---------------|
| Pinned reference inputs → offline generators/validators | NAIF kernels, IERS archives and Python wheels enter the reference reproduction | Public scientific data; integrity-critical (digests pinned) |
| Bundled kernel asset → app ephemeris | `assets/ephemeris/de442s.bsp` decoded at runtime | Public data; integrity-critical (SHA-256 pinned) |
| Observer site (GPS / saved place / height source) → astronomy operations | Coordinates and effective height qualify every calculation | Location (personal, low sensitivity on device) |
| Async astronomy results → UI publication | Late completions keyed by place, date, frame and height | Derived display data |

---

## Threat Register

| Threat ID | Category | Component | Severity | Disposition | Mitigation | Status |
|-----------|----------|-----------|----------|-------------|------------|--------|
| T-11-01 | Tampering | Pinned input and fixture | high | mitigate | `require_pinned` before `furnsh` in both generators; validators check kernel sha256 + size before decoding | closed |
| T-11-02 | Tampering | Accuracy report | medium | mitigate | Limits predeclared in `docs/data/astronomy-phase-11-qualification.json`; validators and `jpl_astro_engine_test.dart` compare actual output | closed |
| T-11-03 | Tampering | Independent event inputs | medium | mitigate | `--verify-finals` archive check; `validate_phase11_events.dart` requires zero topology mismatches | closed |
| T-11-04 | Denial of service | Horizon search | high | mitigate | `horizon_events.dart` caps evaluations at 4096, rejects invalid samples, typed `HorizonSearchIndeterminate` | closed |
| T-11-05 | Tampering | Input provenance and result mapping | high | mitigate | Site/height/coverage validation (`astronomy_observer_site.dart`, `jpl_operation_coverage.dart`); distinct typed outcomes (`astronomy_outcome.dart`) | closed |
| T-11-06 | Tampering | Effective observer site | medium | mitigate | Height snapshot per exact coordinates; effective height in key and provenance | closed |
| T-11-07 | Denial of service | Kernel load retry | medium | mitigate | Memo cleared only for the identical recoverable failed attempt; inputs rejected before load/search | closed |
| T-11-08 | Tampering | Current-input publication | high | mitigate | `forKey`/`settledForKey` withhold non-current keys; generation guard in `astr_context_provider.dart` | closed |
| T-11-09 | Denial of service | Home Retry action | medium | mitigate | Retry only for recoverable failure, ignored while loading, invalidates one provider | closed |
| T-11-10 | Tampering | Fixed object geometry | medium | mitigate | `_validDirection` RA/Dec check; `objectDayMismatch` date/site/target check | closed |
| T-11-11 | Tampering | Optional graph layer | medium | mitigate | Only certified crossings inside the civil day and plot window, matched to site and frame | closed |
| T-11-12 | Tampering | Forecast fact projection | medium | mitigate | Typed unsupported / height-required / failed Moon limits; selected-date key via `settledForKey` | closed |
| T-11-13 | Tampering | Compatibility paths bypassing qualification | high | mitigate | One typed interface; `ephemeris_boundary_test.dart` guards retired methods | closed |
| T-11-14 | Tampering | Published proof and bundled asset | medium | mitigate | `bundled_kernel_test.dart` hashes the asset; published digests and limits equal code constants | closed |
| T-11-15 | Tampering | Moon sibling availability | medium | mitigate | Sun/Moon facts computed independently; phase does not wait for events | closed |
| T-11-16 | Tampering | Conditions graph marker placement | medium | mitigate | Rises filtered to the night interval under the night key | closed |
| T-11-17 | Tampering | Home composite guidance | high | mitigate | Operation key `sky-verdict-v2`; pending on stale keys; withheld with `InputLimit`s | closed |
| T-11-SC | Tampering | Dependency supply chain | high | mitigate | No dependency manifest/lockfile changed in the phase; wheels hash-listed and installed `--no-index --no-deps`; runtime SpiceyPy/CSPICE version check | closed |

*Status: open · closed · open — below high threshold (non-blocking)*
*Severity: critical > high > medium > low — only open threats at or above workflow.security_block_on count toward threats_open*
*Disposition: mitigate (implementation required) · accept (documented risk) · transfer (third-party)*

### Informational (non-blocking, from the audit)

- The legacy Meeus `calculateRiseSet` (`lib/core/engine/astro_engine.dart:62`) is unreachable from `lib/` (tests only) but is not in the retired-name regex of `ephemeris_boundary_test.dart`.
- `scripts/ephemeris/requirements.txt` pins versions, not hashes; wheel hash checking is a README step, and only SpiceyPy/CSPICE versions are checked at runtime.

---

## Accepted Risks Log

No accepted risks.

*Accepted risks do not resurface in future audit runs.*

---

## Security Audit Trail

| Audit Date | Threats Total | Closed | Open | Run By |
|------------|---------------|--------|------|--------|
| 2026-12-04 | 18 | 18 | 0 | gsd-security-auditor (ASVS L1, block_on high) |

---

## Sign-Off

- [x] All threats have a disposition (mitigate / accept / transfer)
- [x] Accepted risks documented in Accepted Risks Log
- [x] `threats_open: 0` confirmed
- [x] `status: verified` set in frontmatter

**Approval:** verified 2026-12-04
