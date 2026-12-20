---
phase: 16-per-family-observing-support
plan: "08"
subsystem: testing
tags: [acceptance-audit, cat-07, jpl-sbdb, celestrak, native-smoke, macos, rights-ledger]

requires:
  - phase: 16-per-family-observing-support
    provides: 16-01 to 16-04 family adapters and qualification records; 16-05 provider clients; 16-06 owned orbits and the opt-in smoke harness; 16-07 examples and source matrix; 16-09 input ledger
provides:
  - scripts/ephemeris/check_observing_family_acceptance.py (self-test and check modes)
  - the Phase 16 evidence map in docs/session-handoff.md
  - one approved native live run per provider on macOS
affects: [16-verification, 17, 18, 20]

actuals:
  tokens: 11000
  tasks: 3
  commits: 3
commits: 3
plan_head_before: 0a0af7c9177c86743d11de12144756fdd254c8e3
plan_head_after: 52ebac1ce267ac4dbbb7f02dd08a4db8d676dc6d

tech-stack:
  added: []
  patterns:
    - "The acceptance audit holds the family and gate list in code, so an evidence map cannot drop one"
    - "A live provider call needs its own dated opt-in; an eligible ledger row is not one"

key-files:
  created:
    - scripts/ephemeris/check_observing_family_acceptance.py
  modified:
    - docs/session-handoff.md
    - docs/observing-reference-inputs.md
    - docs/orbit-provider-contracts.md
    - docs/runtime-contracts.md

key-decisions:
  - "CAT-07 stays open: moons and both satellite branches are blocked in the audit"
  - "The owner approved one native smoke test on 2026-12-20; any further live provider check needs a new approval"
  - "Small bodies pass on one live asteroid lookup; no live comet answer has been read"

requirements-completed: []  # CAT-07 is still open

coverage:
  - id: D1
    description: "The audit refuses incomplete, synthetic-as-physical and unapproved evidence"
    requirement: CAT-07
    verification:
      - kind: other
        ref: "python3 scripts/ephemeris/check_observing_family_acceptance.py --self-test"
        status: pass
    human_judgment: false
  - id: D2
    description: "Both providers answer through the app's own clients on a native target, with distinct identities, retention and offline reopen"
    requirement: CAT-07
    verification:
      - kind: e2e
        ref: "integration_test/orbit_provider_native_smoke_test.dart on macOS, 2026-12-20"
        status: pass
    human_judgment: false
  - id: D3
    description: "The release check passes for every promised family"
    requirement: CAT-07
    verification:
      - kind: other
        ref: "python3 scripts/ephemeris/check_observing_family_acceptance.py --check"
        status: fail
    human_judgment: true
    rationale: "Three families are blocked on NOTICE credits and on satellite element-age evidence that needs inputs and owner decisions"

duration: two sessions; Tasks 2 and 3 about 12 min
completed: 2026-12-20
status: complete
---

# Phase 16 Plan 08: CAT-07 acceptance audit and live provider check Summary

**Seven of ten families pass the offline acceptance audit after one approved macOS run against JPL SBDB and CelesTrak; CAT-07 stays open on the moon credit and both satellite branches.**

## Performance

- **Sessions:** Task 1 in the run of 2026-12-20 that stopped before the checkpoint; Tasks 2 and 3 in a continuation ending about 06:35Z
- **Tasks:** 3 of 3
- **Files:** 5 across the three commits

## Task Commits

1. **Task 1 (tracer): audit and evidence map** - `221dfe2` (feat). Found present and not redone.
2. **Task 2: record the owner's approval** - `93c451a` (docs)
3. **Task 3: live check and final evidence** - `52ebac1` (docs)

Planning files stay on disk and are not committed. No website file changed. Nothing was pushed.

## Task 2 decision

The owner answered "Approve both" on 2026-12-20: one smoke test from this Mac, at most one SBDB request and two CelesTrak requests, contact string of approval A, no email. Recorded on the two live rows of the input ledger and in the handoff. No reference download or correspondence.

## Live smoke test

Run once at 06:29Z, passed. **Two provider requests were sent.**

| Provider | Outcome | Requests |
| --- | --- | --- |
| JPL SBDB | Solution found, retained, reopened from storage, position computed | 1 |
| CelesTrak | Element set found, retained, reopened, position refused (`orbitAgeUnqualified`) | 1 element request, no catalogue request, no stop |

The request count for CelesTrak was read from the client's stored policy record. For SBDB it follows from the client, which makes one request per lookup and no retry, and from the harness asserting that the second lookup was served from storage.

## Acceptance audit (`--check`, exit 1)

| Family | Result |
| --- | --- |
| star, deep-sky, planet | supported |
| asteroid, comet, near-parabolic, hyperbolic | supported |
| natural-satellite | blocked: `NOTICE` lacks the Solar System Dynamics credit |
| satellite-near-earth, satellite-deep-space | blocked: no element-age window, no calibration, `NOTICE` lacks AIAA 2006-6753 |

The plan's `<automated>` chain for Task 3 therefore ends in a failure, as the plan requires while evidence is missing.

## Verification

| Check | Result |
| --- | --- |
| `flutter test --no-pub test/features/astronomy test/features/catalog test/core/engine` | 1,036 passed |
| `flutter analyze` on catalogue, astronomy, engine, their tests and `integration_test` | exit 1: 0 errors, 16 warnings, 235 infos; this plan changed no Dart file |
| `validate_phase11_topocentric.dart` | passed; 9.99″ against 25″ |
| Matrix, identity, ledger and audit self-test checks | exit 0 |
| Matrix-check and release unit tests | 154 passed, 1 skipped |
| `sync-source.mjs --check`, `check-observing-families.mjs` | passed; 127 copies match |
| `tsc`, `lint`, `build`, `build:turbo`, `check`, `check -- --http prod` | all exit 0 |

The tests ran on a tree that also holds other uncommitted work (`NOTICE`, `pubspec.yaml`, `catalogue_release_reader.dart`, icon files).

Analytics during `--http prod`: a scratchpad preload gave the check's headless Chrome a DNS rule for `clarity.ms`, `*.clarity.ms` and `c.bing.com` (58 launches carried it). A separate network log showed a mapped host failing with `ERR_NAME_NOT_RESOLVED`. No committed file or check assertion changed.

**Unrun:** full Flutter suite; phone, release or web smoke test; visual review (no rendered surface changed). **Reopened tasks:** none, because no new input was admitted.

## Deviations from Plan

**1. [Rule 3 - Blocking] macOS build failed on the deployment target.**
- **Found during:** Task 3, in a build-only attempt before any run (no defines, nothing launched, so no request).
- **Issue:** Xcode 27.2 rejects the project's `MACOSX_DEPLOYMENT_TARGET` 10.15.
- **Fix:** built and ran with `FLUTTER_XCODE_MACOSX_DEPLOYMENT_TARGET=12.0`. No committed project file, signing setting or entitlement changed. The permanent fix is an open item.

**2. [Rule 1 - Bug] Stale statements.** `docs/orbit-provider-contracts.md` and `docs/runtime-contracts.md` said no live request had been made. Corrected in `52ebac1`; neither is in the plan's file list.

**3. Cleanup beyond the plan.** The test app in `build/` had the private values compiled in and would have called both providers if launched. It was rebuilt without them and the define file was removed.

## Unresolved

- **Satellites:** element-age limit (matched orbit windows, a low-orbit source) and a verified WGS84 height source.
- **`NOTICE`:** both credits, waiting because the file holds other uncommitted work.
- **CelesTrak:** empty-answer texts still unverified; nothing calls `resumeAfterInvestigation`.
- **Small bodies:** no live comet answer read; many comets are unsupported on element age.
- **Prohibitions** in the plan frontmatter (no publishing of provider data, no substitute position) stay for the verifier. No payload or identifier is in the three commits or the run log lines recorded here.
- **Local trace:** the macOS app container keeps `orbit_smoke_policy` with the time of the CelesTrak request.

## Known Stubs

None.

## Self-Check: PASSED

- `scripts/ephemeris/check_observing_family_acceptance.py` exists and is tracked.
- Commits `221dfe2`, `93c451a`, `52ebac1` are ancestors of HEAD.
