---
phase: 12-catalogue-source-feasibility-and-repository-contracts
plan: "09"
subsystem: testing
tags: [catalogue, owner-gates, cloudflare-r2, runbook, validator, python]

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: "12-01 source matrix and rendered docs; 12-06 capacity validator, budget model and on-device probe; 12-03 prototype core probe and its --help epilog"
provides:
  - "docs/data/catalogue-bucket-gate.json: owner-filled record of O1-O5, every field null and state open"
  - "scripts/catalogue_capacity_check.py --bucket-gate FILE: computes open, partial or recorded from the fields and rejects a hand-typed state"
  - "docs/catalogue-owner-gates.md: owner runbook for D-05 device runs, O1-O5 with derived operation counts, O7 requests and the owner-run prototype core inputs"
affects: [12-11 owner runs, 12-13 spec pages, 12-14 mirror, 12-15 handoff]

actuals:
  tokens: 6000
  tasks: 2
  commits: 2
plan_head_before: 1963b6fe4c6da28c6dd58cbb0514173836036087
plan_head_after: 0a8a5d244d9aab94451c00f2b2780bde006865a9

tech-stack:
  added: []
  patterns: ["state is computed from the fields and a typed state that disagrees is rejected", "owner-filled records start all-null so deferral reads as open", "runbook commands copied verbatim from the script help epilog (single source of truth)"]

key-files:
  created:
    - docs/data/catalogue-bucket-gate.json
    - docs/catalogue-owner-gates.md
  modified:
    - scripts/catalogue_capacity_check.py

key-decisions:
  - "Bucket-gate state is computed (open when every field is null, recorded when every field is filled, partial otherwise); a hand-typed state that disagrees makes the record invalid"
  - "Once any step is filled the record must carry recorded_by and a YYYY-MM-DD recorded_on, so evidence is attributable"
  - "o5_budget_alert.informational_only_confirmed must be true when filled, matching the wording rule that alerts are never a cap"
  - "Android minSdk reported as 24, read from the installed Flutter 3.35.1 SDK; the project guidance value of 21 is superseded by it"

requirements-completed: ["CAT-01"]

coverage:
  - id: D1
    description: "Empty bucket-gate record is classified open; a hand-typed recorded or open state that disagrees with the fields is rejected; range requests above 50 and string flags are rejected"
    requirement: "CAT-01"
    verification:
      - kind: unit
        ref: "python3 scripts/catalogue_capacity_check.py --check"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_capacity_check.py --bucket-gate docs/data/catalogue-bucket-gate.json"
        status: pass
    human_judgment: false
  - id: D2
    description: "Owner runbook with the device protocol, O1-O5 steps with derived operation counts and result fields, O7 request steps and owner-run prototype core input commands copied verbatim from the probe help"
    requirement: "CAT-01"
    verification:
      - kind: other
        ref: "grep checks for the section names, terms and verbatim command lines; python3 scripts/catalogue_matrix_check.py --check"
        status: pass
    human_judgment: true
    rationale: "Whether the steps are clear and the on-screen Cloudflare labels are current can only be judged by the owner running them (owner steps O1-O5, plan 12-11); no agent touched Cloudflare, a phone or a provider"

duration: 2min
completed: 2026-12-07
status: complete
---

# Phase 12 Plan 09: Owner Gates Runbook and Bucket-Gate Validator Summary

**All-null bucket-gate record whose state the validator computes (so deferral reads as open), plus one owner runbook giving every Cloudflare step a derived operation count and every owner-only gate a place to be recorded.**

## Performance

- **Duration:** 2 min of recorded execution after the reading phase
- **Started:** 2026-12-07T03:39:58Z
- **Completed:** 2026-12-07T03:41:54Z
- **Tasks:** 2 (1 tracer, 1 auto)
- **Files:** 2 created, 1 modified

## Accomplishments

- `docs/data/catalogue-bucket-gate.json`: schema 1, `recorded_by` and `recorded_on` null, blocks `o1_public_access` to `o5_budget_alert` with every leaf null, `state` open. `python3 scripts/catalogue_capacity_check.py --bucket-gate` prints `{"state": "open", "problems": []}` and exits 0.
- Validator `--bucket-gate FILE`: checks types (strict booleans, non-negative integers, `range_requests` at most 50, `informational_only_confirmed` must be true), computes the state and returns invalid (exit 1) when the file's `state` differs. A scratch copy with `"state": "recorded"` over unfilled fields printed `state is 'recorded' but the fields compute 'open'; state is never typed by hand` and exited 1.
- `--check` gained eight bucket-gate cases (open, recorded, partial; hand-typed open over complete data, hand-typed recorded over empty data, 51 range requests, string `"false"` flag, alert not confirmed informational). The line `ok   capacity validator (fixtures)` is unchanged.
- `docs/catalogue-owner-gates.md`: sections Rules, D-05 device runs, Cloudflare steps O1-O5, Requests O7, Prototype core inputs (owner-run), Recording results. O3 is derived at most 60 Class B (50 range reads plus 10 downloads, 0.0006 percent of 10 million) and 2 Class A; O4 at most 2 Class A; O1, O2, O5 zero. Worker routes are forbidden with the 37.5 million D1 row reason. Shared-allowance arithmetic (6,501,141,512 bytes, headroom 3,498,858,488) and the assumed read exposure are included and labelled.

## Task Commits

1. **Task 1: Tracer, bucket-gate record and validator mode** - `2273de9` (feat)
2. **Task 2: Owner runbook** - `0a8a5d2` (feat)

**Plan metadata:** none; `commit_docs` is false, so nothing under `.planning/` was committed. New files under `docs/` were staged with `git add -f` by explicit path; `.gitignore` was not touched.

## Files Created/Modified

- `docs/data/catalogue-bucket-gate.json` - owner-filled O1-O5 record, all null, state open
- `scripts/catalogue_capacity_check.py` - `--bucket-gate`, state computation and bucket-gate fixtures
- `docs/catalogue-owner-gates.md` - owner runbook

## Values read for the runbook

- iOS deployment target: `IPHONEOS_DEPLOYMENT_TARGET = 16.0` (pbxproj lines 480, 610, 661); `ios/Podfile` `platform :ios, '16.0'`.
- Android: `minSdk = flutter.minSdkVersion` in `android/app/build.gradle.kts` line 24; the installed Flutter 3.35.1 SDK (`FlutterExtension.kt`) resolves it to 24. CLAUDE.md says 21; the runbook states 24 as read and tells the owner to re-read it if Flutter changes.
- Probe invocation: `flutter drive` with `--profile` (from the 12-06 summary; confirmed from `--help`, not by a device run).

## Checks actually run

- `python3 scripts/catalogue_capacity_check.py --bucket-gate docs/data/catalogue-bucket-gate.json` : state open, exit 0.
- `python3 scripts/catalogue_capacity_check.py --check` : pass, including the new cases.
- `--budget` and `--measurements ... --allow-missing` still behave as before (pass; not-measured).
- `python3 scripts/catalogue_matrix_check.py --check` : "ok   catalogue source matrix and rendered docs agree".
- Runbook grep checks: six step labels present (14 matching lines); required terms present; "ok   runbook names the prototype core inputs"; each curl, mkdir, shasum and date line of `python3 scripts/catalogue_core_probe.py --help` appears verbatim; no "guarantee" or "zero cost" wording; ASCII only.
- `git diff --check` on the three files: clean. Network-import grep on the script: 0.
- No Cloudflare, Worker, D1, R2, device or data-provider call was made. Every leaf of o1 to o5 is null.

## Decisions Made

See key-decisions. Beyond the plan text: `recorded_by` and `recorded_on` are required once any step is filled, and `informational_only_confirmed` must be true. Both follow from the plan's own wording rules (attributable owner evidence; alerts are never a cap).

## Deviations from Plan

None - plan executed exactly as written. The two extra validator rules above are additive checks on filled values; the empty record and the plan's four named cases behave as specified.

## Known Stubs

None. The bucket-gate fields are null by design (owner-run steps O1-O5, plan 12-11).

## Threat Flags

None. T-12-27 mitigated (derived counts, 50 and 10 caps, Worker routes forbidden by name, validator caps range requests at 50); T-12-28 mitigated (no secret, token or account id in the runbook or record); T-12-SC accepted (nothing installed).

## Issues Encountered

None.

## User Setup Required

None for this plan. The owner steps themselves (O1-O5, O7, device runs, optional bright-star input) are documented in `docs/catalogue-owner-gates.md` and run in plan 12-11; they stay open until recorded.

## Next Phase Readiness

Plan 12-11 can run the owner steps from the runbook, plan 12-13 links the runbook from the spec, and plan 12-15 should flag the optional `.gitignore` allowlist entries for the two new files. Both gates (D-05 device runs and D-06 bucket) remain explicitly open.

## Self-Check: PASSED

Files found: docs/data/catalogue-bucket-gate.json, docs/catalogue-owner-gates.md, scripts/catalogue_capacity_check.py. Commits 2273de9 and 0a8a5d2 are ancestors of HEAD; commit count measured 2 from plan_head_before.
