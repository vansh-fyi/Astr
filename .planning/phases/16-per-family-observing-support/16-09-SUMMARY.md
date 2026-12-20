---
phase: 16-per-family-observing-support
plan: "09"
subsystem: data
tags: [reference-ledger, licensing, celestrak, jpl, sgp4, offline-validator]

requires:
  - phase: 11-astronomy-replacement
    provides: pinned topocentric reference and its qualification manifest, used as the eligible control
provides:
  - use-specific eligibility ledger for every Phase 16 reference and identity input, with an offline checker
  - delegated owner approvals A to E recorded at exact input, version and use
  - git-ignored download cache with a hash, address and retrieval-time manifest
  - first CelesTrak element snapshot for later orbit comparison
affects: [16-01, 16-02, 16-03, 16-04, 16-08]

actuals:
  tokens: 16925
  tasks: 2
  commits: 3
plan_head_before: 29cbacef6d327bde2fd2d545a847a7fc99b58fe5
plan_head_after: 76bf48077897b905dee2ebdb34a28551a3fe864c

tech-stack:
  added: []
  patterns:
    - "One disposition per input per use; eligible only with evidence naming that input, version and use"
    - "Raw and restricted downloads live in data/reference-cache/; only hashes and addresses are tracked"

key-files:
  created:
    - docs/observing-reference-inputs.md
    - scripts/ephemeris/check_observing_reference_inputs.py
  modified:
    - .gitignore

key-decisions:
  - "Owner, 2026-12-19, by delegation: JPL SBDB (reference and runtime) and Horizons (reference), identified as Astr/<app version> (https://github.com/vansh-fyi/Astr)"
  - "Owner, by delegation: port SGP4/SDP4 from the AIAA 2006-6753 download only, and commit its published vectors, both with citation; redistribution is not addressed by the publisher"
  - "Owner, by delegation: ILRS local comparison only, IGS as cleared, element sets saved forward from CelesTrak, no Space-Track account"
  - "Owner, by delegation: ship names and IDs from the two JPL moon pages as the 2026-12-19 snapshot, credited to NASA/JPL SSD"

patterns-established:
  - "Check data/reference-cache/manifest.json before any request; stop on any non-200"

requirements-completed: []

coverage:
  - id: D1
    description: "Ledger and offline checker: eligible and blocked controls pass the same audit and every launch input role is listed"
    requirement: CAT-07
    verification:
      - kind: other
        ref: "python3 scripts/ephemeris/check_observing_reference_inputs.py --self-test"
        status: pass
      - kind: other
        ref: "python3 scripts/ephemeris/check_observing_reference_inputs.py --check-ledger"
        status: pass
    human_judgment: false
  - id: D2
    description: "Approvals A to E recorded at their stated scope, with the owner's reply quoted"
    requirement: CAT-07
    verification: []
    human_judgment: true
    rationale: "The checker validates structure and reuse, not whether the recorded scope matches what the owner meant; the approvals were given by delegation."
  - id: D3
    description: "Downloads cached outside git, and the first element snapshot captured"
    verification:
      - kind: other
        ref: "git check-ignore -v data/reference-cache/x; shasum -a 256 on the cached AIAA, SOFA, JPL and CelesTrak files"
        status: pass
    human_judgment: false

duration: about 20 min across two executors, including the owner decision
completed: 2026-12-19
status: complete
---

# Phase 16 Plan 09: Reference and identity input ledger Summary

**A checked ledger now says which use each outside reference or identity source is cleared for; the owner's delegated approvals are recorded, downloads are cached outside git, and the first CelesTrak element snapshot is pinned.**

## Performance

- **Duration:** about 20 minutes wall clock, two executors with an owner decision between them
- **Started:** 2026-12-19T15:26Z
- **Completed:** 2026-12-19T15:46Z
- **Tasks:** 2 of 2
- **Files changed in git:** 3

## Accomplishments

- 24 inputs, each with four use-specific dispositions: 38 eligible, 5 pending, 11 declined, 42 not sought.
- Approvals A to E recorded as `owner-approval` evidence with exact covers. No scope beyond them: Horizons stays declined at runtime, SBDB publication stays declined, the AGPL repository stays ruled out.
- 107 files in `data/reference-cache/` with a manifest. Earlier audit downloads were moved there, not fetched again.
- CelesTrak `gps-ops` (32 sets) and `geodetic` (10 sets) saved and hashed.

## Task Commits

1. **Task 1: classify the control and inventory missing inputs** - `580f4a6` (feat, earlier executor)
2. **Task 2: record approval before acquisition** - `fcdb89e` (chore, ignore the cache), `76bf480` (feat, approvals and first snapshot)

No plan metadata commit: `.planning/` is never committed in this run.

## Network requests in Task 2

Three unauthenticated GETs to CelesTrak, all HTTP 200, `User-Agent: Astr/1.0.0`: the current-data index (to confirm the group names), then the `gps-ops` and `geodetic` CSV queries. No Horizons or SBDB request (no case is selected yet). No production call, no correspondence, no personal detail.

## Verification run

- `--write-table`, `--self-test` and `--check-ledger` passed; the last two were rerun after the final text edit.
- `git diff --check` on the ledger passed.
- **Not run:** Flutter analysis, Flutter tests, website checks and visual review. No Dart, app or website file was changed by this plan.

## Decisions Made

See `key-decisions`. The residual gap on B and C: the publisher states no licence and does not mention redistribution, modification or the test files. The owner accepted it; it is not a licence grant.

Two choices made while recording:

- Approval D is applied to `matched-gp-windows` as local reference only, and approval A to Horizons as local reference only.
- Horizons rows moved from version `unselected` to `Horizons API 1.3` (the cached documentation page) so the approval names a version. No case is pinned, so `may_consume` stays false.

## Deviations from Plan

- **[Rule 3] Cache location and ignore line.** `data/reference-cache/` was added to `.gitignore`, a file outside the plan's two, as the coordinator directed.
- **First element capture.** Started under approval D, beyond recording the decision, because a date that is not captured is not recovered by the query used.
- **`requirements-completed` left empty** although the template says to copy `CAT-07`: nine Phase 16 plans declare it and it is not met.
- **Commits on `main`.** The project's branching strategy is `none` and the coordinator directed it; Task 1 did the same.

## Issues Encountered

- **The matched window does not exist yet.** One snapshot measures nothing. Needed later: IGS final orbit files (12 to 19 days of latency, so from about 2026-12-31), ILRS orbit files, and further element snapshots. Nothing is scheduled.
- **Low orbits have no confirmed orbit source.** The cached ILRS pages name routine analysis for LAGEOS-1, LAGEOS-2 and LARES-2 only, near 5,800 km. The satellite element-age limit for low orbits may stay open after D. Plan 16-04 has to settle this.
- The `LARES-2` element set was already five days old at capture (epoch 2026-12-14).

## Follow-ups

- NOTICE: SGP4 citation and JPL SSD credit (not edited; it holds other uncommitted work). Logged in `deferred-items.md`.
- Older JPL permission wording in the source matrix and catalogue specification: already in `deferred-items.md`.

## User Setup Required

None.

## Next Phase Readiness

Wave 2 can start. 16-02 may ship the dated satellite snapshot; 16-03 may select the small-body cases and fetch each once into the cache; 16-04 may port SGP4 and commit the vectors with citation. 16-08's live smoke calls still need their own opt-in.

## Self-Check: PASSED

The ledger, checker, cache manifest and this file exist; `580f4a6`, `fcdb89e` and `76bf480` are on `HEAD`; all 107 manifest hashes match the files on disk.
