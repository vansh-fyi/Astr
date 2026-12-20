---
phase: 16-per-family-observing-support
plan: "05"
subsystem: data
tags: [jpl-sbdb, celestrak, gp-csv, satcat, rate-limits, live-only, hive-ce]

requires:
  - phase: 16-per-family-observing-support
    provides: 16-09 source approvals; 16-02 typed observing contract; 16-03 SmallBodyOrbitInput; 16-04 SatelliteOrbitInput
provides:
  - IOrbitProviderTransport (native HTTPS to two hosts, web unsupported) and OrbitProviderAccess
  - SbdbOrbitClient and SbdbOrbitParser for one exact SPK ID or designation
  - CelestrakOrbitClient and CelestrakParser for one NORAD catalogue number, with SATCAT decay lookup
  - IProviderPolicyStore and HiveProviderPolicyStore for the persisted stop and request times
affects: [16-06, 16-07, 16-08, 17, 18]

actuals:
  tokens: 31600
  tasks: 2
  commits: 2
commits: 2
plan_head_before: db1772a14962cea28b5e52e8ae7f54b1b111eb51
plan_head_after: 4004551e39644c8e902c57651189d8a5f481c5b9

tech-stack:
  added: []
  patterns:
    - "A request's time is stored before it leaves, so an unanswered request still counts"
    - "A provider rule that stops requests is persisted state with a manual, stated-finding recovery"
    - "Parsers refuse what they would have to repair"

key-files:
  created:
    - lib/features/catalog/data/repositories/orbit_provider_transport.dart
    - lib/features/catalog/data/repositories/sbdb_orbit_client.dart
    - lib/features/catalog/data/repositories/celestrak_orbit_client.dart
    - test/features/catalog/data/repositories/orbit_provider_client_test.dart
    - docs/orbit-provider-contracts.md
  modified:
    - lib/features/catalog/data/services/small_body_observing.dart
    - lib/features/catalog/domain/services/i_catalogue_observing.dart
    - docs/catalogue-source-questions.md

key-decisions:
  - "Any CelesTrak status other than 200 stops all CelesTrak requests across restarts; only resumeAfterInvestigation lifts it, never within 15 minutes of a 500 or 503"
  - "GP elements are asked at most once in 2 hours and SATCAT once in 12 hours per object; SATCAT only when there is no element set"
  - "A CelesTrak request with no answer at all is not counted towards the interval, so a device that was offline can ask again; the transport cannot prove it never arrived"
  - "The client keeps no durable record; retention of solutions belongs to the owned cache (16-06)"

requirements-completed: []  # CAT-07 spans later plans in this phase

coverage:
  - id: D1
    description: "One exact SBDB object is fetched and matched; inconsistent answers, web and unapproved instances are refused"
    requirement: CAT-07
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/orbit_provider_client_test.dart#SBDB client"
        status: pass
    human_judgment: false
  - id: D2
    description: "One GP element set or its catalogue record is read exactly, with cadence, stop, cooldown and separate missing, decay and failure outcomes"
    requirement: CAT-07
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/orbit_provider_client_test.dart#CelesTrak client"
        status: pass
    human_judgment: false
  - id: D3
    description: "The clients work against the live providers within their limits"
    requirement: CAT-07
    verification: []
    human_judgment: true
    rationale: "No live request was made; plan 16-08 holds the opt-in live check"
  - id: D4
    description: "The draft JPL request no longer says the SSD FAQ asks publishers for permission"
    verification: []
    human_judgment: true
    rationale: "The wording is the owner's to review before sending"

completed: 2026-12-20
status: complete
---

# Phase 16 Plan 05: Native orbit source clients Summary

**Bounded native clients for JPL SBDB and CelesTrak GP/SATCAT that fetch one exact object, keep each provider's request limits and return typed outcomes; tested with fake transports only.**

## Performance

- **Run:** two sessions. Task 1 was committed on 2026-12-19 before the first run stopped. The resume session (Task 2) started 2026-12-20T05:29Z; Task 2 was committed at 05:33Z.
- **Tasks:** 2 of 2
- **Files:** 8 across both commits

## Task Commits

1. **Task 1: SBDB orbit by exact identity** - `7102964` (feat)
2. **Task 2: GP element sets and decay detail** - `4004551` (feat)

Planning files stay on disk and are not committed (plan output rule).

## Verification

Run on 2026-12-20:

| Check | Result |
| --- | --- |
| `flutter test --no-pub` on the plan's test file | 45/45 passed |
| `flutter test --no-pub test/features/catalog` | 664 passed |
| `flutter analyze` on the four provider files | no issues (the draft's two infos are fixed) |
| `scripts/catalogue_matrix_check.py --check` and `--check-mdx` | ok |
| `website/scripts/sync-source.mjs --check` | 121 source copies match |
| `website/scripts/check-docs.mjs` (static) | passed |

**Reference results:** none apply; this plan computes nothing. The two local-only test groups read the git-ignored SBDB and GP captures and passed. The three CelesTrak page hashes in the contract document match the cached pages, and the cadence, stop and 15-minute rules match the cached usage policy.

**Unrun:** full Flutter suite; website HTTP and build checks and visual review (no website file or rendered surface changed); any live SBDB, CelesTrak or SATCAT request; device behaviour. Provider policy pages were not fetched again on 2026-12-20; the reading is dated 2026-12-19.

**TDD:** neither task is a TDD task. In the resume session the new cases were run first and failed, then passed.

## Deviations from Plan

The Task 2 draft found on disk was reviewed before commit. Changes made to it:

**1. [Rule 1 - Bug] An epoch with seconds 60 to 99 was accepted**
- DateTime rolled it into the next minute. Every date and time part is now read back.

**2. [Rule 1 - Bug] Malformed CSV was repaired into a usable value**
- `"99999900"1` read as `999999001`, and a bare CR inside a field was dropped. Both are now `malformed`.

**3. [Rule 2 - Missing critical] A stop that could not be written was never retried**
- It stayed in memory only, so a restart forgot it. It is now written at the next call that can (`T-16-10`).

**4. Lint, comments and documentation**
- Two analyzer infos fixed. A code comment no longer says an uncounted request "never reached the server".
- The contract document now lists all CelesTrak outcomes, the gzip request, the uncounted-request limit, the unwritten-stop limit, the case where a decayed object reads `noCurrentElements`, and that there is no operational evidence yet.
- The draft's note about the older FAQ reading sat inside the text of the JPL email; it is now a note outside the request.

The first four were verified by the tests and analyzer above and are part of `4004551`.

## Issues and open points

- **No route in the app calls `resumeAfterInvestigation`.** One refused request on a device stops satellite fetching there for good. Owner decision before satellites reach a screen.
- **Empty-answer texts are unverified.** `No GP data found` and `No SATCAT records found` come from no documentation read; a different text reads as `malformed`, never as absence. Check in 16-08.
- **Shared IP viability is unmeasured.** Limits are per device; CelesTrak counts per address.
- **Old FAQ reading remains** in the source matrix, the catalogue specification and `website/content/catalogue-paths.mdx` (generated from the matrix). The signed-off gate was not moved.

## Known Stubs

None. Nothing in the app calls the clients yet, as planned.

## For plan 16-06

- Open one `Box<String>` for `HiveProviderPolicyStore` and hold one `CelestrakOrbitClient` per store.
- Retain solutions in the owned cache; re-read stored bytes with `SbdbOrbitParser` and `CelestrakParser.gp`.
- Build `OrbitProviderAccess` from the source approval and the app's own version.

## Self-Check: PASSED

- Created files exist: the three client files, the test file and the contract document.
- Commits `7102964` and `4004551` are ancestors of HEAD.
