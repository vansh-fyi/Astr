---
phase: 17-iss-tracking-in-objects
plan: "04"
subsystem: api
tags: [iss, celestrak, provider-policy, recovery, hive, fake-clock]

requires:
  - phase: 16-per-family-observing-support
    provides: CelestrakOrbitClient with its durable provider-wide stop, fake transport and clock test doubles
provides:
  - a test-only CelestrakRecoveryPolicy.automatic with the D-04 recovery rules
  - the app's default behaviour unchanged, every refusal stays stopped
  - the provider contract stating intended behaviour, device behaviour and the missing authorization
affects: [17-08, 17-09, 17-10]

actuals:
  tokens: 11493
  tasks: 2
  commits: 2
commits: 2
plan_head_before: 005356b48c8c92ffbb7dd308640e5cbc16ebb37c
plan_head_after: e96610fdad3af32edfeb5f639b8fab138357dfc9

tech-stack:
  added: []
  patterns:
    - a permitted attempt is spent in the same durable write as the request time, so an unrecorded outcome stays stopped
    - a policy that lacks permission is selectable only from tests, enforced by an analyzer warning

key-files:
  created: []
  modified:
    - lib/features/catalog/data/repositories/celestrak_orbit_client.dart
    - test/features/catalog/data/repositories/orbit_provider_client_test.dart
    - test/features/catalog/data/services/catalogue_orbit_integration_test.dart
    - docs/orbit-provider-contracts.md

key-decisions:
  - "17-04: the app keeps investigationOnly; the D-04 recovery is CelestrakRecoveryPolicy.automatic, chosen only by tests until written CelesTrak clarification or an owner-approved policy reading exists"
  - "17-04: a recovery attempt is spent before it leaves; no complete answer waits another 24 hours, and an unrecorded outcome holds until another app version"
  - "17-04: stops written under the app's policy carry no version or wait, so no later policy lifts them"

requirements-completed: []

coverage:
  - id: D1
    description: "Under the test policy, a 500 or 503 allows one serialized attempt at or after 24 hours, across restarts and concurrent calls"
    requirement: "ISS-04"
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/orbit_provider_client_test.dart#CelesTrak recovery (test policy)"
        status: pass
    human_judgment: false
  - id: D2
    description: "Other statuses hold for the app version that got them; unversioned and damaged stops stay stopped"
    requirement: "ISS-04"
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/orbit_provider_client_test.dart#never lifts a stop recorded without a version"
        status: pass
    human_judgment: false
  - id: D3
    description: "The app's own composition sends nothing after a refusal; a saved element set stays served with its own fetch time and element age"
    requirement: "ISS-04"
    verification:
      - kind: integration
        ref: "test/features/catalog/data/services/catalogue_orbit_integration_test.dart#a refused element set"
        status: pass
    human_judgment: false
  - id: D4
    description: "Whether CelesTrak's usage policy allows the D-04 recovery on a device"
    requirement: "ISS-04"
    verification: []
    human_judgment: true
    rationale: "Provider permission; no test can establish it and nothing has been obtained or requested"

duration: 7min
completed: 2026-12-20
status: complete
---

# Phase 17 Plan 04: CelesTrak Refusal and Recovery Summary

**The D-04 recovery (one attempt 24 hours after a 500 or 503, other statuses held until an app update) is built and exercised with a fake transport and clock; the app still stops on every refusal.**

## Performance

- **Duration:** about 7 min from the recorded start (taken after the required reading)
- **Started:** 2026-12-20T17:39:11Z
- **Tasks:** 2
- **Files modified:** 4

## Accomplishments

- `CelestrakRecoveryPolicy.investigationOnly` is the default and the only value the app's provider composition uses. `automatic` is `@visibleForTesting`; a temporary probe file in `lib/` confirmed the analyzer warns (`invalid_use_of_visible_for_testing_member`), and it was removed.
- The stop record stays version 1 with two optional fields (`retryFrom`, `app`). The app's policy writes neither.
- The app version comes from the existing contact string; no new dependency and no change to the provider composition.

## Task Commits

1. **Task 1: one permitted server error through restart and recovery** - `99d4f30` (feat)
2. **Task 2: permanent stops, saved data and contract wording** - `e96610f` (feat)

**Plan metadata:** none; `.planning` is not staged in this repository. Nothing pushed.

## Affected Documentation and Surfaces

- **Task 1:** specification `docs/orbit-provider-contracts.md`; code `celestrak_orbit_client.dart`.
- **Task 2:** the same specification (intended behaviour, device behaviour, policy conflict, evidence required, no Retry control) and code.
- **No website or visual surface changed.** The app's behaviour is unchanged, no screen calls the client yet, no component or API page describes this stop, and the client has no copy under `website/content/source/`. So no website check or screenshot applies, and none was run.

## Verification

Run on macOS with fake transports, an injected clock and made-up payloads. No request was made to CelesTrak or any other provider.

| Check | Result |
| --- | --- |
| `flutter analyze` on the client (Task 1) and on both test files (Task 2) | no issues |
| Task 1: `flutter test --no-pub` client test | 55 passed |
| Tracer gate: the Task 1 verify re-run before Task 2 | passed |
| Task 2: both test files | 106 passed (81 before this plan) |
| `flutter test --no-pub test/features/catalog` | 743 passed |

Mutation checks, each restored afterwards: not spending the attempt, dropping the 24-hour wait, never lifting on update, lifting an unversioned stop, keeping the old version on a spent attempt, and defaulting to `automatic` each made at least one test fail.

## Decisions Made

- Only a complete 200 lifts a timed stop. An oversized or broken body counts as no answer.
- An update does not shorten a 500 or 503 wait.
- "App update" means a different version name. A build-number-only change does not count; a downgrade does.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Task 2 also changed the client**
- **Found during:** Task 2
- **Issue:** its action asks for the until-update condition, but its file list names only tests and the document.
- **Fix:** added the recorded version and its comparison to `celestrak_orbit_client.dart`, which the plan's `files_modified` lists.
- **Committed in:** `e96610f`

**Total deviations:** 1. No scope added.

## Issues Encountered

A first version of one integration test looped over five statuses on the same boxes and failed on the second pass, because the first pass's retained set was still held. Split into one test per status.

## Known Stubs

None.

## User Setup Required

None.

## Open Gates

1. **Production disposition (for 17-09).** Retry stays off. Enabling needs CelesTrak's written clarification, or an owner-approved reading of its published policy, covering both the retry after 500 or 503 and the attempt after an app update. Then `orbitProviderClientsProvider` chooses the policy and the test-only marker comes off. Nothing was sent to anyone.
2. **UI copy conflict (for 17-09).** `17-UI-SPEC.md` line 110 gives the spoken detail `Orbit updates are paused until the app is updated`. With the app's current policy an update lifts nothing, so that sentence would be false. `Orbit updates paused` alone is accurate.
3. **Stops made before authorization are permanent.** A device refused under the current policy stays stopped even after a later build enables recovery, as the plan requires for unversioned stops. No screen reaches CelesTrak yet, so settling gate 1 before 17-09 ships to people avoids this for them.
4. **Reporting.** CelesTrak's policy asks for refusals to be reported to a person; nothing in the app does that.

## Next Phase Readiness

- 17-08 can carry `refreshFailure == providerStopped` with a saved solution. `retryAt` is null in the app.
- No requirement is marked complete.

---
*Phase: 17-iss-tracking-in-objects*
*Completed: 2026-12-20*

## Self-Check: PASSED

The four modified files exist; `99d4f30` and `e96610f` are ancestors of HEAD.
