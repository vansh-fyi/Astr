---
phase: quick-261225-cud
plan: 01
subsystem: iss-orbit-qualification
tags: [iss, sgp4, qualification, preregistration, validation-tooling]
requires:
  - phase: 17-iss-tracking-in-objects (17-07 first comparison, D-01, D-02)
provides:
  - Section 8 of docs/iss-orbit-qualification.md: the preregistered amended ISS-only criterion (2.0 degrees, later fresh element set, stated U of 2.0 km, counting cutoff 2026-12-28T03:41:00Z)
  - qualify_iss_orbit.py pair method, amended window rule, secondary NASA check, compose_verdict and their self-test
affects: [17-07 Task 3 (still unrun), 17-10 release audit]
tech-stack:
  added: []
  patterns: [predeclare the rule before the score, injected propagator for a Dart-free self-test, self-test pins script constants to the doc text]
key-files:
  created: []
  modified:
    - docs/iss-orbit-qualification.md
    - scripts/ephemeris/qualify_iss_orbit.py
key-decisions:
  - "Rule committed alone (2671250) before the method existed and before any score of it was read (D-01)"
  - "U = 2.0 km is a stated judgement, not a NASA statement; only truth sets fetched on or after 2026-12-28T03:41:00Z count"
  - "The NASA OEM is a secondary check that can only block; every report carries productionLimitEnabled false"
requirements-completed: [QUICK-261225-cud, ISS-04]
status: complete
duration: 7 min
completed: 2026-12-25
plan_head_before: ddbcd4b5e48ba209b97a45d13367ab68d79b6d99
plan_head_after: 1340ab35681597f66ed1e7eb81747cd8bef710aa
commits: 3
actuals:
  tokens: 11300
  tasks: 3
  commits: 3
---

# Phase quick-261225-cud Plan 01: Amended ISS-only criterion and later-fresh-set method Summary

The D-02 gate for the ISS is resolved on paper and in tooling: a use-based 2.0 degree bar, scored by propagating each older element set against a later fresh one, with the rule committed before any score and nothing enabled in the app.

## Commits

| Task | Commit | Files |
| --- | --- | --- |
| 1. Preregister section 8 (documentation only, committed alone) | 2671250 | docs/iss-orbit-qualification.md |
| 2. Pair method, amended window rule, secondary OEM check, self-test | cf2adb2 | scripts/ephemeris/qualify_iss_orbit.py |
| 3. First real comparison recorded as counts and pass or fail (section 8.12) | 1340ab3 | docs/iss-orbit-qualification.md |

The change set against ddbcd4b is exactly those two files; lib/ is untouched, nothing under .planning or CLAUDE.md is staged, nothing was pushed.

## What was built

- Section 8 (8.1 to 8.11) with the seen-first disclosure (results named, no value kept), the criterion, the method, refusals, counting and window rule, the secondary OEM role, verdict mapping, the unchanged items, the not-done list and change control. Status, captures (the two 2026-12-25 fetches), due dates, commands and gates were brought up to date. Sections 1 to 3 are byte-identical to ddbcd4b.
- Script: constants AMENDED_LIMIT_DEGREES 2.0, FRESH_SET_UNCERTAINTY_KM 2.0, 24 hour cap, 6 hour half window, 5 minute step, COUNTING_FROM. New pure functions check_pair, truth_instants, pair_samples, build_pairs, select_window_amended, amended_assessment, fresh_releases, secondary_check, compose_verdict, plus amended_propagator (Dart replay with a CSPICE evsgp4 control) and ToolFailure so a broken Dart run is a tool failure and never a refused pair. next_due now lists the next capture whenever no window is chosen and never before the cutoff.
- compare keeps its signature and exit semantics. The verdict comes from the amended rule; the section 3 NASA comparison is printed under legacyOemRule as a diagnostic that decides nothing.

## Verification (real results)

- Self-test: 126 checks with the pinned wheels (baseline 77) and 125 with system python3 (baseline 76), both exit 0; all original checks unmodified. Mutation of the limit, the cutoff or U makes the self-test fail (doc pin and scenarios), checked by hand.
- py_compile passes; qualifiedElementAge line is the empty const map; git diff ddbcd4b -- lib is empty.
- One real `compare --report` on the held cache, no network: exit 0, verdict pending, 0 counting pairs, 1 diagnostic pair (outside the 2.0 degree limit, counts nothing), 0 refused pairs, secondary NASA check not run, frame routes / SGP4 against CSPICE (amended replay and both legacy replays) / interpolation all pass, productionLimitEnabled false, nextDue 2026-12-28T03:41:02Z (element set) and 2026-12-26T03:41:03Z (release).
- `compare --require-qualified`: exit 1, as expected with no counting pass.
- The legacy section 3 diagnostic reads blocked and decides nothing.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing critical] Dart failure kept apart from a refused pair**
- **Found during:** Task 2
- **Issue:** replay_sgp4 raises Refused for a failed Dart run; inside build_pairs that would have been recorded as a refused pair and hidden a tool bug as data.
- **Fix:** amended_propagator re-raises it as ToolFailure (a ValueError, not a Refused), so compare exits 1 as the plan requires for a tool failure.
- **Files modified:** scripts/ephemeris/qualify_iss_orbit.py
- **Commit:** cf2adb2

**2. [Constraint precedence - wording] Live-reading figure not written in 8.4**
- **Found during:** Task 1
- **Issue:** the plan text for 8.4 quotes a live-reading agreement figure ("under 1 km"), but the project constraint (section 4, 17-07) and the plan's own disclosure choice forbid committing numbers derived from captures or live readings.
- **Fix:** 8.4 says the 16 hour old set agreed with a live display "to well inside" U; set ages (about 16 hours, about 5 days) are kept as stated by the plan.
- **Files modified:** docs/iss-orbit-qualification.md
- **Commit:** 2671250

**3. [Clarification, no number changed] Pair pass definition made explicit**
- **Found during:** Task 1
- **Issue:** 8.6 says a supporting pair "passes on every sample"; this could mean samples inside the window only. The stated assumption ("a window shorter than a pair's age rests on the far end") requires every sample of the pair.
- **Fix:** written in 8.6 before any implementation or score: a pair passes when every one of its samples, on both signs, is within the limit; implemented identically.
- **Commit:** 2671250

**Total deviations:** 3 (1 Rule 2, 2 wording clarifications). **Impact:** none on any constant; the doc and the code agree and the self-test pins them.

## Auth gates

None. No network request and no capture command were run.

## Known Stubs

None. No stubs were introduced.

## Threat Flags

None. No new network endpoint, auth path or file-access surface; the tool still only reads the git-ignored cache.

## Open items and next dates

- The first data that can count is the third element capture, earliest 2026-12-28T03:41:02Z (hand-run: `python3 scripts/ephemeris/qualify_iss_orbit.py capture`, then `inventory` and `compare --report`). Further element sets at least 3 days apart, never on the date of the previous one.
- A NASA re-fetch only when a newer file is published (the cache holds one release, created 2026-12-18T16:54:39Z; the next release fetch is allowed from 2026-12-26T03:41:03Z).
- Plan 17-07 Task 3 stays unrun: it needs a recorded `compare --require-qualified` pass and the owner's ISS-only authorisation, and the product wording of the 2.0 degree error (new gate row in section 6).
- 17-10 release audit remains halted at its other open gates (CelesTrak permission, captures).

## Self-Check: PASSED

- docs/iss-orbit-qualification.md and scripts/ephemeris/qualify_iss_orbit.py exist and carry the work.
- Commits 2671250, cf2adb2 and 1340ab3 are ancestors of HEAD; each message ends with the Co-Authored-By line.
- Plan-level checks re-run: change set is exactly the two files, lib/ clean, no long decimal added, nothing staged.
