---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "41"
subsystem: verification
tags: [acceptance, evidence, simulator, ledgers, ux-01, ux-02, ux-03, gap-closure]
requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: plans 19-36 to 19-40 (the code that closes gaps 1 and 2 of 19-VERIFICATION.md)
provides:
  - One recorded run of the whole suite, the analyzer, the mirrors and the six website commands on the final tree
  - A look at every changed screen on the iPhone 17 Pro simulator over fake sources, plain and under Red Mode
  - docs/session-handoff.md, docs/next-steps.md, .planning/WINDOWS.md and 19-REVIEW-DISPOSITION.md that say what the code now does
affects: [phase-19-verification, phase-20]
actuals:
  tokens: 13000
  tasks: 3
  commits: 4
plan_head_before: eab8c286a8ebf144a7ad4005ac899361110ad3ce
plan_head_after: 4fa1f13772562b1d42671476e473c6915c041917
commits: 4
tech-stack:
  added: []
  patterns:
    - "A temporary entry point outside lib that draws the real screens over provider-level fakes, switched by a host file, deleted afterwards"
key-files:
  created:
    - .planning/ui-reviews/phase-19/astr-19-41-evidence.md
  modified:
    - docs/session-handoff.md
    - docs/next-steps.md
    - .planning/WINDOWS.md
    - .planning/phases/19-forecast-and-migrated-screen-acceptance/19-REVIEW-DISPOSITION.md
key-decisions:
  - "No GAP2 row in 19-OWNER-DECISIONS.md says accept (all five are the recommended fixes), so 19-VERIFICATION.md was left alone and carries no override"
  - "New findings 3.25 to 3.28 are recorded in the handoff and next steps and not appended to the broken-windows ledger, which the plan names only for marking entries 36 and 37 fixed"
requirements-completed: [UX-01, UX-02, UX-03]
coverage:
  - id: D1
    description: "The whole suite, the analyzer on lib, the mirrors, the source sync and the six website commands ran once on the final tree with real output recorded"
    requirement: UX-01
    verification:
      - kind: other
        ref: "flutter test --no-pub (4656 passed, 126 skipped, 0 failed); flutter analyze lib (0 errors, 22 warnings); cmp of 22 mirrors; sync-source --check; tsc, lint, build, build:turbo, check, check --http prod all exit 0"
        status: pass
    human_judgment: false
  - id: D2
    description: "Forecast plus 10 is rated and opens Home on that night; plus 11 is static with one pill; Atmospherics at plus 6 has the note without Retry and at plus 4 with it"
    requirement: UX-01
    verification: []
    human_judgment: true
    rationale: "Seen on the simulator over fake weather only; the owner's phone with real weather is the check the plan names"
  - id: D3
    description: "Add location, Terms, Locations, the location sheet, Objects and Home at 150 percent were seen in the state their finding was about"
    requirement: UX-02
    verification: []
    human_judgment: true
    rationale: "Simulator, 402 wide, fake sources; 320 wide is rendered pictures of plan 19-40; no device"
  - id: D4
    description: "The handoff, the next steps, WINDOWS entries 36 and 37 and review rows WR-02 and IN-05 agree with the code"
    requirement: UX-03
    verification:
      - kind: other
        ref: "Task 3 verify command (entries 36 and 37 fixed, WR-02 and IN-05 fixed, no override overlap) exit 0"
        status: pass
    human_judgment: false
duration: 33min
completed: 2026-12-29
status: complete
---

# Phase 19 Plan 41: Final-tree verification, running-app look and ledger reconciliation Summary

**The gap plans 19-36 to 19-40 hold together on the final tree (4656 tests passed, 0 failed, 22 analyzer warnings unchanged, six website commands green), every changed screen was seen on the simulator in the state its finding was about, and the handoff, next steps, defect register and review ledger now agree with the code.**

## Performance

- **Duration:** about 33 min
- **Started:** about 2026-12-29T08:11Z (not recorded at start; derived from the first test run at 08:17:31Z)
- **Completed:** 2026-12-29T08:50Z
- **Tasks:** 3
- **Files modified:** 5 (one created: the evidence file; no code, page or symbol)

## Accomplishments

- Task 1: `flutter test --no-pub` 4656 passed, 126 skipped, 0 failed in one run (baseline 4555 / 121 / 0; the skip count is 121 less the un-skipped plus 10 test plus six opt-in captures that plan 19-40 added, accounted to the test). `flutter analyze lib` 573 findings, 0 errors, 22 warnings (unchanged), 551 infos (baseline 550); two new infos on one line of plan 19-39 (`user_locations_provider.dart` line 36). 22 mirrors identical, 145 source copies match, tsc, lint, both builds, check and the local HTTP check exit 0.
- Task 2: a temporary entry point (deleted, never committed) drew the real Forecast, Home, Atmospherics sheet, Add location, Terms, Locations, location sheet and Objects over fake sources on the iPhone 17 Pro simulator (UDID AFE4A784), plain and under Red Mode, 34 pictures. Plus 10 is rated and opens Home; plus 11 is static with one pill; the plus 6 air-quality note has no Retry and the plus 4 note has one; Add location says "No results found" or "Couldn't search right now"; Terms shows "Couldn’t save your answer. Try again."; a failed read says "Locations unavailable" and "Saved locations unavailable"; Objects "No connection" is whole at 200 percent; Home at 150 percent has whole labels, the cells two by two and the cards stacked.
- Task 3: handoff and next steps rewritten (findings 3.1 to 3.8 closed by named plans and owner rows, 516-row window, 31 open defect entries, 165 the least card height, a dated gap-closure section); WINDOWS entries 36 and 37 marked fixed with the ledger's own command (open 31, fixed 6); review rows WR-02 and IN-05 fixed, the other eleven stay open; findings 3.9 to 3.24 untouched.

## Task Commits

1. **Task 1 (tracer): final-tree run** - `f46fa0d0` (docs; evidence file)
2. **Task 2: running-app look** - `1c20e3c4` (docs; evidence file)
3. **Task 3a: handoff and next steps** - `992ecba7` (docs)
4. **Task 3b: WINDOWS and review disposition** - `4fa1f137` (docs, planning files only)

**Plan metadata:** the commit that adds this summary, STATE.md and ROADMAP.md.

## Tracer feedback gate

Task 1 is a tracer with automated-only verify, `HUMAN_VERIFY_MODE` end-of-phase and auto mode off. Its checks ran in the plan's order on the final tree and every one passed (no failure, no HALT), so the look and the ledgers went ahead.

## Honest accounting (T-19-51, T-19-52, T-19-53)

- **The two flaky suspects.** The orchestrator saw `sky_path_test` fail in its wave-2 full run (passing alone twice) and plan 19-40's executor saw `input_recovery_provider_test` fail in a parallel run. In this plan's final-tree full run all three suspect files (`input_recovery_provider_test`, `iss_objects_route_test`, `sky_path_test`) passed. Neither failure reproduced; nothing was rerun alone because nothing failed; the cause is not found and they stay in the list (finding 3.17). This is not "unrelated" and not "fixed".
- **No override.** None of the five GAP2 rows (3.3, 3.4, 3.6, 3.8A, 3.8B) says accept: each is the owner's recommended fix. So `19-VERIFICATION.md` is unchanged and `overrides_applied` stays 0. The overlap check of Task 3 passes (no entry exists). Nothing was recorded in the owner's name.
- **No network.** The simulator entry point overrode every weather, zone, geocoding, catalogue and settings source at the provider level and never built the real ones; the log shows no error except the scripted failure. The log does not record requests, so "no network" rests on the overrides, not on a wire measurement. The HTTP check served the local build; no Worker and no `/health` was called.
- **320 wide** is not drawable on the simulator; it stays plan 19-40's rendered pictures. The plan's human check (Forecast, last rated night, Atmospherics at plus 6 on a phone with real weather) was not made by a person.

## Orchestrator notes, recorded and not fixed

| Note | Where recorded |
| --- | --- |
| `sky_path_test` and `input_recovery_provider_test` failures: not reproduced on the final tree | evidence 1.1, handoff, finding 3.17 stays |
| Plan 19-39: "Loading objects" overflows by 114 px at 320 wide, 200 percent, height 700 | finding 3.27 (handoff, next steps, evidence 2.4) |
| Plan 19-40: compact Explore label clipped and "Cloud Cover" wraps at 320 wide, 200 percent | finding 3.26 (handoff, next steps, evidence 2.4); confirmed in 19-40's rendered picture, not seen at 402 wide |
| Plan 19-38: hours between about today plus 4 and the request's end keep Retry | finding 3.28 (handoff, next steps); the plus 4 picture shows the Retry |
| Plan 19-36: docs/session-handoff.md F1 row, docs/next-steps.md and WINDOWS left for this plan | done in Task 3 |

## Decisions Made

- No override entry, because no owner row says accept.
- New findings are recorded in the handoff, the next steps and the evidence, not appended to `.planning/WINDOWS.md`; the plan names that ledger only for marking 36 and 37 fixed. If the owner wants 3.26 to 3.28 to block `/gsd-ship`, they can be appended with `windows append`.

## Deviations from Plan

### Auto-fixed Issues

None to code (this plan changes none). Handling notes:

**1. [Precondition note] A `next dev` process is running.** `pgrep -fl "next dev"` printed pid 70642, whose working directory is `/Users/hp/Desktop/Work/Repositories/tapforce`, a different project; no process used Astr's `website/.next`. It was not touched; the two builds and the HTTP check ran in Astr's `website/`.

**2. [Verify command] Task 2's verify expects only the evidence file to differ.** `.planning/state.json` (orchestrator tracking, modified before this plan started) also shows in `git status --short`; the evidence file is the only file this plan changed for Task 2, and the entry point was deleted.

**3. [Harness] My first Home draw on the simulator showed "Weather unavailable" because my fake did not stand in for the cache the weather notifier reads.** It was fixed in the temporary entry point before any capture was kept; not an app defect.

**Total deviations:** 3 handling notes. **Impact:** none on the plan's content.

## Issues Encountered

None beyond the above.

## Known Stubs

None added. No file with data flow to a screen was created.

## Threat Flags

None. No file created or changed in the app; the entry point was temporary and deleted.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness

Both gaps of `19-VERIFICATION.md` are closed in the code with evidence recorded; the next step is the phase verification. Open for the owner and Phase 20: findings 3.9 to 3.24 as before, and the new 3.25 to 3.28; device runs, a real narrow phone, the phone's own text setting and real weather are not covered by anything here.

---
*Phase: 19-forecast-and-migrated-screen-acceptance*
*Completed: 2026-12-29*

## Self-Check: PASSED

- The evidence file exists; `tmp_19_41/` does not; `git status --short` shows only `.planning/state.json`.
- Commits `f46fa0d0`, `1c20e3c4`, `992ecba7`, `4fa1f137` are ancestors of HEAD; 4 measured from the ledger base `eab8c286`.
- Task 3's verify command exits 0; Task 1's commands all exited 0 in this run.
