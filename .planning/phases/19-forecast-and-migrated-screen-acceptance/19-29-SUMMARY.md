---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "29"
subsystem: documentation-and-verification
tags: [docs, verification, owner-gates, acceptance, evidence]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: every earlier plan of the phase (19-01 to 19-28, 19-30 to 19-35)
provides:
  - "Documents (next-steps, sky synthesis, runtime contracts, session handoff, celestial events, ephemeris README) agree with the code at the end of Phase 19"
  - "Evidence file with the real output of the full verification and the owner-gate ledger"
  - "Owner answers OQ-10, OQ-11 and D-18 recorded (report-only)"
affects: [Phase 19 verifier, Phase 20]

commits: 4
plan_head_before: 527fd178a6168c371a2bc8c7a13e893ad9b5e2ea
plan_head_after: a6df5e93fd32f951343be3e1424330b23bacc9cb

actuals:
  tokens: 30000
  tasks: 3
  commits: 4

key-files:
  created:
    - .planning/ui-reviews/phase-19/astr-19-29-evidence.md
  modified:
    - docs/next-steps.md
    - docs/astr_sky_synthesis.md
    - docs/runtime-contracts.md
    - docs/session-handoff.md
    - docs/celestial-events.md
    - scripts/ephemeris/README.md
    - .planning/phases/19-forecast-and-migrated-screen-acceptance/19-OWNER-DECISIONS.md

key-decisions:
  - "OQ-10, OQ-11, D-18: owner answered report-only; Tier B legacy code, the Sky Map font-weight line and the D-18 event types stay as they are and are documented as open."
  - "The plus 10 night (F1) is reported as an open gap, not reworded away and not fixed."
requirements-completed: []
completed: 2026-12-29
---

# Phase 19 Plan 29: Documents reconciled, full verification run, owner gates recorded

The documents describe the finished phase and its open gates, the whole verification ran with real output (suite green, no analyzer finding on a Phase 19 line of `lib`), and every owner gate has its recorded answer or is listed open. No code changed, no device was used, and UX-01, UX-02 and UX-03 are not marked complete.

## Task 1 (owner decision, answered)

The owner chose `report-only` for OQ-10, OQ-11 and D-18: Tier B legacy code stays, the Sky Map font-weight line stays, the D-18 event types stay out. Rows OQ-10, OQ-11 and D-18 were appended to `19-OWNER-DECISIONS.md` (commit 497837bd). The conditional Sky Map fix of Task 2 was therefore not made and no Sky Map file changed. The owner also said F1 stays open and is reported as a gap.

## What was done

- **Documents.** `docs/next-steps.md` has a status paragraph for the end of Phase 19, notes on C3 to C7, an open-findings paragraph and the Phase 20 order. `docs/celestial-events.md` has a final status table of every event type (built, qualified against what, coverage, owner conventions) and the open D-18 types. `docs/session-handoff.md` has the Phase 19 acceptance record (what changed, real verification, open gates, Phase 20 inputs). `docs/runtime-contracts.md` and `docs/astr_sky_synthesis.md` had stale sentences fixed: the DARKNESS "until Phase 19" sentences (Phase 19 did not change it; the Atmospherics sheet still reads `DarknessCalculator` and `PrimeViewCalculator`), the Events "later plans" sentence, the plus 10 sentence (now states F1) and the Release checks sentence.
- **Evidence.** `.planning/ui-reviews/phase-19/astr-19-29-evidence.md` holds each command with its real output and date, a list of 24 owner-visible findings carried forward, and the gate ledger.

## Real verification results (2026-12-29)

| Check | Result |
| --- | --- |
| `flutter test --no-pub` (whole suite) | 4555 passed, 121 skipped, 0 failed |
| `flutter analyze lib` | 572 findings (550 info, 22 warning, 0 error); 2026-12-21 record was 516 and 21 warnings; by `git blame` none of the 572 is on a line a Phase 19 commit wrote |
| `flutter analyze` (whole repository) | 6293 findings, 4458 errors, all under `website/` (app mirror, 4454) or `archive/` (4); 0 errors in `lib`, `test`, `scripts`; no baseline exists to compare |
| `flutter analyze` of `test` | 24 info-level style lints on lines Phase 19 plans wrote (4 files, named in the evidence file); no warning or error from Phase 19 |
| Token guard | exactly one hit: `sky_map_screen.dart` line 1624 (OQ-11, open) |
| Zero-caller greps | no match for any deleted symbol; the 15 deleted files are absent |
| Mirrors | 22 of 22 `astr_*.dart` identical to `lib/core/design` |
| Event validators (3) | all exit 0, every difference inside its limit |
| Website `tsc`, `check`, `sync-source --check` | exit 0 |
| Website `lint`, `build`, `build:turbo` | no error in the output; exit status not captured |
| `flutter analyze lib/features/sky_map`, `flutter test test/features/sky_map` | analyze exits 1 on 5 infos; 30 tests passed |

**Not run:** `npm run check -- --http prod` (production request); the three-port visibility and sky checks (no scorer or model changed); any device, simulator or screen-reader run; the Python reference generators (wheels and network sources); the exit status of `lint` and the two builds.

The three flaky files earlier executors recorded (`input_recovery_provider_test`, `iss_objects_route_test`, `sky_path_test`) all passed in the full run, so no failing file was re-run alone; they remain listed as flaky.

## Owner gates (full ledger in the evidence file)

Answered: EPH-MECHANISM, the Python wheel install, OPEN-1 to OPEN-10, OQ-1 to OQ-6, OQ-8, OQ-9 (OQ-7, the meteor rights question, is answered through D-03-SOURCE), OQ-4A to OQ-4C, D-03-SOURCE (not cleared), and now OQ-10, OQ-11 and D-18 (report-only). Open: the meteor source, D-18 types, Tier B, the Sky Map line, F1, the Sun minimum altitude, and every finding in the list below.

**Open findings carried forward, none dropped:** F1 the +10 night (static, last selectable +9, contradicts the D-19 wording for +10); F2 Retry beside the air-quality pill at +6; F3 and F4 Home at 320 (moonrise and moonset break mid-word, visibility label truncates, text at 150 percent or more overflows the card pair); Objects at 320 and 200 percent (`_inView`); Add location silent on a failed or empty search; a failed saved-places read shown as empty; Terms accept failure invisible; Red Mode dimmer controls; day-offset words repeating the date column; map button on Moon phase, equinox and solstice rows; ISS pass list and disclosure row built but unused; Sun minimum altitude for solar eclipses unconfirmed; rotation coverage ends 2027-05-20 (IERS Bulletin C 73 due about January 2027); meteor showers not shipped; weather payload about four times larger and unmeasured on a device; the flaky test list; `docs/stellarium-map-research.md` still dated 2027-02-27 (git-ignored); the legacy Darkness and Prime View calculators still in use.

## Commits

- 497837bd docs(19-29): record owner answers OQ-10, OQ-11 and D-18 (report-only)
- de51a127 docs(19-29): reconcile documents with the finished phase and record the open gates
- 8a2ae882 docs(19-29): list the event generators and validators in the ephemeris README
- a6df5e93 docs(19-29): full verification evidence and the owner-gate ledger

## Deviations from Plan

**1. [Rule 2 - Missing critical documentation] `scripts/ephemeris/README.md` listed none of the event generators or validators.** Found while reconciling documents (named as stale by plans 19-11, 19-17, 19-20 and 19-34). Added a short section naming the six files and the three validator commands. This file is outside the plan's `files_modified` list. Commit 8a2ae882.

**2. [Plan command amended] `flutter analyze` exits 1 on infos.** The Task 2 and Task 3 verify chains begin with `flutter analyze ... &&`, which stops at the first exit 1 (infos exist in `lib/features/sky_map` and in the whole project). Each step was run separately and its real result recorded instead.

**3. [Judgement] The analyzer baseline.** The plan asks for "no new finding against the recorded baseline". The only recorded baseline is Phase 17's `flutter analyze lib` (516). The count is now 572, so I measured by authorship (`git blame` of every finding): none on a Phase 19 line in `lib`. In `test`, 24 info lints on Phase 19 lines remain and were not fixed (style only, outside this plan's files).

**4. [Judgement] The Sky Map line number.** The plan and the owner say line 1622; the token guard now reports line 1624. Same statement.

Otherwise the plan was executed as written; the conditional Sky Map fix was not made on the owner's answer.

## Known Stubs

None.

## Threat Flags

None. No new network endpoint, auth path, file access or schema was added.

## Self-Check: PASSED

Created files exist (`astr-19-29-evidence.md`, this summary); commits 497837bd, de51a127, 8a2ae882 and a6df5e93 are ancestors of HEAD; `git status` was clean apart from the evidence file before its commit.
